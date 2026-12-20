import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../../features/Audit_Report/data/models/audit_report_model.dart';
import '../../features/Corrective_Action/data/models/corrective_action_model.dart';
import '../../features/List_of_questions/data/models/audit_model.dart';
import '../../features/List_of_questions/data/models/question_item_model.dart';
import '../database/app_database.dart';
import '../utils/arabic_pdf_service.dart';
import 'server_config_sync.dart';
import 'server_sync_models.dart';

class ServerAuditSync {
  final AppDatabase database;
  final ServerConfigSync configSync;

  const ServerAuditSync(this.database, this.configSync);

  static final RegExp _yearRegex = RegExp(r'\b(19|20)\d{2}\b');

  /// Extracts a 4-digit year from a date string (e.g. `15/08/2026` or `2026/08/15`).
  static String extractYear(String? dateStr, {String? fallbackDate}) {
    for (final candidate in [dateStr, fallbackDate]) {
      if (candidate == null || candidate.trim().isEmpty) continue;
      final match = _yearRegex.firstMatch(candidate);
      if (match != null) return match.group(0)!;
    }
    return DateTime.now().year.toString();
  }

  Future<List<Directory>> _collectSubDirs(
    String serverPath,
    String subFolder,
  ) async {
    final dirs = <Directory>[];
    final root = Directory(serverPath);
    if (!await root.exists()) return dirs;

    // Year-based folders: GizaAuditsServer/<year>/<subFolder>
    await for (final entity in root.list()) {
      if (entity is Directory) {
        final name = p.basename(entity.path);
        if (RegExp(r'^\d{4}$').hasMatch(name)) {
          final target = Directory(p.join(entity.path, subFolder));
          if (await target.exists()) dirs.add(target);
        }
      }
    }

    // Legacy root folder: GizaAuditsServer/<subFolder>
    final legacy = Directory(p.join(serverPath, subFolder));
    if (await legacy.exists()) dirs.add(legacy);
    return dirs;
  }

  Future<void> pushAuditToServer(int auditId) async {
    try {
      final serverPath = await configSync.getServerPath();
      if (!await configSync.testConnection(serverPath)) return;

      final db = await database.database;
      final auditRows = await db.query(
        'audits',
        where: 'id = ?',
        whereArgs: [auditId],
        limit: 1,
      );
      if (auditRows.isEmpty) return;

      final audit = AuditModel.fromMap(auditRows.first);

      final itemRows = await db.query(
        'question_items',
        where: 'audit_id = ?',
        whereArgs: [auditId],
        orderBy: 'item_number ASC',
      );
      final items = itemRows.map(QuestionItemModel.fromMap).toList();
      final reportRows = await db.query(
        'audit_reports',
        where: 'audit_id = ?',
        whereArgs: [auditId],
        limit: 1,
      );
      final report = reportRows.isNotEmpty
          ? AuditReportModel.fromMap(reportRows.first)
          : null;
      final carRows = await db.query(
        'corrective_actions',
        where: 'audit_id = ?',
        whereArgs: [auditId],
      );
      final cars = carRows.map(CorrectiveActionModel.fromMap).toList();
      final noteRows = await db.query(
        'review_notes',
        where: 'audit_id = ?',
        whereArgs: [auditId],
      );

      final pdfDir = Directory(
        p.join(serverPath, 'pdfs', audit.auditNumber),
      );
      await pdfDir.create(recursive: true);

      final f06Path = p.join(pdfDir.path, 'QSE04_F06.pdf');
      await File(f06Path).writeAsBytes(
        await ArabicPdfService.generateChecklistPdf(audit: audit, items: items),
        flush: true,
      );

      String? f10Path;
      if (report != null) {
        f10Path = p.join(pdfDir.path, 'QSE04_F10.pdf');
        await File(f10Path).writeAsBytes(
          await ArabicPdfService.generateAuditReportPdf(
            audit: audit,
            report: report,
          ),
          flush: true,
        );
      }

      String? carPath;
      if (cars.isNotEmpty) {
        carPath = p.join(
          pdfDir.path,
          'QSE03_F01_${cars.first.requestNumber}.pdf',
        );
        await File(carPath).writeAsBytes(
          await ArabicPdfService.generateCorrectiveActionPdf(
            request: cars.first,
          ),
          flush: true,
        );
      }

      final username = audit.auditorUsername.isNotEmpty
          ? audit.auditorUsername
          : 'user_${audit.auditorId}';

      final auditsDir = Directory(p.join(serverPath, 'audits'));
      await auditsDir.create(recursive: true);

      final payload = {
        'audit': audit.toMap(),
        'questions_count': items.length,
        'non_conformities_count': items
            .where((i) => i.isCompliant == false)
            .length,
        'has_report': report != null,
        'checklist_pdf': f06Path,
        'report_pdf': f10Path,
        'car_pdf': carPath,
        'items': itemRows,
        'report': reportRows.isNotEmpty ? reportRows.first : null,
        'corrective_actions': carRows,
        'review_notes': noteRows,
      };

      await File(
        p.join(auditsDir.path, '${username}_${audit.auditNumber}.json'),
      ).writeAsString(jsonEncode(payload), flush: true);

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

  static const Set<String> _lockingStatuses = {
    'تحت الانتظار',
    'تمت الموافقة',
    'مكتملة',
  };

  /// Locks processes whose audit status is pending approval (`تحت الانتظار`)
  /// or approved/closed (`تمت الموافقة` / `مكتملة`).
  Future<Map<int, LockedProcessInfo>> getLockedProcessesForCurrentCycle({
    String? targetYear,
  }) async {
    final locked = <int, LockedProcessInfo>{};

    final db = await database.database;
    for (final row in await db.query('audits')) {
      final pid = row['process_id'] as int?;
      final status = (row['status'] as String?) ?? '';
      if (pid == null || pid <= 0) continue;
      if (_lockingStatuses.contains(status)) {
        _putLock(locked, row);
      }
    }

    try {
      final serverPath = await configSync.getServerPath();
      for (final dir in await _collectSubDirs(serverPath, 'audits')) {
        await for (final entity in dir.list()) {
          if (entity is File && entity.path.endsWith('.json')) {
            final data =
                jsonDecode(await entity.readAsString()) as Map<String, dynamic>;
            final auditMap = data['audit'] as Map<String, dynamic>?;
            if (auditMap == null) continue;
            final pid = auditMap['process_id'] as int?;
            final status = (auditMap['status'] as String?) ?? '';
            if (pid == null || pid <= 0) continue;
            if (_lockingStatuses.contains(status)) {
              _putLock(locked, auditMap);
            }
          }
        }
      }
    } catch (_) {}

    return locked;
  }

  void _putLock(Map<int, LockedProcessInfo> map, Map<String, dynamic> a) {
    final pid = a['process_id'] as int;
    map[pid] = LockedProcessInfo(
      processId: pid,
      auditorName: a['auditor_name'] as String,
      auditorUsername: (a['auditor_username'] as String?) ?? '',
      auditNumber: a['audit_number'] as String,
      status: a['status'] as String,
    );
  }

  Future<List<ServerAuditSummary>> loadAllAuditsForManager() async {
    final byNumber = <String, ServerAuditSummary>{};
    try {
      final serverPath = await configSync.getServerPath();
      for (final dir in await _collectSubDirs(serverPath, 'audits')) {
        await for (final entity in dir.list()) {
          if (entity is File && entity.path.endsWith('.json')) {
            final data =
                jsonDecode(await entity.readAsString()) as Map<String, dynamic>;
            final a = data['audit'] as Map<String, dynamic>?;
            if (a == null) continue;
            final num = a['audit_number'] as String;
            byNumber[num] = ServerAuditSummary(
              auditNumber: num,
              auditorName: a['auditor_name'] as String,
              auditorUsername: (a['auditor_username'] as String?) ?? '',
              departmentName: a['department_name'] as String,
              processName: a['process_name'] as String,
              processCode: a['process_code'] as String,
              plannedDate: a['planned_date'] as String,
              status: a['status'] as String,
              auditCycle:
                  (a['audit_cycle'] as String?) ??
                  ServerConfigSync.defaultCycle,
              updatedAt: a['updated_at'] as String,
              questionsCount: (data['questions_count'] as int?) ?? 0,
              hasReport: (data['has_report'] as bool?) ?? false,
              nonConformitiesCount:
                  (data['non_conformities_count'] as int?) ?? 0,
              checklistPdfPath: data['checklist_pdf'] as String?,
              reportPdfPath: data['report_pdf'] as String?,
              carPdfPath: data['car_pdf'] as String?,
            );
          }
        }
      }
    } catch (_) {}

    return byNumber.values.toList()
      ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
  }

  Future<void> pushCorrectiveActionToServer(CorrectiveActionModel car) async {
    try {
      final serverPath = await configSync.getServerPath();
      if (!await configSync.testConnection(serverPath)) return;

      final carsDir = Directory(p.join(serverPath, 'cars'));
      await carsDir.create(recursive: true);

      final userKey = car.requesterUsername.isNotEmpty
          ? car.requesterUsername
          : 'user';
      final file = File(
        p.join(carsDir.path, '${userKey}_${car.requestNumber}.json'),
      );
      await file.writeAsString(jsonEncode(car.toMap()), flush: true);
    } catch (_) {}
  }

  Future<List<CorrectiveActionModel>>
  loadAllCorrectiveActionsFromServer() async {
    final byReqNum = <String, CorrectiveActionModel>{};
    try {
      final serverPath = await configSync.getServerPath();
      for (final dir in await _collectSubDirs(serverPath, 'cars')) {
        await for (final entity in dir.list()) {
          if (entity is File && entity.path.endsWith('.json')) {
            final data =
                jsonDecode(await entity.readAsString()) as Map<String, dynamic>;
            final model = CorrectiveActionModel.fromMap(data);
            byReqNum[model.requestNumber] = model;
          }
        }
      }
    } catch (_) {}
    final list = byReqNum.values.toList()
      ..sort((a, b) => b.requestNumber.compareTo(a.requestNumber));
    return list;
  }

  Future<List<AuditModel>> loadAllSavedAuditsMerged() async {
    final db = await database.database;
    final localRows = await db.query('audits', orderBy: 'id DESC');
    final byNum = <String, AuditModel>{
      for (final r in localRows)
        (r['audit_number'] as String): AuditModel.fromMap(r),
    };

    try {
      final serverPath = await configSync.getServerPath();
      for (final dir in await _collectSubDirs(serverPath, 'audits')) {
        await for (final entity in dir.list()) {
          if (entity is File && entity.path.endsWith('.json')) {
            final data =
                jsonDecode(await entity.readAsString()) as Map<String, dynamic>;
            final a = data['audit'] as Map<String, dynamic>?;
            if (a == null) continue;
            final num = a['audit_number'] as String;
            if (!byNum.containsKey(num)) {
              byNum[num] = AuditModel.fromMap({...a, 'id': null});
            }
          }
        }
      }
    } catch (_) {}

    final list = byNum.values.toList()
      ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    return list;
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
    final localId =
        existing.isNotEmpty ? existing.first['id'] as int : null;
    final localUpdatedAt =
        existing.isNotEmpty ? (existing.first['updated_at'] as String?) ?? '' : '';

    try {
      final serverPath = await configSync.getServerPath();
      for (final dir in await _collectSubDirs(serverPath, 'audits')) {
        await for (final entity in dir.list()) {
          if (entity is File && entity.path.endsWith('.json')) {
            final data =
                jsonDecode(await entity.readAsString()) as Map<String, dynamic>;
            final a = data['audit'] as Map<String, dynamic>?;
            if (a == null || a['audit_number'] != auditNumber) continue;

            final serverUpdatedAt = (a['updated_at'] as String?) ?? '';
            if (localId != null) {
              // Sync review_notes and status if server copy is newer or equal
              if (serverUpdatedAt.compareTo(localUpdatedAt) >= 0) {
                await db.transaction((txn) async {
                  await txn.update(
                    'audits',
                    {
                      'status': a['status'],
                      'updated_at': serverUpdatedAt,
                    },
                    where: 'id = ?',
                    whereArgs: [localId],
                  );
                  await txn.delete(
                    'review_notes',
                    where: 'audit_id = ?',
                    whereArgs: [localId],
                  );
                  final notes =
                      (data['review_notes'] as List<dynamic>? ?? [])
                          .cast<Map<String, dynamic>>();
                  for (final n in notes) {
                    final noteMap = Map<String, dynamic>.from(n)
                      ..remove('id')
                      ..['audit_id'] = localId;
                    await txn.insert(
                      'review_notes',
                      noteMap,
                      conflictAlgorithm: ConflictAlgorithm.replace,
                    );
                  }
                });
              }
              return localId;
            }

            return await db.transaction((txn) async {
              final auditMap = Map<String, dynamic>.from(a)..remove('id');
              final newAuditId = await txn.insert('audits', auditMap);

              final items = (data['items'] as List<dynamic>? ?? [])
                  .cast<Map<String, dynamic>>();
              for (final item in items) {
                final itemMap = Map<String, dynamic>.from(item)
                  ..remove('id')
                  ..['audit_id'] = newAuditId;
                await txn.insert('question_items', itemMap);
              }

              final report = data['report'] as Map<String, dynamic>?;
              if (report != null) {
                final repMap = Map<String, dynamic>.from(report)
                  ..remove('id')
                  ..['audit_id'] = newAuditId;
                await txn.insert('audit_reports', repMap);
              }

              final cars = (data['corrective_actions'] as List<dynamic>? ?? [])
                  .cast<Map<String, dynamic>>();
              for (final car in cars) {
                final carMap = Map<String, dynamic>.from(car)
                  ..remove('id')
                  ..['audit_id'] = newAuditId;
                await txn.insert(
                  'corrective_actions',
                  carMap,
                  conflictAlgorithm: ConflictAlgorithm.ignore,
                );
              }

              final notes = (data['review_notes'] as List<dynamic>? ?? [])
                  .cast<Map<String, dynamic>>();
              for (final n in notes) {
                final noteMap = Map<String, dynamic>.from(n)
                  ..remove('id')
                  ..['audit_id'] = newAuditId;
                await txn.insert(
                  'review_notes',
                  noteMap,
                  conflictAlgorithm: ConflictAlgorithm.replace,
                );
              }
              return newAuditId;
            });
          }
        }
      }
    } catch (_) {}
    return localId;
  }

  Future<int?> ensureAuditInLocalDb(AuditModel audit) async {
    return ensureAuditInLocalDbByNumber(audit.auditNumber);
  }

  /// Loads all non-compliant question items (`is_compliant == 0`) across
  /// local SQLite and synced server audits.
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
      final serverPath = await configSync.getServerPath();
      for (final dir in await _collectSubDirs(serverPath, 'audits')) {
        await for (final entity in dir.list()) {
          if (entity is File && entity.path.endsWith('.json')) {
            final data =
                jsonDecode(await entity.readAsString()) as Map<String, dynamic>;
            final a = data['audit'] as Map<String, dynamic>?;
            if (a == null) continue;
            final auditNum = (a['audit_number'] as String?) ?? '';
            final items = (data['items'] as List<dynamic>? ?? [])
                .cast<Map<String, dynamic>>();
            for (final item in items) {
              if (item['is_compliant'] != 0) continue;
              final itemNum = (item['item_number'] as int?) ?? 0;
              final key = '${auditNum}_$itemNum';
              byKey.putIfAbsent(
                key,
                () => NonConformityItemSummary(
                  auditId: null,
                  auditNumber: auditNum,
                  departmentName: (a['department_name'] as String?) ?? '',
                  processName: (a['process_name'] as String?) ?? '',
                  processCode: (a['process_code'] as String?) ?? '',
                  auditorName: (a['auditor_name'] as String?) ?? '',
                  plannedDate: (a['planned_date'] as String?) ?? '',
                  itemNumber: itemNum,
                  requirement: (item['requirement'] as String?) ?? '',
                  physicalEvidence: (item['physical_evidence'] as String?) ?? '',
                ),
              );
            }
          }
        }
      }
    } catch (_) {}

    return byKey.values.toList();
  }
}
