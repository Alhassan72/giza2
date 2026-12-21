import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart';

import 'server_seed.dart';

class ServerDb {
  final Database db;
  final String uploadsDir;

  ServerDb._(this.db, this.uploadsDir);

  static ServerDb open() {
    final exeDir = p.dirname(Platform.resolvedExecutable);
    final isCompiled =
        p.basename(Platform.resolvedExecutable).toLowerCase() != 'dart.exe';
    final baseDir = isCompiled ? exeDir : Directory.current.path;

    final dataDir = Directory(p.join(baseDir, 'giza_server_data'));
    if (!dataDir.existsSync()) dataDir.createSync(recursive: true);

    final uploads = Directory(p.join(dataDir.path, 'uploads'));
    if (!uploads.existsSync()) uploads.createSync(recursive: true);

    final dbPath = p.join(dataDir.path, 'giza_server.db');
    final db = sqlite3.open(dbPath);
    db.execute('PRAGMA foreign_keys = ON');
    _createTables(db);
    ServerSeed.seedIfEmpty(db);
    return ServerDb._(db, uploads.path);
  }

  static void _createTables(Database db) {
    db.execute('''
      CREATE TABLE IF NOT EXISTS users (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        username TEXT NOT NULL UNIQUE,
        password TEXT NOT NULL,
        full_name TEXT NOT NULL,
        role TEXT NOT NULL,
        title TEXT NOT NULL
      );

      CREATE TABLE IF NOT EXISTS departments (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL,
        icon_key TEXT NOT NULL
      );

      CREATE TABLE IF NOT EXISTS processes (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        department_id INTEGER NOT NULL,
        name TEXT NOT NULL,
        code TEXT NOT NULL,
        description TEXT NOT NULL,
        FOREIGN KEY (department_id) REFERENCES departments(id) ON DELETE CASCADE
      );

      CREATE TABLE IF NOT EXISTS audits (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        audit_number TEXT NOT NULL UNIQUE,
        auditor_id INTEGER NOT NULL,
        auditor_name TEXT NOT NULL,
        auditor_username TEXT NOT NULL DEFAULT '',
        department_id INTEGER NOT NULL,
        department_name TEXT NOT NULL,
        process_id INTEGER NOT NULL,
        process_name TEXT NOT NULL,
        process_code TEXT NOT NULL,
        planned_date TEXT NOT NULL,
        actual_date TEXT NOT NULL,
        auditee_name TEXT NOT NULL,
        status TEXT NOT NULL,
        audit_cycle TEXT NOT NULL DEFAULT '2026-H1',
        sync_status TEXT NOT NULL DEFAULT 'synced',
        form_code TEXT NOT NULL DEFAULT 'QSE:04 / F: 06',
        form_date TEXT NOT NULL DEFAULT '18/8/2018',
        form_retention TEXT NOT NULL DEFAULT '1 year',
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL
      );

      CREATE TABLE IF NOT EXISTS question_items (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        audit_id INTEGER NOT NULL,
        item_number INTEGER NOT NULL,
        requirement TEXT NOT NULL,
        is_compliant INTEGER,
        physical_evidence TEXT NOT NULL,
        FOREIGN KEY (audit_id) REFERENCES audits(id) ON DELETE CASCADE
      );

      CREATE TABLE IF NOT EXISTS audit_reports (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        audit_id INTEGER NOT NULL UNIQUE,
        form_code TEXT NOT NULL DEFAULT 'QSE:04 / F: 10',
        form_date TEXT NOT NULL DEFAULT '18/8/2018',
        form_retention TEXT NOT NULL DEFAULT '2 years',
        audit_number TEXT NOT NULL DEFAULT '',
        audit_date TEXT NOT NULL DEFAULT '',
        process_name TEXT NOT NULL,
        department_name TEXT NOT NULL,
        audit_team TEXT NOT NULL,
        opening_attendees TEXT NOT NULL,
        closing_attendees TEXT NOT NULL,
        process_owner TEXT NOT NULL,
        process_owner_title TEXT NOT NULL,
        non_conformities_count INTEGER NOT NULL,
        summary TEXT NOT NULL,
        positive_notes TEXT NOT NULL DEFAULT '',
        strengths TEXT NOT NULL,
        improvement_opportunities TEXT NOT NULL,
        updated_at TEXT NOT NULL,
        FOREIGN KEY (audit_id) REFERENCES audits(id) ON DELETE CASCADE
      );

      CREATE TABLE IF NOT EXISTS corrective_actions (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        audit_id INTEGER,
        request_number TEXT NOT NULL UNIQUE,
        request_date TEXT NOT NULL,
        source_internal_audit INTEGER NOT NULL DEFAULT 0,
        source_internal_audit_no TEXT NOT NULL DEFAULT '',
        source_customer_complaints INTEGER NOT NULL DEFAULT 0,
        source_customer_complaints_no TEXT NOT NULL DEFAULT '',
        source_management_review INTEGER NOT NULL DEFAULT 0,
        source_management_review_no TEXT NOT NULL DEFAULT '',
        source_work_env INTEGER NOT NULL DEFAULT 0,
        source_non_conforming INTEGER NOT NULL DEFAULT 0,
        source_employee_notes INTEGER NOT NULL DEFAULT 0,
        non_conformity_description TEXT NOT NULL DEFAULT '',
        requester_name TEXT NOT NULL DEFAULT '',
        requester_username TEXT NOT NULL DEFAULT '',
        requester_signature TEXT NOT NULL DEFAULT '',
        immediate_action TEXT NOT NULL DEFAULT '',
        root_cause TEXT NOT NULL DEFAULT '',
        corrective_action_taken TEXT NOT NULL DEFAULT '',
        responsible_person TEXT NOT NULL DEFAULT '',
        responsible_signature TEXT NOT NULL DEFAULT '',
        expected_date TEXT NOT NULL DEFAULT '',
        followup_date_1 TEXT NOT NULL DEFAULT '',
        followup_date_2 TEXT NOT NULL DEFAULT '',
        followup_status TEXT NOT NULL DEFAULT '',
        completion_date TEXT NOT NULL DEFAULT '',
        followup_person TEXT NOT NULL DEFAULT '',
        verification_evidence TEXT NOT NULL DEFAULT '',
        manager_opinion TEXT NOT NULL DEFAULT '',
        closing_date TEXT NOT NULL DEFAULT '',
        manager_signature TEXT NOT NULL DEFAULT '',
        notes TEXT NOT NULL DEFAULT '',
        form_code TEXT NOT NULL DEFAULT 'QSE:03 / F: 01',
        form_date TEXT NOT NULL DEFAULT '18/8/2018',
        form_retention TEXT NOT NULL DEFAULT '2 years',
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL
      );

      CREATE TABLE IF NOT EXISTS review_notes (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        audit_id INTEGER NOT NULL,
        audit_number TEXT NOT NULL DEFAULT '',
        page_type TEXT NOT NULL,
        field_key TEXT NOT NULL,
        field_label TEXT NOT NULL DEFAULT '',
        note TEXT NOT NULL,
        author_name TEXT NOT NULL DEFAULT '',
        created_at TEXT NOT NULL,
        UNIQUE(audit_id, page_type, field_key),
        FOREIGN KEY (audit_id) REFERENCES audits(id) ON DELETE CASCADE
      );

      CREATE TABLE IF NOT EXISTS notifications (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        recipient_username TEXT NOT NULL,
        sender_name TEXT NOT NULL,
        title TEXT NOT NULL,
        message TEXT NOT NULL,
        audit_number TEXT NOT NULL,
        type TEXT NOT NULL,
        is_read INTEGER NOT NULL DEFAULT 0,
        created_at TEXT NOT NULL
      );

      CREATE TABLE IF NOT EXISTS settings (
        key TEXT PRIMARY KEY,
        value TEXT NOT NULL
      );
    ''');
  }
}
