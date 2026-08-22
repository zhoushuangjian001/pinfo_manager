import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:population_workbench/features/shared/page_layout/workbench_page_scaffold.dart';

void main() {
  testWidgets(
    'collection header keeps identity and actions aligned on desktop',
    (tester) async {
      await _pumpPage(tester, const Size(1200, 800));

      expect(find.text('人员管理'), findsOneWidget);
      expect(find.textContaining('当前结果'), findsOneWidget);
      expect(find.text('128 人'), findsOneWidget);
      expect(find.byIcon(Icons.people_outline_rounded), findsOneWidget);
      expect(find.byTooltip('刷新人员列表'), findsOneWidget);
      expect(find.text('新增人员'), findsOneWidget);

      final titleRect = tester.getRect(find.text('人员管理'));
      final actionRect = tester.getRect(find.text('新增人员'));
      expect(actionRect.center.dy, closeTo(titleRect.center.dy, 30));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('header stacks actions below identity on narrow surfaces', (
    tester,
  ) async {
    await _pumpPage(tester, const Size(520, 760));

    final descriptionRect = tester.getRect(find.text('按行政村和状态定位人员档案。'));
    final refreshRect = tester.getRect(find.byTooltip('刷新人员列表'));
    final createRect = tester.getRect(find.text('新增人员'));
    expect(refreshRect.top, greaterThan(descriptionRect.bottom));
    expect(createRect.right, lessThanOrEqualTo(504));
    expect(tester.takeException(), isNull);
  });

  testWidgets('workflow header exposes a semantic back action', (tester) async {
    var wentBack = false;
    await tester.pumpWidget(
      MaterialApp(
        theme: _theme(),
        home: Scaffold(
          body: WorkbenchPageScaffold(
            title: '数据恢复',
            description: '从已校验的备份点恢复数据。',
            type: WorkbenchPageType.workflow,
            parentLabel: '数据管理',
            onBack: () => wentBack = true,
            backTooltip: '返回数据管理',
            children: const [Text('恢复点列表')],
          ),
        ),
      ),
    );

    await tester.tap(find.byTooltip('返回数据管理'));
    expect(wentBack, isTrue);
    expect(find.text('数据管理'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

Future<void> _pumpPage(WidgetTester tester, Size size) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  await tester.pumpWidget(
    MaterialApp(
      theme: _theme(),
      home: Scaffold(
        body: WorkbenchPageScaffold(
          title: '人员管理',
          description: '按行政村和状态定位人员档案。',
          icon: Icons.people_outline_rounded,
          metadata: const [WorkbenchPageMeta(label: '当前结果', value: '128 人')],
          secondaryActions: const [
            WorkbenchPageAction.icon(
              icon: Icons.refresh_rounded,
              tooltip: '刷新人员列表',
              onPressed: null,
            ),
          ],
          primaryAction: const WorkbenchPageAction.primary(
            icon: Icons.person_add_alt_1_rounded,
            label: '新增人员',
            onPressed: null,
          ),
          children: [Container(height: 240, color: Colors.white)],
        ),
      ),
    ),
  );
  await tester.pump();
}

ThemeData _theme() {
  const green = Color(0xFF264D3B);
  return ThemeData(
    useMaterial3: true,
    colorScheme: ColorScheme.fromSeed(seedColor: green).copyWith(
      primary: green,
      secondary: const Color(0xFF2F6F9F),
      surface: const Color(0xFFF7F8F4),
      surfaceContainerLowest: Colors.white,
      outlineVariant: const Color(0xFFD8DED5),
    ),
    scaffoldBackgroundColor: const Color(0xFFF7F8F4),
  );
}
