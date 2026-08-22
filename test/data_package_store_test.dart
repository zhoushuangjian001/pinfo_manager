import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:population_workbench/core/security/password_crypto.dart';
import 'package:population_workbench/data/package/data_package_store.dart';

void main() {
  test('creates, inspects, authenticates, and closes a data package', () async {
    final directory = await Directory.systemTemp.createTemp(
      'population_package_test_',
    );
    addTearDown(() {
      if (directory.existsSync()) {
        directory.deleteSync(recursive: true);
      }
    });

    final store = DataPackageStore(
      passwordCrypto: PasswordCrypto(iterations: 1000),
    );
    final created = await store.createPackage(
      CreateDataPackageRequest(
        parentDirectory: directory,
        packageName: '塘河镇人口库',
        townName: '塘河镇',
        adminUsername: 'admin',
        adminDisplayName: '管理员',
        adminPassword: 'password123',
      ),
    );

    expect(created.manifest.packageName, '塘河镇人口库');
    expect(created.manifest.townName, '塘河镇');
    expect(
      File(
        '${created.packageDirectory.path}/${DataPackageStore.packageJsonName}',
      ).existsSync(),
      isTrue,
    );
    expect(created.integrityStatus, DataPackageIntegrityStatus.valid);
    expect(created.isLocked, isFalse);

    final inspected = await store.inspectPackage(created.packageDirectory);
    expect(inspected.manifest.localReplicaId, created.manifest.localReplicaId);

    await expectLater(
      store.authenticate(
        metadata: inspected,
        username: 'admin',
        password: 'wrong-password',
      ),
      throwsA(isA<DataPackageAuthenticationException>()),
    );

    final authenticated = await store.authenticate(
      metadata: inspected,
      username: 'admin',
      password: 'password123',
    );
    expect(authenticated.user.displayName, '管理员');
    expect(
      File(
        '${created.packageDirectory.path}/${DataPackageStore.lockFileName}',
      ).existsSync(),
      isTrue,
    );
    final lockedInspection = await store.inspectPackage(
      created.packageDirectory,
    );
    expect(lockedInspection.isLocked, isTrue);
    expect(lockedInspection.lockReason, contains('数据包存在异常锁'));
    expect(lockedInspection.lockReason, contains('锁定账号：admin'));
    expect(lockedInspection.lockReason, isNot(contains('{')));

    final villageCount =
        authenticated.database.raw
                .select('SELECT COUNT(*) AS count FROM villages;')
                .first['count']
            as int;
    expect(villageCount, 4);

    store.closeAuthenticatedPackage(authenticated);
    expect(
      File(
        '${created.packageDirectory.path}/${DataPackageStore.lockFileName}',
      ).existsSync(),
      isFalse,
    );
  });

  test('resolves package when selecting parent or child directory', () async {
    final directory = await Directory.systemTemp.createTemp(
      'population_package_resolution_test_',
    );
    addTearDown(() {
      if (directory.existsSync()) {
        directory.deleteSync(recursive: true);
      }
    });

    final store = DataPackageStore(
      passwordCrypto: PasswordCrypto(iterations: 1000),
    );
    final created = await store.createPackage(
      CreateDataPackageRequest(
        parentDirectory: directory,
        packageName: '塘河镇人口库',
        townName: '塘河镇',
        adminUsername: 'admin',
        adminDisplayName: '管理员',
        adminPassword: 'password123',
      ),
    );

    final fromParent = await store.inspectPackage(directory);
    expect(
      p.normalize(fromParent.packageDirectory.path),
      p.normalize(created.packageDirectory.path),
    );

    final fromChild = await store.inspectPackage(
      Directory(p.join(created.packageDirectory.path, 'database')),
    );
    expect(
      p.normalize(fromChild.packageDirectory.path),
      p.normalize(created.packageDirectory.path),
    );
  });

  test('does not guess when a directory contains multiple packages', () async {
    final directory = await Directory.systemTemp.createTemp(
      'population_package_multi_test_',
    );
    addTearDown(() {
      if (directory.existsSync()) {
        directory.deleteSync(recursive: true);
      }
    });

    final store = DataPackageStore(
      passwordCrypto: PasswordCrypto(iterations: 1000),
    );
    for (final name in ['塘河镇人口库', '河西镇人口库']) {
      await store.createPackage(
        CreateDataPackageRequest(
          parentDirectory: directory,
          packageName: name,
          townName: name.substring(0, 3),
          adminUsername: 'admin',
          adminDisplayName: '管理员',
          adminPassword: 'password123',
        ),
      );
    }

    await expectLater(
      store.inspectPackage(directory),
      throwsA(
        isA<DataPackageException>().having(
          (error) => error.message,
          'message',
          contains('多个 .populationpkg'),
        ),
      ),
    );
  });
}
