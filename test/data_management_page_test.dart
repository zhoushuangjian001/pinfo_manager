import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:population_workbench/features/data_management/data_management_page.dart';

void main() {
  testWidgets('data management page shows only grouped function entries', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: DataManagementPage())),
    );

    expect(find.text('日常维护'), findsOneWidget);
    expect(find.text('恢复与迁移'), findsOneWidget);
    expect(find.text('记录与配置'), findsOneWidget);
    expect(find.text('数据体检'), findsOneWidget);
    expect(find.text('数据备份'), findsOneWidget);
    expect(find.text('双 U盘同步'), findsOneWidget);
    expect(find.text('数据恢复'), findsOneWidget);
    expect(find.text('数据迁移'), findsOneWidget);
    expect(find.text('审计日志'), findsOneWidget);
    expect(find.text('系统设置'), findsOneWidget);
    expect(find.text('体检摘要'), findsNothing);
    expect(find.text('备份记录'), findsNothing);
    expect(
      find.byKey(const ValueKey('data-function-grid-3-columns')),
      findsNWidgets(3),
    );

    final health = tester.getRect(
      find.byKey(const ValueKey('data-function-/app/data/health')),
    );
    final backup = tester.getRect(
      find.byKey(const ValueKey('data-function-/app/data/backup')),
    );
    final sync = tester.getRect(
      find.byKey(const ValueKey('data-function-/app/data/sync')),
    );
    expect(health.top, backup.top);
    expect(backup.top, sync.top);
    expect(health.height, backup.height);
    expect(backup.height, sync.height);
    expect(health.width, closeTo(backup.width, 0.1));
    expect(backup.width, closeTo(sync.width, 0.1));
    expect(tester.takeException(), isNull);
  });

  testWidgets('function entries use one consistent column on narrow screens', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(500, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: DataManagementPage())),
    );

    expect(
      find.byKey(const ValueKey('data-function-grid-1-columns')),
      findsNWidgets(3),
    );
    expect(tester.takeException(), isNull);
  });
}
