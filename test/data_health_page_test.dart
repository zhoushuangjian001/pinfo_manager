import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:population_workbench/application/data_health/data_health_models.dart';
import 'package:population_workbench/application/data_health/data_health_service.dart';
import 'package:population_workbench/features/data_management/data_health_page.dart';

void main() {
  testWidgets('data health page uses a balanced two-column desktop layout', (
    tester,
  ) async {
    await _pumpHealthPage(tester, size: const Size(1200, 1000));

    expect(find.byTooltip('返回数据管理'), findsOneWidget);
    expect(find.text('重新体检'), findsOneWidget);
    expect(find.text('存在阻断问题'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('health-category-columns-2')),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('data health page reflows content in a narrow window', (
    tester,
  ) async {
    await _pumpHealthPage(tester, size: const Size(520, 1000));

    expect(find.byTooltip('返回数据管理'), findsOneWidget);
    expect(find.text('重新体检'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('health-category-columns-1')),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });
}

Future<void> _pumpHealthPage(WidgetTester tester, {required Size size}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        dataHealthReportProvider.overrideWith((ref) async => _report),
      ],
      child: MaterialApp(
        theme: ThemeData(useMaterial3: true),
        home: const Scaffold(body: DataHealthPage()),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

final _report = DataHealthReport(
  generatedAt: DateTime.utc(2026, 7, 28, 8, 30),
  packagePath: '/Volumes/PopulationData/塘河镇人口库',
  results: const [
    DataHealthCheckResult(
      code: 'package_required_files',
      category: '数据包文件',
      title: '必要文件结构',
      severity: DataHealthSeverity.pass,
      count: 0,
      message: '数据包的必要文件均存在。',
    ),
    DataHealthCheckResult(
      code: 'package_pending_commit',
      category: '数据包文件',
      title: '未完成提交标记',
      severity: DataHealthSeverity.error,
      count: 1,
      message: '发现一条未闭合的提交标记，需要先完成修复。',
      actionHint: '进入修复页面清除异常标记',
      actionRoute: '/package/repair',
    ),
    DataHealthCheckResult(
      code: 'database_integrity_check',
      category: '数据库结构',
      title: 'SQLite 完整性',
      severity: DataHealthSeverity.pass,
      count: 0,
      message: '数据库完整性检查通过。',
    ),
    DataHealthCheckResult(
      code: 'database_foreign_keys',
      category: '数据库结构',
      title: '外键一致性',
      severity: DataHealthSeverity.warning,
      count: 2,
      message: '发现两条需要人工确认的关联记录。',
      actionHint: '核对关联记录后重新体检',
    ),
    DataHealthCheckResult(
      code: 'person_profile',
      category: '人员数据',
      title: '人员信息完整度',
      severity: DataHealthSeverity.info,
      count: 3,
      message: '部分非必填资料尚未录入。',
    ),
    DataHealthCheckResult(
      code: 'annual_record_quality',
      category: '年度记录',
      title: '年度记录质量',
      severity: DataHealthSeverity.pass,
      count: 0,
      message: '年度记录状态有效。',
    ),
  ],
);
