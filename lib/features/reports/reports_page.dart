import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/session/package_session.dart';
import '../../application/annual/annual_models.dart';
import '../../application/people/person_models.dart';
import '../../application/people/people_service.dart';
import '../../application/query/query_models.dart';
import '../../application/reports/report_models.dart';
import '../../application/reports/report_service.dart';
import '../dashboard/dashboard_widgets.dart';
import '../shared/page_layout/workbench_page_scaffold.dart';
import 'report_ui.dart';

class ReportsPage extends ConsumerStatefulWidget {
  const ReportsPage({super.key});

  @override
  ConsumerState<ReportsPage> createState() => _ReportsPageState();
}

class _ReportsPageState extends ConsumerState<ReportsPage> {
  late int _year;
  String? _templateId;
  String? _villageId;
  List<String>? _selectedColumns;
  bool _isExporting = false;
  String? _resultText;
  String? _errorText;

  @override
  void initState() {
    super.initState();
    _year = DateTime.now().year;
  }

  @override
  Widget build(BuildContext context) {
    final writeContext = ref.watch(currentWriteContextProvider);
    final snapshot = ref.watch(reportCenterSnapshotProvider);
    final villages = ref.watch(villageOptionsProvider);

    return WorkbenchPageScaffold(
      title: '报表中心',
      description: '按业务口径组织范围与字段，预览无误后导出可追溯的人员报表。',
      icon: Icons.description_outlined,
      metadata: [WorkbenchPageMeta(label: '报表年度', value: '$_year 年')],
      secondaryActions: [
        WorkbenchPageAction.icon(
          onPressed: writeContext == null
              ? null
              : () {
                  ref.invalidate(reportCenterSnapshotProvider);
                  ref.invalidate(activeReportTemplatesProvider);
                  ref.invalidate(recentReportExportsProvider);
                },
          icon: Icons.refresh_rounded,
          tooltip: '刷新报表中心',
        ),
      ],
      primaryAction: WorkbenchPageAction.secondary(
        onPressed: writeContext == null
            ? null
            : () => context.go('/app/reports/templates'),
        icon: Icons.article_outlined,
        label: '模板管理',
      ),
      children: [
        if (writeContext == null)
          const ListTile(
            leading: Icon(Icons.lock_outline_rounded),
            title: Text('请先打开并登录数据包'),
          )
        else
          snapshot.when(
            data: (data) => ReportCenterContent(
              snapshot: data,
              villages: villages,
              year: _year,
              templateId: _templateId,
              villageId: _villageId,
              selectedColumns: _selectedColumns,
              isExporting: _isExporting,
              resultText: _resultText,
              errorText: _errorText,
              onYearChanged: (value) => setState(() {
                _year = value;
                _resultText = null;
                _errorText = null;
              }),
              onTemplateChanged: (value) => setState(() {
                _templateId = value;
                _selectedColumns = _columnsForTemplate(data.templates, value);
                _resultText = null;
                _errorText = null;
              }),
              onVillageChanged: (value) => setState(() {
                _villageId = value;
                _resultText = null;
                _errorText = null;
              }),
              onColumnsChanged: (value) => setState(() {
                _selectedColumns = value;
                _resultText = null;
                _errorText = null;
              }),
              onExport: _exportSelectedReport,
            ),
            loading: () => const LinearProgressIndicator(),
            error: (error, stackTrace) => ListTile(
              leading: const Icon(Icons.error_outline_rounded),
              title: const Text('报表中心加载失败'),
              subtitle: Text('$error'),
            ),
          ),
      ],
    );
  }

  Future<void> _exportSelectedReport(ReportTemplate template) async {
    final writeContext = ref.read(currentWriteContextProvider);
    if (writeContext == null || _isExporting) return;

    final fileName = _defaultFileName(template.name, _year, _villageId);
    final path = await FilePicker.saveFile(
      dialogTitle: '导出报表',
      fileName: fileName,
      type: FileType.custom,
      allowedExtensions: const ['csv'],
    );
    if (path == null || !mounted) return;

    setState(() {
      _isExporting = true;
      _resultText = null;
      _errorText = null;
    });

    try {
      final result = await ref
          .read(reportServiceProvider)
          .exportTemplateCsv(
            writeContext,
            templateId: template.id,
            year: _year,
            villageId: _villageId,
            columns: _selectedColumns,
            outputFile: File(path),
          );
      if (!mounted) return;
      setState(() {
        _resultText = '已导出 ${result.rowCount} 行：${result.fileName}';
      });
      ref.invalidate(reportCenterSnapshotProvider);
      ref.invalidate(recentReportExportsProvider);
      ref.invalidate(
        reportPreviewProvider(
          ReportTemplatePreviewRequest(
            templateId: template.id,
            year: _year,
            villageId: _villageId,
          ),
        ),
      );
    } on Object catch (error) {
      if (!mounted) return;
      setState(() => _errorText = '$error');
    } finally {
      if (mounted) {
        setState(() => _isExporting = false);
      }
    }
  }

  String _defaultFileName(String templateName, int year, String? villageId) {
    final safeName = templateName
        .replaceAll(RegExp(r'[\\/:*?"<>|]'), '_')
        .replaceAll(RegExp(r'\s+'), '');
    final scope = villageId == null ? '全镇' : '单村';
    return '${safeName}_${year}_$scope.csv';
  }

  List<String>? _columnsForTemplate(
    List<ReportTemplate> templates,
    String? templateId,
  ) {
    if (templateId == null) return null;
    for (final template in templates) {
      if (template.id == templateId) {
        return template.definition.columns.toList();
      }
    }
    return null;
  }
}

class ReportCenterContent extends ConsumerWidget {
  const ReportCenterContent({
    super.key,
    required this.snapshot,
    required this.villages,
    required this.year,
    required this.templateId,
    required this.villageId,
    this.selectedColumns,
    required this.isExporting,
    required this.resultText,
    required this.errorText,
    required this.onYearChanged,
    required this.onTemplateChanged,
    required this.onVillageChanged,
    this.onColumnsChanged,
    required this.onExport,
  });

  final ReportCenterSnapshot snapshot;
  final AsyncValue<List<VillageOption>> villages;
  final int year;
  final String? templateId;
  final String? villageId;
  final List<String>? selectedColumns;
  final bool isExporting;
  final String? resultText;
  final String? errorText;
  final ValueChanged<int> onYearChanged;
  final ValueChanged<String?> onTemplateChanged;
  final ValueChanged<String?> onVillageChanged;
  final ValueChanged<List<String>>? onColumnsChanged;
  final ValueChanged<ReportTemplate> onExport;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final activeTemplates = snapshot.templates
        .where((template) => template.isActive)
        .toList();
    final selectedTemplate = _selectedTemplate(activeTemplates);
    final exportColumns = _effectiveColumns(selectedTemplate);
    final preview = selectedTemplate == null
        ? null
        : ref.watch(
            reportPreviewProvider(
              ReportTemplatePreviewRequest(
                templateId: selectedTemplate.id,
                year: year,
                villageId: villageId,
              ),
            ),
          );

    return LayoutBuilder(
      builder: (context, constraints) {
        final isWide = constraints.maxWidth >= 1080;
        final generator = _ReportGeneratorPanel(
          templates: activeTemplates,
          selectedTemplate: selectedTemplate,
          villages: villages,
          year: year,
          villageId: villageId,
          isExporting: isExporting,
          resultText: resultText,
          errorText: errorText,
          onYearChanged: onYearChanged,
          onTemplateChanged: onTemplateChanged,
          onVillageChanged: onVillageChanged,
          selectedColumnCount: exportColumns.length,
          onExport: onExport,
        );
        final logs = _RecentExportPanel(logs: snapshot.recentExports);
        final sample = _ReportSamplePanel(
          preview: preview,
          columns: exportColumns,
        );
        final columnComposer = _ExportColumnPanel(
          template: selectedTemplate,
          columns: exportColumns,
          onChanged: onColumnsChanged,
        );

        final workspace = isWide
            ? Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(width: 372, child: generator),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      children: [
                        columnComposer,
                        const SizedBox(height: 16),
                        sample,
                      ],
                    ),
                  ),
                ],
              )
            : Column(
                children: [
                  generator,
                  const SizedBox(height: 16),
                  columnComposer,
                  const SizedBox(height: 16),
                  sample,
                ],
              );

        return Column(
          key: ValueKey('report-center-${isWide ? 'wide' : 'narrow'}'),
          children: [
            _ReportContextStrip(
              activeTemplateCount: activeTemplates.length,
              selectedTemplate: selectedTemplate,
              year: year,
              villageId: villageId,
              recentExportCount: snapshot.recentExports.length,
            ),
            const SizedBox(height: 16),
            workspace,
            const SizedBox(height: 16),
            logs,
          ],
        );
      },
    );
  }

  ReportTemplate? _selectedTemplate(List<ReportTemplate> templates) {
    if (templates.isEmpty) return null;
    for (final template in templates) {
      if (template.id == templateId) return template;
    }
    return templates.first;
  }

  List<String> _effectiveColumns(ReportTemplate? template) {
    if (template == null) return const [];
    final customized = selectedColumns;
    if (customized != null && customized.isNotEmpty) return customized;
    final templateColumns = template.definition.columns;
    return templateColumns.isEmpty
        ? ReportColumnCatalog.defaultColumns
        : templateColumns;
  }
}

class _ReportContextStrip extends StatelessWidget {
  const _ReportContextStrip({
    required this.activeTemplateCount,
    required this.selectedTemplate,
    required this.year,
    required this.villageId,
    required this.recentExportCount,
  });

  final int activeTemplateCount;
  final ReportTemplate? selectedTemplate;
  final int year;
  final String? villageId;
  final int recentExportCount;

  @override
  Widget build(BuildContext context) {
    return ReportMetricStrip(
      metrics: [
        ReportMetric(
          label: '可用模板',
          value: '$activeTemplateCount 个',
          icon: Icons.article_outlined,
        ),
        ReportMetric(
          label: '当前类型',
          value: selectedTemplate == null
              ? '未选择'
              : ReportTemplateType.label(selectedTemplate!.templateType),
          icon: Icons.category_outlined,
          tone: ReportTagTone.info,
        ),
        ReportMetric(
          label: '统计范围',
          value: '$year · ${villageId == null ? '全镇' : '单村'}',
          icon: Icons.location_on_outlined,
        ),
        ReportMetric(
          label: '近期导出',
          value: '$recentExportCount 次',
          icon: Icons.history_rounded,
          tone: ReportTagTone.neutral,
        ),
      ],
    );
  }
}

class _ReportGeneratorPanel extends StatelessWidget {
  const _ReportGeneratorPanel({
    required this.templates,
    required this.selectedTemplate,
    required this.villages,
    required this.year,
    required this.villageId,
    required this.isExporting,
    required this.resultText,
    required this.errorText,
    required this.onYearChanged,
    required this.onTemplateChanged,
    required this.onVillageChanged,
    required this.selectedColumnCount,
    required this.onExport,
  });

  final List<ReportTemplate> templates;
  final ReportTemplate? selectedTemplate;
  final AsyncValue<List<VillageOption>> villages;
  final int year;
  final String? villageId;
  final bool isExporting;
  final String? resultText;
  final String? errorText;
  final ValueChanged<int> onYearChanged;
  final ValueChanged<String?> onTemplateChanged;
  final ValueChanged<String?> onVillageChanged;
  final int selectedColumnCount;
  final ValueChanged<ReportTemplate> onExport;

  @override
  Widget build(BuildContext context) {
    return DashboardPanel(
      title: '生成条件',
      subtitle: selectedTemplate == null
          ? '当前没有可用模板'
          : '${selectedTemplate!.name} · v${selectedTemplate!.templateVersion}',
      icon: Icons.assignment_rounded,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (templates.isEmpty)
            const ReportEmptyState(
              icon: Icons.article_outlined,
              title: '暂无启用模板',
              detail: '可在模板管理中启用或恢复内置模板。',
            )
          else ...[
            const ReportSectionLabel(title: '模板与范围', icon: Icons.tune_rounded),
            const SizedBox(height: 10),
            DropdownButtonFormField<String>(
              key: ValueKey('report-template-${selectedTemplate?.id ?? ''}'),
              initialValue: selectedTemplate?.id,
              isExpanded: true,
              decoration: const InputDecoration(
                labelText: '报表模板',
                border: OutlineInputBorder(),
              ),
              items: [
                for (final template in templates)
                  DropdownMenuItem(
                    value: template.id,
                    child: Text(
                      '${template.name} v${template.templateVersion}',
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
              ],
              onChanged: onTemplateChanged,
            ),
            const SizedBox(height: 12),
            _ReportScopeFields(
              year: year,
              villages: villages,
              villageId: villageId,
              onYearChanged: onYearChanged,
              onVillageChanged: onVillageChanged,
            ),
            const SizedBox(height: 14),
            _TemplateRuleSummary(template: selectedTemplate!),
            const SizedBox(height: 12),
            Row(
              children: [
                Icon(
                  Icons.view_column_outlined,
                  size: 17,
                  color: Theme.of(context).colorScheme.primary,
                ),
                const SizedBox(width: 7),
                Expanded(
                  child: Text(
                    '本次导出 $selectedColumnCount 个字段',
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                const ReportTag(label: 'CSV · UTF-8', tone: ReportTagTone.info),
              ],
            ),
            if (resultText != null) ...[
              const SizedBox(height: 12),
              ReportInlineNotice(
                icon: Icons.check_circle_outline_rounded,
                text: resultText!,
                tone: ReportNoticeTone.success,
              ),
            ],
            if (errorText != null) ...[
              const SizedBox(height: 12),
              ReportInlineNotice(
                icon: Icons.error_outline_rounded,
                text: errorText!,
                tone: ReportNoticeTone.error,
              ),
            ],
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed:
                    isExporting ||
                        selectedTemplate == null ||
                        selectedColumnCount == 0
                    ? null
                    : () => onExport(selectedTemplate!),
                icon: isExporting
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.download_rounded),
                label: Text(isExporting ? '正在导出' : '导出报表'),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _ReportScopeFields extends StatelessWidget {
  const _ReportScopeFields({
    required this.year,
    required this.villages,
    required this.villageId,
    required this.onYearChanged,
    required this.onVillageChanged,
  });

  final int year;
  final AsyncValue<List<VillageOption>> villages;
  final String? villageId;
  final ValueChanged<int> onYearChanged;
  final ValueChanged<String?> onVillageChanged;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final yearField = _YearDropdown(year: year, onChanged: onYearChanged);
        final villageField = _VillageDropdown(
          villages: villages,
          villageId: villageId,
          onChanged: onVillageChanged,
        );
        if (constraints.maxWidth < 340) {
          return Column(
            children: [yearField, const SizedBox(height: 12), villageField],
          );
        }
        return Row(
          children: [
            Expanded(child: yearField),
            const SizedBox(width: 12),
            Expanded(child: villageField),
          ],
        );
      },
    );
  }
}

class _TemplateRuleSummary extends StatelessWidget {
  const _TemplateRuleSummary({required this.template});

  final ReportTemplate template;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final criteria = template.definition.criteriaJson;
    final chips = <String>[
      ReportTemplateType.label(template.templateType),
      if (criteria['gender'] != null) '性别：${criteria['gender']}',
      if (criteria['population_status'] != null)
        '人口状态：${criteria['population_status']}',
      if (criteria['medical_status'] != null)
        '医保：${AnnualRecordOptions.statusLabel(criteria['medical_status'] as String?)}',
      if (criteria['social_status'] != null)
        '社保：${AnnualRecordOptions.statusLabel(criteria['social_status'] as String?)}',
      if (criteria['issue_codes'] is List)
        '异常：${(criteria['issue_codes'] as List).length} 类',
      '模板字段：${template.definition.columns.length}',
    ];
    return DecoratedBox(
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const ReportSectionLabel(
              title: '模板摘要',
              icon: Icons.fact_check_outlined,
            ),
            const SizedBox(height: 8),
            Text(
              template.definition.description.isEmpty
                  ? '模板未填写说明。'
                  : template.definition.description,
              style: Theme.of(context).textTheme.bodyMedium,
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final chip in chips)
                  ReportTag(label: chip, tone: ReportTagTone.neutral),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _ExportColumnPanel extends StatelessWidget {
  const _ExportColumnPanel({
    required this.template,
    required this.columns,
    required this.onChanged,
  });

  final ReportTemplate? template;
  final List<String> columns;
  final ValueChanged<List<String>>? onChanged;

  @override
  Widget build(BuildContext context) {
    final selectedTemplate = template;
    final editable = selectedTemplate != null && onChanged != null;
    final templateColumns = selectedTemplate?.definition.columns ?? const [];
    final isCustomized = !_sameColumns(columns, templateColumns);

    return DashboardPanel(
      key: const ValueKey('report-column-composer'),
      title: '导出字段',
      subtitle: '字段顺序与 CSV 列顺序一致',
      icon: Icons.view_column_outlined,
      child: selectedTemplate == null
          ? const ReportEmptyState(
              icon: Icons.view_column_outlined,
              title: '请先选择报表模板',
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          ReportTag(
                            label: '已选 ${columns.length} 项',
                            tone: ReportTagTone.primary,
                            icon: Icons.checklist_rounded,
                          ),
                          ReportTag(
                            label: isCustomized ? '本次自定义' : '跟随模板',
                            tone: isCustomized
                                ? ReportTagTone.info
                                : ReportTagTone.neutral,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    OutlinedButton.icon(
                      onPressed: editable ? () => _showEditor(context) : null,
                      icon: const Icon(Icons.tune_rounded, size: 18),
                      label: const Text('配置字段'),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (var index = 0; index < columns.length; index++)
                      InputChip(
                        key: ValueKey('report-column-${columns[index]}'),
                        avatar: CircleAvatar(child: Text('${index + 1}')),
                        label: Text(ReportColumnCatalog.label(columns[index])),
                        onDeleted: editable && columns.length > 1
                            ? () => onChanged!([...columns]..removeAt(index))
                            : null,
                      ),
                  ],
                ),
              ],
            ),
    );
  }

  Future<void> _showEditor(BuildContext context) async {
    final selectedTemplate = template;
    final callback = onChanged;
    if (selectedTemplate == null || callback == null) return;

    final result = await showDialog<List<String>>(
      context: context,
      builder: (dialogContext) {
        var draft = [...columns];
        return StatefulBuilder(
          builder: (context, setDialogState) {
            void reorder(int oldIndex, int newIndex) {
              setDialogState(() {
                if (newIndex > oldIndex) newIndex -= 1;
                final item = draft.removeAt(oldIndex);
                draft.insert(newIndex, item);
              });
            }

            void toggle(String column, bool selected) {
              setDialogState(() {
                if (selected) {
                  if (!draft.contains(column)) draft.add(column);
                } else {
                  draft.remove(column);
                }
              });
            }

            final availableHeight = MediaQuery.sizeOf(context).height - 190;
            final dialogHeight = availableHeight.clamp(320.0, 600.0);
            return AlertDialog(
              title: Row(
                children: [
                  const Icon(Icons.view_column_outlined, size: 22),
                  const SizedBox(width: 10),
                  const Expanded(child: Text('配置导出字段')),
                  ReportTag(
                    label:
                        '${draft.length} / ${ReportColumnCatalog.all.length}',
                    tone: ReportTagTone.primary,
                  ),
                ],
              ),
              content: SizedBox(
                width: 760,
                height: dialogHeight,
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final selectedList = _SelectedColumnList(
                      columns: draft,
                      onReorder: reorder,
                      onRemove: (column) => toggle(column, false),
                    );
                    final availableList = _AvailableColumnList(
                      selectedColumns: draft,
                      onToggle: toggle,
                    );
                    if (constraints.maxWidth >= 620) {
                      return Row(
                        children: [
                          Expanded(flex: 5, child: selectedList),
                          const VerticalDivider(width: 24),
                          Expanded(flex: 4, child: availableList),
                        ],
                      );
                    }
                    return DefaultTabController(
                      length: 2,
                      child: Column(
                        children: [
                          const TabBar(
                            tabs: [
                              Tab(text: '已选与排序'),
                              Tab(text: '全部字段'),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Expanded(
                            child: TabBarView(
                              children: [selectedList, availableList],
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ),
              actions: [
                TextButton.icon(
                  onPressed: () => setDialogState(() {
                    draft = [...ReportColumnCatalog.all];
                  }),
                  icon: const Icon(Icons.done_all_rounded, size: 18),
                  label: const Text('全选'),
                ),
                TextButton.icon(
                  onPressed: () => setDialogState(() {
                    draft = selectedTemplate.definition.columns.isEmpty
                        ? [...ReportColumnCatalog.defaultColumns]
                        : [...selectedTemplate.definition.columns];
                  }),
                  icon: const Icon(Icons.restart_alt_rounded, size: 18),
                  label: const Text('恢复模板'),
                ),
                TextButton(
                  onPressed: () => Navigator.of(dialogContext).pop(),
                  child: const Text('取消'),
                ),
                FilledButton(
                  onPressed: draft.isEmpty
                      ? null
                      : () => Navigator.of(dialogContext).pop([...draft]),
                  child: const Text('应用'),
                ),
              ],
            );
          },
        );
      },
    );
    if (result != null) callback(result);
  }

  bool _sameColumns(List<String> left, List<String> right) {
    if (left.length != right.length) return false;
    for (var index = 0; index < left.length; index++) {
      if (left[index] != right[index]) return false;
    }
    return true;
  }
}

class _SelectedColumnList extends StatelessWidget {
  const _SelectedColumnList({
    required this.columns,
    required this.onReorder,
    required this.onRemove,
  });

  final List<String> columns;
  final ReorderCallback onReorder;
  final ValueChanged<String> onRemove;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const ReportSectionLabel(
          title: '已选字段与顺序',
          icon: Icons.format_list_numbered_rounded,
          detail: '拖动右侧手柄调整列顺序',
        ),
        const SizedBox(height: 10),
        Expanded(
          child: columns.isEmpty
              ? const ReportEmptyState(
                  icon: Icons.view_column_outlined,
                  title: '尚未选择字段',
                )
              : ReorderableListView.builder(
                  buildDefaultDragHandles: false,
                  itemCount: columns.length,
                  onReorder: onReorder,
                  itemBuilder: (context, index) {
                    final column = columns[index];
                    return _SelectedColumnRow(
                      key: ValueKey('selected-column-$column'),
                      index: index,
                      column: column,
                      onRemove: () => onRemove(column),
                    );
                  },
                ),
        ),
      ],
    );
  }
}

class _SelectedColumnRow extends StatelessWidget {
  const _SelectedColumnRow({
    super.key,
    required this.index,
    required this.column,
    required this.onRemove,
  });

  final int index;
  final String column;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Material(
      color: colorScheme.surfaceContainerLowest,
      child: Container(
        height: 48,
        decoration: BoxDecoration(
          border: Border(bottom: BorderSide(color: colorScheme.outlineVariant)),
        ),
        child: Row(
          children: [
            SizedBox(
              width: 30,
              child: Text(
                '${index + 1}',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.labelMedium?.copyWith(
                  color: colorScheme.primary,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            Expanded(
              child: Text(
                ReportColumnCatalog.label(column),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            IconButton(
              tooltip: '移除字段',
              onPressed: onRemove,
              icon: const Icon(Icons.close_rounded, size: 17),
            ),
            ReorderableDragStartListener(
              index: index,
              child: const Tooltip(
                message: '拖动排序',
                child: SizedBox.square(
                  dimension: 40,
                  child: Icon(Icons.drag_indicator_rounded, size: 20),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _AvailableColumnList extends StatelessWidget {
  const _AvailableColumnList({
    required this.selectedColumns,
    required this.onToggle,
  });

  final List<String> selectedColumns;
  final void Function(String column, bool selected) onToggle;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const ReportSectionLabel(
          title: '全部可选字段',
          icon: Icons.library_add_check_outlined,
          detail: '勾选后添加到已选列末尾',
        ),
        const SizedBox(height: 10),
        Expanded(child: ListView(children: _buildOptions(context))),
      ],
    );
  }

  List<Widget> _buildOptions(BuildContext context) {
    final result = <Widget>[];
    String? currentGroup;
    for (final column in ReportColumnCatalog.all) {
      final group = ReportColumnCatalog.groupLabel(column);
      if (group != currentGroup) {
        currentGroup = group;
        result.add(
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
            child: Text(
              group,
              style: Theme.of(context).textTheme.labelMedium?.copyWith(
                color: Theme.of(context).colorScheme.primary,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        );
      }
      final selected = selectedColumns.contains(column);
      result.add(
        CheckboxListTile(
          key: ValueKey('available-column-$column'),
          dense: true,
          controlAffinity: ListTileControlAffinity.leading,
          contentPadding: const EdgeInsets.symmetric(horizontal: 6),
          value: selected,
          title: Text(ReportColumnCatalog.label(column)),
          onChanged: (value) => onToggle(column, value == true),
        ),
      );
    }
    return result;
  }
}

class _PreviewMetrics extends StatelessWidget {
  const _PreviewMetrics({required this.preview});

  final AsyncValue<ReportPreview>? preview;

  @override
  Widget build(BuildContext context) {
    final value = preview;
    if (value == null) return const SizedBox.shrink();
    return value.when(
      data: (data) => ReportMetricStrip(
        metrics: [
          ReportMetric(
            label: '匹配人员',
            value: '${data.rowCount} 人',
            icon: Icons.people_outline_rounded,
          ),
          ReportMetric(
            label: '覆盖村数',
            value: '${data.villageCount} 个',
            icon: Icons.holiday_village_outlined,
            tone: ReportTagTone.info,
          ),
          ReportMetric(
            label: '年度信息未录',
            value: '${data.medicalMissingCount + data.socialMissingCount} 项',
            icon: Icons.pending_actions_outlined,
            tone: ReportTagTone.warning,
          ),
          ReportMetric(
            label: '异常人员',
            value: '${data.issueCount} 人',
            icon: Icons.report_problem_outlined,
            tone: data.issueCount == 0
                ? ReportTagTone.primary
                : ReportTagTone.error,
          ),
        ],
      ),
      loading: () => const LinearProgressIndicator(),
      error: (error, stackTrace) => ReportInlineNotice(
        icon: Icons.error_outline_rounded,
        text: '预览失败：$error',
        tone: ReportNoticeTone.error,
      ),
    );
  }
}

class _ReportSamplePanel extends StatelessWidget {
  const _ReportSamplePanel({required this.preview, required this.columns});

  final AsyncValue<ReportPreview>? preview;
  final List<String> columns;

  @override
  Widget build(BuildContext context) {
    return DashboardPanel(
      title: '结果预览',
      subtitle: '前 8 条样本 · ${columns.length} 个导出字段',
      icon: Icons.table_view_rounded,
      child: _buildContent(context),
    );
  }

  Widget _buildContent(BuildContext context) {
    final value = preview;
    if (value == null) {
      return const ReportEmptyState(
        icon: Icons.article_outlined,
        title: '请选择报表模板',
      );
    }
    return value.when(
      data: (data) {
        if (data.rows.isEmpty) {
          return Column(
            children: [
              _PreviewMetrics(preview: AsyncValue.data(data)),
              const SizedBox(height: 12),
              const ReportEmptyState(
                icon: Icons.search_off_rounded,
                title: '当前条件没有匹配人员',
                detail: '可调整年度、范围或报表模板后重新查看。',
              ),
            ],
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _PreviewMetrics(preview: AsyncValue.data(data)),
            const SizedBox(height: 12),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: DataTable(
                columns: [
                  for (final column in columns)
                    DataColumn(label: Text(ReportColumnCatalog.label(column))),
                ],
                rows: [
                  for (final row in data.sampleRows)
                    DataRow(
                      cells: [
                        for (final column in columns)
                          DataCell(
                            ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 220),
                              child: Text(
                                _previewValue(data, row, column),
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ),
                      ],
                    ),
                ],
              ),
            ),
          ],
        );
      },
      loading: () => const LinearProgressIndicator(),
      error: (error, stackTrace) => ListTile(
        leading: const Icon(Icons.error_outline_rounded),
        title: const Text('预览失败'),
        subtitle: Text('$error'),
      ),
    );
  }

  String _previewValue(
    ReportPreview preview,
    AdvancedQueryPersonRow row,
    String column,
  ) {
    final value = ReportColumnCatalog.valueFor(column, preview.criteria, row);
    final text = value?.toString() ?? '';
    return text.isEmpty ? '-' : text;
  }
}

class _RecentExportPanel extends StatelessWidget {
  const _RecentExportPanel({required this.logs});

  final List<ReportExportLog> logs;

  @override
  Widget build(BuildContext context) {
    return DashboardPanel(
      title: '最近导出记录',
      subtitle: '人员报表、批量导出和备份都会记录在这里。',
      icon: Icons.history_rounded,
      child: logs.isEmpty
          ? const ReportEmptyState(
              icon: Icons.history_toggle_off_rounded,
              title: '暂无导出记录',
            )
          : SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: DataTable(
                columns: const [
                  DataColumn(label: Text('时间')),
                  DataColumn(label: Text('类型')),
                  DataColumn(label: Text('文件')),
                  DataColumn(label: Text('行数')),
                  DataColumn(label: Text('模板')),
                  DataColumn(label: Text('操作人')),
                  DataColumn(label: Text('校验摘要')),
                ],
                rows: [
                  for (final log in logs)
                    DataRow(
                      cells: [
                        DataCell(Text(_formatDateTime(log.createdAt))),
                        DataCell(
                          ReportTag(
                            label: _exportTypeLabel(log.exportType),
                            tone: _exportTone(log.exportType),
                          ),
                        ),
                        DataCell(
                          ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 220),
                            child: Text(
                              log.fileName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ),
                        DataCell(Text('${log.rowCount}')),
                        DataCell(Text(_templateLabel(log))),
                        DataCell(Text(log.createdBy)),
                        DataCell(Text(_digestTail(log.fileDigestHmac))),
                      ],
                    ),
                ],
              ),
            ),
    );
  }

  String _exportTypeLabel(String value) {
    return switch (value) {
      'report_csv' => '报表',
      'csv' => '批量导出',
      'backup' => '备份',
      _ => value,
    };
  }

  ReportTagTone _exportTone(String value) {
    return switch (value) {
      'report_csv' => ReportTagTone.primary,
      'csv' => ReportTagTone.info,
      'backup' => ReportTagTone.warning,
      _ => ReportTagTone.neutral,
    };
  }

  String _templateLabel(ReportExportLog log) {
    final name = log.templateName;
    if (name == null || name.trim().isEmpty) return '-';
    final version = log.templateVersion;
    return version == null ? name : '$name v$version';
  }

  String _digestTail(String digest) {
    if (digest.length <= 12) return digest;
    return '...${digest.substring(digest.length - 12)}';
  }
}

class _YearDropdown extends StatelessWidget {
  const _YearDropdown({required this.year, required this.onChanged});

  final int year;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final currentYear = DateTime.now().year;
    final years = <int>{
      currentYear + 1,
      currentYear,
      currentYear - 1,
      currentYear - 2,
      currentYear - 3,
      currentYear - 4,
      currentYear - 5,
      year,
    }.toList()..sort((a, b) => b.compareTo(a));
    return DropdownButtonFormField<int>(
      key: ValueKey('report-year-$year'),
      initialValue: year,
      decoration: const InputDecoration(
        labelText: '年度',
        border: OutlineInputBorder(),
      ),
      items: [
        for (final item in years)
          DropdownMenuItem(value: item, child: Text('$item')),
      ],
      onChanged: (value) {
        if (value != null) onChanged(value);
      },
    );
  }
}

class _VillageDropdown extends StatelessWidget {
  const _VillageDropdown({
    required this.villages,
    required this.villageId,
    required this.onChanged,
  });

  final AsyncValue<List<VillageOption>> villages;
  final String? villageId;
  final ValueChanged<String?> onChanged;

  @override
  Widget build(BuildContext context) {
    return villages.when(
      data: (items) => DropdownButtonFormField<String>(
        key: ValueKey('report-village-${villageId ?? 'all'}'),
        initialValue: villageId ?? '',
        isExpanded: true,
        decoration: const InputDecoration(
          labelText: '范围',
          border: OutlineInputBorder(),
        ),
        items: [
          const DropdownMenuItem(value: '', child: Text('全镇')),
          for (final village in items)
            DropdownMenuItem(value: village.id, child: Text(village.name)),
        ],
        onChanged: (value) =>
            onChanged(value == null || value.isEmpty ? null : value),
      ),
      loading: () => const TextField(
        enabled: false,
        decoration: InputDecoration(
          labelText: '范围',
          border: OutlineInputBorder(),
        ),
      ),
      error: (error, stackTrace) => TextField(
        enabled: false,
        decoration: InputDecoration(
          labelText: '范围加载失败',
          hintText: '$error',
          border: const OutlineInputBorder(),
        ),
      ),
    );
  }
}

String _formatDateTime(DateTime value) {
  final local = value.toLocal();
  String two(int number) => number.toString().padLeft(2, '0');
  return '${local.year}-${two(local.month)}-${two(local.day)} '
      '${two(local.hour)}:${two(local.minute)}';
}
