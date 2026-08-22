import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sqlite3/sqlite3.dart';

import '../../app/session/package_session.dart';
import '../../data/db/app_database.dart';
import '../common/trace_recorder.dart';
import '../common/write_context.dart';
import 'settings_models.dart';

final settingsServiceProvider = Provider<SettingsService>(
  (ref) => SettingsService(),
);

final settingsOverviewProvider = FutureProvider.autoDispose<SettingsOverview>((
  ref,
) async {
  final context = ref.watch(currentWriteContextProvider);
  if (context == null) return SettingsOverview.empty();
  return ref.watch(settingsServiceProvider).getOverview(context);
});

class SettingsService {
  SettingsService({TraceRecorder traceRecorder = const TraceRecorder()})
    : _traceRecorder = traceRecorder;

  final TraceRecorder _traceRecorder;

  Future<SettingsOverview> getOverview(WriteContext context) async {
    final database = context.database.raw;
    return SettingsOverview(
      packageInfo: _packageInfo(database),
      townInfo: _townInfo(database),
      villages: _villages(database),
      users: _users(database),
      roleCount: _count(database, 'roles', "status = 'active'"),
      permissionCount: _count(database, 'permissions'),
      replicaCount: _count(database, 'replicas', "status = 'active'"),
      changeCount: _count(database, 'change_events'),
      auditLogCount: _count(database, 'audit_logs'),
      schemaVersion: _pragmaUserVersion(database),
      expectedSchemaVersion: AppDatabase.schemaVersion,
    );
  }

  Future<void> setVillageActive(
    WriteContext context, {
    required String villageId,
    required bool isActive,
  }) async {
    final database = context.database.raw;
    final nextStatus = isActive ? 'active' : 'inactive';
    final now = DateTime.now().toUtc();
    final timestamp = now.toIso8601String();
    final batchId = _traceRecorder.newBatchId();

    database.execute('BEGIN IMMEDIATE;');
    try {
      final rows = database.select(
        '''
        SELECT id, name, status, object_version
        FROM villages
        WHERE id = ? AND deleted_at IS NULL
        LIMIT 1;
        ''',
        [villageId],
      );
      if (rows.isEmpty) {
        throw const SettingsException('行政村不存在');
      }

      final village = rows.first;
      final currentStatus = village['status'] as String;
      if (currentStatus == nextStatus) {
        database.execute('COMMIT;');
        return;
      }
      if (!isActive && currentStatus == 'active') {
        final activeCount = _count(
          database,
          'villages',
          "status = 'active' AND deleted_at IS NULL",
        );
        if (activeCount <= 1) {
          throw const SettingsException('至少保留一个启用的行政村');
        }
      }

      final oldVersion = village['object_version'] as int;
      final newVersion = oldVersion + 1;
      database.execute(
        '''
        UPDATE villages
        SET status = ?, updated_at = ?, object_version = ?
        WHERE id = ?;
        ''',
        [nextStatus, timestamp, newVersion, villageId],
      );
      _traceRecorder.recordChange(
        context: context,
        objectType: 'village',
        objectId: villageId,
        operation: 'update',
        fieldChanges: {
          'before': {
            'name': village['name'],
            'status': currentStatus,
            'object_version': oldVersion,
          },
          'after': {
            'name': village['name'],
            'status': nextStatus,
            'object_version': newVersion,
          },
        },
        baseObjectVersion: oldVersion,
        newObjectVersion: newVersion,
        batchId: batchId,
        action: isActive ? 'village.activate' : 'village.deactivate',
        now: now,
      );
      database.execute('COMMIT;');
    } catch (_) {
      database.execute('ROLLBACK;');
      rethrow;
    }
  }

  PackageSettingsInfo _packageInfo(Database database) {
    final rows = database.select('''
      SELECT package_name, data_family_id, local_replica_id,
             encryption_key_id, created_at, last_opened_at, last_trusted_time
      FROM package_meta
      ORDER BY created_at DESC
      LIMIT 1;
      ''');
    if (rows.isEmpty) {
      return const PackageSettingsInfo(
        packageName: '未登记',
        dataFamilyId: '',
        localReplicaId: '',
        encryptionKeyId: '',
        createdAt: null,
        lastOpenedAt: null,
        lastTrustedTime: null,
      );
    }
    final row = rows.single;
    return PackageSettingsInfo(
      packageName: row['package_name'] as String,
      dataFamilyId: row['data_family_id'] as String,
      localReplicaId: row['local_replica_id'] as String,
      encryptionKeyId: row['encryption_key_id'] as String,
      createdAt: _dateTime(row['created_at'] as String?),
      lastOpenedAt: _dateTime(row['last_opened_at'] as String?),
      lastTrustedTime: _dateTime(row['last_trusted_time'] as String?),
    );
  }

  TownSettingsInfo _townInfo(Database database) {
    final rows = database.select('''
      SELECT id, name, status
      FROM towns
      WHERE deleted_at IS NULL
      ORDER BY status = 'active' DESC, updated_at DESC
      LIMIT 1;
      ''');
    if (rows.isEmpty) {
      return const TownSettingsInfo(id: '', name: '未登记', status: 'unknown');
    }
    final row = rows.single;
    return TownSettingsInfo(
      id: row['id'] as String,
      name: row['name'] as String,
      status: row['status'] as String,
    );
  }

  List<VillageSettingsInfo> _villages(Database database) {
    final rows = database.select('''
      SELECT v.id, v.name, v.status
      FROM villages v
      WHERE v.deleted_at IS NULL
      ORDER BY v.status = 'active' DESC, v.name;
      ''');
    return [
      for (final row in rows)
        VillageSettingsInfo(
          id: row['id'] as String,
          name: row['name'] as String,
          status: row['status'] as String,
        ),
    ];
  }

  List<UserSettingsInfo> _users(Database database) {
    final rows = database.select('''
      SELECT u.id, u.username, u.display_name, u.account_type, u.status,
             u.allowed_village_ids_json, u.created_at, u.updated_at,
             u.valid_from, u.valid_to,
             GROUP_CONCAT(r.name, '、') AS role_names
      FROM users u
      LEFT JOIN user_roles ur ON ur.user_id = u.id AND ur.status = 'active'
      LEFT JOIN roles r ON r.id = ur.role_id AND r.status = 'active'
      WHERE u.deleted_at IS NULL
      GROUP BY u.id
      ORDER BY u.status = 'active' DESC, u.account_type, u.username;
      ''');
    return [
      for (final row in rows)
        UserSettingsInfo(
          id: row['id'] as String,
          username: row['username'] as String,
          displayName: row['display_name'] as String,
          accountType: row['account_type'] as String,
          status: row['status'] as String,
          roleNames: _splitRoleNames(row['role_names'] as String?),
          allowedVillageCount: _allowedVillageCount(
            row['allowed_village_ids_json'] as String?,
          ),
          createdAt: DateTime.parse(row['created_at'] as String),
          updatedAt: DateTime.parse(row['updated_at'] as String),
          validFrom: _dateTime(row['valid_from'] as String?),
          validTo: _dateTime(row['valid_to'] as String?),
        ),
    ];
  }

  int _count(Database database, String tableName, [String? whereSql]) {
    final rows = database.select('''
      SELECT COUNT(*) AS count
      FROM $tableName
      ${whereSql == null ? '' : 'WHERE $whereSql'};
      ''');
    return _intValue(rows.single['count']);
  }

  int _pragmaUserVersion(Database database) {
    final row = database.select('PRAGMA user_version;').single;
    return _intValue(row.values.single);
  }
}

List<String> _splitRoleNames(String? value) {
  final trimmed = value?.trim();
  if (trimmed == null || trimmed.isEmpty) return const [];
  return trimmed.split('、').where((item) => item.trim().isNotEmpty).toList();
}

int _allowedVillageCount(String? value) {
  final trimmed = value?.trim();
  if (trimmed == null || trimmed.isEmpty) return 0;
  final decoded = jsonDecode(trimmed);
  if (decoded is! List) return 0;
  return decoded.length;
}

DateTime? _dateTime(String? value) {
  final trimmed = value?.trim();
  if (trimmed == null || trimmed.isEmpty) return null;
  return DateTime.tryParse(trimmed);
}

int _intValue(Object? value) {
  if (value == null) return 0;
  if (value is int) return value;
  return int.tryParse(value.toString()) ?? 0;
}

class SettingsException implements Exception {
  const SettingsException(this.message);

  final String message;

  @override
  String toString() => message;
}
