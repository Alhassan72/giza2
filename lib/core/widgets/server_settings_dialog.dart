import 'package:flutter/material.dart';

import '../sync/server_sync_service.dart';
import '../utils/app_theme.dart';

class ServerSettingsDialog extends StatefulWidget {
  final ServerSyncService syncService;

  const ServerSettingsDialog({super.key, required this.syncService});

  static Future<void> show(
    BuildContext context, {
    required ServerSyncService syncService,
  }) {
    return showDialog<void>(
      context: context,
      builder: (_) => ServerSettingsDialog(syncService: syncService),
    );
  }

  @override
  State<ServerSettingsDialog> createState() => _ServerSettingsDialogState();
}

class _ServerSettingsDialogState extends State<ServerSettingsDialog> {
  final _urlCtrl = TextEditingController();
  bool _loading = true;
  bool _busy = false;
  String? _statusMessage;
  bool _isError = false;

  @override
  void initState() {
    super.initState();
    _loadCurrent();
  }

  Future<void> _loadCurrent() async {
    final url = await widget.syncService.getServerPath();
    if (!mounted) return;
    setState(() {
      _urlCtrl.text = url;
      _loading = false;
    });
  }

  @override
  void dispose() {
    _urlCtrl.dispose();
    super.dispose();
  }

  Future<void> _saveAndSync() async {
    setState(() {
      _busy = true;
      _statusMessage = null;
    });
    final url = _urlCtrl.text.trim();
    if (url.isEmpty) {
      setState(() {
        _busy = false;
        _isError = true;
        _statusMessage =
            'يرجى إدخال عنوان السيرفر (مثال: http://192.168.1.10:8080)';
      });
      return;
    }

    final ok = await widget.syncService.testConnection(url);
    if (ok) {
      await widget.syncService.setServerPath(url);
      await widget.syncService.syncPendingAudits();
      await widget.syncService.pullConfigFromServer();
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      _isError = !ok;
      _statusMessage = ok ? 'تم الاتصال بسيرفر الشركة ومزامنة البيانات بنجاح' : 'تعذر الاتصال بالسيرفر. تأكد من تشغيل giza_server.exe ومن عنوان IP والبورت.';
    });
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('إعدادات الاتصال بالسيرفر (API)'),
      content: SizedBox(
        width: 520,
        child: _loading
            ? const SizedBox(
                height: 80,
                child: Center(child: CircularProgressIndicator()),
              )
            : Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    'أدخل عنوان الـ IP والبورت الخاص بسيرفر الشركة (مثال للتجربة على نفس الجهاز: http://127.0.0.1:8080 أو على الشبكة: http://192.168.1.10:8080):',
                    style: TextStyle(
                      fontSize: 12.5,
                      color: AppColors.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _urlCtrl,
                    textDirection: TextDirection.ltr,
                    style: const TextStyle(fontSize: 13.5),
                    decoration: const InputDecoration(
                      labelText: 'عنوان السيرفر (URL)',
                      hintText: 'http://192.168.1.10:8080',
                      prefixIcon: Icon(Icons.dns_outlined, size: 19),
                      isDense: true,
                    ),
                  ),
                  if (_statusMessage != null) ...[
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: _isError
                            ? AppColors.dangerRedBg
                            : AppColors.successGreenBg,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        _statusMessage!,
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: _isError
                              ? AppColors.dangerRed
                              : AppColors.successGreen,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('إغلاق'),
        ),
        ElevatedButton.icon(
          onPressed: _busy ? null : _saveAndSync,
          icon: _busy
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                )
              : const Icon(Icons.sync, size: 18),
          label: const Text('حفظ واختبار الاتصال'),
        ),
      ],
    );
  }
}
