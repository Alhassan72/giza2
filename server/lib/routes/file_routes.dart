import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';

import 'json_helpers.dart';

void mountFileRoutes(Router router, String uploadsDir) {
  router.post('/api/files/upload', (Request req) async {
    final body = await readJsonBody(req);
    final originalName = (body['file_name'] as String? ?? 'file.bin').trim();
    final b64 = body['data_base64'] as String? ?? '';
    if (b64.isEmpty) return jsonError('محتوى الملف فارغ');

    final safeBase = p
        .basename(originalName)
        .replaceAll(RegExp(r'[^\w\.\-]'), '_');
    final storedName = '${DateTime.now().millisecondsSinceEpoch}_$safeBase';
    final destFile = File(p.join(uploadsDir, storedName));
    try {
      await destFile.writeAsBytes(base64Decode(b64), flush: true);
    } catch (_) {
      return jsonError('تعذر قراءة بيانات الملف');
    }

    return jsonOk({'file_name': storedName, 'original_name': originalName});
  });

  router.get('/api/files/<name>', (Request req, String name) async {
    final safeName = p.basename(name);
    final file = File(p.join(uploadsDir, safeName));
    if (!await file.exists()) {
      return jsonError('الملف غير موجود', statusCode: 404);
    }
    final bytes = await file.readAsBytes();
    final ext = p.extension(safeName).toLowerCase();
    final contentType = switch (ext) {
      '.pdf' => 'application/pdf',
      '.png' => 'image/png',
      '.jpg' || '.jpeg' => 'image/jpeg',
      '.webp' => 'image/webp',
      _ => 'application/octet-stream',
    };
    return Response.ok(bytes, headers: {'content-type': contentType});
  });
}
