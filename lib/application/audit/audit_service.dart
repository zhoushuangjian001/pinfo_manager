import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sqlite3/sqlite3.dart';

import '../../app/session/package_session.dart';
import '../common/write_context.dart';
import 'audit_models.dart';

final auditServiceProvider = Provider<AuditService>(
  (ref) => const AuditService(),
);

final auditReportProvider = FutureProvider.autoDispose
    .family<AuditReport, AuditQuery>((ref, query) async {
      final context = ref.watch(currentWriteContextProvider);
      final normalized = query.normalized();
      if (context == null) return AuditReport.empty(normalized);
      return ref
          .watch(auditServiceProvider)
          .getAuditReport(context, normalized);
    });

final auditSummaryProvider = FutureProvider.autoDispose<AuditSummary>((
  ref,
) async {
  final context = ref.watch(currentWriteContextProvider);
  if (context == null) return AuditSummary.empty;
  return ref.watch(auditServiceProvider).getSummary(context);
});

class AuditService {
  const AuditService();

  Future<AuditReport> getAuditReport(
    WriteContext context,
    AuditQuery query,
  ) async {
    final normalized = query.normalized();
    final summary = await getSummary(context);
    return AuditReport(
      query: normalized,
      summary: summary,
      logs:
          normalized.category == AuditLogCategory.all ||
              normalized.category == AuditLogCategory.security ||
              normalized.category == AuditLogCategory.business
          ? _logs(context.database.raw, normalized)
          : const [],
      changes:
          normalized.category == AuditLogCategory.all ||
              normalized.category == AuditLogCategory.change
          ? _changes(context.database.raw, normalized)
          : const [],
      exports:
          normalized.category == AuditLogCategory.all ||
              normalized.category == AuditLogCategory.export
          ? _exports(context.database.raw, normalized)
          : const [],
      syncSessions:
          normalized.category == AuditLogCategory.all ||
              normalized.category == AuditLogCategory.sync
          ? _syncSessions(context.database.raw, normalized)
          : const [],
    );
  }

  Future<AuditSummary> getSummary(WriteContext context) async {
    return _summary(context.database.raw);
  }

  AuditSummary _summary(Database database) {
    final auditRow = database.select('''
      SELECT COUNT(*) AS total_count,
             SUM(CASE WHEN log_type = 'security' THEN 1 ELSE 0 END)
               AS security_count,
             SUM(CASE WHEN log_type = 'business' THEN 1 ELSE 0 END)
               AS business_count,
             SUM(CASE WHEN log_type = 'export' THEN 1 ELSE 0 END)
               AS export_count
      FROM audit_logs;
      ''').single;
    final changeCount = database
        .select('SELECT COUNT(*) AS count FROM change_events;')
        .single;
    final exportCount = database
        .select('SELECT COUNT(*) AS count FROM export_logs;')
        .single;
    final syncCount = database
        .select('SELECT COUNT(*) AS count FROM sync_sessions;')
        .single;
    return AuditSummary(
      auditLogCount: _intValue(auditRow['total_count']),
      securityCount: _intValue(auditRow['security_count']),
      businessCount: _intValue(auditRow['business_count']),
      exportCount: _intValue(exportCount['count']),
      changeCount: _intValue(changeCount['count']),
      syncCount: _intValue(syncCount['count']),
      brokenLinkCount: _brokenAuditLinkCount(database),
    );
  }

  List<AuditLogEntry> _logs(Database database, AuditQuery query) {
    final where = <String>[];
    final params = <Object?>[];

    if (query.category == AuditLogCategory.all) {
      // Export records have a richer canonical representation in export_logs.
      where.add("a.log_type != 'export'");
    } else {
      where.add('a.log_type = ?');
      params.add(query.category);
    }
    if (query.objectType != null) {
      where.add('a.object_type = ?');
      params.add(query.objectType);
    }
    _addTimeFilter(where, params, 'a.created_at', query);
    _addAccountFilter(where, params, query, userAlias: 'u');
    if (query.batchId != null) {
      where.add("a.detail_json LIKE ? ESCAPE '^'");
      params.add('%${_escapeLikePattern(query.batchId!)}%');
    }
    if (query.keyword != null) {
      final keyword = '%${_escapeLikePattern(query.keyword!)}%';
      where.add('''
        (
          a.action LIKE ? ESCAPE '^'
          OR a.object_type LIKE ? ESCAPE '^'
          OR a.object_id LIKE ? ESCAPE '^'
          OR a.detail_json LIKE ? ESCAPE '^'
          OR u.display_name LIKE ? ESCAPE '^'
          OR u.username LIKE ? ESCAPE '^'
        )
      ''');
      params.addAll([keyword, keyword, keyword, keyword, keyword, keyword]);
    }

    final whereSql = where.isEmpty ? '' : 'WHERE ${where.join(' AND ')}';
    final rows = database.select(
      '''
      SELECT a.*, u.display_name AS user_name, u.username AS username
      FROM audit_logs a
      LEFT JOIN users u ON u.id = a.user_id
      $whereSql
      ORDER BY a.created_at DESC, a.id DESC
      LIMIT ?;
      ''',
      [...params, query.limit],
    );
    return [for (final row in rows) _logFromRow(row)];
  }

  List<ChangeEventEntry> _changes(Database database, AuditQuery query) {
    final where = <String>[];
    final params = <Object?>[];

    if (query.objectType != null) {
      where.add('c.object_type = ?');
      params.add(query.objectType);
    }
    _addTimeFilter(where, params, 'c.created_at', query);
    _addAccountFilter(where, params, query, userAlias: 'u');
    if (query.batchId != null) {
      where.add('c.batch_id = ?');
      params.add(query.batchId);
    }
    if (query.keyword != null) {
      final keyword = '%${_escapeLikePattern(query.keyword!)}%';
      where.add('''
        (
          c.operation LIKE ? ESCAPE '^'
          OR c.event_origin LIKE ? ESCAPE '^'
          OR c.object_type LIKE ? ESCAPE '^'
          OR c.object_id LIKE ? ESCAPE '^'
          OR c.field_changes_json LIKE ? ESCAPE '^'
          OR u.display_name LIKE ? ESCAPE '^'
          OR u.username LIKE ? ESCAPE '^'
        )
      ''');
      params.addAll([
        keyword,
        keyword,
        keyword,
        keyword,
        keyword,
        keyword,
        keyword,
      ]);
    }

    final whereSql = where.isEmpty ? '' : 'WHERE ${where.join(' AND ')}';
    final rows = database.select(
      '''
      SELECT c.*, u.display_name AS actor_name, u.username AS username
      FROM change_events c
      LEFT JOIN users u ON u.id = c.actor
      $whereSql
      ORDER BY c.created_at DESC, c.sequence_no DESC
      LIMIT ?;
      ''',
      [...params, query.limit],
    );
    return [for (final row in rows) _changeFromRow(row)];
  }

  List<ExportLogEntry> _exports(Database database, AuditQuery query) {
    final where = <String>[];
    final params = <Object?>[];
    if (query.objectType != null) {
      where.add('e.target_object_type = ?');
      params.add(query.objectType);
    }
    _addTimeFilter(where, params, 'e.created_at', query);
    _addAccountFilter(where, params, query, userAlias: 'u');
    if (query.batchId != null) {
      where.add('e.batch_id = ?');
      params.add(query.batchId);
    }
    if (query.keyword != null) {
      final keyword = '%${_escapeLikePattern(query.keyword!)}%';
      where.add('''
        (e.export_type LIKE ? ESCAPE '^'
         OR e.target_object_type LIKE ? ESCAPE '^'
         OR e.file_name LIKE ? ESCAPE '^'
         OR e.query_json LIKE ? ESCAPE '^'
         OR u.display_name LIKE ? ESCAPE '^'
         OR u.username LIKE ? ESCAPE '^')
      ''');
      params.addAll([keyword, keyword, keyword, keyword, keyword, keyword]);
    }
    final whereSql = where.isEmpty ? '' : 'WHERE ${where.join(' AND ')}';
    final rows = database.select(
      '''
      SELECT e.*, u.display_name AS user_name, u.username AS username
      FROM export_logs e
      LEFT JOIN users u ON u.id = e.created_by
      $whereSql
      ORDER BY e.created_at DESC, e.id DESC
      LIMIT ?;
      ''',
      [...params, query.limit],
    );
    return [for (final row in rows) _exportFromRow(row)];
  }

  List<SyncSessionEntry> _syncSessions(Database database, AuditQuery query) {
    if (query.objectType != null || query.batchId != null) return const [];
    final where = <String>[];
    final params = <Object?>[];
    _addTimeFilter(where, params, 's.started_at', query);
    _addAccountFilter(where, params, query, userAlias: 'u');
    if (query.keyword != null) {
      final keyword = '%${_escapeLikePattern(query.keyword!)}%';
      where.add('''
        (s.id LIKE ? ESCAPE '^'
         OR s.local_replica_id LIKE ? ESCAPE '^'
         OR s.remote_replica_id LIKE ? ESCAPE '^'
         OR s.remote_package_path LIKE ? ESCAPE '^'
         OR s.status LIKE ? ESCAPE '^'
         OR s.summary_json LIKE ? ESCAPE '^'
         OR u.display_name LIKE ? ESCAPE '^'
         OR u.username LIKE ? ESCAPE '^')
      ''');
      params.addAll([
        keyword,
        keyword,
        keyword,
        keyword,
        keyword,
        keyword,
        keyword,
        keyword,
      ]);
    }
    final whereSql = where.isEmpty ? '' : 'WHERE ${where.join(' AND ')}';
    final rows = database.select(
      '''
      SELECT s.*, u.display_name AS user_name, u.username AS username
      FROM sync_sessions s
      LEFT JOIN users u ON u.id = s.started_by
      $whereSql
      ORDER BY s.started_at DESC, s.id DESC
      LIMIT ?;
      ''',
      [...params, query.limit],
    );
    return [for (final row in rows) _syncSessionFromRow(row)];
  }

  AuditLogEntry _logFromRow(Row row) {
    final userName = row['user_name'] as String? ?? row['username'] as String?;
    return AuditLogEntry(
      id: row['id'] as String,
      logType: row['log_type'] as String,
      userId: row['user_id'] as String?,
      userName: userName ?? '系统',
      objectType: row['object_type'] as String?,
      objectId: row['object_id'] as String?,
      action: row['action'] as String,
      detailJson: row['detail_json'] as String,
      previousHash: row['previous_hash'] as String?,
      logHash: row['log_hash'] as String,
      createdAt: DateTime.parse(row['created_at'] as String),
    );
  }

  ChangeEventEntry _changeFromRow(Row row) {
    final actorName =
        row['actor_name'] as String? ?? row['username'] as String?;
    return ChangeEventEntry(
      changeId: row['change_id'] as String,
      sequenceNo: row['sequence_no'] as int,
      objectType: row['object_type'] as String,
      objectId: row['object_id'] as String,
      operation: row['operation'] as String,
      eventOrigin: row['event_origin'] as String,
      fieldChangesJson: row['field_changes_json'] as String,
      batchId: row['batch_id'] as String?,
      actorId: row['actor'] as String,
      actorName: actorName ?? row['actor'] as String,
      createdAt: DateTime.parse(row['created_at'] as String),
    );
  }

  ExportLogEntry _exportFromRow(Row row) {
    final userName = row['user_name'] as String? ?? row['username'] as String?;
    return ExportLogEntry(
      id: row['id'] as String,
      exportType: row['export_type'] as String,
      targetObjectType: row['target_object_type'] as String,
      queryJson: row['query_json'] as String?,
      rowCount: _intValue(row['row_count']),
      fileName: row['file_name'] as String,
      fileDigestHmac: row['file_digest_hmac'] as String,
      templateId: row['template_id'] as String?,
      templateVersion: row['template_version'] as int?,
      createdBy: row['created_by'] as String,
      userName: userName ?? row['created_by'] as String,
      createdAt: DateTime.parse(row['created_at'] as String),
      batchId: row['batch_id'] as String?,
    );
  }

  SyncSessionEntry _syncSessionFromRow(Row row) {
    final userName = row['user_name'] as String? ?? row['username'] as String?;
    return SyncSessionEntry(
      id: row['id'] as String,
      localReplicaId: row['local_replica_id'] as String,
      remoteReplicaId: row['remote_replica_id'] as String,
      remotePackagePath: row['remote_package_path'] as String,
      startedBy: row['started_by'] as String,
      userName: userName ?? row['started_by'] as String,
      startedAt: DateTime.parse(row['started_at'] as String),
      finishedAt: row['finished_at'] == null
          ? null
          : DateTime.parse(row['finished_at'] as String),
      status: row['status'] as String,
      summaryJson: row['summary_json'] as String,
    );
  }
}

void _addTimeFilter(
  List<String> where,
  List<Object?> params,
  String column,
  AuditQuery query,
) {
  if (query.startedAt != null) {
    where.add('$column >= ?');
    params.add(query.startedAt!.toIso8601String());
  }
  if (query.endedAt != null) {
    where.add('$column <= ?');
    params.add(query.endedAt!.toIso8601String());
  }
}

void _addAccountFilter(
  List<String> where,
  List<Object?> params,
  AuditQuery query, {
  required String userAlias,
}) {
  if (query.account == null) return;
  final account = '%${_escapeLikePattern(query.account!)}%';
  where.add('''
    ($userAlias.id LIKE ? ESCAPE '^'
     OR $userAlias.display_name LIKE ? ESCAPE '^'
     OR $userAlias.username LIKE ? ESCAPE '^')
  ''');
  params.addAll([account, account, account]);
}

int _brokenAuditLinkCount(Database database) {
  final rows = database.select('''
    SELECT previous_hash, log_hash
    FROM audit_logs
    ORDER BY created_at, id;
  ''');
  var expectedPreviousHash = '';
  var brokenCount = 0;
  for (final row in rows) {
    final previousHash = row['previous_hash'] as String? ?? '';
    final logHash = row['log_hash'] as String? ?? '';
    if (previousHash != expectedPreviousHash || logHash.trim().isEmpty) {
      brokenCount += 1;
    }
    expectedPreviousHash = logHash;
  }
  return brokenCount;
}

String _escapeLikePattern(String value) {
  return value
      .replaceAll('^', '^^')
      .replaceAll('%', '^%')
      .replaceAll('_', '^_');
}

int _intValue(Object? value) {
  if (value == null) return 0;
  if (value is int) return value;
  return int.tryParse(value.toString()) ?? 0;
}
