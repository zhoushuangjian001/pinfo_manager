import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:population_workbench/app/session/package_session.dart';
import 'package:population_workbench/application/settings/account_management_service.dart';
import 'package:population_workbench/application/settings/settings_models.dart';
import 'package:population_workbench/application/settings/settings_service.dart';
import 'package:population_workbench/data/package/data_package_store.dart';
import 'package:population_workbench/features/settings/account_management_page.dart';
import 'package:population_workbench/features/settings/settings_page.dart';

void main() {
  testWidgets('administrator can inspect accounts and open the create dialog', (
    tester,
  ) async {
    await _setViewport(tester, const Size(1400, 1000));
    await tester.pumpWidget(_accountPage(userType: 'admin'));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('account-management-table')), findsOne);
    final ledgerPanel = tester.widget<Container>(
      find.byKey(const ValueKey('account-ledger-panel')),
    );
    final ledgerOutline = ledgerPanel.foregroundDecoration! as BoxDecoration;
    final ledgerBorder = ledgerOutline.border! as Border;
    expect(ledgerPanel.clipBehavior, Clip.antiAlias);
    expect(ledgerBorder.top.style, BorderStyle.solid);
    expect(ledgerBorder.right.color, ledgerBorder.top.color);
    expect(ledgerBorder.bottom.color, ledgerBorder.top.color);
    expect(ledgerBorder.left.color, ledgerBorder.top.color);
    final accountTable = tester.widget<Table>(
      find.byKey(const ValueKey('account-management-table')),
    );
    final adminRowDecoration =
        accountTable.children[1].decoration! as BoxDecoration;
    final userRowDecoration =
        accountTable.children[2].decoration! as BoxDecoration;
    expect(adminRowDecoration.color, userRowDecoration.color);
    expect(
      tester
          .getSize(
            find.byKey(const ValueKey('account-table-row-anchor-admin-1')),
          )
          .height,
      52,
    );
    expect(find.text('admin'), findsOne);
    expect(find.text('village_reader'), findsOne);
    expect(find.text('系统管理员'), findsNothing);
    expect(find.text('村级查询员'), findsNothing);
    expect(find.text('东桥村'), findsNothing);
    expect(find.text('临时账号'), findsNothing);
    expect(find.textContaining('2026-07-20'), findsNWidgets(2));
    for (final heading in const [
      '账号',
      '角色',
      '状态',
      '有效期',
      '权限范围',
      '最近更新',
      '操作',
    ]) {
      expect(find.byKey(ValueKey('account-table-heading-$heading')), findsOne);
    }
    expect(
      find.byKey(const ValueKey('account-table-heading-类型')),
      findsNothing,
    );
    expect(
      find.byKey(const ValueKey('account-table-heading-村范围')),
      findsNothing,
    );
    expect(find.byKey(const ValueKey('account-permission-admin-1')), findsOne);
    expect(find.byKey(const ValueKey('account-permission-user-1')), findsOne);
    expect(
      tester.widget(find.byKey(const ValueKey('account-permission-admin-1'))),
      isA<Tooltip>(),
    );
    expect(
      tester.widget(find.byKey(const ValueKey('account-permission-user-1'))),
      isA<Tooltip>(),
    );
    expect(
      find.byKey(const ValueKey('account-permission-admin-1-全部权限')),
      findsOne,
    );
    expect(
      find.byKey(const ValueKey('account-permission-user-1-查看')),
      findsOne,
    );
    expect(
      find.byKey(const ValueKey('account-permission-user-1-查询')),
      findsOne,
    );
    final readerPermissionTooltip = tester.widget<Tooltip>(
      find.byKey(const ValueKey('account-permission-user-1')),
    );
    expect(readerPermissionTooltip.message, contains('不能新增、修改、删除'));
    expect(find.text('有权限'), findsNothing);

    final backSize = tester.getSize(
      find.byKey(const ValueKey('account-management-back')),
    );
    final refreshSize = tester.getSize(
      find.byKey(const ValueKey('account-management-refresh')),
    );
    final createSize = tester.getSize(
      find.byKey(const ValueKey('account-management-create')),
    );
    expect(backSize.height, 40);
    expect(refreshSize.height, backSize.height);
    expect(createSize.height, backSize.height);

    expect(find.byKey(const ValueKey('protected-admin-account')), findsOne);
    expect(
      find.byKey(const ValueKey('account-status-switch-admin-1')),
      findsNothing,
    );
    expect(find.byKey(const ValueKey('edit-account-admin-1')), findsNothing);
    expect(find.byKey(const ValueKey('delete-account-admin-1')), findsNothing);

    expect(
      find.byKey(const ValueKey('account-status-switch-user-1')),
      findsNothing,
    );
    expect(find.byKey(const ValueKey('account-status-admin-1')), findsOne);
    expect(find.byKey(const ValueKey('account-status-user-1')), findsOne);
    expect(
      tester.widget(find.byKey(const ValueKey('account-status-admin-1'))),
      isA<Text>(),
    );
    expect(
      tester.widget(find.byKey(const ValueKey('account-status-user-1'))),
      isA<Text>(),
    );
    expect(find.byKey(const ValueKey('edit-account-user-1')), findsOne);
    expect(find.byKey(const ValueKey('delete-account-user-1')), findsOne);

    await tester.tap(find.byKey(const ValueKey('account-management-create')));
    await tester.pumpAndSettle();
    expect(find.text('新增账号'), findsWidgets);
    expect(find.byKey(const ValueKey('account-editor-dialog')), findsOne);
    expect(find.byKey(const ValueKey('account-editor-header')), findsOne);
    expect(
      find.byKey(const ValueKey('account-editor-identity-pane')),
      findsOne,
    );
    expect(find.byKey(const ValueKey('account-editor-policy-pane')), findsOne);
    expect(find.byKey(const ValueKey('account-editor-username')), findsOne);
    expect(
      find.byKey(const ValueKey('account-editor-display-name')),
      findsNothing,
    );
    expect(find.byKey(const ValueKey('account-editor-password')), findsOne);
    final createPasswordField = tester.widget<TextField>(
      find.byKey(const ValueKey('account-editor-password')),
    );
    expect(createPasswordField.obscureText, isTrue);
    final identityRect = tester.getRect(
      find.byKey(const ValueKey('account-editor-identity-pane')),
    );
    final policyRect = tester.getRect(
      find.byKey(const ValueKey('account-editor-policy-pane')),
    );
    expect(identityRect.bottom, lessThanOrEqualTo(policyRect.top));
    expect(identityRect.left, closeTo(policyRect.left, 1));
    expect(identityRect.right, closeTo(policyRect.right, 1));
    expect(
      find.byKey(const ValueKey('account-editor-section-divider')),
      findsNothing,
    );
    expect(find.byKey(const ValueKey('account-editor-status-field')), findsOne);
    for (final key in const [
      'account-editor-section-icon-登录身份',
      'account-editor-section-icon-访问策略',
      'account-editor-subheading-icon-有效期',
      'account-editor-subheading-icon-行政村权限',
    ]) {
      expect(tester.getSize(find.byKey(ValueKey(key))), const Size.square(28));
    }
    final identitySurface = tester.widget<ColoredBox>(
      find.descendant(
        of: find.byKey(const ValueKey('account-editor-identity-pane')),
        matching: find.byType(ColoredBox),
      ),
    );
    final policySurface = tester.widget<ColoredBox>(
      find
          .descendant(
            of: find.byKey(const ValueKey('account-editor-policy-pane')),
            matching: find.byType(ColoredBox),
          )
          .first,
    );
    expect(identitySurface.color, policySurface.color);

    final usernameField = tester.widget<TextField>(
      find.byKey(const ValueKey('account-editor-username')),
    );
    final roleField = tester.widget<DropdownButtonFormField<String>>(
      find.byKey(const ValueKey('account-editor-role')),
    );
    expect(usernameField.decoration!.fillColor, roleField.decoration.fillColor);
    expect(roleField.decoration.prefixIcon, isNull);
    await tester.tap(find.byKey(const ValueKey('account-editor-role')));
    await tester.pumpAndSettle();
    expect(find.text('只读账号'), findsWidgets);
    await tester.tap(find.text('只读账号').last);
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('account-editor-role-access-guide')),
      findsOneWidget,
    );
    for (final code in const ['reader', 'editor', 'reporter']) {
      expect(
        find.byKey(ValueKey('account-editor-role-permission-$code')),
        findsOneWidget,
      );
      final permissionText = tester.widget<Text>(
        find.byKey(ValueKey('account-editor-role-permission-$code')),
      );
      expect(permissionText.maxLines, isNull);
      expect(permissionText.overflow, isNull);
    }
    expect(
      find.text('查看看板、人员、家庭、年度信息和基础查询；不能新增、修改、删除、执行批量操作或导出数据。'),
      findsOneWidget,
    );
    expect(
      find.text(
        '包含只读权限；可新增和修改授权范围内的人员、家庭、年度记录，并可上传附件；不能删除数据、执行批量操作、导出数据、迁移或恢复数据包。',
      ),
      findsOneWidget,
    );
    expect(
      find.text('包含只读和查询权限；可生成、预览和导出授权范围内的报表；不能新增、修改或删除业务数据，也不能管理报表模板。'),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('account-editor-role-admin-boundary')),
      findsOneWidget,
    );
    final usernameRect = tester.getRect(
      find.byKey(const ValueKey('account-editor-username')),
    );
    final passwordRect = tester.getRect(
      find.byKey(const ValueKey('account-editor-password')),
    );
    final statusRect = tester.getRect(
      find.byKey(const ValueKey('account-editor-active')),
    );
    final policyHeadingIconRect = tester.getRect(
      find.byKey(const ValueKey('account-editor-section-icon-访问策略')),
    );
    expect(policyHeadingIconRect.top - statusRect.bottom, closeTo(24, 1));
    final statusDecorator = tester.widget<InputDecorator>(
      find.byKey(const ValueKey('account-editor-active')),
    );
    expect(statusDecorator.decoration.prefixIcon, isNull);
    expect(statusDecorator.child, isA<Text>());
    expect(find.byIcon(Icons.power_settings_new_rounded), findsNothing);
    expect(usernameRect.top, closeTo(passwordRect.top, 1));
    expect(usernameRect.width, closeTo(passwordRect.width, 1));
    expect(passwordRect.bottom, lessThan(statusRect.top));
    final roleRect = tester.getRect(
      find.byKey(const ValueKey('account-editor-role')),
    );
    final validityHeadingRect = tester.getRect(
      find.byKey(const ValueKey('account-editor-validity-heading')),
    );
    final validFromRect = tester.getRect(
      find.byKey(const ValueKey('account-editor-valid-from')),
    );
    final validToRect = tester.getRect(
      find.byKey(const ValueKey('account-editor-valid-to')),
    );
    for (final key in const [
      'account-editor-valid-from',
      'account-editor-valid-to',
    ]) {
      final dateDecorator = tester.widget<InputDecorator>(
        find.descendant(
          of: find.byKey(ValueKey(key)),
          matching: find.byType(InputDecorator),
        ),
      );
      expect(dateDecorator.decoration.prefixIcon, isNull);
    }
    expect(roleRect.bottom, lessThan(validityHeadingRect.top));
    expect(validityHeadingRect.bottom, lessThan(validFromRect.top));
    expect(validFromRect.top, closeTo(validToRect.top, 1));
    expect(validFromRect.width, closeTo(validToRect.width, 1));
    for (final rect in [
      usernameRect,
      passwordRect,
      statusRect,
      roleRect,
      validFromRect,
      validToRect,
    ]) {
      expect(rect.height, closeTo(40, 1));
    }
    for (final key in const [
      'account-editor-active',
      'account-editor-role',
      'account-editor-valid-from',
      'account-editor-valid-to',
    ]) {
      final paintedOutline = find
          .descendant(
            of: find.byKey(ValueKey(key)),
            matching: find.byType(CustomPaint),
          )
          .last;
      expect(tester.getSize(paintedOutline).height, closeTo(40, 1));
    }
    final enabledBorder = usernameField.decoration!.enabledBorder!;
    expect(enabledBorder, isA<OutlineInputBorder>());
    expect(
      (enabledBorder as OutlineInputBorder).borderSide.style,
      BorderStyle.solid,
    );
    expect(enabledBorder.borderSide.width, 1);
    final dialog = tester.widget<Dialog>(
      find.byKey(const ValueKey('account-editor-dialog')),
    );
    final dialogShape = dialog.shape! as RoundedRectangleBorder;
    expect(dialogShape.side.style, BorderStyle.solid);
    final statusControl = tester.widget<InputDecorator>(
      find.byKey(const ValueKey('account-editor-active')),
    );
    expect(
      statusControl.decoration.fillColor,
      usernameField.decoration!.fillColor,
    );
    expect(
      tester.getSize(find.byKey(const ValueKey('account-editor-active'))).width,
      closeTo(roleRect.width, 1),
    );
    expect(
      find.byKey(const ValueKey('account-editor-active-switch')),
      findsOne,
    );
    final firstVillageRow = [
      tester.getRect(find.byKey(const ValueKey('account-editor-village-all'))),
      for (final id in const ['village-1', 'village-2', 'village-3'])
        tester.getRect(find.byKey(ValueKey('account-editor-village-$id'))),
    ];
    for (final optionRect in firstVillageRow.skip(1)) {
      expect(optionRect.top, closeTo(firstVillageRow.first.top, 1));
      expect(optionRect.width, closeTo(firstVillageRow.first.width, 1));
    }
    final wrappedVillageRect = tester.getRect(
      find.byKey(const ValueKey('account-editor-village-village-4')),
    );
    expect(wrappedVillageRect.top, greaterThan(firstVillageRow.first.bottom));
    expect(
      tester
          .getSize(find.byKey(const ValueKey('account-editor-cancel')))
          .height,
      40,
    );
    expect(
      tester
          .getSize(find.byKey(const ValueKey('account-editor-submit')))
          .height,
      40,
    );
    expect(
      tester.widget(find.byKey(const ValueKey('account-editor-cancel'))),
      isA<OutlinedButton>(),
    );
    expect(find.byKey(const ValueKey('account-editor-footer')), findsOne);
    expect(
      tester.getSize(find.byKey(const ValueKey('account-editor-close'))).height,
      36,
    );

    await tester.tap(find.byKey(const ValueKey('account-editor-submit')));
    await tester.pump();
    expect(find.text('请输入账号'), findsOne);
    expect(find.byKey(const ValueKey('account-editor-error')), findsOne);
    expect(tester.takeException(), isNull);
  });

  testWidgets('account editor stacks fields cleanly in a narrow window', (
    tester,
  ) async {
    await _setViewport(tester, const Size(430, 800));
    await tester.pumpWidget(_accountPage(userType: 'admin'));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('account-management-create')));
    await tester.pumpAndSettle();

    final dialogRect = tester.getRect(
      find.byKey(const ValueKey('account-editor-surface')),
    );
    final usernameRect = tester.getRect(
      find.byKey(const ValueKey('account-editor-username')),
    );
    final passwordRect = tester.getRect(
      find.byKey(const ValueKey('account-editor-password')),
    );
    final identityRect = tester.getRect(
      find.byKey(const ValueKey('account-editor-identity-pane')),
    );
    final policyRect = tester.getRect(
      find.byKey(const ValueKey('account-editor-policy-pane')),
    );
    expect(dialogRect.width, lessThanOrEqualTo(390));
    expect(usernameRect.bottom, lessThan(passwordRect.top));
    expect(identityRect.bottom, lessThanOrEqualTo(policyRect.top));
    expect(find.byKey(const ValueKey('account-editor-village-all')), findsOne);
    expect(find.byKey(const ValueKey('account-editor-close')), findsOne);

    await tester.tap(find.byKey(const ValueKey('account-editor-submit')));
    await tester.pump();

    final errorRect = tester.getRect(
      find.byKey(const ValueKey('account-editor-error')),
    );
    final footerRect = tester.getRect(
      find.byKey(const ValueKey('account-editor-footer')),
    );
    expect(errorRect.top, greaterThanOrEqualTo(dialogRect.top));
    expect(errorRect.bottom, lessThanOrEqualTo(footerRect.top));
    expect(footerRect.bottom, lessThanOrEqualTo(dialogRect.bottom));
    expect(find.text('请输入账号'), findsOne);
    expect(tester.takeException(), isNull);
  });

  testWidgets('account editor reveals new password text while editing', (
    tester,
  ) async {
    await _setViewport(tester, const Size(1400, 1000));
    await tester.pumpWidget(_accountPage(userType: 'admin'));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('edit-account-user-1')));
    await tester.pumpAndSettle();

    final editPasswordField = tester.widget<TextField>(
      find.byKey(const ValueKey('account-editor-password')),
    );
    expect(editPasswordField.obscureText, isFalse);
    expect(find.byTooltip('隐藏密码'), findsOne);
    expect(tester.takeException(), isNull);
  });

  testWidgets('account editor preserves an unavailable legacy role', (
    tester,
  ) async {
    await _setViewport(tester, const Size(1400, 1000));
    final legacySnapshot = AccountManagementSnapshot(
      accounts: [
        ManagedAccount(
          id: 'legacy-user',
          username: 'legacy_user',
          displayName: '历史账号',
          accountType: 'temporary',
          status: 'active',
          roleIds: const ['builtin-role-temporary'],
          roleNames: const ['临时账号'],
          allowedVillageIds: const {},
          validFrom: null,
          validTo: null,
          createdAt: DateTime.utc(2026, 1, 1),
          updatedAt: DateTime.utc(2026, 7, 20),
          objectVersion: 1,
        ),
      ],
      roles: [
        ..._snapshot.roles,
        const AccountRoleOption(
          id: 'role-reader',
          code: 'reader',
          name: '重复只读角色',
        ),
      ],
      villages: _snapshot.villages,
    );
    await tester.pumpWidget(
      _accountPage(userType: 'admin', snapshot: legacySnapshot),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('edit-account-legacy-user')));
    await tester.pumpAndSettle();

    final roleField = tester.widget<DropdownButtonFormField<String>>(
      find.byKey(const ValueKey('account-editor-role')),
    );
    final roleDropdown = tester.widget<DropdownButton<String>>(
      find.descendant(
        of: find.byKey(const ValueKey('account-editor-role')),
        matching: find.byWidgetPredicate(
          (widget) => widget is DropdownButton<String>,
        ),
      ),
    );
    expect(roleField.initialValue, 'builtin-role-temporary');
    expect(
      roleDropdown.items
          ?.where((item) => item.value == 'builtin-role-temporary')
          .length,
      1,
    );
    expect(
      roleDropdown.items?.where((item) => item.value == 'role-reader').length,
      1,
    );
    expect(find.text('临时账号（不可分配）'), findsOne);
    expect(tester.takeException(), isNull);
  });

  testWidgets('account list switches to compact records in a narrow window', (
    tester,
  ) async {
    await _setViewport(tester, const Size(720, 900));
    await tester.pumpWidget(_accountPage(userType: 'admin'));
    await tester.pumpAndSettle();

    expect(
      find.byKey(const ValueKey('account-management-table')),
      findsNothing,
    );
    expect(
      find.byKey(const ValueKey('compact-managed-account-admin-1')),
      findsOne,
    );
    expect(
      find.byKey(const ValueKey('compact-managed-account-user-1')),
      findsOne,
    );
    final adminSurface = tester.widget<ColoredBox>(
      find.byKey(const ValueKey('compact-managed-account-surface-admin-1')),
    );
    final userSurface = tester.widget<ColoredBox>(
      find.byKey(const ValueKey('compact-managed-account-surface-user-1')),
    );
    expect(adminSurface.color, userSurface.color);
    expect(
      tester
          .getSize(find.byKey(const ValueKey('compact-managed-account-user-1')))
          .height,
      lessThan(190),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('non-administrator cannot inspect or operate the account page', (
    tester,
  ) async {
    await _setViewport(tester, const Size(1000, 800));
    await tester.pumpWidget(_accountPage(userType: 'temporary'));
    await tester.pumpAndSettle();

    expect(find.text('仅管理员可以查看和操作账号管理页面。'), findsOne);
    expect(
      find.byKey(const ValueKey('account-management-create')),
      findsNothing,
    );
    expect(find.text('village_reader'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('settings exposes account management only to administrators', (
    tester,
  ) async {
    await _setViewport(tester, const Size(1200, 1100));

    await tester.pumpWidget(_settingsPage(userType: 'admin'));
    await tester.pumpAndSettle();
    expect(find.text('账号管理'), findsOne);

    await tester.pumpWidget(_settingsPage(userType: 'temporary'));
    await tester.pumpAndSettle();
    expect(find.text('账号管理'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}

Widget _accountPage({
  required String userType,
  AccountManagementSnapshot? snapshot,
}) {
  return ProviderScope(
    key: ValueKey('account-page-$userType'),
    overrides: [
      packageSessionControllerProvider.overrideWith(
        (ref) => _TestSessionController(_session(userType)),
      ),
      accountManagementProvider.overrideWith(
        (ref) async => snapshot ?? _snapshot,
      ),
    ],
    child: MaterialApp(
      theme: ThemeData(visualDensity: VisualDensity.compact),
      home: const Scaffold(body: AccountManagementPage()),
    ),
  );
}

Widget _settingsPage({required String userType}) {
  return ProviderScope(
    key: ValueKey('settings-page-$userType'),
    overrides: [
      packageSessionControllerProvider.overrideWith(
        (ref) => _TestSessionController(_session(userType)),
      ),
      settingsOverviewProvider.overrideWith(
        (ref) async => SettingsOverview.empty(),
      ),
    ],
    child: const MaterialApp(home: Scaffold(body: SettingsPage())),
  );
}

PackageSessionState _session(String userType) {
  return PackageSessionState(
    packageId: 'package-1',
    packagePath: '/tmp/package-1',
    userId: 'actor-1',
    userType: userType,
  );
}

Future<void> _setViewport(WidgetTester tester, Size size) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

class _TestSessionController extends PackageSessionController {
  _TestSessionController(PackageSessionState initial)
    : super(DataPackageStore()) {
    state = initial;
  }
}

final _snapshot = AccountManagementSnapshot(
  accounts: [
    ManagedAccount(
      id: 'admin-1',
      username: 'admin',
      displayName: '系统管理员',
      accountType: 'admin',
      status: 'active',
      roleIds: const ['role-admin'],
      roleNames: const ['管理员'],
      allowedVillageIds: const {},
      validFrom: null,
      validTo: null,
      createdAt: DateTime.utc(2026, 1, 1),
      updatedAt: DateTime.utc(2026, 7, 20, 8, 30),
      objectVersion: 1,
    ),
    ManagedAccount(
      id: 'user-1',
      username: 'village_reader',
      displayName: '村级查询员',
      accountType: 'temporary',
      status: 'active',
      roleIds: const ['role-reader'],
      roleNames: const ['查询员'],
      allowedVillageIds: const {'village-1'},
      validFrom: DateTime.utc(2026, 7, 1),
      validTo: DateTime.utc(2026, 12, 31, 23, 59, 59),
      createdAt: DateTime.utc(2026, 7, 1),
      updatedAt: DateTime.utc(2026, 7, 20, 8, 30),
      objectVersion: 2,
    ),
  ],
  roles: const [
    AccountRoleOption(id: 'role-admin', code: 'admin', name: '管理员'),
    AccountRoleOption(id: 'role-reader', code: 'reader', name: '只读账号'),
    AccountRoleOption(id: 'role-editor', code: 'editor', name: '录入账号'),
    AccountRoleOption(id: 'role-reporter', code: 'reporter', name: '报表账号'),
  ],
  villages: const [
    AccountVillageOption(id: 'village-1', name: '东桥村', isActive: true),
    AccountVillageOption(id: 'village-2', name: '北湾村', isActive: true),
    AccountVillageOption(id: 'village-3', name: '南岭村', isActive: true),
    AccountVillageOption(id: 'village-4', name: '西河村', isActive: true),
  ],
);
