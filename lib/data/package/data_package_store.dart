import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:cryptography/cryptography.dart'
    show SecretBoxAuthenticationError;
import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart';

import '../../core/ids/id_generator.dart';
import '../../core/security/password_crypto.dart';
import '../db/app_database.dart';
import 'package_manifest.dart';

class DataPackageStore {
  DataPackageStore({
    IdGenerator idGenerator = const IdGenerator(),
    PasswordCrypto? passwordCrypto,
  }) : _idGenerator = idGenerator,
       _passwordCrypto = passwordCrypto ?? PasswordCrypto();

  final IdGenerator _idGenerator;
  final PasswordCrypto _passwordCrypto;

  static const packageJsonName = 'package.json';
  static const packageManifestName = 'package.manifest';
  static const lockFileName = '.population.lock';
  static const pendingCommitName = 'pending.commit';
  static const databaseRelativePath = 'database/main.db';

  Future<DataPackageMetadata> createPackage(
    CreateDataPackageRequest request,
  ) async {
    _validateCreateRequest(request);

    final packageId = _idGenerator.newId();
    final safeFolderName = _safeFolderName(request.packageName);
    final packageDirectory = Directory(
      p.join(
        request.parentDirectory.path,
        '$safeFolderName-${packageId.substring(0, 8)}.populationpkg',
      ),
    );
    if (packageDirectory.existsSync()) {
      throw const DataPackageException('目标数据包目录已存在');
    }

    try {
      await Directory(
        p.join(packageDirectory.path, 'database'),
      ).create(recursive: true);
      await Directory(p.join(packageDirectory.path, 'attachments')).create();
      await Directory(p.join(packageDirectory.path, 'backups')).create();
      await Directory(p.join(packageDirectory.path, 'sync')).create();

      final now = DateTime.now().toUtc();
      final userId = _idGenerator.newId();
      final roleId = _idGenerator.newId();
      final permissionId = _idGenerator.newId();
      final userRoleId = _idGenerator.newId();
      final townId = _idGenerator.newId();
      final dataFamilyId = _idGenerator.newId();
      final replicaId = _idGenerator.newId();
      final encryptionKeyId = _idGenerator.newId();
      final databaseKey = _passwordCrypto.newDatabaseKey();
      final passwordHash = await _passwordCrypto.hashPassword(
        request.adminPassword,
      );
      final keySlot = await _passwordCrypto.wrapDatabaseKey(
        slotId: _idGenerator.newId(),
        userId: userId,
        username: request.adminUsername,
        password: request.adminPassword,
        databaseKey: databaseKey,
      );

      final manifest = DataPackageManifest(
        packageId: packageId,
        dataFamilyId: dataFamilyId,
        localReplicaId: replicaId,
        packageName: request.packageName,
        townName: request.townName,
        schemaVersion: AppDatabase.schemaVersion,
        databaseRelativePath: databaseRelativePath,
        createdAt: now,
        keySlots: [keySlot],
      );

      final database = await AppDatabase.open(
        File(p.join(packageDirectory.path, databaseRelativePath)),
        databaseKey: base64Encode(databaseKey),
      );
      try {
        _seedInitialData(
          database.raw,
          packageId: packageId,
          dataFamilyId: dataFamilyId,
          replicaId: replicaId,
          encryptionKeyId: encryptionKeyId,
          packageName: request.packageName,
          townName: request.townName,
          townId: townId,
          adminUserId: userId,
          adminUsername: request.adminUsername,
          adminDisplayName: request.adminDisplayName,
          adminPasswordHash: passwordHash,
          roleId: roleId,
          permissionId: permissionId,
          userRoleId: userRoleId,
          now: now,
          databaseKey: databaseKey,
        );
      } finally {
        database.close();
      }

      await _writePackageJson(packageDirectory, manifest);
      await _writePackageManifest(packageDirectory, manifest);
      return inspectPackage(packageDirectory);
    } catch (_) {
      if (packageDirectory.existsSync()) {
        await packageDirectory.delete(recursive: true);
      }
      rethrow;
    }
  }

  Future<DataPackageMetadata> inspectPackage(
    Directory selectedDirectory,
  ) async {
    final packageDirectory = _resolvePackageDirectory(selectedDirectory);
    final manifest = await _readPackageJson(packageDirectory);
    final dbFile = File(p.join(packageDirectory.path, databaseRelativePath));
    final lockFile = File(p.join(packageDirectory.path, lockFileName));
    final pendingCommitFile = File(
      p.join(packageDirectory.path, pendingCommitName),
    );

    final missingItems = <String>[];
    if (!dbFile.existsSync()) missingItems.add(databaseRelativePath);
    if (!File(
      p.join(packageDirectory.path, packageManifestName),
    ).existsSync()) {
      missingItems.add(packageManifestName);
    }

    return DataPackageMetadata(
      packageDirectory: packageDirectory,
      manifest: manifest,
      integrityStatus: missingItems.isEmpty
          ? DataPackageIntegrityStatus.valid
          : DataPackageIntegrityStatus.failed,
      integrityMessage: missingItems.isEmpty
          ? null
          : '缺少必要文件：${missingItems.join(', ')}',
      isLocked: lockFile.existsSync(),
      lockReason: await _readLockReason(lockFile),
      hasPendingCommit: pendingCommitFile.existsSync(),
    );
  }

  Future<AuthenticatedDataPackage> authenticate({
    required DataPackageMetadata metadata,
    required String username,
    required String password,
  }) async {
    if (metadata.integrityStatus != DataPackageIntegrityStatus.valid) {
      throw DataPackageNeedsRepairException(
        metadata.integrityMessage ?? '数据包完整性异常',
      );
    }
    if (metadata.isLocked) {
      throw DataPackageNeedsRepairException('数据包存在异常锁，请先进入修复页面处理');
    }
    if (metadata.hasPendingCommit) {
      throw DataPackageNeedsRepairException('数据包存在未完成提交，请先进入修复页面处理');
    }

    var currentManifest = await _readPackageJson(metadata.packageDirectory);
    if (currentManifest.schemaVersion > AppDatabase.schemaVersion) {
      throw DataPackageAuthenticationException(
        '数据包版本 ${currentManifest.schemaVersion} 高于当前软件支持版本 '
        '${AppDatabase.schemaVersion}，请升级软件后重试',
      );
    }

    final keySlot = currentManifest.keySlots
        .where((slot) => slot.status == 'active' && slot.username == username)
        .firstOrNull;
    if (keySlot == null) {
      throw const DataPackageAuthenticationException('账号或密码错误');
    }

    final databaseKey = await _unwrapDatabaseKey(keySlot, password);
    _acquireLock(metadata.packageDirectory, username);

    AppDatabase? database;
    try {
      database = await AppDatabase.open(
        File(
          p.join(
            metadata.packageDirectory.path,
            currentManifest.databaseRelativePath,
          ),
        ),
        databaseKey: base64Encode(databaseKey),
      );
      if (currentManifest.schemaVersion < AppDatabase.schemaVersion) {
        database.raw.execute('UPDATE package_meta SET schema_version = ?;', [
          AppDatabase.schemaVersion,
        ]);
        currentManifest = currentManifest.copyWith(
          schemaVersion: AppDatabase.schemaVersion,
        );
        await _writePackageJson(metadata.packageDirectory, currentManifest);
        await _writePackageManifest(metadata.packageDirectory, currentManifest);
      }
      final user = await _verifyDatabaseUser(
        database.raw,
        username: username,
        password: password,
      );
      _recordLogin(
        database.raw,
        metadata: metadata,
        user: user,
        now: DateTime.now().toUtc(),
        databaseKey: databaseKey,
      );
      return AuthenticatedDataPackage(
        metadata: DataPackageMetadata(
          packageDirectory: metadata.packageDirectory,
          manifest: currentManifest,
          integrityStatus: metadata.integrityStatus,
          integrityMessage: metadata.integrityMessage,
          isLocked: metadata.isLocked,
          lockReason: metadata.lockReason,
          hasPendingCommit: metadata.hasPendingCommit,
        ),
        database: database,
        databaseKey: databaseKey,
        user: user,
      );
    } catch (_) {
      try {
        database?.close();
      } finally {
        releasePackageLock(metadata.packageDirectory);
      }
      rethrow;
    }
  }

  void closeAuthenticatedPackage(AuthenticatedDataPackage package) {
    try {
      package.database.close();
    } finally {
      releasePackageLock(package.metadata.packageDirectory);
    }
  }

  Future<DataPackageMetadata> clearRepairMarkers(
    Directory packageDirectory,
  ) async {
    releasePackageLock(packageDirectory);
    final pendingCommitFile = File(
      p.join(packageDirectory.path, pendingCommitName),
    );
    if (pendingCommitFile.existsSync()) {
      await pendingCommitFile.delete();
    }
    return inspectPackage(packageDirectory);
  }

  void releasePackageLock(Directory packageDirectory) {
    final lockFile = File(p.join(packageDirectory.path, lockFileName));
    if (lockFile.existsSync()) {
      lockFile.deleteSync();
    }
  }

  Future<Uint8List> _unwrapDatabaseKey(
    KeySlotEnvelope keySlot,
    String password,
  ) async {
    try {
      return await _passwordCrypto.unwrapDatabaseKey(
        slot: keySlot,
        password: password,
      );
    } on SecretBoxAuthenticationError {
      throw const DataPackageAuthenticationException('账号或密码错误');
    }
  }

  Future<PackageUser> _verifyDatabaseUser(
    Database database, {
    required String username,
    required String password,
  }) async {
    final rows = database.select(
      '''
      SELECT id, username, display_name, account_type, password_hash,
             password_salt, password_kdf_params_json, allowed_village_ids_json,
             valid_from, valid_to
      FROM users
      WHERE username = ? AND status = 'active' AND deleted_at IS NULL
      LIMIT 1;
      ''',
      [username],
    );
    if (rows.isEmpty) {
      throw const DataPackageAuthenticationException('账号或密码错误');
    }

    final row = rows.first;
    if (row['account_type'] == 'temporary') {
      final now = DateTime.now().toUtc();
      final validFrom = DateTime.tryParse(row['valid_from'] as String? ?? '');
      final validTo = DateTime.tryParse(row['valid_to'] as String? ?? '');
      if ((validFrom != null && now.isBefore(validFrom.toUtc())) ||
          (validTo != null && now.isAfter(validTo.toUtc()))) {
        throw const DataPackageAuthenticationException('账号或密码错误');
      }
    }
    final kdfParams =
        jsonDecode(row['password_kdf_params_json'] as String)
            as Map<String, Object?>;
    final ok = await _passwordCrypto.verifyPassword(
      password: password,
      expectedHash: row['password_hash'] as Uint8List,
      salt: row['password_salt'] as Uint8List,
      iterations: kdfParams['iterations'] as int,
    );
    if (!ok) {
      throw const DataPackageAuthenticationException('账号或密码错误');
    }

    return PackageUser(
      id: row['id'] as String,
      username: row['username'] as String,
      displayName: row['display_name'] as String,
      accountType: row['account_type'] as String,
      allowedVillageIds: _decodeStringSet(
        row['allowed_village_ids_json'] as String?,
      ),
    );
  }

  void _seedInitialData(
    Database database, {
    required String packageId,
    required String dataFamilyId,
    required String replicaId,
    required String encryptionKeyId,
    required String packageName,
    required String townName,
    required String townId,
    required String adminUserId,
    required String adminUsername,
    required String adminDisplayName,
    required PasswordHash adminPasswordHash,
    required String roleId,
    required String permissionId,
    required String userRoleId,
    required DateTime now,
    required List<int> databaseKey,
  }) {
    final timestamp = now.toIso8601String();
    final kdfParamsJson = jsonEncode({
      'algorithm': 'pbkdf2_hmac_sha256',
      'iterations': adminPasswordHash.iterations,
      'bits': 256,
    });

    database.execute('BEGIN IMMEDIATE;');
    try {
      database.execute(
        '''
        INSERT INTO package_meta (
          id, data_family_id, package_name, town_name, schema_version,
          encryption_key_id, local_replica_id, created_at
        ) VALUES (?, ?, ?, ?, ?, ?, ?, ?);
        ''',
        [
          packageId,
          dataFamilyId,
          packageName,
          townName,
          AppDatabase.schemaVersion,
          encryptionKeyId,
          replicaId,
          timestamp,
        ],
      );
      database.execute(
        '''
        INSERT INTO replicas (
          replica_id, data_family_id, created_at, status
        ) VALUES (?, ?, ?, 'active');
        ''',
        [replicaId, dataFamilyId, timestamp],
      );
      database.execute(
        '''
        INSERT INTO replica_sequence_counters (
          replica_id, next_sequence_no, updated_at
        ) VALUES (?, 1, ?);
        ''',
        [replicaId, timestamp],
      );
      database.execute(
        '''
        INSERT INTO users (
          id, username, display_name, password_hash, password_salt,
          password_kdf_params_json, account_type, allowed_village_ids_json,
          status, created_at, updated_at
        ) VALUES (?, ?, ?, ?, ?, ?, 'admin', ?, 'active', ?, ?);
        ''',
        [
          adminUserId,
          adminUsername,
          adminDisplayName,
          adminPasswordHash.hash,
          adminPasswordHash.salt,
          kdfParamsJson,
          jsonEncode(<String>[]),
          timestamp,
          timestamp,
        ],
      );
      database.execute(
        '''
        INSERT INTO roles (id, code, name, status, created_at, updated_at)
        VALUES (?, 'admin', '管理员', 'active', ?, ?);
        ''',
        [roleId, timestamp, timestamp],
      );
      database.execute(
        '''
        INSERT INTO permissions (id, code, name, module)
        VALUES (?, '*', '全部权限', 'system');
        ''',
        [permissionId],
      );
      database.execute(
        '''
        INSERT INTO user_roles (id, user_id, role_id, created_at, status)
        VALUES (?, ?, ?, ?, 'active');
        ''',
        [userRoleId, adminUserId, roleId, timestamp],
      );
      database.execute(
        '''
        INSERT INTO towns (
          id, name, status, created_at, updated_at
        ) VALUES (?, ?, 'active', ?, ?);
        ''',
        [townId, townName, timestamp, timestamp],
      );
      _seedDefaultVillages(database, townId: townId, timestamp: timestamp);
      _insertAuditLog(
        database,
        userId: adminUserId,
        action: 'package.create',
        detailJson: jsonEncode({
          'package_id': packageId,
          'data_family_id': dataFamilyId,
          'replica_id': replicaId,
        }),
        now: timestamp,
        databaseKey: databaseKey,
      );
      database.execute('COMMIT;');
    } catch (_) {
      database.execute('ROLLBACK;');
      rethrow;
    }
  }

  void _seedDefaultVillages(
    Database database, {
    required String townId,
    required String timestamp,
  }) {
    const names = ['东桥村', '西河村', '南岭村', '北湾村'];
    for (final name in names) {
      database.execute(
        '''
        INSERT INTO villages (
          id, town_id, name, status, created_at, updated_at
        ) VALUES (?, ?, ?, 'active', ?, ?);
        ''',
        [_idGenerator.newId(), townId, name, timestamp, timestamp],
      );
    }
  }

  void _recordLogin(
    Database database, {
    required DataPackageMetadata metadata,
    required PackageUser user,
    required DateTime now,
    required List<int> databaseKey,
  }) {
    final timestamp = now.toIso8601String();
    database.execute('BEGIN IMMEDIATE;');
    try {
      database.execute(
        '''
        UPDATE package_meta
        SET last_opened_at = ?, last_trusted_time = ?
        WHERE id = ?;
        ''',
        [timestamp, timestamp, metadata.manifest.packageId],
      );
      database.execute(
        '''
        INSERT INTO trusted_time_logs (
          id, observed_time, last_trusted_time, result, user_id, created_at
        ) VALUES (?, ?, ?, 'valid', ?, ?);
        ''',
        [_idGenerator.newId(), timestamp, timestamp, user.id, timestamp],
      );
      _insertAuditLog(
        database,
        userId: user.id,
        action: 'auth.login',
        detailJson: jsonEncode({
          'username': user.username,
          'package_id': metadata.manifest.packageId,
          'result': 'success',
          'device_info': {
            'platform': Platform.operatingSystem,
            'computer_name': Platform.localHostname,
          },
        }),
        now: timestamp,
        databaseKey: databaseKey,
      );
      database.execute('COMMIT;');
    } catch (_) {
      database.execute('ROLLBACK;');
      rethrow;
    }
  }

  void _insertAuditLog(
    Database database, {
    required String userId,
    required String action,
    required String detailJson,
    required String now,
    required List<int> databaseKey,
  }) {
    final previousRows = database.select('''
      SELECT log_hash FROM audit_logs
      ORDER BY created_at DESC, id DESC
      LIMIT 1;
      ''');
    final previousHash = previousRows.isEmpty
        ? ''
        : previousRows.first['log_hash'] as String;
    final logHash = Hmac(
      sha256,
      databaseKey,
    ).convert(utf8.encode('$previousHash|$userId|$action|$detailJson|$now'));
    database.execute(
      '''
      INSERT INTO audit_logs (
        id, log_type, user_id, action, detail_json,
        previous_hash, log_hash, created_at
      ) VALUES (?, 'security', ?, ?, ?, NULLIF(?, ''), ?, ?);
      ''',
      [
        _idGenerator.newId(),
        userId,
        action,
        detailJson,
        previousHash,
        logHash.toString(),
        now,
      ],
    );
  }

  void _acquireLock(Directory packageDirectory, String username) {
    final lockFile = File(p.join(packageDirectory.path, lockFileName));
    if (lockFile.existsSync()) {
      throw const DataPackageNeedsRepairException('数据包已被锁定');
    }
    lockFile.writeAsStringSync(
      const JsonEncoder.withIndent('  ').convert({
        'username': username,
        'pid': pid,
        'created_at': DateTime.now().toUtc().toIso8601String(),
      }),
      flush: true,
    );
  }

  Directory _resolvePackageDirectory(Directory selectedDirectory) {
    final normalizedDirectory = Directory(
      p.normalize(selectedDirectory.absolute.path),
    );
    if (File(p.join(normalizedDirectory.path, packageJsonName)).existsSync()) {
      return normalizedDirectory;
    }

    final packageAncestor = _findPackageAncestor(normalizedDirectory);
    if (packageAncestor != null) return packageAncestor;

    if (!normalizedDirectory.existsSync()) {
      throw DataPackageException('目录不存在：${normalizedDirectory.path}');
    }

    final packageChildren = _directPackageChildren(normalizedDirectory);
    if (packageChildren.length == 1) return packageChildren.single;
    if (packageChildren.length > 1) {
      throw const DataPackageException(
        '当前目录包含多个 .populationpkg 数据包，请选择具体的数据包目录',
      );
    }

    throw const DataPackageException('不是有效的数据包目录：缺少 package.json');
  }

  Directory? _findPackageAncestor(Directory directory) {
    var current = directory;
    while (true) {
      if (_isPackageDirectoryName(current.path)) return current;
      final parentPath = p.dirname(current.path);
      if (parentPath == current.path) return null;
      current = Directory(parentPath);
    }
  }

  List<Directory> _directPackageChildren(Directory directory) {
    try {
      return directory
          .listSync(followLinks: false)
          .whereType<Directory>()
          .where((entry) => _isPackageDirectoryName(entry.path))
          .map((entry) => Directory(p.normalize(entry.absolute.path)))
          .toList(growable: false);
    } on FileSystemException catch (error) {
      throw DataPackageException('无法读取目录：${error.message}');
    }
  }

  bool _isPackageDirectoryName(String directoryPath) {
    return p.basename(directoryPath).toLowerCase().endsWith('.populationpkg');
  }

  Future<String?> _readLockReason(File lockFile) async {
    if (!lockFile.existsSync()) return null;

    const guidance = '确认没有其他软件窗口正在使用该数据包后，可以点击“清除异常标记”。';
    try {
      final lockJson = jsonDecode(await lockFile.readAsString());
      if (lockJson is! Map<String, Object?>) {
        return '数据包存在异常锁，锁文件格式无法识别。\n$guidance';
      }

      final username = lockJson['username']?.toString();
      final pid = lockJson['pid']?.toString();
      final createdAtText = lockJson['created_at']?.toString();
      final createdAt = createdAtText == null
          ? null
          : DateTime.tryParse(createdAtText)?.toLocal();

      final lines = <String>[
        '数据包存在异常锁，可能是上次未正常关闭，或正在被其他窗口使用。',
        if (username != null && username.isNotEmpty) '锁定账号：$username',
        if (pid != null && pid.isNotEmpty) '进程 ID：$pid',
        if (createdAt != null) '锁定时间：${_formatDateTime(createdAt)}',
        guidance,
      ];
      return lines.join('\n');
    } on FormatException {
      return '数据包存在异常锁，锁文件内容无法解析。\n$guidance';
    } on FileSystemException catch (error) {
      return '数据包存在异常锁，但无法读取锁文件：${error.message}。\n$guidance';
    }
  }

  String _formatDateTime(DateTime value) {
    String twoDigits(int number) => number.toString().padLeft(2, '0');
    return '${value.year}-${twoDigits(value.month)}-${twoDigits(value.day)} '
        '${twoDigits(value.hour)}:${twoDigits(value.minute)}:${twoDigits(value.second)}';
  }

  Future<DataPackageManifest> _readPackageJson(Directory directory) async {
    final file = File(p.join(directory.path, packageJsonName));
    if (!file.existsSync()) {
      throw const DataPackageException('不是有效的数据包目录：缺少 package.json');
    }
    final json = jsonDecode(await file.readAsString()) as Map<String, Object?>;
    return DataPackageManifest.fromJson(json);
  }

  Future<void> _writePackageJson(
    Directory directory,
    DataPackageManifest manifest,
  ) {
    final file = File(p.join(directory.path, packageJsonName));
    return file.writeAsString(
      const JsonEncoder.withIndent('  ').convert(manifest.toJson()),
      flush: true,
    );
  }

  Future<void> _writePackageManifest(
    Directory directory,
    DataPackageManifest manifest,
  ) {
    final file = File(p.join(directory.path, packageManifestName));
    return file.writeAsString(
      const JsonEncoder.withIndent('  ').convert({
        'manifest_version': 1,
        'generated_at': DateTime.now().toUtc().toIso8601String(),
        'schema_version': manifest.schemaVersion,
        'files': [
          {'path': packageJsonName, 'required': true},
          {'path': manifest.databaseRelativePath, 'required': true},
        ],
      }),
      flush: true,
    );
  }

  void _validateCreateRequest(CreateDataPackageRequest request) {
    if (request.packageName.trim().isEmpty) {
      throw const DataPackageException('数据包名称不能为空');
    }
    if (request.townName.trim().isEmpty) {
      throw const DataPackageException('乡镇名称不能为空');
    }
    if (request.adminUsername.trim().isEmpty) {
      throw const DataPackageException('管理员账号不能为空');
    }
    if (request.adminPassword.length < 8) {
      throw const DataPackageException('管理员密码至少需要 8 位');
    }
    if (!request.parentDirectory.existsSync()) {
      throw const DataPackageException('保存目录不存在');
    }
  }

  String _safeFolderName(String value) {
    final sanitized = value.trim().replaceAll(RegExp(r'[\\/:*?"<>|]'), '_');
    return sanitized.isEmpty ? 'population' : sanitized;
  }

  Set<String> _decodeStringSet(String? jsonText) {
    if (jsonText == null || jsonText.isEmpty) return const <String>{};
    final values = jsonDecode(jsonText) as List<Object?>;
    return {for (final value in values) value.toString()};
  }
}

class CreateDataPackageRequest {
  const CreateDataPackageRequest({
    required this.parentDirectory,
    required this.packageName,
    required this.townName,
    required this.adminUsername,
    required this.adminDisplayName,
    required this.adminPassword,
  });

  final Directory parentDirectory;
  final String packageName;
  final String townName;
  final String adminUsername;
  final String adminDisplayName;
  final String adminPassword;
}

class DataPackageMetadata {
  const DataPackageMetadata({
    required this.packageDirectory,
    required this.manifest,
    required this.integrityStatus,
    required this.isLocked,
    required this.hasPendingCommit,
    this.integrityMessage,
    this.lockReason,
  });

  final Directory packageDirectory;
  final DataPackageManifest manifest;
  final DataPackageIntegrityStatus integrityStatus;
  final String? integrityMessage;
  final bool isLocked;
  final String? lockReason;
  final bool hasPendingCommit;
}

class AuthenticatedDataPackage {
  const AuthenticatedDataPackage({
    required this.metadata,
    required this.database,
    required this.databaseKey,
    required this.user,
  });

  final DataPackageMetadata metadata;
  final AppDatabase database;
  final Uint8List databaseKey;
  final PackageUser user;
}

class PackageUser {
  const PackageUser({
    required this.id,
    required this.username,
    required this.displayName,
    required this.accountType,
    required this.allowedVillageIds,
  });

  final String id;
  final String username;
  final String displayName;
  final String accountType;
  final Set<String> allowedVillageIds;
}

enum DataPackageIntegrityStatus { valid, failed }

class DataPackageException implements Exception {
  const DataPackageException(this.message);

  final String message;

  @override
  String toString() => message;
}

class DataPackageAuthenticationException extends DataPackageException {
  const DataPackageAuthenticationException(super.message);
}

class DataPackageNeedsRepairException extends DataPackageException {
  const DataPackageNeedsRepairException(super.message);
}

extension _FirstOrNull<T> on Iterable<T> {
  T? get firstOrNull {
    final iterator = this.iterator;
    if (!iterator.moveNext()) return null;
    return iterator.current;
  }
}
