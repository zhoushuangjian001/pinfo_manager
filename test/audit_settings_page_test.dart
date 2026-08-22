import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:population_workbench/application/audit/audit_models.dart';
import 'package:population_workbench/application/audit/audit_service.dart';
import 'package:population_workbench/application/settings/settings_models.dart';
import 'package:population_workbench/application/settings/settings_service.dart';
import 'package:population_workbench/features/audit/audit_page.dart';
import 'package:population_workbench/features/settings/settings_page.dart';

void main() {
  testWidgets('审计日志返回数据管理', (tester) async {
    final router = GoRouter(
      initialLocation: '/app/audit',
      routes: [
        GoRoute(
          path: '/app/audit',
          builder: (context, state) => const Scaffold(body: AuditPage()),
        ),
        GoRoute(
          path: '/app/data',
          builder: (context, state) =>
              const Scaffold(body: Center(child: Text('数据管理目标页'))),
        ),
      ],
    );
    addTearDown(router.dispose);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          auditSummaryProvider.overrideWith(
            (ref) async => _auditReport.summary,
          ),
          auditReportProvider(
            const AuditQuery(),
          ).overrideWith((ref) async => _auditReport),
        ],
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    await tester.pumpAndSettle();

    final backRect = tester.getRect(find.byKey(const Key('audit-back-button')));
    final exportRect = tester.getRect(
      find.byKey(const Key('audit-export-button')),
    );
    final refreshRect = tester.getRect(
      find.byKey(const Key('audit-refresh-button')),
    );
    expect(backRect.left, lessThan(exportRect.left));
    expect(exportRect.left, lessThan(refreshRect.left));
    expect(backRect.size, exportRect.size);
    expect(exportRect.size, refreshRect.size);

    await tester.tap(find.byKey(const Key('audit-back-button')));
    await tester.pumpAndSettle();

    expect(find.text('数据管理目标页'), findsOneWidget);
  });

  testWidgets('audit page renders the unified evidence timeline', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          auditSummaryProvider.overrideWith(
            (ref) async => _auditReport.summary,
          ),
          auditReportProvider(
            const AuditQuery(),
          ).overrideWith((ref) async => _auditReport),
        ],
        child: MaterialApp(
          theme: ThemeData(
            useMaterial3: true,
            visualDensity: VisualDensity.compact,
            inputDecorationTheme: InputDecorationTheme(
              filled: true,
              fillColor: Colors.white,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(8),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(8),
              ),
            ),
          ),
          home: const Scaffold(body: AuditPage()),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('审计日志'), findsOneWidget);
    expect(find.byTooltip('返回数据管理'), findsOneWidget);
    expect(find.byKey(const Key('audit-back-button')), findsOneWidget);
    expect(find.text('记录时间线'), findsOneWidget);
    expect(find.text('哈希链连续'), findsOneWidget);
    expect(find.text('新增人员档案'), findsOneWidget);
    expect(find.text('人员 · person-1'), findsWidgets);
    expect(find.textContaining('本机编辑'), findsOneWidget);
    expect(find.text('导出 population.csv'), findsOneWidget);
    expect(find.text('同步会话 sync-1'), findsOneWidget);
    final accountColumnRect = tester.getRect(
      find.byKey(const Key('audit-column-account')),
    );
    final timeColumnRect = tester.getRect(
      find.byKey(const Key('audit-column-time')),
    );
    final kindColumnRect = tester.getRect(
      find.byKey(const Key('audit-column-kind')),
    );
    final contentColumnRect = tester.getRect(
      find.byKey(const Key('audit-column-content')),
    );
    expect(accountColumnRect.left, lessThan(timeColumnRect.left));
    expect(timeColumnRect.left, lessThan(kindColumnRect.left));
    expect(kindColumnRect.left, lessThan(contentColumnRect.left));
    expect(accountColumnRect.width, closeTo(timeColumnRect.width, 0.1));
    expect(timeColumnRect.width, closeTo(kindColumnRect.width, 0.1));
    expect(kindColumnRect.width, closeTo(contentColumnRect.width, 0.1));
    final firstRecordKind = find.byKey(
      const ValueKey('audit-record-kind-log-1'),
    );
    expect(firstRecordKind, findsOneWidget);
    expect(
      find.descendant(of: firstRecordKind, matching: find.byType(Icon)),
      findsNothing,
    );
    expect(
      find.descendant(of: firstRecordKind, matching: find.byType(DecoratedBox)),
      findsNothing,
    );
    final firstRecordKindLabel = tester.widget<Text>(
      find.byKey(const ValueKey('audit-record-kind-label-log-1')),
    );
    expect(firstRecordKindLabel.style?.color, isNotNull);
    final headerFontSize = tester
        .widget<Text>(
          find.descendant(
            of: find.byKey(const Key('audit-column-account')),
            matching: find.text('操作账号'),
          ),
        )
        .style
        ?.fontSize;
    expect(headerFontSize, 14);
    for (final key in const [
      ValueKey('audit-record-account-log-1'),
      ValueKey('audit-record-time-log-1'),
      ValueKey('audit-record-kind-label-log-1'),
      ValueKey('audit-record-title-log-1'),
    ]) {
      expect(
        tester.widget<Text>(find.byKey(key)).style?.fontSize,
        headerFontSize,
      );
    }
    final eventTitle = tester.widget<Text>(
      find.byKey(const ValueKey('audit-record-title-log-1')),
    );
    final eventSummary = tester.widget<Text>(
      find.byKey(const ValueKey('audit-record-summary-log-1')),
    );
    expect(eventSummary.style?.fontSize, 12);
    expect(
      eventSummary.style!.fontSize!,
      lessThan(eventTitle.style!.fontSize!),
    );
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('audit-record-log-1')),
        matching: find.byIcon(Icons.chevron_right_rounded),
      ),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('audit-summary-6-columns')),
      findsOneWidget,
    );
    final summaryRect = tester.getRect(
      find.byKey(const Key('audit-summary-ledger')),
    );
    final filterRect = tester.getRect(
      find.byKey(const Key('audit-filter-panel')),
    );
    expect(summaryRect.bottom, lessThan(filterRect.top));
    final keywordRect = tester.getRect(
      find.byKey(const Key('audit-keyword-field')),
    );
    final advancedButtonRect = tester.getRect(
      find.byKey(const Key('audit-advanced-button')),
    );
    final searchButtonRect = tester.getRect(
      find.byKey(const Key('audit-search-button')),
    );
    final keywordDecoratorRect = tester.getRect(
      find.descendant(
        of: find.byKey(const Key('audit-keyword-field')),
        matching: find.byType(InputDecorator),
      ),
    );
    final keywordField = tester.widget<TextField>(
      find.byKey(const Key('audit-keyword-field')),
    );
    final keywordBorderPaint = find
        .descendant(
          of: find.byKey(const Key('audit-keyword-field')),
          matching: find.byType(CustomPaint),
        )
        .first;
    expect(keywordField.decoration?.visualDensity, VisualDensity.standard);
    expect(keywordField.decoration?.hintStyle?.color, const Color(0xFF8B948D));
    expect(keywordRect.height, 40);
    expect(keywordDecoratorRect.height, keywordRect.height);
    expect(tester.getSize(keywordBorderPaint).height, keywordRect.height);
    expect(advancedButtonRect.height, keywordRect.height);
    expect(searchButtonRect.height, keywordRect.height);
    expect(keywordDecoratorRect.top, closeTo(keywordRect.top, 0.1));
    expect(keywordDecoratorRect.bottom, closeTo(keywordRect.bottom, 0.1));
    expect(advancedButtonRect.top, closeTo(keywordRect.top, 0.1));
    expect(searchButtonRect.top, closeTo(keywordRect.top, 0.1));
    expect(advancedButtonRect.bottom, closeTo(keywordRect.bottom, 0.1));
    expect(searchButtonRect.bottom, closeTo(keywordRect.bottom, 0.1));
    await tester.tap(find.byKey(const Key('audit-advanced-button')));
    await tester.pumpAndSettle();
    for (final key in const [
      Key('audit-account-field'),
      Key('audit-object-type-field'),
      Key('audit-date-field'),
      Key('audit-limit-field'),
    ]) {
      final fieldFinder = find.byKey(key);
      expect(tester.getSize(fieldFinder).height, 40);
    }
    final accountBorderRect = tester.getRect(
      find.byKey(const Key('audit-account-border')),
    );
    expect(accountBorderRect.height, 40);
    for (final key in const [
      Key('audit-date-border'),
      ValueKey('audit-dropdown-border-操作对象'),
      ValueKey('audit-dropdown-border-最多显示'),
    ]) {
      final dropdownBorderRect = tester.getRect(find.byKey(key));
      expect(dropdownBorderRect.top, accountBorderRect.top);
      expect(dropdownBorderRect.bottom, accountBorderRect.bottom);
      expect(dropdownBorderRect.height, 40);
    }
    final accountFieldRect = tester.getRect(
      find.byKey(const Key('audit-account-field')),
    );
    for (final key in const [
      Key('audit-object-type-field'),
      Key('audit-date-field'),
      Key('audit-limit-field'),
    ]) {
      final fieldRect = tester.getRect(find.byKey(key));
      expect(fieldRect.top, closeTo(accountFieldRect.top, 0.1));
      expect(fieldRect.bottom, closeTo(accountFieldRect.bottom, 0.1));
    }
    expect(find.byKey(const Key('audit-batch-field')), findsNothing);
    expect(
      tester.getSize(find.byKey(const Key('audit-date-field'))).width,
      greaterThan(250),
    );
    expect(
      tester
          .getSize(find.byKey(const Key('audit-clear-filters-button')))
          .height,
      40,
    );
    expect(
      tester
          .widget<TextField>(find.byKey(const Key('audit-account-input')))
          .decoration
          ?.hintStyle
          ?.color,
      const Color(0xFF8B948D),
    );
    final accountInputDecoration = tester
        .widget<TextField>(find.byKey(const Key('audit-account-input')))
        .decoration;
    expect(accountInputDecoration?.filled, isFalse);
    expect(accountInputDecoration?.border, InputBorder.none);
    expect(accountInputDecoration?.enabledBorder, InputBorder.none);
    expect(accountInputDecoration?.focusedBorder, InputBorder.none);
    final dateValueFontSize = tester
        .widget<Text>(find.byKey(const Key('audit-date-value')))
        .style
        ?.fontSize;
    expect(dateValueFontSize, isNotNull);
    expect(
      tester
          .widget<TextField>(find.byKey(const Key('audit-account-input')))
          .style
          ?.fontSize,
      dateValueFontSize,
    );
    expect(
      tester
          .widget<DropdownButton<String?>>(
            find.descendant(
              of: find.byKey(const Key('audit-object-type-field')),
              matching: find.byType(DropdownButton<String?>),
            ),
          )
          .style
          ?.fontSize,
      dateValueFontSize,
    );
    expect(
      tester
          .widget<DropdownButton<int>>(
            find.descendant(
              of: find.byKey(const Key('audit-limit-field')),
              matching: find.byType(DropdownButton<int>),
            ),
          )
          .style
          ?.fontSize,
      dateValueFontSize,
    );
    for (final key in const [
      Key('audit-object-type-arrow'),
      Key('audit-limit-arrow'),
      Key('audit-date-arrow'),
    ]) {
      expect(tester.widget<Icon>(find.byKey(key)).size, 20);
    }
    expect(
      find.descendant(
        of: find.byKey(const Key('audit-date-field')),
        matching: find.byIcon(Icons.date_range_outlined),
      ),
      findsNothing,
    );
    await tester.tap(find.byKey(const Key('audit-date-field')));
    await tester.pumpAndSettle();
    final dateDialogSize = tester.getSize(
      find.byKey(const Key('audit-date-range-dialog')),
    );
    expect(dateDialogSize.width, 480);
    expect(dateDialogSize.height, lessThan(tester.view.physicalSize.height));
    expect(find.byType(CalendarDatePicker), findsOneWidget);
    expect(find.text('开始日期'), findsOneWidget);
    expect(find.text('结束日期'), findsOneWidget);
    final datePickerTheme = tester.widget<DatePickerTheme>(
      find.byType(DatePickerTheme),
    );
    final selectedTodayStates = <WidgetState>{WidgetState.selected};
    expect(
      datePickerTheme.data.todayForegroundColor?.resolve(selectedTodayStates),
      isNot(
        datePickerTheme.data.todayBackgroundColor?.resolve(selectedTodayStates),
      ),
    );
    expect(
      tester
          .widget<FilledButton>(
            find.byKey(const Key('audit-date-apply-button')),
          )
          .onPressed,
      isNull,
    );
    await tester.tap(find.text('近 7 天'));
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<FilledButton>(
            find.byKey(const Key('audit-date-apply-button')),
          )
          .onPressed,
      isNotNull,
    );
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('audit-advanced-button')));
    await tester.pumpAndSettle();
    final firstSummaryCell = tester.widget<Container>(
      find.byKey(const ValueKey('audit-summary-all')),
    );
    final lastSummaryCell = tester.widget<Container>(
      find.byKey(const ValueKey('audit-summary-sync')),
    );
    final firstSummaryBorder =
        (firstSummaryCell.decoration! as BoxDecoration).border! as Border;
    final lastSummaryBorder =
        (lastSummaryCell.decoration! as BoxDecoration).border! as Border;
    expect(firstSummaryBorder.right.style, BorderStyle.solid);
    expect(firstSummaryBorder.bottom.style, BorderStyle.none);
    expect(firstSummaryBorder.left.style, BorderStyle.none);
    expect(lastSummaryBorder.right.style, BorderStyle.none);
    expect(lastSummaryBorder.bottom.style, BorderStyle.none);
    expect(firstSummaryCell.decoration, isA<BoxDecoration>());
    expect(
      (firstSummaryCell.decoration! as BoxDecoration).color,
      Colors.transparent,
    );
    expect(
      find.ancestor(
        of: find.byKey(const ValueKey('audit-summary-all')),
        matching: find.byType(InkWell),
      ),
      findsNothing,
    );
    expect(find.text('第 1 / 2 页'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('audit-record-log-extra-2')),
      findsNothing,
    );
    await tester.ensureVisible(find.byKey(const Key('audit-next-page')));
    await tester.pumpAndSettle();
    final previousPageButton = find.byKey(const Key('audit-previous-page'));
    final previousPageIcon = find.descendant(
      of: previousPageButton,
      matching: find.byIcon(Icons.chevron_left_rounded),
    );
    final nextPageButton = find.byKey(const Key('audit-next-page'));
    final nextPageIcon = find.descendant(
      of: nextPageButton,
      matching: find.byIcon(Icons.chevron_right_rounded),
    );
    expect(
      tester.getCenter(previousPageIcon),
      within(distance: 0.1, from: tester.getCenter(previousPageButton)),
    );
    expect(
      tester.getCenter(nextPageIcon),
      within(distance: 0.1, from: tester.getCenter(nextPageButton)),
    );
    await tester.tap(find.byKey(const Key('audit-next-page')));
    await tester.pumpAndSettle();
    expect(find.text('第 2 / 2 页'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('audit-record-log-extra-2')),
      findsOneWidget,
    );
    final summary = find.byKey(const Key('audit-summary-ledger'));
    expect(
      find.descendant(of: summary, matching: find.text('13')),
      findsWidgets,
    );
    await tester.ensureVisible(
      find.byKey(const Key('audit-category-segments')),
    );
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(
        of: find.byKey(const Key('audit-category-segments')),
        matching: find.text('安全事件'),
      ),
    );
    await tester.pumpAndSettle();
    expect(
      find.descendant(of: summary, matching: find.text('13')),
      findsWidgets,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('audit page stays readable in a narrow window', (tester) async {
    tester.view.physicalSize = const Size(430, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          auditSummaryProvider.overrideWith(
            (ref) async => _auditReport.summary,
          ),
          auditReportProvider(
            const AuditQuery(),
          ).overrideWith((ref) async => _auditReport),
        ],
        child: const MaterialApp(home: Scaffold(body: AuditPage())),
      ),
    );
    await tester.pumpAndSettle();

    expect(
      find.byKey(const ValueKey('audit-summary-2-columns')),
      findsOneWidget,
    );
    await tester.tap(find.byKey(const Key('audit-advanced-button')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('audit-account-field')), findsOneWidget);
    expect(find.byKey(const Key('audit-date-field')), findsOneWidget);
    expect(
      tester.getSize(find.byKey(const Key('audit-account-field'))).height,
      40,
    );
    expect(
      tester.getSize(find.byKey(const Key('audit-date-field'))).height,
      40,
    );
    expect(
      tester.getSize(find.byKey(const Key('audit-account-border'))).height,
      40,
    );
    expect(
      tester.getSize(find.byKey(const Key('audit-date-border'))).height,
      40,
    );
    await tester.tap(find.byKey(const Key('audit-advanced-button')));
    await tester.pumpAndSettle();
    final syncRecord = find.byKey(const ValueKey('audit-record-sync-1'));
    await tester.scrollUntilVisible(
      syncRecord,
      500,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await tester.tap(syncRecord);
    await tester.pumpAndSettle();
    expect(
      tester.getSize(find.byKey(const Key('audit-detail-surface'))).width,
      390,
    );
    expect(find.byKey(const Key('audit-detail-core-module')), findsOneWidget);
    await tester.tap(find.byKey(const Key('audit-detail-close')));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('audit detail dialogs keep a stable layered layout', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          auditSummaryProvider.overrideWith(
            (ref) async => _auditReport.summary,
          ),
          auditReportProvider(
            const AuditQuery(),
          ).overrideWith((ref) async => _auditReport),
        ],
        child: const MaterialApp(home: Scaffold(body: AuditPage())),
      ),
    );
    await tester.pumpAndSettle();

    final dialogWidths = <double>[];
    for (final eventId in const ['sync-1', 'export-1', 'change-1']) {
      final record = find.byKey(ValueKey('audit-record-$eventId'));
      await tester.ensureVisible(record);
      await tester.pumpAndSettle();
      await tester.tap(record);
      await tester.pumpAndSettle();

      final dialog = find.byKey(const Key('audit-detail-surface'));
      expect(dialog, findsOneWidget);
      dialogWidths.add(tester.getSize(dialog).width);
      expect(find.text('事件摘要'), findsOneWidget);
      expect(find.text('核心信息'), findsOneWidget);
      expect(find.text('业务上下文'), findsOneWidget);
      expect(find.text('技术证据'), findsOneWidget);

      if (eventId == 'sync-1') {
        final moduleFinders = [
          find.byKey(const Key('audit-detail-summary-module')),
          find.byKey(const Key('audit-detail-core-module')),
          find.byKey(const Key('audit-detail-business-module')),
          find.byKey(const Key('audit-detail-payload-module')),
          find.byKey(const Key('audit-detail-technical-module')),
        ];
        final referenceModule = tester.widget<Container>(moduleFinders.first);
        final referenceDecoration =
            referenceModule.decoration! as BoxDecoration;
        final referenceWidth = tester.getSize(moduleFinders.first).width;
        for (final moduleFinder in moduleFinders) {
          final module = tester.widget<Container>(moduleFinder);
          final decoration = module.decoration! as BoxDecoration;
          expect(decoration.color, referenceDecoration.color);
          expect(decoration.border, referenceDecoration.border);
          expect(decoration.borderRadius, referenceDecoration.borderRadius);
          expect(tester.getSize(moduleFinder).width, referenceWidth);
        }

        final coreLabel = tester.widget<Text>(
          find.descendant(
            of: find.byKey(const Key('audit-detail-core-module')),
            matching: find.text('操作账号'),
          ),
        );
        final businessLabel = tester.widget<Text>(
          find.descendant(
            of: find.byKey(const Key('audit-detail-business-module')),
            matching: find.text('结束时间'),
          ),
        );
        final payloadLabel = tester.widget<Text>(
          find.descendant(
            of: find.byKey(const Key('audit-detail-payload-module')),
            matching: find.text('change_count'),
          ),
        );
        expect(businessLabel.style?.fontSize, coreLabel.style?.fontSize);
        expect(businessLabel.style?.fontWeight, coreLabel.style?.fontWeight);
        expect(businessLabel.style?.color, coreLabel.style?.color);
        expect(payloadLabel.style?.fontSize, coreLabel.style?.fontSize);
        expect(payloadLabel.style?.fontWeight, coreLabel.style?.fontWeight);
        expect(payloadLabel.style?.color, coreLabel.style?.color);

        final widthBeforeExpansion = tester.getSize(dialog).width;
        final technicalToggle = find.byKey(
          const Key('audit-detail-technical-toggle'),
        );
        await tester.ensureVisible(technicalToggle);
        await tester.pumpAndSettle();
        await tester.tap(technicalToggle);
        await tester.pumpAndSettle();
        expect(tester.getSize(dialog).width, widthBeforeExpansion);
        expect(find.text('同步会话 ID'), findsOneWidget);
        final technicalLabel = tester.widget<Text>(
          find.descendant(
            of: find.byKey(const Key('audit-detail-technical-module')),
            matching: find.text('同步会话 ID'),
          ),
        );
        expect(technicalLabel.style?.fontSize, coreLabel.style?.fontSize);
        expect(technicalLabel.style?.fontWeight, coreLabel.style?.fontWeight);
        expect(technicalLabel.style?.color, coreLabel.style?.color);
      }

      if (eventId == 'change-1') {
        final payloadToggle = find.byKey(
          const Key('audit-detail-payload-toggle'),
        );
        expect(payloadToggle, findsOneWidget);
        expect(find.text('修改后 / name'), findsNothing);
        final widthBeforeExpansion = tester.getSize(dialog).width;
        await tester.ensureVisible(payloadToggle);
        await tester.pumpAndSettle();
        await tester.tap(payloadToggle);
        await tester.pumpAndSettle();
        expect(find.text('修改后 / name'), findsOneWidget);
        expect(tester.getSize(dialog).width, widthBeforeExpansion);
      }

      await tester.tap(find.byKey(const Key('audit-detail-close')));
      await tester.pumpAndSettle();
    }

    expect(dialogWidths, hasLength(3));
    expect(dialogWidths[0], closeTo(dialogWidths[1], 0.1));
    expect(dialogWidths[1], closeTo(dialogWidths[2], 0.1));
    expect(dialogWidths[0], 760);
    expect(tester.takeException(), isNull);
  });

  testWidgets('settings page renders populated overview sections', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          settingsOverviewProvider.overrideWith(
            (ref) async => _settingsOverview,
          ),
        ],
        child: const MaterialApp(home: Scaffold(body: SettingsPage())),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('系统设置'), findsOneWidget);
    expect(find.text('配置总览'), findsNothing);
    expect(find.byTooltip('刷新全部系统设置'), findsOneWidget);
    expect(find.text('数据包'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('package-ledger-3-columns')),
      findsOneWidget,
    );
    final packageLedgerRect = tester.getRect(
      find.byKey(const ValueKey('package-ledger-3-columns')),
    );
    final familyMetricRect = tester.getRect(
      find.byKey(const ValueKey('package-metric-数据族')),
    );
    final localReplicaMetricRect = tester.getRect(
      find.byKey(const ValueKey('package-metric-本机副本')),
    );
    final keyMetricRect = tester.getRect(
      find.byKey(const ValueKey('package-metric-加密密钥')),
    );
    final createdMetricRect = tester.getRect(
      find.byKey(const ValueKey('package-metric-创建时间')),
    );
    expect(familyMetricRect.top, closeTo(localReplicaMetricRect.top, 1));
    expect(localReplicaMetricRect.top, closeTo(keyMetricRect.top, 1));
    expect(familyMetricRect.width, closeTo(packageLedgerRect.width / 3, 1));
    expect(keyMetricRect.right, closeTo(packageLedgerRect.right, 1));
    expect(familyMetricRect.bottom + 1, closeTo(createdMetricRect.top, 1));
    expect(find.text('行政区划'), findsOneWidget);
    expect(find.text('乡镇状态'), findsNothing);
    expect(find.text('代码'), findsNothing);
    expect(find.text('村组'), findsNothing);
    expect(find.textContaining('看板'), findsNothing);
    expect(find.text('操作'), findsNothing);
    expect(find.text('启停'), findsNothing);
    expect(find.byType(Switch), findsNWidgets(3));
    expect(find.text('启用村'), findsNothing);
    expect(find.text('停用村'), findsNothing);
    expect(
      find.byKey(const ValueKey('village-matrix-3-columns')),
      findsOneWidget,
    );
    final villageMatrixRect = tester.getRect(
      find.byKey(const Key('village-matrix')),
    );
    final firstVillageRect = tester.getRect(
      find.byKey(const ValueKey('village-cell-village-1')),
    );
    final secondVillageRect = tester.getRect(
      find.byKey(const ValueKey('village-cell-village-2')),
    );
    final thirdVillageRect = tester.getRect(
      find.byKey(const ValueKey('village-cell-village-3')),
    );
    expect(firstVillageRect.top, closeTo(secondVillageRect.top, 1));
    expect(secondVillageRect.top, closeTo(thirdVillageRect.top, 1));
    expect(firstVillageRect.width, closeTo(villageMatrixRect.width / 3, 1));
    expect(thirdVillageRect.right, closeTo(villageMatrixRect.right, 1));
    expect(
      tester
          .getTopRight(
            find.byKey(const ValueKey('village-toggle-slot-village-1')),
          )
          .dx,
      closeTo(firstVillageRect.right - 14, 1),
    );
    expect(
      tester.getSize(
        find.byKey(const ValueKey('village-toggle-slot-village-1')),
      ),
      const Size(40, 24),
    );
    final activeSwitch = tester.widget<Switch>(
      find.byKey(const ValueKey('village-active-switch-village-1')),
    );
    final inactiveSwitch = tester.widget<Switch>(
      find.byKey(const ValueKey('village-active-switch-village-2')),
    );
    expect(activeSwitch.value, isTrue);
    expect(activeSwitch.onChanged, isNotNull);
    expect(inactiveSwitch.value, isFalse);
    expect(inactiveSwitch.onChanged, isNotNull);
    expect(find.byTooltip('停用东桥村'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('village-status-active')),
      findsNWidgets(2),
    );
    expect(
      find.byKey(const ValueKey('village-status-inactive')),
      findsOneWidget,
    );
    final activeDot = tester.widget<DecoratedBox>(
      find.byKey(const ValueKey('village-status-dot-active')).first,
    );
    final inactiveDot = tester.widget<DecoratedBox>(
      find.byKey(const ValueKey('village-status-dot-inactive')),
    );
    expect(
      (activeDot.decoration as BoxDecoration).color,
      const Color(0xFF2E6E55),
    );
    expect(
      (inactiveDot.decoration as BoxDecoration).color,
      const Color(0xFFB23B3B),
    );
    expect(find.text('账号权限'), findsWidgets);
    expect(find.text('东桥村'), findsOneWidget);
    expect(find.text('admin'), findsOneWidget);
    expect(find.textContaining('管理员账号 1'), findsOneWidget);
    expect(find.textContaining('临时账号 1'), findsOneWidget);
    expect(find.textContaining('权限角色 1'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('trace-ledger-4-columns')),
      findsOneWidget,
    );
    final traceLedgerRect = tester.getRect(
      find.byKey(const ValueKey('trace-ledger-4-columns')),
    );
    final schemaMetricRect = tester.getRect(
      find.byKey(const ValueKey('trace-metric-数据库版本')),
    );
    final replicaMetricRect = tester.getRect(
      find.byKey(const ValueKey('trace-metric-有效副本')),
    );
    final auditMetricRect = tester.getRect(
      find.byKey(const ValueKey('trace-metric-审计日志')),
    );
    final changeMetricRect = tester.getRect(
      find.byKey(const ValueKey('trace-metric-变更追溯')),
    );
    expect(schemaMetricRect.top, closeTo(replicaMetricRect.top, 1));
    expect(replicaMetricRect.top, closeTo(auditMetricRect.top, 1));
    expect(auditMetricRect.top, closeTo(changeMetricRect.top, 1));
    expect(schemaMetricRect.height, 54);
    expect(schemaMetricRect.width, closeTo(traceLedgerRect.width / 4, 1));
    expect(changeMetricRect.right, closeTo(traceLedgerRect.right, 1));
    final traceSection = tester.widget<DecoratedBox>(
      find.byKey(const ValueKey('trace-section')),
    );
    final traceDecoration = traceSection.decoration as BoxDecoration;
    final traceBorder = traceDecoration.border! as Border;
    expect(traceDecoration.color, isNotNull);
    expect(traceDecoration.borderRadius, BorderRadius.circular(8));
    expect(traceBorder.left.style, BorderStyle.solid);
    expect(traceBorder.right.style, BorderStyle.solid);
    expect(traceBorder.top.style, BorderStyle.solid);
    expect(traceBorder.bottom.style, BorderStyle.solid);
    expect(traceSection.child, isA<Padding>());
    expect(
      tester.getSize(find.byKey(const ValueKey('trace-section'))).height,
      146,
    );
    expect(find.text('权限点'), findsNothing);
    expect(find.text('查看审计'), findsNothing);
    expect(find.text('账号'), findsOneWidget);
    expect(find.text('角色'), findsOneWidget);
    expect(find.text('状态'), findsOneWidget);
    expect(find.text('有效期'), findsOneWidget);
    expect(find.text('权限'), findsOneWidget);
    expect(find.text('最近更新'), findsNothing);
    expect(find.text('村级查询员'), findsNothing);
    expect(find.text('是否有权限'), findsNothing);
    expect(find.text('全部权限'), findsOneWidget);
    expect(find.text('查看、查询'), findsOneWidget);
    final permissionText = tester.widget<Text>(find.text('查看、查询'));
    expect(permissionText.maxLines, 2);
    final permissionHeadingWidth = tester
        .getSize(find.byKey(const ValueKey('user-ledger-heading-权限')))
        .width;
    final accountHeadingWidth = tester
        .getSize(find.byKey(const ValueKey('user-ledger-heading-账号')))
        .width;
    expect(permissionHeadingWidth, greaterThan(accountHeadingWidth));
    final accountHeading = tester.widget<Text>(find.text('账号'));
    expect(accountHeading.style?.color, const Color(0xFF1D2520));
    final userTable = tester.widget<Table>(
      find.byKey(const ValueKey('user-ledger-table')),
    );
    expect(userTable.children.first.decoration, isNull);
    final tableRuleColor = Theme.of(
      tester.element(find.byKey(const ValueKey('user-ledger-table'))),
    ).colorScheme.outlineVariant;
    expect(userTable.border?.top.color, tableRuleColor);
    expect(userTable.border?.right.color, tableRuleColor);
    expect(userTable.border?.bottom.color, tableRuleColor);
    expect(userTable.border?.left.color, tableRuleColor);
    expect(userTable.border?.horizontalInside.color, tableRuleColor);
    expect(userTable.border?.verticalInside.color, tableRuleColor);
    expect(userTable.children[1].decoration, isNull);
    expect(userTable.children[2].decoration, isNull);
    expect(
      find.byKey(const ValueKey('user-status-icon-active')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('user-status-icon-disabled')),
      findsOneWidget,
    );
    final statusIcon = tester.widget<Icon>(
      find.byKey(const ValueKey('user-status-icon-active')),
    );
    expect(statusIcon.size, 16);
    expect(
      find.byKey(const ValueKey('compact-user-record-user-1')),
      findsNothing,
    );
    await tester.tap(
      find.byKey(const ValueKey('village-active-switch-village-1')),
    );
    await tester.pumpAndSettle();
    expect(find.text('停用行政村'), findsOneWidget);
    expect(find.textContaining('已有人员和家庭数据会保留'), findsOneWidget);
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    expect(find.text('停用行政村'), findsNothing);
    final titleTop = tester.getTopLeft(find.text('系统设置')).dy;
    final descriptionBottom = tester
        .getBottomLeft(find.text('维护数据包、行政区划、账号权限、安全追溯相关基础配置。'))
        .dy;
    final refreshCenter = tester.getCenter(
      find.byKey(const Key('settings-refresh-button')),
    );
    expect(refreshCenter.dy, inInclusiveRange(titleTop, descriptionBottom));
    expect(refreshCenter.dx, greaterThan(1100));
    expect(tester.takeException(), isNull);
  });

  testWidgets('settings page stays compact in a narrow window', (tester) async {
    tester.view.physicalSize = const Size(430, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          settingsOverviewProvider.overrideWith(
            (ref) async => _settingsOverview,
          ),
        ],
        child: const MaterialApp(home: Scaffold(body: SettingsPage())),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('配置总览'), findsNothing);
    expect(find.byTooltip('刷新全部系统设置'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('package-ledger-2-columns')),
      findsOneWidget,
    );
    final familyMetricRect = tester.getRect(
      find.byKey(const ValueKey('package-metric-数据族')),
    );
    final localReplicaMetricRect = tester.getRect(
      find.byKey(const ValueKey('package-metric-本机副本')),
    );
    final keyMetricRect = tester.getRect(
      find.byKey(const ValueKey('package-metric-加密密钥')),
    );
    expect(familyMetricRect.top, closeTo(localReplicaMetricRect.top, 1));
    expect(familyMetricRect.bottom + 1, closeTo(keyMetricRect.top, 1));
    expect(
      find.byKey(const ValueKey('compact-user-record-user-1')),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('user-ledger-heading')), findsNothing);
    final refreshCenter = tester
        .getCenter(find.byKey(const Key('settings-refresh-button')))
        .dx;
    expect(refreshCenter, greaterThan(215));
    expect(tester.takeException(), isNull);
    await tester.drag(find.byType(ListView), const Offset(0, -620));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('village-matrix-2-columns')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('trace-ledger-2-columns')),
      findsOneWidget,
    );
    final schemaMetricRect = tester.getRect(
      find.byKey(const ValueKey('trace-metric-数据库版本')),
    );
    final replicaMetricRect = tester.getRect(
      find.byKey(const ValueKey('trace-metric-有效副本')),
    );
    final auditMetricRect = tester.getRect(
      find.byKey(const ValueKey('trace-metric-审计日志')),
    );
    expect(schemaMetricRect.top, closeTo(replicaMetricRect.top, 1));
    expect(schemaMetricRect.bottom + 1, closeTo(auditMetricRect.top, 1));
    final villageMatrixRect = tester.getRect(
      find.byKey(const Key('village-matrix')),
    );
    final firstVillageRect = tester.getRect(
      find.byKey(const ValueKey('village-cell-village-1')),
    );
    final secondVillageRect = tester.getRect(
      find.byKey(const ValueKey('village-cell-village-2')),
    );
    final thirdVillageRect = tester.getRect(
      find.byKey(const ValueKey('village-cell-village-3')),
    );
    expect(firstVillageRect.width, closeTo(villageMatrixRect.width / 2, 1));
    expect(firstVillageRect.top, closeTo(secondVillageRect.top, 1));
    expect(firstVillageRect.bottom + 1, closeTo(thirdVillageRect.top, 1));
    expect(
      tester
          .getTopRight(
            find.byKey(const ValueKey('village-toggle-slot-village-1')),
          )
          .dx,
      closeTo(firstVillageRect.right - 14, 1),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('settings village matrix uses two columns at medium width', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          settingsOverviewProvider.overrideWith(
            (ref) async => _settingsOverview,
          ),
        ],
        child: const MaterialApp(home: Scaffold(body: SettingsPage())),
      ),
    );
    await tester.pumpAndSettle();

    expect(
      find.byKey(const ValueKey('village-matrix-2-columns')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('package-ledger-2-columns')),
      findsOneWidget,
    );
    final villageMatrixRect = tester.getRect(
      find.byKey(const Key('village-matrix')),
    );
    final firstVillageRect = tester.getRect(
      find.byKey(const ValueKey('village-cell-village-1')),
    );
    final secondVillageRect = tester.getRect(
      find.byKey(const ValueKey('village-cell-village-2')),
    );
    final thirdVillageRect = tester.getRect(
      find.byKey(const ValueKey('village-cell-village-3')),
    );
    expect(firstVillageRect.width, closeTo(villageMatrixRect.width / 2, 1));
    expect(firstVillageRect.top, closeTo(secondVillageRect.top, 1));
    expect(firstVillageRect.bottom + 1, closeTo(thirdVillageRect.top, 1));
    expect(tester.takeException(), isNull);
  });
}

final _auditReport = AuditReport(
  query: const AuditQuery(),
  summary: const AuditSummary(
    auditLogCount: 13,
    securityCount: 0,
    businessCount: 13,
    exportCount: 1,
    changeCount: 1,
    syncCount: 1,
    brokenLinkCount: 0,
  ),
  logs: [
    AuditLogEntry(
      id: 'log-1',
      logType: AuditLogCategory.business,
      userId: 'user-1',
      userName: '管理员',
      objectType: 'person',
      objectId: 'person-1',
      action: 'person.create',
      detailJson: '{"name":"张兰英"}',
      previousHash: null,
      logHash: 'hash-1',
      createdAt: DateTime.utc(2026, 7, 23, 8),
    ),
    for (var index = 2; index <= 13; index++)
      AuditLogEntry(
        id: 'log-extra-$index',
        logType: AuditLogCategory.business,
        userId: 'user-1',
        userName: '管理员',
        objectType: 'person',
        objectId: 'person-$index',
        action: 'person.update',
        detailJson: '{"operation":"update"}',
        previousHash: 'hash-${index - 1}',
        logHash: 'hash-$index',
        createdAt: DateTime.utc(2026, 7, 22, 8, index),
      ),
  ],
  changes: [
    ChangeEventEntry(
      changeId: 'change-1',
      sequenceNo: 1,
      objectType: 'person',
      objectId: 'person-1',
      operation: 'create',
      eventOrigin: 'local_edit',
      fieldChangesJson: '{"after":{"name":"张兰英"}}',
      batchId: 'batch-1',
      actorId: 'user-1',
      actorName: '管理员',
      createdAt: DateTime.utc(2026, 7, 23, 8),
    ),
  ],
  exports: [
    ExportLogEntry(
      id: 'export-1',
      exportType: 'report_csv',
      targetObjectType: 'person',
      queryJson: '{"village_id":"village-1"}',
      rowCount: 12,
      fileName: 'population.csv',
      fileDigestHmac: 'digest-1',
      templateId: 'template-1',
      templateVersion: 2,
      createdBy: 'user-1',
      userName: '管理员',
      createdAt: DateTime.utc(2026, 7, 23, 9),
      batchId: 'batch-export-1',
    ),
  ],
  syncSessions: [
    SyncSessionEntry(
      id: 'sync-1',
      localReplicaId: 'replica-local',
      remoteReplicaId: 'replica-remote',
      remotePackagePath: '/Volumes/USB/population',
      startedBy: 'user-1',
      userName: '管理员',
      startedAt: DateTime.utc(2026, 7, 23, 10),
      finishedAt: DateTime.utc(2026, 7, 23, 10, 2),
      status: 'finished',
      summaryJson: '{"change_count":3,"conflict_count":0}',
    ),
  ],
);

final _settingsOverview = SettingsOverview(
  packageInfo: PackageSettingsInfo(
    packageName: '塘河镇人口库',
    dataFamilyId: 'data-family-123456',
    localReplicaId: 'replica-123456',
    encryptionKeyId: 'key-123456',
    createdAt: DateTime.utc(2026, 7, 23, 8),
    lastOpenedAt: DateTime.utc(2026, 7, 23, 9),
    lastTrustedTime: DateTime.utc(2026, 7, 23, 9),
  ),
  townInfo: const TownSettingsInfo(id: 'town-1', name: '塘河镇', status: 'active'),
  villages: const [
    VillageSettingsInfo(id: 'village-1', name: '东桥村', status: 'active'),
    VillageSettingsInfo(id: 'village-2', name: '西河村', status: 'inactive'),
    VillageSettingsInfo(id: 'village-3', name: '南岭村', status: 'active'),
  ],
  users: [
    UserSettingsInfo(
      id: 'user-1',
      username: 'admin',
      displayName: '管理员',
      accountType: 'admin',
      status: 'active',
      roleNames: const ['管理员'],
      allowedVillageCount: 0,
      createdAt: DateTime.utc(2026, 7, 23, 8),
      updatedAt: DateTime.utc(2026, 7, 23, 9),
      validFrom: null,
      validTo: null,
    ),
    UserSettingsInfo(
      id: 'user-2',
      username: 'village_reader',
      displayName: '村级查询员',
      accountType: 'temporary',
      status: 'disabled',
      roleNames: const ['只读'],
      allowedVillageCount: 2,
      createdAt: DateTime.utc(2026, 7, 23, 8),
      updatedAt: DateTime.utc(2026, 7, 24, 9),
      validFrom: DateTime.utc(2026, 7, 23),
      validTo: DateTime.utc(2026, 7, 30),
    ),
  ],
  roleCount: 1,
  permissionCount: 1,
  replicaCount: 1,
  changeCount: 1,
  auditLogCount: 3,
  schemaVersion: 1,
  expectedSchemaVersion: 1,
);
