import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';
import 'package:sqlite3/sqlite3.dart';

import 'json_helpers.dart';

void mountAuditRoutes(Router router, Database db) {
  // List all audits (with summary counts)
  router.get('/api/audits', (Request req) {
    final rows = rowsToList(
      db.select('''
      SELECT a.*,
        (SELECT COUNT(*) FROM question_items q WHERE q.audit_id = a.id) AS questions_count,
        (SELECT COUNT(*) FROM question_items q WHERE q.audit_id = a.id AND q.is_compliant = 0) AS non_conformities_count,
        (SELECT COUNT(*) FROM audit_reports r WHERE r.audit_id = a.id) AS has_report
      FROM audits a
      ORDER BY a.updated_at DESC
    '''),
    );
    return jsonOk(rows);
  });

  // Locked processes (status in ['تحت الانتظار', 'تمت الموافقة', 'مكتملة'])
  router.get('/api/audits/locked', (Request req) {
    final rows = rowsToList(
      db.select('''
      SELECT process_id, auditor_name, auditor_username, audit_number, status
      FROM audits
      WHERE status IN ('تحت الانتظار', 'تمت الموافقة', 'مكتملة')
        AND process_id > 0
    '''),
    );
    return jsonOk(rows);
  });

  // All non-conformity items across all audits
  router.get('/api/non-conformities', (Request req) {
    final rows = rowsToList(
      db.select('''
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
    '''),
    );
    return jsonOk(rows);
  });

  // Get full audit bundle by audit_number
  router.get('/api/audits/by-number/<auditNumber>', (
    Request req,
    String auditNumber,
  ) {
    final decoded = Uri.decodeComponent(auditNumber);
    final audits = db.select(
      'SELECT * FROM audits WHERE audit_number = ? LIMIT 1',
      [decoded],
    );
    if (audits.isEmpty) {
      return jsonError('المراجعة غير موجودة', statusCode: 404);
    }
    final audit = Map<String, dynamic>.from(audits.first);
    final auditId = audit['id'] as int;

    final items = rowsToList(
      db.select(
        'SELECT * FROM question_items WHERE audit_id = ? ORDER BY item_number ASC',
        [auditId],
      ),
    );
    final reports = rowsToList(
      db.select('SELECT * FROM audit_reports WHERE audit_id = ? LIMIT 1', [
        auditId,
      ]),
    );
    final cars = rowsToList(
      db.select('SELECT * FROM corrective_actions WHERE audit_id = ?', [
        auditId,
      ]),
    );
    final notes = rowsToList(
      db.select('SELECT * FROM review_notes WHERE audit_id = ?', [auditId]),
    );

    return jsonOk({
      'audit': audit,
      'items': items,
      'report': reports.isNotEmpty ? reports.first : null,
      'corrective_actions': cars,
      'review_notes': notes,
    });
  });

  // Upsert full audit bundle (audit + items + report + review_notes)
  router.post('/api/audits/sync', (Request req) async {
    final body = await readJsonBody(req);
    final audit = (body['audit'] as Map?)?.cast<String, dynamic>();
    if (audit == null) return jsonError('بيانات المراجعة مفقودة');

    final auditNumber = (audit['audit_number'] as String? ?? '').trim();
    if (auditNumber.isEmpty) return jsonError('رقم المراجعة مطلوب');

    db.execute('BEGIN TRANSACTION');
    try {
      final existing = db.select(
        'SELECT id FROM audits WHERE audit_number = ? LIMIT 1',
        [auditNumber],
      );
      int serverAuditId;
      if (existing.isEmpty) {
        db.execute(
          '''
          INSERT INTO audits (
            audit_number, auditor_id, auditor_name, auditor_username,
            department_id, department_name, process_id, process_name, process_code,
            planned_date, actual_date, auditee_name, status, audit_cycle, sync_status,
            form_code, form_date, form_retention, created_at, updated_at
          ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, 'synced', ?, ?, ?, ?, ?)
        ''',
          [
            auditNumber,
            audit['auditor_id'] ?? 0,
            audit['auditor_name'] ?? '',
            audit['auditor_username'] ?? '',
            audit['department_id'] ?? 0,
            audit['department_name'] ?? '',
            audit['process_id'] ?? 0,
            audit['process_name'] ?? '',
            audit['process_code'] ?? '',
            audit['planned_date'] ?? '',
            audit['actual_date'] ?? '',
            audit['auditee_name'] ?? '',
            audit['status'] ?? 'قيد التنفيذ',
            audit['audit_cycle'] ?? '2026-H1',
            audit['form_code'] ?? 'QSE:04 / F: 06',
            audit['form_date'] ?? '18/8/2018',
            audit['form_retention'] ?? '1 year',
            audit['created_at'] ?? DateTime.now().toIso8601String(),
            audit['updated_at'] ?? DateTime.now().toIso8601String(),
          ],
        );
        serverAuditId = db.lastInsertRowId;
      } else {
        serverAuditId = existing.first['id'] as int;
        db.execute(
          '''
          UPDATE audits SET
            auditor_id = ?, auditor_name = ?, auditor_username = ?,
            department_id = ?, department_name = ?, process_id = ?,
            process_name = ?, process_code = ?, planned_date = ?, actual_date = ?,
            auditee_name = ?, status = ?, audit_cycle = ?, sync_status = 'synced',
            form_code = ?, form_date = ?, form_retention = ?, updated_at = ?
          WHERE id = ?
        ''',
          [
            audit['auditor_id'] ?? 0,
            audit['auditor_name'] ?? '',
            audit['auditor_username'] ?? '',
            audit['department_id'] ?? 0,
            audit['department_name'] ?? '',
            audit['process_id'] ?? 0,
            audit['process_name'] ?? '',
            audit['process_code'] ?? '',
            audit['planned_date'] ?? '',
            audit['actual_date'] ?? '',
            audit['auditee_name'] ?? '',
            audit['status'] ?? 'قيد التنفيذ',
            audit['audit_cycle'] ?? '2026-H1',
            audit['form_code'] ?? 'QSE:04 / F: 06',
            audit['form_date'] ?? '18/8/2018',
            audit['form_retention'] ?? '1 year',
            audit['updated_at'] ?? DateTime.now().toIso8601String(),
            serverAuditId,
          ],
        );
      }

      if (body['items'] is List) {
        db.execute('DELETE FROM question_items WHERE audit_id = ?', [
          serverAuditId,
        ]);
        final itemStmt = db.prepare('''
          INSERT INTO question_items (audit_id, item_number, requirement, is_compliant, physical_evidence)
          VALUES (?, ?, ?, ?, ?)
        ''');
        for (final raw in (body['items'] as List)) {
          final item = (raw as Map).cast<String, dynamic>();
          itemStmt.execute([
            serverAuditId,
            item['item_number'] ?? 0,
            item['requirement'] ?? '',
            item['is_compliant'],
            item['physical_evidence'] ?? '',
          ]);
        }
        itemStmt.dispose();
      }

      if (body['report'] is Map) {
        final rep = (body['report'] as Map).cast<String, dynamic>();
        db.execute(
          '''
          INSERT INTO audit_reports (
            audit_id, form_code, form_date, form_retention, audit_number, audit_date,
            process_name, department_name, audit_team, opening_attendees, closing_attendees,
            process_owner, process_owner_title, non_conformities_count, summary,
            positive_notes, strengths, improvement_opportunities, updated_at
          ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
          ON CONFLICT(audit_id) DO UPDATE SET
            form_code = excluded.form_code,
            form_date = excluded.form_date,
            form_retention = excluded.form_retention,
            audit_number = excluded.audit_number,
            audit_date = excluded.audit_date,
            process_name = excluded.process_name,
            department_name = excluded.department_name,
            audit_team = excluded.audit_team,
            opening_attendees = excluded.opening_attendees,
            closing_attendees = excluded.closing_attendees,
            process_owner = excluded.process_owner,
            process_owner_title = excluded.process_owner_title,
            non_conformities_count = excluded.non_conformities_count,
            summary = excluded.summary,
            positive_notes = excluded.positive_notes,
            strengths = excluded.strengths,
            improvement_opportunities = excluded.improvement_opportunities,
            updated_at = excluded.updated_at
        ''',
          [
            serverAuditId,
            rep['form_code'] ?? 'QSE:04 / F: 10',
            rep['form_date'] ?? '18/8/2018',
            rep['form_retention'] ?? '2 years',
            rep['audit_number'] ?? auditNumber,
            rep['audit_date'] ?? '',
            rep['process_name'] ?? '',
            rep['department_name'] ?? '',
            rep['audit_team'] ?? '',
            rep['opening_attendees'] ?? '',
            rep['closing_attendees'] ?? '',
            rep['process_owner'] ?? '',
            rep['process_owner_title'] ?? '',
            rep['non_conformities_count'] ?? 0,
            rep['summary'] ?? '',
            rep['positive_notes'] ?? '',
            rep['strengths'] ?? '',
            rep['improvement_opportunities'] ?? '',
            rep['updated_at'] ?? DateTime.now().toIso8601String(),
          ],
        );
      }

      if (body['review_notes'] is List) {
        db.execute('DELETE FROM review_notes WHERE audit_id = ?', [
          serverAuditId,
        ]);
        final noteStmt = db.prepare('''
          INSERT INTO review_notes (audit_id, audit_number, page_type, field_key, field_label, note, author_name, created_at)
          VALUES (?, ?, ?, ?, ?, ?, ?, ?)
        ''');
        for (final raw in (body['review_notes'] as List)) {
          final n = (raw as Map).cast<String, dynamic>();
          noteStmt.execute([
            serverAuditId,
            auditNumber,
            n['page_type'] ?? '',
            n['field_key'] ?? '',
            n['field_label'] ?? '',
            n['note'] ?? '',
            n['author_name'] ?? '',
            n['created_at'] ?? DateTime.now().toIso8601String(),
          ]);
        }
        noteStmt.dispose();
      }

      db.execute('COMMIT');
      return jsonOk({'ok': true, 'server_audit_id': serverAuditId});
    } catch (e) {
      db.execute('ROLLBACK');
      return jsonError(
        'خطأ أثناء حفظ المراجعة على السيرفر: $e',
        statusCode: 500,
      );
    }
  });
}
