import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:population_workbench/application/reports/report_models.dart';
import 'package:population_workbench/features/reports/report_ui.dart';

void main() {
  testWidgets('report metrics use four columns on a wide surface', (
    tester,
  ) async {
    await _pumpMetricStrip(tester, size: const Size(900, 220));

    final first = tester.getRect(find.text('4 个').first);
    final second = tester.getRect(find.text('人口名册'));
    final third = tester.getRect(find.text('2026 · 全镇'));
    final fourth = tester.getRect(find.text('12 次'));

    expect(first.top, second.top);
    expect(second.top, third.top);
    expect(third.top, fourth.top);
    expect(first.left, lessThan(second.left));
    expect(second.left, lessThan(third.left));
    expect(third.left, lessThan(fourth.left));
    expect(tester.takeException(), isNull);
  });

  testWidgets('report metrics stack safely on a narrow surface', (
    tester,
  ) async {
    await _pumpMetricStrip(tester, size: const Size(320, 420));

    final first = tester.getRect(find.text('4 个').first);
    final second = tester.getRect(find.text('人口名册'));
    final third = tester.getRect(find.text('2026 · 全镇'));
    final fourth = tester.getRect(find.text('12 次'));

    expect(first.top, lessThan(second.top));
    expect(second.top, lessThan(third.top));
    expect(third.top, lessThan(fourth.top));
    expect(tester.takeException(), isNull);
  });

  testWidgets('report status and notices share the report visual language', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(
          useMaterial3: true,
          colorScheme: ColorScheme.fromSeed(
            seedColor: const Color(0xFF264D3B),
          ).copyWith(secondary: const Color(0xFF2F6F9F)),
        ),
        home: const Scaffold(
          body: Padding(
            padding: EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ReportTemplateStatusTag(status: ReportTemplateStatus.active),
                SizedBox(height: 12),
                ReportInlineNotice(
                  icon: Icons.check_circle_outline_rounded,
                  text: '模板已保存为新版本。',
                  tone: ReportNoticeTone.success,
                ),
                SizedBox(height: 12),
                ReportInlineNotice(
                  icon: Icons.error_outline_rounded,
                  text: '预览失败',
                  tone: ReportNoticeTone.error,
                ),
              ],
            ),
          ),
        ),
      ),
    );

    expect(find.text('启用'), findsOneWidget);
    expect(find.text('模板已保存为新版本。'), findsOneWidget);
    expect(find.text('预览失败'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

Future<void> _pumpMetricStrip(WidgetTester tester, {required Size size}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  await tester.pumpWidget(
    MaterialApp(
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF264D3B),
        ).copyWith(secondary: const Color(0xFF2F6F9F)),
      ),
      home: const Scaffold(
        body: Padding(
          padding: EdgeInsets.all(16),
          child: Align(
            alignment: Alignment.topCenter,
            child: ReportMetricStrip(
              metrics: [
                ReportMetric(
                  label: '可用模板',
                  value: '4 个',
                  icon: Icons.article_outlined,
                ),
                ReportMetric(
                  label: '当前类型',
                  value: '人口名册',
                  icon: Icons.category_outlined,
                  tone: ReportTagTone.info,
                ),
                ReportMetric(
                  label: '统计范围',
                  value: '2026 · 全镇',
                  icon: Icons.location_on_outlined,
                ),
                ReportMetric(
                  label: '近期导出',
                  value: '12 次',
                  icon: Icons.history_rounded,
                  tone: ReportTagTone.neutral,
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}
