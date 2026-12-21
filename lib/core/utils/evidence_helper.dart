import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../database/app_database.dart';
import '../sync/server_config_sync.dart';
import 'pdf_actions_helper.dart';

class EvidenceData {
  final String text;
  final String? filePath;

  const EvidenceData({
    required this.text,
    this.filePath,
  });

  bool get hasFile => filePath != null && filePath!.trim().isNotEmpty;

  static String get _baseNamePrefix => 'server://';

  String get fileName {
    if (!hasFile) return '';
    if (filePath!.startsWith(_baseNamePrefix)) {
      return filePath!.substring(_baseNamePrefix.length);
    }
    return p.basename(filePath!);
  }

  bool get isImage {
    if (!hasFile) return false;
    final ext = p.extension(filePath!).toLowerCase();
    return ['.png', '.jpg', '.jpeg', '.webp', '.bmp', '.gif'].contains(ext);
  }

  bool get isPdf => hasFile && p.extension(filePath!).toLowerCase() == '.pdf';
}

class EvidenceHelper {
  EvidenceHelper._();

  static EvidenceData parse(String raw) {
    final trimmed = raw.trim();
    if (trimmed.startsWith('{') && trimmed.endsWith('}')) {
      try {
        final map = jsonDecode(trimmed);
        if (map is Map<String, dynamic> && map.containsKey('text')) {
          return EvidenceData(
            text: (map['text'] as String?) ?? '',
            filePath: map['file'] as String?,
          );
        }
      } catch (_) {}
    }
    return EvidenceData(text: raw);
  }

  static String encode({required String text, String? filePath}) {
    if (filePath == null || filePath.trim().isEmpty) {
      return text;
    }
    return jsonEncode({'text': text, 'file': filePath});
  }

  static String displayText(String raw) {
    final data = parse(raw);
    if (!data.hasFile) return data.text;
    final fileLabel = 'مرفق: ${data.fileName}';
    if (data.text.trim().isEmpty) return fileLabel;
    return '${data.text.trim()}\n($fileLabel)';
  }

  static Future<String> copyAttachment(String sourcePath) async {
    final dir = await getApplicationSupportDirectory();
    final attachDir = Directory(p.join(dir.path, 'evidence_attachments'));
    if (!await attachDir.exists()) {
      await attachDir.create(recursive: true);
    }
    final ext = p.extension(sourcePath);
    final base = p.basenameWithoutExtension(sourcePath);
    final uniqueName =
        '${DateTime.now().millisecondsSinceEpoch}_$base$ext';
    final destPath = p.join(attachDir.path, uniqueName);
    await File(sourcePath).copy(destPath);
    return destPath;
  }

  static Future<String> uploadIfNeeded(String rawEvidence) async {
    final parsed = parse(rawEvidence);
    if (!parsed.hasFile) return rawEvidence;
    final path = parsed.filePath!;
    if (path.startsWith('server://')) return rawEvidence;
    final file = File(path);
    if (!await file.exists()) return rawEvidence;
    try {
      final api = await ServerConfigSync(AppDatabase.instance).getApiClient();
      final storedName = await api.uploadFile(path);
      if (storedName != null && storedName.isNotEmpty) {
        return encode(text: parsed.text, filePath: 'server://$storedName');
      }
    } catch (_) {}
    return rawEvidence;
  }

  static Future<void> openAttachment(
    BuildContext context,
    String filePath,
  ) async {
    String resolvedPath = filePath;
    if (filePath.startsWith('server://')) {
      final remoteName = filePath.substring('server://'.length);
      final dir = await getApplicationSupportDirectory();
      final cacheDir = Directory(p.join(dir.path, 'evidence_cache'));
      if (!await cacheDir.exists()) await cacheDir.create(recursive: true);
      final cachedFile = File(p.join(cacheDir.path, remoteName));
      if (!await cachedFile.exists()) {
        final api =
            await ServerConfigSync(AppDatabase.instance).getApiClient();
        final bytes = await api.downloadFileBytes(remoteName);
        if (bytes != null) {
          await cachedFile.writeAsBytes(bytes, flush: true);
        }
      }
      resolvedPath = cachedFile.path;
    }

    final file = File(resolvedPath);
    if (!await file.exists()) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('تعذر العثور على الملف المرفق'),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
      return;
    }

    final data = EvidenceData(text: '', filePath: resolvedPath);
    if (data.isImage && context.mounted) {
      await showDialog<void>(
        context: context,
        builder: (ctx) => Dialog(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720, maxHeight: 640),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                AppBar(
                  title: Text(
                    data.fileName,
                    style: const TextStyle(fontSize: 14),
                  ),
                  automaticallyImplyLeading: false,
                  actions: [
                    IconButton(
                      icon: const Icon(Icons.close),
                      onPressed: () => Navigator.of(ctx).pop(),
                    ),
                  ],
                ),
                Flexible(
                  child: InteractiveViewer(
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Image.file(file, fit: BoxFit.contain),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
      return;
    }

    if (data.isPdf && context.mounted) {
      final bytes = await file.readAsBytes();
      if (!context.mounted) return;
      await PdfActionsHelper.preview(
        context,
        title: data.fileName,
        fileName: data.fileName,
        buildBytes: () async => bytes,
      );
      return;
    }

    if (Platform.isWindows) {
      await Process.run('cmd', ['/c', 'start', '', resolvedPath]);
    } else if (Platform.isMacOS) {
      await Process.run('open', [resolvedPath]);
    } else {
      await Process.run('xdg-open', [resolvedPath]);
    }
  }
}
