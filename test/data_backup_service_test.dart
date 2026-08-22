import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:population_workbench/application/common/write_context.dart';
import 'package:population_workbench/application/data_backup/data_backup_models.dart';
import 'package:population_workbench/application/data_backup/data_backup_service.dart';
import 'package:population_workbench/core/security/password_crypto.dart';
import 'package:population_workbench/data/package/data_package_store.dart';

void main() {
  test('creates verified backup and records trace logs', () async {
    final fixture = await _createFixture('population_backup_create_test_');
    addTearDown(fixture.dispose);

    final service = DataBackupService();
    final result = await service.createBackup(
      fixture.context,
      packageDirectory: fixture.authenticated.metadata.packageDirectory,
      backupName: '首次备份',
    );

    expect(result.point.backupName, '首次备份');
    expect(result.point.status, DataBackupStatus.verified);
    expect(result.verification.isValid, isTrue);
    expect(Directory(result.point.directoryPath).existsSync(), isTrue);
    expect(
      File(p.join(result.point.directoryPath, 'backup.json')).existsSync(),
      isTrue,
    );
    expect(
      File(
        p.join(
          result.point.directoryPath,
          DataPackageStore.databaseRelativePath,
        ),
      ).existsSync(),
      isTrue,
    );

    final inspected = await fixture.store.inspectPackage(
      Directory(result.point.directoryPath),
    );
    expect(inspected.integrityStatus, DataPackageIntegrityStatus.valid);
    expect(inspected.manifest.packageId, fixture.metadata.manifest.packageId);

    final backups = await service.listBackups(
      fixture.authenticated.metadata.packageDirectory,
    );
    expect(backups, hasLength(1));
    expect(backups.single.backupId, result.point.backupId);
    expect(backups.single.isVerified, isTrue);

    final verification = await service.verifyBackup(
      Directory(result.point.directoryPath),
      databaseKey: fixture.context.hmacKey,
    );
    expect(verification.isValid, isTrue);

    final exportCount =
        fixture.authenticated.database.raw.select('''
                  SELECT COUNT(*) AS count
                  FROM export_logs
                  WHERE export_type = 'backup';
                  ''').single['count']
            as int;
    expect(exportCount, 1);

    final auditCount =
        fixture.authenticated.database.raw
                .select(
                  '''
                  SELECT COUNT(*) AS count
                  FROM audit_logs
                  WHERE action = 'data_backup.create'
                    AND object_id = ?;
                  ''',
                  [result.point.backupId],
                )
                .single['count']
            as int;
    expect(auditCount, 1);
  });

  test('blocks backup when pending commit marker exists', () async {
    final fixture = await _createFixture('population_backup_pending_test_');
    addTearDown(fixture.dispose);

    File(
      p.join(
        fixture.authenticated.metadata.packageDirectory.path,
        DataPackageStore.pendingCommitName,
      ),
    ).writeAsStringSync('test');

    final service = DataBackupService();
    await expectLater(
      service.createBackup(
        fixture.context,
        packageDirectory: fixture.authenticated.metadata.packageDirectory,
      ),
      throwsA(
        isA<DataBackupException>().having(
          (error) => error.message,
          'message',
          contains('数据体检存在'),
        ),
      ),
    );

    final backups = await service.listBackups(
      fixture.authenticated.metadata.packageDirectory,
    );
    expect(backups, isEmpty);
  });

  test('blocks backup when required package files are missing', () async {
    final fixture = await _createFixture('population_backup_missing_test_');
    addTearDown(fixture.dispose);

    File(
      p.join(
        fixture.authenticated.metadata.packageDirectory.path,
        DataPackageStore.packageManifestName,
      ),
    ).deleteSync();

    final service = DataBackupService();
    await expectLater(
      service.createBackup(
        fixture.context,
        packageDirectory: fixture.authenticated.metadata.packageDirectory,
      ),
      throwsA(isA<DataBackupException>()),
    );

    final backups = await service.listBackups(
      fixture.authenticated.metadata.packageDirectory,
    );
    expect(backups, isEmpty);
  });

  test(
    'restores database and attachments to the selected backup point',
    () async {
      final fixture = await _createFixture('population_backup_restore_test_');
      addTearDown(fixture.dispose);

      final service = DataBackupService();
      final backup = await service.createBackup(
        fixture.context,
        packageDirectory: fixture.authenticated.metadata.packageDirectory,
        backupName: '恢复基线',
      );
      final packageDirectory = fixture.authenticated.metadata.packageDirectory;
      final lateAttachment = File(
        p.join(packageDirectory.path, 'attachments', 'late-change.txt'),
      )..writeAsStringSync('created after backup');
      fixture.authenticated.database.raw.execute(
        'CREATE TABLE restore_probe (id TEXT PRIMARY KEY);',
      );
      fixture.closeAuthenticatedPackage();

      final result = await service.restoreBackup(
        packageDirectory: packageDirectory,
        point: backup.point,
        databaseKey: fixture.context.hmacKey,
        expectedPackageId: fixture.metadata.manifest.packageId,
        expectedDataFamilyId: fixture.metadata.manifest.dataFamilyId,
      );

      expect(result.restoredPoint.backupId, backup.point.backupId);
      expect(lateAttachment.existsSync(), isFalse);
      expect(
        File(
          p.join(packageDirectory.path, DataPackageStore.pendingCommitName),
        ).existsSync(),
        isFalse,
      );

      final restoredMetadata = await fixture.store.inspectPackage(
        packageDirectory,
      );
      final restored = await fixture.store.authenticate(
        metadata: restoredMetadata,
        username: 'admin',
        password: 'password123',
      );
      expect(
        restored.database.raw
            .select(
              "SELECT COUNT(*) AS count FROM sqlite_master WHERE name = 'restore_probe';",
            )
            .single['count'],
        0,
      );
      fixture.store.closeAuthenticatedPackage(restored);
    },
  );
}

Future<_BackupFixture> _createFixture(String prefix) async {
  final directory = await Directory.systemTemp.createTemp(prefix);
  final store = DataPackageStore(
    passwordCrypto: PasswordCrypto(iterations: 1000),
  );
  final metadata = await store.createPackage(
    CreateDataPackageRequest(
      parentDirectory: directory,
      packageName: '塘河镇人口库',
      townName: '塘河镇',
      adminUsername: 'admin',
      adminDisplayName: '管理员',
      adminPassword: 'password123',
    ),
  );
  final authenticated = await store.authenticate(
    metadata: metadata,
    username: 'admin',
    password: 'password123',
  );
  final context = WriteContext(
    database: authenticated.database,
    replicaId: authenticated.metadata.manifest.localReplicaId,
    userId: authenticated.user.id,
    hmacKey: authenticated.databaseKey,
  );
  return _BackupFixture(
    directory: directory,
    store: store,
    metadata: metadata,
    authenticated: authenticated,
    context: context,
  );
}

class _BackupFixture {
  _BackupFixture({
    required this.directory,
    required this.store,
    required this.metadata,
    required this.authenticated,
    required this.context,
  });

  final Directory directory;
  final DataPackageStore store;
  final DataPackageMetadata metadata;
  final AuthenticatedDataPackage authenticated;
  final WriteContext context;
  bool _authenticatedClosed = false;

  void closeAuthenticatedPackage() {
    if (_authenticatedClosed) return;
    store.closeAuthenticatedPackage(authenticated);
    _authenticatedClosed = true;
  }

  Future<void> dispose() async {
    closeAuthenticatedPackage();
    if (directory.existsSync()) {
      directory.deleteSync(recursive: true);
    }
  }
}
