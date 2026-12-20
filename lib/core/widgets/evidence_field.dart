import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';

import '../utils/app_theme.dart';
import '../utils/evidence_helper.dart';

class EvidenceField extends StatefulWidget {
  final String rawValue;
  final ValueChanged<String> onChanged;
  final String hintText;
  final bool allowDocuments;
  final int minLines;
  final bool readOnly;

  const EvidenceField({
    super.key,
    required this.rawValue,
    required this.onChanged,
    this.hintText = 'أدخل الدليل المادي أو أرفق صورة / PDF...',
    this.allowDocuments = false,
    this.minLines = 1,
    this.readOnly = false,
  });

  @override
  State<EvidenceField> createState() => _EvidenceFieldState();
}

class _EvidenceFieldState extends State<EvidenceField> {
  late final TextEditingController _textCtrl;
  String? _filePath;

  @override
  void initState() {
    super.initState();
    final parsed = EvidenceHelper.parse(widget.rawValue);
    _textCtrl = TextEditingController(text: parsed.text);
    _filePath = parsed.filePath;
  }

  @override
  void didUpdateWidget(covariant EvidenceField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.rawValue != widget.rawValue) {
      final parsed = EvidenceHelper.parse(widget.rawValue);
      if (_textCtrl.text != parsed.text) {
        _textCtrl.text = parsed.text;
      }
      if (_filePath != parsed.filePath) {
        _filePath = parsed.filePath;
      }
    }
  }

  @override
  void dispose() {
    _textCtrl.dispose();
    super.dispose();
  }

  void _emit() {
    widget.onChanged(
      EvidenceHelper.encode(text: _textCtrl.text, filePath: _filePath),
    );
  }

  Future<void> _pickFile() async {
    final extensions = widget.allowDocuments
        ? ['png', 'jpg', 'jpeg', 'webp', 'pdf', 'doc', 'docx']
        : ['png', 'jpg', 'jpeg', 'webp', 'pdf'];
    final label = widget.allowDocuments
        ? 'صور أو مستندات (PDF / Word)'
        : 'صور أو ملف PDF';

    final file = await openFile(
      acceptedTypeGroups: [
        XTypeGroup(label: label, extensions: extensions),
      ],
    );
    if (file == null) return;
    final copied = await EvidenceHelper.copyAttachment(file.path);
    if (!mounted) return;
    setState(() => _filePath = copied);
    _emit();
  }

  @override
  Widget build(BuildContext context) {
    final data = EvidenceData(text: _textCtrl.text, filePath: _filePath);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: TextField(
                controller: _textCtrl,
                readOnly: widget.readOnly,
                minLines: widget.minLines,
                maxLines: null,
                onChanged: (_) => _emit(),
                style: const TextStyle(fontSize: 13),
                decoration: InputDecoration(
                  hintText: widget.hintText,
                  isDense: true,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 10,
                  ),
                ),
              ),
            ),
            if (!widget.readOnly) ...[
              const SizedBox(width: 4),
              IconButton(
                onPressed: _pickFile,
                tooltip: widget.allowDocuments
                    ? 'إرفاق صورة أو مستند (PDF / Word)'
                    : 'إرفاق صورة أو ملف PDF',
                icon: const Icon(
                  Icons.attach_file,
                  size: 19,
                  color: AppColors.primaryMaroon,
                ),
                constraints: const BoxConstraints(minWidth: 34, minHeight: 34),
                padding: EdgeInsets.zero,
              ),
            ],
          ],
        ),
        if (data.hasFile) ...[
          const SizedBox(height: 6),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
            decoration: BoxDecoration(
              color: AppColors.primaryMaroonLight,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: AppColors.primaryMaroon.withValues(alpha: 0.3)),
            ),
            child: Row(
              children: [
                Icon(
                  data.isImage
                      ? Icons.image_outlined
                      : data.isPdf
                          ? Icons.picture_as_pdf_outlined
                          : Icons.description_outlined,
                  size: 16,
                  color: AppColors.primaryMaroon,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: InkWell(
                    onTap: () =>
                        EvidenceHelper.openAttachment(context, data.filePath!),
                    child: Text(
                      data.fileName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: AppColors.primaryMaroon,
                        decoration: TextDecoration.underline,
                      ),
                    ),
                  ),
                ),
                if (!widget.readOnly)
                  InkWell(
                    onTap: () {
                      setState(() => _filePath = null);
                      _emit();
                    },
                    child: const Padding(
                      padding: EdgeInsets.all(2),
                      child: Icon(
                        Icons.close,
                        size: 15,
                        color: AppColors.dangerRed,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}
