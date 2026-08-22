import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:population_workbench/application/people/person_models.dart';
import 'package:population_workbench/application/query/query_models.dart';
import 'package:population_workbench/application/reports/report_models.dart';
import 'package:population_workbench/application/reports/report_service.dart';
import 'package:population_workbench/features/reports/reports_page.dart';
import 'package:population_workbench/features/reports/report_templates_page.dart';

void main() {
  testWidgets('report center uses a two-column business workspace on desktop', (
    tester,
  ) async {
    await _pumpReportPage(tester, size: const Size(1400, 1100));

    expect(find.byKey(const ValueKey('report-center-wide')), findsOneWidget);
    expect(find.text('生成条件'), findsOneWidget);
    expect(find.text('结果预览'), findsOneWidget);
    expect(find.text('匹配人员'), findsOneWidget);
    expect(find.text('最近导出记录'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('report center reflows panels and metrics in a narrow window', (
    tester,
  ) async {
    await _pumpReportPage(tester, size: const Size(560, 1100));

    expect(find.byKey(const ValueKey('report-center-narrow')), findsOneWidget);
    expect(find.text('生成条件'), findsOneWidget);
    expect(find.text('结果预览'), findsOneWidget);
    expect(find.text('年度信息未录'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('report center customizes columns for preview and export', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    var selectedColumns = [..._template.definition.columns];
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          reportPreviewProvider.overrideWith((ref, request) async => _preview),
        ],
        child: MaterialApp(
          theme: _reportTestTheme(),
          home: Scaffold(
            body: StatefulBuilder(
              builder: (context, setState) => SingleChildScrollView(
                padding: const EdgeInsets.all(24),
                child: ReportCenterContent(
                  snapshot: _snapshot,
                  villages: const AsyncValue.data([]),
                  year: 2026,
                  templateId: _template.id,
                  villageId: null,
                  selectedColumns: selectedColumns,
                  isExporting: false,
                  resultText: null,
                  errorText: null,
                  onYearChanged: (_) {},
                  onTemplateChanged: (_) {},
                  onVillageChanged: (_) {},
                  onColumnsChanged: (value) => setState(() {
                    selectedColumns = value;
                  }),
                  onExport: (_) {},
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('配置字段'));
    await tester.pumpAndSettle();
    expect(find.text('配置导出字段'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('available-column-name')));
    await tester.pump();
    await tester.tap(find.text('应用'));
    await tester.pumpAndSettle();

    expect(selectedColumns, isNot(contains(ReportColumnCatalog.name)));
    expect(find.text('前 8 条样本 · 3 个导出字段'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('template management keeps status and actions aligned', (
    tester,
  ) async {
    await _pumpTemplateManagement(tester, size: const Size(1200, 900));

    expect(
      find.byKey(const ValueKey('report-template-management-content')),
      findsOneWidget,
    );
    expect(find.text('模板概览'), findsOneWidget);
    expect(find.text('启用'), findsOneWidget);
    expect(find.byTooltip('编辑为新版本'), findsNWidgets(3));
    expect(tester.takeException(), isNull);
  });

  testWidgets('template management overview reflows on narrow surfaces', (
    tester,
  ) async {
    await _pumpTemplateManagement(tester, size: const Size(560, 900));

    expect(find.text('启用模板'), findsOneWidget);
    expect(find.text('停用模板'), findsOneWidget);
    expect(find.text('历史版本'), findsAtLeastNWidgets(1));
    expect(find.text('恢复内置模板'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

Future<void> _pumpReportPage(WidgetTester tester, {required Size size}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        reportPreviewProvider.overrideWith((ref, request) async => _preview),
      ],
      child: MaterialApp(
        theme: _reportTestTheme(),
        home: Scaffold(
          body: ListView(
            padding: const EdgeInsets.all(24),
            children: [
              ReportCenterContent(
                snapshot: _snapshot,
                villages: const AsyncValue.data([
                  VillageOption(id: 'village-1', townId: 'town-1', name: '东河村'),
                  VillageOption(id: 'village-2', townId: 'town-1', name: '新安村'),
                ]),
                year: 2026,
                templateId: _template.id,
                villageId: null,
                isExporting: false,
                resultText: null,
                errorText: null,
                onYearChanged: (_) {},
                onTemplateChanged: (_) {},
                onVillageChanged: (_) {},
                onExport: (_) {},
              ),
            ],
          ),
        ),
      ),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 100));
  await tester.pump();
}

Future<void> _pumpTemplateManagement(
  WidgetTester tester, {
  required Size size,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  await tester.pumpWidget(
    MaterialApp(
      theme: _reportTestTheme(),
      home: Scaffold(
        body: ListView(
          padding: const EdgeInsets.all(24),
          children: [
            ReportTemplateManagementContent(
              templates: _templates,
              isRunning: false,
              resultText: null,
              errorText: null,
              onRestoreDefaults: () {},
              onEdit: (_) {},
              onToggleActive: (_, _) {},
              onDelete: (_) {},
            ),
          ],
        ),
      ),
    ),
  );
  await tester.pump();
}

ThemeData _reportTestTheme() {
  const green = Color(0xFF264D3B);
  const blue = Color(0xFF2F6F9F);
  return ThemeData(
    useMaterial3: true,
    colorScheme: ColorScheme.fromSeed(seedColor: green).copyWith(
      primary: green,
      secondary: blue,
      surface: const Color(0xFFF7F8F4),
      surfaceContainerLowest: Colors.white,
      surfaceContainerLow: const Color(0xFFFDFDF9),
      surfaceContainer: const Color(0xFFF0F3EC),
      surfaceContainerHighest: const Color(0xFFE8EEE5),
      outlineVariant: const Color(0xFFD8DED5),
      error: const Color(0xFFA94438),
    ),
    scaffoldBackgroundColor: const Color(0xFFF7F8F4),
    inputDecorationTheme: const InputDecorationTheme(
      filled: true,
      fillColor: Colors.white,
      border: OutlineInputBorder(),
    ),
  );
}

final _template = ReportTemplate(
  id: 'template-1',
  name: '医保未缴核查表',
  templateType: ReportTemplateType.insurance,
  templateVersion: 2,
  definition: const ReportTemplateDefinition(
    description: '筛出当前年度医保未缴人员，供村级逐户核查。',
    criteriaJson: {'medical_status': 'unpaid', 'household_filter': 'any'},
    columns: [
      ReportColumnCatalog.name,
      ReportColumnCatalog.villageName,
      ReportColumnCatalog.medicalStatus,
      ReportColumnCatalog.issues,
    ],
  ),
  status: ReportTemplateStatus.active,
  createdBy: '管理员',
  createdAt: DateTime.utc(2026, 7, 20, 8),
  updatedAt: DateTime.utc(2026, 7, 27, 9, 30),
);

final _preview = ReportPreview(
  template: _template,
  criteria: const AdvancedQueryCriteria(year: 2026, medicalStatus: 'unpaid'),
  rows: const [
    AdvancedQueryPersonRow(
      personId: 'person-1',
      name: '刘建国',
      gender: '男',
      populationStatus: 'normal',
      villageId: 'village-1',
      villageName: '东河村',
      householdNo: 'DH-0018',
      medicalRecordId: 'medical-1',
      medicalStatus: 'unpaid',
      socialSecurityRecordId: 'social-1',
      socialSecurityStatus: 'active',
      matchedIssueCodes: {QueryIssueOptions.missingIdCard},
    ),
    AdvancedQueryPersonRow(
      personId: 'person-2',
      name: '陈桂花',
      gender: '女',
      populationStatus: 'normal',
      villageId: 'village-2',
      villageName: '新安村',
      householdNo: 'XA-0021',
      medicalStatus: 'not_recorded',
      socialSecurityStatus: 'not_recorded',
      matchedIssueCodes: {},
    ),
  ],
);

final _snapshot = ReportCenterSnapshot(
  templates: [_template],
  recentExports: [
    ReportExportLog(
      id: 'export-1',
      exportType: 'report_csv',
      targetObjectType: 'person',
      rowCount: 26,
      fileName: '医保未缴核查表_2026_全镇.csv',
      fileDigestHmac: '4b1764513550d7c6a7c4ee2039718a0c',
      templateId: _template.id,
      templateName: _template.name,
      templateVersion: _template.templateVersion,
      createdBy: '管理员',
      createdAt: DateTime.utc(2026, 7, 28, 8, 45),
    ),
  ],
);

final _templates = [
  _template,
  ReportTemplate(
    id: 'template-2',
    name: '特殊群体帮扶台账',
    templateType: ReportTemplateType.personRoster,
    templateVersion: 1,
    definition: const ReportTemplateDefinition(
      description: '重点对象村级帮扶台账。',
      criteriaJson: {'special_group_only': true},
      columns: [
        ReportColumnCatalog.name,
        ReportColumnCatalog.villageName,
        ReportColumnCatalog.specialGroups,
      ],
    ),
    status: ReportTemplateStatus.inactive,
    createdBy: '管理员',
    createdAt: DateTime.utc(2026, 7, 18, 8),
    updatedAt: DateTime.utc(2026, 7, 26, 11),
  ),
  ReportTemplate(
    id: 'template-3',
    name: '医保未缴核查表',
    templateType: ReportTemplateType.insurance,
    templateVersion: 1,
    definition: const ReportTemplateDefinition(
      description: '上一版医保未缴核查口径。',
      criteriaJson: {'medical_status': 'unpaid'},
      columns: [ReportColumnCatalog.name, ReportColumnCatalog.medicalStatus],
    ),
    status: ReportTemplateStatus.superseded,
    createdBy: '管理员',
    createdAt: DateTime.utc(2026, 7, 10, 8),
    updatedAt: DateTime.utc(2026, 7, 20, 8),
  ),
];
