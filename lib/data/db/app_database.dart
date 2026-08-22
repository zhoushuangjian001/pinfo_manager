import 'dart:io';

import 'package:sqlite3/sqlite3.dart';

import 'database_connection.dart';

class AppDatabase {
  AppDatabase._(this._database);

  final Database _database;
  bool _isClosed = false;

  static int get schemaVersion => _AppSchema.version;

  Database get raw => _database;

  static Future<AppDatabase> open(File dbFile, {String? databaseKey}) async {
    final database = await openWorkbenchDatabase(
      dbFile,
      databaseKey: databaseKey,
    );
    if (_shouldBypassNativeSqliteClose) {
      // sqlite3mc can crash inside sqlite3_close_v2 in macOS desktop builds.
      // Detaching the finalizer keeps Dart-level close safe; the OS reclaims
      // the native handle when the process exits.
      database.leak();
    }
    final appDatabase = AppDatabase._(database);
    try {
      appDatabase.initializeSchema();
      return appDatabase;
    } catch (_) {
      appDatabase.close();
      rethrow;
    }
  }

  void initializeSchema() {
    _database.execute('BEGIN IMMEDIATE;');
    try {
      for (final statement in _AppSchema.statements) {
        _database.execute(statement);
      }
      _ensurePersonColumns();
      _ensurePeopleListIndexes();
      _ensureHouseholdListIndexes();
      _ensureAttachmentColumns();
      _ensureDataHealthSchema();
      _ensureDefaultRoles();
      _database.execute('PRAGMA user_version = ${_AppSchema.version};');
      _database.execute('COMMIT;');
    } catch (_) {
      _database.execute('ROLLBACK;');
      rethrow;
    }
  }

  IntegrityCheckResult runIntegrityCheck() {
    final result = _database.select('PRAGMA integrity_check;');
    final messages = [for (final row in result) row.values.first.toString()];
    return IntegrityCheckResult(
      isValid: messages.length == 1 && messages.first.toLowerCase() == 'ok',
      messages: messages,
    );
  }

  void close() {
    if (_isClosed) return;
    _isClosed = true;
    _prepareForClose();
    if (_shouldBypassNativeSqliteClose) {
      // Matches leak() in open(): avoid sqlite3_close_v2 crashes on macOS.
      return;
    }
    _database.close();
  }

  static bool get _shouldBypassNativeSqliteClose => Platform.isMacOS;

  void _prepareForClose() {
    try {
      if (!_database.autocommit) {
        _database.execute('ROLLBACK;');
      }
    } catch (_) {
      // Close must be best-effort so session cleanup can continue.
    }

    try {
      _database.execute('PRAGMA optimize;');
    } catch (_) {
      // Optimization is opportunistic and should not block closing a package.
    }
  }

  void _ensurePersonColumns() {
    final columns = {
      for (final row in _database.select('PRAGMA table_info(persons);'))
        row['name'] as String,
    };

    void addColumn(String name, String definition) {
      if (columns.contains(name)) return;
      _database.execute('ALTER TABLE persons ADD COLUMN $name $definition;');
      columns.add(name);
    }

    addColumn('contact_phone', 'TEXT');
    addColumn('photo_attachment_id', 'TEXT');
    addColumn('residence_status', "TEXT NOT NULL DEFAULT 'resident_village'");
    addColumn('employment_status', 'TEXT');
    addColumn('education_level', "TEXT NOT NULL DEFAULT 'unknown'");
    addColumn('school_status', "TEXT NOT NULL DEFAULT 'unknown'");
    addColumn('school_stage', 'TEXT');
    addColumn('school_name', 'TEXT');
    addColumn('school_grade', 'TEXT');
    addColumn('marital_status', "TEXT NOT NULL DEFAULT 'unknown'");
    addColumn('death_date', 'TEXT');
    addColumn('work_ability_status', "TEXT NOT NULL DEFAULT 'able'");
    addColumn('labor_skill_type', 'TEXT');
    addColumn('is_return_entrepreneur', 'INTEGER NOT NULL DEFAULT 0');
    addColumn('is_new_professional_farmer', 'INTEGER NOT NULL DEFAULT 0');
    addColumn('receives_dibao', 'INTEGER NOT NULL DEFAULT 0');
    addColumn('receives_extreme_poverty_support', 'INTEGER NOT NULL DEFAULT 0');
    addColumn('civil_assistance_type', "TEXT NOT NULL DEFAULT 'none'");
    addColumn('disability_level', 'TEXT');
    addColumn('disability_type', 'TEXT');
    addColumn('is_left_behind_child', 'INTEGER NOT NULL DEFAULT 0');
    addColumn('is_veteran', 'INTEGER NOT NULL DEFAULT 0');
    addColumn('specific_identity', "TEXT NOT NULL DEFAULT 'none'");

    _database.execute('''
      UPDATE persons
      SET civil_assistance_type = CASE
        WHEN receives_extreme_poverty_support = 1 THEN 'extreme_poverty_support'
        WHEN receives_dibao = 1 THEN 'dibao'
        ELSE 'none'
      END
      WHERE civil_assistance_type = 'none'
        AND (receives_dibao = 1 OR receives_extreme_poverty_support = 1);
    ''');

    _database.execute('''
      UPDATE persons
      SET specific_identity = CASE
        WHEN is_left_behind_child = 1 THEN 'left_behind_child'
        WHEN is_veteran = 1 THEN 'veteran'
        ELSE 'none'
      END
      WHERE specific_identity = 'none'
        AND (is_left_behind_child = 1 OR is_veteran = 1);
    ''');

    _database.execute('''
      CREATE INDEX IF NOT EXISTS idx_persons_civil_assistance
        ON persons(civil_assistance_type, current_village_id, status);
    ''');
    _database.execute('''
      CREATE INDEX IF NOT EXISTS idx_persons_residence_status
        ON persons(residence_status, current_village_id, status);
    ''');
    _database.execute('''
      CREATE INDEX IF NOT EXISTS idx_persons_employment_status
        ON persons(employment_status, current_village_id, status);
    ''');
    _database.execute('''
      CREATE INDEX IF NOT EXISTS idx_persons_education_status
        ON persons(education_level, school_status, current_village_id, status);
    ''');
    _database.execute('''
      CREATE INDEX IF NOT EXISTS idx_persons_marital_status
        ON persons(marital_status, current_village_id, status);
    ''');
    _database.execute('''
      CREATE INDEX IF NOT EXISTS idx_persons_special_flags
        ON persons(
          receives_dibao,
          receives_extreme_poverty_support,
          is_left_behind_child,
          is_veteran,
          current_village_id,
          status
        );
    ''');
  }

  void _ensureAttachmentColumns() {
    final columns = {
      for (final row in _database.select('PRAGMA table_info(attachments);'))
        row['name'] as String,
    };

    if (!columns.contains('attachment_type')) {
      _database.execute(
        "ALTER TABLE attachments ADD COLUMN attachment_type TEXT NOT NULL DEFAULT 'other';",
      );
      columns.add('attachment_type');
    }

    _database.execute('''
      CREATE INDEX IF NOT EXISTS idx_attachments_status_type
        ON attachments(attachment_status, attachment_type, created_at DESC);
    ''');
    _database.execute('''
      CREATE INDEX IF NOT EXISTS idx_attachment_links_object
        ON attachment_links(object_type, object_id, status, link_type);
    ''');
    _database.execute('''
      CREATE INDEX IF NOT EXISTS idx_attachment_links_attachment
        ON attachment_links(attachment_id, status, created_at DESC);
    ''');
  }

  void _ensurePeopleListIndexes() {
    _database.execute('''
      CREATE INDEX IF NOT EXISTS idx_persons_active_cursor
        ON persons(updated_at DESC, id DESC)
        WHERE status <> 'deleted';
    ''');
    _database.execute('''
      CREATE INDEX IF NOT EXISTS idx_persons_village_cursor
        ON persons(current_village_id, updated_at DESC, id DESC)
        WHERE status <> 'deleted';
    ''');
    _database.execute('''
      CREATE INDEX IF NOT EXISTS idx_persons_population_cursor
        ON persons(population_status, updated_at DESC, id DESC)
        WHERE status <> 'deleted';
    ''');
    _database.execute('''
      CREATE INDEX IF NOT EXISTS idx_persons_birth_date_active
        ON persons(birth_date)
        WHERE status <> 'deleted' AND birth_date IS NOT NULL;
    ''');
    _database.execute('''
      CREATE INDEX IF NOT EXISTS idx_persons_name_active
        ON persons(name COLLATE NOCASE)
        WHERE status <> 'deleted';
    ''');
    _database.execute('''
      CREATE INDEX IF NOT EXISTS idx_persons_village_name_active
        ON persons(current_village_id, name COLLATE NOCASE)
        WHERE status <> 'deleted';
    ''');
    _database.execute('''
      CREATE INDEX IF NOT EXISTS idx_persons_former_name_active
        ON persons(former_name COLLATE NOCASE)
        WHERE status <> 'deleted' AND former_name IS NOT NULL;
    ''');
    _database.execute('''
      CREATE INDEX IF NOT EXISTS idx_persons_village_former_name_active
        ON persons(current_village_id, former_name COLLATE NOCASE)
        WHERE status <> 'deleted' AND former_name IS NOT NULL;
    ''');
    _database.execute('''
      CREATE INDEX IF NOT EXISTS idx_persons_contact_phone_active
        ON persons(contact_phone COLLATE NOCASE)
        WHERE status <> 'deleted' AND contact_phone IS NOT NULL;
    ''');
    _database.execute('''
      CREATE INDEX IF NOT EXISTS idx_households_household_no
        ON households(household_no COLLATE NOCASE);
    ''');
    _database.execute('''
      CREATE INDEX IF NOT EXISTS idx_household_memberships_current_household
        ON household_memberships(household_id, person_id)
        WHERE is_current = 1;
    ''');
  }

  void _ensureHouseholdListIndexes() {
    _database.execute('''
      CREATE INDEX IF NOT EXISTS idx_households_active_cursor
        ON households(updated_at DESC, id DESC)
        WHERE household_status <> 'deleted' AND deleted_at IS NULL;
    ''');
    _database.execute('''
      CREATE INDEX IF NOT EXISTS idx_households_village_cursor
        ON households(village_id, updated_at DESC, id DESC)
        WHERE household_status <> 'deleted' AND deleted_at IS NULL;
    ''');
    _database.execute('''
      CREATE INDEX IF NOT EXISTS idx_household_memberships_current_head
        ON household_memberships(household_id, is_household_head, person_id)
        WHERE is_current = 1;
    ''');
  }

  void _ensureDataHealthSchema() {
    final auditColumns = {
      for (final row in _database.select('PRAGMA table_info(audit_logs);'))
        row['name'] as String,
    };
    if (!auditColumns.contains('sequence_no')) {
      _database.execute(
        'ALTER TABLE audit_logs ADD COLUMN sequence_no INTEGER;',
      );
    }

    final unsequencedLogs = _database.select('''
      SELECT id
      FROM audit_logs
      WHERE sequence_no IS NULL
      ORDER BY created_at, id;
    ''');
    final currentSequence =
        _database
                .select(
                  'SELECT COALESCE(MAX(sequence_no), 0) AS value FROM audit_logs;',
                )
                .single['value']
            as int;
    var nextSequence = currentSequence + 1;
    for (final row in unsequencedLogs) {
      _database.execute('UPDATE audit_logs SET sequence_no = ? WHERE id = ?;', [
        nextSequence,
        row['id'] as String,
      ]);
      nextSequence += 1;
    }

    _database.execute('''
      CREATE UNIQUE INDEX IF NOT EXISTS idx_audit_logs_sequence
        ON audit_logs(sequence_no);
    ''');
    _database.execute('''
      CREATE TABLE IF NOT EXISTS data_health_runs (
        id TEXT PRIMARY KEY,
        mode TEXT NOT NULL,
        scope_json TEXT NOT NULL,
        package_path TEXT,
        data_revision TEXT NOT NULL,
        status TEXT NOT NULL,
        started_at TEXT NOT NULL,
        finished_at TEXT NOT NULL,
        duration_ms INTEGER NOT NULL,
        error_count INTEGER NOT NULL,
        warning_count INTEGER NOT NULL,
        info_count INTEGER NOT NULL,
        pass_count INTEGER NOT NULL
      );
    ''');
    _database.execute('''
      CREATE INDEX IF NOT EXISTS idx_data_health_runs_finished
        ON data_health_runs(status, finished_at DESC);
    ''');
    _database.execute('''
      CREATE TABLE IF NOT EXISTS data_health_rule_state (
        code TEXT PRIMARY KEY,
        category TEXT NOT NULL,
        title TEXT NOT NULL,
        severity TEXT NOT NULL,
        issue_count INTEGER NOT NULL,
        message TEXT NOT NULL,
        action_hint TEXT,
        action_route TEXT,
        duration_ms INTEGER NOT NULL DEFAULT 0,
        checked_at TEXT NOT NULL,
        run_id TEXT NOT NULL REFERENCES data_health_runs(id)
      );
    ''');
    _database.execute('''
      CREATE TABLE IF NOT EXISTS data_health_issues (
        issue_key TEXT PRIMARY KEY,
        rule_code TEXT NOT NULL,
        entity_type TEXT NOT NULL,
        entity_id TEXT NOT NULL,
        village_id TEXT,
        record_year INTEGER,
        severity TEXT NOT NULL,
        message TEXT NOT NULL,
        first_detected_at TEXT NOT NULL,
        last_detected_at TEXT NOT NULL,
        resolved_at TEXT,
        run_id TEXT NOT NULL REFERENCES data_health_runs(id)
      );
    ''');
    _database.execute('''
      CREATE INDEX IF NOT EXISTS idx_data_health_issues_active
        ON data_health_issues(rule_code, resolved_at, village_id, record_year);
    ''');
    _database.execute('''
      CREATE TABLE IF NOT EXISTS data_health_watermarks (
        source_type TEXT NOT NULL,
        source_id TEXT NOT NULL,
        last_sequence_no INTEGER NOT NULL,
        last_hash TEXT,
        updated_at TEXT NOT NULL,
        run_id TEXT NOT NULL REFERENCES data_health_runs(id),
        PRIMARY KEY(source_type, source_id)
      );
    ''');
    _database.execute('''
      CREATE INDEX IF NOT EXISTS idx_users_temporary_expiry
        ON users(valid_to)
        WHERE account_type = 'temporary' AND status = 'active';
    ''');
    _database.execute('''
      CREATE INDEX IF NOT EXISTS idx_sync_sessions_status_finished
        ON sync_sessions(status, finished_at);
    ''');
    _database.execute('''
      CREATE INDEX IF NOT EXISTS idx_batch_operations_status_committed
        ON batch_operations(status, committed_at);
    ''');
    _database.execute('''
      CREATE INDEX IF NOT EXISTS idx_tag_assignments_active_object
        ON tag_assignments(object_type, object_id, tag_id)
        WHERE status = 'active' AND removed_at IS NULL;
    ''');
  }

  void _ensureDefaultRoles() {
    const roles = [
      (
        id: 'builtin-role-temporary',
        code: 'temporary',
        name: '临时账号',
        description: '由管理员配置有效期、行政村范围和具体访问权限',
      ),
      (
        id: 'builtin-role-reader',
        code: 'reader',
        name: '只读账号',
        description: '仅可查询和查看授权范围内的数据',
      ),
      (
        id: 'builtin-role-editor',
        code: 'editor',
        name: '录入账号',
        description: '可新增和修改授权范围内的数据及上传附件',
      ),
      (
        id: 'builtin-role-reporter',
        code: 'reporter',
        name: '报表账号',
        description: '可按授权范围生成和导出报表',
      ),
    ];
    for (final role in roles) {
      _database.execute(
        '''
        INSERT INTO roles (
          id, code, name, description, status, created_at, updated_at
        ) VALUES (
          ?, ?, ?, ?, 'active',
          strftime('%Y-%m-%dT%H:%M:%fZ', 'now'),
          strftime('%Y-%m-%dT%H:%M:%fZ', 'now')
        )
        ON CONFLICT(code) DO NOTHING;
        ''',
        [role.id, role.code, role.name, role.description],
      );
    }
  }
}

class IntegrityCheckResult {
  const IntegrityCheckResult({required this.isValid, required this.messages});

  final bool isValid;
  final List<String> messages;
}

class _AppSchema {
  static const version = 7;

  static const statements = [
    '''
    CREATE TABLE IF NOT EXISTS package_meta (
      id TEXT PRIMARY KEY,
      data_family_id TEXT NOT NULL,
      package_name TEXT NOT NULL,
      town_name TEXT NOT NULL,
      schema_version INTEGER NOT NULL,
      app_min_version TEXT,
      encryption_key_id TEXT NOT NULL,
      local_replica_id TEXT NOT NULL,
      created_at TEXT NOT NULL,
      last_opened_at TEXT,
      last_trusted_time TEXT
    );
    ''',
    '''
    CREATE TABLE IF NOT EXISTS replicas (
      replica_id TEXT PRIMARY KEY,
      data_family_id TEXT NOT NULL,
      media_fingerprint TEXT,
      created_from_replica_id TEXT,
      base_snapshot_id TEXT,
      created_at TEXT NOT NULL,
      last_write_at TEXT,
      status TEXT NOT NULL
    );
    ''',
    '''
    CREATE TABLE IF NOT EXISTS replica_sequence_counters (
      replica_id TEXT PRIMARY KEY REFERENCES replicas(replica_id),
      next_sequence_no INTEGER NOT NULL,
      updated_at TEXT NOT NULL
    );
    ''',
    '''
    CREATE TABLE IF NOT EXISTS users (
      id TEXT PRIMARY KEY,
      username TEXT NOT NULL UNIQUE,
      display_name TEXT NOT NULL,
      password_hash BLOB NOT NULL,
      password_salt BLOB NOT NULL,
      password_kdf_params_json TEXT NOT NULL,
      account_type TEXT NOT NULL CHECK (account_type IN ('admin', 'temporary')),
      valid_from TEXT,
      valid_to TEXT,
      allowed_village_ids_json TEXT,
      field_policy_json TEXT,
      status TEXT NOT NULL,
      created_at TEXT NOT NULL,
      updated_at TEXT NOT NULL,
      object_version INTEGER NOT NULL DEFAULT 1,
      deleted_at TEXT
    );
    ''',
    '''
    CREATE TABLE IF NOT EXISTS roles (
      id TEXT PRIMARY KEY,
      code TEXT NOT NULL UNIQUE,
      name TEXT NOT NULL,
      description TEXT,
      status TEXT NOT NULL,
      created_at TEXT NOT NULL,
      updated_at TEXT NOT NULL
    );
    ''',
    '''
    CREATE TABLE IF NOT EXISTS permissions (
      id TEXT PRIMARY KEY,
      code TEXT NOT NULL UNIQUE,
      name TEXT NOT NULL,
      module TEXT NOT NULL,
      description TEXT
    );
    ''',
    '''
    CREATE TABLE IF NOT EXISTS user_roles (
      id TEXT PRIMARY KEY,
      user_id TEXT NOT NULL REFERENCES users(id),
      role_id TEXT NOT NULL REFERENCES roles(id),
      created_at TEXT NOT NULL,
      status TEXT NOT NULL,
      UNIQUE(user_id, role_id)
    );
    ''',
    '''
    CREATE TABLE IF NOT EXISTS trusted_time_logs (
      id TEXT PRIMARY KEY,
      observed_time TEXT NOT NULL,
      last_trusted_time TEXT,
      result TEXT NOT NULL,
      user_id TEXT REFERENCES users(id),
      created_at TEXT NOT NULL
    );
    ''',
    '''
    CREATE TABLE IF NOT EXISTS towns (
      id TEXT PRIMARY KEY,
      name TEXT NOT NULL,
      status TEXT NOT NULL,
      created_at TEXT NOT NULL,
      updated_at TEXT NOT NULL,
      object_version INTEGER NOT NULL DEFAULT 1,
      deleted_at TEXT
    );
    ''',
    '''
    CREATE TABLE IF NOT EXISTS villages (
      id TEXT PRIMARY KEY,
      town_id TEXT NOT NULL REFERENCES towns(id),
      name TEXT NOT NULL,
      code TEXT,
      status TEXT NOT NULL,
      created_at TEXT NOT NULL,
      updated_at TEXT NOT NULL,
      object_version INTEGER NOT NULL DEFAULT 1,
      deleted_at TEXT,
      UNIQUE(town_id, name)
    );
    ''',
    // Schema-v1 compatibility only. Active administrative data stops at villages.
    '''
    CREATE TABLE IF NOT EXISTS village_groups (
      id TEXT PRIMARY KEY,
      village_id TEXT NOT NULL REFERENCES villages(id),
      name TEXT NOT NULL,
      code TEXT,
      status TEXT NOT NULL,
      created_at TEXT NOT NULL,
      updated_at TEXT NOT NULL,
      object_version INTEGER NOT NULL DEFAULT 1,
      deleted_at TEXT,
      UNIQUE(village_id, name)
    );
    ''',
    '''
    CREATE TABLE IF NOT EXISTS persons (
      id TEXT PRIMARY KEY,
      name TEXT NOT NULL,
      former_name TEXT,
      gender TEXT NOT NULL,
      id_card_no TEXT,
      id_card_hmac TEXT,
      birth_date TEXT,
      ethnicity TEXT,
      political_status TEXT,
      photo_attachment_id TEXT,
      current_town_id TEXT NOT NULL REFERENCES towns(id),
      current_village_id TEXT NOT NULL REFERENCES villages(id),
      current_group_id TEXT REFERENCES village_groups(id),
      registered_address TEXT,
      current_address TEXT,
      contact_phone TEXT,
      residence_status TEXT NOT NULL DEFAULT 'resident_village',
      employment_status TEXT,
      education_level TEXT NOT NULL DEFAULT 'unknown',
      school_status TEXT NOT NULL DEFAULT 'unknown',
      school_stage TEXT,
      school_name TEXT,
      school_grade TEXT,
      marital_status TEXT NOT NULL DEFAULT 'unknown',
      death_date TEXT,
      work_ability_status TEXT NOT NULL DEFAULT 'able',
      labor_skill_type TEXT,
      is_return_entrepreneur INTEGER NOT NULL DEFAULT 0 CHECK (is_return_entrepreneur IN (0, 1)),
      is_new_professional_farmer INTEGER NOT NULL DEFAULT 0 CHECK (is_new_professional_farmer IN (0, 1)),
      receives_dibao INTEGER NOT NULL DEFAULT 0 CHECK (receives_dibao IN (0, 1)),
      receives_extreme_poverty_support INTEGER NOT NULL DEFAULT 0 CHECK (receives_extreme_poverty_support IN (0, 1)),
      civil_assistance_type TEXT NOT NULL DEFAULT 'none',
      disability_level TEXT,
      disability_type TEXT,
      is_left_behind_child INTEGER NOT NULL DEFAULT 0 CHECK (is_left_behind_child IN (0, 1)),
      is_veteran INTEGER NOT NULL DEFAULT 0 CHECK (is_veteran IN (0, 1)),
      specific_identity TEXT NOT NULL DEFAULT 'none',
      population_status TEXT NOT NULL,
      current_summary TEXT,
      status TEXT NOT NULL,
      created_at TEXT NOT NULL,
      created_by TEXT NOT NULL REFERENCES users(id),
      updated_at TEXT NOT NULL,
      updated_by TEXT NOT NULL REFERENCES users(id),
      object_version INTEGER NOT NULL DEFAULT 1,
      source TEXT NOT NULL,
      batch_id TEXT,
      remark TEXT,
      deleted_at TEXT
    );
    ''',
    '''
    CREATE UNIQUE INDEX IF NOT EXISTS idx_persons_id_card_hmac_active
      ON persons(id_card_hmac)
      WHERE id_card_hmac IS NOT NULL AND status <> 'deleted';
    ''',
    '''
    CREATE INDEX IF NOT EXISTS idx_persons_village_status
      ON persons(current_village_id, population_status, status);
    ''',
    '''
    CREATE INDEX IF NOT EXISTS idx_persons_status_updated
      ON persons(status, updated_at DESC, name);
    ''',
    '''
    CREATE INDEX IF NOT EXISTS idx_persons_village_updated
      ON persons(current_village_id, status, updated_at DESC, name);
    ''',
    '''
    CREATE TABLE IF NOT EXISTS person_status_events (
      id TEXT PRIMARY KEY,
      person_id TEXT NOT NULL REFERENCES persons(id),
      event_type TEXT NOT NULL,
      event_date TEXT NOT NULL,
      reason TEXT,
      proof_attachment_id TEXT,
      old_status TEXT NOT NULL,
      new_status TEXT NOT NULL,
      created_at TEXT NOT NULL,
      created_by TEXT NOT NULL REFERENCES users(id),
      batch_id TEXT
    );
    ''',
    '''
    CREATE TABLE IF NOT EXISTS population_events (
      id TEXT PRIMARY KEY,
      person_id TEXT REFERENCES persons(id),
      village_id TEXT NOT NULL REFERENCES villages(id),
      event_type TEXT NOT NULL CHECK (
        event_type IN ('birth', 'death', 'move_in', 'move_out')
      ),
      event_date TEXT NOT NULL,
      count INTEGER NOT NULL DEFAULT 1,
      source TEXT NOT NULL,
      remark TEXT,
      created_at TEXT NOT NULL,
      created_by TEXT NOT NULL REFERENCES users(id),
      batch_id TEXT
    );
    ''',
    '''
    CREATE INDEX IF NOT EXISTS idx_population_events_type_date_village
      ON population_events(event_type, event_date, village_id);
    ''',
    '''
    CREATE TABLE IF NOT EXISTS households (
      id TEXT PRIMARY KEY,
      household_no TEXT NOT NULL,
      town_id TEXT NOT NULL REFERENCES towns(id),
      village_id TEXT NOT NULL REFERENCES villages(id),
      group_id TEXT REFERENCES village_groups(id),
      registered_address TEXT,
      current_address TEXT,
      household_status TEXT NOT NULL,
      created_at TEXT NOT NULL,
      created_by TEXT NOT NULL REFERENCES users(id),
      updated_at TEXT NOT NULL,
      updated_by TEXT NOT NULL REFERENCES users(id),
      object_version INTEGER NOT NULL DEFAULT 1,
      batch_id TEXT,
      deleted_at TEXT,
      UNIQUE(village_id, household_no)
    );
    ''',
    '''
    CREATE TABLE IF NOT EXISTS household_memberships (
      id TEXT PRIMARY KEY,
      household_id TEXT NOT NULL REFERENCES households(id),
      person_id TEXT NOT NULL REFERENCES persons(id),
      relation_to_head TEXT NOT NULL,
      is_household_head INTEGER NOT NULL CHECK (is_household_head IN (0, 1)),
      is_current INTEGER NOT NULL CHECK (is_current IN (0, 1)),
      effective_from TEXT NOT NULL,
      effective_to TEXT,
      change_reason TEXT NOT NULL,
      created_at TEXT NOT NULL,
      created_by TEXT NOT NULL REFERENCES users(id),
      object_version INTEGER NOT NULL DEFAULT 1,
      batch_id TEXT
    );
    ''',
    '''
    CREATE UNIQUE INDEX IF NOT EXISTS idx_household_memberships_current_person
      ON household_memberships(person_id)
      WHERE is_current = 1;
    ''',
    '''
    CREATE UNIQUE INDEX IF NOT EXISTS idx_household_memberships_current_head
      ON household_memberships(household_id)
      WHERE is_current = 1 AND is_household_head = 1;
    ''',
    '''
    CREATE TABLE IF NOT EXISTS kinship_relations (
      id TEXT PRIMARY KEY,
      person_id TEXT NOT NULL REFERENCES persons(id),
      related_person_id TEXT NOT NULL REFERENCES persons(id),
      relation_type TEXT NOT NULL,
      is_current INTEGER NOT NULL CHECK (is_current IN (0, 1)),
      effective_from TEXT NOT NULL,
      effective_to TEXT,
      created_at TEXT NOT NULL,
      created_by TEXT NOT NULL REFERENCES users(id),
      object_version INTEGER NOT NULL DEFAULT 1,
      batch_id TEXT,
      CHECK (person_id <> related_person_id),
      UNIQUE(person_id, related_person_id, relation_type, effective_from)
    );
    ''',
    '''
    CREATE INDEX IF NOT EXISTS idx_kinship_related_person
      ON kinship_relations(related_person_id, is_current);
    ''',
    '''
    CREATE TABLE IF NOT EXISTS annual_snapshots (
      id TEXT PRIMARY KEY,
      year INTEGER NOT NULL,
      object_type TEXT NOT NULL,
      object_id TEXT NOT NULL,
      snapshot_data_json TEXT NOT NULL,
      generated_by TEXT NOT NULL REFERENCES users(id),
      generated_at TEXT NOT NULL,
      batch_id TEXT NOT NULL,
      UNIQUE(year, object_type, object_id)
    );
    ''',
    '''
    CREATE TABLE IF NOT EXISTS medical_records (
      id TEXT PRIMARY KEY,
      person_id TEXT NOT NULL REFERENCES persons(id),
      year INTEGER NOT NULL,
      status TEXT NOT NULL,
      paid_at TEXT,
      amount INTEGER,
      payment_place TEXT,
      exempt_reason TEXT,
      proof_attachment_id TEXT,
      created_at TEXT NOT NULL,
      created_by TEXT NOT NULL REFERENCES users(id),
      updated_at TEXT NOT NULL,
      updated_by TEXT NOT NULL REFERENCES users(id),
      object_version INTEGER NOT NULL DEFAULT 1,
      batch_id TEXT,
      UNIQUE(person_id, year)
    );
    ''',
    '''
    CREATE INDEX IF NOT EXISTS idx_medical_records_year_status
      ON medical_records(year, status);
    ''',
    '''
    CREATE TABLE IF NOT EXISTS social_security_records (
      id TEXT PRIMARY KEY,
      person_id TEXT NOT NULL REFERENCES persons(id),
      year INTEGER NOT NULL,
      security_type TEXT NOT NULL,
      status TEXT NOT NULL,
      payment_place TEXT,
      payment_source TEXT,
      remark TEXT,
      created_at TEXT NOT NULL,
      created_by TEXT NOT NULL REFERENCES users(id),
      updated_at TEXT NOT NULL,
      updated_by TEXT NOT NULL REFERENCES users(id),
      object_version INTEGER NOT NULL DEFAULT 1,
      batch_id TEXT,
      UNIQUE(person_id, year, security_type)
    );
    ''',
    '''
    CREATE INDEX IF NOT EXISTS idx_social_security_records_year_type_status
      ON social_security_records(year, security_type, status);
    ''',
    '''
    CREATE TABLE IF NOT EXISTS welfare_records (
      id TEXT PRIMARY KEY,
      person_id TEXT NOT NULL REFERENCES persons(id),
      year INTEGER NOT NULL,
      welfare_type TEXT NOT NULL,
      status TEXT NOT NULL,
      amount INTEGER,
      start_date TEXT,
      end_date TEXT,
      proof_attachment_id TEXT,
      remark TEXT,
      created_at TEXT NOT NULL,
      created_by TEXT NOT NULL REFERENCES users(id),
      updated_at TEXT NOT NULL,
      updated_by TEXT NOT NULL REFERENCES users(id),
      object_version INTEGER NOT NULL DEFAULT 1,
      batch_id TEXT,
      UNIQUE(person_id, year, welfare_type)
    );
    ''',
    '''
    CREATE TABLE IF NOT EXISTS employment_records (
      id TEXT PRIMARY KEY,
      person_id TEXT NOT NULL REFERENCES persons(id),
      year INTEGER NOT NULL,
      employment_status TEXT NOT NULL,
      employer_name TEXT,
      occupation TEXT,
      work_location TEXT,
      start_date TEXT,
      end_date TEXT,
      proof_attachment_id TEXT,
      remark TEXT,
      created_at TEXT NOT NULL,
      created_by TEXT NOT NULL REFERENCES users(id),
      updated_at TEXT NOT NULL,
      updated_by TEXT NOT NULL REFERENCES users(id),
      object_version INTEGER NOT NULL DEFAULT 1,
      batch_id TEXT
    );
    ''',
    '''
    CREATE INDEX IF NOT EXISTS idx_employment_person_year
      ON employment_records(person_id, year, employment_status);
    ''',
    '''
    CREATE TABLE IF NOT EXISTS military_records (
      id TEXT PRIMARY KEY,
      person_id TEXT NOT NULL REFERENCES persons(id),
      military_status TEXT NOT NULL,
      service_type TEXT,
      enlistment_date TEXT,
      discharge_date TEXT,
      unit_name TEXT,
      preferential_treatment_status TEXT,
      proof_attachment_id TEXT,
      remark TEXT,
      created_at TEXT NOT NULL,
      created_by TEXT NOT NULL REFERENCES users(id),
      updated_at TEXT NOT NULL,
      updated_by TEXT NOT NULL REFERENCES users(id),
      object_version INTEGER NOT NULL DEFAULT 1,
      batch_id TEXT
    );
    ''',
    '''
    CREATE TABLE IF NOT EXISTS custom_field_definitions (
      id TEXT PRIMARY KEY,
      object_type TEXT NOT NULL,
      field_key TEXT NOT NULL,
      field_name TEXT NOT NULL,
      field_type TEXT NOT NULL,
      option_json TEXT,
      is_required INTEGER NOT NULL CHECK (is_required IN (0, 1)),
      status TEXT NOT NULL,
      created_at TEXT NOT NULL,
      created_by TEXT NOT NULL REFERENCES users(id),
      updated_at TEXT NOT NULL,
      updated_by TEXT NOT NULL REFERENCES users(id),
      object_version INTEGER NOT NULL DEFAULT 1,
      UNIQUE(object_type, field_key)
    );
    ''',
    '''
    CREATE TABLE IF NOT EXISTS custom_field_values (
      id TEXT PRIMARY KEY,
      definition_id TEXT NOT NULL REFERENCES custom_field_definitions(id),
      object_type TEXT NOT NULL,
      object_id TEXT NOT NULL,
      value_text TEXT,
      value_number REAL,
      value_date TEXT,
      value_json TEXT,
      updated_at TEXT NOT NULL,
      updated_by TEXT NOT NULL REFERENCES users(id),
      object_version INTEGER NOT NULL DEFAULT 1,
      UNIQUE(definition_id, object_type, object_id)
    );
    ''',
    '''
    CREATE TABLE IF NOT EXISTS batch_operations (
      id TEXT PRIMARY KEY,
      operation_type TEXT NOT NULL,
      query_json TEXT NOT NULL,
      summary_json TEXT NOT NULL,
      status TEXT NOT NULL,
      created_by TEXT NOT NULL REFERENCES users(id),
      created_at TEXT NOT NULL,
      committed_at TEXT,
      rolled_back_at TEXT
    );
    ''',
    '''
    CREATE TABLE IF NOT EXISTS rollback_points (
      id TEXT PRIMARY KEY,
      batch_operation_id TEXT NOT NULL REFERENCES batch_operations(id),
      status TEXT NOT NULL,
      created_at TEXT NOT NULL,
      created_by TEXT NOT NULL REFERENCES users(id)
    );
    ''',
    '''
    CREATE TABLE IF NOT EXISTS rollback_items (
      id TEXT PRIMARY KEY,
      rollback_point_id TEXT NOT NULL REFERENCES rollback_points(id),
      object_type TEXT NOT NULL,
      object_id TEXT NOT NULL,
      before_json TEXT NOT NULL,
      reverse_change_json TEXT
    );
    ''',
    '''
    CREATE TABLE IF NOT EXISTS tags (
      id TEXT PRIMARY KEY,
      name TEXT NOT NULL,
      category TEXT NOT NULL,
      tag_type TEXT NOT NULL,
      status TEXT NOT NULL,
      merged_to_tag_id TEXT REFERENCES tags(id),
      created_at TEXT NOT NULL,
      created_by TEXT NOT NULL REFERENCES users(id),
      updated_at TEXT NOT NULL,
      updated_by TEXT NOT NULL REFERENCES users(id),
      object_version INTEGER NOT NULL DEFAULT 1,
      UNIQUE(category, name)
    );
    ''',
    '''
    CREATE TABLE IF NOT EXISTS tag_assignments (
      id TEXT PRIMARY KEY,
      tag_id TEXT NOT NULL REFERENCES tags(id),
      object_type TEXT NOT NULL,
      object_id TEXT NOT NULL,
      year INTEGER,
      assigned_at TEXT NOT NULL,
      removed_at TEXT,
      status TEXT NOT NULL,
      created_by TEXT NOT NULL REFERENCES users(id),
      batch_id TEXT,
      UNIQUE(tag_id, object_type, object_id, year)
    );
    ''',
    '''
    CREATE TABLE IF NOT EXISTS attachments (
      id TEXT PRIMARY KEY,
      original_name TEXT NOT NULL,
      attachment_type TEXT NOT NULL DEFAULT 'other',
      storage_path TEXT NOT NULL,
      mime_type TEXT NOT NULL,
      size_bytes INTEGER NOT NULL,
      content_hmac TEXT NOT NULL,
      encrypted_digest TEXT NOT NULL,
      encryption_key_id TEXT NOT NULL,
      attachment_status TEXT NOT NULL,
      created_at TEXT NOT NULL,
      created_by TEXT NOT NULL REFERENCES users(id),
      object_version INTEGER NOT NULL DEFAULT 1,
      UNIQUE(content_hmac)
    );
    ''',
    '''
    CREATE TABLE IF NOT EXISTS attachment_links (
      id TEXT PRIMARY KEY,
      attachment_id TEXT NOT NULL REFERENCES attachments(id),
      object_type TEXT NOT NULL,
      object_id TEXT NOT NULL,
      link_type TEXT NOT NULL,
      status TEXT NOT NULL,
      created_at TEXT NOT NULL,
      created_by TEXT NOT NULL REFERENCES users(id),
      batch_id TEXT,
      UNIQUE(attachment_id, object_type, object_id, link_type)
    );
    ''',
    '''
    CREATE TABLE IF NOT EXISTS saved_queries (
      id TEXT PRIMARY KEY,
      name TEXT NOT NULL,
      query_json TEXT NOT NULL,
      target_object_type TEXT NOT NULL,
      created_by TEXT NOT NULL REFERENCES users(id),
      created_at TEXT NOT NULL,
      updated_at TEXT NOT NULL,
      status TEXT NOT NULL
    );
    ''',
    '''
    CREATE TABLE IF NOT EXISTS report_templates (
      id TEXT PRIMARY KEY,
      name TEXT NOT NULL,
      template_type TEXT NOT NULL,
      template_version INTEGER NOT NULL,
      definition_json TEXT NOT NULL,
      status TEXT NOT NULL,
      created_by TEXT NOT NULL REFERENCES users(id),
      created_at TEXT NOT NULL,
      updated_at TEXT NOT NULL,
      UNIQUE(name, template_version)
    );
    ''',
    '''
    CREATE TABLE IF NOT EXISTS export_logs (
      id TEXT PRIMARY KEY,
      export_type TEXT NOT NULL,
      target_object_type TEXT NOT NULL,
      query_json TEXT,
      row_count INTEGER NOT NULL,
      file_name TEXT NOT NULL,
      file_digest_hmac TEXT NOT NULL,
      template_id TEXT REFERENCES report_templates(id),
      template_version INTEGER,
      created_by TEXT NOT NULL REFERENCES users(id),
      created_at TEXT NOT NULL,
      batch_id TEXT
    );
    ''',
    '''
    CREATE INDEX IF NOT EXISTS idx_report_templates_status
      ON report_templates(status, template_type, name, template_version);
    ''',
    '''
    CREATE INDEX IF NOT EXISTS idx_export_logs_created_at
      ON export_logs(created_at, export_type, template_id);
    ''',
    '''
    CREATE TABLE IF NOT EXISTS audit_logs (
      id TEXT PRIMARY KEY,
      log_type TEXT NOT NULL,
      user_id TEXT REFERENCES users(id),
      object_type TEXT,
      object_id TEXT,
      action TEXT NOT NULL,
      detail_json TEXT NOT NULL,
      previous_hash TEXT,
      log_hash TEXT NOT NULL,
      created_at TEXT NOT NULL
    );
    ''',
    '''
    CREATE INDEX IF NOT EXISTS idx_audit_logs_object
      ON audit_logs(object_type, object_id, created_at);
    ''',
    '''
    CREATE TABLE IF NOT EXISTS change_events (
      change_id TEXT PRIMARY KEY,
      replica_id TEXT NOT NULL REFERENCES replicas(replica_id),
      sequence_no INTEGER NOT NULL,
      object_type TEXT NOT NULL,
      object_id TEXT NOT NULL,
      operation TEXT NOT NULL CHECK (operation IN ('create', 'update', 'delete', 'restore')),
      event_origin TEXT NOT NULL CHECK (
        event_origin IN ('local_edit', 'sync_apply', 'system_restore', 'import', 'annual_rollover')
      ),
      source_change_id TEXT,
      field_changes_json TEXT NOT NULL,
      base_object_version INTEGER NOT NULL,
      new_object_version INTEGER NOT NULL,
      batch_id TEXT,
      actor TEXT NOT NULL REFERENCES users(id),
      device_info_json TEXT NOT NULL,
      created_at TEXT NOT NULL,
      UNIQUE(replica_id, sequence_no)
    );
    ''',
    '''
    CREATE INDEX IF NOT EXISTS idx_change_events_object
      ON change_events(object_type, object_id, created_at);
    ''',
    '''
    CREATE TABLE IF NOT EXISTS sync_states (
      id TEXT PRIMARY KEY,
      local_replica_id TEXT NOT NULL,
      remote_replica_id TEXT NOT NULL,
      last_seen_sequence_no INTEGER NOT NULL,
      version_vector_json TEXT NOT NULL,
      last_sync_session_id TEXT,
      updated_at TEXT NOT NULL,
      UNIQUE(local_replica_id, remote_replica_id)
    );
    ''',
    '''
    CREATE TABLE IF NOT EXISTS sync_sessions (
      id TEXT PRIMARY KEY,
      local_replica_id TEXT NOT NULL,
      remote_replica_id TEXT NOT NULL,
      remote_package_path TEXT NOT NULL,
      started_by TEXT NOT NULL REFERENCES users(id),
      started_at TEXT NOT NULL,
      finished_at TEXT,
      status TEXT NOT NULL,
      summary_json TEXT NOT NULL
    );
    ''',
    '''
    CREATE TABLE IF NOT EXISTS sync_conflicts (
      id TEXT PRIMARY KEY,
      sync_session_id TEXT NOT NULL REFERENCES sync_sessions(id),
      object_type TEXT NOT NULL,
      object_id TEXT NOT NULL,
      local_change_id TEXT REFERENCES change_events(change_id),
      remote_change_id TEXT,
      conflict_type TEXT NOT NULL,
      base_json TEXT,
      local_json TEXT,
      remote_json TEXT,
      resolution TEXT,
      resolved_json TEXT,
      status TEXT NOT NULL,
      resolved_by TEXT REFERENCES users(id),
      resolved_at TEXT
    );
    ''',
    '''
    CREATE INDEX IF NOT EXISTS idx_sync_conflicts_session_status
      ON sync_conflicts(sync_session_id, status);
    ''',
  ];
}
