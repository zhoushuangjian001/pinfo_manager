import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:population_workbench/application/package/package_discovery_service.dart';
import 'package:population_workbench/core/security/password_crypto.dart';
import 'package:population_workbench/data/package/data_package_store.dart';

void main() {
  test(
    'discovers packages on mounted volumes and ignores malformed folders',
    () async {
      final directory = await Directory.systemTemp.createTemp(
        'population_discovery_test_',
      );
      addTearDown(() {
        if (directory.existsSync()) directory.deleteSync(recursive: true);
      });

      final volume = Directory(p.join(directory.path, '政务数据盘'));
      final nestedFolder = Directory(p.join(volume.path, '人口数据'));
      await nestedFolder.create(recursive: true);
      final malformedFolder = Directory(
        p.join(volume.path, '损坏.populationpkg'),
      );
      await malformedFolder.create();
      await File(
        p.join(malformedFolder.path, DataPackageStore.packageJsonName),
      ).writeAsString('{not-json');

      final store = DataPackageStore(
        passwordCrypto: PasswordCrypto(iterations: 1000),
      );
      final created = await store.createPackage(
        CreateDataPackageRequest(
          parentDirectory: nestedFolder,
          packageName: '塘河镇人口库',
          townName: '塘河镇',
          adminUsername: 'admin',
          adminDisplayName: '管理员',
          adminPassword: 'password123',
        ),
      );
      final service = PackageDiscoveryService(
        store,
        volumeLoader: () async => [PackageVolume(label: '政务数据盘', root: volume)],
      );

      final result = await service.scan();

      expect(result.scannedVolumes, hasLength(1));
      expect(result.packages, hasLength(1));
      expect(result.packages.single.volume.label, '政务数据盘');
      expect(
        p.normalize(result.packages.single.metadata.packageDirectory.path),
        p.normalize(created.packageDirectory.path),
      );
    },
  );
}
