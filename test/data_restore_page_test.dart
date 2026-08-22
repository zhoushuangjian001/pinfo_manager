import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:population_workbench/app/session/package_session.dart';
import 'package:population_workbench/application/common/write_context.dart';
import 'package:population_workbench/application/data_backup/data_backup_models.dart';
import 'package:population_workbench/application/data_backup/data_backup_service.dart';
import 'package:population_workbench/data/db/app_database.dart';
import 'package:population_workbench/data/package/data_package_store.dart';
import 'package:population_workbench/features/data_management/data_restore_page.dart';

void main() {
  testWidgets('restore page presents recovery points and impact preview', (
    tester,
  ) async {
    await _pumpRestorePage(tester, const Size(1200, 1000));

    expect(find.text('可用恢复点'), findsOneWidget);
    expect(find.text('月末归档'), findsNWidgets(2));
    expect(find.text('恢复影响'), findsOneWidget);
    expect(find.text('业务数据库'), findsOneWidget);
    expect(find.text('附件资料'), findsOneWidget);
    expect(find.text('当前数据保护'), findsOneWidget);
    expect(find.text('恢复到此时间点'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('restore-layout-2-columns')),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);

    final boundary = tester.renderObject<RenderRepaintBoundary>(
      find.byKey(const ValueKey('restore-screenshot-boundary')),
    );
    final image = await boundary.toImage(pixelRatio: 1);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    await File(
      '/tmp/population-workbench-data-restore.png',
    ).writeAsBytes(bytes!.buffer.asUint8List());
  });

  testWidgets('restore page reflows into one column in a narrow window', (
    tester,
  ) async {
    await _pumpRestorePage(tester, const Size(520, 1250));

    expect(
      find.byKey(const ValueKey('restore-layout-1-column')),
      findsOneWidget,
    );
    expect(find.text('恢复到此时间点'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

Future<void> _pumpRestorePage(WidgetTester tester, Size size) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        packageSessionControllerProvider.overrideWith(
          (ref) => _RestorePreviewSessionController(),
        ),
        currentWriteContextProvider.overrideWithValue(_PreviewWriteContext()),
        dataBackupListProvider.overrideWith((ref) async => [_backupPoint]),
      ],
      child: MaterialApp(
        theme: ThemeData(
          useMaterial3: true,
          colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF264D3B))
              .copyWith(
                primary: const Color(0xFF264D3B),
                secondary: const Color(0xFF2F6F9F),
                surface: const Color(0xFFF7F8F4),
                surfaceContainerLowest: Colors.white,
                surfaceContainerLow: const Color(0xFFFDFDF9),
                outlineVariant: const Color(0xFFD8DED5),
                error: const Color(0xFFA94438),
              ),
          visualDensity: VisualDensity.compact,
        ),
        home: const Scaffold(
          body: RepaintBoundary(
            key: ValueKey('restore-screenshot-boundary'),
            child: DataRestorePage(),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

class _RestorePreviewSessionController extends PackageSessionController {
  _RestorePreviewSessionController() : super(DataPackageStore()) {
    state = const PackageSessionState(
      packageId: 'package-1',
      packagePath: '/preview.populationpkg',
      dataFamilyId: 'family-1',
      replicaId: 'replica-1',
      packageName: '塘河镇人口库',
      townName: '塘河镇',
      userId: 'user-1',
      userDisplayName: '管理员',
      userType: 'admin',
    );
  }
}

class _PreviewWriteContext implements WriteContext {
  @override
  AppDatabase get database => throw UnsupportedError('Preview only');

  @override
  Uint8List get hmacKey => Uint8List(32);

  @override
  String get replicaId => 'replica-1';

  @override
  String get userId => 'user-1';
}

final _backupPoint = DataBackupPoint(
  backupId: 'backup-1',
  backupName: '月末归档',
  packageId: 'package-1',
  dataFamilyId: 'family-1',
  sourceReplicaId: 'replica-1',
  packageName: '塘河镇人口库',
  townName: '塘河镇',
  createdAt: DateTime.utc(2026, 7, 28, 8, 30),
  createdBy: '管理员',
  directoryPath: '/preview.populationpkg/backups/backup.populationbackup',
  databaseSizeBytes: 4 * 1024 * 1024,
  totalSizeBytes: 18 * 1024 * 1024,
  fileCount: 12,
  healthErrorCount: 0,
  healthWarningCount: 1,
  status: DataBackupStatus.verified,
  fileDigests: const {},
);
