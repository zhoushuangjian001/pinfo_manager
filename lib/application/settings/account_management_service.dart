import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart';

import '../../app/session/package_session.dart';
import '../../core/ids/id_generator.dart';
import '../../core/security/password_crypto.dart';
import '../../data/package/data_package_store.dart';
import '../../data/package/package_manifest.dart';
import '../common/trace_recorder.dart';
import '../common/write_context.dart';

final accountManagementServiceProvider = Provider<AccountManagementService>(
  (ref) => AccountManagementService(),
);

final accountManagementProvider =
    FutureProvider.autoDispose<AccountManagementSnapshot>((ref) async {
      final session = ref.watch(packageSessionControllerProvider);
      final context = ref.watch(currentWriteContextProvider);
      if (context == null || session.userType != 'admin') {
        throw const AccountManagementException('仅管理员可以访问账号管理');
      }
      return ref.watch(accountManagementServiceProvider).getSnapshot(context);
    });

class AccountManagementService {
  AccountManagementService({
    IdGenerator idGenerator = const IdGenerator(),
    PasswordCrypto? passwordCrypto,
    TraceRecorder traceRecorder = const TraceRecorder(),
  }) : _idGenerator = idGenerator,
       _passwordCrypto = passwordCrypto ?? PasswordCrypto(),
       _traceRecorder = traceRecorder;

  final IdGenerator _idGenerator;
  final PasswordCrypto _passwordCrypto;
  final TraceRecorder _traceRecorder;

  Future<AccountManagementSnapshot> getSnapshot(WriteContext context) async {
    _assertActorAdmin(context);
    final database = context.database.raw;
    final accountRows = database.select('''
      SELECT u.id, u.username, u.display_name, u.account_type, u.status,
             u.valid_from, u.valid_to, u.allowed_village_ids_json,
             u.created_at, u.updated_at, u.object_version,
             GROUP_CONCAT(r.id, '、') AS role_ids,
             GROUP_CONCAT(r.name, '、') AS role_names
      FROM users u
      LEFT JOIN user_roles ur ON ur.user_id = u.id AND ur.status = 'active'
      LEFT JOIN roles r ON r.id = ur.role_id AND r.status = 'active'
      WHERE u.deleted_at IS NULL
      GROUP BY u.id
      ORDER BY u.account_type = 'admin' DESC,
               u.status = 'active' DESC,
               u.username;
      ''');
    final roleRows = database.select('''
      SELECT id, code, name
      FROM roles
      WHERE status = 'active'
      ORDER BY code = 'admin' DESC, name;
      ''');
    final villageRows = database.select('''
      SELECT id, name, status
      FROM villages
      WHERE deleted_at IS NULL
      ORDER BY status = 'active' DESC, name;
      ''');

    return AccountManagementSnapshot(
      accounts: [
        for (final row in accountRows)
          ManagedAccount(
            id: row['id'] as String,
            username: row['username'] as String,
            displayName: row['display_name'] as String,
            accountType: row['account_type'] as String,
            status: row['status'] as String,
            roleIds: _splitValues(row['role_ids'] as String?),
            roleNames: _splitValues(row['role_names'] as String?),
            allowedVillageIds: _decodeStringSet(
              row['allowed_village_ids_json'] as String?,
            ),
            validFrom: _dateTime(row['valid_from'] as String?),
            validTo: _dateTime(row['valid_to'] as String?),
            createdAt: DateTime.parse(row['created_at'] as String),
            updatedAt: DateTime.parse(row['updated_at'] as String),
            objectVersion: row['object_version'] as int,
          ),
      ],
      roles: [
        for (final row in roleRows)
          AccountRoleOption(
            id: row['id'] as String,
            code: row['code'] as String,
            name: row['name'] as String,
          ),
      ],
      villages: [
        for (final row in villageRows)
          AccountVillageOption(
            id: row['id'] as String,
            name: row['name'] as String,
            isActive: row['status'] == 'active',
          ),
      ],
    );
  }

  Future<void> createAccount(
    WriteContext context, {
    required Directory packageDirectory,
    required AccountDraft draft,
  }) async {
    _assertActorAdmin(context);
    _validateDraft(draft, requiresPassword: true);
    final database = context.database.raw;
    _ensureUsernameAvailable(database, draft.username);
    _validateRole(database, draft.roleId);
    _validateVillages(database, draft.allowedVillageIds);

    final now = DateTime.now().toUtc();
    final timestamp = now.toIso8601String();
    final userId = _idGenerator.newId();
    final passwordHash = await _passwordCrypto.hashPassword(draft.password!);
    final manifestState = await _readManifest(packageDirectory);
    final keySlot = await _passwordCrypto.wrapDatabaseKey(
      slotId: _idGenerator.newId(),
      userId: userId,
      username: draft.username.trim(),
      password: draft.password!,
      databaseKey: context.hmacKey,
      slotType: 'account_password',
    );
    final nextManifest = manifestState.manifest.copyWith(
      keySlots: [
        ...manifestState.manifest.keySlots,
        keySlot.copyWith(status: draft.status),
      ],
    );
    final kdfParamsJson = jsonEncode({
      'algorithm': 'pbkdf2_hmac_sha256',
      'iterations': passwordHash.iterations,
      'bits': 256,
    });
    var manifestWriteAttempted = false;

    database.execute('BEGIN IMMEDIATE;');
    try {
      database.execute(
        '''
        INSERT INTO users (
          id, username, display_name, password_hash, password_salt,
          password_kdf_params_json, account_type, valid_from, valid_to,
          allowed_village_ids_json, status, created_at, updated_at,
          object_version
        ) VALUES (?, ?, ?, ?, ?, ?, 'temporary', ?, ?, ?, ?, ?, ?, 1);
        ''',
        [
          userId,
          draft.username.trim(),
          draft.displayName.trim(),
          passwordHash.hash,
          passwordHash.salt,
          kdfParamsJson,
          draft.validFrom?.toUtc().toIso8601String(),
          draft.validTo?.toUtc().toIso8601String(),
          _encodeStringSet(draft.allowedVillageIds),
          draft.status,
          timestamp,
          timestamp,
        ],
      );
      _setRole(database, userId: userId, roleId: draft.roleId, now: timestamp);
      _traceRecorder.recordChange(
        context: context,
        objectType: 'user',
        objectId: userId,
        operation: 'create',
        fieldChanges: {
          'before': null,
          'after': _draftTrace(draft, accountType: 'temporary'),
        },
        baseObjectVersion: 0,
        newObjectVersion: 1,
        batchId: _traceRecorder.newBatchId(),
        action: 'account.create',
        now: now,
      );
      manifestWriteAttempted = true;
      await _writeManifest(packageDirectory, nextManifest);
      database.execute('COMMIT;');
    } catch (error) {
      database.execute('ROLLBACK;');
      if (manifestWriteAttempted) {
        await _restoreManifest(packageDirectory, manifestState.source);
      }
      throw _translateError(error);
    }
  }

  Future<void> updateAccount(
    WriteContext context, {
    required Directory packageDirectory,
    required String accountId,
    required AccountDraft draft,
  }) async {
    _assertActorAdmin(context);
    _validateDraft(draft, requiresPassword: false);
    final database = context.database.raw;
    final current = _loadMutableAccount(database, accountId);
    _ensureUsernameAvailable(
      database,
      draft.username,
      excludingUserId: accountId,
    );
    _validateRole(database, draft.roleId);
    _validateVillages(database, draft.allowedVillageIds);

    final now = DateTime.now().toUtc();
    final timestamp = now.toIso8601String();
    final manifestState = await _readManifest(packageDirectory);
    final slotIndex = _findSlotIndex(
      manifestState.manifest.keySlots,
      userId: accountId,
      username: current.username,
    );
    if (slotIndex < 0) {
      throw const AccountManagementException('账号缺少登录密钥，无法修改');
    }

    final nextSlots = [...manifestState.manifest.keySlots];
    PasswordHash? passwordHash;
    if (draft.password != null && draft.password!.isNotEmpty) {
      passwordHash = await _passwordCrypto.hashPassword(draft.password!);
      nextSlots[slotIndex] = (await _passwordCrypto.wrapDatabaseKey(
        slotId: nextSlots[slotIndex].id,
        userId: accountId,
        username: draft.username.trim(),
        password: draft.password!,
        databaseKey: context.hmacKey,
        slotType: 'account_password',
      )).copyWith(status: draft.status);
    } else {
      nextSlots[slotIndex] = nextSlots[slotIndex].copyWith(
        username: draft.username.trim(),
        status: draft.status,
      );
    }
    final nextManifest = manifestState.manifest.copyWith(keySlots: nextSlots);
    final newVersion = current.objectVersion + 1;
    var manifestWriteAttempted = false;

    database.execute('BEGIN IMMEDIATE;');
    try {
      if (passwordHash == null) {
        database.execute(
          '''
          UPDATE users
          SET username = ?, display_name = ?, valid_from = ?, valid_to = ?,
              allowed_village_ids_json = ?, status = ?, updated_at = ?,
              object_version = ?
          WHERE id = ?;
          ''',
          [
            draft.username.trim(),
            draft.displayName.trim(),
            draft.validFrom?.toUtc().toIso8601String(),
            draft.validTo?.toUtc().toIso8601String(),
            _encodeStringSet(draft.allowedVillageIds),
            draft.status,
            timestamp,
            newVersion,
            accountId,
          ],
        );
      } else {
        final kdfParamsJson = jsonEncode({
          'algorithm': 'pbkdf2_hmac_sha256',
          'iterations': passwordHash.iterations,
          'bits': 256,
        });
        database.execute(
          '''
          UPDATE users
          SET username = ?, display_name = ?, password_hash = ?,
              password_salt = ?, password_kdf_params_json = ?,
              valid_from = ?, valid_to = ?, allowed_village_ids_json = ?,
              status = ?, updated_at = ?, object_version = ?
          WHERE id = ?;
          ''',
          [
            draft.username.trim(),
            draft.displayName.trim(),
            passwordHash.hash,
            passwordHash.salt,
            kdfParamsJson,
            draft.validFrom?.toUtc().toIso8601String(),
            draft.validTo?.toUtc().toIso8601String(),
            _encodeStringSet(draft.allowedVillageIds),
            draft.status,
            timestamp,
            newVersion,
            accountId,
          ],
        );
      }
      _setRole(
        database,
        userId: accountId,
        roleId: draft.roleId,
        now: timestamp,
      );
      _traceRecorder.recordChange(
        context: context,
        objectType: 'user',
        objectId: accountId,
        operation: 'update',
        fieldChanges: {
          'before': current.trace,
          'after': _draftTrace(draft, accountType: 'temporary'),
          if (passwordHash != null) 'password_changed': true,
        },
        baseObjectVersion: current.objectVersion,
        newObjectVersion: newVersion,
        batchId: _traceRecorder.newBatchId(),
        action: 'account.update',
        now: now,
      );
      manifestWriteAttempted = true;
      await _writeManifest(packageDirectory, nextManifest);
      database.execute('COMMIT;');
    } catch (error) {
      database.execute('ROLLBACK;');
      if (manifestWriteAttempted) {
        await _restoreManifest(packageDirectory, manifestState.source);
      }
      throw _translateError(error);
    }
  }

  Future<void> deleteAccount(
    WriteContext context, {
    required Directory packageDirectory,
    required String accountId,
  }) async {
    _assertActorAdmin(context);
    final database = context.database.raw;
    final current = _loadMutableAccount(database, accountId);
    final now = DateTime.now().toUtc();
    final timestamp = now.toIso8601String();
    final manifestState = await _readManifest(packageDirectory);
    final nextSlots = [
      for (final slot in manifestState.manifest.keySlots)
        if (slot.userId == accountId ||
            (slot.userId == null && slot.username == current.username))
          slot.copyWith(status: 'disabled')
        else
          slot,
    ];
    final nextManifest = manifestState.manifest.copyWith(keySlots: nextSlots);
    final newVersion = current.objectVersion + 1;
    var manifestWriteAttempted = false;

    database.execute('BEGIN IMMEDIATE;');
    try {
      database.execute(
        '''
        UPDATE users
        SET status = 'deleted', deleted_at = ?, updated_at = ?,
            object_version = ?
        WHERE id = ?;
        ''',
        [timestamp, timestamp, newVersion, accountId],
      );
      database.execute(
        "UPDATE user_roles SET status = 'inactive' WHERE user_id = ?;",
        [accountId],
      );
      _traceRecorder.recordChange(
        context: context,
        objectType: 'user',
        objectId: accountId,
        operation: 'delete',
        fieldChanges: {
          'before': current.trace,
          'after': {'status': 'deleted', 'deleted_at': timestamp},
        },
        baseObjectVersion: current.objectVersion,
        newObjectVersion: newVersion,
        batchId: _traceRecorder.newBatchId(),
        action: 'account.delete',
        now: now,
      );
      manifestWriteAttempted = true;
      await _writeManifest(packageDirectory, nextManifest);
      database.execute('COMMIT;');
    } catch (error) {
      database.execute('ROLLBACK;');
      if (manifestWriteAttempted) {
        await _restoreManifest(packageDirectory, manifestState.source);
      }
      throw _translateError(error);
    }
  }

  void _assertActorAdmin(WriteContext context) {
    final rows = context.database.raw.select(
      '''
      SELECT account_type
      FROM users
      WHERE id = ? AND status = 'active' AND deleted_at IS NULL
      LIMIT 1;
      ''',
      [context.userId],
    );
    if (rows.isEmpty || rows.first['account_type'] != 'admin') {
      throw const AccountManagementException('仅管理员可以管理账号');
    }
  }

  _MutableAccount _loadMutableAccount(Database database, String accountId) {
    final rows = database.select(
      '''
      SELECT id, username, display_name, account_type, status, valid_from,
             valid_to, allowed_village_ids_json, object_version
      FROM users
      WHERE id = ? AND deleted_at IS NULL
      LIMIT 1;
      ''',
      [accountId],
    );
    if (rows.isEmpty) {
      throw const AccountManagementException('账号不存在或已删除');
    }
    final row = rows.first;
    if (row['account_type'] == 'admin') {
      throw const AccountManagementException('管理员账号受保护，不能修改或删除');
    }
    return _MutableAccount(
      username: row['username'] as String,
      displayName: row['display_name'] as String,
      status: row['status'] as String,
      validFrom: _dateTime(row['valid_from'] as String?),
      validTo: _dateTime(row['valid_to'] as String?),
      allowedVillageIds: _decodeStringSet(
        row['allowed_village_ids_json'] as String?,
      ),
      objectVersion: row['object_version'] as int,
    );
  }

  void _validateDraft(AccountDraft draft, {required bool requiresPassword}) {
    if (draft.username.trim().isEmpty) {
      throw const AccountManagementException('账号不能为空');
    }
    if (!RegExp(r'^[A-Za-z0-9._-]+$').hasMatch(draft.username.trim())) {
      throw const AccountManagementException('账号只能包含字母、数字、点、下划线和短横线');
    }
    if (draft.displayName.trim().isEmpty) {
      throw const AccountManagementException('显示名称不能为空');
    }
    if (requiresPassword &&
        (draft.password == null || draft.password!.isEmpty)) {
      throw const AccountManagementException('新账号必须设置密码');
    }
    if (draft.password != null &&
        draft.password!.isNotEmpty &&
        draft.password!.length < 8) {
      throw const AccountManagementException('密码至少需要 8 位');
    }
    if (!const {'active', 'disabled'}.contains(draft.status)) {
      throw const AccountManagementException('账号状态无效');
    }
    if (draft.validFrom != null &&
        draft.validTo != null &&
        draft.validTo!.isBefore(draft.validFrom!)) {
      throw const AccountManagementException('有效期结束时间不能早于开始时间');
    }
  }

  void _ensureUsernameAvailable(
    Database database,
    String username, {
    String? excludingUserId,
  }) {
    final rows = database.select(
      '''
      SELECT id
      FROM users
      WHERE username = ? AND (? IS NULL OR id <> ?)
      LIMIT 1;
      ''',
      [username.trim(), excludingUserId, excludingUserId],
    );
    if (rows.isNotEmpty) {
      throw const AccountManagementException('账号已存在');
    }
  }

  void _validateRole(Database database, String? roleId) {
    if (roleId == null) return;
    final rows = database.select(
      "SELECT code FROM roles WHERE id = ? AND status = 'active' LIMIT 1;",
      [roleId],
    );
    if (rows.isEmpty) {
      throw const AccountManagementException('所选角色不存在或已停用');
    }
    if (rows.first['code'] == 'admin') {
      throw const AccountManagementException('普通账号不能分配管理员角色');
    }
  }

  void _validateVillages(Database database, Set<String> villageIds) {
    for (final villageId in villageIds) {
      final rows = database.select(
        '''
        SELECT id FROM villages
        WHERE id = ? AND status = 'active' AND deleted_at IS NULL
        LIMIT 1;
        ''',
        [villageId],
      );
      if (rows.isEmpty) {
        throw const AccountManagementException('授权范围包含不存在或已停用的行政村');
      }
    }
  }

  void _setRole(
    Database database, {
    required String userId,
    required String? roleId,
    required String now,
  }) {
    database.execute(
      "UPDATE user_roles SET status = 'inactive' WHERE user_id = ?;",
      [userId],
    );
    if (roleId == null) return;
    database.execute(
      '''
      INSERT INTO user_roles (id, user_id, role_id, created_at, status)
      VALUES (?, ?, ?, ?, 'active')
      ON CONFLICT(user_id, role_id) DO UPDATE SET status = 'active';
      ''',
      [_idGenerator.newId(), userId, roleId, now],
    );
  }

  Future<_ManifestState> _readManifest(Directory packageDirectory) async {
    final file = File(
      p.join(packageDirectory.path, DataPackageStore.packageJsonName),
    );
    if (!file.existsSync()) {
      throw const AccountManagementException('数据包缺少 package.json');
    }
    final source = await file.readAsString();
    final json = jsonDecode(source) as Map<String, Object?>;
    return _ManifestState(
      manifest: DataPackageManifest.fromJson(json),
      source: source,
    );
  }

  Future<void> _writeManifest(
    Directory packageDirectory,
    DataPackageManifest manifest,
  ) {
    final file = File(
      p.join(packageDirectory.path, DataPackageStore.packageJsonName),
    );
    return file.writeAsString(
      const JsonEncoder.withIndent('  ').convert(manifest.toJson()),
      flush: true,
    );
  }

  Future<void> _restoreManifest(Directory packageDirectory, String source) {
    final file = File(
      p.join(packageDirectory.path, DataPackageStore.packageJsonName),
    );
    return file.writeAsString(source, flush: true);
  }

  int _findSlotIndex(
    List<KeySlotEnvelope> slots, {
    required String userId,
    required String username,
  }) {
    return slots.indexWhere(
      (slot) =>
          slot.userId == userId ||
          (slot.userId == null && slot.username == username),
    );
  }

  Map<String, Object?> _draftTrace(
    AccountDraft draft, {
    required String accountType,
  }) {
    return {
      'username': draft.username.trim(),
      'display_name': draft.displayName.trim(),
      'account_type': accountType,
      'role_id': draft.roleId,
      'allowed_village_ids': draft.allowedVillageIds.toList()..sort(),
      'valid_from': draft.validFrom?.toUtc().toIso8601String(),
      'valid_to': draft.validTo?.toUtc().toIso8601String(),
      'status': draft.status,
    };
  }

  AccountManagementException _translateError(Object error) {
    if (error is AccountManagementException) return error;
    if (error is SqliteException && error.message.contains('UNIQUE')) {
      return const AccountManagementException('账号已存在');
    }
    return AccountManagementException('账号操作失败：$error');
  }
}

class AccountManagementSnapshot {
  const AccountManagementSnapshot({
    required this.accounts,
    required this.roles,
    required this.villages,
  });

  final List<ManagedAccount> accounts;
  final List<AccountRoleOption> roles;
  final List<AccountVillageOption> villages;

  List<AccountRoleOption> get assignableRoles => roles
      .where(
        (role) => const {'reader', 'editor', 'reporter'}.contains(role.code),
      )
      .toList();
}

class ManagedAccount {
  const ManagedAccount({
    required this.id,
    required this.username,
    required this.displayName,
    required this.accountType,
    required this.status,
    required this.roleIds,
    required this.roleNames,
    required this.allowedVillageIds,
    required this.validFrom,
    required this.validTo,
    required this.createdAt,
    required this.updatedAt,
    required this.objectVersion,
  });

  final String id;
  final String username;
  final String displayName;
  final String accountType;
  final String status;
  final List<String> roleIds;
  final List<String> roleNames;
  final Set<String> allowedVillageIds;
  final DateTime? validFrom;
  final DateTime? validTo;
  final DateTime createdAt;
  final DateTime updatedAt;
  final int objectVersion;

  bool get isAdmin => accountType == 'admin';
  String? get roleId => roleIds.firstOrNull;
}

class AccountRoleOption {
  const AccountRoleOption({
    required this.id,
    required this.code,
    required this.name,
  });

  final String id;
  final String code;
  final String name;
}

class AccountVillageOption {
  const AccountVillageOption({
    required this.id,
    required this.name,
    required this.isActive,
  });

  final String id;
  final String name;
  final bool isActive;
}

class AccountDraft {
  const AccountDraft({
    required this.username,
    required this.displayName,
    required this.roleId,
    required this.allowedVillageIds,
    required this.validFrom,
    required this.validTo,
    required this.status,
    required this.password,
  });

  final String username;
  final String displayName;
  final String? roleId;
  final Set<String> allowedVillageIds;
  final DateTime? validFrom;
  final DateTime? validTo;
  final String status;
  final String? password;
}

class AccountManagementException implements Exception {
  const AccountManagementException(this.message);

  final String message;

  @override
  String toString() => message;
}

class _ManifestState {
  const _ManifestState({required this.manifest, required this.source});

  final DataPackageManifest manifest;
  final String source;
}

class _MutableAccount {
  const _MutableAccount({
    required this.username,
    required this.displayName,
    required this.status,
    required this.validFrom,
    required this.validTo,
    required this.allowedVillageIds,
    required this.objectVersion,
  });

  final String username;
  final String displayName;
  final String status;
  final DateTime? validFrom;
  final DateTime? validTo;
  final Set<String> allowedVillageIds;
  final int objectVersion;

  Map<String, Object?> get trace => {
    'username': username,
    'display_name': displayName,
    'status': status,
    'valid_from': validFrom?.toUtc().toIso8601String(),
    'valid_to': validTo?.toUtc().toIso8601String(),
    'allowed_village_ids': allowedVillageIds.toList()..sort(),
  };
}

List<String> _splitValues(String? value) {
  final trimmed = value?.trim();
  if (trimmed == null || trimmed.isEmpty) return const [];
  return trimmed.split('、').where((item) => item.isNotEmpty).toList();
}

Set<String> _decodeStringSet(String? value) {
  if (value == null || value.trim().isEmpty) return const {};
  final decoded = jsonDecode(value);
  if (decoded is! List) return const {};
  return {for (final item in decoded) item.toString()};
}

String _encodeStringSet(Set<String> values) {
  if (values.isEmpty) return '[]';
  final sorted = values.toList()..sort();
  return jsonEncode(sorted);
}

DateTime? _dateTime(String? value) {
  if (value == null || value.trim().isEmpty) return null;
  return DateTime.tryParse(value);
}
