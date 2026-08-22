import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:population_workbench/app/session/package_session.dart';
import 'package:population_workbench/application/attachments/attachment_models.dart';
import 'package:population_workbench/application/attachments/attachment_service.dart';
import 'package:population_workbench/application/common/write_context.dart';
import 'package:population_workbench/data/db/app_database.dart';
import 'package:population_workbench/data/package/data_package_store.dart';
import 'package:population_workbench/features/attachments/attachments_page.dart';

void main() {
  testWidgets(
    'attachment center prioritizes library and task queue on desktop',
    (tester) async {
      await _pumpAttachmentPage(tester, size: const Size(1200, 1000));

      expect(
        find.byKey(const ValueKey('attachment-workspace-split')),
        findsOne,
      );
      expect(find.byKey(const ValueKey('attachment-list-desktop')), findsOne);
      expect(find.text('附件资料库'), findsOne);
      expect(find.byTooltip('上一页'), findsNothing);
      expect(find.byTooltip('下一页'), findsNothing);
      expect(find.text('待处理'), findsOne);
      expect(find.text('待补人员'), findsOne);
      expect(find.text('文件信息'), findsOne);
      expect(find.text('状态'), findsOne);
      expect(find.text('操作'), findsOne);
      expect(find.text('完整性'), findsNothing);
      expect(find.text('上传时间'), findsNothing);
      expect(find.text('关键词'), findsOne);
      expect(find.text('附件状态'), findsOne);
      expect(find.text('材料类型'), findsOne);
      expect(find.text('档案归属'), findsNWidgets(2));
      expect(find.text('关联情况'), findsOne);
      expect(find.text('筛选操作'), findsNothing);
      final taskCountBadge = find.byKey(
        const ValueKey('attachment-task-count-badge'),
      );
      expect(taskCountBadge, findsOne);
      expect(
        find.descendant(of: taskCountBadge, matching: find.text('8')),
        findsOne,
      );
      expect(tester.getSize(taskCountBadge).height, 24);
      final refreshRect = tester.getRect(find.byTooltip('刷新附件中心'));
      final uploadRect = tester.getRect(
        find.ancestor(
          of: find.text('上传附件'),
          matching: find.byWidgetPredicate((widget) => widget is FilledButton),
        ),
      );
      expect(refreshRect.height, closeTo(40, 0.1));
      expect(uploadRect.height, closeTo(40, 0.1));
      expect(refreshRect.top, closeTo(uploadRect.top, 0.1));
      _expectContinuousSurface(
        tester,
        const ValueKey('attachment-overview-surface'),
      );
      _expectContinuousSurface(
        tester,
        const ValueKey('attachment-library-surface'),
      );
      _expectContinuousSurface(
        tester,
        const ValueKey('attachment-task-surface'),
      );
      final toolbar = tester.widget<ColoredBox>(
        find.byKey(const ValueKey('attachment-filter-toolbar')),
      );
      expect(toolbar.color, Colors.white);
      expect(tester.getSize(find.byType(TextField)).height, 32);
      final keywordField = find.byKey(
        const ValueKey('attachment-keyword-field'),
      );
      expect(tester.getSize(keywordField).width, 224);
      expect(find.byTooltip('搜索附件'), findsOne);
      final keywordTextField = tester.widget<TextField>(find.byType(TextField));
      expect(keywordTextField.style?.fontSize, 14);
      expect(keywordTextField.decoration?.hintStyle?.fontSize, 14);
      expect(
        tester.getSize(find.byKey(const ValueKey('attachment-type'))).height,
        32,
      );
      expect(
        tester.getSize(find.byKey(const ValueKey('object-type'))).height,
        32,
      );
      expect(
        tester.getSize(find.byKey(const ValueKey('attachment-status'))).height,
        32,
      );
      expect(
        tester.getSize(find.byKey(const ValueKey('link-status'))).height,
        32,
      );
      expect(
        tester.getSize(find.byKey(const ValueKey('attachment-type'))).width,
        128,
      );
      expect(
        tester.getSize(find.byKey(const ValueKey('attachment-status'))).width,
        108,
      );
      for (final key in [
        'attachment-status',
        'attachment-type',
        'object-type',
        'link-status',
      ]) {
        final dropdown = tester.widget<DropdownButton<String>>(
          find.descendant(
            of: find.byKey(ValueKey(key)),
            matching: find.byWidgetPredicate(
              (widget) => widget is DropdownButton<String>,
            ),
          ),
        );
        expect((dropdown.items!.first.child as Text).data, '全部');
        expect(dropdown.style?.fontSize, 14);
      }
      final clearControlFinder = find.byKey(
        const ValueKey('attachment-clear-control'),
      );
      final clearActionFinder = find.descendant(
        of: clearControlFinder,
        matching: find.byKey(const ValueKey('attachment-clear-action')),
      );
      expect(clearControlFinder, findsOne);
      expect(clearActionFinder, findsOne);
      expect(
        find.descendant(
          of: clearControlFinder,
          matching: find.byWidgetPredicate((widget) => widget is IconButton),
        ),
        findsOne,
      );
      expect(find.byTooltip('清除筛选'), findsOne);
      expect(tester.widget<IconButton>(clearActionFinder).onPressed, isNull);
      final initialClearRect = tester.getRect(clearControlFinder);
      final keywordRect = tester.getRect(keywordField);
      final relationRect = tester.getRect(
        find.byKey(const ValueKey('link-status')),
      );
      expect(keywordRect.top, greaterThan(relationRect.bottom));
      expect(initialClearRect.top, keywordRect.top);
      expect(initialClearRect.left, greaterThan(keywordRect.right));
      expect(initialClearRect.height, 32);
      expect(initialClearRect.width, 32);
      expect(
        tester.getSize(keywordField).height,
        tester.getSize(find.byKey(const ValueKey('attachment-status'))).height,
      );
      expect(
        tester.getSize(clearActionFinder).height,
        tester.getSize(find.byKey(const ValueKey('attachment-status'))).height,
      );
      final keywordSection = tester.widget<Container>(
        find.byKey(const ValueKey('attachment-keyword-section')),
      );
      expect(keywordSection.decoration, isNull);
      final clearDecorator = find.descendant(
        of: clearControlFinder,
        matching: find.byType(InputDecorator),
      );
      expect(clearDecorator, findsNothing);
      expect(
        find.byWidgetPredicate((widget) => widget is SegmentedButton),
        findsNothing,
      );

      await tester.enterText(find.byType(TextField), '低保');
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(tester.widget<IconButton>(clearActionFinder).onPressed, isNotNull);
      expect(tester.getRect(clearControlFinder), initialClearRect);

      await tester.tap(clearActionFinder);
      await tester.pumpAndSettle();

      expect(
        tester.widget<TextField>(find.byType(TextField)).controller?.text,
        '',
      );
      expect(tester.widget<IconButton>(clearActionFinder).onPressed, isNull);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('attachment center stacks cleanly in a narrow window', (
    tester,
  ) async {
    await _pumpAttachmentPage(tester, size: const Size(560, 1100));

    expect(
      find.byKey(const ValueKey('attachment-workspace-stacked')),
      findsOne,
    );
    expect(find.byKey(const ValueKey('attachment-list-compact')), findsOne);
    expect(find.byKey(const ValueKey('attachment-overview-stacked')), findsOne);
    expect(tester.takeException(), isNull);
  });

  testWidgets('attachment toolbar keeps compact actions on small screens', (
    tester,
  ) async {
    await _pumpAttachmentPage(tester, size: const Size(420, 1100));

    final keywordField = find.byKey(const ValueKey('attachment-keyword-field'));
    final clearControl = find.byKey(const ValueKey('attachment-clear-control'));
    final clearAction = find.descendant(
      of: clearControl,
      matching: find.byKey(const ValueKey('attachment-clear-action')),
    );
    final keywordRect = tester.getRect(keywordField);
    final clearRect = tester.getRect(clearControl);

    expect(tester.getSize(clearControl), const Size(32, 32));
    expect(tester.widget<IconButton>(clearAction).onPressed, isNull);
    expect(find.byTooltip('清除筛选'), findsOne);
    expect(clearRect.left, greaterThan(keywordRect.right));
    expect(clearRect.top, keywordRect.top);
    expect(tester.takeException(), isNull);
  });

  testWidgets('upload dialog uses unified sections and controlled fields', (
    tester,
  ) async {
    await _pumpAttachmentPage(tester, size: const Size(1200, 900));
    await _openUploadDialog(tester);

    final dialog = find.byKey(const ValueKey('attachment-upload-dialog'));
    final surface = find.byKey(const ValueKey('attachment-upload-surface'));
    final header = find.byKey(const ValueKey('attachment-upload-header'));
    final footer = find.byKey(const ValueKey('attachment-upload-footer'));
    final fileControl = find.byKey(
      const ValueKey('attachment-upload-file-control'),
    );
    final materialType = find.byKey(
      const ValueKey('attachment-upload-material-type'),
    );
    final targetType = find.byKey(
      const ValueKey('attachment-upload-target-type'),
    );
    final linkType = find.byKey(const ValueKey('attachment-upload-link-type'));
    final submit = find.byKey(const ValueKey('attachment-upload-submit'));

    expect(dialog, findsOne);
    for (final label in ['文件资料', '归档关联', '材料类型', '关联对象', '关联类型']) {
      expect(find.descendant(of: dialog, matching: find.text(label)), findsOne);
    }
    expect(tester.getSize(fileControl).height, 52);
    expect(tester.getSize(materialType).height, 40);
    expect(tester.getSize(targetType).height, 40);
    expect(tester.getSize(linkType).height, 40);
    expect(tester.getSize(targetType).width, tester.getSize(linkType).width);
    expect(tester.getRect(targetType).top, tester.getRect(linkType).top);
    expect(tester.getRect(header).top, tester.getRect(surface).top);
    expect(tester.getRect(footer).bottom, tester.getRect(surface).bottom);
    expect(tester.widget<FilledButton>(submit).onPressed, isNull);
    final initialDialogRect = tester.getRect(dialog);
    final disabledLinkDropdown = tester.widget<DropdownButton<String>>(
      find.descendant(
        of: linkType,
        matching: find.byWidgetPredicate(
          (widget) => widget is DropdownButton<String>,
        ),
      ),
    );
    expect(disabledLinkDropdown.onChanged, isNull);

    await tester.tap(targetType);
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text('人员档案').last);
    await tester.pump();

    expect(
      find.byKey(const ValueKey('attachment-upload-target-search-field')),
      findsOne,
    );
    expect(
      tester
          .getSize(
            find.byKey(const ValueKey('attachment-upload-target-search-field')),
          )
          .height,
      40,
    );
    expect(
      tester
          .getSize(
            find.byKey(
              const ValueKey('attachment-upload-target-search-button'),
            ),
          )
          .height,
      40,
    );
    expect(
      tester
          .getSize(
            find.byKey(const ValueKey('attachment-upload-target-results')),
          )
          .height,
      168,
    );
    expect(tester.getRect(dialog), initialDialogRect);
    final enabledLinkDropdown = tester.widget<DropdownButton<String>>(
      find.descendant(
        of: linkType,
        matching: find.byWidgetPredicate(
          (widget) => widget is DropdownButton<String>,
        ),
      ),
    );
    expect(enabledLinkDropdown.onChanged, isNotNull);
    expect(tester.takeException(), isNull);
  });

  testWidgets('upload dialog stacks fields in a narrow window', (tester) async {
    await _pumpAttachmentPage(tester, size: const Size(560, 800));
    await _openUploadDialog(tester);

    final targetType = find.byKey(
      const ValueKey('attachment-upload-target-type'),
    );
    final linkType = find.byKey(const ValueKey('attachment-upload-link-type'));
    final targetRect = tester.getRect(targetType);
    final linkRect = tester.getRect(linkType);

    expect(targetRect.left, closeTo(linkRect.left, 0.1));
    expect(targetRect.width, closeTo(linkRect.width, 0.1));
    expect(linkRect.top, greaterThan(targetRect.bottom));
    expect(
      tester
          .getRect(find.byKey(const ValueKey('attachment-upload-footer')))
          .bottom,
      tester
          .getRect(find.byKey(const ValueKey('attachment-upload-surface')))
          .bottom,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('task queue hides its count badge when there is no work', (
    tester,
  ) async {
    await _pumpAttachmentPage(
      tester,
      size: const Size(1200, 1000),
      overviewSnapshot: const AttachmentOverviewSnapshot(
        stats: AttachmentStats(
          totalCount: 12,
          activeCount: 12,
          voidedCount: 0,
          deletedCount: 0,
          unlinkedCount: 0,
          missingFileCount: 0,
          missingProofCount: 0,
          totalSizeBytes: 2048,
        ),
        missingProofIssues: [],
      ),
    );

    expect(
      find.byKey(const ValueKey('attachment-task-count-badge')),
      findsNothing,
    );
    expect(find.text('附件归档状态正常'), findsNothing);
    expect(find.text('当前无待处理事项'), findsOne);
    final taskTitle = tester.widget<Text>(
      find.byKey(const ValueKey('attachment-task-title')),
    );
    final emptyLabel = tester.widget<Text>(
      find.byKey(const ValueKey('attachment-task-empty-label')),
    );
    expect(taskTitle.style?.fontWeight, FontWeight.w900);
    expect(emptyLabel.style?.fontWeight, FontWeight.w500);
    expect(
      taskTitle.style!.fontSize!,
      greaterThan(emptyLabel.style!.fontSize!),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('attachment pagination appears only for multiple pages', (
    tester,
  ) async {
    await _pumpAttachmentPage(
      tester,
      size: const Size(1200, 1000),
      snapshotFactory: (query) {
        final snapshot = _snapshot(query);
        return AttachmentCenterSnapshot(
          stats: snapshot.stats,
          result: AttachmentListResult(
            query: query,
            total: 64,
            items: snapshot.result.items,
          ),
          missingProofIssues: snapshot.missingProofIssues,
        );
      },
    );

    expect(find.text('第 1 / 3 页'), findsOne);
    expect(find.byTooltip('上一页'), findsOne);
    expect(find.byTooltip('下一页'), findsOne);
    expect(find.textContaining('0-0'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('empty attachment library does not show pagination', (
    tester,
  ) async {
    await _pumpAttachmentPage(
      tester,
      size: const Size(1200, 1000),
      snapshotFactory: (query) {
        final snapshot = _snapshot(query);
        return AttachmentCenterSnapshot(
          stats: snapshot.stats,
          result: AttachmentListResult(query: query, total: 0, items: const []),
          missingProofIssues: snapshot.missingProofIssues,
        );
      },
    );

    expect(find.text('当前筛选 0 个文件'), findsOne);
    expect(find.byTooltip('上一页'), findsNothing);
    expect(find.byTooltip('下一页'), findsNothing);
    expect(find.textContaining('0-0'), findsNothing);
    final emptyState = find.byKey(const ValueKey('attachment-empty-state'));
    expect(emptyState, findsOne);
    expect(tester.getSize(emptyState).height, greaterThanOrEqualTo(190));
    expect(find.text('0 条检索结果'), findsOne);
    expect(find.text('暂无有效附件'), findsOne);
    expect(find.text('当前资料库没有可显示的有效档案材料'), findsOne);
    expect(find.textContaining('当前范围  状态：有效'), findsOne);
    expect(
      find.byKey(const ValueKey('attachment-empty-clear-action')),
      findsNothing,
    );

    await tester.enterText(find.byType(TextField), '低保');
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pumpAndSettle();

    expect(find.text('未找到匹配的附件'), findsOne);
    expect(find.text('没有附件同时满足当前检索条件'), findsOne);
    expect(find.textContaining('关键词：低保'), findsOne);
    final emptyClearAction = find.byKey(
      const ValueKey('attachment-empty-clear-action'),
    );
    expect(emptyClearAction, findsOne);
    expect(tester.getSize(emptyClearAction).height, 36);

    await tester.tap(emptyClearAction);
    await tester.pumpAndSettle();

    expect(find.text('暂无有效附件'), findsOne);
    expect(find.textContaining('关键词：低保'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('filtered empty state reflows on a narrow screen', (
    tester,
  ) async {
    await _pumpAttachmentPage(
      tester,
      size: const Size(420, 1100),
      snapshotFactory: (query) {
        final snapshot = _snapshot(query);
        return AttachmentCenterSnapshot(
          stats: snapshot.stats,
          result: AttachmentListResult(query: query, total: 0, items: const []),
          missingProofIssues: snapshot.missingProofIssues,
        );
      },
    );

    await tester.enterText(find.byType(TextField), '低保');
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pumpAndSettle();

    final emptyState = find.byKey(const ValueKey('attachment-empty-state'));
    final filterSummary = find.byKey(
      const ValueKey('attachment-empty-filter-summary'),
    );
    final clearAction = find.byKey(
      const ValueKey('attachment-empty-clear-action'),
    );
    final emptyRect = tester.getRect(emptyState);
    final clearRect = tester.getRect(clearAction);

    expect(clearRect.top, greaterThan(tester.getRect(filterSummary).bottom));
    expect(clearRect.right, lessThanOrEqualTo(emptyRect.right));
    expect(tester.takeException(), isNull);
  });

  testWidgets('relation filter supports linked and unlinked attachments', (
    tester,
  ) async {
    AttachmentListQuery? requestedQuery;
    await _pumpAttachmentPage(
      tester,
      size: const Size(1200, 1000),
      listFactory: (query) async {
        requestedQuery = query;
        return _snapshot(query).result;
      },
    );

    await tester.tap(find.byKey(const ValueKey('link-status')));
    await tester.pumpAndSettle();
    expect(find.text('已关联'), findsOne);
    expect(find.text('未关联'), findsWidgets);
    await tester.tap(find.text('已关联'));
    await tester.pumpAndSettle();

    expect(requestedQuery?.onlyLinked, isTrue);
    expect(requestedQuery?.onlyUnlinked, isFalse);

    await tester.tap(find.byKey(const ValueKey('link-status')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('未关联').last);
    await tester.pumpAndSettle();

    expect(requestedQuery?.onlyLinked, isFalse);
    expect(requestedQuery?.onlyUnlinked, isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets('filter reload keeps previous list and geometry stable', (
    tester,
  ) async {
    final delayedResult = Completer<AttachmentListResult>();
    AttachmentListQuery? requestedQuery;
    await _pumpAttachmentPage(
      tester,
      size: const Size(1200, 1000),
      listFactory: (query) async {
        if (query.status == AttachmentStatus.voided) {
          requestedQuery = query;
          return delayedResult.future;
        }
        return _snapshot(query).result;
      },
    );

    final library = find.byKey(const ValueKey('attachment-library-surface'));
    final progressSlot = find.byKey(
      const ValueKey('attachment-list-progress-slot'),
    );
    final attachmentList = find.byKey(
      const ValueKey('attachment-list-desktop'),
    );
    final initialLibraryRect = tester.getRect(library);
    final initialBoundaryRect = tester.getRect(progressSlot);
    expect(initialBoundaryRect.height, 2);
    expect(initialBoundaryRect.bottom, tester.getRect(attachmentList).top);
    expect(find.text('刘低保_低保审批表_2026.pdf'), findsOne);
    expect(
      find.descendant(
        of: progressSlot,
        matching: find.byType(LinearProgressIndicator),
      ),
      findsNothing,
    );

    await tester.tap(find.byKey(const ValueKey('attachment-status')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('已作废').last);
    await tester.pump();

    expect(requestedQuery?.status, AttachmentStatus.voided);
    expect(find.text('刘低保_低保审批表_2026.pdf'), findsOne);
    expect(
      find.descendant(
        of: progressSlot,
        matching: find.byType(LinearProgressIndicator),
      ),
      findsOne,
    );
    final updatingLibraryRect = tester.getRect(library);
    final updatingBoundaryRect = tester.getRect(progressSlot);
    expect(updatingLibraryRect.top, closeTo(initialLibraryRect.top, 0.1));
    expect(updatingLibraryRect.left, closeTo(initialLibraryRect.left, 0.1));
    expect(updatingLibraryRect.width, closeTo(initialLibraryRect.width, 0.1));
    expect(updatingLibraryRect.height, closeTo(initialLibraryRect.height, 0.1));
    expect(updatingBoundaryRect, initialBoundaryRect);
    expect(updatingBoundaryRect.bottom, tester.getRect(attachmentList).top);

    delayedResult.complete(
      AttachmentListResult(
        query: requestedQuery!,
        total: 1,
        items: [
          _attachment(
            id: 'voided-a1',
            name: '已作废材料.pdf',
            type: AttachmentTypeCatalog.other,
            sizeBytes: 1024,
          ),
        ],
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('已作废材料.pdf'), findsOne);
    expect(find.text('刘低保_低保审批表_2026.pdf'), findsNothing);
    expect(
      find.descendant(
        of: progressSlot,
        matching: find.byType(LinearProgressIndicator),
      ),
      findsNothing,
    );
    expect(tester.getRect(progressSlot).height, 2);
    expect(
      tester.getRect(progressSlot).bottom,
      tester.getRect(attachmentList).top,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('latest filter request wins when responses finish out of order', (
    tester,
  ) async {
    final voidedResult = Completer<AttachmentListResult>();
    final deletedResult = Completer<AttachmentListResult>();
    await _pumpAttachmentPage(
      tester,
      size: const Size(1200, 1000),
      listFactory: (query) async {
        if (query.status == AttachmentStatus.voided) {
          return voidedResult.future;
        }
        if (query.status == AttachmentStatus.deleted) {
          return deletedResult.future;
        }
        return _snapshot(query).result;
      },
    );

    await _selectAttachmentStatus(tester, '已作废');
    await _selectAttachmentStatus(tester, '已删除');

    deletedResult.complete(
      _singleItemResult(
        const AttachmentListQuery(
          status: AttachmentStatus.deleted,
          pageSize: 30,
        ),
        name: '最新筛选结果.pdf',
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('最新筛选结果.pdf'), findsOne);

    voidedResult.complete(
      _singleItemResult(
        const AttachmentListQuery(
          status: AttachmentStatus.voided,
          pageSize: 30,
        ),
        name: '过期筛选结果.pdf',
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('最新筛选结果.pdf'), findsOne);
    expect(find.text('过期筛选结果.pdf'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}

Future<void> _openUploadDialog(WidgetTester tester) async {
  final uploadButton = find.ancestor(
    of: find.text('上传附件'),
    matching: find.byWidgetPredicate((widget) => widget is FilledButton),
  );
  await tester.tap(uploadButton);
  await tester.pumpAndSettle();
}

Future<void> _selectAttachmentStatus(WidgetTester tester, String label) async {
  await tester.tap(find.byKey(const ValueKey('attachment-status')));
  await tester.pump(const Duration(milliseconds: 300));
  await tester.tap(find.text(label).last);
  await tester.pump();
}

AttachmentListResult _singleItemResult(
  AttachmentListQuery query, {
  required String name,
}) {
  return AttachmentListResult(
    query: query,
    total: 1,
    items: [
      _attachment(
        id: name,
        name: name,
        type: AttachmentTypeCatalog.other,
        sizeBytes: 1024,
      ),
    ],
  );
}

void _expectContinuousSurface(WidgetTester tester, ValueKey<String> key) {
  final surface = find.byKey(key);
  expect(surface, findsOne);
  final frame = find.descendant(
    of: surface,
    matching: find.byWidgetPredicate(
      (widget) => widget is Container && widget.foregroundDecoration != null,
    ),
  );
  expect(frame, findsOne);
  final container = tester.widget<Container>(frame);
  expect(container.clipBehavior, Clip.antiAlias);
  expect(container.foregroundDecoration, isA<BoxDecoration>());
  expect((container.decoration! as BoxDecoration).color, Colors.white);
}

Future<void> _pumpAttachmentPage(
  WidgetTester tester, {
  required Size size,
  AttachmentOverviewSnapshot? overviewSnapshot,
  AttachmentCenterSnapshot Function(AttachmentListQuery query)? snapshotFactory,
  Future<AttachmentListResult> Function(AttachmentListQuery query)? listFactory,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        packageSessionControllerProvider.overrideWith(
          (ref) => _PreviewPackageSessionController('/preview.populationpkg'),
        ),
        currentWriteContextProvider.overrideWithValue(_PreviewWriteContext()),
        attachmentOverviewProvider.overrideWith((ref) async {
          if (overviewSnapshot != null) return overviewSnapshot;
          final snapshot = _snapshot(const AttachmentListQuery());
          return AttachmentOverviewSnapshot(
            stats: snapshot.stats,
            missingProofIssues: snapshot.missingProofIssues,
          );
        }),
        attachmentListProvider.overrideWith((ref) async {
          final query = ref.watch(attachmentListQueryProvider);
          if (listFactory != null) return listFactory(query);
          return (snapshotFactory?.call(query) ?? _snapshot(query)).result;
        }),
      ],
      child: MaterialApp(
        theme: ThemeData(
          useMaterial3: true,
          colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF264D3B))
              .copyWith(
                primary: const Color(0xFF264D3B),
                secondary: const Color(0xFF2F6F9F),
                surface: const Color(0xFFF7F8F4),
                surfaceContainerLowest: Colors.white,
                surfaceContainerLow: const Color(0xFFFDFDF9),
                outlineVariant: const Color(0xFFD8DED5),
                error: const Color(0xFFA94438),
              ),
          scaffoldBackgroundColor: const Color(0xFFF7F8F4),
          visualDensity: VisualDensity.compact,
        ),
        home: const Scaffold(body: AttachmentsPage()),
      ),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 100));
}

class _PreviewPackageSessionController extends PackageSessionController {
  _PreviewPackageSessionController(String packagePath)
    : super(DataPackageStore()) {
    state = PackageSessionState(
      packageId: 'preview-package',
      packagePath: packagePath,
      userId: 'preview-user',
      userDisplayName: '档案管理员',
    );
  }
}

class _PreviewWriteContext implements WriteContext {
  @override
  AppDatabase get database => throw UnsupportedError('Preview only');

  @override
  Uint8List get hmacKey => Uint8List(32);

  @override
  String get replicaId => 'preview-replica';

  @override
  String get userId => 'preview-user';
}

AttachmentCenterSnapshot _snapshot(AttachmentListQuery query) {
  final items = <AttachmentSummary>[
    _attachment(
      id: 'a1',
      name: '刘低保_低保审批表_2026.pdf',
      type: AttachmentTypeCatalog.dibaoProof,
      sizeBytes: 2450000,
      linkLabel: '刘低保 · 塘河村',
    ),
    _attachment(
      id: 'a2',
      name: '塘河村_TH-001_户口簿首页.jpg',
      type: AttachmentTypeCatalog.householdRegister,
      sizeBytes: 1860000,
      linkLabel: '户号 TH-001 · 户主刘低保',
      objectType: AttachmentObjectType.household,
    ),
    _attachment(
      id: 'a3',
      name: '残疾证扫描件.png',
      type: AttachmentTypeCatalog.disabilityProof,
      sizeBytes: 980000,
      linkLabel: '陈兰 · 新桥村',
    ),
    _attachment(
      id: 'a4',
      name: '待归档的医保凭证.pdf',
      type: AttachmentTypeCatalog.medicalProof,
      sizeBytes: 725000,
    ),
  ];
  return AttachmentCenterSnapshot(
    stats: const AttachmentStats(
      totalCount: 48,
      activeCount: 43,
      voidedCount: 3,
      deletedCount: 2,
      unlinkedCount: 4,
      missingFileCount: 1,
      missingProofCount: 3,
      totalSizeBytes: 287309824,
    ),
    result: AttachmentListResult(query: query, total: 4, items: items),
    missingProofIssues: const [
      AttachmentMissingProofIssue(
        personId: 'p1',
        personName: '王海平',
        villageName: '塘河村',
        issueType: AttachmentTypeCatalog.dibaoProof,
        issueLabel: '低保证明',
      ),
      AttachmentMissingProofIssue(
        personId: 'p2',
        personName: '赵建国',
        villageName: '新桥村',
        issueType: AttachmentTypeCatalog.disabilityProof,
        issueLabel: '残疾证明',
      ),
      AttachmentMissingProofIssue(
        personId: 'p3',
        personName: '孙桂芳',
        villageName: '东山村',
        issueType: AttachmentTypeCatalog.dibaoProof,
        issueLabel: '低保证明',
      ),
    ],
  );
}

AttachmentSummary _attachment({
  required String id,
  required String name,
  required String type,
  required int sizeBytes,
  String? linkLabel,
  String objectType = AttachmentObjectType.person,
}) {
  return AttachmentSummary(
    id: id,
    originalName: name,
    attachmentType: type,
    mimeType: 'application/pdf',
    sizeBytes: sizeBytes,
    contentHmac: 'content-$id',
    encryptedDigest: 'encrypted-$id',
    storagePath: 'attachments/$id.attachment',
    status: AttachmentStatus.active,
    createdAt: DateTime.utc(2026, 7, 28, 8, 30),
    createdBy: '档案员小陈',
    links: linkLabel == null
        ? const []
        : [
            AttachmentLinkSummary(
              id: 'link-$id',
              attachmentId: id,
              objectType: objectType,
              objectId: 'object-$id',
              linkType: type,
              status: 'active',
              createdAt: DateTime.utc(2026, 7, 28, 8, 30),
              objectLabel: linkLabel,
            ),
          ],
    fileExists: true,
    integrityStatus: 'available',
  );
}
