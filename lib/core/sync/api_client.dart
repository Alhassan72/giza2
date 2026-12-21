import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;

class ApiClient {
  final String baseUrl;

  ApiClient(String rawUrl) : baseUrl = normalizeUrl(rawUrl);

  static String normalizeUrl(String raw) {
    var trimmed = raw.trim();
    if (trimmed.isEmpty) return 'http://127.0.0.1:8080';
    if (!trimmed.startsWith('http://') && !trimmed.startsWith('https://')) {
      trimmed = 'http://$trimmed';
    }
    while (trimmed.endsWith('/')) {
      trimmed = trimmed.substring(0, trimmed.length - 1);
    }
    return trimmed;
  }

  Uri _uri(String path, [Map<String, String>? query]) {
    final normalizedPath = path.startsWith('/') ? path : '/$path';
    return Uri.parse('$baseUrl$normalizedPath').replace(queryParameters: query);
  }

  Future<bool> checkHealth() async {
    try {
      final res = await http
          .get(_uri('/api/health'))
          .timeout(const Duration(seconds: 3));
      return res.statusCode == 200;
    } catch (_) {
      return false;
    }
  }

  Future<dynamic> getJson(String path, {Map<String, String>? query}) async {
    final res = await http
        .get(_uri(path, query))
        .timeout(const Duration(seconds: 8));
    if (res.statusCode >= 200 && res.statusCode < 300) {
      return jsonDecode(res.body);
    }
    throw HttpException('GET $path failed: ${res.statusCode}');
  }

  Future<dynamic> postJson(String path, Object body) async {
    final res = await http
        .post(
          _uri(path),
          headers: const {'content-type': 'application/json; charset=utf-8'},
          body: jsonEncode(body),
        )
        .timeout(const Duration(seconds: 15));
    if (res.statusCode >= 200 && res.statusCode < 300) {
      return jsonDecode(res.body);
    }
    throw HttpException('POST $path failed: ${res.statusCode}');
  }

  Future<dynamic> putJson(String path, Object body) async {
    final res = await http
        .put(
          _uri(path),
          headers: const {'content-type': 'application/json; charset=utf-8'},
          body: jsonEncode(body),
        )
        .timeout(const Duration(seconds: 15));
    if (res.statusCode >= 200 && res.statusCode < 300) {
      return jsonDecode(res.body);
    }
    throw HttpException('PUT $path failed: ${res.statusCode}');
  }

  Future<void> delete(String path) async {
    final res = await http
        .delete(_uri(path))
        .timeout(const Duration(seconds: 6));
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw HttpException('DELETE $path failed: ${res.statusCode}');
    }
  }

  Future<String?> uploadFile(String localFilePath) async {
    final file = File(localFilePath);
    if (!await file.exists()) return null;
    final bytes = await file.readAsBytes();
    final res = await http
        .post(
          _uri('/api/files/upload'),
          headers: const {'content-type': 'application/json; charset=utf-8'},
          body: jsonEncode({
            'file_name': p.basename(localFilePath),
            'data_base64': base64Encode(bytes),
          }),
        )
        .timeout(const Duration(seconds: 60));
    if (res.statusCode < 200 || res.statusCode >= 300) return null;
    final decoded = jsonDecode(res.body);
    if (decoded is Map<String, dynamic>) {
      return decoded['file_name'] as String?;
    }
    return null;
  }

  Future<Uint8List?> downloadFileBytes(String serverFileName) async {
    try {
      final res = await http
          .get(_uri('/api/files/${Uri.encodeComponent(serverFileName)}'))
          .timeout(const Duration(seconds: 30));
      if (res.statusCode == 200) return res.bodyBytes;
    } catch (_) {}
    return null;
  }
}
