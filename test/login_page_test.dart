import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:population_workbench/app/session/package_session.dart';
import 'package:population_workbench/data/package/data_package_store.dart';
import 'package:population_workbench/features/auth/login_page.dart';

void main() {
  testWidgets('renders package identity and login form on desktop', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 760);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(_testApp());
    await tester.pumpAndSettle();

    expect(find.text('乡镇人口信息管理平台'), findsOneWidget);
    expect(find.text('登录数据包'), findsOneWidget);
    expect(find.text('当前数据包'), findsOneWidget);
    expect(find.byIcon(Icons.storage_rounded), findsOneWidget);
    expect(find.text('塘河镇人口库'), findsOneWidget);
    expect(find.text('塘河镇'), findsOneWidget);
    expect(find.text('replica-'), findsOneWidget);
    expect(find.text('2026年度塘河镇人口档案正式数据包.populationpkg'), findsOneWidget);
    expect(find.text('数据包可安全登录'), findsOneWidget);
    expect(find.byTooltip('显示密码'), findsOneWidget);
    expect(
      tester.getTopLeft(find.text('数据包可安全登录')).dx,
      greaterThan(tester.getTopLeft(find.text('登录数据包')).dx),
    );
    expect(
      tester.getSize(find.byKey(const ValueKey('password-visibility-button'))),
      const Size(32, 32),
    );
    final passwordFieldRect = tester.getRect(
      find.byKey(const ValueKey('login-password-field')),
    );
    final visibilityButtonRect = tester.getRect(
      find.byKey(const ValueKey('password-visibility-button')),
    );
    expect(
      passwordFieldRect.right - visibilityButtonRect.right,
      lessThanOrEqualTo(12),
    );
    expect(
      tester
          .widget<Text>(
            find.byKey(const ValueKey('package-media-location-value')),
          )
          .maxLines,
      2,
    );
    expect(
      tester
          .widget<Container>(find.byKey(const ValueKey('login-workspace')))
          .foregroundDecoration,
      isA<BoxDecoration>(),
    );
    expect(
      tester.widget<Icon>(find.byIcon(Icons.visibility_outlined)).size,
      18,
    );
    expect(
      tester.getTopLeft(find.text('当前数据包')).dx,
      lessThan(tester.getTopLeft(find.text('登录数据包')).dx),
    );
    expect(
      tester.getTopLeft(find.text('所属乡镇')).dx,
      tester.getTopLeft(find.text('副本标识')).dx,
    );
    expect(tester.takeException(), isNull);

    await tester.tap(find.byTooltip('显示密码'));
    await tester.pump();
    expect(find.byTooltip('隐藏密码'), findsOneWidget);
  });

  testWidgets('stacks package identity above the form in a narrow window', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(600, 760);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(_testApp());
    await tester.pumpAndSettle();

    expect(
      tester.getTopLeft(find.text('当前数据包')).dy,
      lessThan(tester.getTopLeft(find.text('登录数据包')).dy),
    );
    expect(find.text('更换数据包'), findsOneWidget);
    expect(find.byKey(const ValueKey('login-username-field')), findsOneWidget);
    expect(find.byKey(const ValueKey('login-password-field')), findsOneWidget);
    expect(
      tester.getTopLeft(find.text('所属乡镇')).dy,
      tester.getTopLeft(find.text('副本标识')).dy,
    );
    expect(tester.takeException(), isNull);
  });
}

Widget _testApp() {
  return ProviderScope(
    overrides: [
      packageSessionControllerProvider.overrideWith(
        (ref) => _TestPackageSessionController(),
      ),
    ],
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
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: Colors.white,
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
        ),
        filledButtonTheme: FilledButtonThemeData(
          style: FilledButton.styleFrom(
            backgroundColor: const Color(0xFF264D3B),
            foregroundColor: Colors.white,
          ),
        ),
      ),
      home: const LoginPage(),
    ),
  );
}

class _TestPackageSessionController extends PackageSessionController {
  _TestPackageSessionController() : super(DataPackageStore()) {
    state = const PackageSessionState(
      packageId: 'package-id',
      packagePath: '/Volumes/政务数据盘/2026年度塘河镇人口档案正式数据包.populationpkg',
      replicaId: 'replica-123456',
      packageName: '塘河镇人口库',
      townName: '塘河镇',
      integrityStatus: PackageIntegrityStatus.valid,
    );
  }
}
