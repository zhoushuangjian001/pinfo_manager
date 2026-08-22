import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../application/audit/audit_models.dart';
import '../../application/audit/audit_service.dart';
import '../shared/app_notifications.dart';
import '../shared/page_layout/workbench_page_scaffold.dart';

class AuditPage extends ConsumerStatefulWidget {
  const AuditPage({super.key});

  @override
  ConsumerState<AuditPage> createState() => _AuditPageState();
}

class _AuditPageState extends ConsumerState<AuditPage> {
  final _keywordController = TextEditingController();
  final _accountController = TextEditingController();

  String _category = AuditLogCategory.all;
  String? _keyword;
  String? _account;
  String? _objectType;
  DateTimeRange? _dateRange;
  int _limit = 80;
  int _page = 1;
  int _pageSize = 10;
  bool _showAdvanced = false;
  bool _isExporting = false;

  AuditQuery get _query => AuditQuery(
    category: _category,
    keyword: _keyword,
    account: _account,
    objectType: _objectType,
    startedAt: _dateRange?.start,
    endedAt: _dateRange == null
        ? null
        : DateTime(
            _dateRange!.end.year,
            _dateRange!.end.month,
            _dateRange!.end.day,
            23,
            59,
            59,
            999,
          ),
    limit: _limit,
  );

  int get _activeFilterCount => [
    _account,
    _objectType,
    _dateRange,
  ].where((value) => value != null).length;

  @override
  void dispose() {
    _keywordController.dispose();
    _accountController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final query = _query;
    final report = ref.watch(auditReportProvider(query));
    final summary = ref.watch(auditSummaryProvider);
    final currentReport = report.asData?.value;

    return WorkbenchPageScaffold(
      title: '审计日志',
      description: '集中核查账号操作、字段变更、数据导出和同步会话，保留可验证的追溯证据。',
      type: WorkbenchPageType.workflow,
      parentLabel: '数据管理',
      onBack: () => context.go('/app/data'),
      backTooltip: '返回数据管理',
      backButtonKey: const Key('audit-back-button'),
      secondaryActions: [
        IconButton(
          key: const Key('audit-export-button'),
          onPressed: currentReport == null || _isExporting
              ? null
              : () => _exportReport(currentReport),
          tooltip: _isExporting ? '正在导出审计记录' : '导出当前审计结果',
          icon: _isExporting
              ? const SizedBox.square(
                  dimension: 17,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.download_rounded, size: 19),
          style: _headerActionStyle(context),
        ),
        IconButton(
          key: const Key('audit-refresh-button'),
          onPressed: report.isLoading || summary.isLoading
              ? null
              : () {
                  ref.invalidate(auditSummaryProvider);
                  ref.invalidate(auditReportProvider(query));
                },
          tooltip: report.isRefreshing || summary.isRefreshing
              ? '正在刷新审计日志'
              : '刷新审计日志',
          icon: const Icon(Icons.refresh_rounded, size: 19),
          style: _headerActionStyle(context),
        ),
      ],
      children: [
        summary.when(
          data: (data) => _AuditSummaryLedger(summary: data),
          loading: () => const _AuditSummaryLoadingView(),
          error: (error, stackTrace) => _AuditSummaryErrorView(
            error: error,
            onRetry: () => ref.invalidate(auditSummaryProvider),
          ),
        ),
        const SizedBox(height: 16),
        _AuditFilterPanel(
          category: _category,
          keywordController: _keywordController,
          accountController: _accountController,
          objectType: _objectType,
          dateRange: _dateRange,
          limit: _limit,
          showAdvanced: _showAdvanced,
          activeFilterCount: _activeFilterCount,
          onCategoryChanged: (value) => setState(() {
            _category = value;
            _page = 1;
          }),
          onObjectTypeChanged: (value) => setState(() {
            _objectType = value;
            _page = 1;
          }),
          onLimitChanged: (value) => setState(() {
            _limit = value;
            _page = 1;
          }),
          onToggleAdvanced: () =>
              setState(() => _showAdvanced = !_showAdvanced),
          onPickDate: _pickDateRange,
          onClearDate: () => setState(() {
            _dateRange = null;
            _page = 1;
          }),
          onApply: _applyFilters,
          onReset: _resetFilters,
        ),
        const SizedBox(height: 16),
        report.when(
          data: (data) => _AuditReportView(
            report: data,
            page: _page,
            pageSize: _pageSize,
            onPageChanged: (value) => setState(() => _page = value),
            onPageSizeChanged: (value) => setState(() {
              _pageSize = value;
              _page = 1;
            }),
          ),
          loading: () => const _AuditLoadingView(),
          error: (error, stackTrace) => _AuditErrorView(
            error: error,
            onRetry: () => ref.invalidate(auditReportProvider(query)),
          ),
        ),
      ],
    );
  }

  ButtonStyle _headerActionStyle(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return IconButton.styleFrom(
      fixedSize: const Size.square(40),
      minimumSize: const Size.square(40),
      maximumSize: const Size.square(40),
      padding: EdgeInsets.zero,
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      foregroundColor: colors.primary,
      backgroundColor: colors.surfaceContainerLow,
      disabledBackgroundColor: colors.surfaceContainerLow,
      side: BorderSide(color: colors.outlineVariant),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(7)),
    );
  }

  void _applyFilters() {
    setState(() {
      _keyword = _clean(_keywordController.text);
      _account = _clean(_accountController.text);
      _page = 1;
    });
  }

  void _resetFilters() {
    _keywordController.clear();
    _accountController.clear();
    setState(() {
      _category = AuditLogCategory.all;
      _keyword = null;
      _account = null;
      _objectType = null;
      _dateRange = null;
      _limit = 80;
      _page = 1;
    });
  }

  Future<void> _pickDateRange() async {
    final now = DateTime.now();
    final range = await showDialog<DateTimeRange>(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.28),
      builder: (dialogContext) => _AuditDateRangeDialog(
        firstDate: DateTime(2000),
        lastDate: DateTime(now.year + 2, 12, 31),
        initialRange: _dateRange,
      ),
    );
    if (range != null && mounted) {
      setState(() {
        _dateRange = range;
        _page = 1;
      });
    }
  }

  Future<void> _exportReport(AuditReport report) async {
    final outputPath = await FilePicker.saveFile(
      dialogTitle: '导出审计记录',
      fileName: 'audit_${_compactDate(DateTime.now())}.csv',
      type: FileType.custom,
      allowedExtensions: const ['csv'],
    );
    if (outputPath == null || !mounted) return;
    setState(() => _isExporting = true);
    try {
      final records = _timelineRecords(report);
      final rows = <List<String>>[
        ['时间', '记录来源', '账号', '操作', '对象', '批次或会话', '摘要', '证据ID'],
        for (final record in records)
          [
            _formatDateTime(record.time.toLocal()),
            record.kindLabel,
            record.actor,
            record.title,
            record.objectLabel,
            record.batchId ?? '',
            record.summary,
            record.eventId,
          ],
      ];
      final csv = rows.map((row) => row.map(_csvCell).join(',')).join('\r\n');
      await File(outputPath).writeAsString('\uFEFF$csv', flush: true);
      if (mounted) {
        AppNotifications.success('已导出 ${records.length} 条审计记录。');
      }
    } catch (error) {
      if (mounted) {
        AppNotifications.error('导出失败：$error');
      }
    } finally {
      if (mounted) setState(() => _isExporting = false);
    }
  }
}

class _AuditFilterPanel extends StatelessWidget {
  const _AuditFilterPanel({
    required this.category,
    required this.keywordController,
    required this.accountController,
    required this.objectType,
    required this.dateRange,
    required this.limit,
    required this.showAdvanced,
    required this.activeFilterCount,
    required this.onCategoryChanged,
    required this.onObjectTypeChanged,
    required this.onLimitChanged,
    required this.onToggleAdvanced,
    required this.onPickDate,
    required this.onClearDate,
    required this.onApply,
    required this.onReset,
  });

  final String category;
  final TextEditingController keywordController;
  final TextEditingController accountController;
  final String? objectType;
  final DateTimeRange? dateRange;
  final int limit;
  final bool showAdvanced;
  final int activeFilterCount;
  final ValueChanged<String> onCategoryChanged;
  final ValueChanged<String?> onObjectTypeChanged;
  final ValueChanged<int> onLimitChanged;
  final VoidCallback onToggleAdvanced;
  final VoidCallback onPickDate;
  final VoidCallback onClearDate;
  final VoidCallback onApply;
  final VoidCallback onReset;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return DecoratedBox(
      key: const Key('audit-filter-panel'),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLowest,
        border: Border.all(color: colors.outlineVariant),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(14, 14, 14, 10),
            child: SegmentedButton<String>(
              key: const Key('audit-category-segments'),
              showSelectedIcon: false,
              style: ButtonStyle(
                foregroundColor: WidgetStateProperty.resolveWith(
                  (states) => states.contains(WidgetState.selected)
                      ? colors.primary
                      : _AuditTone.muted,
                ),
                backgroundColor: WidgetStateProperty.resolveWith(
                  (states) => states.contains(WidgetState.selected)
                      ? _AuditTone.primarySoft
                      : colors.surfaceContainerLowest,
                ),
                side: WidgetStatePropertyAll(
                  BorderSide(color: colors.outlineVariant),
                ),
              ),
              segments: [
                for (final value in AuditLogCategory.values)
                  ButtonSegment(
                    value: value,
                    label: Text(AuditLogCategory.label(value)),
                    icon: Icon(_categoryIcon(value), size: 17),
                  ),
              ],
              selected: {category},
              onSelectionChanged: (values) => onCategoryChanged(values.first),
            ),
          ),
          Divider(color: colors.outlineVariant),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
            child: Column(
              children: [
                LayoutBuilder(
                  builder: (context, constraints) {
                    final search = SizedBox(
                      height: _AuditLayout.controlHeight,
                      child: TextField(
                        key: const Key('audit-keyword-field'),
                        controller: keywordController,
                        decoration: const InputDecoration(
                          hintText: '搜索审计内容',
                          hintStyle: TextStyle(color: _AuditTone.placeholder),
                          isDense: true,
                          visualDensity: VisualDensity.standard,
                          constraints: BoxConstraints.tightFor(
                            height: _AuditLayout.controlHeight,
                          ),
                          contentPadding: EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 8,
                          ),
                          prefixIcon: Icon(Icons.search_rounded, size: 18),
                          prefixIconConstraints: BoxConstraints.tightFor(
                            width: 36,
                            height: 36,
                          ),
                        ),
                        onSubmitted: (_) => onApply(),
                      ),
                    );
                    final actions = Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        SizedBox(
                          height: _AuditLayout.controlHeight,
                          child: OutlinedButton.icon(
                            key: const Key('audit-advanced-button'),
                            onPressed: onToggleAdvanced,
                            icon: Icon(
                              showAdvanced
                                  ? Icons.expand_less_rounded
                                  : Icons.tune_rounded,
                              size: 18,
                            ),
                            label: Text(
                              activeFilterCount == 0
                                  ? '精确筛选'
                                  : '精确筛选 $activeFilterCount',
                            ),
                            style: OutlinedButton.styleFrom(
                              minimumSize: Size.zero,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                              ),
                              foregroundColor: colors.primary,
                              side: BorderSide(color: colors.outlineVariant),
                              visualDensity: VisualDensity.compact,
                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                              alignment: Alignment.center,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(8),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        SizedBox(
                          height: _AuditLayout.controlHeight,
                          child: FilledButton.icon(
                            key: const Key('audit-search-button'),
                            onPressed: onApply,
                            icon: const Icon(
                              Icons.manage_search_rounded,
                              size: 18,
                            ),
                            label: const Text('查询'),
                            style: FilledButton.styleFrom(
                              minimumSize: Size.zero,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 16,
                              ),
                              backgroundColor: colors.primary,
                              visualDensity: VisualDensity.compact,
                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                              alignment: Alignment.center,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(8),
                              ),
                            ),
                          ),
                        ),
                      ],
                    );
                    if (constraints.maxWidth < 640) {
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          search,
                          const SizedBox(height: 10),
                          Align(
                            alignment: Alignment.centerRight,
                            child: actions,
                          ),
                        ],
                      );
                    }
                    return Row(
                      children: [
                        Expanded(child: search),
                        const SizedBox(width: 10),
                        actions,
                      ],
                    );
                  },
                ),
                AnimatedCrossFade(
                  firstChild: const SizedBox.shrink(),
                  secondChild: Padding(
                    padding: const EdgeInsets.only(top: 10),
                    child: _AdvancedFilters(
                      accountController: accountController,
                      objectType: objectType,
                      dateRange: dateRange,
                      limit: limit,
                      onObjectTypeChanged: onObjectTypeChanged,
                      onLimitChanged: onLimitChanged,
                      onPickDate: onPickDate,
                      onClearDate: onClearDate,
                      onApply: onApply,
                      onReset: onReset,
                    ),
                  ),
                  crossFadeState: showAdvanced
                      ? CrossFadeState.showSecond
                      : CrossFadeState.showFirst,
                  duration: const Duration(milliseconds: 180),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _AdvancedFilters extends StatelessWidget {
  const _AdvancedFilters({
    required this.accountController,
    required this.objectType,
    required this.dateRange,
    required this.limit,
    required this.onObjectTypeChanged,
    required this.onLimitChanged,
    required this.onPickDate,
    required this.onClearDate,
    required this.onApply,
    required this.onReset,
  });

  final TextEditingController accountController;
  final String? objectType;
  final DateTimeRange? dateRange;
  final int limit;
  final ValueChanged<String?> onObjectTypeChanged;
  final ValueChanged<int> onLimitChanged;
  final VoidCallback onPickDate;
  final VoidCallback onClearDate;
  final VoidCallback onApply;
  final VoidCallback onReset;

  @override
  Widget build(BuildContext context) {
    final valueStyle =
        Theme.of(context).textTheme.bodyMedium ?? const TextStyle(fontSize: 14);
    final hintStyle = valueStyle.copyWith(color: _AuditTone.placeholder);
    final fields = <Widget>[
      _AuditTextField(
        key: const Key('audit-account-field'),
        controller: accountController,
        inputKey: const Key('audit-account-input'),
        borderKey: const Key('audit-account-border'),
        label: '操作账号',
        hint: '姓名或用户名',
        style: valueStyle,
        hintStyle: hintStyle,
        onSubmitted: (_) => onApply(),
      ),
      _AuditDropdownField<String?>(
        key: const Key('audit-object-type-field'),
        value: objectType,
        label: '操作对象',
        hint: '全部对象',
        style: valueStyle,
        arrowKey: const Key('audit-object-type-arrow'),
        items: [
          const DropdownMenuItem(value: null, child: Text('全部对象')),
          for (final option in _objectTypeOptions)
            DropdownMenuItem(value: option.value, child: Text(option.label)),
        ],
        onChanged: onObjectTypeChanged,
      ),
      _DateRangeField(
        range: dateRange,
        onPick: onPickDate,
        onClear: onClearDate,
      ),
      _AuditDropdownField<int>(
        key: const Key('audit-limit-field'),
        value: limit,
        label: '最多显示',
        style: valueStyle,
        arrowKey: const Key('audit-limit-arrow'),
        items: const [
          DropdownMenuItem(value: 40, child: Text('40 条')),
          DropdownMenuItem(value: 80, child: Text('80 条')),
          DropdownMenuItem(value: 120, child: Text('120 条')),
          DropdownMenuItem(value: 200, child: Text('200 条')),
        ],
        onChanged: (value) {
          if (value != null) onLimitChanged(value);
        },
      ),
    ];
    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = constraints.maxWidth >= 980
            ? 4
            : constraints.maxWidth >= 620
            ? 2
            : 1;
        final fieldWidth =
            (constraints.maxWidth - 10 * (columns - 1)) / columns;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              spacing: 10,
              runSpacing: 8,
              children: [
                for (final field in fields)
                  SizedBox(
                    width: fieldWidth,
                    height: _AuditLayout.controlHeight,
                    child: field,
                  ),
              ],
            ),
            const SizedBox(height: 6),
            Align(
              alignment: Alignment.centerRight,
              child: SizedBox(
                height: _AuditLayout.controlHeight,
                child: TextButton.icon(
                  key: const Key('audit-clear-filters-button'),
                  onPressed: onReset,
                  icon: const Icon(Icons.restart_alt_rounded, size: 18),
                  label: const Text('清除全部条件'),
                  style: TextButton.styleFrom(
                    minimumSize: Size.zero,
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    alignment: Alignment.center,
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _AuditFieldShell extends StatelessWidget {
  const _AuditFieldShell({
    required this.borderKey,
    required this.label,
    required this.child,
    this.focused = false,
  });

  final Key borderKey;
  final String label;
  final Widget child;
  final bool focused;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return SizedBox(
      height: _AuditLayout.controlHeight,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned.fill(
            child: AnimatedContainer(
              key: borderKey,
              duration: const Duration(milliseconds: 120),
              padding: const EdgeInsetsDirectional.only(
                start: 12,
                top: 5,
                end: 8,
              ),
              decoration: BoxDecoration(
                color: colors.surfaceContainerLowest,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: focused ? colors.primary : colors.outlineVariant,
                  width: focused ? 1.4 : 1,
                ),
              ),
              child: child,
            ),
          ),
          PositionedDirectional(
            start: 10,
            top: -8,
            child: ColoredBox(
              color: colors.surfaceContainerLowest,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: Text(
                  label,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: focused ? colors.primary : _AuditTone.muted,
                    fontWeight: FontWeight.w500,
                    height: 1.15,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _AuditTextField extends StatefulWidget {
  const _AuditTextField({
    super.key,
    required this.controller,
    required this.inputKey,
    required this.borderKey,
    required this.label,
    required this.hint,
    required this.style,
    required this.hintStyle,
    required this.onSubmitted,
  });

  final TextEditingController controller;
  final Key inputKey;
  final Key borderKey;
  final String label;
  final String hint;
  final TextStyle style;
  final TextStyle hintStyle;
  final ValueChanged<String> onSubmitted;

  @override
  State<_AuditTextField> createState() => _AuditTextFieldState();
}

class _AuditTextFieldState extends State<_AuditTextField> {
  final _focusNode = FocusNode();
  bool _focused = false;

  @override
  void initState() {
    super.initState();
    _focusNode.addListener(_handleFocusChange);
  }

  @override
  void dispose() {
    _focusNode
      ..removeListener(_handleFocusChange)
      ..dispose();
    super.dispose();
  }

  void _handleFocusChange() {
    if (_focused == _focusNode.hasFocus) return;
    setState(() => _focused = _focusNode.hasFocus);
  }

  @override
  Widget build(BuildContext context) {
    return _AuditFieldShell(
      borderKey: widget.borderKey,
      label: widget.label,
      focused: _focused,
      child: Align(
        alignment: const AlignmentDirectional(-1, 0.35),
        child: TextField(
          key: widget.inputKey,
          controller: widget.controller,
          focusNode: _focusNode,
          style: widget.style,
          decoration: InputDecoration(
            hintText: widget.hint,
            hintStyle: widget.hintStyle,
            isCollapsed: true,
            filled: false,
            border: InputBorder.none,
            enabledBorder: InputBorder.none,
            focusedBorder: InputBorder.none,
            disabledBorder: InputBorder.none,
            errorBorder: InputBorder.none,
            focusedErrorBorder: InputBorder.none,
            contentPadding: EdgeInsets.zero,
          ),
          onSubmitted: widget.onSubmitted,
        ),
      ),
    );
  }
}

class _AuditDropdownField<T> extends StatefulWidget {
  const _AuditDropdownField({
    super.key,
    required this.value,
    required this.label,
    required this.style,
    required this.arrowKey,
    required this.items,
    required this.onChanged,
    this.hint,
  });

  final T? value;
  final String label;
  final String? hint;
  final TextStyle style;
  final Key arrowKey;
  final List<DropdownMenuItem<T>> items;
  final ValueChanged<T?> onChanged;

  @override
  State<_AuditDropdownField<T>> createState() => _AuditDropdownFieldState<T>();
}

class _AuditDropdownFieldState<T> extends State<_AuditDropdownField<T>> {
  final _focusNode = FocusNode();
  bool _focused = false;

  @override
  void initState() {
    super.initState();
    _focusNode.addListener(_handleFocusChange);
  }

  @override
  void dispose() {
    _focusNode
      ..removeListener(_handleFocusChange)
      ..dispose();
    super.dispose();
  }

  void _handleFocusChange() {
    if (_focused == _focusNode.hasFocus) return;
    setState(() => _focused = _focusNode.hasFocus);
  }

  @override
  Widget build(BuildContext context) {
    return _AuditFieldShell(
      borderKey: ValueKey('audit-dropdown-border-${widget.label}'),
      label: widget.label,
      focused: _focused,
      child: DropdownButtonHideUnderline(
        child: DropdownButton<T>(
          value: widget.value,
          hint: widget.hint == null
              ? null
              : Text(widget.hint!, style: widget.style),
          focusNode: _focusNode,
          focusColor: Colors.transparent,
          isDense: true,
          isExpanded: true,
          alignment: AlignmentDirectional.centerStart,
          style: widget.style,
          borderRadius: BorderRadius.circular(8),
          menuMaxHeight: 360,
          icon: Icon(
            Icons.arrow_drop_down_rounded,
            key: widget.arrowKey,
            size: 20,
          ),
          items: widget.items,
          onChanged: widget.onChanged,
        ),
      ),
    );
  }
}

class _DateRangeField extends StatelessWidget {
  const _DateRangeField({
    required this.range,
    required this.onPick,
    required this.onClear,
  });

  final DateTimeRange? range;
  final VoidCallback onPick;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final valueStyle =
        Theme.of(context).textTheme.bodyMedium ?? const TextStyle(fontSize: 14);
    final text = range == null
        ? '全部日期'
        : '${_formatDate(range!.start)} 至 ${_formatDate(range!.end)}';
    return Semantics(
      button: true,
      label: '操作日期，$text',
      child: InkWell(
        key: const Key('audit-date-field'),
        onTap: onPick,
        borderRadius: BorderRadius.circular(8),
        child: _AuditFieldShell(
          borderKey: const Key('audit-date-border'),
          label: '操作日期',
          child: Row(
            children: [
              Expanded(
                child: Text(
                  text,
                  key: const Key('audit-date-value'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: valueStyle,
                ),
              ),
              SizedBox(
                width: 28,
                height: 32,
                child: range == null
                    ? const Icon(
                        Icons.arrow_drop_down_rounded,
                        key: Key('audit-date-arrow'),
                        size: 20,
                      )
                    : IconButton(
                        tooltip: '清除日期',
                        onPressed: onClear,
                        padding: EdgeInsets.zero,
                        iconSize: 18,
                        icon: const Icon(Icons.close_rounded),
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

enum _AuditDateEndpoint { start, end }

class _AuditDateRangeDialog extends StatefulWidget {
  const _AuditDateRangeDialog({
    required this.firstDate,
    required this.lastDate,
    required this.initialRange,
  });

  final DateTime firstDate;
  final DateTime lastDate;
  final DateTimeRange? initialRange;

  @override
  State<_AuditDateRangeDialog> createState() => _AuditDateRangeDialogState();
}

class _AuditDateRangeDialogState extends State<_AuditDateRangeDialog> {
  DateTime? _startDate;
  DateTime? _endDate;
  _AuditDateEndpoint _activeEndpoint = _AuditDateEndpoint.start;

  @override
  void initState() {
    super.initState();
    _startDate = widget.initialRange?.start;
    _endDate = widget.initialRange?.end;
    if (_startDate != null) _activeEndpoint = _AuditDateEndpoint.end;
  }

  DateTime get _calendarDate {
    final candidate = _activeEndpoint == _AuditDateEndpoint.start
        ? _startDate ?? _endDate
        : _endDate ?? _startDate;
    return _clampDate(candidate ?? DateUtils.dateOnly(DateTime.now()));
  }

  DateTime _clampDate(DateTime date) {
    if (date.isBefore(widget.firstDate)) return widget.firstDate;
    if (date.isAfter(widget.lastDate)) return widget.lastDate;
    return DateUtils.dateOnly(date);
  }

  void _selectDate(DateTime date) {
    final selected = DateUtils.dateOnly(date);
    setState(() {
      if (_activeEndpoint == _AuditDateEndpoint.start) {
        _startDate = selected;
        if (_endDate != null && selected.isAfter(_endDate!)) {
          _endDate = null;
        }
        _activeEndpoint = _AuditDateEndpoint.end;
        return;
      }
      if (_startDate == null || selected.isBefore(_startDate!)) {
        _startDate = selected;
        _endDate = null;
        _activeEndpoint = _AuditDateEndpoint.end;
      } else {
        _endDate = selected;
      }
    });
  }

  void _selectQuickRange(int days) {
    final today = _clampDate(DateUtils.dateOnly(DateTime.now()));
    final start = _clampDate(today.subtract(Duration(days: days - 1)));
    setState(() {
      _startDate = start;
      _endDate = today;
      _activeEndpoint = _AuditDateEndpoint.end;
    });
  }

  void _selectCurrentMonth() {
    final today = _clampDate(DateUtils.dateOnly(DateTime.now()));
    setState(() {
      _startDate = _clampDate(DateTime(today.year, today.month));
      _endDate = today;
      _activeEndpoint = _AuditDateEndpoint.end;
    });
  }

  void _apply() {
    if (_startDate == null || _endDate == null) return;
    Navigator.of(
      context,
    ).pop(DateTimeRange(start: _startDate!, end: _endDate!));
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final datePickerTheme = DatePickerThemeData(
      backgroundColor: colors.surfaceContainerLowest,
      surfaceTintColor: Colors.transparent,
      dividerColor: colors.outlineVariant,
      weekdayStyle: Theme.of(context).textTheme.bodySmall?.copyWith(
        color: _AuditTone.muted,
        fontWeight: FontWeight.w600,
      ),
      dayShape: WidgetStatePropertyAll(
        RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
      ),
      todayBorder: BorderSide(color: colors.primary),
      todayBackgroundColor: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.selected)
            ? colors.primary
            : colors.surfaceContainerLowest,
      ),
      todayForegroundColor: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.selected)
            ? colors.onPrimary
            : colors.primary,
      ),
      dayBackgroundColor: WidgetStateProperty.resolveWith(
        (states) =>
            states.contains(WidgetState.selected) ? colors.primary : null,
      ),
      dayForegroundColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.selected)) return colors.onPrimary;
        if (states.contains(WidgetState.disabled)) {
          return _AuditTone.muted.withValues(alpha: 0.45);
        }
        return _AuditTone.ink;
      }),
    );
    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
      backgroundColor: colors.surfaceContainerLowest,
      surfaceTintColor: Colors.transparent,
      elevation: 12,
      shadowColor: Colors.black.withValues(alpha: 0.18),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(8),
        side: BorderSide(color: colors.outlineVariant),
      ),
      clipBehavior: Clip.antiAlias,
      child: SizedBox(
        key: const Key('audit-date-range-dialog'),
        width: _AuditLayout.datePickerDialogWidth,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _AuditDateDialogHeader(onClose: () => Navigator.of(context).pop()),
            Divider(height: 1, color: colors.outlineVariant),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 18, 20, 16),
              child: Column(
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: _AuditDateEndpointField(
                          key: const Key('audit-date-start-field'),
                          label: '开始日期',
                          date: _startDate,
                          selected: _activeEndpoint == _AuditDateEndpoint.start,
                          onTap: () => setState(
                            () => _activeEndpoint = _AuditDateEndpoint.start,
                          ),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        child: Icon(
                          Icons.arrow_forward_rounded,
                          size: 18,
                          color: colors.outline,
                        ),
                      ),
                      Expanded(
                        child: _AuditDateEndpointField(
                          key: const Key('audit-date-end-field'),
                          label: '结束日期',
                          date: _endDate,
                          selected: _activeEndpoint == _AuditDateEndpoint.end,
                          onTap: () => setState(
                            () => _activeEndpoint = _AuditDateEndpoint.end,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        _AuditQuickDateButton(
                          label: '今天',
                          onPressed: () => _selectQuickRange(1),
                        ),
                        _AuditQuickDateButton(
                          label: '近 7 天',
                          onPressed: () => _selectQuickRange(7),
                        ),
                        _AuditQuickDateButton(
                          label: '近 30 天',
                          onPressed: () => _selectQuickRange(30),
                        ),
                        _AuditQuickDateButton(
                          label: '本月',
                          onPressed: _selectCurrentMonth,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                  SizedBox(
                    height: 360,
                    child: DatePickerTheme(
                      data: datePickerTheme,
                      child: CalendarDatePicker(
                        key: ValueKey(
                          'audit-calendar-${_activeEndpoint.name}-${_calendarDate.millisecondsSinceEpoch}',
                        ),
                        initialDate: _calendarDate,
                        firstDate: widget.firstDate,
                        lastDate: widget.lastDate,
                        onDateChanged: _selectDate,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Divider(height: 1, color: colors.outlineVariant),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('取消'),
                  ),
                  const SizedBox(width: 8),
                  FilledButton(
                    key: const Key('audit-date-apply-button'),
                    onPressed: _startDate != null && _endDate != null
                        ? _apply
                        : null,
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(88, 40),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    child: const Text('应用'),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _AuditDateDialogHeader extends StatelessWidget {
  const _AuditDateDialogHeader({required this.onClose});

  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return ColoredBox(
      color: _AuditTone.headerFill,
      child: SizedBox(
        height: 64,
        child: Padding(
          padding: const EdgeInsetsDirectional.only(start: 20, end: 8),
          child: Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: _AuditTone.primarySoft,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Icon(
                  Icons.date_range_outlined,
                  size: 18,
                  color: colors.primary,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  '选择操作日期',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    color: _AuditTone.ink,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              IconButton(
                tooltip: '关闭',
                onPressed: onClose,
                icon: const Icon(Icons.close_rounded, size: 20),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AuditDateEndpointField extends StatelessWidget {
  const _AuditDateEndpointField({
    super.key,
    required this.label,
    required this.date,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final DateTime? date;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(7),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 140),
        height: 58,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(
          color: selected
              ? _AuditTone.primarySoft
              : colors.surfaceContainerLowest,
          borderRadius: BorderRadius.circular(7),
          border: Border.all(
            color: selected ? colors.primary : colors.outlineVariant,
            width: selected ? 1.4 : 1,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              label,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: selected ? colors.primary : _AuditTone.muted,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              date == null ? '请选择' : _formatDate(date!),
              key: ValueKey('audit-date-value-$label'),
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: date == null ? _AuditTone.placeholder : _AuditTone.ink,
                fontWeight: FontWeight.w600,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _AuditQuickDateButton extends StatelessWidget {
  const _AuditQuickDateButton({required this.label, required this.onPressed});

  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return OutlinedButton(
      onPressed: onPressed,
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(0, 32),
        padding: const EdgeInsets.symmetric(horizontal: 11),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        visualDensity: VisualDensity.compact,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
      ),
      child: Text(label),
    );
  }
}

class _AuditReportView extends StatelessWidget {
  const _AuditReportView({
    required this.report,
    required this.page,
    required this.pageSize,
    required this.onPageChanged,
    required this.onPageSizeChanged,
  });

  final AuditReport report;
  final int page;
  final int pageSize;
  final ValueChanged<int> onPageChanged;
  final ValueChanged<int> onPageSizeChanged;

  @override
  Widget build(BuildContext context) {
    final records = _timelineRecords(report);
    return _AuditTimeline(
      records: records,
      query: report.query,
      page: page,
      pageSize: pageSize,
      onPageChanged: onPageChanged,
      onPageSizeChanged: onPageSizeChanged,
    );
  }
}

class _AuditSummaryLedger extends StatelessWidget {
  const _AuditSummaryLedger({required this.summary});

  final AuditSummary summary;

  @override
  Widget build(BuildContext context) {
    final metrics = [
      _SummaryMetric(
        category: AuditLogCategory.all,
        label: '证据总量',
        value: summary.evidenceCount,
        icon: Icons.inventory_2_outlined,
        color: _AuditTone.primary,
      ),
      _SummaryMetric(
        category: AuditLogCategory.security,
        label: '安全事件',
        value: summary.securityCount,
        icon: Icons.shield_outlined,
        color: _AuditTone.security,
      ),
      _SummaryMetric(
        category: AuditLogCategory.business,
        label: '业务操作',
        value: summary.businessCount,
        icon: Icons.edit_note_rounded,
        color: _AuditTone.primary,
      ),
      _SummaryMetric(
        category: AuditLogCategory.change,
        label: '字段变更',
        value: summary.changeCount,
        icon: Icons.difference_outlined,
        color: _AuditTone.primary,
      ),
      _SummaryMetric(
        category: AuditLogCategory.export,
        label: '导出记录',
        value: summary.exportCount,
        icon: Icons.file_download_outlined,
        color: _AuditTone.primary,
      ),
      _SummaryMetric(
        category: AuditLogCategory.sync,
        label: '同步会话',
        value: summary.syncCount,
        icon: Icons.sync_alt_rounded,
        color: _AuditTone.primary,
      ),
    ];
    final colors = Theme.of(context).colorScheme;
    return Container(
      key: const Key('audit-summary-ledger'),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: colors.surfaceContainerLowest,
        border: Border.all(color: colors.outlineVariant),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 11, 14, 10),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    '数据包累计',
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                _IntegrityStatus(summary: summary),
              ],
            ),
          ),
          Divider(color: colors.outlineVariant),
          LayoutBuilder(
            builder: (context, constraints) {
              final columns = constraints.maxWidth >= 960
                  ? 6
                  : constraints.maxWidth >= 620
                  ? 3
                  : 2;
              return GridView.builder(
                key: ValueKey('audit-summary-$columns-columns'),
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: columns,
                  mainAxisExtent: 70,
                ),
                itemCount: metrics.length,
                itemBuilder: (context, index) {
                  final metric = metrics[index];
                  final row = index ~/ columns;
                  final lastRow = (metrics.length - 1) ~/ columns;
                  return _SummaryCell(
                    metric: metric,
                    showRightBorder: index % columns != columns - 1,
                    showBottomBorder: row != lastRow,
                  );
                },
              );
            },
          ),
        ],
      ),
    );
  }
}

class _IntegrityStatus extends StatelessWidget {
  const _IntegrityStatus({required this.summary});

  final AuditSummary summary;

  @override
  Widget build(BuildContext context) {
    final isEmpty = summary.auditLogCount == 0;
    final isHealthy = summary.isChainContinuous;
    final color = isEmpty
        ? _AuditTone.muted
        : isHealthy
        ? _AuditTone.success
        : _AuditTone.security;
    final label = isEmpty
        ? '暂无哈希链'
        : isHealthy
        ? '哈希链连续'
        : '链路断裂 ${summary.brokenLinkCount} 处';
    return Semantics(
      label: '审计完整性：$label',
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            isHealthy ? Icons.verified_user_outlined : Icons.gpp_bad_outlined,
            size: 16,
            color: color,
          ),
          const SizedBox(width: 5),
          Text(
            label,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: color,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

class _SummaryCell extends StatelessWidget {
  const _SummaryCell({
    required this.metric,
    required this.showRightBorder,
    required this.showBottomBorder,
  });

  final _SummaryMetric metric;
  final bool showRightBorder;
  final bool showBottomBorder;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      key: ValueKey('audit-summary-${metric.category}'),
      decoration: BoxDecoration(
        color: Colors.transparent,
        border: Border(
          right: showRightBorder
              ? BorderSide(color: colors.outlineVariant)
              : BorderSide.none,
          bottom: showBottomBorder
              ? BorderSide(color: colors.outlineVariant)
              : BorderSide.none,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
        child: Row(
          children: [
            Icon(metric.icon, size: 19, color: metric.color),
            const SizedBox(width: 9),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _formatCount(metric.value),
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      color: metric.color,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  Text(
                    metric.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _AuditTimeline extends StatelessWidget {
  const _AuditTimeline({
    required this.records,
    required this.query,
    required this.page,
    required this.pageSize,
    required this.onPageChanged,
    required this.onPageSizeChanged,
  });

  final List<_TimelineRecord> records;
  final AuditQuery query;
  final int page;
  final int pageSize;
  final ValueChanged<int> onPageChanged;
  final ValueChanged<int> onPageSizeChanged;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final hasFilters =
        query.keyword != null ||
        query.account != null ||
        query.objectType != null ||
        query.batchId != null ||
        query.startedAt != null ||
        query.endedAt != null;
    final totalPages = records.isEmpty
        ? 1
        : (records.length + pageSize - 1) ~/ pageSize;
    final safePage = page.clamp(1, totalPages);
    final startIndex = records.isEmpty ? 0 : (safePage - 1) * pageSize;
    final endIndex = records.isEmpty
        ? 0
        : (startIndex + pageSize).clamp(0, records.length);
    final visibleRecords = records.sublist(startIndex, endIndex);
    return Container(
      key: const Key('audit-timeline'),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: colors.surfaceContainerLowest,
        border: Border.all(color: colors.outlineVariant),
        borderRadius: BorderRadius.circular(8),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final compact = constraints.maxWidth < 720;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 13,
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '记录时间线',
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                          const SizedBox(height: 2),
                          Text(
                            hasFilters ? '已按当前条件筛选，按时间倒序排列' : '最近记录，按时间倒序排列',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                    Text(
                      '共 ${_formatCount(records.length)} 条',
                      style: Theme.of(
                        context,
                      ).textTheme.labelLarge?.copyWith(color: colors.primary),
                    ),
                  ],
                ),
              ),
              Divider(color: colors.outlineVariant),
              if (records.isEmpty)
                const _EmptyTimeline()
              else ...[
                if (!compact) const _TimelineColumnHeader(),
                for (var index = 0; index < visibleRecords.length; index++) ...[
                  _TimelineRow(record: visibleRecords[index], compact: compact),
                  if (index != visibleRecords.length - 1)
                    Divider(indent: compact ? 54 : 16, endIndent: 16),
                ],
                Divider(color: colors.outlineVariant),
                _TimelinePagination(
                  currentPage: safePage,
                  totalPages: totalPages,
                  pageSize: pageSize,
                  startIndex: startIndex,
                  endIndex: endIndex,
                  totalRecords: records.length,
                  onPageChanged: onPageChanged,
                  onPageSizeChanged: onPageSizeChanged,
                ),
              ],
            ],
          );
        },
      ),
    );
  }
}

class _TimelineColumnHeader extends StatelessWidget {
  const _TimelineColumnHeader();

  static const columnGap = 16.0;
  static const detailWidth = 24.0;
  static const textSize = 14.0;
  static const subtitleTextSize = 12.0;

  static TextStyle textStyle(BuildContext context) {
    return (Theme.of(context).textTheme.labelLarge ?? const TextStyle())
        .copyWith(fontSize: textSize);
  }

  @override
  Widget build(BuildContext context) {
    final style = textStyle(
      context,
    ).copyWith(color: _AuditTone.muted, fontWeight: FontWeight.w700);
    return ColoredBox(
      color: _AuditTone.headerFill,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 7),
        child: Row(
          children: [
            Expanded(
              child: SizedBox(
                key: const Key('audit-column-account'),
                width: double.infinity,
                child: Text('操作账号', style: style),
              ),
            ),
            const SizedBox(width: columnGap),
            Expanded(
              child: SizedBox(
                key: const Key('audit-column-time'),
                width: double.infinity,
                child: Text('发生时间', style: style),
              ),
            ),
            const SizedBox(width: columnGap),
            Expanded(
              child: SizedBox(
                key: const Key('audit-column-kind'),
                width: double.infinity,
                child: Text('分类', style: style),
              ),
            ),
            const SizedBox(width: columnGap),
            Expanded(
              child: SizedBox(
                key: const Key('audit-column-content'),
                width: double.infinity,
                child: Text('事件内容', style: style),
              ),
            ),
            const SizedBox(width: detailWidth),
          ],
        ),
      ),
    );
  }
}

class _TimelineRow extends StatelessWidget {
  const _TimelineRow({required this.record, required this.compact});

  final _TimelineRecord record;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      key: ValueKey('audit-record-${record.eventId}'),
      onTap: () => _showRecordDetail(context, record),
      child: ConstrainedBox(
        constraints: BoxConstraints(minHeight: compact ? 82 : 68),
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: compact ? 12 : 16,
            vertical: compact ? 10 : 8,
          ),
          child: compact
              ? _CompactRecordContent(record: record)
              : _DesktopRecordContent(record: record),
        ),
      ),
    );
  }
}

class _DesktopRecordContent extends StatelessWidget {
  const _DesktopRecordContent({required this.record});

  final _TimelineRecord record;

  @override
  Widget build(BuildContext context) {
    final textStyle = _TimelineColumnHeader.textStyle(context);
    return Row(
      children: [
        Expanded(
          child: Text(
            record.actor,
            key: ValueKey('audit-record-account-${record.eventId}'),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: textStyle.copyWith(
              color: _AuditTone.ink,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        const SizedBox(width: _TimelineColumnHeader.columnGap),
        Expanded(
          child: Text(
            _formatDateTime(record.time.toLocal()),
            key: ValueKey('audit-record-time-${record.eventId}'),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: textStyle.copyWith(
              color: _AuditTone.ink,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ),
        const SizedBox(width: _TimelineColumnHeader.columnGap),
        Expanded(
          child: Align(
            key: ValueKey('audit-record-kind-${record.eventId}'),
            alignment: Alignment.centerLeft,
            child: _RecordKindLabel(record: record, textStyle: textStyle),
          ),
        ),
        const SizedBox(width: _TimelineColumnHeader.columnGap),
        Expanded(
          child: _RecordSummary(record: record, textStyle: textStyle),
        ),
        SizedBox(
          key: ValueKey('audit-record-detail-${record.eventId}'),
          width: _TimelineColumnHeader.detailWidth,
          child: const Icon(
            Icons.chevron_right_rounded,
            size: 19,
            color: _AuditTone.muted,
          ),
        ),
      ],
    );
  }
}

class _CompactRecordContent extends StatelessWidget {
  const _CompactRecordContent({required this.record});

  final _TimelineRecord record;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _RecordIcon(record: record),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      record.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: _AuditTone.ink,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  _RecordKindLabel(record: record),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                record.summary,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(
                  context,
                ).textTheme.bodySmall?.copyWith(height: 1.35),
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 10,
                runSpacing: 4,
                children: [
                  _InlineMeta(
                    icon: Icons.schedule_rounded,
                    text: _formatCompactDateTime(record.time.toLocal()),
                  ),
                  _InlineMeta(
                    icon: Icons.person_outline_rounded,
                    text: record.actor,
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(width: 2),
        const Padding(
          padding: EdgeInsets.only(top: 5),
          child: Icon(
            Icons.chevron_right_rounded,
            size: 19,
            color: _AuditTone.muted,
          ),
        ),
      ],
    );
  }
}

class _RecordSummary extends StatelessWidget {
  const _RecordSummary({required this.record, required this.textStyle});

  final _TimelineRecord record;
  final TextStyle textStyle;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          record.title,
          key: ValueKey('audit-record-title-${record.eventId}'),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: textStyle.copyWith(
            fontWeight: FontWeight.w700,
            color: _AuditTone.ink,
          ),
        ),
        const SizedBox(height: 3),
        Text(
          record.summary,
          key: ValueKey('audit-record-summary-${record.eventId}'),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: textStyle.copyWith(
            fontSize: _TimelineColumnHeader.subtitleTextSize,
            fontWeight: FontWeight.w400,
          ),
        ),
      ],
    );
  }
}

class _RecordIcon extends StatelessWidget {
  const _RecordIcon({required this.record});

  final _TimelineRecord record;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: record.color.withValues(alpha: 0.08),
        border: Border.all(color: record.color.withValues(alpha: 0.24)),
        borderRadius: BorderRadius.circular(6),
      ),
      child: SizedBox.square(
        dimension: 30,
        child: Icon(record.icon, size: 16, color: record.color),
      ),
    );
  }
}

class _TimelinePagination extends StatelessWidget {
  const _TimelinePagination({
    required this.currentPage,
    required this.totalPages,
    required this.pageSize,
    required this.startIndex,
    required this.endIndex,
    required this.totalRecords,
    required this.onPageChanged,
    required this.onPageSizeChanged,
  });

  final int currentPage;
  final int totalPages;
  final int pageSize;
  final int startIndex;
  final int endIndex;
  final int totalRecords;
  final ValueChanged<int> onPageChanged;
  final ValueChanged<int> onPageSizeChanged;

  @override
  Widget build(BuildContext context) {
    final rangeLabel = totalRecords == 0
        ? '暂无记录'
        : '第 ${startIndex + 1}–$endIndex 条，共 ${_formatCount(totalRecords)} 条';
    final controls = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text('每页', style: Theme.of(context).textTheme.bodySmall),
        const SizedBox(width: 6),
        DropdownButtonHideUnderline(
          child: DropdownButton<int>(
            key: const Key('audit-page-size'),
            value: pageSize,
            isDense: true,
            items: const [
              DropdownMenuItem(value: 10, child: Text('10 条')),
              DropdownMenuItem(value: 20, child: Text('20 条')),
              DropdownMenuItem(value: 30, child: Text('30 条')),
            ],
            onChanged: (value) {
              if (value != null) onPageSizeChanged(value);
            },
          ),
        ),
        const SizedBox(width: 14),
        IconButton(
          key: const Key('audit-previous-page'),
          tooltip: '上一页',
          iconSize: 18,
          onPressed: currentPage > 1
              ? () => onPageChanged(currentPage - 1)
              : null,
          icon: const Icon(Icons.chevron_left_rounded),
          style: _paginationButtonStyle(context),
        ),
        SizedBox(
          key: const Key('audit-page-indicator'),
          width: 84,
          child: Text(
            '第 $currentPage / $totalPages 页',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: _AuditTone.ink,
              fontWeight: FontWeight.w700,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ),
        IconButton(
          key: const Key('audit-next-page'),
          tooltip: '下一页',
          iconSize: 18,
          onPressed: currentPage < totalPages
              ? () => onPageChanged(currentPage + 1)
              : null,
          icon: const Icon(Icons.chevron_right_rounded),
          style: _paginationButtonStyle(context),
        ),
      ],
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          child: constraints.maxWidth < 560
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      rangeLabel,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                    const SizedBox(height: 8),
                    Align(alignment: Alignment.centerRight, child: controls),
                  ],
                )
              : Row(
                  children: [
                    Expanded(
                      child: Text(
                        rangeLabel,
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ),
                    controls,
                  ],
                ),
        );
      },
    );
  }

  ButtonStyle _paginationButtonStyle(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return IconButton.styleFrom(
      minimumSize: const Size.square(32),
      maximumSize: const Size.square(32),
      padding: EdgeInsets.zero,
      alignment: Alignment.center,
      foregroundColor: colors.primary,
      disabledForegroundColor: colors.outline,
      side: BorderSide(color: colors.outlineVariant),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
    );
  }
}

class _InlineMeta extends StatelessWidget {
  const _InlineMeta({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 14, color: _AuditTone.muted),
        const SizedBox(width: 4),
        Text(text, style: Theme.of(context).textTheme.bodySmall),
      ],
    );
  }
}

class _RecordKindLabel extends StatelessWidget {
  const _RecordKindLabel({required this.record, this.textStyle});

  final _TimelineRecord record;
  final TextStyle? textStyle;

  @override
  Widget build(BuildContext context) {
    return Text(
      record.kindLabel,
      key: ValueKey('audit-record-kind-label-${record.eventId}'),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: (textStyle ?? Theme.of(context).textTheme.labelSmall)?.copyWith(
        color: record.color,
        fontWeight: FontWeight.w700,
      ),
    );
  }
}

class _EmptyTimeline extends StatelessWidget {
  const _EmptyTimeline();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 30),
      child: Column(
        children: [
          Icon(
            Icons.manage_search_outlined,
            size: 28,
            color: Theme.of(context).colorScheme.outline,
          ),
          const SizedBox(height: 8),
          Text(
            '没有符合条件的审计记录',
            key: const Key('audit-empty-title'),
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              fontSize: 13,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            '调整类型、日期或关键词后重新查询',
            key: const Key('audit-empty-description'),
            textAlign: TextAlign.center,
            style: Theme.of(
              context,
            ).textTheme.bodySmall?.copyWith(fontSize: 11),
          ),
        ],
      ),
    );
  }
}

class _AuditSummaryLoadingView extends StatelessWidget {
  const _AuditSummaryLoadingView();

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      key: const Key('audit-summary-loading'),
      height: 116,
      decoration: BoxDecoration(
        color: colors.surfaceContainerLowest,
        border: Border.all(color: colors.outlineVariant),
        borderRadius: BorderRadius.circular(8),
      ),
      alignment: Alignment.center,
      child: const SizedBox.square(
        dimension: 20,
        child: CircularProgressIndicator(strokeWidth: 2),
      ),
    );
  }
}

class _AuditSummaryErrorView extends StatelessWidget {
  const _AuditSummaryErrorView({required this.error, required this.onRetry});

  final Object error;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.errorContainer.withValues(alpha: 0.24),
        border: Border.all(color: colors.error.withValues(alpha: 0.3)),
        borderRadius: BorderRadius.circular(8),
      ),
      child: ListTile(
        leading: Icon(Icons.error_outline_rounded, color: colors.error),
        title: const Text('数据包累计读取失败'),
        subtitle: Text('$error'),
        trailing: IconButton(
          tooltip: '重新读取数据包累计',
          onPressed: onRetry,
          icon: const Icon(Icons.refresh_rounded),
        ),
      ),
    );
  }
}

class _AuditLoadingView extends StatelessWidget {
  const _AuditLoadingView();

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerLowest,
        border: Border.all(color: Theme.of(context).colorScheme.outlineVariant),
        borderRadius: BorderRadius.circular(8),
      ),
      child: const Padding(
        padding: EdgeInsets.symmetric(horizontal: 18, vertical: 24),
        child: Row(
          children: [
            SizedBox.square(
              dimension: 20,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
            SizedBox(width: 12),
            Text('正在核对审计证据...'),
          ],
        ),
      ),
    );
  }
}

class _AuditErrorView extends StatelessWidget {
  const _AuditErrorView({required this.error, required this.onRetry});

  final Object error;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.errorContainer.withValues(alpha: 0.35),
        border: Border.all(color: colors.error.withValues(alpha: 0.3)),
        borderRadius: BorderRadius.circular(8),
      ),
      child: ListTile(
        leading: Icon(Icons.error_outline_rounded, color: colors.error),
        title: const Text('审计记录加载失败'),
        subtitle: Text('$error'),
        trailing: TextButton.icon(
          onPressed: onRetry,
          icon: const Icon(Icons.refresh_rounded),
          label: const Text('重试'),
        ),
      ),
    );
  }
}

void _showRecordDetail(BuildContext context, _TimelineRecord record) {
  showDialog<void>(
    context: context,
    builder: (context) => _AuditDetailDialog(record: record),
  );
}

class _AuditDetailDialog extends StatelessWidget {
  const _AuditDetailDialog({required this.record});

  final _TimelineRecord record;

  @override
  Widget build(BuildContext context) {
    final viewport = MediaQuery.sizeOf(context);
    final dialogWidth = (viewport.width - 40).clamp(0.0, 760.0);
    final dialogHeight = (viewport.height - 48).clamp(0.0, 720.0);
    final businessValues = _detailBusinessValues(record);
    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      child: SizedBox(
        key: const Key('audit-detail-surface'),
        width: dialogWidth,
        height: dialogHeight,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _AuditDetailHeader(record: record),
            Expanded(
              child: SelectionArea(
                child: SingleChildScrollView(
                  key: const Key('audit-detail-scroll'),
                  padding: const EdgeInsets.fromLTRB(20, 18, 20, 22),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _DetailSummary(record: record),
                      const SizedBox(height: 16),
                      _DetailModule(
                        moduleKey: const Key('audit-detail-core-module'),
                        icon: Icons.fact_check_outlined,
                        title: '核心信息',
                        description: '事件主体与审计定位信息',
                        child: _EvidenceSection(
                          values: {
                            '操作账号': record.actor,
                            '发生时间': _formatDateTime(record.time.toLocal()),
                            '记录分类': record.kindLabel,
                            '关联对象': record.objectLabel,
                          },
                        ),
                      ),
                      if (businessValues.isNotEmpty) ...[
                        const SizedBox(height: 16),
                        _DetailModule(
                          moduleKey: const Key('audit-detail-business-module'),
                          icon: Icons.account_tree_outlined,
                          title: '业务上下文',
                          description: '本次操作产生或涉及的业务信息',
                          child: _EvidenceSection(values: businessValues),
                        ),
                      ],
                      if (record.payload != null) ...[
                        const SizedBox(height: 16),
                        _PayloadSection(
                          title: _payloadTitle(record.kind),
                          description: _payloadDescription(record.kind),
                          payload: record.payload,
                          collapsible: record.kind == _RecordKind.change,
                        ),
                      ],
                      const SizedBox(height: 16),
                      _TechnicalEvidence(record: record),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _AuditDetailHeader extends StatelessWidget {
  const _AuditDetailHeader({required this.record});

  final _TimelineRecord record;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.surfaceContainerLowest,
        border: Border(bottom: BorderSide(color: colors.outlineVariant)),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 15, 10, 14),
        child: Row(
          children: [
            DecoratedBox(
              decoration: BoxDecoration(
                color: record.color.withValues(alpha: 0.08),
                border: Border.all(color: record.color.withValues(alpha: 0.22)),
                borderRadius: BorderRadius.circular(7),
              ),
              child: SizedBox.square(
                dimension: 38,
                child: Icon(record.icon, color: record.color, size: 20),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '审计记录详情 · ${record.kindLabel}',
                    style: Theme.of(context).textTheme.labelMedium?.copyWith(
                      color: record.color,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    record.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      color: _AuditTone.ink,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            IconButton(
              key: const Key('audit-detail-close'),
              tooltip: '关闭',
              onPressed: () => Navigator.of(context).pop(),
              icon: const Icon(Icons.close_rounded, size: 20),
            ),
          ],
        ),
      ),
    );
  }
}

class _DetailSummary extends StatelessWidget {
  const _DetailSummary({required this.record});

  final _TimelineRecord record;

  @override
  Widget build(BuildContext context) {
    return _DetailModule(
      moduleKey: const Key('audit-detail-summary-module'),
      icon: Icons.subject_rounded,
      title: '事件摘要',
      description: '本条记录的审计结论',
      accentColor: record.color,
      child: Text(
        record.summary,
        style: Theme.of(
          context,
        ).textTheme.bodyMedium?.copyWith(color: _AuditTone.ink, height: 1.45),
      ),
    );
  }
}

class _DetailModule extends StatelessWidget {
  const _DetailModule({
    required this.moduleKey,
    required this.icon,
    required this.title,
    required this.description,
    required this.child,
    this.accentColor = _AuditTone.primary,
  });

  final Key moduleKey;
  final IconData icon;
  final String title;
  final String description;
  final Widget child;
  final Color accentColor;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      key: moduleKey,
      clipBehavior: Clip.antiAlias,
      decoration: _detailModuleDecoration(context),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ColoredBox(
            color: colors.surfaceContainerLow,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 11, 14, 10),
              child: _DetailModuleHeading(
                icon: icon,
                title: title,
                description: description,
                accentColor: accentColor,
              ),
            ),
          ),
          Divider(height: 1, color: colors.outlineVariant),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 11, 14, 12),
            child: child,
          ),
        ],
      ),
    );
  }
}

class _DetailModuleHeading extends StatelessWidget {
  const _DetailModuleHeading({
    required this.icon,
    required this.title,
    required this.description,
    required this.accentColor,
  });

  final IconData icon;
  final String title;
  final String description;
  final Color accentColor;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Icon(icon, size: 18, color: accentColor),
        const SizedBox(width: 9),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: Theme.of(context).textTheme.titleSmall?.copyWith(
                  color: _AuditTone.ink,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                description,
                style: Theme.of(
                  context,
                ).textTheme.bodySmall?.copyWith(color: _AuditTone.muted),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

BoxDecoration _detailModuleDecoration(BuildContext context) {
  final colors = Theme.of(context).colorScheme;
  return BoxDecoration(
    color: colors.surfaceContainerLowest,
    border: Border.all(color: colors.outlineVariant),
    borderRadius: BorderRadius.circular(7),
  );
}

class _EvidenceSection extends StatelessWidget {
  const _EvidenceSection({required this.values});

  final Map<String, String> values;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var index = 0; index < values.length; index++)
          _EvidenceRow(
            label: values.keys.elementAt(index),
            value: values.values.elementAt(index),
            showBorder: index != values.length - 1,
          ),
      ],
    );
  }
}

class _EvidenceRow extends StatelessWidget {
  const _EvidenceRow({
    required this.label,
    required this.value,
    required this.showBorder,
  });

  final String label;
  final String value;
  final bool showBorder;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        border: showBorder
            ? Border(bottom: BorderSide(color: colors.outlineVariant))
            : null,
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 9),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final labelStyle = Theme.of(context).textTheme.bodySmall?.copyWith(
              color: _AuditTone.muted,
              fontWeight: FontWeight.w600,
            );
            final valueText = Text(
              value.isEmpty ? '-' : value,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: _AuditTone.ink,
                height: 1.4,
              ),
            );
            if (constraints.maxWidth < 460) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label, style: labelStyle),
                  const SizedBox(height: 4),
                  valueText,
                ],
              );
            }
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(width: 118, child: Text(label, style: labelStyle)),
                const SizedBox(width: 14),
                Expanded(child: valueText),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _PayloadSection extends StatelessWidget {
  const _PayloadSection({
    required this.title,
    required this.description,
    required this.payload,
    required this.collapsible,
  });

  final String title;
  final String description;
  final Object? payload;
  final bool collapsible;

  @override
  Widget build(BuildContext context) {
    final flattened = <String, String>{};
    _flattenJson(payload, flattened);
    final content = _EvidenceSection(
      values: flattened.isEmpty ? const {'内容': '-'} : flattened,
    );
    if (collapsible) {
      return _ExpandableDetailModule(
        moduleKey: const Key('audit-detail-payload-module'),
        toggleKey: const Key('audit-detail-payload-toggle'),
        icon: Icons.notes_rounded,
        title: title,
        description: description,
        child: content,
      );
    }
    return _DetailModule(
      moduleKey: const Key('audit-detail-payload-module'),
      icon: Icons.notes_rounded,
      title: title,
      description: description,
      child: content,
    );
  }
}

class _TechnicalEvidence extends StatelessWidget {
  const _TechnicalEvidence({required this.record});

  final _TimelineRecord record;

  @override
  Widget build(BuildContext context) {
    return _ExpandableDetailModule(
      moduleKey: const Key('audit-detail-technical-module'),
      toggleKey: const Key('audit-detail-technical-toggle'),
      icon: Icons.fingerprint_rounded,
      title: '技术证据',
      description: '完整标识、批次信息与校验链路',
      child: _EvidenceSection(values: record.technical),
    );
  }
}

class _ExpandableDetailModule extends StatefulWidget {
  const _ExpandableDetailModule({
    required this.moduleKey,
    required this.toggleKey,
    required this.icon,
    required this.title,
    required this.description,
    required this.child,
  });

  final Key moduleKey;
  final Key toggleKey;
  final IconData icon;
  final String title;
  final String description;
  final Widget child;

  @override
  State<_ExpandableDetailModule> createState() =>
      _ExpandableDetailModuleState();
}

class _ExpandableDetailModuleState extends State<_ExpandableDetailModule> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      key: widget.moduleKey,
      clipBehavior: Clip.antiAlias,
      decoration: _detailModuleDecoration(context),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Material(
            color: colors.surfaceContainerLow,
            child: InkWell(
              key: widget.toggleKey,
              onTap: () => setState(() => _expanded = !_expanded),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 11, 10, 10),
                child: Row(
                  children: [
                    Expanded(
                      child: _DetailModuleHeading(
                        icon: widget.icon,
                        title: widget.title,
                        description: widget.description,
                        accentColor: _AuditTone.primary,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Icon(
                      _expanded
                          ? Icons.expand_less_rounded
                          : Icons.expand_more_rounded,
                      size: 20,
                      color: _AuditTone.muted,
                    ),
                  ],
                ),
              ),
            ),
          ),
          if (_expanded) ...[
            Divider(height: 1, color: colors.outlineVariant),
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 11, 14, 12),
              child: widget.child,
            ),
          ],
        ],
      ),
    );
  }
}

Map<String, String> _detailBusinessValues(_TimelineRecord record) {
  const commonLabels = {'操作账号', '发生时间', '开始时间', '记录分类'};
  return {
    for (final entry in record.overview.entries)
      if (!commonLabels.contains(entry.key)) entry.key: entry.value,
  };
}

String _payloadTitle(_RecordKind kind) {
  return switch (kind) {
    _RecordKind.change => '字段变更',
    _RecordKind.export => '导出条件',
    _RecordKind.sync => '同步结果',
    _RecordKind.security => '安全事件明细',
    _RecordKind.business => '业务明细',
  };
}

String _payloadDescription(_RecordKind kind) {
  return switch (kind) {
    _RecordKind.change => '记录字段变更后的业务值',
    _RecordKind.export => '本次导出采用的查询条件',
    _RecordKind.sync => '本次同步产生的处理结果',
    _RecordKind.security => '安全事件携带的上下文信息',
    _RecordKind.business => '业务操作提交的详细内容',
  };
}

enum _RecordKind { security, business, change, export, sync }

class _TimelineRecord {
  const _TimelineRecord({
    required this.kind,
    required this.kindLabel,
    required this.icon,
    required this.color,
    required this.time,
    required this.actor,
    required this.title,
    required this.summary,
    required this.objectLabel,
    required this.eventId,
    required this.batchId,
    required this.overview,
    required this.technical,
    required this.payload,
  });

  factory _TimelineRecord.audit(AuditLogEntry log) {
    final detail = _decodeJson(log.detailJson);
    final isSecurity = log.logType == AuditLogCategory.security;
    final object = _objectLabel(log.objectType, log.objectId, compact: true);
    return _TimelineRecord(
      kind: isSecurity ? _RecordKind.security : _RecordKind.business,
      kindLabel: isSecurity ? '安全' : '业务',
      icon: isSecurity ? Icons.shield_outlined : Icons.edit_note_rounded,
      color: isSecurity ? _AuditTone.security : _AuditTone.primary,
      time: log.createdAt,
      actor: log.userName,
      title: _actionLabel(log.action),
      summary: _auditSummary(detail, object, log.action),
      objectLabel: object,
      eventId: log.id,
      batchId: _mapString(detail, 'batch_id'),
      overview: {
        '操作账号': log.userName,
        '发生时间': _formatDateTime(log.createdAt.toLocal()),
        '操作类型': _actionLabel(log.action),
        '操作对象': _objectLabel(log.objectType, log.objectId),
        '记录分类': isSecurity ? '安全事件' : '业务操作',
      },
      technical: {
        '审计日志 ID': log.id,
        '原始动作': log.action,
        '对象类型': log.objectType ?? '-',
        '对象 ID': log.objectId ?? '-',
        '操作人 ID': log.userId ?? '-',
        '上一条哈希': log.previousHash ?? '链首',
        '当前日志哈希': log.logHash,
      },
      payload: detail,
    );
  }

  factory _TimelineRecord.change(ChangeEventEntry change) {
    final object = _objectLabel(
      change.objectType,
      change.objectId,
      compact: true,
    );
    return _TimelineRecord(
      kind: _RecordKind.change,
      kindLabel: '变更',
      icon: Icons.difference_outlined,
      color: _AuditTone.primary,
      time: change.createdAt,
      actor: change.actorName,
      title:
          '${_operationLabel(change.operation)}${_objectTypeLabel(change.objectType)}',
      summary:
          '$object · ${_originLabel(change.eventOrigin)} · 序号 ${change.sequenceNo}',
      objectLabel: object,
      eventId: change.changeId,
      batchId: change.batchId,
      overview: {
        '操作账号': change.actorName,
        '发生时间': _formatDateTime(change.createdAt.toLocal()),
        '变更操作': _operationLabel(change.operation),
        '操作对象': _objectLabel(change.objectType, change.objectId),
        '变更来源': _originLabel(change.eventOrigin),
      },
      technical: {
        '变更事件 ID': change.changeId,
        '副本序号': change.sequenceNo.toString(),
        '对象类型': change.objectType,
        '对象 ID': change.objectId,
        '批次号': change.batchId ?? '-',
        '操作人 ID': change.actorId,
        '原始来源': change.eventOrigin,
      },
      payload: _decodeJson(change.fieldChangesJson),
    );
  }

  factory _TimelineRecord.export(ExportLogEntry export) {
    final object = _objectTypeLabel(export.targetObjectType);
    return _TimelineRecord(
      kind: _RecordKind.export,
      kindLabel: '导出',
      icon: Icons.file_download_outlined,
      color: _AuditTone.primary,
      time: export.createdAt,
      actor: export.userName,
      title: '导出 ${export.fileName}',
      summary:
          '$object · ${_formatCount(export.rowCount)} 行 · ${_exportTypeLabel(export.exportType)}',
      objectLabel: object,
      eventId: export.id,
      batchId: export.batchId,
      overview: {
        '操作账号': export.userName,
        '发生时间': _formatDateTime(export.createdAt.toLocal()),
        '导出文件': export.fileName,
        '数据对象': object,
        '导出行数': '${_formatCount(export.rowCount)} 行',
        '导出类型': _exportTypeLabel(export.exportType),
      },
      technical: {
        '导出记录 ID': export.id,
        '批次号': export.batchId ?? '-',
        '模板 ID': export.templateId ?? '-',
        '模板版本': export.templateVersion?.toString() ?? '-',
        '操作人 ID': export.createdBy,
        '文件校验值': export.fileDigestHmac,
      },
      payload: _decodeJson(export.queryJson),
    );
  }

  factory _TimelineRecord.sync(SyncSessionEntry session) {
    final duration = session.finishedAt == null
        ? '进行中'
        : _durationLabel(session.finishedAt!.difference(session.startedAt));
    return _TimelineRecord(
      kind: _RecordKind.sync,
      kindLabel: '同步',
      icon: Icons.sync_alt_rounded,
      color: _AuditTone.primary,
      time: session.startedAt,
      actor: session.userName,
      title: '同步会话 ${_shortId(session.id)}',
      summary:
          '${_statusLabel(session.status)} · $duration · ${_shortId(session.localReplicaId)} → ${_shortId(session.remoteReplicaId)}',
      objectLabel: '同步会话 · ${_shortId(session.id)}',
      eventId: session.id,
      batchId: session.id,
      overview: {
        '操作账号': session.userName,
        '开始时间': _formatDateTime(session.startedAt.toLocal()),
        '结束时间': session.finishedAt == null
            ? '尚未结束'
            : _formatDateTime(session.finishedAt!.toLocal()),
        '会话状态': _statusLabel(session.status),
        '处理时长': duration,
        '对端数据包': session.remotePackagePath,
      },
      technical: {
        '同步会话 ID': session.id,
        '本机副本 ID': session.localReplicaId,
        '对端副本 ID': session.remoteReplicaId,
        '发起人 ID': session.startedBy,
        '原始状态': session.status,
      },
      payload: _decodeJson(session.summaryJson),
    );
  }

  final _RecordKind kind;
  final String kindLabel;
  final IconData icon;
  final Color color;
  final DateTime time;
  final String actor;
  final String title;
  final String summary;
  final String objectLabel;
  final String eventId;
  final String? batchId;
  final Map<String, String> overview;
  final Map<String, String> technical;
  final Object? payload;
}

class _SummaryMetric {
  const _SummaryMetric({
    required this.category,
    required this.label,
    required this.value,
    required this.icon,
    required this.color,
  });

  final String category;
  final String label;
  final int value;
  final IconData icon;
  final Color color;
}

class _ObjectTypeOption {
  const _ObjectTypeOption(this.value, this.label);

  final String value;
  final String label;
}

abstract final class _AuditTone {
  static const primary = Color(0xFF264D3B);
  static const primarySoft = Color(0xFFDDE9DD);
  static const headerFill = Color(0xFFEFF4ED);
  static const ink = Color(0xFF1D2520);
  static const muted = Color(0xFF6D786F);
  static const placeholder = Color(0xFF8B948D);
  static const success = Color(0xFF2E6E55);
  static const security = Color(0xFFA94438);
}

abstract final class _AuditLayout {
  static const controlHeight = 40.0;
  static const datePickerDialogWidth = 480.0;
}

const _objectTypeOptions = [
  _ObjectTypeOption('person', '人员'),
  _ObjectTypeOption('household', '家庭'),
  _ObjectTypeOption('household_membership', '家庭成员关系'),
  _ObjectTypeOption('medical_record', '医保记录'),
  _ObjectTypeOption('social_security_record', '社保记录'),
  _ObjectTypeOption('village', '行政村'),
  _ObjectTypeOption('tag', '标签'),
  _ObjectTypeOption('tag_assignment', '标签关联'),
  _ObjectTypeOption('attachment', '附件'),
  _ObjectTypeOption('attachment_link', '附件关联'),
  _ObjectTypeOption('user', '账号'),
  _ObjectTypeOption('report_template', '报表模板'),
  _ObjectTypeOption('batch_operation', '批量任务'),
  _ObjectTypeOption('export_log', '导出记录'),
  _ObjectTypeOption('backup', '备份'),
];

List<_TimelineRecord> _timelineRecords(AuditReport report) {
  final records = <_TimelineRecord>[
    for (final log in report.logs) _TimelineRecord.audit(log),
    for (final change in report.changes) _TimelineRecord.change(change),
    for (final export in report.exports) _TimelineRecord.export(export),
    for (final session in report.syncSessions) _TimelineRecord.sync(session),
  ];
  records.sort((a, b) {
    final byTime = b.time.compareTo(a.time);
    return byTime == 0 ? b.eventId.compareTo(a.eventId) : byTime;
  });
  return records.take(report.query.limit).toList(growable: false);
}

IconData _categoryIcon(String value) {
  return switch (value) {
    AuditLogCategory.security => Icons.shield_outlined,
    AuditLogCategory.business => Icons.edit_note_rounded,
    AuditLogCategory.change => Icons.difference_outlined,
    AuditLogCategory.export => Icons.file_download_outlined,
    AuditLogCategory.sync => Icons.sync_alt_rounded,
    _ => Icons.view_timeline_outlined,
  };
}

String _actionLabel(String value) {
  return switch (value) {
    'package.create' => '创建数据包',
    'auth.login' => '登录数据包',
    'person.create' => '新增人员档案',
    'person.update' => '修改人员档案',
    'person.delete' => '删除人员档案',
    'household.create' => '新建家庭',
    'household.set_head' => '设置户主',
    'household.member.add' => '添加家庭成员',
    'medical_record.create' => '新增医保记录',
    'medical_record.update' => '修改医保记录',
    'medical_record.delete' => '删除医保记录',
    'social_security_record.create' => '新增社保记录',
    'social_security_record.update' => '修改社保记录',
    'social_security_record.delete' => '删除社保记录',
    'village.activate' => '启用行政村',
    'village.deactivate' => '停用行政村',
    'account.create' => '创建账号',
    'account.update' => '修改账号',
    'account.delete' => '删除账号',
    'attachment.upload' => '上传附件',
    'attachment.verify' => '校验附件完整性',
    'attachment.export_plain_copy' => '导出附件副本',
    'attachment.link.create' => '关联附件',
    'attachment.link.restore' => '恢复附件关联',
    'tag.create' => '创建标签',
    'tag.person.assign' => '添加人员标签',
    'tag.person.restore' => '恢复人员标签',
    'tag.person.remove' => '移除人员标签',
    'batch.medical_fields_update' => '批量维护医保字段',
    'batch.social_fields_update' => '批量维护社保字段',
    'batch.medical_record.create' => '批量新增医保记录',
    'batch.medical_record.update' => '批量修改医保记录',
    'batch.social_security_record.create' => '批量新增社保记录',
    'batch.social_security_record.update' => '批量修改社保记录',
    'batch.medical_status_update' => '批量更新医保状态',
    'batch.social_status_update' => '批量更新社保状态',
    'batch.export_people_csv' => '批量导出人员',
    'reports.export_template_csv' => '按模板导出报表',
    'reports.template.create' => '创建报表模板',
    'reports.template.create_version' => '新建模板版本',
    'reports.template.delete' => '删除报表模板',
    'data_backup.create' => '创建数据备份',
    _ => value.replaceAll('.', ' / '),
  };
}

String _objectTypeLabel(String? value) {
  if (value == null || value.isEmpty) return '无特定对象';
  for (final option in _objectTypeOptions) {
    if (option.value == value) return option.label;
  }
  return switch (value) {
    'package' => '数据包',
    'annual_snapshot' => '年度快照',
    'sync_session' => '同步会话',
    _ => value,
  };
}

String _objectLabel(String? type, String? id, {bool compact = false}) {
  final typeLabel = _objectTypeLabel(type);
  if (id == null || id.isEmpty) return typeLabel;
  return '$typeLabel · ${compact ? _shortId(id) : id}';
}

String _operationLabel(String value) {
  return switch (value) {
    'create' => '新增',
    'update' => '更新',
    'delete' => '删除',
    'restore' => '恢复',
    _ => value,
  };
}

String _originLabel(String value) {
  return switch (value) {
    'local_edit' => '本机编辑',
    'sync_apply' => '同步写入',
    'system_restore' => '系统恢复',
    'import' => '数据导入',
    'annual_rollover' => '年度结转',
    _ => value,
  };
}

String _exportTypeLabel(String value) {
  return switch (value) {
    'report_csv' => '报表导出',
    'batch_people_csv' => '批量人员导出',
    'attachment_plain_copy' => '附件副本导出',
    'backup_package' => '数据包备份导出',
    _ => value,
  };
}

String _statusLabel(String value) {
  return switch (value) {
    'finished' || 'committed' || 'success' => '已完成',
    'failed' => '失败',
    'cancelled' => '已取消',
    'conflict' => '存在冲突',
    'scanning' => '扫描中',
    'prepared' => '待提交',
    'rolled_back' => '已回滚',
    _ => value,
  };
}

String _auditSummary(Object? detail, String object, String action) {
  if (detail is Map) {
    final fileName = detail['file_name'];
    final affected = detail['affected_count'] ?? detail['row_count'];
    final result = detail['result'];
    if (fileName != null) return '$object · 文件 $fileName';
    if (affected != null) return '$object · 影响 $affected 条记录';
    if (result != null) return '$object · 结果 ${_statusLabel('$result')}';
  }
  if (action == 'auth.login') return '$object · 登录成功';
  return object;
}

Object? _decodeJson(String? raw) {
  if (raw == null || raw.trim().isEmpty) return null;
  try {
    return jsonDecode(raw);
  } catch (_) {
    return raw;
  }
}

String? _mapString(Object? value, String key) {
  if (value is! Map || value[key] == null) return null;
  final text = '${value[key]}'.trim();
  return text.isEmpty ? null : text;
}

void _flattenJson(
  Object? value,
  Map<String, String> output, [
  String path = '',
]) {
  if (value is Map) {
    if (value.isEmpty) {
      output[path.isEmpty ? '内容' : _fieldLabel(path)] = '{}';
      return;
    }
    for (final entry in value.entries) {
      final next = path.isEmpty ? '${entry.key}' : '$path.${entry.key}';
      _flattenJson(entry.value, output, next);
    }
    return;
  }
  if (value is List) {
    output[path.isEmpty ? '内容' : _fieldLabel(path)] = value
        .map((item) => item is Map || item is List ? jsonEncode(item) : '$item')
        .join('、');
    return;
  }
  output[path.isEmpty ? '内容' : _fieldLabel(path)] = value == null
      ? '-'
      : '$value';
}

String _fieldLabel(String value) {
  final labels = <String, String>{
    'batch_id': '批次号',
    'change_id': '变更事件 ID',
    'operation': '变更操作',
    'field_changes': '字段变更',
    'old': '修改前',
    'new': '修改后',
    'before': '修改前',
    'after': '修改后',
    'username': '用户名',
    'package_id': '数据包 ID',
    'data_family_id': '数据族 ID',
    'replica_id': '副本 ID',
    'file_name': '文件名',
    'file_path': '文件路径',
    'file_digest_hmac': '文件校验值',
    'result': '结果',
    'row_count': '记录行数',
    'affected_count': '影响数量',
    'query': '导出条件',
    'status': '状态',
  };
  return value.split('.').map((part) => labels[part] ?? part).join(' / ');
}

String _durationLabel(Duration value) {
  if (value.inSeconds < 60) return '${value.inSeconds} 秒';
  if (value.inMinutes < 60) return '${value.inMinutes} 分钟';
  return '${value.inHours} 小时 ${value.inMinutes.remainder(60)} 分钟';
}

String _shortId(String value) {
  if (value.length <= 12) return value;
  return '${value.substring(0, 8)}...${value.substring(value.length - 4)}';
}

String _formatDateTime(DateTime value) {
  return '${_formatDate(value)} ${_two(value.hour)}:${_two(value.minute)}:${_two(value.second)}';
}

String _formatCompactDateTime(DateTime value) {
  return '${_two(value.month)}-${_two(value.day)} ${_two(value.hour)}:${_two(value.minute)}';
}

String _formatDate(DateTime value) {
  return '${value.year}-${_two(value.month)}-${_two(value.day)}';
}

String _compactDate(DateTime value) {
  return '${value.year}${_two(value.month)}${_two(value.day)}';
}

String _two(int value) => value.toString().padLeft(2, '0');

String _formatCount(int value) {
  return value.toString().replaceAllMapped(
    RegExp(r'(\d)(?=(\d{3})+(?!\d))'),
    (match) => '${match.group(1)},',
  );
}

String _csvCell(String value) => '"${value.replaceAll('"', '""')}"';

String? _clean(String value) {
  final trimmed = value.trim();
  return trimmed.isEmpty ? null : trimmed;
}
