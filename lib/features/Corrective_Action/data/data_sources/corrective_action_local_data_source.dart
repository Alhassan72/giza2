import 'dart:async';

import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../../../../core/database/app_database.dart';
import '../../../../core/sync/server_sync_service.dart';
import '../../domain/entities/corrective_action_entity.dart';
import '../models/corrective_action_model.dart';

abstract class CorrectiveActionLocalDataSource {
  Future<List<CorrectiveActionModel>> getAllRequests({
    String? requesterUsername,
    bool isManager = false,
  });

  Future<CorrectiveActionModel> createDraft({
    int? auditId,
    String? auditNumber,
    String? requesterName,
    String? requesterUsername,
    String? initialDescription,
  });

  Future<CorrectiveActionModel> saveRequest(CorrectiveActionEntity entity);
}

class CorrectiveActionLocalDataSourceImpl
    implements CorrectiveActionLocalDataSource {
  final AppDatabase database;
  final ServerSyncService? syncService;

  const CorrectiveActionLocalDataSourceImpl(this.database, [this.syncService]);

  int _compareRequestNumbers(String a, String b) {
    final ai = int.tryParse(a);
    final bi = int.tryParse(b);
    if (ai != null && bi != null) return bi.compareTo(ai);
    return b.compareTo(a);
  }

  Future<void> _importServerRequests(
    Database db,
    List<CorrectiveActionModel> serverList,
  ) async {
    for (final car in serverList) {
      final reqNum = car.requestNumber.trim();
      if (reqNum.isEmpty) continue;

      int? localAuditId;
      final auditNo = car.sourceInternalAuditNo.trim();
      if (auditNo.isNotEmpty) {
        final auditRows = await db.query(
          'audits',
          columns: ['id'],
          where: 'audit_number = ?',
          whereArgs: [auditNo],
          limit: 1,
        );
        if (auditRows.isNotEmpty) {
          localAuditId = auditRows.first['id'] as int;
        }
      }

      final existing = await db.query(
        'corrective_actions',
        columns: ['id', 'updated_at', 'audit_id'],
        where: 'request_number = ?',
        whereArgs: [reqNum],
        limit: 1,
      );

      final map = car.toMap()..remove('id');
      if (localAuditId != null) {
        map['audit_id'] = localAuditId;
      } else if (existing.isNotEmpty) {
        map['audit_id'] = existing.first['audit_id'];
      } else {
        map['audit_id'] = null;
      }

      if (existing.isEmpty) {
        await db.insert('corrective_actions', map);
        continue;
      }

      final localUpdated = (existing.first['updated_at'] as String?) ?? '';
      if (car.updatedAt.compareTo(localUpdated) >= 0) {
        await db.update(
          'corrective_actions',
          map,
          where: 'id = ?',
          whereArgs: [existing.first['id']],
        );
      }
    }
  }

  @override
  Future<List<CorrectiveActionModel>> getAllRequests({
    String? requesterUsername,
    bool isManager = false,
  }) async {
    final db = await database.database;
    final serverList =
        await syncService?.loadAllCorrectiveActionsFromServer(
          requesterUsername: isManager ? null : requesterUsername,
        ) ??
        const <CorrectiveActionModel>[];
    if (serverList.isNotEmpty) {
      await _importServerRequests(db, serverList);
    }

    final rows =
        isManager || requesterUsername == null || requesterUsername.isEmpty
        ? await db.query('corrective_actions', orderBy: 'id DESC')
        : await db.query(
            'corrective_actions',
            where: 'requester_username = ?',
            whereArgs: [requesterUsername],
            orderBy: 'id DESC',
          );
    final list = rows.map(CorrectiveActionModel.fromMap).toList();
    list.sort(
      (a, b) => _compareRequestNumbers(a.requestNumber, b.requestNumber),
    );
    return list;
  }

  @override
  Future<CorrectiveActionModel> createDraft({
    int? auditId,
    String? auditNumber,
    String? requesterName,
    String? requesterUsername,
    String? initialDescription,
  }) async {
    final db = await database.database;
    final serverNext = await syncService?.fetchNextCorrectiveActionNumber();
    String seq;
    if (serverNext != null && serverNext.trim().isNotEmpty) {
      seq = serverNext.trim();
    } else {
      final maxRows = await db.rawQuery(
        "SELECT MAX(CAST(request_number AS INTEGER)) AS max_num FROM corrective_actions WHERE request_number GLOB '[0-9]*'",
      );
      final maxNum = (maxRows.first['max_num'] as int?) ?? 0;
      seq = '${maxNum >= 1001 ? maxNum + 1 : 1001}';
    }
    final now = DateTime.now();
    final today =
        '${now.year}/${now.month.toString().padLeft(2, '0')}/${now.day.toString().padLeft(2, '0')}';
    final nowIso = now.toIso8601String();

    final draft = CorrectiveActionModel(
      auditId: auditId,
      requestNumber: seq,
      requestDate: today,
      sourceInternalAudit: auditId != null,
      sourceInternalAuditNo: auditNumber ?? '',
      nonConformityDescription: initialDescription ?? '',
      requesterName: requesterName ?? '',
      requesterUsername: requesterUsername ?? '',
      createdAt: nowIso,
      updatedAt: nowIso,
    );

    final id = await db.insert('corrective_actions', draft.toMap());
    final saved = CorrectiveActionModel.fromEntity(draft.copyWith(id: id));
    _schedulePush(saved);
    return saved;
  }

  @override
  Future<CorrectiveActionModel> saveRequest(
    CorrectiveActionEntity entity,
  ) async {
    final db = await database.database;
    final nowIso = DateTime.now().toIso8601String();
    final model = CorrectiveActionModel.fromEntity(
      entity.copyWith(updatedAt: nowIso),
    );

    if (model.id == null) {
      final id = await db.insert('corrective_actions', model.toMap());
      final saved = CorrectiveActionModel.fromEntity(model.copyWith(id: id));
      _schedulePush(saved);
      return saved;
    }

    final changed = await db.update(
      'corrective_actions',
      model.toMap(),
      where: 'id = ?',
      whereArgs: [model.id],
    );
    if (changed == 0) {
      final map = model.toMap()..remove('id');
      final id = await db.insert('corrective_actions', map);
      final saved = CorrectiveActionModel.fromEntity(model.copyWith(id: id));
      _schedulePush(saved);
      return saved;
    }
    _schedulePush(model);
    return model;
  }

  void _schedulePush(CorrectiveActionModel saved) {
    final sync = syncService;
    if (sync == null) return;
    unawaited(() async {
      if (saved.auditId != null) {
        await sync.pushAuditToServer(saved.auditId!);
      }
      await sync.pushCorrectiveActionToServer(saved);
    }());
  }
}
