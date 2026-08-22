import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:population_workbench/application/dashboard/dashboard_models.dart';
import 'package:population_workbench/features/dashboard/dashboard_widgets.dart';

void main() {
  testWidgets('age profile renders the fixed five-stage age bands', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1000, 620);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: DashboardAgeProfile(
            total: 4,
            structure: const DashboardAgeStructure(
              segments: [
                DashboardStatusCount(
                  code: 'age_0_6',
                  label: '幼童（0-6岁）',
                  count: 1,
                ),
                DashboardStatusCount(
                  code: 'age_7_14',
                  label: '儿童（7-14岁）',
                  count: 1,
                ),
                DashboardStatusCount(
                  code: 'age_15_35',
                  label: '青年（15-35岁）',
                  count: 0,
                ),
                DashboardStatusCount(
                  code: 'age_36_59',
                  label: '中年（36-59岁）',
                  count: 1,
                ),
                DashboardStatusCount(
                  code: 'age_60_plus',
                  label: '老年（60岁以上）',
                  count: 1,
                ),
                DashboardStatusCount(code: 'unknown', label: '未填写', count: 2),
              ],
              metrics: [],
              workingAge15To59Count: 1,
              elderly60PlusCount: 1,
              elderly65PlusCount: 1,
              elderly80PlusCount: 0,
            ),
          ),
        ),
      ),
    );

    expect(find.text('幼童（0-6岁）'), findsOneWidget);
    expect(find.text('儿童（7-14岁）'), findsOneWidget);
    expect(find.text('青年（15-35岁）'), findsOneWidget);
    expect(find.text('中年（36-59岁）'), findsOneWidget);
    expect(find.text('老年（60岁以上）'), findsOneWidget);
    expect(find.text('未填写'), findsNothing);

    final childRect = tester.getRect(
      find.byKey(const ValueKey('dashboard_age_stage_age_0_6')),
    );
    final childrenRect = tester.getRect(
      find.byKey(const ValueKey('dashboard_age_stage_age_7_14')),
    );
    final youthRect = tester.getRect(
      find.byKey(const ValueKey('dashboard_age_stage_age_15_35')),
    );
    final middleRect = tester.getRect(
      find.byKey(const ValueKey('dashboard_age_stage_age_36_59')),
    );
    final elderlyRect = tester.getRect(
      find.byKey(const ValueKey('dashboard_age_stage_age_60_plus')),
    );

    expect(childRect.left, childrenRect.left);
    expect(childrenRect.left, youthRect.left);
    expect(youthRect.left, middleRect.left);
    expect(middleRect.left, elderlyRect.left);
    expect(childrenRect.top - childRect.bottom, closeTo(0, 0.1));
    expect(youthRect.top - childrenRect.bottom, closeTo(0, 0.1));
    expect(middleRect.top - youthRect.bottom, closeTo(0, 0.1));
    expect(elderlyRect.top - middleRect.bottom, closeTo(0, 0.1));
    expect(childRect.width, closeTo(childrenRect.width, 0.1));
    expect(childrenRect.width, closeTo(youthRect.width, 0.1));
    expect(youthRect.width, closeTo(middleRect.width, 0.1));
    expect(middleRect.width, closeTo(elderlyRect.width, 0.1));
    expect(tester.takeException(), isNull);
  });

  testWidgets('age profile omits the empty composition bar with zero data', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: DashboardAgeProfile(
            total: 0,
            structure: const DashboardAgeStructure(
              segments: [
                DashboardStatusCount(
                  code: 'age_0_6',
                  label: '幼童（0-6岁）',
                  count: 0,
                ),
                DashboardStatusCount(
                  code: 'age_7_14',
                  label: '儿童（7-14岁）',
                  count: 0,
                ),
                DashboardStatusCount(
                  code: 'age_15_35',
                  label: '青年（15-35岁）',
                  count: 0,
                ),
                DashboardStatusCount(
                  code: 'age_36_59',
                  label: '中年（36-59岁）',
                  count: 0,
                ),
                DashboardStatusCount(
                  code: 'age_60_plus',
                  label: '老年（60岁以上）',
                  count: 0,
                ),
              ],
              metrics: [],
              workingAge15To59Count: 0,
              elderly60PlusCount: 0,
              elderly65PlusCount: 0,
              elderly80PlusCount: 0,
            ),
          ),
        ),
      ),
    );

    expect(
      find.byKey(const ValueKey('dashboard_age_composition_bar')),
      findsNothing,
    );
    expect(find.text('幼童（0-6岁）'), findsOneWidget);
    expect(find.text('0人'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('age metric grid lays out compact ratio metrics in one line', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1000, 420);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Padding(
            padding: const EdgeInsets.all(24),
            child: DashboardAgeMetricGrid(metrics: _ageMetrics),
          ),
        ),
      ),
    );

    final workingRect = tester.getRect(
      find.byKey(
        const ValueKey('dashboard_age_metric_working_age_15_59_ratio'),
      ),
    );
    final agingRect = tester.getRect(
      find.byKey(const ValueKey('dashboard_age_metric_aging_ratio')),
    );
    final elderly65Rect = tester.getRect(
      find.byKey(const ValueKey('dashboard_age_metric_elderly_65_plus_ratio')),
    );
    final oldestRect = tester.getRect(
      find.byKey(const ValueKey('dashboard_age_metric_oldest_old_ratio')),
    );
    final workingTitleRect = tester.getRect(find.text('劳动力年龄人口占比'));
    final workingHelpRect = tester.getRect(
      find.byKey(
        const ValueKey('dashboard_age_metric_help_working_age_15_59_ratio'),
      ),
    );
    final workingPercentRect = tester.getRect(find.text('0%').first);

    expect(workingRect.top, agingRect.top);
    expect(agingRect.top, elderly65Rect.top);
    expect(elderly65Rect.top, oldestRect.top);
    expect(agingRect.left - workingRect.right, closeTo(1, 0.1));
    expect(elderly65Rect.left - agingRect.right, closeTo(1, 0.1));
    expect(oldestRect.left - elderly65Rect.right, closeTo(1, 0.1));
    expect(workingRect.width, closeTo(agingRect.width, 0.1));
    expect(agingRect.width, closeTo(elderly65Rect.width, 0.1));
    expect(elderly65Rect.width, closeTo(oldestRect.width, 0.1));
    expect(workingHelpRect.left, greaterThan(workingTitleRect.left));
    expect(workingHelpRect.width, lessThanOrEqualTo(18));
    expect(workingPercentRect.left, greaterThan(workingHelpRect.right));
    expect(find.text('劳动力年龄人口占比'), findsOneWidget);
    expect(find.text('高龄老人占比'), findsOneWidget);
    expect(find.text('0 / 2'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('dashboard module grid aligns card rows', (tester) async {
    tester.view.physicalSize = const Size(1100, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Padding(
            padding: const EdgeInsets.all(24),
            child: DashboardDistributionGrid(
              minSectionWidth: 420,
              spacing: 14,
              itemHeight: 424,
              sections: [
                _modulePanel('教育情况', 4, 3),
                _modulePanel('劳动力人口', 8, 5),
                _modulePanel('婚育情况', 6, 4),
                _modulePanel('特殊群体', 10, 4),
              ],
            ),
          ),
        ),
      ),
    );

    expect(tester.takeException(), isNull);

    final panels = find.byType(DashboardPanel);
    expect(panels, findsNWidgets(4));

    final first = tester.getRect(panels.at(0));
    final second = tester.getRect(panels.at(1));
    final third = tester.getRect(panels.at(2));
    final fourth = tester.getRect(panels.at(3));

    expect(first.top, second.top);
    expect(first.bottom, second.bottom);
    expect(third.top, fourth.top);
    expect(third.bottom, fourth.bottom);
    expect(first.height, 424);
    expect(third.height, 424);
  });
}

const _ageMetrics = [
  DashboardFormulaMetric(
    code: 'working_age_15_59_ratio',
    label: '劳动力年龄人口占比',
    numerator: 0,
    denominator: 2,
    formula: '15-59岁人口 / 常住人口',
    basis: '测试依据',
  ),
  DashboardFormulaMetric(
    code: 'aging_ratio',
    label: '老龄化率',
    numerator: 0,
    denominator: 2,
    formula: '60岁及以上人口 / 常住人口',
    basis: '测试依据',
  ),
  DashboardFormulaMetric(
    code: 'elderly_65_plus_ratio',
    label: '65岁以上人口占比',
    numerator: 0,
    denominator: 2,
    formula: '65岁及以上人口 / 常住人口',
    basis: '测试依据',
  ),
  DashboardFormulaMetric(
    code: 'oldest_old_ratio',
    label: '高龄老人占比',
    numerator: 0,
    denominator: 2,
    formula: '80岁及以上人口 / 常住人口',
    basis: '测试依据',
  ),
];

Widget _modulePanel(String title, int rowCount, int metricCount) {
  return DashboardPanel(
    title: title,
    subtitle: '统一轨道测试',
    icon: Icons.dashboard_outlined,
    trailing: const DashboardFormulaHelpButton(
      rule: DashboardMetricRule(title: '说明', body: '测试公式', basis: '测试依据'),
    ),
    child: Column(
      children: [
        DashboardKeyValueList(
          preferredColumns: 2,
          items: [
            for (var index = 0; index < rowCount; index++)
              DashboardKeyValueItem(label: '指标 $index', count: index),
          ],
        ),
        const SizedBox(height: 10),
        DashboardFormulaMetricGrid(
          metrics: [
            for (var index = 0; index < metricCount; index++)
              DashboardFormulaMetric(
                code: 'metric_$index',
                label: '占比 $index',
                numerator: index,
                denominator: 10,
                formula: '占比 = 指标 / 总数',
                basis: '测试依据',
              ),
          ],
        ),
      ],
    ),
  );
}
