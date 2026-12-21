import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';
import 'package:sqlite3/sqlite3.dart';

import 'json_helpers.dart';

void mountCarAndNotificationRoutes(Router router, Database db) {
  // Corrective Actions
  router.get('/api/corrective-actions/next-number', (Request req) {
    final rows = db.select(
      "SELECT MAX(CAST(request_number AS INTEGER)) AS max_num FROM corrective_actions WHERE request_number GLOB '[0-9]*'",
    );
    final maxNum = (rows.first['max_num'] as int?) ?? 0;
    final next = maxNum >= 1001 ? maxNum + 1 : 1001;
    return jsonOk({'request_number': '$next'});
  });

  router.get('/api/corrective-actions', (Request req) {
    final requester = req.url.queryParameters['requester_username'] ?? '';
    final rows = requester.isEmpty
        ? db.select(
            'SELECT * FROM corrective_actions ORDER BY CAST(request_number AS INTEGER) DESC, request_number DESC',
          )
        : db.select(
            'SELECT * FROM corrective_actions WHERE requester_username = ? ORDER BY CAST(request_number AS INTEGER) DESC, request_number DESC',
            [requester],
          );
    return jsonOk(rowsToList(rows));
  });

  router.post('/api/corrective-actions', (Request req) async {
    final c = await readJsonBody(req);
    final reqNum = (c['request_number'] as String? ?? '').trim();
    if (reqNum.isEmpty) return jsonError('رقم الطلب مطلوب');

    int? resolvedAuditId;
    final rawAuditId = c['audit_id'];
    if (rawAuditId is int) {
      resolvedAuditId = rawAuditId;
    } else if (rawAuditId != null) {
      resolvedAuditId = int.tryParse('$rawAuditId');
    }
    final auditNumber = (c['audit_number'] as String? ?? '').trim();
    if (auditNumber.isNotEmpty) {
      final auditRows = db.select(
        'SELECT id FROM audits WHERE audit_number = ? LIMIT 1',
        [auditNumber],
      );
      resolvedAuditId = auditRows.isNotEmpty
          ? auditRows.first['id'] as int
          : null;
    } else if (resolvedAuditId != null) {
      final exists = db.select('SELECT id FROM audits WHERE id = ? LIMIT 1', [
        resolvedAuditId,
      ]);
      if (exists.isEmpty) resolvedAuditId = null;
    }

    db.execute(
      '''
      INSERT INTO corrective_actions (
        audit_id, request_number, request_date,
        source_internal_audit, source_internal_audit_no,
        source_customer_complaints, source_customer_complaints_no,
        source_management_review, source_management_review_no,
        source_work_env, source_non_conforming, source_employee_notes,
        non_conformity_description, requester_name, requester_username, requester_signature,
        immediate_action, root_cause, corrective_action_taken,
        responsible_person, responsible_signature, expected_date,
        followup_date_1, followup_date_2, followup_status, completion_date,
        followup_person, verification_evidence, manager_opinion, closing_date,
        manager_signature, notes, form_code, form_date, form_retention,
        created_at, updated_at
      ) VALUES (
        ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?,
        ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?
      )
      ON CONFLICT(request_number) DO UPDATE SET
        audit_id = excluded.audit_id,
        request_date = excluded.request_date,
        source_internal_audit = excluded.source_internal_audit,
        source_internal_audit_no = excluded.source_internal_audit_no,
        source_customer_complaints = excluded.source_customer_complaints,
        source_customer_complaints_no = excluded.source_customer_complaints_no,
        source_management_review = excluded.source_management_review,
        source_management_review_no = excluded.source_management_review_no,
        source_work_env = excluded.source_work_env,
        source_non_conforming = excluded.source_non_conforming,
        source_employee_notes = excluded.source_employee_notes,
        non_conformity_description = excluded.non_conformity_description,
        requester_name = excluded.requester_name,
        requester_username = excluded.requester_username,
        requester_signature = excluded.requester_signature,
        immediate_action = excluded.immediate_action,
        root_cause = excluded.root_cause,
        corrective_action_taken = excluded.corrective_action_taken,
        responsible_person = excluded.responsible_person,
        responsible_signature = excluded.responsible_signature,
        expected_date = excluded.expected_date,
        followup_date_1 = excluded.followup_date_1,
        followup_date_2 = excluded.followup_date_2,
        followup_status = excluded.followup_status,
        completion_date = excluded.completion_date,
        followup_person = excluded.followup_person,
        verification_evidence = excluded.verification_evidence,
        manager_opinion = excluded.manager_opinion,
        closing_date = excluded.closing_date,
        manager_signature = excluded.manager_signature,
        notes = excluded.notes,
        updated_at = excluded.updated_at
    ''',
      [
        resolvedAuditId,
        reqNum,
        c['request_date'] ?? '',
        c['source_internal_audit'] ?? 0,
        c['source_internal_audit_no'] ?? '',
        c['source_customer_complaints'] ?? 0,
        c['source_customer_complaints_no'] ?? '',
        c['source_management_review'] ?? 0,
        c['source_management_review_no'] ?? '',
        c['source_work_env'] ?? 0,
        c['source_non_conforming'] ?? 0,
        c['source_employee_notes'] ?? 0,
        c['non_conformity_description'] ?? '',
        c['requester_name'] ?? '',
        c['requester_username'] ?? '',
        c['requester_signature'] ?? '',
        c['immediate_action'] ?? '',
        c['root_cause'] ?? '',
        c['corrective_action_taken'] ?? '',
        c['responsible_person'] ?? '',
        c['responsible_signature'] ?? '',
        c['expected_date'] ?? '',
        c['followup_date_1'] ?? '',
        c['followup_date_2'] ?? '',
        c['followup_status'] ?? '',
        c['completion_date'] ?? '',
        c['followup_person'] ?? '',
        c['verification_evidence'] ?? '',
        c['manager_opinion'] ?? '',
        c['closing_date'] ?? '',
        c['manager_signature'] ?? '',
        c['notes'] ?? '',
        c['form_code'] ?? 'QSE:03 / F: 01',
        c['form_date'] ?? '18/8/2018',
        c['form_retention'] ?? '2 years',
        c['created_at'] ?? DateTime.now().toIso8601String(),
        c['updated_at'] ?? DateTime.now().toIso8601String(),
      ],
    );
    if (resolvedAuditId != null) {
      final updatedAt = c['updated_at'] ?? DateTime.now().toIso8601String();
      db.execute(
        'UPDATE audits SET updated_at = ? WHERE id = ? AND updated_at < ?',
        [updatedAt, resolvedAuditId, updatedAt],
      );
    }
    return jsonOk({'ok': true});
  });

  // Notifications
  router.get('/api/notifications', (Request req) {
    final username = req.url.queryParameters['username'] ?? '';
    final isManager = req.url.queryParameters['is_manager'] == 'true';
    final rows = isManager
        ? db.select(
            "SELECT * FROM notifications WHERE recipient_username = '__MANAGERS__' OR recipient_username = ? ORDER BY created_at DESC",
            [username],
          )
        : db.select(
            'SELECT * FROM notifications WHERE recipient_username = ? ORDER BY created_at DESC',
            [username],
          );
    return jsonOk(rowsToList(rows));
  });

  router.post('/api/notifications', (Request req) async {
    final n = await readJsonBody(req);
    db.execute(
      '''
      INSERT INTO notifications (recipient_username, sender_name, title, message, audit_number, type, is_read, created_at)
      VALUES (?, ?, ?, ?, ?, ?, 0, ?)
    ''',
      [
        n['recipient_username'] ?? '',
        n['sender_name'] ?? '',
        n['title'] ?? '',
        n['message'] ?? '',
        n['audit_number'] ?? '',
        n['type'] ?? '',
        n['created_at'] ?? DateTime.now().toIso8601String(),
      ],
    );
    return jsonOk({'id': db.lastInsertRowId}, statusCode: 201);
  });

  router.post('/api/notifications/read', (Request req) async {
    final n = await readJsonBody(req);
    db.execute(
      '''
      UPDATE notifications
      SET is_read = 1
      WHERE recipient_username = ? AND audit_number = ? AND type = ? AND created_at = ?
      ''',
      [
        n['recipient_username'] ?? '',
        n['audit_number'] ?? '',
        n['type'] ?? '',
        n['created_at'] ?? '',
      ],
    );
    return jsonOk({'ok': true});
  });

  router.post('/api/notifications/<id>/read', (Request req, String id) {
    final nid = int.tryParse(id);
    if (nid == null) return jsonError('معرف غير صالح');
    db.execute('UPDATE notifications SET is_read = 1 WHERE id = ?', [nid]);
    return jsonOk({'ok': true});
  });

  router.post('/api/notifications/read-all', (Request req) async {
    final body = await readJsonBody(req);
    final username = body['username'] as String? ?? '';
    final isManager = body['is_manager'] == true;
    if (isManager) {
      db.execute(
        "UPDATE notifications SET is_read = 1 WHERE recipient_username = '__MANAGERS__' OR recipient_username = ?",
        [username],
      );
    } else {
      db.execute(
        'UPDATE notifications SET is_read = 1 WHERE recipient_username = ?',
        [username],
      );
    }
    return jsonOk({'ok': true});
  });
}
