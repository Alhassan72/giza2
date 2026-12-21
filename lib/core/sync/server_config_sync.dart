import '../database/app_database.dart';
import 'api_client.dart';

class ServerConfigSync {
  final AppDatabase database;

  const ServerConfigSync(this.database);

  static const _serverUrlKey = 'server_api_url';
  static const _auditCycleKey = 'current_audit_cycle';
  static const _configDirtyKey = 'config_dirty';
  static const defaultCycle = '2026-H1';
  static const defaultServerUrl = 'http://127.0.0.1:8080';

  Future<String> getServerPath() async {
    final db = await database.database;
    final rows = await db.query(
      'app_settings',
      where: 'key = ?',
      whereArgs: [_serverUrlKey],
      limit: 1,
    );
    if (rows.isNotEmpty) {
      final raw = (rows.first['value'] as String?) ?? '';
      if (raw.trim().contains('\\')) {
        // Ignore legacy shared-folder paths from older builds.
        await setServerPath(defaultServerUrl);
        return defaultServerUrl;
      }
      return ApiClient.normalizeUrl(raw);
    }
    await setServerPath(defaultServerUrl);
    return defaultServerUrl;
  }

  Future<void> setServerPath(String url) async {
    final db = await database.database;
    await db.rawInsert(
      'INSERT OR REPLACE INTO app_settings (key, value) VALUES (?, ?)',
      [_serverUrlKey, ApiClient.normalizeUrl(url)],
    );
  }

  Future<ApiClient> getApiClient() async {
    return ApiClient(await getServerPath());
  }

  Future<String> getCurrentCycle() async {
    final db = await database.database;
    final rows = await db.query(
      'app_settings',
      where: 'key = ?',
      whereArgs: [_auditCycleKey],
      limit: 1,
    );
    return rows.isNotEmpty ? rows.first['value'] as String : defaultCycle;
  }

  Future<void> setCurrentCycle(String cycle) async {
    final db = await database.database;
    await db.rawInsert(
      'INSERT OR REPLACE INTO app_settings (key, value) VALUES (?, ?)',
      [_auditCycleKey, cycle.trim()],
    );
  }

  Future<bool> testConnection([String? customUrl]) async {
    try {
      final url = customUrl ?? await getServerPath();
      return await ApiClient(url).checkHealth();
    } catch (_) {
      return false;
    }
  }

  Future<void> _setConfigDirty(bool dirty) async {
    final db = await database.database;
    await db.rawInsert(
      'INSERT OR REPLACE INTO app_settings (key, value) VALUES (?, ?)',
      [_configDirtyKey, dirty ? '1' : '0'],
    );
  }

  Future<bool> _isConfigDirty() async {
    final db = await database.database;
    final rows = await db.query(
      'app_settings',
      where: 'key = ?',
      whereArgs: [_configDirtyKey],
      limit: 1,
    );
    return rows.isNotEmpty && rows.first['value'] == '1';
  }

  Future<void> pushConfigToServer() async {
    await _setConfigDirty(true);
    try {
      final api = await getApiClient();
      if (!await api.checkHealth()) return;

      final db = await database.database;
      final users = await db.query('users', orderBy: 'id ASC');
      final deptRows = await db.query('departments', orderBy: 'id ASC');
      final procRows = await db.query('processes', orderBy: 'id ASC');
      final cycle = await getCurrentCycle();

      final payload = {
        'users': users
            .map(
              (u) => {
                'id': u['id'],
                'username': u['username'],
                'password': u['password'],
                'full_name': u['full_name'],
                'role': u['role'],
                'title': u['title'],
              },
            )
            .toList(),
        'departments': deptRows
            .map(
              (d) => {
                'id': d['id'],
                'name': d['name'],
                'icon_key': d['icon_key'],
                'processes': procRows
                    .where((p) => p['department_id'] == d['id'])
                    .map(
                      (p) => {
                        'id': p['id'],
                        'department_id': p['department_id'],
                        'name': p['name'],
                        'code': p['code'],
                        'description': p['description'],
                      },
                    )
                    .toList(),
              },
            )
            .toList(),
        'current_audit_cycle': cycle,
      };

      await api.postJson('/api/config/sync', payload);
      await _setConfigDirty(false);
    } catch (_) {}
  }

  Future<void> pullConfigFromServer() async {
    try {
      final api = await getApiClient();
      if (!await api.checkHealth()) return;

      if (await _isConfigDirty()) {
        await pushConfigToServer();
        if (await _isConfigDirty()) return;
      }

      final data = await api.getJson('/api/config');
      if (data is! Map) return;
      final users = (data['users'] as List? ?? const [])
          .cast<Map<String, dynamic>>();
      final depts = (data['departments'] as List? ?? const [])
          .cast<Map<String, dynamic>>();
      final cycle = (data['current_audit_cycle'] as String? ?? '').trim();

      final db = await database.database;
      await db.transaction((txn) async {
        await txn.delete('processes');
        await txn.delete('departments');
        await txn.delete('users');

        for (final u in users) {
          await txn.insert('users', {
            'id': u['id'],
            'username': u['username'],
            'password': u['password'],
            'full_name': u['full_name'],
            'role': u['role'],
            'title': u['title'],
          });
        }

        for (final d in depts) {
          await txn.insert('departments', {
            'id': d['id'],
            'name': d['name'],
            'icon_key': d['icon_key'],
          });
          final procs = (d['processes'] as List<dynamic>? ?? const [])
              .cast<Map<String, dynamic>>();
          for (final pr in procs) {
            await txn.insert('processes', {
              'id': pr['id'],
              'department_id': pr['department_id'],
              'name': pr['name'],
              'code': pr['code'],
              'description': pr['description'],
            });
          }
        }

        if (cycle.isNotEmpty) {
          await txn.rawInsert(
            'INSERT OR REPLACE INTO app_settings (key, value) VALUES (?, ?)',
            [_auditCycleKey, cycle],
          );
        }
      });
    } catch (_) {}
  }
}
