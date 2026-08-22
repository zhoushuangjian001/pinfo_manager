import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:population_workbench/data/db/app_database.dart';
import 'package:sqlite3/sqlite3.dart';

void main() {
  test('initializes schema with required tables and constraints', () async {
    final directory = await Directory.systemTemp.createTemp(
      'population_db_test_',
    );
    final dbFile = File('${directory.path}/workbench.db');
    final database = await AppDatabase.open(dbFile);
    addTearDown(() {
      database.close();
      directory.deleteSync(recursive: true);
    });

    final integrity = database.runIntegrityCheck();
    expect(integrity.isValid, isTrue);

    final requiredTables = database.raw.select('''
      SELECT name
      FROM sqlite_master
      WHERE type = 'table'
        AND name IN (
          'persons',
          'household_memberships',
          'change_events',
          'sync_conflicts',
          'export_logs',
          'custom_field_definitions'
        )
      ORDER BY name;
      ''');
    expect(requiredTables.length, 6);

    final keySlots = database.raw.select(
      "SELECT name FROM sqlite_master WHERE type = 'table' AND name = 'key_slots';",
    );
    expect(keySlots, isEmpty);

    final userVersion = database.raw.select('PRAGMA user_version;').single;
    expect(userVersion.values.single, AppDatabase.schemaVersion);

    final personColumns = database.raw.select('PRAGMA table_info(persons);');
    final personColumnNames = {
      for (final row in personColumns) row['name'] as String,
    };
    expect(personColumnNames, contains('contact_phone'));
    expect(personColumnNames, contains('residence_status'));
    expect(personColumnNames, contains('employment_status'));

    final indexes = database.raw.select('''
      SELECT name
      FROM sqlite_master
      WHERE type = 'index'
        AND name IN (
          'idx_persons_id_card_hmac_active',
          'idx_household_memberships_current_person',
          'idx_medical_records_year_status',
          'idx_social_security_records_year_type_status',
          'idx_persons_residence_status',
          'idx_persons_employment_status',
          'idx_change_events_object',
          'idx_sync_conflicts_session_status'
        );
    ''');
    expect(indexes.length, 8);
  });

  test('migrates legacy attachments table before creating indexes', () async {
    final directory = await Directory.systemTemp.createTemp(
      'population_db_legacy_attachment_test_',
    );
    final dbFile = File('${directory.path}/workbench.db');

    final legacyDatabase = sqlite3.open(dbFile.path);
    try {
      legacyDatabase.execute('''
        CREATE TABLE attachments (
          id TEXT PRIMARY KEY,
          original_name TEXT NOT NULL,
          storage_path TEXT NOT NULL,
          mime_type TEXT NOT NULL,
          size_bytes INTEGER NOT NULL,
          content_hmac TEXT NOT NULL,
          encrypted_digest TEXT NOT NULL,
          encryption_key_id TEXT NOT NULL,
          attachment_status TEXT NOT NULL,
          created_at TEXT NOT NULL,
          created_by TEXT NOT NULL,
          object_version INTEGER NOT NULL DEFAULT 1,
          UNIQUE(content_hmac)
        );
      ''');
    } finally {
      legacyDatabase.close();
    }

    final database = await AppDatabase.open(dbFile);
    addTearDown(() {
      database.close();
      directory.deleteSync(recursive: true);
    });

    final attachmentColumns = database.raw.select(
      'PRAGMA table_info(attachments);',
    );
    final attachmentColumnNames = {
      for (final row in attachmentColumns) row['name'] as String,
    };
    expect(attachmentColumnNames, contains('attachment_type'));

    final attachmentIndexes = database.raw.select('''
      SELECT name
      FROM sqlite_master
      WHERE type = 'index'
        AND name IN (
          'idx_attachments_status_type',
          'idx_attachment_links_object',
          'idx_attachment_links_attachment'
        );
      ''');
    expect(attachmentIndexes.length, 3);
  });
}
