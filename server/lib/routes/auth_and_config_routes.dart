import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';
import 'package:sqlite3/sqlite3.dart';

import 'json_helpers.dart';

void mountAuthAndConfigRoutes(Router router, Database db) {
  // Login
  router.post('/api/login', (Request req) async {
    final body = await readJsonBody(req);
    final username = (body['username'] as String? ?? '').trim();
    final password = (body['password'] as String? ?? '').trim();
    if (username.isEmpty || password.isEmpty) {
      return jsonError('اسم المستخدم وكلمة المرور مطلوبان', statusCode: 400);
    }
    final rows = db.select(
      'SELECT * FROM users WHERE username = ? AND password = ? LIMIT 1',
      [username, password],
    );
    if (rows.isEmpty) {
      return jsonError(
        'اسم المستخدم أو كلمة المرور غير صحيحة',
        statusCode: 401,
      );
    }
    return jsonOk(Map<String, dynamic>.from(rows.first));
  });

  // Users CRUD
  router.get('/api/users', (Request req) {
    final rows = db.select('SELECT * FROM users ORDER BY id ASC');
    return jsonOk(rowsToList(rows));
  });

  router.post('/api/users', (Request req) async {
    final body = await readJsonBody(req);
    try {
      db.execute(
        'INSERT INTO users (username, password, full_name, role, title) VALUES (?, ?, ?, ?, ?)',
        [
          body['username'],
          body['password'],
          body['full_name'],
          body['role'],
          body['title'],
        ],
      );
      final id = db.lastInsertRowId;
      final created = db.select('SELECT * FROM users WHERE id = ?', [id]).first;
      return jsonOk(Map<String, dynamic>.from(created), statusCode: 201);
    } catch (e) {
      return jsonError('تعذر إضافة المستخدم: $e');
    }
  });

  router.put('/api/users/<id>', (Request req, String id) async {
    final body = await readJsonBody(req);
    final uid = int.tryParse(id);
    if (uid == null) return jsonError('معرف غير صالح');
    db.execute(
      'UPDATE users SET username = ?, password = ?, full_name = ?, role = ?, title = ? WHERE id = ?',
      [
        body['username'],
        body['password'],
        body['full_name'],
        body['role'],
        body['title'],
        uid,
      ],
    );
    return jsonOk({'ok': true});
  });

  router.delete('/api/users/<id>', (Request req, String id) {
    final uid = int.tryParse(id);
    if (uid == null) return jsonError('معرف غير صالح');
    db.execute('DELETE FROM users WHERE id = ?', [uid]);
    return jsonOk({'ok': true});
  });

  // Full configuration (users + departments/processes + audit cycle)
  router.get('/api/config', (Request req) => jsonOk(_configSnapshot(db)));

  router.post('/api/config/sync', (Request req) async {
    final body = await readJsonBody(req);
    db.execute('BEGIN TRANSACTION');
    try {
      if (body['users'] is List) {
        final ids = <int>[];
        for (final raw in body['users'] as List) {
          if (raw is! Map) continue;
          final u = raw.cast<String, dynamic>();
          final username = (u['username'] as String? ?? '').trim();
          if (username.isEmpty) continue;
          final rawId = u['id'];
          if (rawId is int) {
            db.execute(
              '''
              INSERT INTO users (id, username, password, full_name, role, title)
              VALUES (?, ?, ?, ?, ?, ?)
              ON CONFLICT(id) DO UPDATE SET
                username = excluded.username,
                password = excluded.password,
                full_name = excluded.full_name,
                role = excluded.role,
                title = excluded.title
            ''',
              [
                rawId,
                username,
                u['password'] ?? '',
                u['full_name'] ?? '',
                u['role'] ?? 'auditor',
                u['title'] ?? '',
              ],
            );
            ids.add(rawId);
          } else {
            db.execute(
              '''
              INSERT INTO users (username, password, full_name, role, title)
              VALUES (?, ?, ?, ?, ?)
              ON CONFLICT(username) DO UPDATE SET
                password = excluded.password,
                full_name = excluded.full_name,
                role = excluded.role,
                title = excluded.title
            ''',
              [
                username,
                u['password'] ?? '',
                u['full_name'] ?? '',
                u['role'] ?? 'auditor',
                u['title'] ?? '',
              ],
            );
            final row = db.select(
              'SELECT id FROM users WHERE username = ? LIMIT 1',
              [username],
            ).first;
            ids.add(row['id'] as int);
          }
        }
        if (ids.isEmpty) {
          db.execute('DELETE FROM users');
        } else {
          final placeholders = List.filled(ids.length, '?').join(',');
          db.execute('DELETE FROM users WHERE id NOT IN ($placeholders)', ids);
        }
      }

      if (body['departments'] is List) {
        final deptIds = <int>[];
        final procIds = <int>[];
        for (final raw in body['departments'] as List) {
          if (raw is! Map) continue;
          final d = raw.cast<String, dynamic>();
          final deptId = d['id'];
          if (deptId is! int) continue;
          db.execute(
            '''
            INSERT INTO departments (id, name, icon_key)
            VALUES (?, ?, ?)
            ON CONFLICT(id) DO UPDATE SET
              name = excluded.name,
              icon_key = excluded.icon_key
          ''',
            [deptId, d['name'] ?? '', d['icon_key'] ?? 'apartment'],
          );
          deptIds.add(deptId);

          final procs = d['processes'];
          if (procs is List) {
            for (final rawProc in procs) {
              if (rawProc is! Map) continue;
              final pr = rawProc.cast<String, dynamic>();
              final procId = pr['id'];
              if (procId is! int) continue;
              db.execute(
                '''
                INSERT INTO processes (id, department_id, name, code, description)
                VALUES (?, ?, ?, ?, ?)
                ON CONFLICT(id) DO UPDATE SET
                  department_id = excluded.department_id,
                  name = excluded.name,
                  code = excluded.code,
                  description = excluded.description
              ''',
                [
                  procId,
                  deptId,
                  pr['name'] ?? '',
                  pr['code'] ?? '',
                  pr['description'] ?? '',
                ],
              );
              procIds.add(procId);
            }
          }
        }
        if (procIds.isEmpty) {
          db.execute('DELETE FROM processes');
        } else {
          final procPlaceholders = List.filled(procIds.length, '?').join(',');
          db.execute(
            'DELETE FROM processes WHERE id NOT IN ($procPlaceholders)',
            procIds,
          );
        }
        if (deptIds.isEmpty) {
          db.execute('DELETE FROM departments');
        } else {
          final deptPlaceholders = List.filled(deptIds.length, '?').join(',');
          db.execute(
            'DELETE FROM departments WHERE id NOT IN ($deptPlaceholders)',
            deptIds,
          );
        }
      }

      final cycle = (body['current_audit_cycle'] as String? ?? '').trim();
      if (cycle.isNotEmpty) {
        db.execute(
          "INSERT OR REPLACE INTO settings (key, value) VALUES ('current_audit_cycle', ?)",
          [cycle],
        );
      }

      db.execute('COMMIT');
      return jsonOk(_configSnapshot(db));
    } catch (e) {
      db.execute('ROLLBACK');
      return jsonError('تعذر مزامنة الإعدادات مع السيرفر: $e', statusCode: 500);
    }
  });

  // Departments & Processes
  router.get('/api/departments', (Request req) {
    final depts = rowsToList(
      db.select('SELECT * FROM departments ORDER BY id ASC'),
    );
    final procs = rowsToList(
      db.select('SELECT * FROM processes ORDER BY id ASC'),
    );
    for (final d in depts) {
      d['processes'] = procs
          .where((p) => p['department_id'] == d['id'])
          .toList();
    }
    return jsonOk(depts);
  });

  router.post('/api/departments', (Request req) async {
    final body = await readJsonBody(req);
    db.execute('INSERT INTO departments (name, icon_key) VALUES (?, ?)', [
      body['name'],
      body['icon_key'] ?? 'apartment',
    ]);
    return jsonOk({'id': db.lastInsertRowId}, statusCode: 201);
  });

  router.put('/api/departments/<id>', (Request req, String id) async {
    final body = await readJsonBody(req);
    final did = int.tryParse(id);
    if (did == null) return jsonError('معرف غير صالح');
    db.execute('UPDATE departments SET name = ?, icon_key = ? WHERE id = ?', [
      body['name'],
      body['icon_key'] ?? 'apartment',
      did,
    ]);
    return jsonOk({'ok': true});
  });

  router.delete('/api/departments/<id>', (Request req, String id) {
    final did = int.tryParse(id);
    if (did == null) return jsonError('معرف غير صالح');
    db.execute('DELETE FROM departments WHERE id = ?', [did]);
    return jsonOk({'ok': true});
  });

  router.post('/api/processes', (Request req) async {
    final body = await readJsonBody(req);
    db.execute(
      'INSERT INTO processes (department_id, name, code, description) VALUES (?, ?, ?, ?)',
      [
        body['department_id'],
        body['name'],
        body['code'],
        body['description'] ?? '',
      ],
    );
    return jsonOk({'id': db.lastInsertRowId}, statusCode: 201);
  });

  router.put('/api/processes/<id>', (Request req, String id) async {
    final body = await readJsonBody(req);
    final pid = int.tryParse(id);
    if (pid == null) return jsonError('معرف غير صالح');
    db.execute(
      'UPDATE processes SET name = ?, code = ?, description = ? WHERE id = ?',
      [body['name'], body['code'], body['description'] ?? '', pid],
    );
    return jsonOk({'ok': true});
  });

  router.delete('/api/processes/<id>', (Request req, String id) {
    final pid = int.tryParse(id);
    if (pid == null) return jsonError('معرف غير صالح');
    db.execute('DELETE FROM processes WHERE id = ?', [pid]);
    return jsonOk({'ok': true});
  });
}

Map<String, dynamic> _configSnapshot(Database db) {
  final depts = rowsToList(
    db.select('SELECT * FROM departments ORDER BY id ASC'),
  );
  final procs = rowsToList(
    db.select('SELECT * FROM processes ORDER BY id ASC'),
  );
  for (final d in depts) {
    d['processes'] = procs.where((p) => p['department_id'] == d['id']).toList();
  }
  final cycleRows = db.select(
    "SELECT value FROM settings WHERE key = 'current_audit_cycle' LIMIT 1",
  );
  return {
    'users': rowsToList(db.select('SELECT * FROM users ORDER BY id ASC')),
    'departments': depts,
    'current_audit_cycle': cycleRows.isNotEmpty
        ? cycleRows.first['value']
        : '2026-H1',
  };
}
