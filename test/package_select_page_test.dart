import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:population_workbench/app/session/package_session.dart';
import 'package:population_workbench/application/package/package_discovery_service.dart';
import 'package:population_workbench/data/package/data_package_store.dart';
import 'package:population_workbench/data/package/package_manifest.dart';
import 'package:population_workbench/features/package/package_select_page.dart';

void main() {
  testWidgets('renders the empty automatic discovery state', (tester) async {
    tester.view.physicalSize = const Size(600, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      _testApp(
        PackageDiscoveryResult(
          scannedVolumes: const [],
          packages: const [],
          scannedAt: DateTime(2026),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('乡镇人口信息管理平台'), findsOneWidget);
    expect(find.text('可用数据包'), findsOneWidget);
    expect(find.text('选择数据包目录'), findsOneWidget);
    expect(find.text('未发现可用数据包'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('renders an automatically discovered package', (tester) async {
    tester.view.physicalSize = const Size(1200, 760);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final packageDirectory = Directory('/Volumes/政务数据盘/塘河.populationpkg');
    final volume = PackageVolume(
      label: '政务数据盘',
      root: Directory('/Volumes/政务数据盘'),
    );
    final metadata = DataPackageMetadata(
      packageDirectory: packageDirectory,
      manifest: DataPackageManifest(
        packageId: 'package-id',
        dataFamilyId: 'family-id',
        localReplicaId: 'replica-123456',
        packageName: '塘河镇人口库',
        townName: '塘河镇',
        schemaVersion: 12,
        databaseRelativePath: 'database/main.db',
        createdAt: DateTime(2026),
        keySlots: const [],
      ),
      integrityStatus: DataPackageIntegrityStatus.valid,
      isLocked: false,
      hasPendingCommit: false,
    );

    await tester.pumpWidget(
      _testApp(
        PackageDiscoveryResult(
          scannedVolumes: [volume],
          packages: [DiscoveredDataPackage(volume: volume, metadata: metadata)],
          scannedAt: DateTime(2026),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('塘河镇人口库'), findsOneWidget);
    expect(find.text('可打开'), findsOneWidget);
    expect(find.textContaining('schema 12'), findsOneWidget);
    expect(find.textContaining('政务数据盘'), findsOneWidget);
    expect(find.text('打开'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

Widget _testApp(PackageDiscoveryResult result) {
  return ProviderScope(
    overrides: [packageDiscoveryProvider.overrideWith((ref) async => result)],
    child: MaterialApp(
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF264D3B))
            .copyWith(
              primary: const Color(0xFF264D3B),
              surface: const Color(0xFFF7F8F4),
              outlineVariant: const Color(0xFFD8DED5),
              error: const Color(0xFFA94438),
            ),
        filledButtonTheme: FilledButtonThemeData(
          style: FilledButton.styleFrom(
            backgroundColor: const Color(0xFF264D3B),
            foregroundColor: Colors.white,
          ),
        ),
      ),
      home: const PackageSelectPage(),
    ),
  );
}
