import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:population_workbench/app/app.dart';
import 'package:population_workbench/app/session/package_session.dart';
import 'package:population_workbench/core/security/password_crypto.dart';
import 'package:population_workbench/data/package/data_package_store.dart';

void main() {
  testWidgets('renders town dashboard after successful login', (tester) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    late final Directory directory;
    late final DataPackageStore store;
    late final DataPackageMetadata created;

    await tester.runAsync(() async {
      directory = await Directory.systemTemp.createTemp(
        'population_login_flow_test_',
      );
      store = DataPackageStore(
        passwordCrypto: PasswordCrypto(iterations: 1000),
      );
      created = await store.createPackage(
        CreateDataPackageRequest(
          parentDirectory: directory,
          packageName: '塘河镇人口库',
          townName: '塘河镇',
          adminUsername: 'admin',
          adminDisplayName: '管理员',
          adminPassword: 'password123',
        ),
      );
    });
    addTearDown(() {
      if (directory.existsSync()) {
        directory.deleteSync(recursive: true);
      }
    });

    final container = ProviderContainer(
      overrides: [dataPackageStoreProvider.overrideWithValue(store)],
    );
    addTearDown(() {
      container.read(packageSessionControllerProvider.notifier).closePackage();
      container.dispose();
    });

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const PopulationWorkbenchApp(),
      ),
    );
    await tester.pump();

    final session = container.read(packageSessionControllerProvider.notifier);
    final loginResult = await tester.runAsync(() async {
      final canLogin = await session.selectPackageDirectory(
        created.packageDirectory.path,
      );
      if (!canLogin) return false;
      return session.login(username: 'admin', password: 'password123');
    });
    expect(loginResult, isTrue);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('乡镇总览看板'), findsOneWidget);
    expect(find.text('乡镇摘要'), findsOneWidget);
    expect(find.text('年龄模块'), findsOneWidget);
    expect(find.text('人口画像'), findsOneWidget);
    expect(find.text('村级工作排行'), findsOneWidget);
    expect(find.text('看板'), findsOneWidget);
    final agePanelRect = tester.getRect(
      find.byKey(const ValueKey('town_dashboard_age_panel')),
    );
    final issuePanelRect = tester.getRect(
      find.byKey(const ValueKey('town_dashboard_issue_panel')),
    );
    expect(issuePanelRect.top, greaterThan(agePanelRect.bottom));
    expect(issuePanelRect.left, agePanelRect.left);
    expect(issuePanelRect.width, agePanelRect.width);
    expect(
      find.textContaining(RegExp(r'\d{4}年\d{2}月\d{2}日 \d{2}:\d{2}:\d{2}')),
      findsOneWidget,
    );
    expect(find.textContaining('星期'), findsOneWidget);
    expect(find.text('关闭数据包'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.tap(find.text('关闭数据包'));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('可用数据包'), findsOneWidget);
    expect(
      container.read(packageSessionControllerProvider).hasPackage,
      isFalse,
    );
  });

  testWidgets('creates a person from the UI and renders detail page', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    late final Directory directory;
    late final DataPackageStore store;
    late final DataPackageMetadata created;

    await tester.runAsync(() async {
      directory = await Directory.systemTemp.createTemp(
        'population_person_ui_test_',
      );
      store = DataPackageStore(
        passwordCrypto: PasswordCrypto(iterations: 1000),
      );
      created = await store.createPackage(
        CreateDataPackageRequest(
          parentDirectory: directory,
          packageName: '塘河镇人口库',
          townName: '塘河镇',
          adminUsername: 'admin',
          adminDisplayName: '管理员',
          adminPassword: 'password123',
        ),
      );
    });
    addTearDown(() {
      if (directory.existsSync()) {
        directory.deleteSync(recursive: true);
      }
    });

    final container = ProviderContainer(
      overrides: [dataPackageStoreProvider.overrideWithValue(store)],
    );
    addTearDown(() {
      container.read(packageSessionControllerProvider.notifier).closePackage();
      container.dispose();
    });

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const PopulationWorkbenchApp(),
      ),
    );
    await tester.pump();

    final session = container.read(packageSessionControllerProvider.notifier);
    final loginResult = await tester.runAsync(() async {
      final canLogin = await session.selectPackageDirectory(
        created.packageDirectory.path,
      );
      if (!canLogin) return false;
      return session.login(username: 'admin', password: 'password123');
    });
    expect(loginResult, isTrue);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(tester.takeException(), isNull);

    await tester.tap(find.text('人员'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(tester.takeException(), isNull);
    await tester.tap(find.text('新增人员'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(tester.takeException(), isNull);

    expect(find.text('新增人员'), findsWidgets);
    await tester.enterText(find.byType(TextField).first, '张三');
    await tester.scrollUntilVisible(
      find.text('保存档案'),
      240,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.pump();
    expect(tester.takeException(), isNull);
    await tester.tap(find.text('保存档案'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(tester.takeException(), isNull);
    expect(find.text('个人档案'), findsOneWidget);
    expect(find.text('张三'), findsOneWidget);
  });
}
