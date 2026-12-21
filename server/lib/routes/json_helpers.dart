import 'dart:convert';

import 'package:shelf/shelf.dart';
import 'package:sqlite3/sqlite3.dart';

Response jsonOk(Object? data, {int statusCode = 200}) {
  return Response(
    statusCode,
    body: jsonEncode(data),
    headers: const {'content-type': 'application/json; charset=utf-8'},
  );
}

Response jsonError(String message, {int statusCode = 400}) {
  return Response(
    statusCode,
    body: jsonEncode({'error': message}),
    headers: const {'content-type': 'application/json; charset=utf-8'},
  );
}

Future<Map<String, dynamic>> readJsonBody(Request req) async {
  final raw = await req.readAsString();
  if (raw.trim().isEmpty) return {};
  return (jsonDecode(raw) as Map).cast<String, dynamic>();
}

List<Map<String, dynamic>> rowsToList(ResultSet rs) {
  return rs.map((row) => Map<String, dynamic>.from(row)).toList();
}
