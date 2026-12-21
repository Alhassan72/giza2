import 'dart:io';

import 'package:shelf/shelf.dart';
import 'package:shelf/shelf_io.dart' as shelf_io;
import 'package:shelf_router/shelf_router.dart';

import '../lib/routes/audit_routes.dart';
import '../lib/routes/auth_and_config_routes.dart';
import '../lib/routes/car_and_notification_routes.dart';
import '../lib/routes/file_routes.dart';
import '../lib/routes/json_helpers.dart';
import '../lib/server_db.dart';

Future<void> main(List<String> args) async {
  final port = int.tryParse(Platform.environment['PORT'] ?? '') ?? 8080;
  final serverDb = ServerDb.open();

  final router = Router();
  router.get('/api/health', (Request req) {
    return jsonOk({'status': 'ok', 'service': 'GIZA AuditFlow Server'});
  });

  mountAuthAndConfigRoutes(router, serverDb.db);
  mountAuditRoutes(router, serverDb.db);
  mountCarAndNotificationRoutes(router, serverDb.db);
  mountFileRoutes(router, serverDb.uploadsDir);

  final handler = const Pipeline()
      .addMiddleware(logRequests())
      .addMiddleware(_corsMiddleware())
      .addHandler(router.call);

  final server = await shelf_io.serve(handler, InternetAddress.anyIPv4, port);
  print(
    'GIZA AuditFlow API Server running on http://${server.address.address}:${server.port}',
  );
}

Middleware _corsMiddleware() {
  return (Handler innerHandler) {
    return (Request req) async {
      if (req.method == 'OPTIONS') {
        return Response.ok('', headers: _corsHeaders);
      }
      final res = await innerHandler(req);
      return res.change(headers: _corsHeaders);
    };
  };
}

const _corsHeaders = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Methods': 'GET, POST, PUT, DELETE, OPTIONS',
  'Access-Control-Allow-Headers': 'Content-Type, Authorization',
};
