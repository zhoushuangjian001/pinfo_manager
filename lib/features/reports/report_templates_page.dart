import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/session/package_session.dart';
import '../../application/annual/annual_models.dart';
import '../../application/people/person_options.dart';
import '../../application/query/query_models.dart';
import '../../application/reports/report_models.dart';
import '../../application/reports/report_service.dart';
import '../dashboard/dashboard_widgets.dart';
import '../shared/page_layout/workbench_page_scaffold.dart';
import 'report_ui.dart';

class ReportTemplatesPage extends ConsumerStatefulWidget {
  const ReportTemplatesPage({super.key});

  @override
  ConsumerState<ReportTemplatesPage> createState() =>
      _ReportTemplatesPageState();
}

class _ReportTemplatesPageState extends ConsumerState<ReportTemplatesPage> {
  bool _isRunning = false;
  String? _resultText;
  String? _errorText;

  @override
  Widget build(BuildContext context) {
    final writeContext = ref.watch(currentWriteContextProvider);
    final templates = ref.watch(reportTemplateManagementProvider);

    return WorkbenchPageScaffold(
      title: '报表模板管理',
      description: '维护报表口径、筛选规则和导出字段，保留模板版本及历史使用记录。',
      type: WorkbenchPageType.workflow,
      parentLabel: '报表中心',
      onBack: () => context.go('/app/reports'),
      backTooltip: '返回报表中心',
      secondaryActions: [
        WorkbenchPageAction.icon(
          onPressed: writeContext == null || _isRunning
              ? null
              : () {
                  ref.invalidate(reportTemplateManagementProvider);
                  ref.invalidate(activeReportTemplatesProvider);
                  ref.invalidate(reportCenterSnapshotProvider);
                },
          icon: Icons.refresh_rounded,
          tooltip: '刷新报表模板',
        ),
      ],
      primaryAction: WorkbenchPageAction.primary(
        onPressed: writeContext == null || _isRunning
            ? null
            : () => _openTemplateDialog(),
        icon: Icons.add_rounded,
        label: '新增模板',
      ),
      children: [
        if (writeContext == null)
          const ListTile(
            leading: Icon(Icons.lock_outline_rounded),
            title: Text('请先打开并登录数据包'),
          )
        else
          templates.when(
            data: (items) => ReportTemplateManagementContent(
              templates: items,
              isRunning: _isRunning,
              resultText: _resultText,
              errorText: _errorText,
              onRestoreDefaults: _restoreDefaults,
              onEdit: _openTemplateDialog,
              onToggleActive: _toggleActive,
              onDelete: _deleteTemplate,
            ),
            loading: () => const LinearProgressIndicator(),
            error: (error, stackTrace) => ReportInlineNotice(
              icon: Icons.error_outline_rounded,
              text: '模板加载失败：$error',
              tone: ReportNoticeTone.error,
            ),
          ),
      ],
    );
  }

  Future<void> _openTemplateDialog([ReportTemplate? template]) async {
    final writeContext = ref.read(currentWriteContextProvider);
    if (writeContext == null || _isRunning) return;

    final draft = await showReportTemplateDialog(context, initial: template);
    if (draft == null || !mounted) return;

    setState(() {
      _isRunning = true;
      _resultText = null;
      _errorText = null;
    });

    try {
      final service = ref.read(reportServiceProvider);
      if (template == null) {
        await service.createTemplate(writeContext, draft);
        _setResult('模板已新增。');
      } else {
        await service.createTemplateVersion(
          writeContext,
          templateId: template.id,
          draft: draft,
        );
        _setResult('模板已保存为新版本。');
      }
      _invalidateReports();
    } on Object catch (error) {
      _setError('$error');
    } finally {
      if (mounted) setState(() => _isRunning = false);
    }
  }

  Future<void> _toggleActive(ReportTemplate template, bool value) async {
    final writeContext = ref.read(currentWriteContextProvider);
    if (writeContext == null || _isRunning) return;

    setState(() {
      _isRunning = true;
      _resultText = null;
      _errorText = null;
    });

    try {
      await ref
          .read(reportServiceProvider)
          .setTemplateActive(
            writeContext,
            templateId: template.id,
            isActive: value,
          );
      _setResult(value ? '模板已启用。' : '模板已停用。');
      _invalidateReports();
    } on Object catch (error) {
      _setError('$error');
    } finally {
      if (mounted) setState(() => _isRunning = false);
    }
  }

  Future<void> _deleteTemplate(ReportTemplate template) async {
    final writeContext = ref.read(currentWriteContextProvider);
    if (writeContext == null || _isRunning) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('删除模板'),
        content: Text(
          '确认删除“${template.name} v${template.templateVersion}”？历史导出记录仍会保留模板名称和版本。',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('取消'),
          ),
          FilledButton.icon(
            onPressed: () => Navigator.of(context).pop(true),
            icon: const Icon(Icons.delete_outline_rounded),
            label: const Text('删除'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() {
      _isRunning = true;
      _resultText = null;
      _errorText = null;
    });

    try {
      await ref
          .read(reportServiceProvider)
          .deleteTemplate(writeContext, templateId: template.id);
      _setResult('模板已删除。');
      _invalidateReports();
    } on Object catch (error) {
      _setError('$error');
    } finally {
      if (mounted) setState(() => _isRunning = false);
    }
  }

  Future<void> _restoreDefaults() async {
    final writeContext = ref.read(currentWriteContextProvider);
    if (writeContext == null || _isRunning) return;

    setState(() {
      _isRunning = true;
      _resultText = null;
      _errorText = null;
    });

    try {
      await ref
          .read(reportServiceProvider)
          .restoreDefaultTemplates(writeContext);
      _setResult('内置模板已检查并恢复。');
      _invalidateReports();
    } on Object catch (error) {
      _setError('$error');
    } finally {
      if (mounted) setState(() => _isRunning = false);
    }
  }

  void _invalidateReports() {
    ref.invalidate(reportTemplateManagementProvider);
    ref.invalidate(activeReportTemplatesProvider);
    ref.invalidate(reportCenterSnapshotProvider);
    ref.invalidate(recentReportExportsProvider);
  }

  void _setResult(String text) {
    if (!mounted) return;
    setState(() {
      _resultText = text;
      _errorText = null;
    });
  }

  void _setError(String text) {
    if (!mounted) return;
    setState(() {
      _resultText = null;
      _errorText = text;
    });
  }
}

class ReportTemplateManagementContent extends StatelessWidget {
  const ReportTemplateManagementContent({
    super.key,
    required this.templates,
    required this.isRunning,
    required this.resultText,
    required this.errorText,
    required this.onRestoreDefaults,
    required this.onEdit,
    required this.onToggleActive,
    required this.onDelete,
  });

  final List<ReportTemplate> templates;
  final bool isRunning;
  final String? resultText;
  final String? errorText;
  final VoidCallback onRestoreDefaults;
  final ValueChanged<ReportTemplate> onEdit;
  final void Function(ReportTemplate template, bool value) onToggleActive;
  final ValueChanged<ReportTemplate> onDelete;

  @override
  Widget build(BuildContext context) {
    return Column(
      key: const ValueKey('report-template-management-content'),
      children: [
        _TemplateToolbar(
          templates: templates,
          isRunning: isRunning,
          resultText: resultText,
          errorText: errorText,
          onRestoreDefaults: onRestoreDefaults,
        ),
        const SizedBox(height: 16),
        _TemplateListPanel(
          templates: templates,
          isRunning: isRunning,
          onEdit: onEdit,
          onToggleActive: onToggleActive,
          onDelete: onDelete,
        ),
      ],
    );
  }
}

class _TemplateToolbar extends StatelessWidget {
  const _TemplateToolbar({
    required this.templates,
    required this.isRunning,
    required this.resultText,
    required this.errorText,
    required this.onRestoreDefaults,
  });

  final List<ReportTemplate> templates;
  final bool isRunning;
  final String? resultText;
  final String? errorText;
  final VoidCallback onRestoreDefaults;

  @override
  Widget build(BuildContext context) {
    final activeCount = templates.where((item) => item.isActive).length;
    final inactiveCount = templates
        .where((item) => item.status == ReportTemplateStatus.inactive)
        .length;
    final historyCount = templates
        .where((item) => item.status == ReportTemplateStatus.superseded)
        .length;
    final customCount = templates
        .where((item) => item.templateType == ReportTemplateType.custom)
        .length;
    return DashboardPanel(
      title: '模板概览',
      subtitle: '当前模板状态与版本构成',
      icon: Icons.rule_folder_outlined,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ReportMetricStrip(
            metrics: [
              ReportMetric(
                label: '启用模板',
                value: '$activeCount 个',
                icon: Icons.check_circle_outline_rounded,
              ),
              ReportMetric(
                label: '停用模板',
                value: '$inactiveCount 个',
                icon: Icons.pause_circle_outline_rounded,
                tone: ReportTagTone.warning,
              ),
              ReportMetric(
                label: '历史版本',
                value: '$historyCount 个',
                icon: Icons.history_rounded,
                tone: ReportTagTone.info,
              ),
              ReportMetric(
                label: '自定义模板',
                value: '$customCount 个',
                icon: Icons.tune_rounded,
                tone: ReportTagTone.neutral,
              ),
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
          const SizedBox(height: 12),
          Align(
            alignment: Alignment.centerRight,
            child: OutlinedButton.icon(
              onPressed: isRunning ? null : onRestoreDefaults,
              icon: const Icon(Icons.settings_backup_restore_rounded),
              label: const Text('恢复内置模板'),
            ),
          ),
        ],
      ),
    );
  }
}

class _TemplateListPanel extends StatelessWidget {
  const _TemplateListPanel({
    required this.templates,
    required this.isRunning,
    required this.onEdit,
    required this.onToggleActive,
    required this.onDelete,
  });

  final List<ReportTemplate> templates;
  final bool isRunning;
  final ValueChanged<ReportTemplate> onEdit;
  final void Function(ReportTemplate template, bool value) onToggleActive;
  final ValueChanged<ReportTemplate> onDelete;

  @override
  Widget build(BuildContext context) {
    return DashboardPanel(
      title: '模板列表',
      subtitle: '停用后不会出现在报表生成页；历史版本只用于追溯。',
      icon: Icons.article_rounded,
      child: templates.isEmpty
          ? const ReportEmptyState(
              icon: Icons.article_outlined,
              title: '暂无模板',
              detail: '可新增自定义模板或恢复内置模板。',
            )
          : SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: DataTable(
                dataRowMinHeight: 58,
                dataRowMaxHeight: 66,
                columns: const [
                  DataColumn(label: Text('模板')),
                  DataColumn(label: Text('类型')),
                  DataColumn(label: Text('版本')),
                  DataColumn(label: Text('状态')),
                  DataColumn(label: Text('字段')),
                  DataColumn(label: Text('更新时间')),
                  DataColumn(label: Text('操作')),
                ],
                rows: [
                  for (final template in templates)
                    DataRow(
                      cells: [
                        DataCell(
                          ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 260),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  template.name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: Theme.of(context).textTheme.bodyMedium
                                      ?.copyWith(fontWeight: FontWeight.w700),
                                ),
                                if (template.definition.description
                                    .trim()
                                    .isNotEmpty) ...[
                                  const SizedBox(height: 2),
                                  Text(
                                    template.definition.description,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: Theme.of(
                                      context,
                                    ).textTheme.bodySmall,
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ),
                        DataCell(
                          ReportTag(
                            label: ReportTemplateType.label(
                              template.templateType,
                            ),
                            tone: _templateTypeTone(template.templateType),
                          ),
                        ),
                        DataCell(Text('v${template.templateVersion}')),
                        DataCell(
                          ReportTemplateStatusTag(status: template.status),
                        ),
                        DataCell(Text('${template.definition.columns.length}')),
                        DataCell(Text(_formatDateTime(template.updatedAt))),
                        DataCell(
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Tooltip(
                                message: template.isActive ? '停用' : '启用',
                                child: Switch(
                                  value: template.isActive,
                                  onChanged:
                                      isRunning ||
                                          template.status ==
                                              ReportTemplateStatus.superseded
                                      ? null
                                      : (value) =>
                                            onToggleActive(template, value),
                                ),
                              ),
                              IconButton(
                                tooltip: '编辑为新版本',
                                onPressed:
                                    isRunning ||
                                        template.status ==
                                            ReportTemplateStatus.superseded
                                    ? null
                                    : () => onEdit(template),
                                icon: const Icon(Icons.edit_rounded),
                              ),
                              IconButton(
                                tooltip: '删除',
                                onPressed: isRunning
                                    ? null
                                    : () => onDelete(template),
                                icon: const Icon(Icons.delete_outline_rounded),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                ],
              ),
            ),
    );
  }
}

ReportTagTone _templateTypeTone(String type) {
  return switch (type) {
    ReportTemplateType.personRoster => ReportTagTone.primary,
    ReportTemplateType.insurance => ReportTagTone.info,
    ReportTemplateType.dataQuality => ReportTagTone.warning,
    ReportTemplateType.custom => ReportTagTone.neutral,
    _ => ReportTagTone.neutral,
  };
}

Future<ReportTemplateDraft?> showReportTemplateDialog(
  BuildContext context, {
  ReportTemplate? initial,
}) async {
  final nameController = TextEditingController(text: initial?.name ?? '');
  final descriptionController = TextEditingController(
    text: initial?.definition.description ?? '',
  );
  var templateType = initial?.templateType ?? ReportTemplateType.custom;
  final criteria =
      initial?.definition.criteriaJson ?? const <String, Object?>{};
  var gender = _stringOrNull(criteria['gender']);
  var populationStatus = _stringOrNull(criteria['population_status']);
  var educationLevel = _stringOrNull(criteria['education_level']);
  var schoolStatus = _stringOrNull(criteria['school_status']);
  var maritalStatus = _stringOrNull(criteria['marital_status']);
  var workAbilityStatus = _stringOrNull(criteria['work_ability_status']);
  var medicalStatus = _stringOrNull(criteria['medical_status']);
  var socialStatus = _stringOrNull(criteria['social_status']);
  var householdFilter = _householdFilterFrom(criteria['household_filter']);
  var householdHeadFilter = _householdHeadFilterFrom(
    criteria['household_head_filter'],
    criteria['is_household_head'],
  );
  var specialGroupOnly = criteria['special_group_only'] == true;
  var issueCodes = _stringSet(criteria['issue_codes']);
  var selectedColumns =
      (initial?.definition.columns.toSet() ??
              ReportColumnCatalog.defaultColumns.toSet())
          .where(ReportColumnCatalog.all.contains)
          .toSet();
  if (selectedColumns.isEmpty) {
    selectedColumns = ReportColumnCatalog.defaultColumns.toSet();
  }

  try {
    return await showDialog<ReportTemplateDraft>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) {
          return AlertDialog(
            title: Text(initial == null ? '新增报表模板' : '编辑为新版本'),
            content: SizedBox(
              width: 720,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 12,
                      runSpacing: 12,
                      children: [
                        SizedBox(
                          width: 340,
                          child: TextField(
                            controller: nameController,
                            decoration: const InputDecoration(
                              labelText: '模板名称',
                              border: OutlineInputBorder(),
                            ),
                          ),
                        ),
                        SizedBox(
                          width: 220,
                          child: DropdownButtonFormField<String>(
                            initialValue: templateType,
                            decoration: const InputDecoration(
                              labelText: '模板类型',
                              border: OutlineInputBorder(),
                            ),
                            items: [
                              for (final type in ReportTemplateType.all)
                                DropdownMenuItem(
                                  value: type,
                                  child: Text(ReportTemplateType.label(type)),
                                ),
                            ],
                            onChanged: (value) {
                              if (value != null) {
                                setDialogState(() => templateType = value);
                              }
                            },
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: descriptionController,
                      minLines: 2,
                      maxLines: 3,
                      decoration: const InputDecoration(
                        labelText: '模板说明',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 18),
                    const ReportSectionLabel(
                      title: '筛选条件',
                      icon: Icons.filter_alt_outlined,
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 12,
                      runSpacing: 12,
                      children: [
                        _DialogDropdown<String>(
                          width: 130,
                          label: '性别',
                          value: gender ?? '',
                          items: const [
                            DropdownMenuItem(value: '', child: Text('全部')),
                            DropdownMenuItem(value: '男', child: Text('男')),
                            DropdownMenuItem(value: '女', child: Text('女')),
                          ],
                          onChanged: (value) => setDialogState(
                            () => gender = _emptyToNull(value),
                          ),
                        ),
                        _DialogDropdown<String>(
                          width: 150,
                          label: '人口状态',
                          value: populationStatus ?? '',
                          items: _personOptionItems(
                            PersonOptions.populationStatuses,
                          ),
                          onChanged: (value) => setDialogState(
                            () => populationStatus = _emptyToNull(value),
                          ),
                        ),
                        _DialogDropdown<HouseholdFilter>(
                          width: 150,
                          label: '入户状态',
                          value: householdFilter,
                          items: const [
                            DropdownMenuItem(
                              value: HouseholdFilter.any,
                              child: Text('未选择'),
                            ),
                            DropdownMenuItem(
                              value: HouseholdFilter.all,
                              child: Text('全部'),
                            ),
                            DropdownMenuItem(
                              value: HouseholdFilter.inHousehold,
                              child: Text('已入户'),
                            ),
                            DropdownMenuItem(
                              value: HouseholdFilter.notInHousehold,
                              child: Text('未入户'),
                            ),
                          ],
                          onChanged: (value) {
                            if (value != null) {
                              setDialogState(() => householdFilter = value);
                            }
                          },
                        ),
                        _DialogDropdown<String>(
                          width: 170,
                          label: '最高学历',
                          value: educationLevel ?? '',
                          items: _personOptionItems(
                            PersonOptions.educationLevels,
                          ),
                          onChanged: (value) => setDialogState(
                            () => educationLevel = _emptyToNull(value),
                          ),
                        ),
                        _DialogDropdown<String>(
                          width: 170,
                          label: '在校状态',
                          value: schoolStatus ?? '',
                          items: _personOptionItems(
                            PersonOptions.schoolStatuses,
                          ),
                          onChanged: (value) => setDialogState(
                            () => schoolStatus = _emptyToNull(value),
                          ),
                        ),
                        _DialogDropdown<String>(
                          width: 170,
                          label: '婚姻状态',
                          value: maritalStatus ?? '',
                          items: _personOptionItems(
                            PersonOptions.maritalStatuses,
                          ),
                          onChanged: (value) => setDialogState(
                            () => maritalStatus = _emptyToNull(value),
                          ),
                        ),
                        _DialogDropdown<String>(
                          width: 170,
                          label: '劳动能力',
                          value: workAbilityStatus ?? '',
                          items: _personOptionItems(
                            PersonOptions.workAbilityStatuses,
                          ),
                          onChanged: (value) => setDialogState(
                            () => workAbilityStatus = _emptyToNull(value),
                          ),
                        ),
                        _DialogDropdown<HouseholdHeadFilter>(
                          width: 150,
                          label: '户主筛选',
                          value: householdHeadFilter,
                          items: const [
                            DropdownMenuItem(
                              value: HouseholdHeadFilter.any,
                              child: Text('未选择'),
                            ),
                            DropdownMenuItem(
                              value: HouseholdHeadFilter.all,
                              child: Text('全部'),
                            ),
                            DropdownMenuItem(
                              value: HouseholdHeadFilter.head,
                              child: Text('仅户主'),
                            ),
                            DropdownMenuItem(
                              value: HouseholdHeadFilter.member,
                              child: Text('非户主'),
                            ),
                          ],
                          onChanged: (value) {
                            if (value != null) {
                              setDialogState(() => householdHeadFilter = value);
                            }
                          },
                        ),
                        _DialogDropdown<String>(
                          width: 170,
                          label: '医保状态',
                          value: medicalStatus ?? '',
                          items: _statusItems(
                            AnnualRecordOptions.medicalStatuses,
                          ),
                          onChanged: (value) => setDialogState(
                            () => medicalStatus = _emptyToNull(value),
                          ),
                        ),
                        _DialogDropdown<String>(
                          width: 170,
                          label: '社保状态',
                          value: socialStatus ?? '',
                          items: _statusItems(
                            AnnualRecordOptions.socialStatuses,
                          ),
                          onChanged: (value) => setDialogState(
                            () => socialStatus = _emptyToNull(value),
                          ),
                        ),
                        FilterChip(
                          selected: specialGroupOnly,
                          label: const Text('仅特殊群体'),
                          avatar: const Icon(Icons.diversity_3_outlined),
                          onSelected: (selected) =>
                              setDialogState(() => specialGroupOnly = selected),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final code in QueryIssueOptions.all)
                          FilterChip(
                            selected: issueCodes.contains(code),
                            label: Text(QueryIssueOptions.label(code)),
                            onSelected: (selected) {
                              setDialogState(() {
                                final next = {...issueCodes};
                                if (selected) {
                                  next.add(code);
                                } else {
                                  next.remove(code);
                                }
                                issueCodes = next;
                              });
                            },
                          ),
                      ],
                    ),
                    const SizedBox(height: 18),
                    ReportSectionLabel(
                      title: '导出字段',
                      icon: Icons.view_column_outlined,
                      detail: '已选择 ${selectedColumns.length} 项',
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final column in ReportColumnCatalog.all)
                          FilterChip(
                            selected: selectedColumns.contains(column),
                            label: Text(ReportColumnCatalog.label(column)),
                            onSelected: (selected) {
                              setDialogState(() {
                                final next = {...selectedColumns};
                                if (selected) {
                                  next.add(column);
                                } else {
                                  next.remove(column);
                                }
                                selectedColumns = next;
                              });
                            },
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('取消'),
              ),
              FilledButton.icon(
                onPressed: selectedColumns.isEmpty
                    ? null
                    : () {
                        final criteriaJson = <String, Object?>{
                          ...criteria,
                          'security_type':
                              _stringOrNull(criteria['security_type']) ??
                              AnnualRecordOptions.defaultSecurityType,
                          'household_filter': householdFilter.name,
                          'household_head_filter': householdHeadFilter.name,
                        };
                        _setStringCriteria(criteriaJson, 'gender', gender);
                        _setStringCriteria(
                          criteriaJson,
                          'population_status',
                          populationStatus,
                        );
                        _setStringCriteria(
                          criteriaJson,
                          'education_level',
                          educationLevel,
                        );
                        _setStringCriteria(
                          criteriaJson,
                          'school_status',
                          schoolStatus,
                        );
                        _setStringCriteria(
                          criteriaJson,
                          'marital_status',
                          maritalStatus,
                        );
                        _setStringCriteria(
                          criteriaJson,
                          'work_ability_status',
                          workAbilityStatus,
                        );
                        _setStringCriteria(
                          criteriaJson,
                          'medical_status',
                          medicalStatus,
                        );
                        _setStringCriteria(
                          criteriaJson,
                          'social_status',
                          socialStatus,
                        );
                        _setBoolCriteria(
                          criteriaJson,
                          'is_household_head',
                          switch (householdHeadFilter) {
                            HouseholdHeadFilter.head => true,
                            HouseholdHeadFilter.member => false,
                            HouseholdHeadFilter.any ||
                            HouseholdHeadFilter.all => null,
                          },
                        );
                        _setBoolCriteria(
                          criteriaJson,
                          'special_group_only',
                          specialGroupOnly ? true : null,
                        );
                        if (issueCodes.isNotEmpty) {
                          criteriaJson['issue_codes'] = issueCodes.toList()
                            ..sort();
                        } else {
                          criteriaJson.remove('issue_codes');
                        }
                        Navigator.of(context).pop(
                          ReportTemplateDraft(
                            name: nameController.text,
                            templateType: templateType,
                            description: descriptionController.text,
                            criteriaJson: criteriaJson,
                            columns: [
                              for (final column in ReportColumnCatalog.all)
                                if (selectedColumns.contains(column)) column,
                            ],
                            builtinKey: initial?.definition.builtinKey,
                          ),
                        );
                      },
                icon: const Icon(Icons.save_rounded),
                label: Text(initial == null ? '新增模板' : '保存新版本'),
              ),
            ],
          );
        },
      ),
    );
  } finally {
    nameController.dispose();
    descriptionController.dispose();
  }
}

class _DialogDropdown<T> extends StatelessWidget {
  const _DialogDropdown({
    required this.width,
    required this.label,
    required this.value,
    required this.items,
    required this.onChanged,
  });

  final double width;
  final String label;
  final T value;
  final List<DropdownMenuItem<T>> items;
  final ValueChanged<T?> onChanged;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: width,
      child: DropdownButtonFormField<T>(
        initialValue: value,
        isExpanded: true,
        decoration: InputDecoration(
          labelText: label,
          border: const OutlineInputBorder(),
        ),
        items: items,
        onChanged: onChanged,
      ),
    );
  }
}

List<DropdownMenuItem<String>> _statusItems(List<String> statuses) {
  return [
    const DropdownMenuItem(value: '', child: Text('全部')),
    const DropdownMenuItem(value: 'not_recorded', child: Text('未录入')),
    for (final status in statuses)
      DropdownMenuItem(
        value: status,
        child: Text(AnnualRecordOptions.statusLabel(status)),
      ),
  ];
}

List<DropdownMenuItem<String>> _personOptionItems(List<PersonOption> options) {
  return [
    const DropdownMenuItem(value: '', child: Text('全部')),
    for (final option in options)
      DropdownMenuItem(
        value: option.code,
        child: Text(option.label, maxLines: 1, overflow: TextOverflow.ellipsis),
      ),
  ];
}

Set<String> _stringSet(Object? value) {
  if (value is! List) return const <String>{};
  return {
    for (final item in value)
      if (item is String && item.trim().isNotEmpty) item.trim(),
  };
}

void _setStringCriteria(
  Map<String, Object?> criteriaJson,
  String key,
  String? value,
) {
  final trimmed = value?.trim();
  if (trimmed == null || trimmed.isEmpty) {
    criteriaJson.remove(key);
  } else {
    criteriaJson[key] = trimmed;
  }
}

void _setBoolCriteria(
  Map<String, Object?> criteriaJson,
  String key,
  bool? value,
) {
  if (value == null) {
    criteriaJson.remove(key);
  } else {
    criteriaJson[key] = value;
  }
}

String? _stringOrNull(Object? value) {
  if (value is! String) return null;
  final trimmed = value.trim();
  return trimmed.isEmpty ? null : trimmed;
}

String? _emptyToNull(String? value) {
  final trimmed = value?.trim();
  return trimmed == null || trimmed.isEmpty ? null : trimmed;
}

HouseholdFilter _householdFilterFrom(Object? value) {
  final name = value is String ? value : HouseholdFilter.any.name;
  return HouseholdFilter.values.firstWhere(
    (item) => item.name == name,
    orElse: () => HouseholdFilter.any,
  );
}

HouseholdHeadFilter _householdHeadFilterFrom(
  Object? value,
  Object? legacyValue,
) {
  if (value is String) {
    return HouseholdHeadFilter.values.firstWhere(
      (item) => item.name == value,
      orElse: () => HouseholdHeadFilter.any,
    );
  }
  return switch (legacyValue) {
    true => HouseholdHeadFilter.head,
    false => HouseholdHeadFilter.member,
    _ => HouseholdHeadFilter.any,
  };
}

String _formatDateTime(DateTime value) {
  final local = value.toLocal();
  String two(int number) => number.toString().padLeft(2, '0');
  return '${local.year}-${two(local.month)}-${two(local.day)} '
      '${two(local.hour)}:${two(local.minute)}';
}
