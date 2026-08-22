import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart';

import '../../app/session/package_session.dart';
import '../../core/ids/id_generator.dart';
import '../../data/db/app_database.dart';
import '../../data/db/database_connection.dart';
import '../../data/package/data_package_store.dart';
import '../annual/annual_models.dart';
import '../common/write_context.dart';
import '../people/person_options.dart';
import 'data_health_models.dart';

final dataHealthServiceProvider = Provider<DataHealthService>(
  (ref) => const DataHealthService(),
);

final dataHealthWorkerProvider = Provider<DataHealthWorker>((ref) {
  final worker = DataHealthWorker();
  ref.onDispose(worker.dispose);
  return worker;
});

final dataHealthIssuesProvider = FutureProvider<List<DataHealthIssue>>((
  ref,
) async {
  final context = ref.watch(currentWriteContextProvider);
  if (context == null) return const <DataHealthIssue>[];
  final rows = context.database.raw.select('''
    SELECT i.*, s.action_route
    FROM data_health_issues i
    LEFT JOIN data_health_rule_state s ON s.code = i.rule_code
    WHERE i.resolved_at IS NULL
    ORDER BY
      CASE i.severity WHEN 'error' THEN 0 ELSE 1 END,
      i.last_detected_at DESC
    LIMIT 200;
  ''');
  return List.unmodifiable([
    for (final row in rows)
      DataHealthIssue(
        issueKey: row['issue_key'] as String,
        ruleCode: row['rule_code'] as String,
        entityType: row['entity_type'] as String,
        entityId: row['entity_id'] as String,
        villageId: row['village_id'] as String?,
        year: row['record_year'] as int?,
        severity: DataHealthSeverity.values.firstWhere(
          (severity) => severity.name == row['severity'],
          orElse: () => DataHealthSeverity.error,
        ),
        message: row['message'] as String,
        lastDetectedAt: DateTime.parse(row['last_detected_at'] as String),
        actionRoute: row['action_route'] as String?,
      ),
  ]);
});

final dataHealthReportProvider = FutureProvider<DataHealthReport>((ref) async {
  final context = ref.watch(currentWriteContextProvider);
  final session = ref.watch(packageSessionControllerProvider);
  if (context == null) {
    return DataHealthReport(
      generatedAt: DateTime.now().toUtc(),
      packagePath: session.packagePath,
      results: const [
        DataHealthCheckResult(
          code: 'package_not_authenticated',
          category: '打开状态',
          title: '数据包未登录',
          severity: DataHealthSeverity.error,
          count: 1,
          message: '请先打开数据包并输入密码后再执行数据体检。',
          actionHint: '返回数据包选择或登录页面',
          actionRoute: '/package/select',
        ),
      ],
    );
  }

  final packagePath = session.packagePath;
  final directory = packagePath == null ? null : Directory(packagePath);
  final service = ref.watch(dataHealthServiceProvider);
  final cached = service.loadLatest(context, packageDirectory: directory);
  if (cached != null) return cached;
  if (directory != null) {
    return ref
        .watch(dataHealthWorkerProvider)
        .run(
          packageDirectory: directory,
          databaseKey: context.hmacKey,
          mode: DataHealthMode.quick,
        );
  }
  return service.run(
    context,
    packageDirectory: directory,
    mode: DataHealthMode.quick,
  );
});

class DataHealthService {
  const DataHealthService();

  Future<DataHealthReport> run(
    WriteContext context, {
    Directory? packageDirectory,
    DataHealthMode mode = DataHealthMode.deep,
    DataHealthScope scope = const DataHealthScope(),
    bool useCache = false,
  }) async {
    if (useCache) {
      final cached = loadLatest(context, packageDirectory: packageDirectory);
      if (cached != null && !cached.isStale) return cached;
    }

    return _runOnDatabase(
      context.database.raw,
      packageDirectory: packageDirectory,
      mode: mode,
      scope: scope,
    );
  }

  DataHealthReport _runOnDatabase(
    Database database, {
    required Directory? packageDirectory,
    required DataHealthMode mode,
    required DataHealthScope scope,
    void Function(DataHealthProgress progress)? onProgress,
  }) {
    final stopwatch = Stopwatch()..start();
    final generatedAt = DateTime.now().toUtc();
    final results = <DataHealthCheckResult>[];
    results.addAll(_packageFileChecks(packageDirectory));
    onProgress?.call(
      const DataHealthProgress(
        label: '数据包文件',
        completedSteps: 1,
        totalSteps: 4,
      ),
    );
    results.addAll(_databaseChecks(database, mode: mode));
    onProgress?.call(
      const DataHealthProgress(
        label: '数据库结构',
        completedSteps: 2,
        totalSteps: 4,
      ),
    );
    results.addAll(_businessDataChecks(database, mode: mode));
    onProgress?.call(
      const DataHealthProgress(label: '业务数据', completedSteps: 3, totalSteps: 4),
    );
    results.addAll(_traceChecks(database, mode: mode));
    onProgress?.call(
      const DataHealthProgress(
        label: '追溯与同步',
        completedSteps: 4,
        totalSteps: 4,
      ),
    );

    results.sort(_compareResult);
    stopwatch.stop();
    final report = DataHealthReport(
      generatedAt: generatedAt,
      packagePath: packageDirectory?.path,
      results: List.unmodifiable(results),
      mode: mode,
      duration: stopwatch.elapsed,
      runId: const IdGenerator().newId(),
    );
    _persistReport(
      database,
      report,
      packageDirectory: packageDirectory,
      scope: scope,
    );
    return report;
  }

  Future<DataHealthReport> runQuick(
    WriteContext context, {
    Directory? packageDirectory,
    DataHealthScope scope = const DataHealthScope(),
    bool force = false,
  }) {
    final cached = loadLatest(context, packageDirectory: packageDirectory);
    if (!force && cached != null && !cached.isStale) {
      return Future.value(cached);
    }
    final mode = !force && cached != null && cached.pendingChangeCount <= 10000
        ? DataHealthMode.incremental
        : DataHealthMode.quick;
    return run(
      context,
      packageDirectory: packageDirectory,
      mode: mode,
      scope: scope,
    );
  }

  DataHealthReport? loadLatest(
    WriteContext context, {
    Directory? packageDirectory,
  }) {
    final database = context.database.raw;
    final runs = database.select('''
      SELECT *
      FROM data_health_runs
      WHERE status = 'completed'
      ORDER BY finished_at DESC
      LIMIT 1;
    ''');
    if (runs.isEmpty) return null;

    final run = runs.single;
    final resultRows = database.select('''
      SELECT *
      FROM data_health_rule_state
      ORDER BY code;
    ''');
    if (resultRows.isEmpty) return null;

    final currentRevision = _dataRevision(database, packageDirectory);
    final pendingChanges = _pendingChangeCount(database);
    return DataHealthReport(
      generatedAt: DateTime.parse(run['finished_at'] as String),
      packagePath: run['package_path'] as String?,
      mode: _modeFromName(run['mode'] as String),
      duration: Duration(milliseconds: _intValue(run['duration_ms'])),
      pendingChangeCount: pendingChanges,
      isStale: currentRevision != run['data_revision'],
      runId: run['id'] as String,
      results: List.unmodifiable([
        for (final row in resultRows)
          DataHealthCheckResult(
            code: row['code'] as String,
            category: row['category'] as String,
            title: row['title'] as String,
            severity: _severityFromName(row['severity'] as String),
            count: _intValue(row['issue_count']),
            message: row['message'] as String,
            actionHint: row['action_hint'] as String?,
            actionRoute: row['action_route'] as String?,
            duration: Duration(milliseconds: _intValue(row['duration_ms'])),
          ),
      ]),
    );
  }

  bool isCurrent(
    WriteContext context,
    DataHealthReport report, {
    Directory? packageDirectory,
  }) {
    if (report.runId == null || report.isStale) return false;
    final rows = context.database.raw.select(
      '''
      SELECT data_revision
      FROM data_health_runs
      WHERE id = ? AND status = 'completed'
      LIMIT 1;
      ''',
      [report.runId],
    );
    return rows.isNotEmpty &&
        rows.single['data_revision'] ==
            _dataRevision(context.database.raw, packageDirectory);
  }

  List<DataHealthCheckResult> _packageFileChecks(Directory? directory) {
    if (directory == null) {
      return const [
        DataHealthCheckResult(
          code: 'package_path_missing',
          category: '数据包文件',
          title: '数据包路径',
          severity: DataHealthSeverity.error,
          count: 1,
          message: '当前会话没有数据包目录，无法检查 U 盘数据包文件结构。',
          actionHint: '重新选择数据包目录',
          actionRoute: '/package/select',
        ),
      ];
    }

    final missingRequired = <String>[
      if (!File(
        p.join(directory.path, DataPackageStore.packageJsonName),
      ).existsSync())
        DataPackageStore.packageJsonName,
      if (!File(
        p.join(directory.path, DataPackageStore.packageManifestName),
      ).existsSync())
        DataPackageStore.packageManifestName,
      if (!File(
        p.join(directory.path, DataPackageStore.databaseRelativePath),
      ).existsSync())
        DataPackageStore.databaseRelativePath,
    ];

    final missingDirectories = <String>[
      for (final name in const ['attachments', 'backups', 'sync'])
        if (!Directory(p.join(directory.path, name)).existsSync()) name,
    ];

    final pendingCommitFile = File(
      p.join(directory.path, DataPackageStore.pendingCommitName),
    );
    final lockFile = File(
      p.join(directory.path, DataPackageStore.lockFileName),
    );

    return [
      _result(
        code: 'package_required_files',
        category: '数据包文件',
        title: '必要文件结构',
        severity: missingRequired.isEmpty
            ? DataHealthSeverity.pass
            : DataHealthSeverity.error,
        count: missingRequired.length,
        message: missingRequired.isEmpty
            ? 'package.json、package.manifest 和主数据库文件均存在。'
            : '缺少必要文件：${missingRequired.join('、')}。',
        actionHint: missingRequired.isEmpty ? null : '从软件生成的备份恢复数据包',
        actionRoute: missingRequired.isEmpty ? null : '/app/data/restore',
      ),
      _result(
        code: 'package_workspace_directories',
        category: '数据包文件',
        title: '工作目录结构',
        severity: missingDirectories.isEmpty
            ? DataHealthSeverity.pass
            : DataHealthSeverity.warning,
        count: missingDirectories.length,
        message: missingDirectories.isEmpty
            ? '附件、备份和同步工作目录均存在。'
            : '缺少工作目录：${missingDirectories.join('、')}。',
        actionHint: missingDirectories.isEmpty ? null : '使用软件内迁移重新生成完整数据包',
        actionRoute: missingDirectories.isEmpty ? null : '/app/data/migrate',
      ),
      _result(
        code: 'package_session_lock',
        category: '打开状态',
        title: '会话锁',
        severity: lockFile.existsSync()
            ? DataHealthSeverity.pass
            : DataHealthSeverity.warning,
        count: lockFile.existsSync() ? 0 : 1,
        message: lockFile.existsSync()
            ? '当前数据包已由本软件会话锁定，防止多窗口同时写入。'
            : '当前打开的数据包缺少会话锁，存在绕过软件直接复制或异常关闭的风险。',
        actionHint: lockFile.existsSync() ? null : '关闭后重新打开数据包',
        actionRoute: lockFile.existsSync() ? null : '/package/select',
      ),
      _result(
        code: 'package_lock_payload',
        category: '打开状态',
        title: '锁文件内容',
        severity: _lockPayloadIssue(lockFile) == null
            ? DataHealthSeverity.pass
            : DataHealthSeverity.warning,
        count: _lockPayloadIssue(lockFile) == null ? 0 : 1,
        message: _lockPayloadIssue(lockFile) ?? '锁文件包含账号、进程和创建时间信息。',
        actionHint: _lockPayloadIssue(lockFile) == null ? null : '关闭后重新打开数据包',
        actionRoute: _lockPayloadIssue(lockFile) == null
            ? null
            : '/package/select',
      ),
      _result(
        code: 'package_pending_commit',
        category: '打开状态',
        title: '未完成提交标记',
        severity: pendingCommitFile.existsSync()
            ? DataHealthSeverity.error
            : DataHealthSeverity.pass,
        count: pendingCommitFile.existsSync() ? 1 : 0,
        message: pendingCommitFile.existsSync()
            ? '发现 pending.commit，说明上次备份、恢复、迁移或同步流程未闭合。'
            : '未发现 pending.commit，数据包没有未闭合提交标记。',
        actionHint: pendingCommitFile.existsSync() ? '进入修复页面清除异常标记' : null,
        actionRoute: pendingCommitFile.existsSync() ? '/package/repair' : null,
      ),
    ];
  }

  List<DataHealthCheckResult> _databaseChecks(
    Database database, {
    required DataHealthMode mode,
  }) {
    return [
      _guarded(
        code: 'database_integrity_check',
        category: '数据库结构',
        title: 'SQLite 完整性',
        actionRoute: '/app/data/restore',
        check: () {
          final integrity = mode == DataHealthMode.deep
              ? _runIntegrityCheck(database)
              : _runQuickCheck(database);
          return _result(
            code: 'database_integrity_check',
            category: '数据库结构',
            title: 'SQLite 完整性',
            severity: integrity.isValid
                ? DataHealthSeverity.pass
                : DataHealthSeverity.error,
            count: integrity.isValid ? 0 : integrity.messages.length,
            message: integrity.isValid
                ? mode == DataHealthMode.deep
                      ? 'PRAGMA integrity_check 返回 ok。'
                      : 'PRAGMA quick_check 返回 ok。'
                : '数据库完整性检查失败：${integrity.messages.join('；')}。',
            actionHint: integrity.isValid ? null : '停止写入并从最近备份恢复',
            actionRoute: integrity.isValid ? null : '/app/data/restore',
          );
        },
      ),
      _guarded(
        code: 'database_schema_version',
        category: '数据库结构',
        title: '数据库版本',
        actionRoute: '/app/data/migrate',
        check: () {
          final version = _pragmaInt(database, 'user_version');
          final expected = AppDatabase.schemaVersion;
          final matches = version == expected;
          return _result(
            code: 'database_schema_version',
            category: '数据库结构',
            title: '数据库版本',
            severity: matches
                ? DataHealthSeverity.pass
                : DataHealthSeverity.error,
            count: matches ? 0 : 1,
            message: matches
                ? '数据库版本为 $version，与当前软件结构一致。'
                : '数据库版本为 $version，当前软件要求版本 $expected。',
            actionHint: matches ? null : '使用软件内迁移或恢复到兼容数据包',
            actionRoute: matches ? null : '/app/data/migrate',
          );
        },
      ),
      _guarded(
        code: 'database_required_tables',
        category: '数据库结构',
        title: '核心数据表',
        actionRoute: '/app/data/restore',
        check: () => _requiredTablesCheck(database),
      ),
      if (mode == DataHealthMode.deep)
        _guarded(
          code: 'database_foreign_keys',
          category: '数据库结构',
          title: '外键一致性',
          actionRoute: '/app/data/restore',
          check: () {
            final rows = database.select('PRAGMA foreign_key_check;');
            return _result(
              code: 'database_foreign_keys',
              category: '数据库结构',
              title: '外键一致性',
              severity: rows.isEmpty
                  ? DataHealthSeverity.pass
                  : DataHealthSeverity.error,
              count: rows.length,
              message: rows.isEmpty
                  ? '所有外键引用均有效。'
                  : '发现 ${rows.length} 条外键断裂记录。',
              actionHint: rows.isEmpty ? null : '从备份恢复或进入修复流程',
              actionRoute: rows.isEmpty ? null : '/app/data/restore',
            );
          },
        )
      else
        _result(
          code: 'database_foreign_keys',
          category: '数据库结构',
          title: '外键一致性',
          severity: DataHealthSeverity.pass,
          count: 0,
          message: '快速体检依赖已启用的外键约束；深度体检将执行全量外键检查。',
        ),
      _countCheck(
        database,
        code: 'database_package_meta_rows',
        category: '数据库结构',
        title: '数据包元信息',
        sql: 'SELECT ABS(COUNT(*) - 1) AS count FROM package_meta;',
        issueSeverity: DataHealthSeverity.error,
        healthyMessage: '数据包元信息唯一且可识别。',
        issueMessage: 'package_meta 必须且只能有 1 条记录。',
        actionHint: '从备份恢复或重新迁移生成数据包',
        actionRoute: '/app/data/restore',
      ),
      _countCheck(
        database,
        code: 'database_replica_meta',
        category: '数据库结构',
        title: '副本元信息',
        sql: '''
          SELECT COUNT(*) AS count
          FROM package_meta pm
          LEFT JOIN replicas r ON r.replica_id = pm.local_replica_id
          WHERE r.replica_id IS NULL OR r.status <> 'active';
        ''',
        issueSeverity: DataHealthSeverity.error,
        healthyMessage: '本地 replica 与数据包元信息一致。',
        issueMessage: '本地 replica 缺失或不是 active 状态。',
        actionHint: '使用软件内迁移重新生成副本',
        actionRoute: '/app/data/migrate',
      ),
      _countCheck(
        database,
        code: 'database_sequence_counter',
        category: '数据库结构',
        title: '副本序列计数器',
        sql: '''
          SELECT COUNT(*) AS count
          FROM replicas r
          LEFT JOIN replica_sequence_counters c
            ON c.replica_id = r.replica_id
          WHERE r.status = 'active' AND c.replica_id IS NULL;
        ''',
        issueSeverity: DataHealthSeverity.error,
        healthyMessage: 'active replica 均有序列计数器。',
        issueMessage: '存在 active replica 缺少序列计数器，后续追溯和同步会失败。',
        actionHint: '使用软件内迁移重新生成副本',
        actionRoute: '/app/data/migrate',
      ),
    ];
  }

  List<DataHealthCheckResult> _businessDataChecks(
    Database database, {
    required DataHealthMode mode,
  }) {
    if (mode != DataHealthMode.incremental) {
      return _businessDataChecksFull(database, mode: mode);
    }

    final cached = _loadRuleStateResults(database);
    if (!_businessRuleCodes.every(cached.containsKey)) {
      return _businessDataChecksFull(database, mode: DataHealthMode.quick);
    }
    final changedTypes = _changedObjectTypes(database);
    const broadBusinessTypes = {
      'person',
      'household',
      'household_membership',
      'village',
      'town',
    };
    if (changedTypes.any(broadBusinessTypes.contains)) {
      return _businessDataChecksFull(database, mode: DataHealthMode.quick);
    }

    final replacements = <String, DataHealthCheckResult>{};
    if (changedTypes.contains('medical_record') ||
        changedTypes.contains('social_security_record')) {
      final result = _annualChecks(database, mode: DataHealthMode.incremental);
      replacements[result.code] = result;
    }
    if (changedTypes.contains('tag') ||
        changedTypes.contains('tag_assignment')) {
      final result = _tagChecks(database);
      replacements[result.code] = result;
    }
    if (changedTypes.contains('custom_field_definition') ||
        changedTypes.contains('custom_field_value')) {
      final result = _customFieldChecks(database);
      replacements[result.code] = result;
    }
    if (changedTypes.contains('user')) {
      final result = _temporaryUserCheck(database);
      replacements[result.code] = result;
    }
    return [
      for (final code in _businessRuleCodes)
        replacements[code] ?? cached[code]!,
    ];
  }

  List<DataHealthCheckResult> _businessDataChecksFull(
    Database database, {
    required DataHealthMode mode,
  }) {
    return [
      _countCheck(
        database,
        code: 'person_without_household',
        category: '家庭关系',
        title: '人员入户',
        sql: '''
          SELECT COUNT(*) AS count
          FROM persons p
          LEFT JOIN household_memberships hm
            ON hm.person_id = p.id AND hm.is_current = 1
          WHERE p.status <> 'deleted' AND hm.id IS NULL;
        ''',
        issueSeverity: DataHealthSeverity.warning,
        healthyMessage: '所有未删除人员均已关联当前家庭。',
        issueMessage: '存在未关联当前家庭的人员。',
        actionHint: '进入人员档案执行“加入家庭”或在家庭中添加成员',
        actionRoute: '/app/query',
      ),
      _countCheck(
        database,
        code: 'household_without_head',
        category: '家庭关系',
        title: '家庭户主',
        sql: '''
          SELECT COUNT(*) AS count
          FROM households h
          LEFT JOIN household_memberships hm
            ON hm.household_id = h.id
           AND hm.is_current = 1
           AND hm.is_household_head = 1
          WHERE h.household_status <> 'deleted'
            AND h.deleted_at IS NULL
            AND hm.id IS NULL;
        ''',
        issueSeverity: DataHealthSeverity.warning,
        healthyMessage: '所有有效家庭均有当前户主。',
        issueMessage: '存在没有当前户主的家庭。',
        actionHint: '进入家庭详情设置户主',
        actionRoute: '/app/households',
      ),
      mode == DataHealthMode.deep
          ? _countCheck(
              database,
              code: 'household_multiple_heads',
              category: '家庭关系',
              title: '一个家庭多个户主',
              sql: '''
          SELECT COUNT(*) AS count
          FROM (
            SELECT household_id
            FROM household_memberships
            WHERE is_current = 1 AND is_household_head = 1
            GROUP BY household_id
            HAVING COUNT(*) > 1
          ) duplicated_heads;
        ''',
              issueSeverity: DataHealthSeverity.error,
              healthyMessage: '每个家庭最多只有一个当前户主。',
              issueMessage: '存在一个家庭多个当前户主。',
              actionHint: '进入家庭详情保留唯一户主',
              actionRoute: '/app/households',
            )
          : _constraintBackedResult(
              code: 'household_multiple_heads',
              category: '家庭关系',
              title: '一个家庭多个户主',
              message: '当前户主唯一索引有效，深度体检将复核历史数据。',
            ),
      mode == DataHealthMode.deep
          ? _countCheck(
              database,
              code: 'person_multiple_households',
              category: '家庭关系',
              title: '一个人员多个家庭',
              sql: '''
          SELECT COUNT(*) AS count
          FROM (
            SELECT person_id
            FROM household_memberships
            WHERE is_current = 1
            GROUP BY person_id
            HAVING COUNT(*) > 1
          ) duplicated_memberships;
        ''',
              issueSeverity: DataHealthSeverity.error,
              healthyMessage: '每个人最多只有一个当前家庭。',
              issueMessage: '存在一个人员关联多个当前家庭。',
              actionHint: '进入家庭详情清理多余当前成员关系',
              actionRoute: '/app/households',
            )
          : _constraintBackedResult(
              code: 'person_multiple_households',
              category: '家庭关系',
              title: '一个人员多个家庭',
              message: '当前家庭唯一索引有效，深度体检将复核历史数据。',
            ),
      _countCheck(
        database,
        code: 'household_member_village_mismatch',
        category: '家庭关系',
        title: '家庭与人员所属村',
        sql: '''
          SELECT COUNT(*) AS count
          FROM household_memberships hm
          JOIN persons p ON p.id = hm.person_id
          JOIN households h ON h.id = hm.household_id
          WHERE hm.is_current = 1
            AND p.status <> 'deleted'
            AND h.household_status <> 'deleted'
            AND h.deleted_at IS NULL
            AND p.current_village_id <> h.village_id;
        ''',
        issueSeverity: DataHealthSeverity.error,
        healthyMessage: '所有当前家庭成员均与家庭属于同一个村。',
        issueMessage: '存在当前家庭成员与家庭所属村不一致。',
        actionHint: '先迁移人员所属村或重新建立家庭关系',
        actionRoute: '/app/households',
      ),
      _countCheck(
        database,
        code: 'membership_deleted_objects',
        category: '家庭关系',
        title: '当前成员引用状态',
        sql: '''
          SELECT COUNT(*) AS count
          FROM household_memberships hm
          LEFT JOIN persons p ON p.id = hm.person_id
          LEFT JOIN households h ON h.id = hm.household_id
          WHERE hm.is_current = 1
            AND (
              p.id IS NULL OR p.status = 'deleted' OR
              h.id IS NULL OR h.household_status = 'deleted' OR
              h.deleted_at IS NOT NULL
            );
        ''',
        issueSeverity: DataHealthSeverity.error,
        healthyMessage: '当前家庭成员没有引用已删除人员或已删除家庭。',
        issueMessage: '存在当前成员关系指向已删除人员或已删除家庭。',
        actionHint: '进入家庭详情移除异常成员关系',
        actionRoute: '/app/households',
      ),
      ..._personAggregateChecks(database),
      mode == DataHealthMode.deep
          ? _countCheck(
              database,
              code: 'person_duplicate_id_card_hmac',
              category: '人员证件',
              title: '身份证唯一性',
              sql: '''
          SELECT COUNT(*) AS count
          FROM (
            SELECT id_card_hmac
            FROM persons
            WHERE status <> 'deleted'
              AND id_card_hmac IS NOT NULL
              AND TRIM(id_card_hmac) <> ''
            GROUP BY id_card_hmac
            HAVING COUNT(*) > 1
          ) duplicated_id_cards;
        ''',
              issueSeverity: DataHealthSeverity.error,
              healthyMessage: '身份证 HMAC 没有重复。',
              issueMessage: '存在重复身份证 HMAC，人员身份唯一性被破坏。',
              actionHint: '进入人员查询核对重复档案',
              actionRoute: '/app/query',
            )
          : _constraintBackedResult(
              code: 'person_duplicate_id_card_hmac',
              category: '人员证件',
              title: '身份证唯一性',
              message: '有效身份证 HMAC 唯一索引有效，深度体检将复核历史数据。',
            ),
      _countCheck(
        database,
        code: 'person_duplicate_id_card_text',
        category: '人员证件',
        title: '身份证明文重复',
        sql: '''
          SELECT COUNT(*) AS count
          FROM (
            SELECT LOWER(TRIM(id_card_no)) AS id_card_no
            FROM persons
            WHERE status <> 'deleted'
              AND id_card_no IS NOT NULL
              AND TRIM(id_card_no) <> ''
            GROUP BY LOWER(TRIM(id_card_no))
            HAVING COUNT(*) > 1
          ) duplicated_id_cards;
        ''',
        issueSeverity: DataHealthSeverity.error,
        healthyMessage: '身份证明文没有重复。',
        issueMessage: '存在重复身份证号，可能是导入或同步冲突未处理。',
        actionHint: '进入人员查询核对重复档案',
        actionRoute: '/app/query',
      ),
      _annualChecks(database, mode: mode),
      _tagChecks(database),
      _customFieldChecks(database),
      _temporaryUserCheck(database),
    ];
  }

  DataHealthCheckResult _temporaryUserCheck(Database database) {
    return _countCheck(
      database,
      code: 'temporary_user_expired_active',
      category: '账号权限',
      title: '临时账号有效期',
      sql: '''
        SELECT COUNT(*) AS count
        FROM users
        WHERE account_type = 'temporary'
          AND status = 'active'
          AND valid_to IS NOT NULL
          AND valid_to < ?;
      ''',
      args: [DateTime.now().toUtc().toIso8601String()],
      issueSeverity: DataHealthSeverity.warning,
      healthyMessage: '没有过期仍启用的临时账号。',
      issueMessage: '存在已过期但仍启用的临时账号。',
      actionHint: '进入系统设置停用或调整临时账号',
      actionRoute: '/app/settings',
    );
  }

  List<DataHealthCheckResult> _personAggregateChecks(Database database) {
    final stopwatch = Stopwatch()..start();
    try {
      final row = database
          .select(
            '''
            SELECT
              SUM(CASE WHEN id_card_no IS NULL OR TRIM(id_card_no) = ''
                       THEN 1 ELSE 0 END) AS missing_id_card,
              SUM(CASE WHEN population_status NOT IN (
                'normal', '正常', '迁入', '迁出', '死亡', 'dead', 'death',
                'deceased', '注销', '失联', '暂住'
              ) THEN 1 ELSE 0 END) AS invalid_population_status,
              SUM(CASE WHEN birth_date IS NULL OR TRIM(birth_date) = ''
                       THEN 1 ELSE 0 END) AS missing_birth_date,
              SUM(CASE
                WHEN birth_date IS NOT NULL AND TRIM(birth_date) <> '' AND (
                  STRFTIME('%Y-%m-%d', TRIM(birth_date)) IS NULL
                  OR STRFTIME('%Y-%m-%d', TRIM(birth_date)) <> TRIM(birth_date)
                  OR DATE(TRIM(birth_date)) > DATE('now', 'localtime')
                  OR DATE(TRIM(birth_date)) <= DATE('now', 'localtime', '-151 years')
                  OR (
                    LENGTH(TRIM(id_card_no)) = 18
                    AND SUBSTR(TRIM(id_card_no), 7, 4) || '-' ||
                        SUBSTR(TRIM(id_card_no), 11, 2) || '-' ||
                        SUBSTR(TRIM(id_card_no), 13, 2) <> TRIM(birth_date)
                  )
                  OR (
                    LENGTH(TRIM(id_card_no)) = 15
                    AND '19' || SUBSTR(TRIM(id_card_no), 7, 2) || '-' ||
                        SUBSTR(TRIM(id_card_no), 9, 2) || '-' ||
                        SUBSTR(TRIM(id_card_no), 11, 2) <> TRIM(birth_date)
                  )
                ) THEN 1 ELSE 0
              END) AS invalid_birth_date,
              SUM(CASE WHEN education_level NOT IN (
                ${_placeholders(PersonOptions.educationLevels.length)}
              ) THEN 1 ELSE 0 END) AS education_invalid,
              SUM(CASE WHEN school_status NOT IN (
                ${_placeholders(PersonOptions.schoolStatuses.length)}
              ) THEN 1 ELSE 0 END) AS school_invalid,
              SUM(CASE WHEN marital_status NOT IN (
                ${_placeholders(PersonOptions.maritalStatuses.length)}
              ) THEN 1 ELSE 0 END) AS marital_invalid,
              SUM(CASE WHEN work_ability_status NOT IN (
                ${_placeholders(PersonOptions.workAbilityStatuses.length)}
              ) THEN 1 ELSE 0 END) AS ability_invalid,
              SUM(CASE WHEN education_level = 'unknown'
                         OR school_status = 'unknown'
                         OR marital_status = 'unknown'
                         OR work_ability_status = 'unknown'
                       THEN 1 ELSE 0 END) AS unknown_count
            FROM persons
            WHERE status <> 'deleted';
            ''',
            [
              for (final option in PersonOptions.educationLevels) option.code,
              for (final option in PersonOptions.schoolStatuses) option.code,
              for (final option in PersonOptions.maritalStatuses) option.code,
              for (final option in PersonOptions.workAbilityStatuses)
                option.code,
            ],
          )
          .single;
      stopwatch.stop();
      final duration = stopwatch.elapsed;
      final missingIdCard = _intValue(row['missing_id_card']);
      final invalidPopulation = _intValue(row['invalid_population_status']);
      final missingBirthDate = _intValue(row['missing_birth_date']);
      final invalidBirthDate = _intValue(row['invalid_birth_date']);
      final profileErrors = <String, int>{
        '学历枚举不合法': _intValue(row['education_invalid']),
        '在校状态不合法': _intValue(row['school_invalid']),
        '婚姻状态不合法': _intValue(row['marital_invalid']),
        '劳动能力状态不合法': _intValue(row['ability_invalid']),
      };
      final unknownCount = _intValue(row['unknown_count']);
      final profileErrorCount = profileErrors.values.fold(
        0,
        (sum, value) => sum + value,
      );
      final profileIssues = [
        for (final entry in profileErrors.entries)
          if (entry.value > 0) '${entry.key}：${entry.value}',
        if (unknownCount > 0) '关键画像字段未核实：$unknownCount',
      ];
      return [
        _aggregateResult(
          code: 'person_missing_id_card',
          category: '人员证件',
          title: '身份证号完整性',
          count: missingIdCard,
          issueSeverity: DataHealthSeverity.warning,
          healthyMessage: '所有未删除人员均已录入身份证号。',
          issueMessage: '存在未录入身份证号的人员。',
          actionHint: '进入人员档案补录身份证号',
          actionRoute: '/app/query',
          duration: duration,
        ),
        _aggregateResult(
          code: 'person_invalid_population_status',
          category: '人员状态',
          title: '人口状态枚举',
          count: invalidPopulation,
          issueSeverity: DataHealthSeverity.error,
          healthyMessage: '所有人口状态均在软件支持范围内。',
          issueMessage: '存在软件无法识别的人口状态。',
          actionHint: '进入人员档案修正人口状态',
          actionRoute: '/app/query',
          duration: duration,
        ),
        _aggregateResult(
          code: 'person_missing_birth_date',
          category: '人口画像',
          title: '出生日期完整性',
          count: missingBirthDate,
          issueSeverity: DataHealthSeverity.warning,
          healthyMessage: '所有未删除人员均已录入出生日期。',
          issueMessage: '存在未录入出生日期的人员，年龄模块和适龄儿童指标会受影响。',
          actionHint: '进入人员档案补录出生日期',
          actionRoute: '/app/query',
          duration: duration,
        ),
        _aggregateResult(
          code: 'person_invalid_birth_date',
          category: '人口画像',
          title: '出生日期有效性',
          count: invalidBirthDate,
          issueSeverity: DataHealthSeverity.error,
          healthyMessage: '所有已登记出生日期均合法，并与身份证信息一致。',
          issueMessage: '存在格式错误、年龄超出范围或与身份证不一致的出生日期。',
          actionHint: '进入人员档案修正出生日期',
          actionRoute: '/app/people',
          duration: duration,
        ),
        _result(
          code: 'population_profile_quality',
          category: '人口画像',
          title: '教育婚育劳动力字段',
          severity: profileErrorCount > 0
              ? DataHealthSeverity.error
              : unknownCount > 0
              ? DataHealthSeverity.warning
              : DataHealthSeverity.pass,
          count: profileErrorCount + unknownCount,
          message: profileIssues.isEmpty
              ? '教育、婚育和劳动力画像字段均已规范维护。'
              : profileIssues.join('；'),
          actionHint: profileIssues.isEmpty ? null : '进入人员档案补录画像字段',
          actionRoute: profileIssues.isEmpty ? null : '/app/people',
        ).copyWith(duration: duration),
      ];
    } on Object catch (error) {
      stopwatch.stop();
      return [
        for (final metadata in const [
          ('person_missing_id_card', '人员证件', '身份证号完整性'),
          ('person_invalid_population_status', '人员状态', '人口状态枚举'),
          ('person_missing_birth_date', '人口画像', '出生日期完整性'),
          ('person_invalid_birth_date', '人口画像', '出生日期有效性'),
          ('population_profile_quality', '人口画像', '教育婚育劳动力字段'),
        ])
          _result(
            code: metadata.$1,
            category: metadata.$2,
            title: metadata.$3,
            severity: DataHealthSeverity.error,
            count: 1,
            message: '体检项执行失败：$error。',
            actionHint: '检查数据库结构或从备份恢复',
            actionRoute: '/app/data/restore',
          ).copyWith(duration: stopwatch.elapsed),
      ];
    }
  }

  DataHealthCheckResult _aggregateResult({
    required String code,
    required String category,
    required String title,
    required int count,
    required DataHealthSeverity issueSeverity,
    required String healthyMessage,
    required String issueMessage,
    required String actionHint,
    required String actionRoute,
    required Duration duration,
  }) {
    return _result(
      code: code,
      category: category,
      title: title,
      severity: count == 0 ? DataHealthSeverity.pass : issueSeverity,
      count: count,
      message: count == 0 ? healthyMessage : '$issueMessage 数量：$count。',
      actionHint: count == 0 ? null : actionHint,
      actionRoute: count == 0 ? null : actionRoute,
    ).copyWith(duration: duration);
  }

  DataHealthCheckResult _constraintBackedResult({
    required String code,
    required String category,
    required String title,
    required String message,
  }) {
    return _result(
      code: code,
      category: category,
      title: title,
      severity: DataHealthSeverity.pass,
      count: 0,
      message: message,
    );
  }

  DataHealthCheckResult _annualChecks(
    Database database, {
    required DataHealthMode mode,
  }) {
    return _groupedCountCheck(
      database,
      code: 'annual_record_quality',
      category: '年度数据',
      title: '医保社保记录',
      checks: [
        _GroupedSqlCheck(
          sql:
              '''
            SELECT COUNT(*) AS count
            FROM medical_records
            WHERE status NOT IN (${_placeholders(AnnualRecordOptions.medicalStatuses.length)});
          ''',
          args: AnnualRecordOptions.medicalStatuses,
          label: '医保状态不合法',
          severity: DataHealthSeverity.error,
        ),
        _GroupedSqlCheck(
          sql:
              '''
            SELECT COUNT(*) AS count
            FROM social_security_records
            WHERE status NOT IN (${_placeholders(AnnualRecordOptions.socialStatuses.length)});
          ''',
          args: AnnualRecordOptions.socialStatuses,
          label: '社保状态不合法',
          severity: DataHealthSeverity.error,
        ),
        if (mode == DataHealthMode.deep)
          const _GroupedSqlCheck(
            sql: '''
            SELECT COUNT(*) AS count
            FROM (
              SELECT person_id, year
              FROM medical_records
              GROUP BY person_id, year
              HAVING COUNT(*) > 1
            ) duplicated_medical;
          ''',
            label: '医保年度重复',
            severity: DataHealthSeverity.error,
          ),
        if (mode == DataHealthMode.deep)
          const _GroupedSqlCheck(
            sql: '''
            SELECT COUNT(*) AS count
            FROM (
              SELECT person_id, year, security_type
              FROM social_security_records
              GROUP BY person_id, year, security_type
              HAVING COUNT(*) > 1
            ) duplicated_social;
          ''',
            label: '社保年度重复',
            severity: DataHealthSeverity.error,
          ),
        const _GroupedSqlCheck(
          sql: '''
            SELECT COUNT(*) AS count
            FROM (
              SELECT id FROM medical_records WHERE year < 1900 OR year > 2100
              UNION ALL
              SELECT id FROM social_security_records WHERE year < 1900 OR year > 2100
            ) invalid_years;
          ''',
          label: '年度超出范围',
          severity: DataHealthSeverity.error,
        ),
        const _GroupedSqlCheck(
          sql: '''
            SELECT COUNT(DISTINCT p.id) AS count
            FROM persons p
            WHERE p.status <> 'deleted'
              AND p.population_status IN ('dead', 'death', 'deceased', '死亡')
              AND (
                EXISTS (
                  SELECT 1
                  FROM medical_records mr
                  WHERE mr.person_id = p.id
                    AND mr.status IN ('paid', 'remote_paid')
                )
                OR EXISTS (
                  SELECT 1
                  FROM social_security_records sr
                  WHERE sr.person_id = p.id
                    AND sr.status IN ('active', 'paid', 'remote_paid')
                )
              );
          ''',
          label: '死亡人员仍有参保/缴费',
          severity: DataHealthSeverity.warning,
        ),
        const _GroupedSqlCheck(
          sql: '''
            SELECT COUNT(*) AS count
            FROM (
              SELECT mr.id
              FROM medical_records mr
              JOIN persons p ON p.id = mr.person_id
              WHERE p.status = 'deleted'
              UNION ALL
              SELECT sr.id
              FROM social_security_records sr
              JOIN persons p ON p.id = sr.person_id
              WHERE p.status = 'deleted'
            ) deleted_person_records;
          ''',
          label: '年度记录指向已删除人员',
          severity: DataHealthSeverity.warning,
        ),
      ],
      healthyMessage: '医保、社保年度记录状态、唯一性和人员状态均正常。',
      actionHint: '进入年度维护或人员档案修正记录',
      actionRoute: '/app/annual',
    );
  }

  DataHealthCheckResult _tagChecks(Database database) {
    return _groupedCountCheck(
      database,
      code: 'tag_assignment_quality',
      category: '标签扩展',
      title: '标签关联',
      checks: const [
        _GroupedSqlCheck(
          sql: '''
            SELECT COUNT(*) AS count
            FROM tag_assignments ta
            LEFT JOIN tags t ON t.id = ta.tag_id
            WHERE ta.status = 'active'
              AND ta.removed_at IS NULL
              AND (t.id IS NULL OR t.status <> 'active');
          ''',
          label: '启用标签关联指向停用标签',
          severity: DataHealthSeverity.warning,
        ),
        _GroupedSqlCheck(
          sql: '''
            SELECT COUNT(*) AS count
            FROM tag_assignments ta
            LEFT JOIN persons p
              ON ta.object_type = 'person' AND p.id = ta.object_id
            WHERE ta.status = 'active'
              AND ta.removed_at IS NULL
              AND ta.object_type = 'person'
              AND (p.id IS NULL OR p.status = 'deleted');
          ''',
          label: '人员标签指向已删除人员',
          severity: DataHealthSeverity.warning,
        ),
      ],
      healthyMessage: '启用标签关联均指向有效标签和对象。',
      actionHint: '进入标签或人员档案清理无效关联',
      actionRoute: '/app/settings',
    );
  }

  DataHealthCheckResult _customFieldChecks(Database database) {
    return _groupedCountCheck(
      database,
      code: 'custom_field_quality',
      category: '标签扩展',
      title: '扩展字段',
      checks: const [
        _GroupedSqlCheck(
          sql: '''
            SELECT COUNT(*) AS count
            FROM custom_field_values cfv
            LEFT JOIN custom_field_definitions cfd
              ON cfd.id = cfv.definition_id
            WHERE cfd.id IS NULL OR cfd.status <> 'active';
          ''',
          label: '扩展字段值指向停用或缺失定义',
          severity: DataHealthSeverity.warning,
        ),
        _GroupedSqlCheck(
          sql: '''
            SELECT COUNT(*) AS count
            FROM custom_field_definitions
            WHERE status = 'active'
              AND is_required = 1
              AND field_key IS NOT NULL
              AND TRIM(field_key) <> ''
              AND field_name IS NOT NULL
              AND TRIM(field_name) <> '';
          ''',
          label: '启用的必填扩展字段定义',
          severity: DataHealthSeverity.info,
        ),
      ],
      healthyMessage: '扩展字段定义和值关联正常。',
      actionHint: '进入系统设置维护扩展字段',
      actionRoute: '/app/settings',
    );
  }

  List<DataHealthCheckResult> _traceChecks(
    Database database, {
    required DataHealthMode mode,
  }) {
    return [
      _countCheck(
        database,
        code: 'change_event_required_fields',
        category: '追溯审计',
        title: '变更事件必填项',
        sql:
            '''
          SELECT COUNT(*) AS count
          FROM change_events ce
          WHERE (
               TRIM(ce.object_type) = ''
            OR TRIM(ce.object_id) = ''
            OR TRIM(ce.operation) = ''
            OR TRIM(ce.actor) = ''
            OR TRIM(ce.created_at) = ''
            OR ce.field_changes_json IS NULL
            OR TRIM(ce.field_changes_json) = ''
          )
          ${mode == DataHealthMode.deep ? '' : '''
            AND ce.sequence_no > COALESCE((
              SELECT w.last_sequence_no
              FROM data_health_watermarks w
              WHERE w.source_type = 'change'
                AND w.source_id = ce.replica_id
            ), 0)
          '''};
        ''',
        issueSeverity: DataHealthSeverity.error,
        healthyMessage: '变更事件关键字段完整。',
        issueMessage: '存在关键字段缺失的变更事件。',
        actionHint: '暂停同步，先从备份恢复或执行修复',
        actionRoute: '/app/data/restore',
      ),
      _guarded(
        code: 'change_event_sequence_counter',
        category: '追溯审计',
        title: '变更序列计数器',
        actionRoute: '/app/data/migrate',
        check: () => _changeSequenceCounterCheck(database),
      ),
      _countCheck(
        database,
        code: 'audit_log_required_fields',
        category: '追溯审计',
        title: '审计日志必填项',
        sql:
            '''
          SELECT COUNT(*) AS count
          FROM audit_logs al
          WHERE (
               TRIM(al.log_type) = ''
            OR TRIM(al.action) = ''
            OR TRIM(al.detail_json) = ''
            OR TRIM(al.log_hash) = ''
            OR TRIM(al.created_at) = ''
            OR al.sequence_no IS NULL
          )
          ${mode == DataHealthMode.deep ? '' : '''
            AND al.sequence_no > COALESCE((
              SELECT w.last_sequence_no
              FROM data_health_watermarks w
              WHERE w.source_type = 'audit' AND w.source_id = 'global'
            ), 0)
          '''};
        ''',
        issueSeverity: DataHealthSeverity.error,
        healthyMessage: '审计日志关键字段完整。',
        issueMessage: '存在关键字段缺失的审计日志。',
        actionHint: '暂停导出和同步，先从备份恢复或执行修复',
        actionRoute: '/app/data/restore',
      ),
      _guarded(
        code: 'audit_log_hash_chain',
        category: '追溯审计',
        title: '审计哈希链',
        actionRoute: '/app/data/restore',
        check: () => _auditHashChainCheck(database, mode: mode),
      ),
      _countCheck(
        database,
        code: 'sync_unresolved_conflicts',
        category: '同步状态',
        title: '未处理同步冲突',
        sql: '''
          SELECT COUNT(*) AS count
          FROM sync_conflicts
          WHERE status NOT IN ('resolved', 'ignored');
        ''',
        issueSeverity: DataHealthSeverity.warning,
        healthyMessage: '没有未处理的同步冲突。',
        issueMessage: '存在未处理同步冲突，继续同步前需要人工处理。',
        actionHint: '进入双 U盘同步冲突处理',
        actionRoute: '/app/data/sync',
      ),
      _countCheck(
        database,
        code: 'sync_unfinished_sessions',
        category: '同步状态',
        title: '未闭合同步会话',
        sql: '''
          SELECT COUNT(*) AS count
          FROM sync_sessions
          WHERE status NOT IN ('finished', 'failed', 'cancelled')
             OR finished_at IS NULL AND status = 'finished';
        ''',
        issueSeverity: DataHealthSeverity.warning,
        healthyMessage: '同步会话均已闭合。',
        issueMessage: '存在状态未闭合的同步会话。',
        actionHint: '进入双 U盘同步页面查看会话',
        actionRoute: '/app/data/sync',
      ),
      _countCheck(
        database,
        code: 'batch_unfinished_operations',
        category: '批量操作',
        title: '未闭合批量任务',
        sql: '''
          SELECT COUNT(*) AS count
          FROM batch_operations
          WHERE status NOT IN ('committed', 'rolled_back', 'failed')
             OR (status = 'committed' AND committed_at IS NULL);
        ''',
        issueSeverity: DataHealthSeverity.warning,
        healthyMessage: '批量任务均已闭合。',
        issueMessage: '存在未提交、未回滚或状态异常的批量任务。',
        actionHint: '进入批量处理查看影响记录',
        actionRoute: '/app/batch',
      ),
    ];
  }

  DataHealthCheckResult _requiredTablesCheck(Database database) {
    final rows = database.select('''
      SELECT name
      FROM sqlite_master
      WHERE type = 'table';
      ''');
    final existing = {for (final row in rows) row['name'] as String};
    final missing = [
      for (final table in _requiredTables)
        if (!existing.contains(table)) table,
    ];
    return _result(
      code: 'database_required_tables',
      category: '数据库结构',
      title: '核心数据表',
      severity: missing.isEmpty
          ? DataHealthSeverity.pass
          : DataHealthSeverity.error,
      count: missing.length,
      message: missing.isEmpty
          ? '核心业务表、追溯表和同步表均存在。'
          : '缺少核心数据表：${missing.join('、')}。',
      actionHint: missing.isEmpty ? null : '从备份恢复或重新迁移生成数据包',
      actionRoute: missing.isEmpty ? null : '/app/data/restore',
    );
  }

  DataHealthCheckResult _changeSequenceCounterCheck(Database database) {
    final rows = database.select('''
      SELECT r.replica_id,
             COALESCE(MAX(ce.sequence_no), 0) + 1 AS expected_next_sequence_no,
             c.next_sequence_no AS actual_next_sequence_no
      FROM replicas r
      LEFT JOIN change_events ce ON ce.replica_id = r.replica_id
      LEFT JOIN replica_sequence_counters c ON c.replica_id = r.replica_id
      WHERE r.status = 'active'
      GROUP BY r.replica_id
      HAVING actual_next_sequence_no IS NULL
          OR actual_next_sequence_no <> expected_next_sequence_no;
      ''');
    return _result(
      code: 'change_event_sequence_counter',
      category: '追溯审计',
      title: '变更序列计数器',
      severity: rows.isEmpty
          ? DataHealthSeverity.pass
          : DataHealthSeverity.warning,
      count: rows.length,
      message: rows.isEmpty
          ? 'replica 序列计数器与现有变更事件连续。'
          : '存在 ${rows.length} 个 replica 的序列计数器与变更事件不一致。',
      actionHint: rows.isEmpty ? null : '执行软件内迁移重新生成副本计数器',
      actionRoute: rows.isEmpty ? null : '/app/data/migrate',
    );
  }

  DataHealthCheckResult _auditHashChainCheck(
    Database database, {
    required DataHealthMode mode,
  }) {
    final watermarks = mode == DataHealthMode.deep
        ? const <Row>[]
        : database.select('''
            SELECT last_sequence_no, last_hash
            FROM data_health_watermarks
            WHERE source_type = 'audit' AND source_id = 'global'
            LIMIT 1;
          ''');
    final lastSequence = watermarks.isEmpty
        ? 0
        : _intValue(watermarks.single['last_sequence_no']);
    final rows = database.select(
      '''
      SELECT id, sequence_no, previous_hash, log_hash
      FROM audit_logs
      WHERE sequence_no > ?
      ORDER BY sequence_no;
      ''',
      [lastSequence],
    );
    if (rows.isEmpty) {
      if (lastSequence > 0) {
        return _result(
          code: 'audit_log_hash_chain',
          category: '追溯审计',
          title: '审计哈希链',
          severity: DataHealthSeverity.pass,
          count: 0,
          message: '审计日志没有新增记录，已验证链保持有效。',
        );
      }
      return _result(
        code: 'audit_log_hash_chain',
        category: '追溯审计',
        title: '审计哈希链',
        severity: DataHealthSeverity.warning,
        count: 1,
        message: '当前数据包没有审计日志，无法满足追溯要求。',
        actionHint: '重新登录或从备份恢复审计链完整的数据包',
        actionRoute: '/app/data/restore',
      );
    }

    var brokenCount = 0;
    var expectedPreviousHash = watermarks.isEmpty
        ? ''
        : (watermarks.single['last_hash'] as String?) ?? '';
    for (final row in rows) {
      final previousHash = (row['previous_hash'] as String?) ?? '';
      final logHash = (row['log_hash'] as String?) ?? '';
      if (previousHash != expectedPreviousHash) {
        brokenCount += 1;
      }
      if (logHash.trim().isEmpty) {
        brokenCount += 1;
        expectedPreviousHash = '';
      } else {
        expectedPreviousHash = logHash;
      }
    }

    return _result(
      code: 'audit_log_hash_chain',
      category: '追溯审计',
      title: '审计哈希链',
      severity: brokenCount == 0
          ? DataHealthSeverity.pass
          : DataHealthSeverity.error,
      count: brokenCount,
      message: brokenCount == 0
          ? '审计日志 previous_hash 与上一条 log_hash 链接一致。'
          : '审计哈希链存在 $brokenCount 处断裂。',
      actionHint: brokenCount == 0 ? null : '暂停导出和同步，先从备份恢复',
      actionRoute: brokenCount == 0 ? null : '/app/data/restore',
    );
  }

  DataHealthCheckResult _countCheck(
    Database database, {
    required String code,
    required String category,
    required String title,
    required String sql,
    List<Object?> args = const [],
    required DataHealthSeverity issueSeverity,
    required String healthyMessage,
    required String issueMessage,
    String? actionHint,
    String? actionRoute,
  }) {
    return _guarded(
      code: code,
      category: category,
      title: title,
      actionRoute: actionRoute,
      check: () {
        final count = _singleCount(database, sql, args);
        return _result(
          code: code,
          category: category,
          title: title,
          severity: count == 0 ? DataHealthSeverity.pass : issueSeverity,
          count: count,
          message: count == 0 ? healthyMessage : '$issueMessage 数量：$count。',
          actionHint: count == 0 ? null : actionHint,
          actionRoute: count == 0 ? null : actionRoute,
        );
      },
    );
  }

  DataHealthCheckResult _groupedCountCheck(
    Database database, {
    required String code,
    required String category,
    required String title,
    required List<_GroupedSqlCheck> checks,
    required String healthyMessage,
    required String actionHint,
    required String actionRoute,
  }) {
    return _guarded(
      code: code,
      category: category,
      title: title,
      actionRoute: actionRoute,
      check: () {
        final issues = <String>[];
        var severity = DataHealthSeverity.pass;
        var total = 0;
        var infoCount = 0;

        for (final check in checks) {
          final count = _singleCount(database, check.sql, check.args);
          if (count == 0) continue;
          if (check.severity == DataHealthSeverity.info) {
            infoCount += count;
          } else {
            total += count;
          }
          issues.add('${check.label}：$count');
          severity = _maxSeverity(severity, check.severity);
        }

        if (total == 0 && severity == DataHealthSeverity.info) {
          return _result(
            code: code,
            category: category,
            title: title,
            severity: DataHealthSeverity.info,
            count: infoCount,
            message: issues.join('；'),
            actionRoute: actionRoute,
          );
        }

        return _result(
          code: code,
          category: category,
          title: title,
          severity: total == 0 ? DataHealthSeverity.pass : severity,
          count: total,
          message: total == 0 ? healthyMessage : issues.join('；'),
          actionHint: total == 0 ? null : actionHint,
          actionRoute: total == 0 ? null : actionRoute,
        );
      },
    );
  }

  DataHealthCheckResult _guarded({
    required String code,
    required String category,
    required String title,
    required String? actionRoute,
    required DataHealthCheckResult Function() check,
  }) {
    final stopwatch = Stopwatch()..start();
    try {
      final result = check();
      stopwatch.stop();
      return result.copyWith(duration: stopwatch.elapsed);
    } on SqliteException catch (error) {
      stopwatch.stop();
      return _result(
        code: code,
        category: category,
        title: title,
        severity: DataHealthSeverity.error,
        count: 1,
        message: '体检项执行失败：${error.message}。',
        actionHint: '检查数据库结构或从备份恢复',
        actionRoute: actionRoute,
      ).copyWith(duration: stopwatch.elapsed);
    } on FormatException catch (error) {
      stopwatch.stop();
      return _result(
        code: code,
        category: category,
        title: title,
        severity: DataHealthSeverity.error,
        count: 1,
        message: '体检项解析失败：${error.message}。',
        actionHint: '检查数据格式或从备份恢复',
        actionRoute: actionRoute,
      ).copyWith(duration: stopwatch.elapsed);
    }
  }

  DataHealthCheckResult _result({
    required String code,
    required String category,
    required String title,
    required DataHealthSeverity severity,
    required int count,
    required String message,
    String? actionHint,
    String? actionRoute,
  }) {
    return DataHealthCheckResult(
      code: code,
      category: category,
      title: title,
      severity: severity,
      count: count,
      message: message,
      actionHint: actionHint,
      actionRoute: actionRoute,
    );
  }

  String? _lockPayloadIssue(File lockFile) {
    if (!lockFile.existsSync()) return null;
    try {
      final payload = jsonDecode(lockFile.readAsStringSync());
      if (payload is! Map<String, Object?>) {
        return '锁文件不是有效 JSON 对象。';
      }
      final username = payload['username']?.toString().trim();
      final createdAt = payload['created_at']?.toString().trim();
      final processId = payload['pid']?.toString().trim();
      if (username == null || username.isEmpty) {
        return '锁文件缺少账号信息。';
      }
      if (createdAt == null ||
          createdAt.isEmpty ||
          DateTime.tryParse(createdAt) == null) {
        return '锁文件缺少有效创建时间。';
      }
      if (processId == null || processId.isEmpty) {
        return '锁文件缺少进程 ID。';
      }
      return null;
    } on FileSystemException catch (error) {
      return '无法读取锁文件：${error.message}。';
    } on FormatException {
      return '锁文件内容无法解析为 JSON。';
    }
  }

  IntegrityCheckResult _runQuickCheck(Database database) {
    final rows = database.select('PRAGMA quick_check(1);');
    final messages = [for (final row in rows) row.values.first.toString()];
    return IntegrityCheckResult(
      isValid: messages.length == 1 && messages.first.toLowerCase() == 'ok',
      messages: messages,
    );
  }

  IntegrityCheckResult _runIntegrityCheck(Database database) {
    final rows = database.select('PRAGMA integrity_check;');
    final messages = [for (final row in rows) row.values.first.toString()];
    return IntegrityCheckResult(
      isValid: messages.length == 1 && messages.first.toLowerCase() == 'ok',
      messages: messages,
    );
  }

  void _persistReport(
    Database database,
    DataHealthReport report, {
    required Directory? packageDirectory,
    required DataHealthScope scope,
  }) {
    final runId = report.runId!;
    final finishedAt = report.generatedAt.add(report.duration);
    final revision = _dataRevision(database, packageDirectory);
    database.execute('BEGIN IMMEDIATE;');
    try {
      database.execute(
        '''
        INSERT INTO data_health_runs (
          id, mode, scope_json, package_path, data_revision, status,
          started_at, finished_at, duration_ms, error_count, warning_count,
          info_count, pass_count
        ) VALUES (?, ?, ?, ?, ?, 'completed', ?, ?, ?, ?, ?, ?, ?);
        ''',
        [
          runId,
          report.mode.name,
          jsonEncode({
            'town_id': scope.townId,
            'village_id': scope.villageId,
            'year': scope.year,
          }),
          packageDirectory?.path,
          revision,
          report.generatedAt.toIso8601String(),
          finishedAt.toIso8601String(),
          report.duration.inMilliseconds,
          report.errorCount,
          report.warningCount,
          report.infoCount,
          report.passCount,
        ],
      );
      database.execute('DELETE FROM data_health_rule_state;');
      for (final result in report.results) {
        database.execute(
          '''
          INSERT INTO data_health_rule_state (
            code, category, title, severity, issue_count, message,
            action_hint, action_route, duration_ms, checked_at, run_id
          ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?);
          ''',
          [
            result.code,
            result.category,
            result.title,
            result.severity.name,
            result.count,
            result.message,
            result.actionHint,
            result.actionRoute,
            result.duration.inMilliseconds,
            finishedAt.toIso8601String(),
            runId,
          ],
        );
      }

      _refreshIssueDetails(
        database,
        report: report,
        checkedAt: finishedAt,
        runId: runId,
      );

      final replicaRows = database.select('''
        SELECT replica_id, COALESCE(MAX(sequence_no), 0) AS sequence_no
        FROM change_events
        GROUP BY replica_id;
      ''');
      for (final row in replicaRows) {
        database.execute(
          '''
          INSERT INTO data_health_watermarks (
            source_type, source_id, last_sequence_no, last_hash, updated_at, run_id
          ) VALUES ('change', ?, ?, NULL, ?, ?)
          ON CONFLICT(source_type, source_id) DO UPDATE SET
            last_sequence_no = excluded.last_sequence_no,
            updated_at = excluded.updated_at,
            run_id = excluded.run_id;
          ''',
          [
            row['replica_id'] as String,
            _intValue(row['sequence_no']),
            finishedAt.toIso8601String(),
            runId,
          ],
        );
      }

      final auditResult = report.results.where(
        (result) => result.code == 'audit_log_hash_chain',
      );
      if (auditResult.isNotEmpty &&
          auditResult.single.severity == DataHealthSeverity.pass) {
        final auditRows = database.select('''
          SELECT sequence_no, log_hash
          FROM audit_logs
          ORDER BY sequence_no DESC
          LIMIT 1;
        ''');
        if (auditRows.isNotEmpty) {
          database.execute(
            '''
            INSERT INTO data_health_watermarks (
              source_type, source_id, last_sequence_no, last_hash, updated_at, run_id
            ) VALUES ('audit', 'global', ?, ?, ?, ?)
            ON CONFLICT(source_type, source_id) DO UPDATE SET
              last_sequence_no = excluded.last_sequence_no,
              last_hash = excluded.last_hash,
              updated_at = excluded.updated_at,
              run_id = excluded.run_id;
            ''',
            [
              _intValue(auditRows.single['sequence_no']),
              auditRows.single['log_hash'] as String,
              finishedAt.toIso8601String(),
              runId,
            ],
          );
        }
      }
      database.execute('COMMIT;');
    } catch (_) {
      database.execute('ROLLBACK;');
      rethrow;
    }
  }

  void _refreshIssueDetails(
    Database database, {
    required DataHealthReport report,
    required DateTime checkedAt,
    required String runId,
  }) {
    database.execute('DROP TABLE IF EXISTS temp.health_target_persons;');
    database.execute('DROP TABLE IF EXISTS temp.health_target_households;');
    database.execute(
      'CREATE TEMP TABLE health_target_persons (id TEXT PRIMARY KEY);',
    );
    database.execute(
      'CREATE TEMP TABLE health_target_households (id TEXT PRIMARY KEY);',
    );

    final hasBaseline =
        _singleCount(
          database,
          'SELECT COUNT(*) AS count FROM data_health_runs WHERE id <> ?;',
          [runId],
        ) >
        0;
    final fullRefresh = report.mode == DataHealthMode.deep || !hasBaseline;
    if (fullRefresh) {
      database.execute('''
        INSERT OR IGNORE INTO health_target_persons(id)
        SELECT id FROM persons WHERE status <> 'deleted';
      ''');
      database.execute('''
        INSERT OR IGNORE INTO health_target_households(id)
        SELECT id
        FROM households
        WHERE household_status <> 'deleted' AND deleted_at IS NULL;
      ''');
    } else {
      final changes = database.select('''
        SELECT ce.object_type, ce.object_id, ce.field_changes_json
        FROM change_events ce
        LEFT JOIN data_health_watermarks w
          ON w.source_type = 'change' AND w.source_id = ce.replica_id
        WHERE ce.sequence_no > COALESCE(w.last_sequence_no, 0)
        ORDER BY ce.replica_id, ce.sequence_no
        LIMIT 10001;
      ''');
      if (changes.length > 10000) {
        database.execute('''
          INSERT OR IGNORE INTO health_target_persons(id)
          SELECT id FROM persons WHERE status <> 'deleted';
        ''');
        database.execute('''
          INSERT OR IGNORE INTO health_target_households(id)
          SELECT id FROM households
          WHERE household_status <> 'deleted' AND deleted_at IS NULL;
        ''');
      } else {
        for (final change in changes) {
          final objectType = change['object_type'] as String;
          final objectId = change['object_id'] as String;
          if (objectType == 'person') {
            _insertHealthTarget(database, 'health_target_persons', objectId);
          } else if (objectType == 'household') {
            _insertHealthTarget(database, 'health_target_households', objectId);
          } else if (objectType == 'village') {
            database.execute(
              '''
              INSERT OR IGNORE INTO health_target_persons(id)
              SELECT id FROM persons WHERE current_village_id = ?;
              ''',
              [objectId],
            );
            database.execute(
              '''
              INSERT OR IGNORE INTO health_target_households(id)
              SELECT id FROM households WHERE village_id = ?;
              ''',
              [objectId],
            );
          } else if (objectType == 'tag') {
            database.execute(
              '''
              INSERT OR IGNORE INTO health_target_persons(id)
              SELECT object_id
              FROM tag_assignments
              WHERE tag_id = ? AND object_type = 'person';
              ''',
              [objectId],
            );
          }
          final changesJson = change['field_changes_json'] as String?;
          if (changesJson != null) {
            _addTargetsFromChangeJson(database, changesJson);
          }
        }
      }
    }

    database.execute('''
      INSERT OR IGNORE INTO health_target_households(id)
      SELECT hm.household_id
      FROM household_memberships hm
      JOIN health_target_persons p ON p.id = hm.person_id
      WHERE hm.is_current = 1;
    ''');
    database.execute('''
      INSERT OR IGNORE INTO health_target_persons(id)
      SELECT hm.person_id
      FROM household_memberships hm
      JOIN health_target_households h ON h.id = hm.household_id
      WHERE hm.is_current = 1;
    ''');

    final personRuleCodes = const [
      'person_without_household',
      'person_missing_id_card',
      'person_invalid_population_status',
      'person_missing_birth_date',
      'person_invalid_birth_date',
      'household_member_village_mismatch',
      'tag_assignment_quality',
    ];
    final householdRuleCodes = const ['household_without_head'];
    if (fullRefresh) {
      database.execute(
        "UPDATE data_health_issues SET resolved_at = ? WHERE resolved_at IS NULL;",
        [checkedAt.toIso8601String()],
      );
    } else {
      database.execute(
        '''
        UPDATE data_health_issues
        SET resolved_at = ?
        WHERE resolved_at IS NULL
          AND rule_code IN (${_placeholders(personRuleCodes.length)})
          AND entity_type = 'person'
          AND entity_id IN (SELECT id FROM health_target_persons);
        ''',
        [checkedAt.toIso8601String(), ...personRuleCodes],
      );
      database.execute(
        '''
        UPDATE data_health_issues
        SET resolved_at = ?
        WHERE resolved_at IS NULL
          AND rule_code IN (${_placeholders(householdRuleCodes.length)})
          AND entity_type = 'household'
          AND entity_id IN (SELECT id FROM health_target_households);
        ''',
        [checkedAt.toIso8601String(), ...householdRuleCodes],
      );
    }

    _upsertIssueRows(
      database,
      ruleCode: 'person_without_household',
      entityType: 'person',
      severity: DataHealthSeverity.warning,
      message: '人员未关联当前家庭',
      checkedAt: checkedAt,
      runId: runId,
      rows: database.select('''
        SELECT p.id AS entity_id, p.current_village_id AS village_id, NULL AS record_year
        FROM persons p
        JOIN health_target_persons target ON target.id = p.id
        LEFT JOIN household_memberships hm
          ON hm.person_id = p.id AND hm.is_current = 1
        WHERE p.status <> 'deleted' AND hm.id IS NULL;
      '''),
    );
    _upsertIssueRows(
      database,
      ruleCode: 'person_missing_id_card',
      entityType: 'person',
      severity: DataHealthSeverity.warning,
      message: '人员未录入身份证号',
      checkedAt: checkedAt,
      runId: runId,
      rows: database.select('''
        SELECT p.id AS entity_id, p.current_village_id AS village_id, NULL AS record_year
        FROM persons p
        JOIN health_target_persons target ON target.id = p.id
        WHERE p.status <> 'deleted'
          AND (p.id_card_no IS NULL OR TRIM(p.id_card_no) = '');
      '''),
    );
    _upsertIssueRows(
      database,
      ruleCode: 'person_invalid_population_status',
      entityType: 'person',
      severity: DataHealthSeverity.error,
      message: '人口状态不在软件支持范围内',
      checkedAt: checkedAt,
      runId: runId,
      rows: database.select('''
        SELECT p.id AS entity_id, p.current_village_id AS village_id, NULL AS record_year
        FROM persons p
        JOIN health_target_persons target ON target.id = p.id
        WHERE p.status <> 'deleted'
          AND p.population_status NOT IN (
            'normal', '正常', '迁入', '迁出', '死亡', 'dead', 'death',
            'deceased', '注销', '失联', '暂住'
          );
      '''),
    );
    _upsertIssueRows(
      database,
      ruleCode: 'person_missing_birth_date',
      entityType: 'person',
      severity: DataHealthSeverity.warning,
      message: '人员未录入出生日期',
      checkedAt: checkedAt,
      runId: runId,
      rows: database.select('''
        SELECT p.id AS entity_id, p.current_village_id AS village_id, NULL AS record_year
        FROM persons p
        JOIN health_target_persons target ON target.id = p.id
        WHERE p.status <> 'deleted'
          AND (p.birth_date IS NULL OR TRIM(p.birth_date) = '');
      '''),
    );
    _upsertIssueRows(
      database,
      ruleCode: 'person_invalid_birth_date',
      entityType: 'person',
      severity: DataHealthSeverity.error,
      message: '出生日期不合法或与身份证信息不一致',
      checkedAt: checkedAt,
      runId: runId,
      rows: database.select('''
        SELECT p.id AS entity_id, p.current_village_id AS village_id, NULL AS record_year
        FROM persons p
        JOIN health_target_persons target ON target.id = p.id
        WHERE p.status <> 'deleted'
          AND p.birth_date IS NOT NULL
          AND TRIM(p.birth_date) <> ''
          AND (
            STRFTIME('%Y-%m-%d', TRIM(p.birth_date)) IS NULL
            OR STRFTIME('%Y-%m-%d', TRIM(p.birth_date)) <> TRIM(p.birth_date)
            OR DATE(TRIM(p.birth_date)) > DATE('now', 'localtime')
            OR DATE(TRIM(p.birth_date)) <= DATE('now', 'localtime', '-151 years')
            OR (
              LENGTH(TRIM(p.id_card_no)) = 18
              AND SUBSTR(TRIM(p.id_card_no), 7, 4) || '-' ||
                  SUBSTR(TRIM(p.id_card_no), 11, 2) || '-' ||
                  SUBSTR(TRIM(p.id_card_no), 13, 2) <> TRIM(p.birth_date)
            )
            OR (
              LENGTH(TRIM(p.id_card_no)) = 15
              AND '19' || SUBSTR(TRIM(p.id_card_no), 7, 2) || '-' ||
                  SUBSTR(TRIM(p.id_card_no), 9, 2) || '-' ||
                  SUBSTR(TRIM(p.id_card_no), 11, 2) <> TRIM(p.birth_date)
            )
          );
      '''),
    );
    _upsertIssueRows(
      database,
      ruleCode: 'household_without_head',
      entityType: 'household',
      severity: DataHealthSeverity.warning,
      message: '有效家庭没有当前户主',
      checkedAt: checkedAt,
      runId: runId,
      rows: database.select('''
        SELECT h.id AS entity_id, h.village_id AS village_id, NULL AS record_year
        FROM households h
        JOIN health_target_households target ON target.id = h.id
        LEFT JOIN household_memberships hm
          ON hm.household_id = h.id
         AND hm.is_current = 1
         AND hm.is_household_head = 1
        WHERE h.household_status <> 'deleted'
          AND h.deleted_at IS NULL
          AND hm.id IS NULL;
      '''),
    );
    _upsertIssueRows(
      database,
      ruleCode: 'household_member_village_mismatch',
      entityType: 'person',
      severity: DataHealthSeverity.error,
      message: '人员与当前家庭所属村不一致',
      checkedAt: checkedAt,
      runId: runId,
      rows: database.select('''
        SELECT p.id AS entity_id, p.current_village_id AS village_id, NULL AS record_year
        FROM health_target_persons target
        JOIN persons p ON p.id = target.id
        JOIN household_memberships hm ON hm.person_id = p.id AND hm.is_current = 1
        JOIN households h ON h.id = hm.household_id
        WHERE p.status <> 'deleted'
          AND h.household_status <> 'deleted'
          AND h.deleted_at IS NULL
          AND p.current_village_id <> h.village_id;
      '''),
    );
    _upsertIssueRows(
      database,
      ruleCode: 'tag_assignment_quality',
      entityType: 'person',
      severity: DataHealthSeverity.warning,
      message: '人员存在无效的启用标签关联',
      checkedAt: checkedAt,
      runId: runId,
      rows: database.select('''
        SELECT DISTINCT p.id AS entity_id, p.current_village_id AS village_id,
               ta.year AS record_year
        FROM health_target_persons target
        JOIN persons p ON p.id = target.id
        JOIN tag_assignments ta
          ON ta.object_type = 'person' AND ta.object_id = p.id
        LEFT JOIN tags t ON t.id = ta.tag_id
        WHERE ta.status = 'active'
          AND ta.removed_at IS NULL
          AND (t.id IS NULL OR t.status <> 'active' OR p.status = 'deleted');
      '''),
    );
  }

  void _insertHealthTarget(Database database, String table, String id) {
    database.execute('INSERT OR IGNORE INTO $table(id) VALUES (?);', [id]);
  }

  void _addTargetsFromChangeJson(Database database, String value) {
    try {
      final decoded = jsonDecode(value);
      if (decoded is! Map<String, Object?>) return;
      for (final side in const ['before', 'after']) {
        final fields = decoded[side];
        if (fields is! Map<String, Object?>) continue;
        final personId = fields['person_id']?.toString();
        final householdId = fields['household_id']?.toString();
        if (personId != null && personId.isNotEmpty) {
          _insertHealthTarget(database, 'health_target_persons', personId);
        }
        if (householdId != null && householdId.isNotEmpty) {
          _insertHealthTarget(
            database,
            'health_target_households',
            householdId,
          );
        }
      }
    } on FormatException {
      // The trace integrity rule reports malformed JSON separately.
    }
  }

  void _upsertIssueRows(
    Database database, {
    required String ruleCode,
    required String entityType,
    required DataHealthSeverity severity,
    required String message,
    required DateTime checkedAt,
    required String runId,
    required ResultSet rows,
  }) {
    final timestamp = checkedAt.toIso8601String();
    for (final row in rows) {
      final entityId = row['entity_id'] as String;
      final year = row['record_year'] as int?;
      final issueKey = '$ruleCode|$entityType|$entityId|${year ?? ''}';
      database.execute(
        '''
        INSERT INTO data_health_issues (
          issue_key, rule_code, entity_type, entity_id, village_id,
          record_year, severity, message, first_detected_at,
          last_detected_at, resolved_at, run_id
        ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, NULL, ?)
        ON CONFLICT(issue_key) DO UPDATE SET
          village_id = excluded.village_id,
          severity = excluded.severity,
          message = excluded.message,
          last_detected_at = excluded.last_detected_at,
          resolved_at = NULL,
          run_id = excluded.run_id;
        ''',
        [
          issueKey,
          ruleCode,
          entityType,
          entityId,
          row['village_id'] as String?,
          year,
          severity.name,
          message,
          timestamp,
          timestamp,
          runId,
        ],
      );
    }
  }

  String _dataRevision(Database database, Directory? packageDirectory) {
    final sequences = database.select('''
      SELECT replica_id, COALESCE(MAX(sequence_no), 0) AS sequence_no
      FROM change_events
      GROUP BY replica_id
      ORDER BY replica_id;
    ''');
    final audit = database.select('''
      SELECT COALESCE(MAX(sequence_no), 0) AS sequence_no
      FROM audit_logs;
    ''');
    final fileRevision = packageDirectory == null
        ? ''
        : [
                DataPackageStore.packageJsonName,
                DataPackageStore.packageManifestName,
                DataPackageStore.pendingCommitName,
              ]
              .map((name) {
                final file = File(p.join(packageDirectory.path, name));
                if (!file.existsSync()) return '$name:missing';
                final stat = file.statSync();
                return '$name:${stat.size}:${stat.modified.millisecondsSinceEpoch}';
              })
              .join('|');
    return [
      'schema:${AppDatabase.schemaVersion}',
      for (final row in sequences)
        '${row['replica_id']}:${_intValue(row['sequence_no'])}',
      'audit:${_intValue(audit.single['sequence_no'])}',
      fileRevision,
    ].join('|');
  }

  Map<String, DataHealthCheckResult> _loadRuleStateResults(Database database) {
    final rows = database.select('SELECT * FROM data_health_rule_state;');
    return {
      for (final row in rows)
        row['code'] as String: DataHealthCheckResult(
          code: row['code'] as String,
          category: row['category'] as String,
          title: row['title'] as String,
          severity: _severityFromName(row['severity'] as String),
          count: _intValue(row['issue_count']),
          message: row['message'] as String,
          actionHint: row['action_hint'] as String?,
          actionRoute: row['action_route'] as String?,
          duration: Duration(milliseconds: _intValue(row['duration_ms'])),
        ),
    };
  }

  Set<String> _changedObjectTypes(Database database) {
    final rows = database.select('''
      SELECT DISTINCT ce.object_type
      FROM change_events ce
      LEFT JOIN data_health_watermarks w
        ON w.source_type = 'change' AND w.source_id = ce.replica_id
      WHERE ce.sequence_no > COALESCE(w.last_sequence_no, 0);
    ''');
    return {for (final row in rows) row['object_type'] as String};
  }

  int _pendingChangeCount(Database database) {
    final rows = database.select('''
      SELECT COALESCE(SUM(
        CASE
          WHEN latest.sequence_no > COALESCE(w.last_sequence_no, 0)
          THEN latest.sequence_no - COALESCE(w.last_sequence_no, 0)
          ELSE 0
        END
      ), 0) AS count
      FROM (
        SELECT replica_id, MAX(sequence_no) AS sequence_no
        FROM change_events
        GROUP BY replica_id
      ) latest
      LEFT JOIN data_health_watermarks w
        ON w.source_type = 'change' AND w.source_id = latest.replica_id;
    ''');
    return _intValue(rows.single['count']);
  }

  DataHealthMode _modeFromName(String value) {
    return DataHealthMode.values.firstWhere(
      (mode) => mode.name == value,
      orElse: () => DataHealthMode.deep,
    );
  }

  DataHealthSeverity _severityFromName(String value) {
    return DataHealthSeverity.values.firstWhere(
      (severity) => severity.name == value,
      orElse: () => DataHealthSeverity.error,
    );
  }

  int _singleCount(Database database, String sql, List<Object?> args) {
    final rows = database.select(sql, args);
    if (rows.isEmpty) return 0;
    return _intValue(rows.first['count']);
  }

  int _pragmaInt(Database database, String name) {
    final rows = database.select('PRAGMA $name;');
    if (rows.isEmpty) return 0;
    return _intValue(rows.first.values.first);
  }

  int _compareResult(
    DataHealthCheckResult first,
    DataHealthCheckResult second,
  ) {
    final severity = _severityOrder(
      second.severity,
    ).compareTo(_severityOrder(first.severity));
    if (severity != 0) return severity;
    final category = first.category.compareTo(second.category);
    if (category != 0) return category;
    return first.title.compareTo(second.title);
  }

  DataHealthSeverity _maxSeverity(
    DataHealthSeverity first,
    DataHealthSeverity second,
  ) {
    return _severityOrder(first) >= _severityOrder(second) ? first : second;
  }

  int _severityOrder(DataHealthSeverity severity) {
    return switch (severity) {
      DataHealthSeverity.pass => 0,
      DataHealthSeverity.info => 1,
      DataHealthSeverity.warning => 2,
      DataHealthSeverity.error => 3,
    };
  }

  int _intValue(Object? value) {
    return switch (value) {
      null => 0,
      int value => value,
      num value => value.toInt(),
      String value => int.tryParse(value) ?? 0,
      _ => 0,
    };
  }

  String _placeholders(int length) {
    return List.filled(length, '?').join(', ');
  }
}

class DataHealthWorker {
  Isolate? _isolate;
  Future<SendPort>? _commandPort;
  bool _disposed = false;

  Future<DataHealthReport> run({
    required Directory packageDirectory,
    required Uint8List databaseKey,
    required DataHealthMode mode,
    DataHealthScope scope = const DataHealthScope(),
    void Function(DataHealthProgress progress)? onProgress,
  }) async {
    if (_disposed) throw StateError('数据体检 worker 已关闭');
    final commandPort = await (_commandPort ??= _start());
    final response = ReceivePort();
    commandPort.send({
      'type': 'run',
      'reply_to': response.sendPort,
      'package_path': packageDirectory.path,
      'database_key': base64Encode(databaseKey),
      'mode': mode.name,
      'town_id': scope.townId,
      'village_id': scope.villageId,
      'year': scope.year,
    });
    await for (final payload in response) {
      if (payload is! Map) {
        response.close();
        throw StateError('数据体检 worker 返回了无效结果');
      }
      final progress = payload['progress'];
      if (progress is Map) {
        onProgress?.call(
          DataHealthProgress(
            label: progress['label'] as String,
            completedSteps: progress['completed_steps'] as int,
            totalSteps: progress['total_steps'] as int,
          ),
        );
        continue;
      }
      response.close();
      final error = payload['error'] as String?;
      if (error != null) throw StateError(error);
      return _reportFromMessage(payload['report'] as Map);
    }
    throw StateError('数据体检 worker 已意外关闭');
  }

  Future<SendPort> _start() async {
    final ready = ReceivePort();
    _isolate = await Isolate.spawn(_dataHealthWorkerMain, ready.sendPort);
    final port = await ready.first as SendPort;
    ready.close();
    return port;
  }

  void dispose() {
    if (_disposed) return;
    _disposed = true;
    final isolate = _isolate;
    final commandPort = _commandPort;
    if (commandPort == null) {
      isolate?.kill(priority: Isolate.immediate);
      return;
    }
    commandPort.then((port) {
      final response = ReceivePort();
      port.send({'type': 'close', 'reply_to': response.sendPort});
      response.first.timeout(const Duration(seconds: 2)).whenComplete(() {
        response.close();
        isolate?.kill(priority: Isolate.immediate);
      });
    });
  }
}

Future<void> _dataHealthWorkerMain(SendPort readyPort) async {
  final commands = ReceivePort();
  readyPort.send(commands.sendPort);
  Database? database;
  String? databasePath;
  String? databaseKey;

  await for (final rawCommand in commands) {
    if (rawCommand is! Map) continue;
    final command = rawCommand.cast<String, Object?>();
    final replyTo = command['reply_to'] as SendPort;
    if (command['type'] == 'close') {
      final activeDatabase = database;
      if (activeDatabase != null) {
        if (Platform.isMacOS) {
          activeDatabase.leak();
        } else {
          activeDatabase.close();
        }
      }
      replyTo.send(true);
      commands.close();
      return;
    }

    try {
      final packagePath = command['package_path'] as String;
      final requestedDatabasePath = p.join(
        packagePath,
        DataPackageStore.databaseRelativePath,
      );
      final requestedKey = command['database_key'] as String;
      if (database == null ||
          databasePath != requestedDatabasePath ||
          databaseKey != requestedKey) {
        final previous = database;
        if (previous != null) {
          if (Platform.isMacOS) {
            previous.leak();
          } else {
            previous.close();
          }
        }
        database = await openWorkbenchDatabase(
          File(requestedDatabasePath),
          databaseKey: requestedKey,
        );
        databasePath = requestedDatabasePath;
        databaseKey = requestedKey;
      }

      final report = const DataHealthService()._runOnDatabase(
        database,
        packageDirectory: Directory(packagePath),
        mode: DataHealthMode.values.byName(command['mode'] as String),
        scope: DataHealthScope(
          townId: command['town_id'] as String?,
          villageId: command['village_id'] as String?,
          year: command['year'] as int?,
        ),
        onProgress: (progress) {
          replyTo.send({
            'progress': {
              'label': progress.label,
              'completed_steps': progress.completedSteps,
              'total_steps': progress.totalSteps,
            },
          });
        },
      );
      replyTo.send({'report': _reportToMessage(report)});
    } on Object catch (error, stackTrace) {
      replyTo.send({'error': '$error\n$stackTrace'});
    }
  }
}

Map<String, Object?> _reportToMessage(DataHealthReport report) {
  return {
    'generated_at': report.generatedAt.toIso8601String(),
    'package_path': report.packagePath,
    'mode': report.mode.name,
    'duration_ms': report.duration.inMilliseconds,
    'pending_change_count': report.pendingChangeCount,
    'is_stale': report.isStale,
    'run_id': report.runId,
    'results': [
      for (final result in report.results)
        {
          'code': result.code,
          'category': result.category,
          'title': result.title,
          'severity': result.severity.name,
          'count': result.count,
          'message': result.message,
          'action_hint': result.actionHint,
          'action_route': result.actionRoute,
          'duration_ms': result.duration.inMilliseconds,
        },
    ],
  };
}

DataHealthReport _reportFromMessage(Map raw) {
  final message = raw.cast<String, Object?>();
  final resultMessages = message['results'] as List;
  return DataHealthReport(
    generatedAt: DateTime.parse(message['generated_at'] as String),
    packagePath: message['package_path'] as String?,
    mode: DataHealthMode.values.byName(message['mode'] as String),
    duration: Duration(milliseconds: message['duration_ms'] as int),
    pendingChangeCount: message['pending_change_count'] as int,
    isStale: message['is_stale'] as bool,
    runId: message['run_id'] as String?,
    results: List.unmodifiable([
      for (final rawResult in resultMessages)
        DataHealthCheckResult(
          code: (rawResult as Map)['code'] as String,
          category: rawResult['category'] as String,
          title: rawResult['title'] as String,
          severity: DataHealthSeverity.values.byName(
            rawResult['severity'] as String,
          ),
          count: rawResult['count'] as int,
          message: rawResult['message'] as String,
          actionHint: rawResult['action_hint'] as String?,
          actionRoute: rawResult['action_route'] as String?,
          duration: Duration(milliseconds: rawResult['duration_ms'] as int),
        ),
    ]),
  );
}

class _GroupedSqlCheck {
  const _GroupedSqlCheck({
    required this.sql,
    required this.label,
    required this.severity,
    this.args = const [],
  });

  final String sql;
  final List<Object?> args;
  final String label;
  final DataHealthSeverity severity;
}

const _businessRuleCodes = [
  'person_without_household',
  'household_without_head',
  'household_multiple_heads',
  'person_multiple_households',
  'household_member_village_mismatch',
  'membership_deleted_objects',
  'person_missing_id_card',
  'person_duplicate_id_card_hmac',
  'person_duplicate_id_card_text',
  'person_invalid_population_status',
  'person_missing_birth_date',
  'person_invalid_birth_date',
  'population_profile_quality',
  'annual_record_quality',
  'tag_assignment_quality',
  'custom_field_quality',
  'temporary_user_expired_active',
];

const _requiredTables = [
  'package_meta',
  'replicas',
  'replica_sequence_counters',
  'users',
  'towns',
  'villages',
  'persons',
  'population_events',
  'households',
  'household_memberships',
  'medical_records',
  'social_security_records',
  'welfare_records',
  'employment_records',
  'military_records',
  'tags',
  'tag_assignments',
  'custom_field_definitions',
  'custom_field_values',
  'batch_operations',
  'rollback_points',
  'rollback_items',
  'audit_logs',
  'change_events',
  'sync_states',
  'sync_sessions',
  'sync_conflicts',
  'data_health_runs',
  'data_health_rule_state',
  'data_health_issues',
  'data_health_watermarks',
];
