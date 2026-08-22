import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;

import '../../app/session/package_session.dart';
import '../../core/ids/id_generator.dart';
import '../../data/db/database_connection.dart';
import '../../data/package/data_package_store.dart';
import '../common/trace_recorder.dart';
import '../common/write_context.dart';
import '../data_health/data_health_models.dart';
import '../data_health/data_health_service.dart';
import 'data_backup_models.dart';

final dataBackupServiceProvider = Provider<DataBackupService>(
  (ref) => DataBackupService(),
);

final dataBackupListProvider =
    FutureProvider.autoDispose<List<DataBackupPoint>>((ref) async {
      final session = ref.watch(packageSessionControllerProvider);
      final packagePath = session.packagePath;
      if (packagePath == null) return const <DataBackupPoint>[];
      return ref
          .watch(dataBackupServiceProvider)
          .listBackups(Directory(packagePath));
    });

class DataBackupService {
  DataBackupService({
    IdGenerator idGenerator = const IdGenerator(),
    TraceRecorder traceRecorder = const TraceRecorder(),
    DataHealthService healthService = const DataHealthService(),
  }) : _idGenerator = idGenerator,
       _traceRecorder = traceRecorder,
       _healthService = healthService;

  final IdGenerator _idGenerator;
  final TraceRecorder _traceRecorder;
  final DataHealthService _healthService;

  static const backupManifestName = 'backup.json';
  static const backupExtension = '.populationbackup';

  Future<List<DataBackupPoint>> listBackups(Directory packageDirectory) async {
    final backupsDirectory = Directory(
      p.join(packageDirectory.path, 'backups'),
    );
    if (!backupsDirectory.existsSync()) return const <DataBackupPoint>[];

    final points = <DataBackupPoint>[];
    for (final entry in backupsDirectory.listSync(followLinks: false)) {
      if (entry is! Directory || !entry.path.endsWith(backupExtension)) {
        continue;
      }

      final manifestFile = File(p.join(entry.path, backupManifestName));
      if (!manifestFile.existsSync()) {
        points.add(_invalidPoint(entry, '缺少 backup.json'));
        continue;
      }

      try {
        final json = jsonDecode(manifestFile.readAsStringSync());
        if (json is! Map<String, Object?>) {
          points.add(_invalidPoint(entry, 'backup.json 不是有效对象'));
          continue;
        }
        points.add(DataBackupPoint.fromJson(json, directoryPath: entry.path));
      } on Object catch (error) {
        points.add(_invalidPoint(entry, 'backup.json 解析失败：$error'));
      }
    }

    points.sort((first, second) => second.createdAt.compareTo(first.createdAt));
    return List.unmodifiable(points);
  }

  Future<DataBackupCreateResult> createBackup(
    WriteContext context, {
    required Directory packageDirectory,
    String? backupName,
    DataHealthReport? healthReport,
  }) async {
    _requirePackageDirectory(packageDirectory);
    final currentHealth =
        healthReport != null &&
            _healthService.isCurrent(
              context,
              healthReport,
              packageDirectory: packageDirectory,
            )
        ? healthReport
        : await _healthService.runQuick(
            context,
            packageDirectory: packageDirectory,
          );
    if (currentHealth.hasBlockingIssues) {
      throw DataBackupException(
        '数据体检存在 ${currentHealth.errorCount} 个错误，请先处理后再备份。',
      );
    }

    final packageJson = await _readJsonObject(
      File(p.join(packageDirectory.path, DataPackageStore.packageJsonName)),
      'package.json',
    );
    final backupId = _idGenerator.newId();
    final createdAt = DateTime.now().toUtc();
    final timestamp = _compactTimestamp(createdAt);
    final resolvedName = _blankToNull(backupName) ?? '备份 $timestamp';
    final backupsDirectory = Directory(
      p.join(packageDirectory.path, 'backups'),
    );
    await backupsDirectory.create(recursive: true);

    final tempDirectory = Directory(
      p.join(backupsDirectory.path, '.$backupId.creating'),
    );
    final finalDirectory = Directory(
      p.join(
        backupsDirectory.path,
        '${timestamp}_${backupId.substring(0, 8)}$backupExtension',
      ),
    );

    if (tempDirectory.existsSync()) {
      await tempDirectory.delete(recursive: true);
    }
    if (finalDirectory.existsSync()) {
      throw const DataBackupException('目标备份目录已存在，请稍后重试');
    }

    try {
      await _createBackupLayout(tempDirectory);
      await _copyRequiredPackageFiles(packageDirectory, tempDirectory);
      await _copyAttachments(packageDirectory, tempDirectory);
      await _backupDatabase(
        context,
        File(p.join(tempDirectory.path, DataPackageStore.databaseRelativePath)),
      );

      final fileDigests = await _collectFileDigests(
        tempDirectory,
        context.hmacKey,
      );
      final databaseSize = File(
        p.join(tempDirectory.path, DataPackageStore.databaseRelativePath),
      ).lengthSync();
      final totalSize = _sumBackupFileSizes(tempDirectory);

      var point = DataBackupPoint(
        backupId: backupId,
        backupName: resolvedName,
        packageId: packageJson['package_id'] as String,
        dataFamilyId: packageJson['data_family_id'] as String,
        sourceReplicaId: packageJson['local_replica_id'] as String,
        packageName: packageJson['package_name'] as String,
        townName: packageJson['town_name'] as String,
        createdAt: createdAt,
        createdBy: context.userId,
        directoryPath: finalDirectory.path,
        databaseSizeBytes: databaseSize,
        totalSizeBytes: totalSize,
        fileCount: fileDigests.length,
        healthErrorCount: currentHealth.errorCount,
        healthWarningCount: currentHealth.warningCount,
        status: DataBackupStatus.unknown,
        fileDigests: fileDigests,
      );

      await _writeBackupManifest(tempDirectory, point);
      await tempDirectory.rename(finalDirectory.path);
      final verification = await verifyBackup(
        finalDirectory,
        databaseKey: context.hmacKey,
      );
      if (!verification.isValid) {
        if (finalDirectory.existsSync()) {
          await finalDirectory.delete(recursive: true);
        }
        throw DataBackupException('备份校验失败：${verification.summary}');
      }

      point = point.copyWith(
        status: DataBackupStatus.verified,
        verificationMessage: verification.summary,
      );
      await _writeBackupManifest(finalDirectory, point);
      _recordBackupLogs(
        context,
        point: point,
        verification: verification,
        now: DateTime.now().toUtc(),
      );

      return DataBackupCreateResult(point: point, verification: verification);
    } on DataBackupException {
      if (tempDirectory.existsSync()) {
        await tempDirectory.delete(recursive: true);
      }
      if (finalDirectory.existsSync()) {
        await finalDirectory.delete(recursive: true);
      }
      rethrow;
    } on Object catch (error) {
      if (tempDirectory.existsSync()) {
        await tempDirectory.delete(recursive: true);
      }
      if (finalDirectory.existsSync()) {
        await finalDirectory.delete(recursive: true);
      }
      throw DataBackupException('创建备份失败：$error');
    }
  }

  Future<DataBackupVerification> verifyBackup(
    Directory backupDirectory, {
    required List<int> databaseKey,
  }) async {
    final messages = <String>[];
    final manifestFile = File(p.join(backupDirectory.path, backupManifestName));
    if (!backupDirectory.existsSync()) {
      return const DataBackupVerification(
        isValid: false,
        messages: ['备份目录不存在'],
      );
    }
    if (!manifestFile.existsSync()) {
      return const DataBackupVerification(
        isValid: false,
        messages: ['缺少 backup.json'],
      );
    }

    DataBackupPoint point;
    try {
      final json = jsonDecode(await manifestFile.readAsString());
      point = DataBackupPoint.fromJson(
        Map<String, Object?>.from(json as Map),
        directoryPath: backupDirectory.path,
      );
    } on Object catch (error) {
      return DataBackupVerification(
        isValid: false,
        messages: ['backup.json 解析失败：$error'],
      );
    }

    for (final relativePath in const [
      DataPackageStore.packageJsonName,
      DataPackageStore.packageManifestName,
      DataPackageStore.databaseRelativePath,
    ]) {
      if (!File(p.join(backupDirectory.path, relativePath)).existsSync()) {
        messages.add('缺少 $relativePath');
      }
    }

    for (final entry in point.fileDigests.entries) {
      final file = File(p.join(backupDirectory.path, entry.key));
      if (!file.existsSync()) {
        messages.add('缺少 ${entry.key}');
        continue;
      }
      final digest = await _fileDigestHmac(file, databaseKey);
      if (digest != entry.value) {
        messages.add('${entry.key} 摘要不一致');
      }
    }

    final databaseFile = File(
      p.join(backupDirectory.path, DataPackageStore.databaseRelativePath),
    );
    if (databaseFile.existsSync()) {
      final integrityMessages = await _backupDatabaseIntegrityMessages(
        databaseFile,
        databaseKey,
      );
      if (integrityMessages.length == 1 &&
          integrityMessages.first.toLowerCase() == 'ok') {
        messages.add('数据库完整性通过');
      } else {
        messages.add('数据库完整性失败：${integrityMessages.join('；')}');
      }
    }

    final invalidMessages = [
      for (final message in messages)
        if (message != '数据库完整性通过') message,
    ];
    return DataBackupVerification(
      isValid: invalidMessages.isEmpty,
      messages: messages.isEmpty
          ? const ['备份文件完整']
          : List.unmodifiable(messages),
    );
  }

  Future<DataRestoreResult> restoreBackup({
    required Directory packageDirectory,
    required DataBackupPoint point,
    required List<int> databaseKey,
    required String expectedPackageId,
    required String expectedDataFamilyId,
  }) async {
    _requirePackageDirectory(packageDirectory);
    if (point.packageId != expectedPackageId ||
        point.dataFamilyId != expectedDataFamilyId) {
      throw const DataBackupException('所选备份不属于当前数据包，无法恢复');
    }

    final sourceDirectory = Directory(point.directoryPath);
    final verification = await verifyBackup(
      sourceDirectory,
      databaseKey: databaseKey,
    );
    if (!verification.isValid) {
      throw DataBackupException('备份校验失败：${verification.summary}');
    }

    final operationId = _idGenerator.newId();
    final stagingDirectory = Directory(
      p.join(packageDirectory.path, '.$operationId.restore-staging'),
    );
    final rollbackDirectory = Directory(
      p.join(packageDirectory.path, '.$operationId.restore-rollback'),
    );
    final pendingFile = File(
      p.join(packageDirectory.path, DataPackageStore.pendingCommitName),
    );
    const restoredEntries = [
      DataPackageStore.packageJsonName,
      DataPackageStore.packageManifestName,
      'database',
      'attachments',
    ];

    try {
      await stagingDirectory.create(recursive: true);
      await rollbackDirectory.create(recursive: true);
      await _copyRestoreEntries(sourceDirectory, stagingDirectory);
      await pendingFile.writeAsString(
        jsonEncode({
          'operation': 'data_restore',
          'operation_id': operationId,
          'backup_id': point.backupId,
          'started_at': DateTime.now().toUtc().toIso8601String(),
        }),
        flush: true,
      );

      for (final name in restoredEntries) {
        await _moveIfExists(
          p.join(packageDirectory.path, name),
          p.join(rollbackDirectory.path, name),
        );
      }
      for (final name in restoredEntries) {
        await _moveIfExists(
          p.join(stagingDirectory.path, name),
          p.join(packageDirectory.path, name),
        );
      }

      if (pendingFile.existsSync()) await pendingFile.delete();
      if (stagingDirectory.existsSync()) {
        await stagingDirectory.delete(recursive: true);
      }
      if (rollbackDirectory.existsSync()) {
        await rollbackDirectory.delete(recursive: true);
      }
      return DataRestoreResult(
        restoredPoint: point,
        completedAt: DateTime.now().toUtc(),
      );
    } on Object catch (error) {
      try {
        for (final name in restoredEntries) {
          final rollbackPath = p.join(rollbackDirectory.path, name);
          if (!File(rollbackPath).existsSync() &&
              !Directory(rollbackPath).existsSync()) {
            continue;
          }
          await _deleteIfExists(p.join(packageDirectory.path, name));
          await _moveIfExists(
            rollbackPath,
            p.join(packageDirectory.path, name),
          );
        }
        if (pendingFile.existsSync()) await pendingFile.delete();
        if (stagingDirectory.existsSync()) {
          await stagingDirectory.delete(recursive: true);
        }
        if (rollbackDirectory.existsSync()) {
          await rollbackDirectory.delete(recursive: true);
        }
      } on Object {
        // Keep the pending marker when rollback cannot be completed cleanly.
      }
      if (error is DataBackupException) rethrow;
      throw DataBackupException('恢复数据失败：$error');
    }
  }

  Future<void> _copyRestoreEntries(Directory source, Directory target) async {
    for (final name in const [
      DataPackageStore.packageJsonName,
      DataPackageStore.packageManifestName,
    ]) {
      final sourceFile = File(p.join(source.path, name));
      if (!sourceFile.existsSync()) {
        throw DataBackupException('备份缺少必要文件：$name');
      }
      await sourceFile.copy(p.join(target.path, name));
    }

    final sourceDatabase = Directory(p.join(source.path, 'database'));
    if (!sourceDatabase.existsSync()) {
      throw const DataBackupException('备份缺少必要目录：database');
    }
    await _copyDirectoryContents(
      sourceDatabase,
      Directory(p.join(target.path, 'database')),
    );
    await _copyDirectoryContents(
      Directory(p.join(source.path, 'attachments')),
      Directory(p.join(target.path, 'attachments')),
    );
  }

  Future<void> _moveIfExists(String sourcePath, String targetPath) async {
    final sourceFile = File(sourcePath);
    if (sourceFile.existsSync()) {
      await Directory(p.dirname(targetPath)).create(recursive: true);
      await sourceFile.rename(targetPath);
      return;
    }
    final sourceDirectory = Directory(sourcePath);
    if (sourceDirectory.existsSync()) {
      await Directory(p.dirname(targetPath)).create(recursive: true);
      await sourceDirectory.rename(targetPath);
    }
  }

  Future<void> _deleteIfExists(String targetPath) async {
    final file = File(targetPath);
    if (file.existsSync()) {
      await file.delete();
      return;
    }
    final directory = Directory(targetPath);
    if (directory.existsSync()) await directory.delete(recursive: true);
  }

  Future<void> _backupDatabase(
    WriteContext context,
    File destinationFile,
  ) async {
    if (destinationFile.existsSync()) {
      await destinationFile.delete();
    }

    final destination = await openWorkbenchDatabase(
      destinationFile,
      databaseKey: base64Encode(context.hmacKey),
    );
    try {
      await context.database.raw.backup(destination, nPage: -1).drain<void>();
    } finally {
      destination.close();
    }
  }

  Future<List<String>> _backupDatabaseIntegrityMessages(
    File databaseFile,
    List<int> databaseKey,
  ) async {
    final database = await openWorkbenchDatabase(
      databaseFile,
      databaseKey: base64Encode(databaseKey),
    );
    try {
      final rows = database.select('PRAGMA integrity_check;');
      return [for (final row in rows) row.values.first.toString()];
    } finally {
      database.close();
    }
  }

  Future<void> _createBackupLayout(Directory directory) async {
    await Directory(p.join(directory.path, 'database')).create(recursive: true);
    await Directory(p.join(directory.path, 'attachments')).create();
    await Directory(p.join(directory.path, 'backups')).create();
    await Directory(p.join(directory.path, 'sync')).create();
  }

  Future<void> _copyRequiredPackageFiles(
    Directory source,
    Directory target,
  ) async {
    for (final fileName in const [
      DataPackageStore.packageJsonName,
      DataPackageStore.packageManifestName,
    ]) {
      final sourceFile = File(p.join(source.path, fileName));
      if (!sourceFile.existsSync()) {
        throw DataBackupException('缺少必要文件：$fileName');
      }
      await sourceFile.copy(p.join(target.path, fileName));
    }
  }

  Future<void> _copyAttachments(Directory source, Directory target) async {
    final sourceDirectory = Directory(p.join(source.path, 'attachments'));
    if (!sourceDirectory.existsSync()) return;
    final targetDirectory = Directory(p.join(target.path, 'attachments'));
    await _copyDirectoryContents(sourceDirectory, targetDirectory);
  }

  Future<void> _copyDirectoryContents(
    Directory source,
    Directory target,
  ) async {
    await target.create(recursive: true);
    await for (final entity in source.list(followLinks: false)) {
      final relativePath = p.relative(entity.path, from: source.path);
      final targetPath = p.join(target.path, relativePath);
      if (entity is Directory) {
        await _copyDirectoryContents(entity, Directory(targetPath));
      } else if (entity is File) {
        await Directory(p.dirname(targetPath)).create(recursive: true);
        await entity.copy(targetPath);
      }
    }
  }

  Future<Map<String, String>> _collectFileDigests(
    Directory directory,
    List<int> hmacKey,
  ) async {
    final digests = <String, String>{};
    await for (final entity in directory.list(
      recursive: true,
      followLinks: false,
    )) {
      if (entity is! File) continue;
      final relativePath = p.posix.joinAll(
        p.split(p.relative(entity.path, from: directory.path)),
      );
      if (relativePath == backupManifestName) continue;
      digests[relativePath] = await _fileDigestHmac(entity, hmacKey);
    }
    return Map.unmodifiable(
      Map.fromEntries(
        digests.entries.toList()..sort((a, b) => a.key.compareTo(b.key)),
      ),
    );
  }

  Future<String> _fileDigestHmac(File file, List<int> hmacKey) async {
    final sink = _DigestSink();
    final input = Hmac(sha256, hmacKey).startChunkedConversion(sink);
    await for (final chunk in file.openRead()) {
      input.add(chunk);
    }
    input.close();
    return sink.digest?.toString() ?? '';
  }

  int _sumBackupFileSizes(Directory directory) {
    var total = 0;
    for (final entity in directory.listSync(
      recursive: true,
      followLinks: false,
    )) {
      if (entity is File) {
        total += entity.lengthSync();
      }
    }
    return total;
  }

  Future<Map<String, Object?>> _readJsonObject(File file, String label) async {
    if (!file.existsSync()) {
      throw DataBackupException('缺少必要文件：$label');
    }
    final json = jsonDecode(await file.readAsString());
    if (json is! Map<String, Object?>) {
      throw DataBackupException('$label 不是有效对象');
    }
    return json;
  }

  Future<void> _writeBackupManifest(
    Directory directory,
    DataBackupPoint point,
  ) {
    final file = File(p.join(directory.path, backupManifestName));
    return file.writeAsString(
      const JsonEncoder.withIndent('  ').convert(point.toJson()),
      flush: true,
    );
  }

  void _recordBackupLogs(
    WriteContext context, {
    required DataBackupPoint point,
    required DataBackupVerification verification,
    required DateTime now,
  }) {
    final database = context.database.raw;
    final timestamp = now.toIso8601String();
    final detail = {
      'backup_id': point.backupId,
      'backup_name': point.backupName,
      'directory_path': point.directoryPath,
      'total_size_bytes': point.totalSizeBytes,
      'database_size_bytes': point.databaseSizeBytes,
      'file_count': point.fileCount,
      'health_error_count': point.healthErrorCount,
      'health_warning_count': point.healthWarningCount,
      'verification_messages': verification.messages,
    };
    final digest = Hmac(
      sha256,
      context.hmacKey,
    ).convert(utf8.encode(jsonEncode(detail))).toString();

    database.execute('BEGIN IMMEDIATE;');
    try {
      database.execute(
        '''
        INSERT INTO export_logs (
          id, export_type, target_object_type, query_json, row_count,
          file_name, file_digest_hmac, created_by, created_at
        ) VALUES (?, 'backup', 'data_package', ?, 1, ?, ?, ?, ?);
        ''',
        [
          _idGenerator.newId(),
          jsonEncode(detail),
          p.basename(point.directoryPath),
          digest,
          context.userId,
          timestamp,
        ],
      );
      _traceRecorder.recordAudit(
        context: context,
        logType: 'security',
        objectType: 'backup',
        objectId: point.backupId,
        action: 'data_backup.create',
        detail: detail,
        now: now,
      );
      database.execute('COMMIT;');
    } catch (_) {
      database.execute('ROLLBACK;');
      rethrow;
    }
  }

  void _requirePackageDirectory(Directory directory) {
    if (!directory.existsSync()) {
      throw DataBackupException('数据包目录不存在：${directory.path}');
    }
  }

  DataBackupPoint _invalidPoint(Directory directory, String message) {
    return DataBackupPoint(
      backupId: p.basename(directory.path),
      backupName: p.basename(directory.path),
      packageId: '',
      dataFamilyId: '',
      sourceReplicaId: '',
      packageName: '',
      townName: '',
      createdAt: DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
      createdBy: '',
      directoryPath: directory.path,
      databaseSizeBytes: 0,
      totalSizeBytes: _sumBackupFileSizes(directory),
      fileCount: 0,
      healthErrorCount: 0,
      healthWarningCount: 0,
      status: DataBackupStatus.invalid,
      fileDigests: const {},
      verificationMessage: message,
    );
  }

  String _compactTimestamp(DateTime value) {
    String twoDigits(int number) => number.toString().padLeft(2, '0');
    return '${value.year}${twoDigits(value.month)}${twoDigits(value.day)}_'
        '${twoDigits(value.hour)}${twoDigits(value.minute)}${twoDigits(value.second)}';
  }

  String? _blankToNull(String? value) {
    final trimmed = value?.trim();
    if (trimmed == null || trimmed.isEmpty) return null;
    return trimmed;
  }
}

class _DigestSink implements Sink<Digest> {
  Digest? digest;

  @override
  void add(Digest data) {
    digest = data;
  }

  @override
  void close() {}
}
