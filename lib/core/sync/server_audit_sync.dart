import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../../features/Corrective_Action/data/models/corrective_action_model.dart';
import '../../features/List_of_questions/data/models/audit_model.dart';
import '../database/app_database.dart';
import '../utils/evidence_helper.dart';
import 'server_config_sync.dart';
import 'server_sync_models.dart';

class ServerAuditSync {
  final AppDatabase database;
  final ServerConfigSync configSync;

  const ServerAuditSync(this.database, this.configSync);

  static const Set<String> _lockingStatuses = {
    'تحت الانتظار',
    'تمت الموافقة',
    'مكتملة',
  };

  Future<void> pushAuditToServer(int auditId) async {
    try {
      final api = await configSync.getApiClient();
      if (!await api.checkHealth()) return;

      final db = await database.database;
      final auditRows = await db.query(
        'audits',
        where: 'id = ?',
        whereArgs: [auditId],
        limit: 1,
      );
      if (auditRows.isEmpty) return;
      final audit = AuditModel.fromMap(auditRows.first);

      // Upload any local evidence attachments first
      final itemRows = await db.query(
        'question_items',
        where: 'audit_id = ?',
        whereArgs: [auditId],
        orderBy: 'item_number ASC',
      );
      final uploadedItems = <Map<String, dynamic>>[];
      for (final row in itemRows) {
        final mutable = Map<String, dynamic>.from(row);
        final rawEv = (mutable['physical_evidence'] as String?) ?? '';
        final uploadedEv = await EvidenceHelper.uploadIfNeeded(rawEv);
        if (uploadedEv != rawEv && mutable['id'] != null) {
          await db.update(
            'question_items',
            {'physical_evidence': uploadedEv},
            where: 'id = ?',
            whereArgs: [mutable['id']],
          );
        }
        mutable['physical_evidence'] = uploadedEv;
        uploadedItems.add(mutable);
      }

      final reportRows = await db.query(
        'audit_reports',
        where: 'audit_id = ?',
        whereArgs: [auditId],
        limit: 1,
      );
      final noteRows = await db.query(
        'review_notes',
        where: 'audit_id = ?',
        whereArgs: [auditId],
      );

      await api.postJson('/api/audits/sync', {
        'audit': audit.toMap(),
        'items': uploadedItems,
        'report': reportRows.isNotEmpty ? reportRows.first : null,
        'review_notes': noteRows,
      });

      await db.update(
        'audits',
        {'sync_status': 'synced'},
        where: 'id = ?',
        whereArgs: [auditId],
      );
    } catch (_) {}
  }

  Future<void> syncPendingAudits() async {
    final db = await database.database;
    final pending = await db.query(
      'audits',
      columns: ['id'],
      where: "sync_status != 'synced'",
    );
    for (final row in pending) {
      final id = row['id'] as int?;
      if (id != null) await pushAuditToServer(id);
    }
  }

  Future<Map<int, LockedProcessInfo>> getLockedProcessesForCurrentCycle({
    String? targetYear,
  }) async {
    final locked = <int, LockedProcessInfo>{};

    final db = await database.database;
    for (final row in await db.query('audits')) {
      final pid = row['process_id'] as int?;
      final status = (row['status'] as String?) ?? '';
      if (pid != null && pid > 0 && _lockingStatuses.contains(status)) {
        _putLock(locked, row);
      }
    }

    try {
      final api = await configSync.getApiClient();
      if (await api.checkHealth()) {
        final list = (await api.getJson('/api/audits/locked') as List)
            .cast<Map<String, dynamic>>();
        for (final row in list) {
          final pid = row['process_id'] as int?;
          if (pid != null && pid > 0) _putLock(locked, row);
        }
      }
    } catch (_) {}

    return locked;
  }

  void _putLock(Map<int, LockedProcessInfo> map, Map<String, dynamic> a) {
    final pid = a['process_id'] as int;
    map[pid] = LockedProcessInfo(
      processId: pid,
      auditorName: (a['auditor_name'] as String?) ?? '',
      auditorUsername: (a['auditor_username'] as String?) ?? '',
      auditNumber: (a['audit_number'] as String?) ?? '',
      status: (a['status'] as String?) ?? '',
    );
  }

  ServerAuditSummary _summaryFromMap(Map<String, dynamic> a) {
    return ServerAuditSummary(
      auditNumber: a['audit_number'] as String,
      auditorName: (a['auditor_name'] as String?) ?? '',
      auditorUsername: (a['auditor_username'] as String?) ?? '',
      departmentName: (a['department_name'] as String?) ?? '',
      processName: (a['process_name'] as String?) ?? '',
      processCode: (a['process_code'] as String?) ?? '',
      plannedDate: (a['planned_date'] as String?) ?? '',
      status: (a['status'] as String?) ?? '',
      auditCycle:
          (a['audit_cycle'] as String?) ?? ServerConfigSync.defaultCycle,
      updatedAt: (a['updated_at'] as String?) ?? '',
      questionsCount: (a['questions_count'] as int?) ?? 0,
      hasReport: ((a['has_report'] as int?) ?? 0) > 0,
      nonConformitiesCount: (a['non_conformities_count'] as int?) ?? 0,
    );
  }

  Future<List<ServerAuditSummary>> loadAllAuditsForManager() async {
    final byNumber = <String, ServerAuditSummary>{};

    // Local cache first so the dashboard still works if the server is offline.
    try {
      final db = await database.database;
      final localRows = await db.rawQuery('''
        SELECT a.*,
          (SELECT COUNT(*) FROM question_items q WHERE q.audit_id = a.id) AS questions_count,
          (SELECT COUNT(*) FROM question_items q WHERE q.audit_id = a.id AND q.is_compliant = 0) AS non_conformities_count,
          (SELECT COUNT(*) FROM audit_reports r WHERE r.audit_id = a.id) AS has_report
        FROM audits a
      ''');
      for (final row in localRows) {
        final summary = _summaryFromMap(Map<String, dynamic>.from(row));
        byNumber[summary.auditNumber] = summary;
      }
    } catch (_) {}

    try {
      final api = await configSync.getApiClient();
      if (await api.checkHealth()) {
        final list = (await api.getJson('/api/audits') as List)
            .cast<Map<String, dynamic>>();
        for (final a in list) {
          final summary = _summaryFromMap(a);
          byNumber[summary.auditNumber] = summary;
        }
      }
    } catch (_) {}

    return byNumber.values.toList()
      ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
  }

  Future<void> pushCorrectiveActionToServer(CorrectiveActionModel car) async {
    try {
      final api = await configSync.getApiClient();
      if (!await api.checkHealth()) return;
      final db = await database.database;
      final map = car.toMap()..remove('id');

      String auditNumber = car.sourceInternalAuditNo.trim();
      if (car.auditId != null) {
        final rows = await db.query(
          'audits',
          columns: ['audit_number'],
          where: 'id = ?',
          whereArgs: [car.auditId],
          limit: 1,
        );
        if (rows.isNotEmpty) {
          auditNumber = ((rows.first['audit_number'] as String?) ?? '').trim();
        }
      }
      if (auditNumber.isNotEmpty) {
        map['audit_number'] = auditNumber;
      }

      final uploadedEvidence = await EvidenceHelper.uploadIfNeeded(
        car.verificationEvidence,
      );
      map['verification_evidence'] = uploadedEvidence;
      if (uploadedEvidence != car.verificationEvidence) {
        await db.update(
          'corrective_actions',
          {'verification_evidence': uploadedEvidence},
          where: 'request_number = ?',
          whereArgs: [car.requestNumber],
        );
      }

      await api.postJson('/api/corrective-actions', map);
    } catch (_) {}
  }

  Future<String?> fetchNextCorrectiveActionNumber() async {
    try {
      final api = await configSync.getApiClient();
      if (!await api.checkHealth()) return null;
      final res = await api.getJson('/api/corrective-actions/next-number');
      if (res is Map && res['request_number'] != null) {
        return '${res['request_number']}';
      }
    } catch (_) {}
    return null;
  }

  Future<List<CorrectiveActionModel>> loadAllCorrectiveActionsFromServer({
    String? requesterUsername,
  }) async {
    try {
      final api = await configSync.getApiClient();
      if (!await api.checkHealth()) return const [];
      final query = (requesterUsername != null && requesterUsername.isNotEmpty)
          ? {'requester_username': requesterUsername}
          : null;
      final list = (await api.getJson(
        '/api/corrective-actions',
        query: query,
      ) as List).cast<Map<String, dynamic>>();
      return list.map(CorrectiveActionModel.fromMap).toList();
    } catch (_) {
      return const [];
    }
  }

  Future<List<AuditModel>> loadAllSavedAuditsMerged() async {
    final db = await database.database;
    final localRows = await db.query('audits', orderBy: 'id DESC');
    final byNum = <String, AuditModel>{
      for (final r in localRows)
        (r['audit_number'] as String): AuditModel.fromMap(r),
    };

    try {
      final api = await configSync.getApiClient();
      if (await api.checkHealth()) {
        final list = (await api.getJson('/api/audits') as List)
            .cast<Map<String, dynamic>>();
        for (final a in list) {
          final num = a['audit_number'] as String;
          if (!byNum.containsKey(num)) {
            byNum[num] = AuditModel.fromMap({...a, 'id': null});
          }
        }
      }
    } catch (_) {}

    return byNum.values.toList()
      ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
  }

  Future<void> _syncBundleIntoTxn(
    Transaction txn,
    int localAuditId,
    Map<String, dynamic> data,
  ) async {
    await txn.delete(
      'question_items',
      where: 'audit_id = ?',
      whereArgs: [localAuditId],
    );
    for (final raw
        in (data['items'] as List<dynamic>? ?? [])
            .cast<Map<String, dynamic>>()) {
      final itemMap = Map<String, dynamic>.from(raw)
        ..remove('id')
        ..['audit_id'] = localAuditId;
      await txn.insert('question_items', itemMap);
    }

    await txn.delete(
      'audit_reports',
      where: 'audit_id = ?',
      whereArgs: [localAuditId],
    );
    final report = data['report'];
    if (report is Map) {
      final repMap = Map<String, dynamic>.from(report)
        ..remove('id')
        ..['audit_id'] = localAuditId;
      await txn.insert('audit_reports', repMap);
    }

    await txn.delete(
      'review_notes',
      where: 'audit_id = ?',
      whereArgs: [localAuditId],
    );
    for (final raw
        in (data['review_notes'] as List<dynamic>? ?? [])
            .cast<Map<String, dynamic>>()) {
      final noteMap = Map<String, dynamic>.from(raw)
        ..remove('id')
        ..['audit_id'] = localAuditId;
      await txn.insert(
        'review_notes',
        noteMap,
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    }

    for (final raw
        in (data['corrective_actions'] as List<dynamic>? ?? [])
            .cast<Map<String, dynamic>>()) {
      final carMap = Map<String, dynamic>.from(raw)
        ..remove('id')
        ..['audit_id'] = localAuditId;
      final reqNum = carMap['request_number'];
      if (reqNum is String && reqNum.isNotEmpty) {
        final existing = await txn.query(
          'corrective_actions',
          columns: ['id', 'updated_at'],
          where: 'request_number = ?',
          whereArgs: [reqNum],
          limit: 1,
        );
        if (existing.isNotEmpty) {
          final serverUpdated = (carMap['updated_at'] as String?) ?? '';
          final localUpdated = (existing.first['updated_at'] as String?) ?? '';
          if (serverUpdated.compareTo(localUpdated) >= 0) {
            await txn.update(
              'corrective_actions',
              carMap,
              where: 'id = ?',
              whereArgs: [existing.first['id']],
            );
          }
          continue;
        }
      }
      await txn.insert(
        'corrective_actions',
        carMap,
        conflictAlgorithm: ConflictAlgorithm.ignore,
      );
    }
  }

  Future<int?> ensureAuditInLocalDbByNumber(String auditNumber) async {
    final db = await database.database;
    final existing = await db.query(
      'audits',
      columns: ['id', 'updated_at'],
      where: 'audit_number = ?',
      whereArgs: [auditNumber],
      limit: 1,
    );
    final localId = existing.isNotEmpty ? existing.first['id'] as int : null;
    final localUpdatedAt = existing.isNotEmpty
        ? (existing.first['updated_at'] as String?) ?? ''
        : '';

    try {
      final api = await configSync.getApiClient();
      if (!await api.checkHealth()) return localId;

      final encoded = Uri.encodeComponent(auditNumber);
      final data = await api.getJson(
        '/api/audits/by-number/$encoded',
      ) as Map<String, dynamic>;
      final a = data['audit'] as Map<String, dynamic>?;
      if (a == null) return localId;

      final serverUpdatedAt = (a['updated_at'] as String?) ?? '';
      if (localId != null) {
        if (serverUpdatedAt.compareTo(localUpdatedAt) > 0) {
          await db.transaction((txn) async {
            final auditMap = Map<String, dynamic>.from(a)..remove('id');
            await txn.update(
              'audits',
              auditMap,
              where: 'id = ?',
              whereArgs: [localId],
            );
            await _syncBundleIntoTxn(txn, localId, data);
          });
        }
        return localId;
      }

      return await db.transaction((txn) async {
        final auditMap = Map<String, dynamic>.from(a)..remove('id');
        final newAuditId = await txn.insert('audits', auditMap);
        await _syncBundleIntoTxn(txn, newAuditId, data);
        return newAuditId;
      });
    } catch (_) {}
    return localId;
  }

  Future<int?> ensureAuditInLocalDb(AuditModel audit) {
    return ensureAuditInLocalDbByNumber(audit.auditNumber);
  }

  Future<List<NonConformityItemSummary>> loadAllNonConformityItems() async {
    final byKey = <String, NonConformityItemSummary>{};
    final db = await database.database;

    final localRows = await db.rawQuery('''
      SELECT
        a.id AS audit_id,
        a.audit_number,
        a.department_name,
        a.process_name,
        a.process_code,
        a.auditor_name,
        a.planned_date,
        q.item_number,
        q.requirement,
        q.physical_evidence
      FROM question_items q
      INNER JOIN audits a ON a.id = q.audit_id
      WHERE q.is_compliant = 0
      ORDER BY a.department_name ASC, a.process_name ASC, q.item_number ASC
    ''');

    for (final r in localRows) {
      final auditNum = (r['audit_number'] as String?) ?? '';
      final itemNum = (r['item_number'] as int?) ?? 0;
      byKey['${auditNum}_$itemNum'] = NonConformityItemSummary(
        auditId: r['audit_id'] as int?,
        auditNumber: auditNum,
        departmentName: (r['department_name'] as String?) ?? '',
        processName: (r['process_name'] as String?) ?? '',
        processCode: (r['process_code'] as String?) ?? '',
        auditorName: (r['auditor_name'] as String?) ?? '',
        plannedDate: (r['planned_date'] as String?) ?? '',
        itemNumber: itemNum,
        requirement: (r['requirement'] as String?) ?? '',
        physicalEvidence: (r['physical_evidence'] as String?) ?? '',
      );
    }

    try {
      final api = await configSync.getApiClient();
      if (await api.checkHealth()) {
        final list = (await api.getJson('/api/non-conformities') as List)
            .cast<Map<String, dynamic>>();
        for (final r in list) {
          final auditNum = (r['audit_number'] as String?) ?? '';
          final itemNum = (r['item_number'] as int?) ?? 0;
          byKey.putIfAbsent(
            '${auditNum}_$itemNum',
            () => NonConformityItemSummary(
              auditId: null,
              auditNumber: auditNum,
              departmentName: (r['department_name'] as String?) ?? '',
              processName: (r['process_name'] as String?) ?? '',
              processCode: (r['process_code'] as String?) ?? '',
              auditorName: (r['auditor_name'] as String?) ?? '',
              plannedDate: (r['planned_date'] as String?) ?? '',
              itemNumber: itemNum,
              requirement: (r['requirement'] as String?) ?? '',
              physicalEvidence: (r['physical_evidence'] as String?) ?? '',
            ),
          );
        }
      }
    } catch (_) {}

    return byKey.values.toList();
  }
}
