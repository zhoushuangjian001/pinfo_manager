import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/session/package_session.dart';
import '../../application/annual/annual_models.dart';
import '../../application/batch/batch_models.dart';
import '../../application/batch/batch_person_fields.dart';
import '../../application/batch/batch_service.dart';
import '../../application/common/write_context.dart';
import '../../application/people/person_age.dart';
import '../../application/people/person_models.dart';
import '../../application/people/person_options.dart';
import '../../application/people/people_service.dart';
import '../../application/query/query_models.dart';
import '../../application/query/query_service.dart';
import '../../application/tags/tag_models.dart';
import '../../application/tags/tag_service.dart';
import '../shared/app_notifications.dart';
import '../shared/page_layout/workbench_page_scaffold.dart';

enum _BatchAction { updatePerson, updateMedical, updateSocial, exportCsv }

const String _batchAllFilterValue = '__batch_all_filter__';

String _batchActionLabel(_BatchAction action) {
  return switch (action) {
    _BatchAction.updatePerson => '人员档案',
    _BatchAction.updateMedical => '年度医保',
    _BatchAction.updateSocial => '年度社保',
    _BatchAction.exportCsv => '导出名单',
  };
}

IconData _batchActionIcon(_BatchAction action) {
  return switch (action) {
    _BatchAction.updatePerson => Icons.manage_accounts_outlined,
    _BatchAction.updateMedical => Icons.medical_information_outlined,
    _BatchAction.updateSocial => Icons.account_balance_wallet_outlined,
    _BatchAction.exportCsv => Icons.ios_share_rounded,
  };
}

enum _AnnualBatchFieldValueType { status, date, amount, text }

class _AnnualBatchFieldDefinition {
  const _AnnualBatchFieldDefinition({
    required this.key,
    required this.label,
    required this.groupLabel,
    required this.valueType,
    required this.hintText,
    this.canClear = true,
  });

  final String key;
  final String label;
  final String groupLabel;
  final _AnnualBatchFieldValueType valueType;
  final String hintText;
  final bool canClear;
}

const _medicalBatchFieldDefinitions = <_AnnualBatchFieldDefinition>[
  _AnnualBatchFieldDefinition(
    key: 'status',
    label: '医保状态',
    groupLabel: '年度医保',
    valueType: _AnnualBatchFieldValueType.status,
    hintText: '选择医保状态',
    canClear: false,
  ),
  _AnnualBatchFieldDefinition(
    key: 'paid_at',
    label: '缴费日期',
    groupLabel: '年度医保',
    valueType: _AnnualBatchFieldValueType.date,
    hintText: 'YYYY-MM-DD',
  ),
  _AnnualBatchFieldDefinition(
    key: 'amount',
    label: '金额（元）',
    groupLabel: '年度医保',
    valueType: _AnnualBatchFieldValueType.amount,
    hintText: '输入金额',
  ),
  _AnnualBatchFieldDefinition(
    key: 'payment_place',
    label: '缴费地',
    groupLabel: '年度医保',
    valueType: _AnnualBatchFieldValueType.text,
    hintText: '输入缴费地',
  ),
  _AnnualBatchFieldDefinition(
    key: 'exempt_reason',
    label: '免缴原因',
    groupLabel: '年度医保',
    valueType: _AnnualBatchFieldValueType.text,
    hintText: '输入免缴原因',
  ),
];

const _socialBatchFieldDefinitions = <_AnnualBatchFieldDefinition>[
  _AnnualBatchFieldDefinition(
    key: 'status',
    label: '社保状态',
    groupLabel: '年度社保',
    valueType: _AnnualBatchFieldValueType.status,
    hintText: '选择社保状态',
    canClear: false,
  ),
  _AnnualBatchFieldDefinition(
    key: 'payment_place',
    label: '缴费地',
    groupLabel: '年度社保',
    valueType: _AnnualBatchFieldValueType.text,
    hintText: '输入缴费地',
  ),
  _AnnualBatchFieldDefinition(
    key: 'payment_source',
    label: '缴费来源',
    groupLabel: '年度社保',
    valueType: _AnnualBatchFieldValueType.text,
    hintText: '输入缴费来源',
  ),
  _AnnualBatchFieldDefinition(
    key: 'remark',
    label: '备注',
    groupLabel: '年度社保',
    valueType: _AnnualBatchFieldValueType.text,
    hintText: '输入备注',
  ),
];

class _BatchExecutionSnapshot {
  const _BatchExecutionSnapshot({
    required this.action,
    required this.targetPreview,
    required this.personPreview,
    required this.annualPreview,
    required this.reviewDetails,
    required this.criteriaLabels,
    required this.securityType,
    required this.annualMutations,
  });

  final _BatchAction action;
  final BatchPreview targetPreview;
  final BatchPersonChangePreview? personPreview;
  final BatchAnnualChangePreview? annualPreview;
  final List<_ReviewDetailData> reviewDetails;
  final List<String> criteriaLabels;
  final String? securityType;
  final List<BatchAnnualFieldMutation> annualMutations;
}

class BatchPage extends ConsumerStatefulWidget {
  const BatchPage({super.key, this.initialCriteria});

  final AdvancedQueryCriteria? initialCriteria;

  @override
  ConsumerState<BatchPage> createState() => _BatchPageState();
}

class _BatchPageState extends ConsumerState<BatchPage> {
  int? _year;
  String? _securityType;
  AdvancedQueryCriteria? _importedCriteria;
  AdvancedQueryCriteria? _submittedCriteria;
  String? _villageId;
  String? _gender;
  String? _populationStatus;
  HouseholdFilter _householdFilter = HouseholdFilter.any;
  String? _medicalStatus;
  String? _socialStatus;
  Set<String> _issueCodes = const <String>{};

  _BatchAction? _action;
  String? _targetMedicalStatus;
  String? _targetSecurityType;
  String? _targetSocialStatus;
  final List<_PersonMutationDraft> _personMutations = [];
  final Set<String> _selectedMedicalFieldKeys = <String>{};
  final Set<String> _selectedSocialFieldKeys = <String>{};
  final Map<String, BatchFieldMutationOperation> _medicalFieldOperations = {};
  final Map<String, BatchFieldMutationOperation> _socialFieldOperations = {};
  BatchPersonChangePreview? _personChangePreview;
  BatchAnnualChangePreview? _annualChangePreview;
  int _changePreviewGeneration = 0;
  int _worklistPageIndex = 0;
  bool _isChangePreviewLoading = false;
  bool _isRunning = false;
  bool _hasUnsubmittedCriteria = false;
  bool _showTargetFilters = true;

  int get _worklistPageSize => _batchReviewPageSize(
    _submittedCriteria,
    configuredFieldCount: _configuredBatchFieldCount(),
  );
  bool _requiresPreviewRefresh = false;
  String? _resultText;
  String? _errorText;
  String? _changePreviewErrorText;

  final _keywordController = TextEditingController();
  final _paidAtController = TextEditingController();
  final _amountController = TextEditingController();
  final _medicalPlaceController = TextEditingController();
  final _exemptReasonController = TextEditingController();
  final _socialPlaceController = TextEditingController();
  final _socialSourceController = TextEditingController();
  final _socialRemarkController = TextEditingController();

  @override
  void initState() {
    super.initState();
    final initialCriteria = widget.initialCriteria == null
        ? null
        : _normalizeBatchCriteria(widget.initialCriteria!);
    if (initialCriteria?.hasExplicitFilters ?? false) {
      _importedCriteria = initialCriteria;
      _year = initialCriteria!.year;
      _securityType = initialCriteria.securityType;
    }
  }

  @override
  void didUpdateWidget(covariant BatchPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.initialCriteria == oldWidget.initialCriteria) return;
    final previousYear = _year;
    final initialCriteria = widget.initialCriteria == null
        ? null
        : _normalizeBatchCriteria(widget.initialCriteria!);
    _importedCriteria = initialCriteria?.hasExplicitFilters ?? false
        ? initialCriteria
        : null;
    _submittedCriteria = null;
    _hasUnsubmittedCriteria = false;
    if (_importedCriteria != null) {
      _year = _importedCriteria!.year;
      _securityType = _importedCriteria!.securityType;
      if (_year != previousYear) _paidAtController.clear();
    } else {
      _resetLocalCriteriaDraft();
    }
    _showTargetFilters = true;
    _requiresPreviewRefresh = false;
    _invalidateChangePreview(resetPage: true);
  }

  @override
  void dispose() {
    _keywordController.dispose();
    _paidAtController.dispose();
    _amountController.dispose();
    _medicalPlaceController.dispose();
    _exemptReasonController.dispose();
    _socialPlaceController.dispose();
    _socialSourceController.dispose();
    _socialRemarkController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final writeContext = ref.watch(currentWriteContextProvider);
    ref.listen<WriteContext?>(currentWriteContextProvider, (previous, next) {
      if (_sameWriteContextIdentity(previous, next) || !mounted) return;
      setState(() {
        _importedCriteria = null;
        _submittedCriteria = null;
        _resetLocalCriteriaDraft();
        _hasUnsubmittedCriteria = false;
        _invalidateChangePreview(resetPage: true);
        _requiresPreviewRefresh = false;
      });
    });
    final villages = ref.watch(villageOptionsProvider);
    final importedCriteria = _importedCriteria;
    final villageItems = villages.valueOrNull;
    final invalidLocalVillageSelection =
        importedCriteria == null &&
        _villageId != null &&
        _villageId != _batchAllFilterValue &&
        !villages.isLoading &&
        !villages.hasError &&
        villageItems != null &&
        !villageItems.any((village) => village.id == _villageId);
    final villageAllNeedsOptions =
        importedCriteria == null && _villageId == _batchAllFilterValue;
    final villageAllReady =
        !villageAllNeedsOptions ||
        (!villages.isLoading &&
            !villages.hasError &&
            (villageItems?.isNotEmpty ?? false));
    final villageAllNeedsResolution =
        villageAllNeedsOptions &&
        _submittedCriteria == null &&
        !villageAllReady;
    final draftCriteria = importedCriteria == null && villageAllReady
        ? _localDraftCriteria(villageItems ?? const <VillageOption>[])
        : null;
    final hasDraftExplicitCriteria =
        importedCriteria?.hasExplicitFilters ??
        draftCriteria?.hasExplicitFilters ??
        false;
    final hasUnsubmittedCriteria = importedCriteria != null
        ? _submittedCriteria == null
        : _hasUnsubmittedCriteria || invalidLocalVillageSelection;
    final hasQueryScopeSelection =
        importedCriteria == null && (_year != null || _securityType != null);
    final criteria =
        _submittedCriteria ??
        importedCriteria ??
        AdvancedQueryCriteria(
          year: DateTime.now().year,
          securityType: AnnualRecordOptions.defaultSecurityType,
        );
    final hasExplicitCriteria =
        !hasUnsubmittedCriteria &&
        _submittedCriteria != null &&
        criteria.hasExplicitFilters;
    final shouldLoadTarget = hasExplicitCriteria && !_requiresPreviewRefresh;
    final preview = shouldLoadTarget
        ? ref.watch(batchPreviewProvider(criteria))
        : null;
    final previewData = preview?.valueOrNull;
    final worklistRequest = AdvancedQueryPageRequest(
      criteria: criteria,
      pageIndex: _worklistPageIndex,
      pageSize: _worklistPageSize,
    );
    final worklistPage = shouldLoadTarget
        ? ref.watch(advancedQueryPageProvider(worklistRequest))
        : null;
    final worklistPageData = worklistPage?.valueOrNull;
    final previewLoading = preview?.isLoading ?? false;
    final previewFailed = preview?.hasError ?? false;
    final initialWorklistLoading =
        shouldLoadTarget &&
        _worklistPageIndex == 0 &&
        (worklistPage?.isLoading ?? false);
    final initialWorklistFailed =
        shouldLoadTarget &&
        _worklistPageIndex == 0 &&
        (worklistPage?.hasError ?? false);
    final initialWorklistReady =
        _worklistPageIndex != 0 ||
        (worklistPage != null &&
            !worklistPage.isLoading &&
            !worklistPage.hasError &&
            worklistPageData != null);
    final targetQueryLoading = previewLoading || initialWorklistLoading;
    final targetQueryFailed = previewFailed || initialWorklistFailed;
    final matchedCount = previewData?.matchedCount ?? 0;
    final expectedRowOffset = _worklistPageIndex * _worklistPageSize;
    final cachedPersonPreview = _personChangePreview;
    final personChangePreview =
        _action == _BatchAction.updatePerson &&
            cachedPersonPreview != null &&
            cachedPersonPreview.criteria == criteria &&
            cachedPersonPreview.targetFingerprint ==
                previewData?.targetFingerprint &&
            cachedPersonPreview.rowOffset == expectedRowOffset
        ? cachedPersonPreview
        : null;
    final expectedAnnualKind = switch (_action) {
      _BatchAction.updateMedical => BatchAnnualRecordKind.medical,
      _BatchAction.updateSocial => BatchAnnualRecordKind.socialSecurity,
      null || _BatchAction.updatePerson || _BatchAction.exportCsv => null,
    };
    final cachedAnnualPreview = _annualChangePreview;
    final annualChangePreview =
        expectedAnnualKind != null &&
            cachedAnnualPreview != null &&
            cachedAnnualPreview.recordKind == expectedAnnualKind &&
            cachedAnnualPreview.criteria == criteria &&
            cachedAnnualPreview.targetFingerprint ==
                previewData?.targetFingerprint &&
            cachedAnnualPreview.rowOffset == expectedRowOffset
        ? cachedAnnualPreview
        : null;
    final targetLoaded =
        shouldLoadTarget &&
        preview != null &&
        !preview.isLoading &&
        !preview.hasError &&
        previewData != null;
    final targetReady =
        !_requiresPreviewRefresh &&
        hasExplicitCriteria &&
        preview != null &&
        !preview.isLoading &&
        !preview.hasError &&
        initialWorklistReady &&
        matchedCount > 0 &&
        (previewData?.targetFingerprint.isNotEmpty ?? false);
    final canProcessTarget =
        !_isRunning && !_isChangePreviewLoading && targetReady;
    final personPlanComplete = _personMutationDraftsComplete();
    final actionConfigurationIssue = _actionConfigurationIssue(
      personPlanComplete,
    );

    final stableTargetPreview =
        shouldLoadTarget && !previewLoading && !previewFailed
        ? previewData
        : null;
    final colors = Theme.of(context).colorScheme;
    String? targetGuidanceTitle;
    String? targetGuidanceMessage;
    if (invalidLocalVillageSelection) {
      targetGuidanceTitle = '所属村条件已失效';
      targetGuidanceMessage = '原所属村已不在当前可见列表，请重新选择或清空该条件。';
    } else if (villageAllNeedsResolution) {
      targetGuidanceTitle = '所属村范围尚未就绪';
      targetGuidanceMessage = villages.hasError
          ? '所属村加载失败，暂时无法查询全部村。'
          : villages.isLoading
          ? '正在加载当前账号可见的所属村，请稍候。'
          : '当前账号没有可查询的有效所属村。';
    } else if (hasUnsubmittedCriteria && hasDraftExplicitCriteria) {
      targetGuidanceTitle = '筛选条件待查询';
      targetGuidanceMessage = '条件已设置，点击查询后更新命中人员。';
    } else if (hasUnsubmittedCriteria && hasQueryScopeSelection) {
      targetGuidanceTitle = '参保查询口径待补全';
      targetGuidanceMessage = '年度、社保险种只定义参保查询口径；请选择具体医保、社保状态或其他人员条件。';
    } else if (!hasExplicitCriteria) {
      targetGuidanceTitle = '尚未设置目标条件';
      targetGuidanceMessage = hasUnsubmittedCriteria
          ? '当前条件不能形成查询范围，请继续选择具体条件。'
          : '请选择至少一个条件，然后点击查询。';
    }
    final targetStatus = invalidLocalVillageSelection
        ? '条件待修正'
        : villageAllNeedsResolution
        ? '范围未就绪'
        : hasUnsubmittedCriteria
        ? hasDraftExplicitCriteria
              ? '待查询'
              : '条件待补全'
        : !hasExplicitCriteria
        ? '未设置'
        : _requiresPreviewRefresh
        ? '需要重新查询'
        : targetQueryFailed
        ? '查询失败'
        : targetQueryLoading || previewData == null
        ? '查询中'
        : '$matchedCount 人';
    final targetStatusColor =
        hasUnsubmittedCriteria ||
            villageAllNeedsResolution ||
            _requiresPreviewRefresh
        ? colors.tertiary
        : targetQueryFailed
        ? colors.error
        : targetReady
        ? colors.primary
        : colors.onSurfaceVariant;
    final villageNames = {
      for (final village in villages.valueOrNull ?? const <VillageOption>[])
        village.id: village.name,
    };
    final AsyncValue<List<TagItem>>? tags = criteria.tagIds.isEmpty
        ? null
        : ref.watch(activeTagsProvider);
    final tagNames = {
      for (final tag in tags?.valueOrNull ?? const <TagItem>[])
        tag.id: '${tag.category} · ${tag.name}',
    };
    final villageAllSelected =
        importedCriteria == null &&
        !hasUnsubmittedCriteria &&
        _villageId == _batchAllFilterValue;
    final criteriaLabels = _batchCriteriaLabels(
      criteria,
      villageAll: villageAllSelected,
    );
    final detailedCriteriaLabels = _batchCriteriaLabels(
      criteria,
      villageAll: villageAllSelected,
      villageNames: villageNames,
      tagNames: tagNames,
      includeSelectionValues: true,
    );
    final criteriaSelectionCount = _batchCriteriaSelectionCount(criteria);
    final targetSource = importedCriteria != null
        ? '高级查询 · ${criteria.explicitFilterCount} 组条件 · '
              '$criteriaSelectionCount 个选择值'
        : hasExplicitCriteria
        ? '${criteria.explicitFilterCount} 组条件 · '
              '$criteriaSelectionCount 个选择值'
        : '未选择条件';
    final compactCriteriaSummary = _batchCompactCriteriaSummary(criteriaLabels);
    final effectiveTargetSourceLabel = criteriaLabels.isEmpty
        ? targetSource
        : '$targetSource · $compactCriteriaSummary';
    final targetSourceLabel =
        targetGuidanceMessage ?? effectiveTargetSourceLabel;
    final canSubmitLocalCriteria =
        importedCriteria == null &&
        _submittedCriteria == null &&
        hasDraftExplicitCriteria &&
        villageAllReady &&
        !_isRunning &&
        !_isChangePreviewLoading &&
        !targetQueryLoading;
    final canSubmitImportedCriteria =
        importedCriteria != null &&
        _submittedCriteria == null &&
        importedCriteria.hasExplicitFilters &&
        !_isRunning &&
        !_isChangePreviewLoading &&
        !targetQueryLoading;
    final canRequerySubmittedCriteria =
        hasExplicitCriteria &&
        !_isRunning &&
        !_isChangePreviewLoading &&
        !targetQueryLoading;
    final VoidCallback? onQuery = canSubmitImportedCriteria
        ? () => _submitCriteria(importedCriteria)
        : canSubmitLocalCriteria
        ? () => _submitLocalCriteria(villageItems ?? const <VillageOption>[])
        : canRequerySubmittedCriteria
        ? () => _refreshPreview(criteria)
        : null;
    final queryLabel = targetQueryLoading
        ? '查询中'
        : targetQueryFailed
        ? '重试查询'
        : hasExplicitCriteria
        ? '重新查询'
        : '查询';
    final worklistLoading =
        previewLoading ||
        ((personChangePreview == null && annualChangePreview == null) &&
            targetLoaded &&
            (worklistPage?.isLoading ?? false));
    final targetSummaryError = previewFailed ? '${preview?.error}' : null;
    final targetPageError = worklistPage?.hasError ?? false
        ? '${worklistPage?.error}'
        : null;
    final showExecutionReview =
        _isRunning ||
        _resultText != null ||
        _errorText != null ||
        (targetReady &&
            (_action == _BatchAction.exportCsv ||
                _isChangePreviewLoading ||
                personChangePreview != null ||
                annualChangePreview != null));
    return WorkbenchPageScaffold(
      title: '批量处理',
      description: '人员主档、年度参保与名单导出批次。',
      icon: Icons.playlist_add_check_outlined,
      type: WorkbenchPageType.workflow,
      children: [
        if (writeContext == null)
          const ListTile(
            leading: Icon(Icons.lock_outline_rounded),
            title: Text('请先打开并登录数据包'),
          )
        else
          DecoratedBox(
            decoration: BoxDecoration(
              color: colors.surfaceContainerLowest.withValues(alpha: 0.6),
              border: Border.all(color: colors.outlineVariant),
              borderRadius: BorderRadius.circular(6),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _BatchInteractionLock(
                    locked: _isRunning,
                    child: _BatchTargetPanel(
                      expanded: _showTargetFilters,
                      sourceLabel: targetSourceLabel,
                      status: targetStatus,
                      statusColor: targetStatusColor,
                      isLoading: targetQueryLoading,
                      errorText: previewFailed ? '${preview?.error}' : null,
                      queryLabel: queryLabel,
                      onQuery: onQuery,
                      onToggle: () {
                        FocusManager.instance.primaryFocus?.unfocus();
                        setState(
                          () => _showTargetFilters = !_showTargetFilters,
                        );
                      },
                      child: importedCriteria != null
                          ? _ImportedCriteriaPanel(
                              criteria: criteria,
                              labels: detailedCriteriaLabels,
                              onBackToQuery: () => context.canPop()
                                  ? context.pop()
                                  : context.go('/app/query'),
                              onUseLocalCriteria: _clearImportedCriteria,
                            )
                          : _BatchFilterPanel(
                              year: _year,
                              securityType: _securityType,
                              villages: villages,
                              villageId: _villageId,
                              keywordController: _keywordController,
                              gender: _gender,
                              populationStatus: _populationStatus,
                              householdFilter: _householdFilter,
                              medicalStatus: _medicalStatus,
                              socialStatus: _socialStatus,
                              issueCodes: _issueCodes,
                              onYearChanged: _changeFilterYear,
                              onSecurityTypeChanged: _changeFilterSecurityType,
                              onVillageChanged: (value) =>
                                  _editLocalCriteria(() => _villageId = value),
                              onGenderChanged: (value) =>
                                  _editLocalCriteria(() => _gender = value),
                              onPopulationStatusChanged: (value) =>
                                  _editLocalCriteria(
                                    () => _populationStatus = value,
                                  ),
                              onHouseholdFilterChanged: (value) =>
                                  _editLocalCriteria(
                                    () => _householdFilter = value,
                                  ),
                              onMedicalStatusChanged: (value) =>
                                  _editLocalCriteria(
                                    () => _medicalStatus = value,
                                  ),
                              onSocialStatusChanged: (value) =>
                                  _editLocalCriteria(
                                    () => _socialStatus = value,
                                  ),
                              onIssueCodesChanged: (value) =>
                                  _editLocalCriteria(() => _issueCodes = value),
                              onKeywordChanged: _markKeywordDraft,
                              onSearch: onQuery,
                              onClear: _clearFilters,
                            ),
                    ),
                  ),
                  Divider(height: 1, color: colors.outlineVariant),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(18, 16, 18, 18),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _BatchInteractionLock(
                          locked: _isRunning,
                          child: _BatchActionPanel(
                            action: _action,
                            year: _year,
                            isRunning: _isRunning,
                            personMutations: _personMutations,
                            selectedMedicalFieldKeys: _selectedMedicalFieldKeys,
                            selectedSocialFieldKeys: _selectedSocialFieldKeys,
                            medicalFieldOperations: _medicalFieldOperations,
                            socialFieldOperations: _socialFieldOperations,
                            villages: villages,
                            targetMedicalStatus: _targetMedicalStatus,
                            targetSocialStatus: _targetSocialStatus,
                            targetSecurityType: _targetSecurityType,
                            paidAtController: _paidAtController,
                            amountController: _amountController,
                            medicalPlaceController: _medicalPlaceController,
                            exemptReasonController: _exemptReasonController,
                            socialPlaceController: _socialPlaceController,
                            socialSourceController: _socialSourceController,
                            socialRemarkController: _socialRemarkController,
                            onActionChanged: _changeBatchAction,
                            onClearFields: _clearSelectedMutationFields,
                            onAddPersonField: _addPersonMutation,
                            onPersonMutationOperationChanged:
                                _changePersonMutationOperation,
                            onPersonMutationValueChanged:
                                _changePersonMutationValue,
                            onRemovePersonMutation: _removePersonMutation,
                            onAddMedicalField: _addMedicalField,
                            onAddSocialField: _addSocialField,
                            onMedicalFieldOperationChanged:
                                _changeMedicalFieldOperation,
                            onSocialFieldOperationChanged:
                                _changeSocialFieldOperation,
                            onRemoveMedicalField: _removeMedicalField,
                            onRemoveSocialField: _removeSocialField,
                            onTargetMedicalStatusChanged: (value) =>
                                _editBatchDraft(
                                  () => _targetMedicalStatus = value,
                                ),
                            onTargetSocialStatusChanged: (value) =>
                                _editBatchDraft(
                                  () => _targetSocialStatus = value,
                                ),
                            onTargetSecurityTypeChanged: (value) =>
                                _editBatchDraft(
                                  () => _targetSecurityType = value,
                                ),
                            onDraftChanged: () => _editBatchDraft(() {}),
                          ),
                        ),
                        const SizedBox(height: 18),
                        Divider(height: 1, color: colors.outlineVariant),
                        const SizedBox(height: 14),
                        _BatchTargetWorklist(
                          action: _action,
                          hasExplicitCriteria: hasExplicitCriteria,
                          hasUnsubmittedCriteria: hasUnsubmittedCriteria,
                          targetGuidanceTitle: targetGuidanceTitle,
                          targetGuidanceMessage: targetGuidanceMessage,
                          targetLoaded: targetLoaded,
                          targetReady: targetReady,
                          targetPreview: stableTargetPreview,
                          targetRows:
                              worklistPageData?.rows ??
                              const <AdvancedQueryPersonRow>[],
                          personPreview: personChangePreview,
                          annualPreview: annualChangePreview,
                          villageNames: villageNames,
                          isTargetLoading: worklistLoading,
                          isChangePreviewLoading: _isChangePreviewLoading,
                          isRunning: _isRunning,
                          targetErrorText: targetSummaryError,
                          pageErrorText: targetPageError,
                          changePreviewErrorText: _changePreviewErrorText,
                          configurationIssue: actionConfigurationIssue,
                          pageIndex: _worklistPageIndex,
                          pageSize: _worklistPageSize,
                          hasPreviousPage: _worklistPageIndex > 0,
                          hasNextPage:
                              personChangePreview?.hasMoreRows ??
                              annualChangePreview?.hasMoreRows ??
                              worklistPageData?.hasMore ??
                              false,
                          onPreviousPage:
                              _worklistPageIndex > 0 &&
                                  stableTargetPreview != null &&
                                  canProcessTarget
                              ? () => _changeWorklistPage(
                                  _worklistPageIndex - 1,
                                  criteria,
                                  stableTargetPreview,
                                )
                              : null,
                          onNextPage:
                              (personChangePreview?.hasMoreRows ??
                                      annualChangePreview?.hasMoreRows ??
                                      worklistPageData?.hasMore ??
                                      false) &&
                                  stableTargetPreview != null &&
                                  canProcessTarget
                              ? () => _changeWorklistPage(
                                  _worklistPageIndex + 1,
                                  criteria,
                                  stableTargetPreview,
                                )
                              : null,
                          onPageSelected:
                              stableTargetPreview != null && canProcessTarget
                              ? (pageIndex) => _changeWorklistPage(
                                  pageIndex,
                                  criteria,
                                  stableTargetPreview,
                                )
                              : null,
                          onRegenerateChanges:
                              canProcessTarget &&
                                  actionConfigurationIssue == null &&
                                  _action != null &&
                                  _action != _BatchAction.exportCsv &&
                                  stableTargetPreview != null
                              ? () => _generateChangePreview(
                                  criteria,
                                  stableTargetPreview,
                                  forceRefresh: true,
                                )
                              : null,
                          onOpenPerson: _openPersonFromWorklist,
                        ),
                      ],
                    ),
                  ),
                  if (showExecutionReview) ...[
                    Divider(height: 1, color: colors.outlineVariant),
                    _BatchReviewPanel(
                      action: _action,
                      targetPreview: stableTargetPreview,
                      targetLoaded: targetLoaded,
                      targetReady: targetReady,
                      personPreview: personChangePreview,
                      annualPreview: annualChangePreview,
                      mutationCount: _personMutations.length,
                      personPlanComplete: personPlanComplete,
                      configurationIssue: actionConfigurationIssue,
                      isChangePreviewLoading: _isChangePreviewLoading,
                      isRunning: _isRunning,
                      resultText: _resultText,
                      errorText: _errorText,
                      onConfirmExecution:
                          canProcessTarget &&
                              stableTargetPreview != null &&
                              actionConfigurationIssue == null &&
                              (_action == _BatchAction.exportCsv ||
                                  personChangePreview?.canExecute == true ||
                                  annualChangePreview?.canExecute == true)
                          ? () => _confirmBatchAction(
                              criteria,
                              stableTargetPreview,
                              detailedCriteriaLabels,
                            )
                          : null,
                    ),
                  ],
                ],
              ),
            ),
          ),
      ],
    );
  }

  AdvancedQueryCriteria? _localDraftCriteria(List<VillageOption> villageItems) {
    if (_villageId == _batchAllFilterValue && villageItems.isEmpty) {
      return null;
    }
    if (_villageId != null &&
        _villageId != _batchAllFilterValue &&
        !villageItems.any((village) => village.id == _villageId)) {
      return null;
    }
    final keyword = _keywordController.text.trim();
    return _normalizeBatchCriteria(
      AdvancedQueryCriteria(
        year: _year ?? DateTime.now().year,
        securityType: _securityType ?? AnnualRecordOptions.defaultSecurityType,
        keyword: keyword.isEmpty ? null : keyword,
        villageIds: _batchExpandedFilterSet(
          _villageId,
          allValues: villageItems.map((village) => village.id),
        ),
        genders: _batchExpandedFilterSet(
          _gender,
          allValues: PersonOptions.genders.map((option) => option.code),
        ),
        populationStatuses: _batchExpandedFilterSet(
          _populationStatus,
          allValues: PersonOptions.populationStatuses.map(
            (option) => option.code,
          ),
        ),
        householdFilter: _householdFilter,
        medicalStatuses: _batchExpandedFilterSet(
          _medicalStatus,
          allValues: <String>{
            'not_recorded',
            ...AnnualRecordOptions.medicalStatuses,
          },
        ),
        socialStatuses: _batchExpandedFilterSet(
          _socialStatus,
          allValues: <String>{
            'not_recorded',
            ...AnnualRecordOptions.socialStatuses,
          },
        ),
        issueCodes: Set<String>.unmodifiable(_issueCodes),
      ),
    );
  }

  void _markKeywordDraft(String _) {
    _editLocalCriteria(() {});
  }

  void _editLocalCriteria(VoidCallback change) {
    setState(() {
      change();
      _submittedCriteria = null;
      _hasUnsubmittedCriteria = true;
      _invalidateChangePreview(resetPage: true);
      _requiresPreviewRefresh = false;
    });
  }

  void _submitLocalCriteria(List<VillageOption> villageItems) {
    final criteria = _localDraftCriteria(villageItems);
    if (criteria == null || !criteria.hasExplicitFilters) return;
    _submitCriteria(criteria);
  }

  void _submitCriteria(AdvancedQueryCriteria criteria) {
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      _submittedCriteria = criteria;
      _hasUnsubmittedCriteria = false;
      _invalidateChangePreview(resetPage: true);
      _requiresPreviewRefresh = false;
    });
    ref.invalidate(batchPreviewProvider(criteria));
    ref.invalidate(
      advancedQueryPageProvider(
        AdvancedQueryPageRequest(
          criteria: criteria,
          pageIndex: 0,
          pageSize: _worklistPageSize,
        ),
      ),
    );
  }

  void _clearImportedCriteria() {
    setState(() {
      _importedCriteria = null;
      _submittedCriteria = null;
      _hasUnsubmittedCriteria = false;
      _resetLocalCriteriaDraft();
      _showTargetFilters = true;
      _invalidateChangePreview(resetPage: true);
      _requiresPreviewRefresh = false;
    });
  }

  void _refreshPreview(AdvancedQueryCriteria criteria) {
    setState(() {
      _invalidateChangePreview(resetPage: true);
      _requiresPreviewRefresh = false;
    });
    ref.invalidate(batchPreviewProvider(criteria));
    ref.invalidate(
      advancedQueryPageProvider(
        AdvancedQueryPageRequest(
          criteria: criteria,
          pageIndex: 0,
          pageSize: _worklistPageSize,
        ),
      ),
    );
  }

  void _clearFilters() {
    setState(() {
      _submittedCriteria = null;
      _hasUnsubmittedCriteria = false;
      _resetLocalCriteriaDraft();
      _invalidateChangePreview(resetPage: true);
      _requiresPreviewRefresh = false;
    });
  }

  void _changeFilterYear(int? value) {
    _editLocalCriteria(() {
      if (value != _year) _paidAtController.clear();
      _year = value;
      if (value == null) {
        _medicalStatus = null;
        _socialStatus = null;
      }
    });
  }

  void _changeFilterSecurityType(String? value) {
    _editLocalCriteria(() {
      _securityType = value;
      if (value == null) _socialStatus = null;
    });
  }

  String? _actionConfigurationIssue(bool personPlanComplete) {
    return switch (_action) {
      null => '请选择本次动作',
      _BatchAction.updatePerson =>
        _personMutations.isEmpty
            ? '请选择至少一个人员字段'
            : personPlanComplete
            ? null
            : '请补全所有人员字段的目标值',
      _BatchAction.updateMedical =>
        _year == null
            ? '请选择年度'
            : _selectedMedicalFieldKeys.isEmpty
            ? '请选择至少一个医保修改字段'
            : _annualFieldDraftsComplete(
                action: _BatchAction.updateMedical,
                definitions: _medicalBatchFieldDefinitions,
                selectedKeys: _selectedMedicalFieldKeys,
                operations: _medicalFieldOperations,
                statusValue: _targetMedicalStatus,
              )
            ? null
            : '请补全所有医保字段的目标值',
      _BatchAction.updateSocial =>
        _year == null
            ? '请选择年度'
            : _targetSecurityType == null
            ? '请选择目标社保险种'
            : _selectedSocialFieldKeys.isEmpty
            ? '请选择至少一个社保修改字段'
            : _annualFieldDraftsComplete(
                action: _BatchAction.updateSocial,
                definitions: _socialBatchFieldDefinitions,
                selectedKeys: _selectedSocialFieldKeys,
                operations: _socialFieldOperations,
                statusValue: _targetSocialStatus,
              )
            ? null
            : '请补全所有社保字段的目标值',
      _BatchAction.exportCsv => null,
    };
  }

  int _configuredBatchFieldCount() {
    return switch (_action) {
      null || _BatchAction.exportCsv => 0,
      _BatchAction.updatePerson => _personMutations.length,
      _BatchAction.updateMedical => _selectedMedicalFieldKeys.length,
      _BatchAction.updateSocial => _selectedSocialFieldKeys.length,
    };
  }

  bool _annualFieldDraftsComplete({
    required _BatchAction action,
    required List<_AnnualBatchFieldDefinition> definitions,
    required Set<String> selectedKeys,
    required Map<String, BatchFieldMutationOperation> operations,
    required String? statusValue,
  }) {
    for (final field in definitions) {
      if (!selectedKeys.contains(field.key)) continue;
      final operation =
          operations[field.key] ?? BatchFieldMutationOperation.set;
      if (operation == BatchFieldMutationOperation.clear) {
        if (!field.canClear) return false;
        continue;
      }
      final value = field.key == 'status'
          ? statusValue
          : _annualTextController(action, field.key).text.trim();
      if (value == null || value.isEmpty) return false;
    }
    return true;
  }

  TextEditingController _annualTextController(
    _BatchAction action,
    String fieldKey,
  ) {
    return switch ((action, fieldKey)) {
      (_BatchAction.updateMedical, 'paid_at') => _paidAtController,
      (_BatchAction.updateMedical, 'amount') => _amountController,
      (_BatchAction.updateMedical, 'payment_place') => _medicalPlaceController,
      (_BatchAction.updateMedical, 'exempt_reason') => _exemptReasonController,
      (_BatchAction.updateSocial, 'payment_place') => _socialPlaceController,
      (_BatchAction.updateSocial, 'payment_source') => _socialSourceController,
      (_BatchAction.updateSocial, 'remark') => _socialRemarkController,
      _ => throw StateError('未知年度字段：$fieldKey'),
    };
  }

  void _resetLocalCriteriaDraft() {
    _year = null;
    _paidAtController.clear();
    _securityType = null;
    _villageId = null;
    _gender = null;
    _populationStatus = null;
    _householdFilter = HouseholdFilter.any;
    _medicalStatus = null;
    _socialStatus = null;
    _issueCodes = const <String>{};
    _keywordController.clear();
  }

  void _changeBatchAction(_BatchAction action) {
    setState(() {
      if (action != _action) _invalidateChangePreview(resetPage: true);
      _action = action;
      _resultText = null;
      _errorText = null;
    });
  }

  void _clearSelectedMutationFields() {
    if (_isRunning) return;
    final action = _action;
    final hasSelectedFields = switch (action) {
      _BatchAction.updatePerson => _personMutations.isNotEmpty,
      _BatchAction.updateMedical => _selectedMedicalFieldKeys.isNotEmpty,
      _BatchAction.updateSocial => _selectedSocialFieldKeys.isNotEmpty,
      null || _BatchAction.exportCsv => false,
    };
    if (!hasSelectedFields) return;

    _editBatchDraft(() {
      switch (action) {
        case _BatchAction.updatePerson:
          _personMutations.clear();
        case _BatchAction.updateMedical:
          for (final fieldKey in _selectedMedicalFieldKeys.toList()) {
            _resetAnnualFieldValue(_BatchAction.updateMedical, fieldKey);
          }
          _selectedMedicalFieldKeys.clear();
          _medicalFieldOperations.clear();
        case _BatchAction.updateSocial:
          for (final fieldKey in _selectedSocialFieldKeys.toList()) {
            _resetAnnualFieldValue(_BatchAction.updateSocial, fieldKey);
          }
          _selectedSocialFieldKeys.clear();
          _socialFieldOperations.clear();
        case null || _BatchAction.exportCsv:
          break;
      }
    });
  }

  void _editBatchDraft(VoidCallback change) {
    setState(() {
      change();
      _invalidateChangePreview(resetPage: true);
    });
  }

  List<_ReviewDetailData> _batchReviewDetails(
    _BatchAction action,
    AdvancedQueryCriteria criteria,
  ) {
    final annualMutations =
        action == _BatchAction.updateMedical ||
            action == _BatchAction.updateSocial
        ? _annualMutationInputs(action)
        : const <BatchAnnualFieldMutation>[];
    return switch (action) {
      _BatchAction.updatePerson => const <_ReviewDetailData>[],
      _BatchAction.updateMedical => [
        _ReviewDetailData(label: '年度', value: '${criteria.year} 年'),
        for (final mutation in annualMutations)
          _annualMutationReviewDetail(mutation, _BatchAction.updateMedical),
        const _ReviewDetailData(label: '执行保护', value: '自动备份'),
      ],
      _BatchAction.updateSocial => [
        _ReviewDetailData(label: '年度', value: '${criteria.year} 年'),
        _ReviewDetailData(label: '社保险种', value: _targetSecurityType ?? '未选择'),
        for (final mutation in annualMutations)
          _annualMutationReviewDetail(mutation, _BatchAction.updateSocial),
        const _ReviewDetailData(label: '执行保护', value: '自动备份'),
      ],
      _BatchAction.exportCsv => [
        _ReviewDetailData(label: '年度', value: '${criteria.year} 年'),
        const _ReviewDetailData(label: '文件格式', value: 'CSV'),
        const _ReviewDetailData(label: '读取时点', value: '导出时按当前条件重新读取'),
      ],
    };
  }

  _ReviewDetailData _annualMutationReviewDetail(
    BatchAnnualFieldMutation mutation,
    _BatchAction action,
  ) {
    final definitions = action == _BatchAction.updateMedical
        ? _medicalBatchFieldDefinitions
        : _socialBatchFieldDefinitions;
    final field = definitions.firstWhere(
      (definition) => definition.key == mutation.fieldKey,
    );
    if (mutation.operation == BatchFieldMutationOperation.clear) {
      return _ReviewDetailData(label: field.label, value: '清空');
    }
    final value = mutation.value;
    final displayValue = field.valueType == _AnnualBatchFieldValueType.status
        ? AnnualRecordOptions.statusLabel(value?.toString())
        : field.valueType == _AnnualBatchFieldValueType.amount
        ? '${((value as int) / 100).toStringAsFixed(2)} 元'
        : value?.toString() ?? '未填写';
    return _ReviewDetailData(label: field.label, value: '设置为：$displayValue');
  }

  List<_ReviewDetailData> _personReviewDetails(
    BatchPersonChangePreview preview,
  ) {
    final villageOptions = ref.read(villageOptionsProvider).valueOrNull;
    return [
      for (final mutation in preview.mutations)
        _ReviewDetailData(
          label: BatchPersonFieldCatalog.find(mutation.fieldKey).label,
          value: _personMutationReviewValue(mutation, villageOptions),
        ),
    ];
  }

  String _personMutationReviewValue(
    BatchPersonFieldMutation mutation,
    List<VillageOption>? villages,
  ) {
    if (mutation.operation == BatchFieldMutationOperation.clear) return '清空';
    final definition = BatchPersonFieldCatalog.find(mutation.fieldKey);
    final value = mutation.value;
    if (value == true) return '设置为：是';
    if (value == false) return '设置为：否';
    final text = value?.toString() ?? '';
    if (definition.valueType == BatchPersonFieldValueType.option) {
      for (final option in definition.options) {
        if (option.code == text) return '设置为：${option.label}';
      }
    }
    if (definition.valueType == BatchPersonFieldValueType.village &&
        villages != null) {
      for (final village in villages) {
        if (village.id == text) return '设置为：${village.name}';
      }
    }
    if (mutation.fieldKey == 'id_card_no' && text.length >= 8) {
      return '设置为：${text.substring(0, 4)}********'
          '${text.substring(text.length - 4)}';
    }
    if (mutation.fieldKey == 'contact_phone' && text.length >= 7) {
      return '设置为：${text.substring(0, 3)}****'
          '${text.substring(text.length - 4)}';
    }
    return '设置为：$text';
  }

  _BatchExecutionSnapshot _captureExecutionSnapshot({
    required _BatchAction action,
    required BatchPreview targetPreview,
    required BatchPersonChangePreview? personPreview,
    required BatchAnnualChangePreview? annualPreview,
    required List<String> criteriaLabels,
  }) {
    final reviewDetails =
        action == _BatchAction.updatePerson && personPreview != null
        ? _personReviewDetails(personPreview)
        : action == _BatchAction.updatePerson
        ? const <_ReviewDetailData>[]
        : _batchReviewDetails(action, targetPreview.criteria);
    final annualMutations =
        action == _BatchAction.updateMedical ||
            action == _BatchAction.updateSocial
        ? _annualMutationInputs(action)
        : const <BatchAnnualFieldMutation>[];
    return _BatchExecutionSnapshot(
      action: action,
      targetPreview: targetPreview,
      personPreview: personPreview,
      annualPreview: annualPreview,
      reviewDetails: List<_ReviewDetailData>.unmodifiable(reviewDetails),
      criteriaLabels: List<String>.unmodifiable(criteriaLabels),
      securityType: _targetSecurityType,
      annualMutations: List<BatchAnnualFieldMutation>.unmodifiable(
        annualMutations,
      ),
    );
  }

  Future<void> _execute(
    _BatchExecutionSnapshot snapshot,
    WriteContext writeContext,
  ) async {
    if (_isRunning) return;
    final action = snapshot.action;
    final preview = snapshot.targetPreview;
    final criteria = preview.criteria;

    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      _isRunning = true;
      _resultText = null;
      _errorText = null;
    });

    try {
      final service = ref.read(batchServiceProvider);
      switch (action) {
        case _BatchAction.updatePerson:
          final personPreview = snapshot.personPreview;
          if (personPreview == null) {
            throw const BatchException('请先生成修改预览');
          }
          if (personPreview.targetFingerprint != preview.targetFingerprint) {
            throw const BatchException('人员修改预览已失效，请重新生成');
          }
          _requireCurrentWriteContext(writeContext);
          final packagePath = ref
              .read(packageSessionControllerProvider)
              .packagePath;
          if (packagePath == null) {
            throw const BatchException('当前数据包路径不存在，无法创建批量修改前备份');
          }
          final result = await service.batchUpdatePersonFields(
            writeContext,
            BatchPersonUpdateInput(
              criteria: personPreview.criteria,
              mutations: List<BatchPersonFieldMutation>.unmodifiable(
                personPreview.mutations,
              ),
              expectedTargetFingerprint: personPreview.targetFingerprint,
              expectedPlanFingerprint: personPreview.planFingerprint,
              packageDirectoryPath: packagePath,
            ),
          );
          if (!mounted) return;
          _requireCurrentWriteContext(writeContext);
          _showResult(_operationResultText(result));
          break;
        case _BatchAction.exportCsv:
          final path = await FilePicker.saveFile(
            dialogTitle: '导出批量查询结果',
            fileName: 'population_${criteria.year}_export.csv',
            type: FileType.custom,
            allowedExtensions: const ['csv'],
          );
          if (path == null) return;
          if (!mounted) return;
          _requireCurrentWriteContext(writeContext);
          final result = await service.exportPeopleCsv(
            writeContext,
            criteria,
            File(path),
          );
          if (!mounted) return;
          _requireCurrentWriteContext(writeContext);
          _showResult('已导出 ${result.rowCount} 行：${result.fileName}');
          break;
        case _BatchAction.updateMedical:
          final annualPreview = snapshot.annualPreview;
          if (annualPreview == null ||
              annualPreview.recordKind != BatchAnnualRecordKind.medical ||
              annualPreview.criteria != criteria ||
              annualPreview.year != criteria.year ||
              annualPreview.targetFingerprint != preview.targetFingerprint ||
              !annualPreview.canExecute) {
            throw const BatchException('医保修改结果已失效，请重新生成');
          }
          final packagePath = ref
              .read(packageSessionControllerProvider)
              .packagePath;
          if (packagePath == null) {
            throw const BatchException('当前数据包路径不存在，无法创建批量修改前备份');
          }
          _requireCurrentWriteContext(writeContext);
          final result = await service.batchUpdateMedical(
            writeContext,
            BatchMedicalUpdateInput(
              criteria: criteria,
              mutations: snapshot.annualMutations,
              expectedTargetFingerprint: annualPreview.targetFingerprint,
              expectedImpactFingerprint: annualPreview.impactFingerprint,
              packageDirectoryPath: packagePath,
            ),
          );
          if (!mounted) return;
          _requireCurrentWriteContext(writeContext);
          _showResult(_operationResultText(result));
          break;
        case _BatchAction.updateSocial:
          final annualPreview = snapshot.annualPreview;
          final securityType = snapshot.securityType;
          if (securityType == null) {
            throw const BatchException('请选择目标社保险种');
          }
          if (annualPreview == null ||
              annualPreview.recordKind !=
                  BatchAnnualRecordKind.socialSecurity ||
              annualPreview.criteria != criteria ||
              annualPreview.year != criteria.year ||
              annualPreview.securityType != securityType ||
              annualPreview.targetFingerprint != preview.targetFingerprint ||
              !annualPreview.canExecute) {
            throw const BatchException('社保修改结果已失效，请重新生成');
          }
          final packagePath = ref
              .read(packageSessionControllerProvider)
              .packagePath;
          if (packagePath == null) {
            throw const BatchException('当前数据包路径不存在，无法创建批量修改前备份');
          }
          _requireCurrentWriteContext(writeContext);
          final result = await service.batchUpdateSocial(
            writeContext,
            BatchSocialUpdateInput(
              criteria: criteria,
              securityType: securityType,
              mutations: snapshot.annualMutations,
              expectedTargetFingerprint: annualPreview.targetFingerprint,
              expectedImpactFingerprint: annualPreview.impactFingerprint,
              packageDirectoryPath: packagePath,
            ),
          );
          if (!mounted) return;
          _requireCurrentWriteContext(writeContext);
          _showResult(_operationResultText(result));
          break;
      }
      if (action != _BatchAction.exportCsv && mounted) {
        final completedResultText = _resultText;
        setState(() {
          _requiresPreviewRefresh = true;
          _invalidateChangePreview(resetPage: true);
          _resultText = completedResultText;
        });
      }
    } catch (error) {
      if (mounted && _isCurrentWriteContext(writeContext)) {
        final errorMessage = '$error';
        final targetChanged = errorMessage.contains('目标数据在预览后发生变化');
        final previewChanged =
            targetChanged ||
            errorMessage.contains('预览已失效') ||
            errorMessage.contains('修改内容在预览后发生变化') ||
            errorMessage.contains('目标年度记录或修改内容已变化');
        setState(() {
          if (previewChanged) {
            _invalidateChangePreview(clearPreparedPreview: true);
          }
          _errorText = errorMessage;
          if (targetChanged) _requiresPreviewRefresh = true;
        });
      }
    } finally {
      if (mounted) {
        setState(() => _isRunning = false);
      }
    }
  }

  void _addPersonMutation(String fieldKey) {
    if (_personMutations.any((item) => item.fieldKey == fieldKey)) {
      return;
    }
    BatchPersonFieldCatalog.find(fieldKey);
    setState(() {
      _personMutations.add(
        _PersonMutationDraft(
          id: DateTime.now().microsecondsSinceEpoch.toString(),
          fieldKey: fieldKey,
          operation: BatchFieldMutationOperation.set,
          value: null,
        ),
      );
      _invalidateChangePreview(resetPage: true);
    });
  }

  bool _personMutationDraftsComplete() {
    return _personMutations.every((mutation) {
      if (mutation.operation == BatchFieldMutationOperation.clear) return true;
      final definition = BatchPersonFieldCatalog.find(mutation.fieldKey);
      final value = mutation.value;
      return switch (definition.valueType) {
        BatchPersonFieldValueType.boolean => value is bool,
        BatchPersonFieldValueType.option =>
          value is String &&
              definition.options.any((option) => option.code == value),
        BatchPersonFieldValueType.text ||
        BatchPersonFieldValueType.date ||
        BatchPersonFieldValueType.village =>
          value is String && value.trim().isNotEmpty,
      };
    });
  }

  void _changePersonMutationOperation(
    String id,
    BatchFieldMutationOperation operation,
  ) {
    setState(() {
      final mutation = _personMutations.firstWhere((item) => item.id == id);
      mutation.operation = operation;
      _invalidateChangePreview(resetPage: true);
    });
  }

  void _changePersonMutationValue(String id, Object? value) {
    setState(() {
      final mutation = _personMutations.firstWhere((item) => item.id == id);
      mutation.value = value;
      _invalidateChangePreview(resetPage: true);
    });
  }

  void _removePersonMutation(String id) {
    setState(() {
      _personMutations.removeWhere((item) => item.id == id);
      _invalidateChangePreview(resetPage: true);
    });
  }

  void _addMedicalField(String fieldKey) {
    if (_year == null) return;
    _editBatchDraft(() {
      _selectedMedicalFieldKeys.add(fieldKey);
      _medicalFieldOperations[fieldKey] = BatchFieldMutationOperation.set;
    });
  }

  void _addSocialField(String fieldKey) {
    if (_year == null || _targetSecurityType == null) return;
    _editBatchDraft(() {
      _selectedSocialFieldKeys.add(fieldKey);
      _socialFieldOperations[fieldKey] = BatchFieldMutationOperation.set;
    });
  }

  void _changeMedicalFieldOperation(
    String fieldKey,
    BatchFieldMutationOperation operation,
  ) {
    _editBatchDraft(() {
      _medicalFieldOperations[fieldKey] = operation;
      if (fieldKey == 'status' &&
          operation == BatchFieldMutationOperation.clear) {
        _targetMedicalStatus = null;
      }
    });
  }

  void _changeSocialFieldOperation(
    String fieldKey,
    BatchFieldMutationOperation operation,
  ) {
    _editBatchDraft(() {
      _socialFieldOperations[fieldKey] = operation;
      if (fieldKey == 'status' &&
          operation == BatchFieldMutationOperation.clear) {
        _targetSocialStatus = null;
      }
    });
  }

  void _removeMedicalField(String fieldKey) {
    _editBatchDraft(() {
      _selectedMedicalFieldKeys.remove(fieldKey);
      _medicalFieldOperations.remove(fieldKey);
      _resetAnnualFieldValue(_BatchAction.updateMedical, fieldKey);
    });
  }

  void _removeSocialField(String fieldKey) {
    _editBatchDraft(() {
      _selectedSocialFieldKeys.remove(fieldKey);
      _socialFieldOperations.remove(fieldKey);
      _resetAnnualFieldValue(_BatchAction.updateSocial, fieldKey);
    });
  }

  void _resetAnnualFieldValue(_BatchAction action, String fieldKey) {
    if (fieldKey == 'status') {
      if (action == _BatchAction.updateMedical) {
        _targetMedicalStatus = null;
      } else {
        _targetSocialStatus = null;
      }
      return;
    }
    final controller = switch ((action, fieldKey)) {
      (_BatchAction.updateMedical, 'paid_at') => _paidAtController,
      (_BatchAction.updateMedical, 'amount') => _amountController,
      (_BatchAction.updateMedical, 'payment_place') => _medicalPlaceController,
      (_BatchAction.updateMedical, 'exempt_reason') => _exemptReasonController,
      (_BatchAction.updateSocial, 'payment_place') => _socialPlaceController,
      (_BatchAction.updateSocial, 'payment_source') => _socialSourceController,
      (_BatchAction.updateSocial, 'remark') => _socialRemarkController,
      _ => null,
    };
    controller?.clear();
  }

  List<BatchAnnualFieldMutation> _annualMutationInputs(_BatchAction action) {
    final isMedical = action == _BatchAction.updateMedical;
    final definitions = isMedical
        ? _medicalBatchFieldDefinitions
        : _socialBatchFieldDefinitions;
    final selectedKeys = isMedical
        ? _selectedMedicalFieldKeys
        : _selectedSocialFieldKeys;
    final operations = isMedical
        ? _medicalFieldOperations
        : _socialFieldOperations;
    return [
      for (final field in definitions)
        if (selectedKeys.contains(field.key))
          BatchAnnualFieldMutation(
            fieldKey: field.key,
            operation: operations[field.key] ?? BatchFieldMutationOperation.set,
            value: _annualMutationValue(action, field),
          ),
    ];
  }

  Object? _annualMutationValue(
    _BatchAction action,
    _AnnualBatchFieldDefinition field,
  ) {
    final operations = action == _BatchAction.updateMedical
        ? _medicalFieldOperations
        : _socialFieldOperations;
    if (operations[field.key] == BatchFieldMutationOperation.clear) return null;
    if (field.key == 'status') {
      return action == _BatchAction.updateMedical
          ? _targetMedicalStatus
          : _targetSocialStatus;
    }
    if (field.key == 'amount') {
      return _parseYuanToCents(_amountController.text);
    }
    return _annualTextController(action, field.key).text.trim();
  }

  void _invalidateChangePreview({
    bool resetPage = false,
    bool clearPreparedPreview = false,
  }) {
    _changePreviewGeneration++;
    _personChangePreview = null;
    _annualChangePreview = null;
    _isChangePreviewLoading = false;
    if (resetPage) _worklistPageIndex = 0;
    _resultText = null;
    _errorText = null;
    _changePreviewErrorText = null;
    if (resetPage || clearPreparedPreview) {
      ref.read(batchServiceProvider).clearPreviewCache();
    }
  }

  bool _isCurrentWriteContext(WriteContext expected) {
    final current = ref.read(currentWriteContextProvider);
    return _sameWriteContextIdentity(current, expected);
  }

  void _requireCurrentWriteContext(WriteContext expected) {
    if (!_isCurrentWriteContext(expected)) {
      throw const BatchException('当前数据包或登录用户已变化，请重新预览后执行');
    }
  }

  List<BatchPersonFieldMutation> _personMutationInputs() {
    return [
      for (final mutation in _personMutations)
        BatchPersonFieldMutation(
          fieldKey: mutation.fieldKey,
          operation: mutation.operation,
          value: mutation.operation == BatchFieldMutationOperation.clear
              ? null
              : mutation.value,
        ),
    ];
  }

  Future<void> _generateChangePreview(
    AdvancedQueryCriteria criteria,
    BatchPreview targetPreview, {
    int? pageIndex,
    bool forceRefresh = false,
  }) async {
    if (_isRunning || _isChangePreviewLoading) return;
    final requestedAction = _action;
    if (requestedAction == null || requestedAction == _BatchAction.exportCsv) {
      return;
    }
    final configurationIssue = _actionConfigurationIssue(
      _personMutationDraftsComplete(),
    );
    if (configurationIssue != null) {
      setState(() => _changePreviewErrorText = configurationIssue);
      return;
    }
    final writeContext = ref.read(currentWriteContextProvider);
    if (writeContext == null) {
      setState(() => _changePreviewErrorText = '请先打开并登录数据包');
      return;
    }
    if (targetPreview.criteria != criteria ||
        targetPreview.targetFingerprint.isEmpty) {
      setState(() => _changePreviewErrorText = '目标范围尚未就绪，请重新查询');
      return;
    }

    final requestedPageIndex = pageIndex ?? _worklistPageIndex;
    final rowOffset = requestedPageIndex * _worklistPageSize;
    final personMutations = List<BatchPersonFieldMutation>.unmodifiable(
      requestedAction == _BatchAction.updatePerson
          ? _personMutationInputs()
          : const <BatchPersonFieldMutation>[],
    );
    BatchMedicalUpdateInput? medicalInput;
    BatchSocialUpdateInput? socialInput;
    try {
      if (requestedAction == _BatchAction.updateMedical) {
        medicalInput = BatchMedicalUpdateInput(
          criteria: criteria,
          mutations: _annualMutationInputs(requestedAction),
        );
      } else if (requestedAction == _BatchAction.updateSocial) {
        socialInput = BatchSocialUpdateInput(
          criteria: criteria,
          securityType: _targetSecurityType!,
          mutations: _annualMutationInputs(requestedAction),
        );
      }
    } catch (error) {
      setState(() => _changePreviewErrorText = '$error');
      return;
    }

    final requestGeneration = ++_changePreviewGeneration;
    setState(() {
      _isChangePreviewLoading = true;
      _personChangePreview = null;
      _annualChangePreview = null;
      _resultText = null;
      _errorText = null;
      _changePreviewErrorText = null;
    });

    try {
      BatchPersonChangePreview? personResult;
      BatchAnnualChangePreview? annualResult;
      final service = ref.read(batchServiceProvider);
      if (forceRefresh) service.clearPreviewCache();
      switch (requestedAction) {
        case _BatchAction.updatePerson:
          personResult = await service.previewPersonChanges(
            writeContext,
            criteria,
            personMutations,
            offset: rowOffset,
            limit: _worklistPageSize,
            expectedTargetFingerprint: targetPreview.targetFingerprint,
          );
          break;
        case _BatchAction.updateMedical:
          annualResult = await service.previewMedicalChanges(
            writeContext,
            medicalInput!,
            offset: rowOffset,
            limit: _worklistPageSize,
            expectedTargetFingerprint: targetPreview.targetFingerprint,
          );
          break;
        case _BatchAction.updateSocial:
          annualResult = await service.previewSocialChanges(
            writeContext,
            socialInput!,
            offset: rowOffset,
            limit: _worklistPageSize,
            expectedTargetFingerprint: targetPreview.targetFingerprint,
          );
          break;
        case _BatchAction.exportCsv:
          return;
      }

      final requestIsCurrent =
          mounted &&
          requestGeneration == _changePreviewGeneration &&
          _isCurrentWriteContext(writeContext) &&
          _action == requestedAction &&
          _submittedCriteria == criteria &&
          _worklistPageIndex == requestedPageIndex;
      if (!requestIsCurrent) return;

      final returnedCriteria = personResult?.criteria ?? annualResult?.criteria;
      final returnedTargetFingerprint =
          personResult?.targetFingerprint ?? annualResult?.targetFingerprint;
      final returnedRowOffset =
          personResult?.rowOffset ?? annualResult?.rowOffset;
      final resultMatchesRequest =
          returnedCriteria == criteria &&
          returnedTargetFingerprint == targetPreview.targetFingerprint &&
          returnedRowOffset == rowOffset &&
          (annualResult == null ||
              _annualPreviewMatchesAction(annualResult, requestedAction));
      if (!resultMatchesRequest) {
        setState(() {
          _requiresPreviewRefresh = true;
          _personChangePreview = null;
          _annualChangePreview = null;
          _changePreviewErrorText = '目标数据或修改方案已变化，请重新查询目标范围后再生成修改结果';
        });
        return;
      }

      setState(() {
        _personChangePreview = personResult;
        _annualChangePreview = annualResult;
      });
    } catch (error) {
      if (mounted &&
          requestGeneration == _changePreviewGeneration &&
          _isCurrentWriteContext(writeContext)) {
        final errorMessage = '$error';
        final targetChanged = errorMessage.contains('目标数据在预览后发生变化');
        setState(() {
          if (targetChanged) {
            _requiresPreviewRefresh = true;
            _invalidateChangePreview(resetPage: true);
          }
          _changePreviewErrorText = errorMessage;
        });
      }
    } finally {
      if (mounted && requestGeneration == _changePreviewGeneration) {
        setState(() => _isChangePreviewLoading = false);
      }
    }
  }

  bool _annualPreviewMatchesAction(
    BatchAnnualChangePreview preview,
    _BatchAction action,
  ) {
    return switch (action) {
      _BatchAction.updateMedical =>
        preview.recordKind == BatchAnnualRecordKind.medical &&
            preview.year == preview.criteria.year,
      _BatchAction.updateSocial =>
        preview.recordKind == BatchAnnualRecordKind.socialSecurity &&
            preview.year == preview.criteria.year &&
            preview.securityType == _targetSecurityType,
      _BatchAction.updatePerson || _BatchAction.exportCsv => false,
    };
  }

  Future<void> _changeWorklistPage(
    int pageIndex,
    AdvancedQueryCriteria criteria,
    BatchPreview targetPreview,
  ) async {
    if (pageIndex < 0 ||
        pageIndex == _worklistPageIndex ||
        _isRunning ||
        _isChangePreviewLoading) {
      return;
    }
    final hadChangePreview =
        _personChangePreview != null || _annualChangePreview != null;
    setState(() {
      _worklistPageIndex = pageIndex;
      _invalidateChangePreview();
    });
    if (hadChangePreview &&
        _action != null &&
        _action != _BatchAction.exportCsv &&
        _actionConfigurationIssue(_personMutationDraftsComplete()) == null) {
      await _generateChangePreview(
        criteria,
        targetPreview,
        pageIndex: pageIndex,
      );
    }
  }

  Future<void> _openPersonFromWorklist(String personId) async {
    if (_isRunning) return;
    FocusManager.instance.primaryFocus?.unfocus();
    await context.push('/app/people/$personId');
    if (!mounted) return;
    setState(() {
      _invalidateChangePreview(resetPage: true);
      _requiresPreviewRefresh = true;
    });
  }

  Future<void> _confirmBatchAction(
    AdvancedQueryCriteria criteria,
    BatchPreview targetPreview,
    List<String> criteriaLabels,
  ) async {
    if (_isRunning || _isChangePreviewLoading) return;
    final requestedAction = _action;
    if (requestedAction == null) {
      setState(() => _errorText = '请选择本次动作');
      return;
    }
    final configurationIssue = _actionConfigurationIssue(
      _personMutationDraftsComplete(),
    );
    if (configurationIssue != null) {
      setState(() => _errorText = configurationIssue);
      return;
    }
    if (targetPreview.criteria != criteria ||
        targetPreview.targetFingerprint.isEmpty) {
      setState(() => _errorText = '目标范围已变化，请重新查询');
      return;
    }

    final personPreview = requestedAction == _BatchAction.updatePerson
        ? _personChangePreview
        : null;
    final annualPreview =
        requestedAction == _BatchAction.updateMedical ||
            requestedAction == _BatchAction.updateSocial
        ? _annualChangePreview
        : null;
    final changePreviewIsValid = switch (requestedAction) {
      _BatchAction.updatePerson =>
        personPreview != null &&
            personPreview.criteria == criteria &&
            personPreview.rowOffset == _worklistPageIndex * _worklistPageSize &&
            personPreview.targetFingerprint ==
                targetPreview.targetFingerprint &&
            personPreview.canExecute,
      _BatchAction.updateMedical || _BatchAction.updateSocial =>
        annualPreview != null &&
            annualPreview.criteria == criteria &&
            annualPreview.rowOffset == _worklistPageIndex * _worklistPageSize &&
            annualPreview.targetFingerprint ==
                targetPreview.targetFingerprint &&
            annualPreview.impactFingerprint.isNotEmpty &&
            _annualPreviewMatchesAction(annualPreview, requestedAction) &&
            annualPreview.canExecute,
      _BatchAction.exportCsv => targetPreview.matchedCount > 0,
    };
    if (!changePreviewIsValid) {
      setState(() => _errorText = '修改结果尚未就绪，请重新生成并核对');
      return;
    }

    final snapshot = _captureExecutionSnapshot(
      action: requestedAction,
      targetPreview: targetPreview,
      personPreview: personPreview,
      annualPreview: annualPreview,
      criteriaLabels: criteriaLabels,
    );
    final expectedWriteContext = ref.read(currentWriteContextProvider);
    if (expectedWriteContext == null) {
      setState(() => _errorText = '请先打开并登录数据包');
      return;
    }
    final confirmationGeneration = _changePreviewGeneration;
    FocusManager.instance.primaryFocus?.unfocus();
    // Route changes from a desktop pointer callback can otherwise re-enter
    // MouseTracker while it is still updating hover annotations.
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => _BatchConfirmationDialog(snapshot: snapshot),
    );
    if (!mounted || confirmed != true) return;
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted) return;
    if (!_isCurrentWriteContext(expectedWriteContext)) {
      setState(() => _errorText = '当前数据包或登录用户已变化，请重新生成修改结果');
      return;
    }
    if (_submittedCriteria != criteria ||
        _action != requestedAction ||
        _changePreviewGeneration != confirmationGeneration ||
        _requiresPreviewRefresh) {
      setState(() => _errorText = '目标条件或修改结果已变化，请重新生成并核对');
      return;
    }
    await _execute(snapshot, expectedWriteContext);
  }

  void _showResult(String text) {
    if (!mounted) return;
    setState(() => _resultText = text);
    AppNotifications.success(text);
  }

  String _operationResultText(BatchOperationResult result) {
    return '批次 ${result.operationId}：命中 ${result.matchedCount} 人，'
        '新增 ${result.createdCount}，更新 ${result.updatedCount}，'
        '跳过 ${result.skippedCount}。';
  }
}

class _BatchInteractionLock extends StatelessWidget {
  const _BatchInteractionLock({required this.locked, required this.child});

  final bool locked;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      excluding: locked,
      child: ExcludeFocus(
        excluding: locked,
        child: IgnorePointer(
          ignoring: locked,
          child: Opacity(opacity: locked ? 0.62 : 1, child: child),
        ),
      ),
    );
  }
}

class _BatchTargetPanel extends StatelessWidget {
  const _BatchTargetPanel({
    required this.expanded,
    required this.sourceLabel,
    required this.status,
    required this.statusColor,
    required this.isLoading,
    required this.errorText,
    required this.queryLabel,
    required this.onQuery,
    required this.onToggle,
    required this.child,
  });

  final bool expanded;
  final String sourceLabel;
  final String status;
  final Color statusColor;
  final bool isLoading;
  final String? errorText;
  final String queryLabel;
  final VoidCallback? onQuery;
  final VoidCallback onToggle;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final statusWidget = Semantics(
      liveRegion: true,
      label: '目标范围状态：$status',
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 40, maxWidth: 180),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: statusColor.withValues(alpha: 0.07),
            border: Border.all(color: statusColor.withValues(alpha: 0.18)),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 11),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(
                    color: statusColor,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    status,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelLarge?.copyWith(
                      color: statusColor,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    final toggleButton = IconButton(
      tooltip: expanded ? '收起目标条件' : '展开目标条件',
      onPressed: onToggle,
      icon: Icon(
        expanded ? Icons.expand_less_rounded : Icons.expand_more_rounded,
        size: 21,
      ),
      color: colors.onSurfaceVariant,
      style: IconButton.styleFrom(
        minimumSize: const Size.square(40),
        maximumSize: const Size.square(40),
        padding: EdgeInsets.zero,
        backgroundColor: colors.surfaceContainerLow,
        side: BorderSide(color: colors.outlineVariant),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      ),
    );
    Widget queryButton({required bool expandedWidth}) {
      final button = FilledButton.icon(
        onPressed: isLoading ? null : onQuery,
        style: ButtonStyle(
          minimumSize: const WidgetStatePropertyAll(Size(112, 40)),
          padding: const WidgetStatePropertyAll(
            EdgeInsets.symmetric(horizontal: 16),
          ),
          shape: WidgetStatePropertyAll(
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
          ),
          backgroundColor: WidgetStateProperty.resolveWith((states) {
            if (isLoading) return colors.primaryContainer;
            if (states.contains(WidgetState.disabled)) {
              return colors.surfaceContainerLow;
            }
            return colors.primary;
          }),
          foregroundColor: WidgetStateProperty.resolveWith((states) {
            if (isLoading) return colors.onPrimaryContainer;
            if (states.contains(WidgetState.disabled)) {
              return colors.onSurfaceVariant.withValues(alpha: 0.58);
            }
            return colors.onPrimary;
          }),
          side: WidgetStateProperty.resolveWith((states) {
            if (isLoading) {
              return BorderSide(color: colors.primary.withValues(alpha: 0.22));
            }
            if (states.contains(WidgetState.disabled)) {
              return BorderSide(color: colors.outlineVariant);
            }
            return BorderSide(color: colors.primary);
          }),
        ),
        icon: isLoading
            ? SizedBox.square(
                dimension: 16,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: colors.onPrimaryContainer,
                ),
              )
            : Icon(
                queryLabel == '查询'
                    ? Icons.search_rounded
                    : Icons.refresh_rounded,
                size: 18,
              ),
        label: Text(queryLabel, maxLines: 1, overflow: TextOverflow.ellipsis),
      );
      return SizedBox(
        width: expandedWidth ? double.infinity : null,
        height: 40,
        child: button,
      );
    }

    final identity = Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Container(
          width: 36,
          height: 36,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: colors.primaryContainer.withValues(alpha: 0.58),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Icon(
            Icons.filter_alt_outlined,
            size: 20,
            color: colors.primary,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '目标范围',
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                sourceLabel,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ],
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 12, 14, 12),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final scaledBodySize = MediaQuery.textScalerOf(context).scale(14);
              final textScale = scaledBodySize / 14;
              final effectiveWidth =
                  constraints.maxWidth / (textScale < 1 ? 1 : textScale);
              final usesLargeText = textScale > 1.28;
              if (effectiveWidth < 440 || usesLargeText) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    identity,
                    const SizedBox(height: 12),
                    Align(alignment: Alignment.centerLeft, child: statusWidget),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(child: queryButton(expandedWidth: true)),
                        const SizedBox(width: 8),
                        toggleButton,
                      ],
                    ),
                  ],
                );
              }
              if (effectiveWidth < 760) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    identity,
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: Align(
                            alignment: Alignment.centerLeft,
                            child: statusWidget,
                          ),
                        ),
                        const SizedBox(width: 12),
                        queryButton(expandedWidth: false),
                        const SizedBox(width: 8),
                        toggleButton,
                      ],
                    ),
                  ],
                );
              }
              return Row(
                children: [
                  Expanded(child: identity),
                  const SizedBox(width: 24),
                  statusWidget,
                  const SizedBox(width: 12),
                  SizedBox(
                    height: 24,
                    child: VerticalDivider(
                      width: 1,
                      thickness: 1,
                      color: colors.outlineVariant,
                    ),
                  ),
                  const SizedBox(width: 12),
                  queryButton(expandedWidth: false),
                  const SizedBox(width: 8),
                  toggleButton,
                ],
              );
            },
          ),
        ),
        SizedBox(
          height: 2,
          child: isLoading ? const LinearProgressIndicator(minHeight: 2) : null,
        ),
        if (errorText != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 2, 18, 10),
            child: _BatchInlineMessage(
              icon: Icons.error_outline_rounded,
              text: errorText!,
              color: colors.error,
            ),
          ),
        if (expanded) ...[
          Divider(height: 1, color: colors.outlineVariant),
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 14, 18, 18),
            child: child,
          ),
        ],
      ],
    );
  }
}

class _ImportedCriteriaPanel extends StatelessWidget {
  const _ImportedCriteriaPanel({
    required this.criteria,
    required this.labels,
    required this.onBackToQuery,
    required this.onUseLocalCriteria,
  });

  final AdvancedQueryCriteria criteria;
  final List<String> labels;
  final VoidCallback onBackToQuery;
  final VoidCallback onUseLocalCriteria;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final selectionCount = _batchCriteriaSelectionCount(criteria);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
      decoration: BoxDecoration(
        color: theme.colorScheme.secondaryContainer.withValues(alpha: 0.22),
        border: Border(
          left: BorderSide(color: theme.colorScheme.secondary, width: 3),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          LayoutBuilder(
            builder: (context, constraints) {
              final identity = Row(
                children: [
                  Icon(
                    Icons.verified_user_outlined,
                    size: 20,
                    color: theme.colorScheme.secondary,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      '来自高级查询 · 条件已带入',
                      style: theme.textTheme.titleSmall,
                    ),
                  ),
                ],
              );
              final actions = Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  TextButton.icon(
                    onPressed: onBackToQuery,
                    icon: const Icon(Icons.arrow_back_rounded),
                    label: const Text('返回查询'),
                  ),
                  OutlinedButton.icon(
                    onPressed: onUseLocalCriteria,
                    icon: const Icon(Icons.tune_rounded),
                    label: const Text('改用批量条件'),
                  ),
                ],
              );
              final usesLargeText =
                  MediaQuery.textScalerOf(context).scale(14) > 18;
              if (constraints.maxWidth < 720 || usesLargeText) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [identity, const SizedBox(height: 10), actions],
                );
              }
              return Row(
                children: [
                  Expanded(child: identity),
                  const SizedBox(width: 16),
                  actions,
                ],
              );
            },
          ),
          const SizedBox(height: 12),
          Text(
            '${criteria.explicitFilterCount} 组条件 · $selectionCount 个选择值',
            style: theme.textTheme.labelMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 9),
          _BatchCriteriaDefinitionList(labels: labels),
        ],
      ),
    );
  }
}

class _BatchCriteriaDefinitionList extends StatelessWidget {
  const _BatchCriteriaDefinitionList({required this.labels});

  final List<String> labels;

  @override
  Widget build(BuildContext context) {
    if (labels.isEmpty) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return LayoutBuilder(
      builder: (context, constraints) {
        final scaledTextSize = MediaQuery.textScalerOf(context).scale(14);
        final effectiveWidth =
            constraints.maxWidth /
            (scaledTextSize <= 0 ? 1 : scaledTextSize / 14);
        final columns = effectiveWidth < 560
            ? 1
            : effectiveWidth < 980
            ? 2
            : 3;
        const spacing = 14.0;
        final itemWidth =
            (constraints.maxWidth - spacing * (columns - 1)) / columns;
        return Wrap(
          spacing: spacing,
          runSpacing: 9,
          children: [
            for (final label in labels)
              SizedBox(
                width: columns == 1 || label.runes.length > 64
                    ? constraints.maxWidth
                    : itemWidth,
                child: Container(
                  padding: const EdgeInsets.only(left: 9),
                  decoration: BoxDecoration(
                    border: Border(
                      left: BorderSide(
                        color: colors.secondary.withValues(alpha: 0.45),
                        width: 2,
                      ),
                    ),
                  ),
                  child: Text(
                    label,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colors.onSurface,
                      height: 1.4,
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

class _BatchFilterPanel extends StatelessWidget {
  const _BatchFilterPanel({
    required this.year,
    required this.securityType,
    required this.villages,
    required this.villageId,
    required this.keywordController,
    required this.gender,
    required this.populationStatus,
    required this.householdFilter,
    required this.medicalStatus,
    required this.socialStatus,
    required this.issueCodes,
    required this.onYearChanged,
    required this.onSecurityTypeChanged,
    required this.onVillageChanged,
    required this.onGenderChanged,
    required this.onPopulationStatusChanged,
    required this.onHouseholdFilterChanged,
    required this.onMedicalStatusChanged,
    required this.onSocialStatusChanged,
    required this.onIssueCodesChanged,
    required this.onKeywordChanged,
    required this.onSearch,
    required this.onClear,
  });

  final int? year;
  final String? securityType;
  final AsyncValue<List<VillageOption>> villages;
  final String? villageId;
  final TextEditingController keywordController;
  final String? gender;
  final String? populationStatus;
  final HouseholdFilter householdFilter;
  final String? medicalStatus;
  final String? socialStatus;
  final Set<String> issueCodes;
  final ValueChanged<int?> onYearChanged;
  final ValueChanged<String?> onSecurityTypeChanged;
  final ValueChanged<String?> onVillageChanged;
  final ValueChanged<String?> onGenderChanged;
  final ValueChanged<String?> onPopulationStatusChanged;
  final ValueChanged<HouseholdFilter> onHouseholdFilterChanged;
  final ValueChanged<String?> onMedicalStatusChanged;
  final ValueChanged<String?> onSocialStatusChanged;
  final ValueChanged<Set<String>> onIssueCodesChanged;
  final ValueChanged<String> onKeywordChanged;
  final VoidCallback? onSearch;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final currentYear = DateTime.now().year;
    final years = <int>{
      currentYear + 1,
      currentYear,
      currentYear - 1,
      currentYear - 2,
      currentYear - 3,
      currentYear - 4,
      currentYear - 5,
      ?year,
    }.toList()..sort((a, b) => b.compareTo(a));
    final securityTypes = <String>{
      ...AnnualRecordOptions.securityTypes,
      ?securityType,
    };
    final hasMedicalStatus = medicalStatus != null;
    final hasSocialStatus = socialStatus != null;
    final String annualStatusMessage;
    if (year == null) {
      annualStatusMessage = securityType == null
          ? '医保状态需先选择年度；社保状态需先选择年度和社保险种。'
          : '医保和社保状态需先选择年度；已选社保险种只作为查询口径。';
    } else if (securityType == null) {
      annualStatusMessage = hasMedicalStatus
          ? '医保状态条件已设置，点击查询后应用；社保状态还需先选择社保险种。'
          : '选择医保状态后点击查询；社保状态还需先选择社保险种。';
    } else if (!hasMedicalStatus && !hasSocialStatus) {
      annualStatusMessage = '选择医保或社保状态后点击查询；年度和社保险种只定义查询口径。';
    } else {
      annualStatusMessage = '参保状态条件已设置，点击查询后更新命中人员。';
    }
    final socialDisabledHint = year == null
        ? securityType == null
              ? '未选择 · 缺年度、险种'
              : '未选择 · 缺年度'
        : securityType == null
        ? '未选择 · 缺险种'
        : null;

    return LayoutBuilder(
      builder: (context, constraints) {
        final grid = _BatchGridMetrics.from(context, constraints);
        final annualGrid = _BatchGridMetrics(
          maxWidth: constraints.maxWidth,
          columns: grid.columns == 6 ? 4 : grid.columns,
        );
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Expanded(
                  child: _BatchFilterGroupLabel(
                    icon: Icons.people_outline_rounded,
                    label: '人员条件',
                  ),
                ),
                TextButton.icon(
                  onPressed: onClear,
                  icon: const Icon(Icons.filter_alt_off_rounded),
                  label: const Text('清空条件'),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 12,
              runSpacing: 12,
              crossAxisAlignment: WrapCrossAlignment.end,
              children: [
                _BatchKeywordField(
                  width: grid.width(wideSpan: 2, mediumSpan: 2),
                  controller: keywordController,
                  onChanged: onKeywordChanged,
                  onSearch: onSearch,
                ),
                _VillageDropdown(
                  width: grid.width(),
                  villages: villages,
                  villageId: villageId,
                  onVillageChanged: onVillageChanged,
                ),
                _DropdownField<String>(
                  width: grid.width(),
                  keyValue: 'batch-gender-${gender ?? 'none'}',
                  label: '性别',
                  value: gender ?? '',
                  items: [
                    const DropdownMenuItem(value: '', child: Text('未选择')),
                    const DropdownMenuItem(
                      value: _batchAllFilterValue,
                      child: Text('全部'),
                    ),
                    for (final option in PersonOptions.genders)
                      DropdownMenuItem(
                        value: option.code,
                        child: Text(option.label),
                      ),
                  ],
                  onChanged: (value) => onGenderChanged(
                    value == null || value.isEmpty ? null : value,
                  ),
                ),
                _DropdownField<String>(
                  width: grid.width(),
                  keyValue: 'batch-population-${populationStatus ?? 'none'}',
                  label: '人口状态',
                  value: populationStatus ?? '',
                  items: [
                    const DropdownMenuItem(value: '', child: Text('未选择')),
                    const DropdownMenuItem(
                      value: _batchAllFilterValue,
                      child: Text('全部'),
                    ),
                    for (final option in PersonOptions.populationStatuses)
                      DropdownMenuItem(
                        value: option.code,
                        child: Text(option.label),
                      ),
                  ],
                  onChanged: (value) => onPopulationStatusChanged(
                    value == null || value.isEmpty ? null : value,
                  ),
                ),
                _DropdownField<HouseholdFilter>(
                  width: grid.width(),
                  keyValue: 'batch-household-${householdFilter.name}',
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
                    if (value != null) onHouseholdFilterChanged(value);
                  },
                ),
              ],
            ),
            const SizedBox(height: 12),
            _BatchResponsiveFilterGroup(
              icon: Icons.health_and_safety_outlined,
              label: '年度参保条件',
              activeCount:
                  (year == null ? 0 : 1) +
                  (securityType == null ? 0 : 1) +
                  (medicalStatus == null ? 0 : 1) +
                  (socialStatus == null ? 0 : 1),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Wrap(
                    spacing: 12,
                    runSpacing: 12,
                    crossAxisAlignment: WrapCrossAlignment.end,
                    children: [
                      _DropdownField<int>(
                        width: annualGrid.width(),
                        keyValue: 'batch-year-${year ?? 'none'}',
                        label: '年度',
                        value: year,
                        items: [
                          const DropdownMenuItem(
                            value: null,
                            child: Text('未选择'),
                          ),
                          for (final item in years)
                            DropdownMenuItem(value: item, child: Text('$item')),
                        ],
                        onChanged: (value) {
                          onYearChanged(value);
                        },
                      ),
                      _DropdownField<String>(
                        width: annualGrid.width(),
                        keyValue:
                            'batch-medical-${year == null ? 'disabled' : 'enabled'}-'
                            '${medicalStatus ?? 'none'}',
                        label: '医保状态',
                        value: year == null ? null : medicalStatus ?? '',
                        items: _statusFilterItems(
                          AnnualRecordOptions.medicalStatuses,
                        ),
                        disabledHint: year == null ? '未选择 · 缺年度' : null,
                        onChanged: year == null
                            ? null
                            : (value) => onMedicalStatusChanged(
                                value == null || value.isEmpty ? null : value,
                              ),
                      ),
                      _DropdownField<String>(
                        width: annualGrid.width(),
                        keyValue: 'batch-security-${securityType ?? 'none'}',
                        label: '社保险种',
                        value: securityType ?? '',
                        items: [
                          const DropdownMenuItem(value: '', child: Text('未选择')),
                          for (final item in securityTypes)
                            DropdownMenuItem(value: item, child: Text(item)),
                        ],
                        onChanged: (value) {
                          onSecurityTypeChanged(
                            value == null || value.isEmpty ? null : value,
                          );
                        },
                      ),
                      _DropdownField<String>(
                        width: annualGrid.width(),
                        keyValue:
                            'batch-social-${year == null ? 'no-year' : 'year'}-'
                            '${securityType == null ? 'no-security' : 'security'}-'
                            '${socialStatus ?? 'none'}',
                        label: '社保状态',
                        value: socialDisabledHint == null
                            ? socialStatus ?? ''
                            : null,
                        items: _statusFilterItems(
                          AnnualRecordOptions.socialStatuses,
                        ),
                        disabledHint: socialDisabledHint,
                        onChanged: year == null || securityType == null
                            ? null
                            : (value) => onSocialStatusChanged(
                                value == null || value.isEmpty ? null : value,
                              ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  _BatchInlineMessage(
                    icon: Icons.info_outline_rounded,
                    text: annualStatusMessage,
                    color: colors.onSurfaceVariant,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            _BatchResponsiveFilterGroup(
              icon: Icons.rule_folder_outlined,
              label: '异常标记',
              activeCount: issueCodes.length,
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final code in QueryIssueOptions.all)
                    FilterChip(
                      selected: issueCodes.contains(code),
                      label: Text(QueryIssueOptions.label(code)),
                      onSelected: (selected) {
                        final next = {...issueCodes};
                        if (selected) {
                          next.add(code);
                        } else {
                          next.remove(code);
                        }
                        onIssueCodesChanged(next);
                      },
                    ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}

class _BatchFilterGroupLabel extends StatelessWidget {
  const _BatchFilterGroupLabel({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 17, color: theme.colorScheme.onSurfaceVariant),
        const SizedBox(width: 7),
        Text(label, style: theme.textTheme.labelLarge),
      ],
    );
  }
}

class _BatchResponsiveFilterGroup extends StatelessWidget {
  const _BatchResponsiveFilterGroup({
    required this.icon,
    required this.label,
    required this.activeCount,
    required this.child,
  });

  final IconData icon;
  final String label;
  final int activeCount;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: _BatchFilterGroupLabel(icon: icon, label: label),
            ),
            if (activeCount > 0)
              Text(
                '$activeCount 项已选',
                style: theme.textTheme.labelMedium?.copyWith(
                  color: theme.colorScheme.primary,
                  fontWeight: FontWeight.w600,
                ),
              ),
          ],
        ),
        const SizedBox(height: 8),
        child,
      ],
    );
  }
}

class _BatchKeywordField extends StatelessWidget {
  const _BatchKeywordField({
    required this.width,
    required this.controller,
    required this.onChanged,
    required this.onSearch,
  });

  final double width;
  final TextEditingController controller;
  final ValueChanged<String> onChanged;
  final VoidCallback? onSearch;

  @override
  Widget build(BuildContext context) {
    return _LabeledControl(
      width: width,
      label: '姓名/身份证/户号',
      child: Semantics(
        label: '姓名、身份证或户号关键词',
        textField: true,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: TextField(
            controller: controller,
            textInputAction: TextInputAction.search,
            onChanged: onChanged,
            onSubmitted: onSearch == null ? null : (_) => onSearch!(),
            decoration: const InputDecoration(
              hintText: '输入关键词',
              border: OutlineInputBorder(),
              prefixIcon: Icon(Icons.search_rounded),
            ),
          ),
        ),
      ),
    );
  }
}

class _BatchMutationFieldChoice {
  const _BatchMutationFieldChoice({
    required this.key,
    required this.label,
    required this.groupLabel,
  });

  final String key;
  final String label;
  final String groupLabel;
}

class _BatchMutationFieldPicker extends StatelessWidget {
  const _BatchMutationFieldPicker({
    required this.keyValue,
    required this.enabled,
    required this.fields,
    required this.onSelected,
    this.emptyHint,
  });

  final String keyValue;
  final bool enabled;
  final List<_BatchMutationFieldChoice> fields;
  final ValueChanged<String> onSelected;
  final String? emptyHint;

  @override
  Widget build(BuildContext context) {
    return _LabeledControl(
      width: double.infinity,
      label: '选择修改字段',
      enabled: enabled,
      headerMinHeight: 28,
      child: Semantics(
        label: '选择要批量修改的字段，选择后加入变更设置',
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: DropdownButtonFormField<String>(
            key: ValueKey('batch-add-field-$keyValue'),
            initialValue: null,
            isExpanded: true,
            itemHeight: null,
            decoration: InputDecoration(
              border: const OutlineInputBorder(),
              hintText: !enabled && emptyHint != null
                  ? emptyHint
                  : fields.isEmpty
                  ? emptyHint ?? '所有字段均已添加'
                  : '选择字段并加入',
              prefixIcon: const Icon(Icons.add_task_rounded),
            ),
            items: [
              for (final field in fields)
                DropdownMenuItem(
                  value: field.key,
                  child: Text(
                    '${field.groupLabel} · ${field.label}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
            ],
            onChanged: enabled && fields.isNotEmpty
                ? (value) {
                    if (value != null) onSelected(value);
                  }
                : null,
          ),
        ),
      ),
    );
  }
}

class _BatchActionPanel extends StatelessWidget {
  const _BatchActionPanel({
    required this.action,
    required this.year,
    required this.isRunning,
    required this.personMutations,
    required this.selectedMedicalFieldKeys,
    required this.selectedSocialFieldKeys,
    required this.medicalFieldOperations,
    required this.socialFieldOperations,
    required this.villages,
    required this.targetMedicalStatus,
    required this.targetSocialStatus,
    required this.targetSecurityType,
    required this.paidAtController,
    required this.amountController,
    required this.medicalPlaceController,
    required this.exemptReasonController,
    required this.socialPlaceController,
    required this.socialSourceController,
    required this.socialRemarkController,
    required this.onActionChanged,
    required this.onClearFields,
    required this.onAddPersonField,
    required this.onPersonMutationOperationChanged,
    required this.onPersonMutationValueChanged,
    required this.onRemovePersonMutation,
    required this.onAddMedicalField,
    required this.onAddSocialField,
    required this.onMedicalFieldOperationChanged,
    required this.onSocialFieldOperationChanged,
    required this.onRemoveMedicalField,
    required this.onRemoveSocialField,
    required this.onTargetMedicalStatusChanged,
    required this.onTargetSocialStatusChanged,
    required this.onTargetSecurityTypeChanged,
    required this.onDraftChanged,
  });

  final _BatchAction? action;
  final int? year;
  final bool isRunning;
  final List<_PersonMutationDraft> personMutations;
  final Set<String> selectedMedicalFieldKeys;
  final Set<String> selectedSocialFieldKeys;
  final Map<String, BatchFieldMutationOperation> medicalFieldOperations;
  final Map<String, BatchFieldMutationOperation> socialFieldOperations;
  final AsyncValue<List<VillageOption>> villages;
  final String? targetMedicalStatus;
  final String? targetSocialStatus;
  final String? targetSecurityType;
  final TextEditingController paidAtController;
  final TextEditingController amountController;
  final TextEditingController medicalPlaceController;
  final TextEditingController exemptReasonController;
  final TextEditingController socialPlaceController;
  final TextEditingController socialSourceController;
  final TextEditingController socialRemarkController;
  final ValueChanged<_BatchAction> onActionChanged;
  final VoidCallback onClearFields;
  final ValueChanged<String> onAddPersonField;
  final void Function(String, BatchFieldMutationOperation)
  onPersonMutationOperationChanged;
  final void Function(String, Object?) onPersonMutationValueChanged;
  final ValueChanged<String> onRemovePersonMutation;
  final ValueChanged<String> onAddMedicalField;
  final ValueChanged<String> onAddSocialField;
  final void Function(String, BatchFieldMutationOperation)
  onMedicalFieldOperationChanged;
  final void Function(String, BatchFieldMutationOperation)
  onSocialFieldOperationChanged;
  final ValueChanged<String> onRemoveMedicalField;
  final ValueChanged<String> onRemoveSocialField;
  final ValueChanged<String?> onTargetMedicalStatusChanged;
  final ValueChanged<String?> onTargetSocialStatusChanged;
  final ValueChanged<String?> onTargetSecurityTypeChanged;
  final VoidCallback onDraftChanged;

  @override
  Widget build(BuildContext context) {
    final selectedAction = action;
    final personEditor = _PersonBatchFields(
      mutations: personMutations,
      villages: villages,
      enabled: !isRunning,
      onOperationChanged: onPersonMutationOperationChanged,
      onValueChanged: onPersonMutationValueChanged,
      onRemove: onRemovePersonMutation,
      onClear: !isRunning && personMutations.isNotEmpty ? onClearFields : null,
    );
    final fieldPicker = switch (action) {
      _BatchAction.updatePerson => _BatchMutationFieldPicker(
        keyValue: 'person-${personMutations.length}',
        enabled: !isRunning,
        fields: [
          for (final field in BatchPersonFieldCatalog.fields)
            if (!personMutations.any((item) => item.fieldKey == field.key))
              _BatchMutationFieldChoice(
                key: field.key,
                label: field.label,
                groupLabel: field.groupLabel,
              ),
        ],
        onSelected: onAddPersonField,
      ),
      _BatchAction.updateMedical => _BatchMutationFieldPicker(
        keyValue: 'medical-${selectedMedicalFieldKeys.length}',
        enabled: !isRunning && year != null,
        fields: [
          for (final field in _medicalBatchFieldDefinitions)
            if (!selectedMedicalFieldKeys.contains(field.key))
              _BatchMutationFieldChoice(
                key: field.key,
                label: field.label,
                groupLabel: field.groupLabel,
              ),
        ],
        emptyHint: year == null ? '请先选择年度' : null,
        onSelected: onAddMedicalField,
      ),
      _BatchAction.updateSocial => _BatchMutationFieldPicker(
        keyValue: 'social-${selectedSocialFieldKeys.length}',
        enabled: !isRunning && year != null && targetSecurityType != null,
        fields: [
          for (final field in _socialBatchFieldDefinitions)
            if (!selectedSocialFieldKeys.contains(field.key))
              _BatchMutationFieldChoice(
                key: field.key,
                label: field.label,
                groupLabel: field.groupLabel,
              ),
        ],
        emptyHint: year == null
            ? '请先选择年度'
            : targetSecurityType == null
            ? '请先选择社保记录险种'
            : null,
        onSelected: onAddSocialField,
      ),
      null => _BatchMutationFieldPicker(
        keyValue: 'none',
        enabled: false,
        fields: const [],
        emptyHint: '请先选择本次动作',
        onSelected: (_) {},
      ),
      _BatchAction.exportCsv => null,
    };
    final actionControl = _LabeledControl(
      width: double.infinity,
      label: '本次动作',
      enabled: !isRunning,
      headerMinHeight: 28,
      child: Semantics(
        label: '本次批量动作',
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: DropdownButtonFormField<_BatchAction>(
            key: ValueKey('batch-action-${action?.name ?? 'none'}'),
            initialValue: action,
            isExpanded: true,
            itemHeight: null,
            hint: const Text('未选择'),
            decoration: InputDecoration(
              border: const OutlineInputBorder(),
              prefixIcon: Icon(
                selectedAction == null
                    ? Icons.touch_app_outlined
                    : _batchActionIcon(selectedAction),
              ),
            ),
            items: [
              for (final item in _BatchAction.values)
                DropdownMenuItem(
                  value: item,
                  child: Text(
                    _batchActionLabel(item),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
            ],
            onChanged: isRunning
                ? null
                : (value) {
                    if (value != null) onActionChanged(value);
                  },
          ),
        ),
      ),
    );
    final socialSecurityTypeControl = action == _BatchAction.updateSocial
        ? _LabeledControl(
            width: double.infinity,
            label: '社保记录险种',
            enabled: !isRunning,
            headerMinHeight: 28,
            child: _BatchSecurityTypeField(
              securityType: targetSecurityType,
              enabled: !isRunning,
              onChanged: onTargetSecurityTypeChanged,
            ),
          )
        : null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LayoutBuilder(
          builder: (context, constraints) {
            final picker = fieldPicker;
            final securityTypeControl = socialSecurityTypeControl;
            final hasLargeText =
                MediaQuery.textScalerOf(context).scale(14) > 18;
            final useInline =
                picker != null && constraints.maxWidth >= 760 && !hasLargeText;
            final content = picker == null
                ? SizedBox(width: 420, child: actionControl)
                : !useInline
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      actionControl,
                      if (securityTypeControl != null) ...[
                        const SizedBox(height: 12),
                        securityTypeControl,
                      ],
                      const SizedBox(height: 12),
                      picker,
                    ],
                  )
                : securityTypeControl != null && constraints.maxWidth < 1080
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(child: actionControl),
                          const SizedBox(width: 14),
                          Expanded(child: securityTypeControl),
                        ],
                      ),
                      const SizedBox(height: 12),
                      picker,
                    ],
                  )
                : Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(child: actionControl),
                      const SizedBox(width: 14),
                      if (securityTypeControl != null) ...[
                        Expanded(child: securityTypeControl),
                        const SizedBox(width: 14),
                      ],
                      Expanded(child: picker),
                    ],
                  );
            return picker == null
                ? Align(alignment: Alignment.centerLeft, child: content)
                : content;
          },
        ),
        const SizedBox(height: 18),
        if (action == _BatchAction.updatePerson)
          personEditor
        else if (action == _BatchAction.updateMedical)
          _MedicalBatchFields(
            year: year,
            selectedFieldKeys: selectedMedicalFieldKeys,
            fieldOperations: medicalFieldOperations,
            targetStatus: targetMedicalStatus,
            paidAtController: paidAtController,
            amountController: amountController,
            placeController: medicalPlaceController,
            exemptReasonController: exemptReasonController,
            onStatusChanged: onTargetMedicalStatusChanged,
            onOperationChanged: onMedicalFieldOperationChanged,
            onRemoveField: onRemoveMedicalField,
            onDraftChanged: onDraftChanged,
            onClear: !isRunning && selectedMedicalFieldKeys.isNotEmpty
                ? onClearFields
                : null,
          )
        else if (action == _BatchAction.updateSocial)
          _SocialBatchFields(
            selectedFieldKeys: selectedSocialFieldKeys,
            fieldOperations: socialFieldOperations,
            targetStatus: targetSocialStatus,
            placeController: socialPlaceController,
            sourceController: socialSourceController,
            remarkController: socialRemarkController,
            onStatusChanged: onTargetSocialStatusChanged,
            onOperationChanged: onSocialFieldOperationChanged,
            onRemoveField: onRemoveSocialField,
            onDraftChanged: onDraftChanged,
            onClear: !isRunning && selectedSocialFieldKeys.isNotEmpty
                ? onClearFields
                : null,
          )
        else if (action == _BatchAction.exportCsv)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
            decoration: BoxDecoration(
              border: Border(
                left: BorderSide(
                  color: Theme.of(context).colorScheme.primary,
                  width: 3,
                ),
              ),
              color: Theme.of(
                context,
              ).colorScheme.surfaceContainerLow.withValues(alpha: 0.7),
            ),
            child: const Row(
              children: [
                Icon(Icons.table_view_outlined, size: 20),
                SizedBox(width: 10),
                Expanded(child: Text('当前目标人员基础信息 · CSV')),
              ],
            ),
          )
        else
          _BatchInlineMessage(
            icon: Icons.touch_app_outlined,
            text: '请选择本次动作。',
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
      ],
    );
  }
}

enum _BatchWorklistResultKind {
  pending,
  ready,
  create,
  update,
  unchanged,
  invalid,
}

class _BatchWorklistVisual {
  const _BatchWorklistVisual({
    required this.icon,
    required this.foreground,
    required this.rowBackground,
  });

  final IconData icon;
  final Color foreground;
  final Color rowBackground;
}

_BatchWorklistVisual _batchWorklistVisual(
  ColorScheme colors,
  _BatchWorklistResultKind kind,
) {
  return switch (kind) {
    _BatchWorklistResultKind.pending => _BatchWorklistVisual(
      icon: Icons.pending_actions_outlined,
      foreground: colors.onSurfaceVariant,
      rowBackground: colors.surfaceContainerLowest,
    ),
    _BatchWorklistResultKind.ready => _BatchWorklistVisual(
      icon: Icons.check_circle_outline_rounded,
      foreground: colors.primary,
      rowBackground: colors.surfaceContainerLowest,
    ),
    _BatchWorklistResultKind.create => _BatchWorklistVisual(
      icon: Icons.add_circle_outline_rounded,
      foreground: colors.secondary,
      rowBackground: colors.secondaryContainer.withValues(alpha: 0.08),
    ),
    _BatchWorklistResultKind.update => _BatchWorklistVisual(
      icon: Icons.edit_note_rounded,
      foreground: colors.primary,
      rowBackground: colors.primaryContainer.withValues(alpha: 0.07),
    ),
    _BatchWorklistResultKind.unchanged => _BatchWorklistVisual(
      icon: Icons.horizontal_rule_rounded,
      foreground: colors.onSurfaceVariant,
      rowBackground: colors.surfaceContainerLowest,
    ),
    _BatchWorklistResultKind.invalid => _BatchWorklistVisual(
      icon: Icons.error_outline_rounded,
      foreground: colors.error,
      rowBackground: colors.errorContainer.withValues(alpha: 0.08),
    ),
  };
}

class _BatchWorklistChangeData {
  const _BatchWorklistChangeData({
    required this.label,
    required this.beforeValue,
    required this.afterValue,
    this.isHighRisk = false,
    this.fieldOrder = 0,
  });

  final String label;
  final String beforeValue;
  final String afterValue;
  final bool isHighRisk;
  final int fieldOrder;
}

class _BatchWorklistFilterData {
  const _BatchWorklistFilterData({required this.label, required this.value});

  final String label;
  final String value;
}

class _BatchWorklistRowData {
  const _BatchWorklistRowData({
    required this.personId,
    required this.name,
    required this.idCardText,
    required this.filterMatches,
    required this.changes,
    required this.emptyChangeText,
    required this.resultKind,
    required this.resultLabel,
    this.resultDetail,
  });

  final String personId;
  final String name;
  final String idCardText;
  final List<_BatchWorklistFilterData> filterMatches;
  final List<_BatchWorklistChangeData> changes;
  final String emptyChangeText;
  final _BatchWorklistResultKind resultKind;
  final String resultLabel;
  final String? resultDetail;
}

class _BatchTargetWorklist extends StatelessWidget {
  const _BatchTargetWorklist({
    required this.action,
    required this.hasExplicitCriteria,
    required this.hasUnsubmittedCriteria,
    required this.targetGuidanceTitle,
    required this.targetGuidanceMessage,
    required this.targetLoaded,
    required this.targetReady,
    required this.targetPreview,
    required this.targetRows,
    required this.personPreview,
    required this.annualPreview,
    required this.villageNames,
    required this.isTargetLoading,
    required this.isChangePreviewLoading,
    required this.isRunning,
    required this.targetErrorText,
    required this.pageErrorText,
    required this.changePreviewErrorText,
    required this.configurationIssue,
    required this.pageIndex,
    required this.pageSize,
    required this.hasPreviousPage,
    required this.hasNextPage,
    required this.onPreviousPage,
    required this.onNextPage,
    required this.onPageSelected,
    required this.onRegenerateChanges,
    required this.onOpenPerson,
  });

  final _BatchAction? action;
  final bool hasExplicitCriteria;
  final bool hasUnsubmittedCriteria;
  final String? targetGuidanceTitle;
  final String? targetGuidanceMessage;
  final bool targetLoaded;
  final bool targetReady;
  final BatchPreview? targetPreview;
  final List<AdvancedQueryPersonRow> targetRows;
  final BatchPersonChangePreview? personPreview;
  final BatchAnnualChangePreview? annualPreview;
  final Map<String, String> villageNames;
  final bool isTargetLoading;
  final bool isChangePreviewLoading;
  final bool isRunning;
  final String? targetErrorText;
  final String? pageErrorText;
  final String? changePreviewErrorText;
  final String? configurationIssue;
  final int pageIndex;
  final int pageSize;
  final bool hasPreviousPage;
  final bool hasNextPage;
  final VoidCallback? onPreviousPage;
  final VoidCallback? onNextPage;
  final ValueChanged<int>? onPageSelected;
  final VoidCallback? onRegenerateChanges;
  final ValueChanged<String> onOpenPerson;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    if (hasUnsubmittedCriteria || !hasExplicitCriteria) {
      return _BatchWorklistGuidance(
        icon: hasUnsubmittedCriteria
            ? Icons.search_rounded
            : Icons.filter_alt_outlined,
        title:
            targetGuidanceTitle ??
            (hasUnsubmittedCriteria ? '筛选条件待查询' : '尚未设置目标条件'),
        message:
            targetGuidanceMessage ??
            (hasUnsubmittedCriteria ? '点击查询后更新命中人员。' : '设置至少一个明确条件后，这里显示命中人员。'),
        color: hasUnsubmittedCriteria
            ? colors.tertiary
            : colors.onSurfaceVariant,
      );
    }
    final rows = _worklistRows();
    final target = targetPreview;
    final matchedCount = target?.matchedCount ?? 0;
    final firstItem = rows.isEmpty ? 0 : pageIndex * pageSize + 1;
    final lastItem = rows.isEmpty ? 0 : firstItem + rows.length - 1;
    final hasChangePreview = personPreview != null || annualPreview != null;
    final isCalculatingChanges =
        isChangePreviewLoading &&
        action != null &&
        action != _BatchAction.exportCsv;
    final showsChangeReview = hasChangePreview || isCalculatingChanges;
    final canGenerateChanges =
        action != null &&
        action != _BatchAction.exportCsv &&
        targetReady &&
        configurationIssue == null;
    final reviewTitle = switch ((action, showsChangeReview)) {
      (_BatchAction.exportCsv, _) => '导出名单审核',
      (_, true) => '逐人变更审核',
      _ => '目标名单审核',
    };
    final showPagination = matchedCount > pageSize || pageIndex > 0;
    final VoidCallback? generateAction =
        canGenerateChanges && !isRunning && !isChangePreviewLoading
        ? onRegenerateChanges
        : null;
    final showGenerateButton =
        action != null && action != _BatchAction.exportCsv;
    final Widget? generateButton = !showGenerateButton
        ? null
        : isCalculatingChanges
        ? OutlinedButton.icon(
            onPressed: null,
            icon: const SizedBox.square(
              dimension: 16,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
            label: const Text('正在计算'),
          )
        : hasChangePreview
        ? OutlinedButton.icon(
            onPressed: generateAction,
            icon: const Icon(Icons.refresh_rounded),
            label: const Text('重新计算'),
          )
        : FilledButton.tonalIcon(
            onPressed: generateAction,
            icon: const Icon(Icons.fact_check_outlined),
            label: const Text('生成修改结果'),
          );
    final header = _BatchWorklistHeader(
      title: reviewTitle,
      matchedCount: matchedCount,
      firstItem: firstItem,
      lastItem: lastItem,
      stats: hasChangePreview
          ? _BatchWorklistStats(
              personPreview: personPreview,
              annualPreview: annualPreview,
            )
          : isCalculatingChanges
          ? const _BatchWorklistCalculatingSummary()
          : null,
      actionButton: generateButton,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        header,
        if (action != null && configurationIssue != null) ...[
          const SizedBox(height: 12),
          _BatchInlineMessage(
            icon: Icons.edit_note_rounded,
            text: configurationIssue!,
            color: colors.tertiary,
          ),
        ],
        if (changePreviewErrorText != null) ...[
          const SizedBox(height: 12),
          _BatchInlineMessage(
            icon: Icons.error_outline_rounded,
            text: changePreviewErrorText!,
            color: colors.error,
          ),
        ],
        if (configurationIssue != null || changePreviewErrorText != null)
          const SizedBox(height: 12),
        if (isChangePreviewLoading) const LinearProgressIndicator(minHeight: 2),
        if (showPagination) ...[
          _BatchWorklistPagination(
            action: action,
            pageIndex: pageIndex,
            pageSize: pageSize,
            matchedCount: matchedCount,
            previousPage: hasPreviousPage ? onPreviousPage : null,
            nextPage: hasNextPage ? onNextPage : null,
            onPageSelected: onPageSelected,
          ),
          Divider(height: 1, color: colors.outlineVariant),
        ],
        _body(context, rows, hasChangePreview: hasChangePreview),
        if (showPagination) ...[
          Divider(height: 1, color: colors.outlineVariant),
          _BatchWorklistPagination(
            action: action,
            pageIndex: pageIndex,
            pageSize: pageSize,
            matchedCount: matchedCount,
            previousPage: hasPreviousPage ? onPreviousPage : null,
            nextPage: hasNextPage ? onNextPage : null,
            onPageSelected: onPageSelected,
          ),
        ],
      ],
    );
  }

  Widget _body(
    BuildContext context,
    List<_BatchWorklistRowData> rows, {
    required bool hasChangePreview,
  }) {
    final colors = Theme.of(context).colorScheme;
    if (hasUnsubmittedCriteria || !hasExplicitCriteria) {
      return _BatchWorklistState(
        icon: hasUnsubmittedCriteria
            ? Icons.search_rounded
            : Icons.filter_alt_outlined,
        title:
            targetGuidanceTitle ??
            (hasUnsubmittedCriteria ? '筛选条件待查询' : '尚未设置目标条件'),
        message:
            targetGuidanceMessage ??
            (hasUnsubmittedCriteria ? '点击查询后更新命中人员。' : '设置至少一个明确条件后，这里显示命中人员。'),
      );
    }
    if (targetErrorText != null) {
      return _BatchWorklistState(
        icon: Icons.error_outline_rounded,
        title: '目标范围加载失败',
        message: targetErrorText!,
        color: colors.error,
      );
    }
    if (targetLoaded && (targetPreview?.matchedCount ?? 0) == 0) {
      return const _BatchWorklistState(
        icon: Icons.person_off_outlined,
        title: '没有符合条件的人员',
        message: '调整目标条件后再继续批量处理。',
      );
    }
    if (pageErrorText != null &&
        personPreview == null &&
        annualPreview == null) {
      return _BatchWorklistState(
        icon: Icons.error_outline_rounded,
        title: '当前页人员加载失败',
        message: pageErrorText!,
        color: colors.error,
      );
    }
    if (!targetReady || targetPreview == null) {
      return _BatchWorklistState(
        icon: isTargetLoading
            ? Icons.manage_search_rounded
            : Icons.refresh_rounded,
        title: isTargetLoading ? '正在查询目标范围' : '目标范围需要重新查询',
        message: isTargetLoading ? '完成后将显示当前页命中人员。' : '重新查询当前条件后再生成修改结果。',
      );
    }
    if (isChangePreviewLoading &&
        personPreview == null &&
        annualPreview == null) {
      return _BatchWorklistState(
        icon: Icons.fact_check_outlined,
        title: '正在计算逐人修改结果',
        message: '正在校验全部命中人员，并生成当前页字段变化。',
      );
    }
    if (rows.isEmpty) {
      return _BatchWorklistState(
        icon: isTargetLoading || isChangePreviewLoading
            ? Icons.manage_search_rounded
            : Icons.person_off_outlined,
        title: isChangePreviewLoading
            ? '正在计算逐人修改结果'
            : isTargetLoading
            ? '正在读取当前页人员'
            : '当前页没有人员',
        message: isChangePreviewLoading
            ? '将校验全部命中人员，只在本页显示最多 $pageSize 人。'
            : '请返回上一页或重新查询当前条件。',
      );
    }
    final content = _BatchWorklistRows(
      rows: rows,
      showOutcome: hasChangePreview,
      onOpenPerson: onOpenPerson,
    );
    if (!isChangePreviewLoading && !isRunning && !isTargetLoading) {
      return content;
    }
    return IgnorePointer(child: Opacity(opacity: 0.58, child: content));
  }

  List<_BatchWorklistRowData> _worklistRows() {
    final person = personPreview;
    if (person != null) {
      return [
        for (final row in person.rows)
          _BatchWorklistRowData(
            personId: row.personId,
            name: row.name,
            idCardText: _maskedIdCard(row.targetPerson.idCardNo, empty: '未登记'),
            filterMatches: _filterMatches(row.targetPerson, person.criteria),
            changes: [
              for (final change in row.changes)
                _BatchWorklistChangeData(
                  label: change.fieldLabel,
                  beforeValue: _personValueText(change, change.beforeValue),
                  afterValue: _personValueText(change, change.afterValue),
                  isHighRisk: BatchPersonFieldCatalog.find(
                    change.fieldKey,
                  ).isHighRisk,
                  fieldOrder: BatchPersonFieldCatalog.fields.indexWhere(
                    (field) => field.key == change.fieldKey,
                  ),
                ),
            ],
            emptyChangeText: row.error ?? '',
            resultKind: row.error != null
                ? _BatchWorklistResultKind.invalid
                : row.hasChanges
                ? _BatchWorklistResultKind.update
                : _BatchWorklistResultKind.unchanged,
            resultLabel: row.error != null
                ? '校验失败'
                : row.hasChanges
                ? '将修改'
                : '无变化',
            resultDetail: row.error,
          ),
      ];
    }

    final annual = annualPreview;
    if (annual != null) {
      final annualRecordLabel = switch (annual.recordKind) {
        BatchAnnualRecordKind.medical => '${annual.year} 年医保记录',
        BatchAnnualRecordKind.socialSecurity =>
          '${annual.year} 年${annual.securityType ?? '社保'}记录',
      };
      return [
        for (final row in annual.rows)
          _BatchWorklistRowData(
            personId: row.personId,
            name: row.name,
            idCardText: _maskedIdCard(row.targetPerson.idCardNo, empty: '未登记'),
            filterMatches: _filterMatches(row.targetPerson, annual.criteria),
            changes: [
              for (final change in row.changes)
                _BatchWorklistChangeData(
                  label: change.fieldLabel,
                  beforeValue: _annualValueText(change, change.beforeValue),
                  afterValue: _annualValueText(change, change.afterValue),
                ),
            ],
            emptyChangeText: row.error ?? '',
            resultKind: switch (row.changeKind) {
              BatchAnnualChangeKind.create => _BatchWorklistResultKind.create,
              BatchAnnualChangeKind.update => _BatchWorklistResultKind.update,
              BatchAnnualChangeKind.unchanged =>
                _BatchWorklistResultKind.unchanged,
              BatchAnnualChangeKind.invalid => _BatchWorklistResultKind.invalid,
            },
            resultLabel: switch (row.changeKind) {
              BatchAnnualChangeKind.create => '将新增 $annualRecordLabel',
              BatchAnnualChangeKind.update => '将更新 $annualRecordLabel',
              BatchAnnualChangeKind.unchanged => '$annualRecordLabel 无变化',
              BatchAnnualChangeKind.invalid => '校验失败',
            },
            resultDetail: row.error,
          ),
      ];
    }

    final pendingLabel = switch (action) {
      null => '待选择动作',
      _ when configurationIssue != null => '待完善方案',
      _BatchAction.exportCsv => '不修改数据',
      _ => '待生成修改结果',
    };
    final resultKind = action == _BatchAction.exportCsv
        ? _BatchWorklistResultKind.ready
        : _BatchWorklistResultKind.pending;
    final resultLabel = switch (action) {
      null => '未选择动作',
      _ when configurationIssue != null => '方案未完成',
      _BatchAction.exportCsv => '可导出',
      _ => '待计算',
    };
    final criteria = targetPreview?.criteria;
    return [
      for (final row in targetRows)
        _BatchWorklistRowData(
          personId: row.personId,
          name: row.name,
          idCardText: _maskedIdCard(row.idCardNo, empty: '未登记'),
          filterMatches: criteria == null
              ? const <_BatchWorklistFilterData>[]
              : _filterMatches(row, criteria),
          changes: const <_BatchWorklistChangeData>[],
          emptyChangeText: pendingLabel,
          resultKind: resultKind,
          resultLabel: resultLabel,
          resultDetail: configurationIssue,
        ),
    ];
  }

  List<_BatchWorklistFilterData> _filterMatches(
    AdvancedQueryPersonRow row,
    AdvancedQueryCriteria criteria,
  ) {
    final matches = <_BatchWorklistFilterData>[];

    void add(String label, String value) {
      matches.add(_BatchWorklistFilterData(label: label, value: value));
    }

    if (_hasText(criteria.keyword)) {
      final keywordValues = <String>[];
      if (row.matchedKeywordFields.contains(QueryKeywordField.name)) {
        keywordValues.add('姓名 ${row.name}');
      }
      if (row.matchedKeywordFields.contains(QueryKeywordField.idCardNo)) {
        keywordValues.add('身份证 ${_maskedIdCard(row.idCardNo)}');
      }
      if (row.matchedKeywordFields.contains(QueryKeywordField.householdNo)) {
        keywordValues.add('户号 ${_filterValue(row.householdNo)}');
      }
      add('关键词命中', keywordValues.isEmpty ? '已匹配' : keywordValues.join('；'));
    }
    if (criteria.villageIds.isNotEmpty) add('所属村', row.villageName);
    if (criteria.genders.isNotEmpty) add('性别', row.gender);
    if (criteria.minimumAge != null || criteria.maximumAge != null) {
      add('年龄', row.age == null ? '未核实' : '${row.age} 周岁');
    }
    if (criteria.populationStatuses.isNotEmpty) {
      add('人口状态', PersonOptions.populationStatusLabel(row.populationStatus));
    }
    if (criteria.residenceStatuses.isNotEmpty) {
      add('居住状态', PersonOptions.residenceStatusLabel(row.residenceStatus));
    }
    if (criteria.educationLevels.isNotEmpty) {
      add('学历', PersonOptions.educationLevelLabel(row.educationLevel));
    }
    if (criteria.schoolStatuses.isNotEmpty) {
      add('在校状态', PersonOptions.schoolStatusLabel(row.schoolStatus));
    }
    if (criteria.maritalStatuses.isNotEmpty) {
      add('婚姻状态', PersonOptions.maritalStatusLabel(row.maritalStatus));
    }
    if (criteria.workAbilityStatuses.isNotEmpty) {
      add('劳动能力', PersonOptions.workAbilityStatusLabel(row.workAbilityStatus));
    }
    if (criteria.employmentStatuses.isNotEmpty) {
      add('就业状态', PersonOptions.employmentStatusLabel(row.employmentStatus));
    }
    if (criteria.civilAssistanceTypes.isNotEmpty) {
      add(
        '民政救助',
        _matchedOptionLabels(
          row.matchedCivilAssistanceTypes,
          PersonOptions.civilAssistanceTypes,
        ),
      );
    }
    if (criteria.disabilityTypes.isNotEmpty) {
      add('残疾类型', PersonOptions.disabilityTypeLabel(row.disabilityType));
    }
    if (criteria.disabilityLevels.isNotEmpty) {
      add('残疾等级', PersonOptions.disabilityLevelLabel(row.disabilityLevel));
    }
    if (criteria.specificIdentities.isNotEmpty) {
      add(
        '特定身份',
        _matchedOptionLabels(
          row.matchedSpecificIdentities,
          PersonOptions.specificIdentities,
        ),
      );
    }
    if (criteria.specialGroupCodes.isNotEmpty) {
      final selectedGroups = QuerySpecialGroupOptions.all
          .where(criteria.specialGroupCodes.contains)
          .where(row.matchedSpecialGroupCodes.contains)
          .map(QuerySpecialGroupOptions.label)
          .toList(growable: false);
      add('专项群体', selectedGroups.isEmpty ? '已匹配' : selectedGroups.join('、'));
    }
    if (criteria.householdFilter != HouseholdFilter.any) {
      add('入户状态', row.householdId == null ? '未入户' : '已入户');
    }
    if (criteria.householdHeadFilter != HouseholdHeadFilter.any) {
      add(
        '户主身份',
        row.householdId == null
            ? '未入户'
            : row.isHouseholdHead
            ? '户主'
            : '非户主成员',
      );
    }
    if (criteria.medicalStatuses.isNotEmpty) {
      add(
        '医保',
        '${criteria.year} 年 · '
            '${AnnualRecordOptions.statusLabel(row.medicalStatus)}',
      );
    }
    if (criteria.socialStatuses.isNotEmpty) {
      add(
        '社保',
        '${criteria.year} 年 · ${criteria.securityType} · '
            '${AnnualRecordOptions.statusLabel(row.socialSecurityStatus)}',
      );
    }
    if (criteria.tagIds.isNotEmpty) {
      add('标签', _filterValue(row.matchedTagSummary, empty: '已匹配'));
    }
    if (criteria.issueCodes.isNotEmpty) {
      final selectedIssues = QueryIssueOptions.all
          .where(criteria.issueCodes.contains)
          .where(row.matchedIssueCodes.contains)
          .map(QueryIssueOptions.label)
          .toList(growable: false);
      add('异常', selectedIssues.isEmpty ? '已匹配' : selectedIssues.join('、'));
    }
    return List<_BatchWorklistFilterData>.unmodifiable(matches);
  }

  String _filterValue(String? value, {String empty = '未填写'}) {
    final normalized = value?.trim();
    return normalized == null || normalized.isEmpty ? empty : normalized;
  }

  String _matchedOptionLabels(
    Set<String> matchedValues,
    List<PersonOption> options,
  ) {
    final labels = [
      for (final option in options)
        if (matchedValues.contains(option.code)) option.label,
    ];
    return labels.isEmpty ? '已匹配' : labels.join('、');
  }

  String _maskedIdCard(String? value, {String empty = '已匹配'}) {
    final normalized = value?.replaceAll(RegExp(r'[\s-]'), '') ?? '';
    if (normalized.length < 8) return empty;
    return '${normalized.substring(0, 4)}********'
        '${normalized.substring(normalized.length - 4)}';
  }

  String _personValueText(BatchPersonFieldChange change, Object? value) {
    if (value == null || value.toString().trim().isEmpty) return '未填写';
    if (value == true || value == 1) return '是';
    if (value == false || value == 0) return '否';
    final definition = BatchPersonFieldCatalog.find(change.fieldKey);
    if (definition.valueType == BatchPersonFieldValueType.option) {
      for (final option in definition.options) {
        if (option.code == value) return option.label;
      }
    }
    if (definition.valueType == BatchPersonFieldValueType.village) {
      return villageNames[value.toString()] ?? value.toString();
    }
    final text = value.toString();
    if (change.fieldKey == 'id_card_no' && text.length >= 8) {
      return '${text.substring(0, 4)}********${text.substring(text.length - 4)}';
    }
    if (change.fieldKey == 'contact_phone' && text.length >= 7) {
      return '${text.substring(0, 3)}****${text.substring(text.length - 4)}';
    }
    return text;
  }

  String _annualValueText(BatchAnnualFieldChange change, Object? value) {
    if (value == null || value.toString().trim().isEmpty) return '未填写';
    if (change.fieldKey == 'status') {
      return AnnualRecordOptions.statusLabel(value.toString());
    }
    if (change.fieldKey == 'amount' && value is num) {
      return '${(value / 100).toStringAsFixed(2)} 元';
    }
    if (change.fieldKey == 'proof_attachment_id') return '已关联';
    return value.toString();
  }
}

class _BatchWorklistHeader extends StatelessWidget {
  const _BatchWorklistHeader({
    required this.title,
    required this.matchedCount,
    required this.firstItem,
    required this.lastItem,
    required this.stats,
    required this.actionButton,
  });

  final String title;
  final int matchedCount;
  final int firstItem;
  final int lastItem;
  final Widget? stats;
  final Widget? actionButton;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final identity = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(
          header: true,
          child: Text(
            title,
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        const SizedBox(height: 4),
        Text.rich(
          TextSpan(
            children: [
              if (matchedCount == 0)
                const TextSpan(text: '目标人员逐项审核')
              else ...[
                const TextSpan(text: '命中 '),
                TextSpan(
                  text: '$matchedCount',
                  style: TextStyle(
                    color: colors.primary,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const TextSpan(text: ' 人'),
                if (firstItem != 0)
                  TextSpan(text: ' · 当前 $firstItem-$lastItem'),
              ],
            ],
          ),
          style: theme.textTheme.bodySmall?.copyWith(
            color: colors.onSurfaceVariant,
          ),
        ),
      ],
    );
    final reviewSummary = stats == null
        ? null
        : _BatchWorklistReviewSummary(child: stats!);
    return Semantics(
      container: true,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final usesLargeText = MediaQuery.textScalerOf(context).scale(14) > 18;
          final button = actionButton;
          final summary = reviewSummary;
          if (summary == null) {
            if (constraints.maxWidth < 520 || usesLargeText) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  identity,
                  if (button != null) ...[
                    const SizedBox(height: 12),
                    SizedBox(width: double.infinity, child: button),
                  ],
                ],
              );
            }
            return Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(child: identity),
                if (button != null) ...[const SizedBox(width: 20), button],
              ],
            );
          }
          if (constraints.maxWidth < 620 || usesLargeText) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                identity,
                const SizedBox(height: 12),
                summary,
                if (button != null) ...[
                  const SizedBox(height: 10),
                  SizedBox(width: double.infinity, child: button),
                ],
              ],
            );
          }
          final reviewActions = Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(child: summary),
              if (button != null) ...[const SizedBox(width: 14), button],
            ],
          );
          if (constraints.maxWidth < 1040) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [identity, const SizedBox(height: 12), reviewActions],
            );
          }
          return Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(child: identity),
              const SizedBox(width: 24),
              SizedBox(width: 620, child: reviewActions),
            ],
          );
        },
      ),
    );
  }
}

class _BatchWorklistReviewSummary extends StatelessWidget {
  const _BatchWorklistReviewSummary({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final label = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(Icons.fact_check_outlined, size: 17, color: colors.primary),
        const SizedBox(width: 6),
        Text(
          '审核结果',
          style: theme.textTheme.labelMedium?.copyWith(
            color: colors.onSurface,
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        final usesLargeText = MediaQuery.textScalerOf(context).scale(14) > 18;
        if (constraints.maxWidth < 390 || usesLargeText) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [label, const SizedBox(height: 7), child],
          );
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            label,
            const SizedBox(width: 12),
            SizedBox(
              height: 26,
              child: VerticalDivider(
                width: 1,
                thickness: 1,
                color: colors.outlineVariant,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(child: child),
          ],
        );
      },
    );
  }
}

class _BatchWorklistCalculatingSummary extends StatelessWidget {
  const _BatchWorklistCalculatingSummary();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox.square(
          dimension: 14,
          child: CircularProgressIndicator(
            strokeWidth: 2,
            color: colors.primary,
          ),
        ),
        const SizedBox(width: 8),
        Flexible(
          child: Text(
            '正在校验全部命中人员',
            style: theme.textTheme.bodySmall?.copyWith(
              color: colors.primary,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    );
  }
}

class _BatchWorklistStats extends StatelessWidget {
  const _BatchWorklistStats({
    required this.personPreview,
    required this.annualPreview,
  });

  final BatchPersonChangePreview? personPreview;
  final BatchAnnualChangePreview? annualPreview;

  @override
  Widget build(BuildContext context) {
    final stats = personPreview != null
        ? <(String, int, _BatchWorklistResultKind)>[
            (
              '将修改',
              personPreview!.changedCount,
              _BatchWorklistResultKind.update,
            ),
            (
              '无变化',
              personPreview!.unchangedCount,
              _BatchWorklistResultKind.unchanged,
            ),
            (
              '校验失败',
              personPreview!.invalidCount,
              _BatchWorklistResultKind.invalid,
            ),
          ]
        : <(String, int, _BatchWorklistResultKind)>[
            (
              '将新增',
              annualPreview!.createdCount,
              _BatchWorklistResultKind.create,
            ),
            (
              '将更新',
              annualPreview!.updatedCount,
              _BatchWorklistResultKind.update,
            ),
            (
              '无变化',
              annualPreview!.unchangedCount,
              _BatchWorklistResultKind.unchanged,
            ),
            (
              '校验失败',
              annualPreview!.invalidCount,
              _BatchWorklistResultKind.invalid,
            ),
          ];
    return Wrap(
      spacing: 14,
      runSpacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        for (var index = 0; index < stats.length; index++)
          _BatchWorklistStatItem(
            label: stats[index].$1,
            count: stats[index].$2,
            kind: stats[index].$3,
          ),
      ],
    );
  }
}

class _BatchWorklistStatItem extends StatelessWidget {
  const _BatchWorklistStatItem({
    required this.label,
    required this.count,
    required this.kind,
  });

  final String label;
  final int count;
  final _BatchWorklistResultKind kind;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final visual = _batchWorklistVisual(colors, kind);
    final foreground = count == 0 ? colors.onSurfaceVariant : visual.foreground;
    return Semantics(
      label: '$label $count',
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(visual.icon, size: 15, color: foreground),
            const SizedBox(width: 5),
            Text(
              '$count',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: foreground,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(width: 4),
            Text(
              label,
              style: theme.textTheme.bodySmall?.copyWith(
                color: foreground,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _BatchWorklistState extends StatelessWidget {
  const _BatchWorklistState({
    required this.icon,
    required this.title,
    required this.message,
    this.color,
  });

  final IconData icon;
  final String title;
  final String message;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final foreground = color ?? theme.colorScheme.onSurfaceVariant;
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 176),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 28, color: foreground),
              const SizedBox(height: 9),
              Text(
                title,
                textAlign: TextAlign.center,
                style: theme.textTheme.titleSmall?.copyWith(color: foreground),
              ),
              const SizedBox(height: 4),
              Text(
                message,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _BatchWorklistGuidance extends StatelessWidget {
  const _BatchWorklistGuidance({
    required this.icon,
    required this.title,
    required this.message,
    required this.color,
  });

  final IconData icon;
  final String title;
  final String message;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Semantics(
      container: true,
      liveRegion: true,
      label: '$title。$message',
      child: Padding(
        padding: const EdgeInsets.fromLTRB(2, 5, 2, 3),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 1),
              child: Icon(icon, size: 20, color: color),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: theme.textTheme.titleSmall?.copyWith(
                      color: color,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    message,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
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

class _BatchWorklistRows extends StatelessWidget {
  const _BatchWorklistRows({
    required this.rows,
    required this.showOutcome,
    required this.onOpenPerson,
  });

  final List<_BatchWorklistRowData> rows;
  final bool showOutcome;
  final ValueChanged<String> onOpenPerson;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var index = 0; index < rows.length; index++) ...[
            if (index > 0) const SizedBox(height: 10),
            _BatchWorklistReviewRow(
              key: ValueKey('batch-worklist-person-${rows[index].personId}'),
              row: rows[index],
              showOutcome: showOutcome,
              onOpenPerson: onOpenPerson,
            ),
          ],
        ],
      ),
    );
  }
}

class _BatchEvidenceTable extends StatelessWidget {
  const _BatchEvidenceTable({required this.matches});

  final List<_BatchWorklistFilterData> matches;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return LayoutBuilder(
      builder: (context, constraints) {
        final scaledTextSize = MediaQuery.textScalerOf(context).scale(14);
        final textScale = scaledTextSize / 14;
        final effectiveWidth =
            constraints.maxWidth / (textScale <= 0 ? 1 : textScale);
        final desiredGroups = effectiveWidth < 620
            ? 1
            : effectiveWidth < 1180
            ? 2
            : 3;
        final groupCount = matches.isEmpty
            ? 1
            : matches.length < desiredGroups
            ? matches.length
            : desiredGroups;
        final preferredLabelWidth = switch (groupCount) {
          1 => 136.0,
          2 => 112.0,
          _ => 96.0,
        };
        final maximumLabelWidth = constraints.maxWidth / groupCount * 0.42;
        final labelWidth = preferredLabelWidth < maximumLabelWidth
            ? preferredLabelWidth
            : maximumLabelWidth;
        final columnWidths = <int, TableColumnWidth>{};
        for (var index = 0; index < groupCount; index++) {
          columnWidths[index * 2] = FixedColumnWidth(labelWidth);
          columnWidths[index * 2 + 1] = const FlexColumnWidth();
        }

        Widget cell(
          String text, {
          required bool label,
          bool header = false,
          bool empty = false,
        }) {
          final background = header
              ? colors.surfaceContainer
              : label
              ? colors.surfaceContainerLow
              : colors.surfaceContainerLowest;
          return Container(
            constraints: const BoxConstraints(minHeight: 38),
            alignment: Alignment.centerLeft,
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            color: background,
            child: empty
                ? const SizedBox.shrink()
                : Text(
                    text,
                    style: header
                        ? theme.textTheme.labelSmall?.copyWith(
                            color: colors.onSurfaceVariant,
                            fontWeight: FontWeight.w700,
                          )
                        : label
                        ? theme.textTheme.labelMedium?.copyWith(
                            color: colors.onSurfaceVariant,
                            fontWeight: FontWeight.w600,
                          )
                        : theme.textTheme.bodySmall?.copyWith(
                            color: colors.onSurface,
                            fontWeight: FontWeight.w600,
                            height: 1.4,
                          ),
                  ),
          );
        }

        final rowCount = matches.isEmpty
            ? 1
            : (matches.length + groupCount - 1) ~/ groupCount;
        return Semantics(
          container: true,
          label: '命中依据表',
          child: ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: Table(
              columnWidths: columnWidths,
              defaultVerticalAlignment: TableCellVerticalAlignment.middle,
              border: TableBorder.all(color: colors.outlineVariant),
              children: [
                TableRow(
                  children: [
                    for (var index = 0; index < groupCount; index++) ...[
                      cell('筛选条件', label: true, header: true),
                      cell('该人员命中值', label: false, header: true),
                    ],
                  ],
                ),
                for (var rowIndex = 0; rowIndex < rowCount; rowIndex++)
                  TableRow(
                    children: [
                      for (
                        var groupIndex = 0;
                        groupIndex < groupCount;
                        groupIndex++
                      ) ...[
                        if (matches.isEmpty && rowIndex == 0) ...[
                          cell('当前筛选', label: true),
                          cell('已命中', label: false),
                        ] else if (rowIndex * groupCount + groupIndex <
                            matches.length) ...[
                          cell(
                            matches[rowIndex * groupCount + groupIndex].label,
                            label: true,
                          ),
                          cell(
                            matches[rowIndex * groupCount + groupIndex].value,
                            label: false,
                          ),
                        ] else ...[
                          cell('', label: true, empty: true),
                          cell('', label: false, empty: true),
                        ],
                      ],
                    ],
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _BatchWorklistPersonIdentity extends StatelessWidget {
  const _BatchWorklistPersonIdentity({required this.row, this.inline = false});

  final _BatchWorklistRowData row;
  final bool inline;

  @override
  Widget build(BuildContext context) {
    if (inline) {
      return Row(
        children: [
          Flexible(child: _BatchWorklistPersonName(row: row)),
          const SizedBox(width: 18),
          Flexible(flex: 2, child: _BatchWorklistPersonIdCard(row: row)),
        ],
      );
    }
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _BatchWorklistPersonName(row: row),
        const SizedBox(height: 3),
        _BatchWorklistPersonIdCard(row: row),
      ],
    );
  }
}

class _BatchWorklistPersonName extends StatelessWidget {
  const _BatchWorklistPersonName({required this.row});

  final _BatchWorklistRowData row;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final muted = row.resultKind == _BatchWorklistResultKind.unchanged;
    return Text(
      row.name,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: theme.textTheme.titleMedium?.copyWith(
        color: muted ? colors.onSurfaceVariant : colors.onSurface,
        fontWeight: muted ? FontWeight.w600 : FontWeight.w700,
      ),
    );
  }
}

class _BatchWorklistPersonIdCard extends StatelessWidget {
  const _BatchWorklistPersonIdCard({required this.row});

  final _BatchWorklistRowData row;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final muted = row.resultKind == _BatchWorklistResultKind.unchanged;
    return Text.rich(
      TextSpan(
        children: [
          const TextSpan(text: '身份证  '),
          TextSpan(
            text: row.idCardText,
            style: TextStyle(
              color: muted ? colors.onSurfaceVariant : colors.onSurface,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: theme.textTheme.bodySmall?.copyWith(
        color: colors.onSurfaceVariant,
      ),
    );
  }
}

class _BatchWorklistPersonCell extends StatelessWidget {
  const _BatchWorklistPersonCell({
    required this.row,
    required this.onOpenPerson,
    this.showResult = false,
  });

  final _BatchWorklistRowData row;
  final ValueChanged<String> onOpenPerson;
  final bool showResult;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final scaledBodySize = MediaQuery.textScalerOf(context).scale(14);
        final textScale = scaledBodySize / 14;
        final effectiveWidth =
            constraints.maxWidth / (textScale < 1 ? 1 : textScale);
        final usesLargeText = textScale > 1.28;
        if (!showResult) {
          return Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(child: _BatchWorklistPersonIdentity(row: row)),
              const SizedBox(width: 8),
              _BatchWorklistProfileButton(row: row, onOpenPerson: onOpenPerson),
            ],
          );
        }

        if (effectiveWidth < 520 || usesLargeText) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _BatchWorklistPersonIdentity(row: row),
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.centerRight,
                child: ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: constraints.maxWidth),
                  child: _BatchWorklistPersonActions(
                    row: row,
                    onOpenPerson: onOpenPerson,
                  ),
                ),
              ),
            ],
          );
        }

        if (effectiveWidth < 760) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _BatchWorklistPersonName(row: row),
              const SizedBox(height: 5),
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Expanded(child: _BatchWorklistPersonIdCard(row: row)),
                  const SizedBox(width: 16),
                  ConstrainedBox(
                    constraints: BoxConstraints(
                      maxWidth: constraints.maxWidth * 0.55,
                    ),
                    child: _BatchWorklistPersonActions(
                      row: row,
                      onOpenPerson: onOpenPerson,
                    ),
                  ),
                ],
              ),
            ],
          );
        }

        final actionsMaxWidth = effectiveWidth < 960
            ? constraints.maxWidth * 0.48
            : 460.0;
        return Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Expanded(
              child: _BatchWorklistPersonIdentity(row: row, inline: true),
            ),
            const SizedBox(width: 24),
            ConstrainedBox(
              constraints: BoxConstraints(maxWidth: actionsMaxWidth),
              child: _BatchWorklistPersonActions(
                row: row,
                onOpenPerson: onOpenPerson,
                showProfileLabel: effectiveWidth >= 900,
              ),
            ),
          ],
        );
      },
    );
  }
}

class _BatchWorklistPersonActions extends StatelessWidget {
  const _BatchWorklistPersonActions({
    required this.row,
    required this.onOpenPerson,
    this.showProfileLabel = false,
  });

  final _BatchWorklistRowData row;
  final ValueChanged<String> onOpenPerson;
  final bool showProfileLabel;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Flexible(child: _BatchWorklistResultIndicator(row: row)),
        const SizedBox(width: 12),
        SizedBox(
          height: 22,
          child: VerticalDivider(
            width: 1,
            thickness: 1,
            color: colors.outlineVariant,
          ),
        ),
        const SizedBox(width: 8),
        _BatchWorklistProfileButton(
          row: row,
          onOpenPerson: onOpenPerson,
          showLabel: showProfileLabel,
        ),
      ],
    );
  }
}

class _BatchWorklistProfileButton extends StatelessWidget {
  const _BatchWorklistProfileButton({
    required this.row,
    required this.onOpenPerson,
    this.showLabel = false,
  });

  final _BatchWorklistRowData row;
  final ValueChanged<String> onOpenPerson;
  final bool showLabel;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    void openPerson() => onOpenPerson(row.personId);

    if (showLabel) {
      return TextButton.icon(
        onPressed: openPerson,
        icon: const Icon(Icons.person_search_rounded, size: 18),
        label: const Text('查看档案'),
        style: TextButton.styleFrom(
          foregroundColor: colors.onSurfaceVariant,
          minimumSize: const Size(0, 40),
          padding: const EdgeInsets.symmetric(horizontal: 10),
          visualDensity: VisualDensity.compact,
        ),
      );
    }

    return IconButton(
      tooltip: '查看人员档案',
      onPressed: openPerson,
      icon: const Icon(Icons.person_search_rounded),
      color: colors.onSurfaceVariant,
      style: IconButton.styleFrom(
        minimumSize: const Size.square(40),
        maximumSize: const Size.square(40),
        padding: EdgeInsets.zero,
      ),
    );
  }
}

class _BatchWorklistResultIndicator extends StatelessWidget {
  const _BatchWorklistResultIndicator({required this.row});

  final _BatchWorklistRowData row;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final visual = _batchWorklistVisual(theme.colorScheme, row.resultKind);
    final showsChangeCount = _batchWorklistResultShowsChangeCount(row);
    final riskCount = row.changes.where((change) => change.isHighRisk).length;
    return Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 1),
          child: Icon(visual.icon, size: 16, color: visual.foreground),
        ),
        const SizedBox(width: 6),
        Flexible(
          child: Text.rich(
            TextSpan(
              children: [
                TextSpan(text: _batchWorklistResultLabel(row)),
                if (showsChangeCount) ...[
                  TextSpan(
                    text: '  ${row.changes.length}',
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                  const TextSpan(text: ' 项'),
                  if (riskCount > 0) TextSpan(text: ' · $riskCount 项高风险'),
                ],
              ],
            ),
            style: theme.textTheme.labelMedium?.copyWith(
              color: visual.foreground,
              fontWeight: row.resultKind == _BatchWorklistResultKind.unchanged
                  ? FontWeight.w500
                  : FontWeight.w700,
            ),
          ),
        ),
      ],
    );
  }
}

String _batchWorklistResultSummary(_BatchWorklistRowData row) {
  final label = _batchWorklistResultLabel(row);
  if (!_batchWorklistResultShowsChangeCount(row)) {
    return label;
  }
  final riskCount = row.changes.where((change) => change.isHighRisk).length;
  return '$label ${row.changes.length} 项'
      '${riskCount == 0 ? '' : ' · $riskCount 项高风险'}';
}

String _batchWorklistResultLabel(_BatchWorklistRowData row) {
  return switch (row.resultKind) {
    _BatchWorklistResultKind.pending =>
      row.emptyChangeText.isEmpty ? row.resultLabel : row.emptyChangeText,
    _ => row.resultLabel,
  };
}

bool _batchWorklistResultShowsChangeCount(_BatchWorklistRowData row) {
  if (row.changes.isEmpty) {
    return false;
  }
  return switch (row.resultKind) {
    _BatchWorklistResultKind.create ||
    _BatchWorklistResultKind.update ||
    _BatchWorklistResultKind.invalid => true,
    _ => false,
  };
}

class _BatchWorklistReviewRow extends StatelessWidget {
  const _BatchWorklistReviewRow({
    super.key,
    required this.row,
    required this.showOutcome,
    required this.onOpenPerson,
  });

  final _BatchWorklistRowData row;
  final bool showOutcome;
  final ValueChanged<String> onOpenPerson;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final visual = _batchWorklistVisual(colors, row.resultKind);
    final dense = row.resultKind == _BatchWorklistResultKind.unchanged;
    final hasOutcomeDetail =
        row.changes.isNotEmpty ||
        (row.resultKind == _BatchWorklistResultKind.invalid &&
            (row.resultDetail?.trim().isNotEmpty ?? false));
    final evidence = _BatchWorklistBand(
      label: '命中依据',
      child: _BatchEvidenceTable(matches: row.filterMatches),
    );
    final outcome = _BatchWorklistBand(
      label: '变更内容',
      child: _BatchWorklistOutcome(
        key: ValueKey('batch-outcome-${row.personId}-${row.resultKind.name}'),
        row: row,
        compact: false,
        showStatus: false,
      ),
    );
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: visual.rowBackground,
        border: Border.all(color: colors.outline.withValues(alpha: 0.58)),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          DecoratedBox(
            decoration: BoxDecoration(
              color: colors.surfaceContainer,
              border: Border(bottom: BorderSide(color: colors.outlineVariant)),
            ),
            child: Padding(
              padding: EdgeInsets.symmetric(
                horizontal: 16,
                vertical: dense ? 10 : 12,
              ),
              child: _BatchWorklistPersonCell(
                row: row,
                showResult: true,
                onOpenPerson: onOpenPerson,
              ),
            ),
          ),
          Padding(
            padding: EdgeInsets.fromLTRB(
              16,
              dense ? 10 : 12,
              16,
              dense ? 10 : 14,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (showOutcome && hasOutcomeDetail) ...[
                  outcome,
                  const SizedBox(height: 12),
                  Divider(height: 1, color: colors.outlineVariant),
                  const SizedBox(height: 12),
                ],
                evidence,
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _BatchWorklistBand extends StatelessWidget {
  const _BatchWorklistBand({required this.label, required this.child});

  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _BatchWorklistSectionLabel(label),
        const SizedBox(height: 7),
        child,
      ],
    );
  }
}

class _BatchWorklistSectionLabel extends StatelessWidget {
  const _BatchWorklistSectionLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Text(
      text,
      style: theme.textTheme.labelSmall?.copyWith(
        color: theme.colorScheme.onSurfaceVariant,
        fontWeight: FontWeight.w600,
      ),
    );
  }
}

class _BatchChangeList extends StatelessWidget {
  const _BatchChangeList({
    super.key,
    required this.changes,
    required this.resultKind,
    required this.compact,
  });

  final List<_BatchWorklistChangeData> changes;
  final _BatchWorklistResultKind resultKind;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final orderedEntries = changes.asMap().entries.toList(growable: false)
      ..sort((first, second) {
        final fieldOrder = first.value.fieldOrder.compareTo(
          second.value.fieldOrder,
        );
        return fieldOrder != 0 ? fieldOrder : first.key.compareTo(second.key);
      });
    final orderedChanges = [for (final entry in orderedEntries) entry.value];
    final afterColor = switch (resultKind) {
      _BatchWorklistResultKind.invalid => colors.error,
      _BatchWorklistResultKind.create => colors.onSecondaryContainer,
      _ => colors.onPrimaryContainer,
    };
    final afterBackground = switch (resultKind) {
      _BatchWorklistResultKind.invalid => colors.errorContainer.withValues(
        alpha: 0.42,
      ),
      _BatchWorklistResultKind.create => colors.secondaryContainer.withValues(
        alpha: 0.56,
      ),
      _ => colors.primaryContainer.withValues(alpha: 0.56),
    };

    Widget cell({
      required String text,
      required Color background,
      required Color foreground,
      required FontWeight fontWeight,
      bool header = false,
      String? semanticLabel,
    }) {
      final textWidget = Text(
        text,
        style: header
            ? theme.textTheme.labelSmall?.copyWith(
                color: foreground,
                fontWeight: fontWeight,
              )
            : theme.textTheme.bodyMedium?.copyWith(
                color: foreground,
                fontWeight: fontWeight,
                height: 1.35,
              ),
      );
      return Container(
        constraints: BoxConstraints(minHeight: header ? 36 : 42),
        alignment: Alignment.centerLeft,
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
        color: background,
        child: semanticLabel == null
            ? textWidget
            : Semantics(label: semanticLabel, child: textWidget),
      );
    }

    Widget fieldCell(_BatchWorklistChangeData change, {bool compact = false}) {
      final highRisk = change.isHighRisk;
      return cell(
        text: change.label,
        background: colors.surfaceContainerLow,
        foreground: highRisk ? colors.error : colors.onSurfaceVariant,
        fontWeight: highRisk ? FontWeight.w700 : FontWeight.w600,
        header: compact,
        semanticLabel: highRisk ? '${change.label}，高风险字段' : change.label,
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final scaledTextSize = MediaQuery.textScalerOf(context).scale(14);
        final textScale = scaledTextSize / 14;
        final effectiveWidth =
            constraints.maxWidth / (textScale <= 0 ? 1 : textScale);
        if (compact || effectiveWidth < 680) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var index = 0; index < orderedChanges.length; index++) ...[
                ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      DecoratedBox(
                        decoration: BoxDecoration(
                          border: Border.all(color: colors.outlineVariant),
                        ),
                        child: fieldCell(orderedChanges[index], compact: true),
                      ),
                      Table(
                        columnWidths: const {
                          0: FlexColumnWidth(),
                          1: FlexColumnWidth(),
                        },
                        defaultVerticalAlignment:
                            TableCellVerticalAlignment.middle,
                        border: TableBorder(
                          left: BorderSide(color: colors.outlineVariant),
                          right: BorderSide(color: colors.outlineVariant),
                          bottom: BorderSide(color: colors.outlineVariant),
                          horizontalInside: BorderSide(
                            color: colors.outlineVariant,
                          ),
                          verticalInside: BorderSide(
                            color: colors.outlineVariant,
                          ),
                        ),
                        children: [
                          TableRow(
                            children: [
                              cell(
                                text: '原有内容',
                                background: colors.surfaceContainer,
                                foreground: colors.onSurfaceVariant,
                                fontWeight: FontWeight.w700,
                                header: true,
                              ),
                              cell(
                                text: '变更后内容',
                                background: afterBackground,
                                foreground: afterColor,
                                fontWeight: FontWeight.w700,
                                header: true,
                              ),
                            ],
                          ),
                          TableRow(
                            children: [
                              cell(
                                text: orderedChanges[index].beforeValue,
                                background: colors.surfaceContainerLowest,
                                foreground: colors.onSurfaceVariant,
                                fontWeight: FontWeight.w500,
                              ),
                              cell(
                                text: orderedChanges[index].afterValue,
                                background: afterBackground,
                                foreground: afterColor,
                                fontWeight: FontWeight.w700,
                              ),
                            ],
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                if (index != orderedChanges.length - 1)
                  const SizedBox(height: 8),
              ],
            ],
          );
        }
        return Semantics(
          container: true,
          label: '变更内容对照表',
          child: ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: Table(
              columnWidths: const {
                0: FixedColumnWidth(132),
                1: FlexColumnWidth(1),
                2: FlexColumnWidth(1.15),
              },
              defaultVerticalAlignment: TableCellVerticalAlignment.middle,
              border: TableBorder.all(color: colors.outlineVariant),
              children: [
                TableRow(
                  children: [
                    cell(
                      text: '修改字段',
                      background: colors.surfaceContainer,
                      foreground: colors.onSurfaceVariant,
                      fontWeight: FontWeight.w700,
                      header: true,
                    ),
                    cell(
                      text: '原有内容',
                      background: colors.surfaceContainer,
                      foreground: colors.onSurfaceVariant,
                      fontWeight: FontWeight.w700,
                      header: true,
                    ),
                    cell(
                      text: '变更后内容',
                      background: afterBackground,
                      foreground: afterColor,
                      fontWeight: FontWeight.w700,
                      header: true,
                    ),
                  ],
                ),
                for (final change in orderedChanges)
                  TableRow(
                    children: [
                      fieldCell(change),
                      cell(
                        text: change.beforeValue,
                        background: colors.surfaceContainerLowest,
                        foreground: colors.onSurfaceVariant,
                        fontWeight: FontWeight.w500,
                      ),
                      cell(
                        text: change.afterValue,
                        background: afterBackground,
                        foreground: afterColor,
                        fontWeight: FontWeight.w700,
                      ),
                    ],
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _BatchWorklistOutcome extends StatelessWidget {
  const _BatchWorklistOutcome({
    super.key,
    required this.row,
    required this.compact,
    this.showStatus = true,
  });

  final _BatchWorklistRowData row;
  final bool compact;
  final bool showStatus;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final visual = _batchWorklistVisual(colors, row.resultKind);
    final statusText = _batchWorklistResultSummary(row);
    final muted =
        row.resultKind == _BatchWorklistResultKind.pending ||
        row.resultKind == _BatchWorklistResultKind.unchanged;
    final errorDetail = row.resultKind == _BatchWorklistResultKind.invalid
        ? row.resultDetail?.trim()
        : null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (showStatus)
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 1),
                child: Icon(visual.icon, size: 16, color: visual.foreground),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  statusText,
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: visual.foreground,
                    fontWeight: muted ? FontWeight.w500 : FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
        if (errorDetail != null && errorDetail.isNotEmpty) ...[
          if (showStatus) const SizedBox(height: 5),
          Padding(
            padding: EdgeInsets.only(left: showStatus ? 22 : 0),
            child: Text(
              errorDetail,
              style: theme.textTheme.bodySmall?.copyWith(
                color: colors.error,
                fontWeight: FontWeight.w600,
                height: 1.4,
              ),
            ),
          ),
        ],
        if (row.changes.isNotEmpty) ...[
          if (showStatus || (errorDetail != null && errorDetail.isNotEmpty))
            const SizedBox(height: 8),
          _BatchChangeList(
            key: ValueKey(
              'batch-change-${row.personId}-${row.resultKind.name}',
            ),
            changes: row.changes,
            resultKind: row.resultKind,
            compact: compact,
          ),
        ],
      ],
    );
  }
}

class _BatchWorklistPagination extends StatelessWidget {
  const _BatchWorklistPagination({
    required this.action,
    required this.pageIndex,
    required this.pageSize,
    required this.matchedCount,
    required this.previousPage,
    required this.nextPage,
    required this.onPageSelected,
  });

  final _BatchAction? action;
  final int pageIndex;
  final int pageSize;
  final int matchedCount;
  final VoidCallback? previousPage;
  final VoidCallback? nextPage;
  final ValueChanged<int>? onPageSelected;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final totalPages = ((matchedCount + pageSize - 1) ~/ pageSize)
        .clamp(1, 1 << 30)
        .toInt();
    final firstItem = matchedCount == 0 ? 0 : pageIndex * pageSize + 1;
    final uncappedLastItem = firstItem + pageSize - 1;
    final lastItem = uncappedLastItem > matchedCount
        ? matchedCount
        : uncappedLastItem;
    final firstPage = pageIndex > 0 && onPageSelected != null
        ? () => onPageSelected!(0)
        : null;
    final lastPage = pageIndex < totalPages - 1 && onPageSelected != null
        ? () => onPageSelected!(totalPages - 1)
        : null;
    final scopeLabel = switch (action) {
      null => '当前仅审阅本页目标',
      _BatchAction.exportCsv => '导出包含全部命中人员',
      _ => '批量校验覆盖全部命中人员，实际仅写入有变化记录',
    };
    final summary = Text(
      '当前 $firstItem-$lastItem / 共 $matchedCount 人 · '
      '第 ${pageIndex + 1} / $totalPages 页 · $scopeLabel',
      style: theme.textTheme.bodySmall?.copyWith(
        color: theme.colorScheme.onSurfaceVariant,
      ),
    );
    final navigation = Wrap(
      spacing: 2,
      runSpacing: 4,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        IconButton(
          tooltip: '第一页',
          onPressed: firstPage,
          icon: const Icon(Icons.first_page_rounded),
        ),
        IconButton(
          tooltip: '上一页',
          onPressed: previousPage,
          icon: const Icon(Icons.chevron_left_rounded),
        ),
        if (totalPages > 5)
          TextButton.icon(
            onPressed: onPageSelected == null
                ? null
                : () => _showPageJumpDialog(context, totalPages),
            icon: const Icon(Icons.find_in_page_outlined, size: 18),
            label: const Text('跳页'),
          ),
        IconButton(
          tooltip: '下一页',
          onPressed: nextPage,
          icon: const Icon(Icons.chevron_right_rounded),
        ),
        IconButton(
          tooltip: '最后一页',
          onPressed: lastPage,
          icon: const Icon(Icons.last_page_rounded),
        ),
      ],
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final usesLargeText = MediaQuery.textScalerOf(context).scale(14) > 18;
          if (constraints.maxWidth < 680 || usesLargeText) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                summary,
                const SizedBox(height: 4),
                Align(alignment: Alignment.centerRight, child: navigation),
              ],
            );
          }
          return Row(
            children: [
              Expanded(child: summary),
              const SizedBox(width: 12),
              navigation,
            ],
          );
        },
      ),
    );
  }

  Future<void> _showPageJumpDialog(BuildContext context, int totalPages) async {
    final selectedPage = await showDialog<int>(
      context: context,
      builder: (dialogContext) {
        var pageText = '${pageIndex + 1}';
        String? errorText;
        return StatefulBuilder(
          builder: (context, setDialogState) {
            void submit() {
              final page = int.tryParse(pageText.trim());
              if (page == null || page < 1 || page > totalPages) {
                setDialogState(() => errorText = '请输入 1 至 $totalPages 的页码');
                return;
              }
              Navigator.of(dialogContext).pop(page - 1);
            }

            return AlertDialog(
              title: const Text('跳转页码'),
              content: TextFormField(
                initialValue: pageText,
                autofocus: true,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(
                  labelText: '页码',
                  helperText: '共 $totalPages 页',
                  errorText: errorText,
                ),
                onChanged: (value) => pageText = value,
                onFieldSubmitted: (value) {
                  pageText = value;
                  submit();
                },
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(dialogContext).pop(),
                  child: const Text('取消'),
                ),
                FilledButton(onPressed: submit, child: const Text('跳转')),
              ],
            );
          },
        );
      },
    );
    if (!context.mounted || selectedPage == null) return;
    onPageSelected?.call(selectedPage);
  }
}

class _BatchReviewPanel extends StatelessWidget {
  const _BatchReviewPanel({
    required this.action,
    required this.targetPreview,
    required this.targetLoaded,
    required this.targetReady,
    required this.personPreview,
    required this.annualPreview,
    required this.mutationCount,
    required this.personPlanComplete,
    required this.configurationIssue,
    required this.isChangePreviewLoading,
    required this.isRunning,
    required this.resultText,
    required this.errorText,
    required this.onConfirmExecution,
  });

  final _BatchAction? action;
  final BatchPreview? targetPreview;
  final bool targetLoaded;
  final bool targetReady;
  final BatchPersonChangePreview? personPreview;
  final BatchAnnualChangePreview? annualPreview;
  final int mutationCount;
  final bool personPlanComplete;
  final String? configurationIssue;
  final bool isChangePreviewLoading;
  final bool isRunning;
  final String? resultText;
  final String? errorText;
  final VoidCallback? onConfirmExecution;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final status = _reviewStatus(context);
    final hasChangePreview = personPreview != null || annualPreview != null;
    final changePreviewCanExecute =
        personPreview?.canExecute == true || annualPreview?.canExecute == true;
    final isExport = action == _BatchAction.exportCsv;
    final primaryAction = isRunning || isChangePreviewLoading
        ? null
        : isExport
        ? onConfirmExecution
        : hasChangePreview && changePreviewCanExecute
        ? onConfirmExecution
        : null;
    final primaryLabel = isRunning
        ? '执行中'
        : isChangePreviewLoading
        ? '正在计算修改结果'
        : action == null
        ? '请选择本次动作'
        : configurationIssue != null
        ? '请先完成动作配置'
        : isExport
        ? '确认导出'
        : !hasChangePreview
        ? '待生成修改结果'
        : changePreviewCanExecute
        ? '确认执行'
        : (personPreview?.invalidCount ?? annualPreview?.invalidCount ?? 0) > 0
        ? '存在校验问题'
        : '没有实际变化';
    final showPrimaryButton =
        isRunning || isExport || (hasChangePreview && changePreviewCanExecute);
    final primaryButton = showPrimaryButton
        ? FilledButton.icon(
            onPressed: primaryAction,
            icon: isRunning
                ? const SizedBox.square(
                    dimension: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : Icon(
                    isExport
                        ? Icons.ios_share_rounded
                        : Icons.play_arrow_rounded,
                  ),
            label: Text(primaryLabel),
          )
        : null;
    final summary = Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 1),
          child: Icon(status.icon, size: 21, color: status.color),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Semantics(
            liveRegion: isRunning || errorText != null || resultText != null,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  status.title,
                  style: theme.textTheme.titleSmall?.copyWith(
                    color: status.color,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  status.message,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );

    return Container(
      color: colorScheme.surfaceContainerLow.withValues(alpha: 0.72),
      padding: const EdgeInsets.fromLTRB(18, 14, 18, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LayoutBuilder(
            builder: (context, constraints) {
              final usesLargeText =
                  MediaQuery.textScalerOf(context).scale(14) > 18;
              if (constraints.maxWidth < 720 || usesLargeText) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    summary,
                    if (primaryButton != null) ...[
                      const SizedBox(height: 12),
                      primaryButton,
                    ],
                  ],
                );
              }
              return Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Expanded(child: summary),
                  if (primaryButton != null) ...[
                    const SizedBox(width: 24),
                    SizedBox(width: 220, child: primaryButton),
                  ],
                ],
              );
            },
          ),
          if (errorText != null) ...[
            const SizedBox(height: 12),
            _BatchInlineMessage(
              icon: Icons.error_outline_rounded,
              text: errorText!,
              color: colorScheme.error,
            ),
          ],
          if (resultText != null) ...[
            const SizedBox(height: 12),
            _BatchInlineMessage(
              icon: Icons.check_circle_outline_rounded,
              text: resultText!,
              color: colorScheme.primary,
            ),
          ],
        ],
      ),
    );
  }

  _ReviewStatus _reviewStatus(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    if (isRunning) {
      return _ReviewStatus(
        icon: Icons.sync_rounded,
        title: '批次正在执行',
        message: '请保持当前数据包打开；执行完成后，请重新查询目标范围。',
        color: colors.primary,
      );
    }
    if (errorText != null) {
      return _ReviewStatus(
        icon: Icons.error_outline_rounded,
        title: action == _BatchAction.exportCsv ? '名单导出未完成' : '批次未能执行',
        message: '请根据下方错误信息处理后，重新核对并执行。',
        color: colors.error,
      );
    }
    if (resultText != null) {
      final isExport = action == _BatchAction.exportCsv;
      return _ReviewStatus(
        icon: Icons.check_circle_outline_rounded,
        title: isExport ? '名单导出完成' : '批次执行完成',
        message: isExport ? '导出文件已生成，可继续使用当前目标范围。' : '数据已更新，请重新查询目标范围。',
        color: colors.primary,
      );
    }
    if (!targetReady) {
      final hasNoMatches =
          targetLoaded && (targetPreview?.matchedCount ?? 0) == 0;
      return _ReviewStatus(
        icon: hasNoMatches
            ? Icons.person_off_outlined
            : Icons.pending_actions_outlined,
        title: hasNoMatches ? '没有可处理的目标人员' : '目标范围尚未就绪',
        message: hasNoMatches
            ? '当前条件没有命中人员，请调整目标范围。'
            : '设置至少一个明确条件并点击查询，等待目标范围计算完成。',
        color: colors.onSurfaceVariant,
      );
    }
    final currentConfigurationIssue = configurationIssue;
    if (currentConfigurationIssue != null) {
      return _ReviewStatus(
        icon: Icons.playlist_add_rounded,
        title: '本次动作尚未配置',
        message: currentConfigurationIssue,
        color: colors.tertiary,
      );
    }
    final selectedAction = action;
    if (selectedAction == null) {
      return _ReviewStatus(
        icon: Icons.touch_app_outlined,
        title: '请选择本次动作',
        message: '选择后将显示对应设置。',
        color: colors.onSurfaceVariant,
      );
    }
    if (selectedAction == _BatchAction.updatePerson) {
      if (mutationCount == 0) {
        return _ReviewStatus(
          icon: Icons.playlist_add_rounded,
          title: '未配置修改字段',
          message: '当前批次没有人员档案修改项。',
          color: colors.onSurfaceVariant,
        );
      }
      if (!personPlanComplete) {
        return _ReviewStatus(
          icon: Icons.edit_note_rounded,
          title: '修改方案尚未填写完整',
          message: '请为每个“设置为”字段选择或填写目标值。',
          color: colors.tertiary,
        );
      }
    }

    if (isChangePreviewLoading) {
      return _ReviewStatus(
        icon: Icons.sync_rounded,
        title: '正在计算逐人修改结果',
        message: '正在校验全部命中人员，请稍候。',
        color: colors.primary,
      );
    }

    if (selectedAction == _BatchAction.updatePerson) {
      final preview = personPreview;
      if (preview == null) {
        return _ReviewStatus(
          icon: Icons.fact_check_outlined,
          title: '修改方案待核对',
          message: '已配置 $mutationCount 个字段，生成后可逐人核对修改前后值。',
          color: colors.onSurfaceVariant,
        );
      }
      return _changeReviewStatus(
        colors,
        changedCount: preview.changedCount,
        unchangedCount: preview.unchangedCount,
        invalidCount: preview.invalidCount,
        readyMessage:
            '将修改 ${preview.changedCount} 人，保持不变 ${preview.unchangedCount} 人。',
      );
    }

    if (selectedAction == _BatchAction.updateMedical ||
        selectedAction == _BatchAction.updateSocial) {
      final preview = annualPreview;
      if (preview == null) {
        return _ReviewStatus(
          icon: Icons.fact_check_outlined,
          title: '年度记录方案待核对',
          message: '生成后将在命中列表中显示真实年度记录的修改前后值。',
          color: colors.onSurfaceVariant,
        );
      }
      return _changeReviewStatus(
        colors,
        changedCount: preview.changedCount,
        unchangedCount: preview.unchangedCount,
        invalidCount: preview.invalidCount,
        readyMessage:
            '将新增 ${preview.createdCount} 条、更新 ${preview.updatedCount} 条，'
            '保持不变 ${preview.unchangedCount} 条。',
      );
    }

    final matchedCount = targetPreview?.matchedCount ?? 0;
    return _ReviewStatus(
      icon: Icons.table_view_outlined,
      title: '导出名单已就绪',
      message: '当前目标范围共 $matchedCount 人，确认后选择保存位置。',
      color: colors.primary,
    );
  }

  _ReviewStatus _changeReviewStatus(
    ColorScheme colors, {
    required int changedCount,
    required int unchangedCount,
    required int invalidCount,
    required String readyMessage,
  }) {
    if (invalidCount > 0) {
      return _ReviewStatus(
        icon: Icons.error_outline_rounded,
        title: '存在校验问题',
        message: '$invalidCount 人未通过校验，当前批次不可执行。',
        color: colors.error,
      );
    }
    if (changedCount == 0) {
      return _ReviewStatus(
        icon: Icons.info_outline_rounded,
        title: '没有实际变化',
        message: '全部 $unchangedCount 人的当前值已与修改方案一致。',
        color: colors.tertiary,
      );
    }
    return _ReviewStatus(
      icon: Icons.check_circle_outline_rounded,
      title: '修改结果已通过校验',
      message: readyMessage,
      color: colors.primary,
    );
  }
}

class _ReviewMetricRow extends StatelessWidget {
  const _ReviewMetricRow({required this.items});

  final List<_ReviewMetricData> items;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    Widget metric(_ReviewMetricData item) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          item.label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          item.value,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: theme.textTheme.titleMedium?.copyWith(
            color: item.valueColor,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
    if (items.isEmpty) return const SizedBox.shrink();
    final hasLargeText = MediaQuery.textScalerOf(context).scale(14) > 18;
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < 600 || hasLargeText) {
          final useSingleColumn =
              items.length == 1 ||
              items.length == 3 ||
              constraints.maxWidth < 360 ||
              hasLargeText;
          final width = useSingleColumn
              ? constraints.maxWidth
              : (constraints.maxWidth - 12) / 2;
          return Wrap(
            spacing: useSingleColumn ? 0 : 12,
            runSpacing: 12,
            children: [
              for (final item in items)
                SizedBox(width: width, child: metric(item)),
            ],
          );
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (var index = 0; index < items.length; index++) ...[
              if (index > 0) const SizedBox(width: 12),
              Expanded(child: metric(items[index])),
            ],
          ],
        );
      },
    );
  }
}

class _ReviewMetricData {
  const _ReviewMetricData({
    required this.label,
    required this.value,
    this.valueColor,
  });

  final String label;
  final String value;
  final Color? valueColor;
}

class _ReviewDetailWrap extends StatelessWidget {
  const _ReviewDetailWrap({required this.items});

  final List<_ReviewDetailData> items;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        final itemWidth = constraints.maxWidth < 520
            ? constraints.maxWidth
            : constraints.maxWidth < 760
            ? (constraints.maxWidth - 20) / 2
            : 190.0;
        return Wrap(
          spacing: 20,
          runSpacing: 12,
          children: [
            for (final item in items)
              SizedBox(
                width: itemWidth,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.label,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      item.value,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
          ],
        );
      },
    );
  }
}

class _ReviewDetailData {
  const _ReviewDetailData({required this.label, required this.value});

  final String label;
  final String value;
}

class _ReviewStatus {
  const _ReviewStatus({
    required this.icon,
    required this.title,
    required this.message,
    required this.color,
  });

  final IconData icon;
  final String title;
  final String message;
  final Color color;
}

class _BatchInlineMessage extends StatelessWidget {
  const _BatchInlineMessage({
    required this.icon,
    required this.text,
    required this.color,
  });

  final IconData icon;
  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 18, color: color),
        const SizedBox(width: 7),
        Expanded(
          child: Text(
            text,
            style: Theme.of(
              context,
            ).textTheme.bodySmall?.copyWith(color: color),
          ),
        ),
      ],
    );
  }
}

bool _useWideBatchSettingsLayout(
  BuildContext context,
  BoxConstraints constraints,
) {
  return constraints.maxWidth >= 900 &&
      MediaQuery.textScalerOf(context).scale(14) <= 18;
}

class _BatchSettingsEditor extends StatelessWidget {
  const _BatchSettingsEditor({
    required this.summary,
    required this.wideLayout,
    required this.body,
    this.hasTrailingAction = false,
    this.footer,
    this.onClear,
  });

  final String summary;
  final bool wideLayout;
  final Widget body;
  final bool hasTrailingAction;
  final Widget? footer;
  final VoidCallback? onClear;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: colors.surfaceContainerLowest,
        border: Border.all(color: colors.outlineVariant),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            color: colors.surfaceContainerLow.withValues(alpha: 0.72),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            child: _BatchSettingsHeading(summary: summary, onClear: onClear),
          ),
          Divider(height: 1, color: colors.outlineVariant),
          if (wideLayout) ...[
            _BatchSettingTableHeader(hasTrailingAction: hasTrailingAction),
            Divider(height: 1, color: colors.outlineVariant),
          ],
          body,
          if (footer != null) ...[
            Divider(height: 1, color: colors.outlineVariant),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
              child: footer!,
            ),
          ],
        ],
      ),
    );
  }
}

class _BatchSettingsHeading extends StatelessWidget {
  const _BatchSettingsHeading({required this.summary, required this.onClear});

  final String summary;
  final VoidCallback? onClear;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final titleStyle = theme.textTheme.titleSmall?.copyWith(
      fontWeight: FontWeight.w600,
    );
    final summaryStyle = theme.textTheme.labelMedium?.copyWith(
      color: theme.colorScheme.primary,
      fontWeight: FontWeight.w600,
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        final hasLargeText = MediaQuery.textScalerOf(context).scale(14) > 18;
        final stackSummary = constraints.maxWidth < 280 || hasLargeText;
        final title = Row(
          children: [
            Icon(
              Icons.tune_rounded,
              size: 19,
              color: theme.colorScheme.onSurfaceVariant,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                '变更设置',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: titleStyle,
              ),
            ),
            const SizedBox(width: 8),
            _BatchQuickClearButton(tooltip: '清除全部修改字段', onPressed: onClear),
          ],
        );
        if (stackSummary) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              title,
              const SizedBox(height: 4),
              Text(
                summary,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: summaryStyle,
              ),
            ],
          );
        }
        return Row(
          children: [
            Icon(
              Icons.tune_rounded,
              size: 19,
              color: theme.colorScheme.onSurfaceVariant,
            ),
            const SizedBox(width: 8),
            Text('变更设置', style: titleStyle),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                summary,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: summaryStyle,
              ),
            ),
            const SizedBox(width: 8),
            _BatchQuickClearButton(tooltip: '清除全部修改字段', onPressed: onClear),
          ],
        );
      },
    );
  }
}

class _BatchSettingTableHeader extends StatelessWidget {
  const _BatchSettingTableHeader({required this.hasTrailingAction});

  static const double fieldWidth = 220;
  static const double operationWidth = 144;
  static const double trailingWidth = 48;
  static const double gap = 12;
  static const double contentMaxWidth = 1180;

  final bool hasTrailingAction;

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.labelMedium?.copyWith(
      color: Theme.of(context).colorScheme.onSurfaceVariant,
      fontWeight: FontWeight.w600,
    );
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
      child: Align(
        alignment: Alignment.centerLeft,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: contentMaxWidth),
          child: Row(
            children: [
              SizedBox(
                width: fieldWidth,
                child: Text('字段', style: style),
              ),
              const SizedBox(width: gap),
              SizedBox(
                width: operationWidth,
                child: Text('处理方式', style: style),
              ),
              const SizedBox(width: gap),
              Expanded(child: Text('目标值', style: style)),
              if (hasTrailingAction) ...[
                const SizedBox(width: gap),
                SizedBox(
                  width: trailingWidth,
                  child: Text('操作', textAlign: TextAlign.center, style: style),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _BatchSettingRows extends StatelessWidget {
  const _BatchSettingRows({required this.rows});

  final List<Widget> rows;

  @override
  Widget build(BuildContext context) {
    final dividerColor = Theme.of(context).colorScheme.outlineVariant;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var index = 0; index < rows.length; index++) ...[
          rows[index],
          if (index != rows.length - 1) Divider(height: 1, color: dividerColor),
        ],
      ],
    );
  }
}

class _BatchSettingRowLayout extends StatelessWidget {
  const _BatchSettingRowLayout({
    required this.wideLayout,
    required this.identity,
    required this.operation,
    required this.value,
    this.trailing,
  });

  final bool wideLayout;
  final Widget identity;
  final Widget operation;
  final Widget value;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    if (wideLayout) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        child: Align(
          alignment: Alignment.centerLeft,
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              maxWidth: _BatchSettingTableHeader.contentMaxWidth,
            ),
            child: Row(
              children: [
                SizedBox(
                  width: _BatchSettingTableHeader.fieldWidth,
                  child: identity,
                ),
                const SizedBox(width: _BatchSettingTableHeader.gap),
                SizedBox(
                  width: _BatchSettingTableHeader.operationWidth,
                  child: operation,
                ),
                const SizedBox(width: _BatchSettingTableHeader.gap),
                Expanded(child: value),
                if (trailing != null) ...[
                  const SizedBox(width: _BatchSettingTableHeader.gap),
                  SizedBox(
                    width: _BatchSettingTableHeader.trailingWidth,
                    child: trailing,
                  ),
                ],
              ],
            ),
          ),
        ),
      );
    }
    return LayoutBuilder(
      builder: (context, constraints) {
        final hasLargeText = MediaQuery.textScalerOf(context).scale(14) > 18;
        final usePairedControls = constraints.maxWidth >= 560 && !hasLargeText;
        final trailingAction = trailing;
        final stackTrailing =
            trailingAction != null &&
            (constraints.maxWidth < 260 ||
                (hasLargeText && constraints.maxWidth < 360));
        final operationControl = _BatchCompactSettingControl(
          label: '处理方式',
          child: operation,
        );
        final valueControl = _BatchCompactSettingControl(
          label: '目标值',
          child: value,
        );
        final controls = usePairedControls
            ? Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: _BatchSettingTableHeader.operationWidth,
                    child: operationControl,
                  ),
                  const SizedBox(width: 12),
                  Expanded(child: valueControl),
                ],
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  operationControl,
                  const SizedBox(height: 10),
                  valueControl,
                ],
              );
        final identityAndAction = trailingAction == null
            ? identity
            : stackTrailing
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  identity,
                  const SizedBox(height: 6),
                  Align(
                    alignment: Alignment.centerRight,
                    child: SizedBox(
                      width: _BatchSettingTableHeader.trailingWidth,
                      child: trailingAction,
                    ),
                  ),
                ],
              )
            : Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Expanded(child: identity),
                  const SizedBox(width: 8),
                  SizedBox(
                    width: _BatchSettingTableHeader.trailingWidth,
                    child: trailingAction,
                  ),
                ],
              );
        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [identityAndAction, const SizedBox(height: 11), controls],
          ),
        );
      },
    );
  }
}

class _BatchCompactSettingControl extends StatelessWidget {
  const _BatchCompactSettingControl({required this.label, required this.child});

  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 2, bottom: 5),
          child: Text(
            label,
            style: theme.textTheme.labelSmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ),
        child,
      ],
    );
  }
}

class _BatchSettingsEmptyState extends StatelessWidget {
  const _BatchSettingsEmptyState();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            Icons.playlist_add_rounded,
            size: 20,
            color: theme.colorScheme.onSurfaceVariant,
          ),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              '尚未添加修改字段',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _PersonBatchFields extends StatefulWidget {
  const _PersonBatchFields({
    required this.mutations,
    required this.villages,
    required this.enabled,
    required this.onOperationChanged,
    required this.onValueChanged,
    required this.onRemove,
    required this.onClear,
  });

  final List<_PersonMutationDraft> mutations;
  final AsyncValue<List<VillageOption>> villages;
  final bool enabled;
  final void Function(String, BatchFieldMutationOperation) onOperationChanged;
  final void Function(String, Object?) onValueChanged;
  final ValueChanged<String> onRemove;
  final VoidCallback? onClear;

  @override
  State<_PersonBatchFields> createState() => _PersonBatchFieldsState();
}

class _PersonBatchFieldsState extends State<_PersonBatchFields> {
  final ScrollController _scrollController = ScrollController();

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final mutations = widget.mutations;
    final villages = widget.villages;
    final enabled = widget.enabled;
    return LayoutBuilder(
      builder: (context, constraints) {
        final useWideLayout = _useWideBatchSettingsLayout(context, constraints);
        final body = mutations.isEmpty
            ? const _BatchSettingsEmptyState()
            : ConstrainedBox(
                constraints: BoxConstraints(
                  maxHeight: useWideLayout ? 540 : 480,
                ),
                child: Scrollbar(
                  controller: _scrollController,
                  thumbVisibility: true,
                  interactive: true,
                  child: SingleChildScrollView(
                    controller: _scrollController,
                    primary: false,
                    child: _BatchSettingRows(
                      rows: [
                        for (final mutation in mutations)
                          _PersonMutationRow(
                            mutation: mutation,
                            villages: villages,
                            enabled: enabled,
                            wideLayout: useWideLayout,
                            onOperationChanged: widget.onOperationChanged,
                            onValueChanged: widget.onValueChanged,
                            onRemove: widget.onRemove,
                          ),
                      ],
                    ),
                  ),
                ),
              );
        return _BatchSettingsEditor(
          summary: '已配置 ${mutations.length} 项',
          wideLayout: useWideLayout,
          hasTrailingAction: true,
          body: body,
          footer: const _BatchMutationPlanNote(),
          onClear: widget.onClear,
        );
      },
    );
  }
}

class _PersonMutationRow extends StatelessWidget {
  const _PersonMutationRow({
    required this.mutation,
    required this.villages,
    required this.enabled,
    required this.wideLayout,
    required this.onOperationChanged,
    required this.onValueChanged,
    required this.onRemove,
  });

  final _PersonMutationDraft mutation;
  final AsyncValue<List<VillageOption>> villages;
  final bool enabled;
  final bool wideLayout;
  final void Function(String, BatchFieldMutationOperation) onOperationChanged;
  final void Function(String, Object?) onValueChanged;
  final ValueChanged<String> onRemove;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final definition = BatchPersonFieldCatalog.find(mutation.fieldKey);
    final identity = _PersonMutationIdentity(definition: definition);
    final operation = _PersonMutationOperationField(
      mutation: mutation,
      definition: definition,
      enabled: enabled,
      onChanged: onOperationChanged,
    );
    final value = mutation.operation == BatchFieldMutationOperation.clear
        ? Container(
            constraints: const BoxConstraints(minHeight: 48),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
            alignment: Alignment.centerLeft,
            decoration: BoxDecoration(
              color: theme.colorScheme.surfaceContainerLowest,
              border: Border.all(color: theme.colorScheme.outlineVariant),
              borderRadius: BorderRadius.circular(4),
            ),
            child: Text(
              '执行后变为未填写',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          )
        : _PersonMutationValueField(
            mutation: mutation,
            definition: definition,
            villages: villages,
            enabled: enabled,
            onChanged: (value) => onValueChanged(mutation.id, value),
          );
    final removeButton = IconButton(
      tooltip: '移除${definition.label}',
      onPressed: enabled ? () => onRemove(mutation.id) : null,
      icon: const Icon(Icons.delete_outline_rounded),
    );
    return _BatchSettingRowLayout(
      wideLayout: wideLayout,
      identity: identity,
      operation: operation,
      value: value,
      trailing: removeButton,
    );
  }
}

class _PersonMutationIdentity extends StatelessWidget {
  const _PersonMutationIdentity({required this.definition});

  final BatchPersonFieldDefinition definition;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          definition.label,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: theme.textTheme.bodyMedium?.copyWith(
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          definition.isHighRisk
              ? '${definition.groupLabel} · 高风险'
              : definition.groupLabel,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: theme.textTheme.bodySmall?.copyWith(
            color: definition.isHighRisk
                ? theme.colorScheme.error
                : theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}

class _PersonMutationOperationField extends StatelessWidget {
  const _PersonMutationOperationField({
    required this.mutation,
    required this.definition,
    required this.enabled,
    required this.onChanged,
  });

  final _PersonMutationDraft mutation;
  final BatchPersonFieldDefinition definition;
  final bool enabled;
  final void Function(String, BatchFieldMutationOperation) onChanged;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: '${definition.label}处理方式',
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 48),
        child: DropdownButtonFormField<BatchFieldMutationOperation>(
          key: ValueKey(
            'person-operation-${mutation.id}-${mutation.operation.name}',
          ),
          initialValue: mutation.operation,
          isExpanded: true,
          itemHeight: null,
          decoration: const InputDecoration(border: OutlineInputBorder()),
          items: [
            const DropdownMenuItem(
              value: BatchFieldMutationOperation.set,
              child: Text('设置为'),
            ),
            if (definition.canClear)
              const DropdownMenuItem(
                value: BatchFieldMutationOperation.clear,
                child: Text('清空'),
              ),
          ],
          onChanged: enabled
              ? (value) {
                  if (value != null) onChanged(mutation.id, value);
                }
              : null,
        ),
      ),
    );
  }
}

class _PersonMutationValueField extends StatelessWidget {
  const _PersonMutationValueField({
    required this.mutation,
    required this.definition,
    required this.villages,
    required this.enabled,
    required this.onChanged,
  });

  final _PersonMutationDraft mutation;
  final BatchPersonFieldDefinition definition;
  final AsyncValue<List<VillageOption>> villages;
  final bool enabled;
  final ValueChanged<Object?> onChanged;

  @override
  Widget build(BuildContext context) {
    final valueType = definition.valueType;
    if (valueType == BatchPersonFieldValueType.option) {
      return _valueDropdown(
        items: definition.options,
        value: mutation.value as String?,
      );
    }
    if (valueType == BatchPersonFieldValueType.boolean) {
      return _valueDropdown(
        items: const [
          PersonOption(code: 'true', label: '是'),
          PersonOption(code: 'false', label: '否'),
        ],
        value: mutation.value == true
            ? 'true'
            : mutation.value == false
            ? 'false'
            : null,
        convert: (value) => value == 'true',
      );
    }
    if (valueType == BatchPersonFieldValueType.village) {
      return villages.when(
        data: (items) => _valueDropdown(
          items: [
            for (final item in items)
              PersonOption(code: item.id, label: item.name),
          ],
          value: mutation.value as String?,
        ),
        loading: () => _pendingValueField('行政村正在加载'),
        error: (error, stackTrace) => _pendingValueField('行政村加载失败'),
      );
    }
    if (valueType == BatchPersonFieldValueType.date) {
      final today = PersonAgeRules.dateOnly(DateTime.now());
      return _BatchDatePickerField(
        semanticLabel: '${definition.label}目标值',
        value: mutation.value as String?,
        enabled: enabled,
        firstDate: PersonAgeRules.subtractYears(today, PersonAgeRules.maxAge),
        lastDate: today,
        helpText: '选择${definition.label}',
        onChanged: onChanged,
      );
    }
    return Semantics(
      label: '${definition.label}目标值',
      textField: true,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 48),
        child: TextFormField(
          key: ValueKey(
            'person-value-${mutation.id}-${mutation.operation.name}',
          ),
          initialValue: mutation.value?.toString() ?? '',
          enabled: enabled,
          decoration: const InputDecoration(
            hintText: '输入目标值',
            border: OutlineInputBorder(),
          ),
          onChanged: onChanged,
        ),
      ),
    );
  }

  Widget _valueDropdown({
    required List<PersonOption> items,
    required String? value,
    Object? Function(String value)? convert,
  }) {
    final validValue = items.any((item) => item.code == value) ? value : null;
    return Semantics(
      label: '${definition.label}目标值',
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 48),
        child: DropdownButtonFormField<String>(
          key: ValueKey('person-value-${mutation.id}-${validValue ?? 'none'}'),
          initialValue: validValue,
          isExpanded: true,
          itemHeight: null,
          hint: const Text('请选择目标值'),
          decoration: const InputDecoration(border: OutlineInputBorder()),
          items: [
            const DropdownMenuItem(value: '', child: Text('请选择目标值')),
            for (final item in items)
              DropdownMenuItem(
                value: item.code,
                child: Text(
                  item.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
          ],
          onChanged: enabled
              ? (next) {
                  if (next == null || next.isEmpty) {
                    onChanged(null);
                  } else {
                    onChanged(convert?.call(next) ?? next);
                  }
                }
              : null,
        ),
      ),
    );
  }

  Widget _pendingValueField(String message) {
    return Semantics(
      label: '${definition.label}目标值，$message',
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 48),
        child: InputDecorator(
          decoration: const InputDecoration(
            enabled: false,
            border: OutlineInputBorder(),
          ),
          child: Text(message, maxLines: 1, overflow: TextOverflow.ellipsis),
        ),
      ),
    );
  }
}

class _MedicalBatchFields extends StatelessWidget {
  const _MedicalBatchFields({
    required this.year,
    required this.selectedFieldKeys,
    required this.fieldOperations,
    required this.targetStatus,
    required this.paidAtController,
    required this.amountController,
    required this.placeController,
    required this.exemptReasonController,
    required this.onStatusChanged,
    required this.onOperationChanged,
    required this.onRemoveField,
    required this.onDraftChanged,
    required this.onClear,
  });

  final int? year;
  final Set<String> selectedFieldKeys;
  final Map<String, BatchFieldMutationOperation> fieldOperations;
  final String? targetStatus;
  final TextEditingController paidAtController;
  final TextEditingController amountController;
  final TextEditingController placeController;
  final TextEditingController exemptReasonController;
  final ValueChanged<String?> onStatusChanged;
  final void Function(String, BatchFieldMutationOperation) onOperationChanged;
  final ValueChanged<String> onRemoveField;
  final VoidCallback onDraftChanged;
  final VoidCallback? onClear;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final useWideLayout = _useWideBatchSettingsLayout(context, constraints);
        return _BatchSettingsEditor(
          summary: '已配置 ${selectedFieldKeys.length} 项',
          wideLayout: useWideLayout,
          hasTrailingAction: true,
          body: selectedFieldKeys.isEmpty
              ? const _BatchSettingsEmptyState()
              : _BatchSettingRows(
                  rows: [
                    for (final field in _medicalBatchFieldDefinitions)
                      if (selectedFieldKeys.contains(field.key))
                        _AnnualMutationRow(
                          definition: field,
                          dateYear: year,
                          operation:
                              fieldOperations[field.key] ??
                              BatchFieldMutationOperation.set,
                          statusValue: targetStatus,
                          statusOptions: AnnualRecordOptions.medicalStatuses,
                          textController: switch (field.key) {
                            'paid_at' => paidAtController,
                            'amount' => amountController,
                            'payment_place' => placeController,
                            'exempt_reason' => exemptReasonController,
                            _ => null,
                          },
                          wideLayout: useWideLayout,
                          onStatusChanged: onStatusChanged,
                          onOperationChanged: onOperationChanged,
                          onRemove: onRemoveField,
                          onDraftChanged: onDraftChanged,
                        ),
                  ],
                ),
          footer: const _BatchMutationPlanNote(),
          onClear: onClear,
        );
      },
    );
  }
}

class _SocialBatchFields extends StatelessWidget {
  const _SocialBatchFields({
    required this.selectedFieldKeys,
    required this.fieldOperations,
    required this.targetStatus,
    required this.placeController,
    required this.sourceController,
    required this.remarkController,
    required this.onStatusChanged,
    required this.onOperationChanged,
    required this.onRemoveField,
    required this.onDraftChanged,
    required this.onClear,
  });

  final Set<String> selectedFieldKeys;
  final Map<String, BatchFieldMutationOperation> fieldOperations;
  final String? targetStatus;
  final TextEditingController placeController;
  final TextEditingController sourceController;
  final TextEditingController remarkController;
  final ValueChanged<String?> onStatusChanged;
  final void Function(String, BatchFieldMutationOperation) onOperationChanged;
  final ValueChanged<String> onRemoveField;
  final VoidCallback onDraftChanged;
  final VoidCallback? onClear;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final useWideLayout = _useWideBatchSettingsLayout(context, constraints);
        return _BatchSettingsEditor(
          summary: '已配置 ${selectedFieldKeys.length} 项',
          wideLayout: useWideLayout,
          hasTrailingAction: true,
          body: selectedFieldKeys.isEmpty
              ? const _BatchSettingsEmptyState()
              : _BatchSettingRows(
                  rows: [
                    for (final field in _socialBatchFieldDefinitions)
                      if (selectedFieldKeys.contains(field.key))
                        _AnnualMutationRow(
                          definition: field,
                          operation:
                              fieldOperations[field.key] ??
                              BatchFieldMutationOperation.set,
                          statusValue: targetStatus,
                          statusOptions: AnnualRecordOptions.socialStatuses,
                          textController: switch (field.key) {
                            'payment_place' => placeController,
                            'payment_source' => sourceController,
                            'remark' => remarkController,
                            _ => null,
                          },
                          wideLayout: useWideLayout,
                          onStatusChanged: onStatusChanged,
                          onOperationChanged: onOperationChanged,
                          onRemove: onRemoveField,
                          onDraftChanged: onDraftChanged,
                        ),
                  ],
                ),
          footer: const _BatchMutationPlanNote(),
          onClear: onClear,
        );
      },
    );
  }
}

class _AnnualMutationRow extends StatelessWidget {
  const _AnnualMutationRow({
    required this.definition,
    required this.operation,
    required this.statusValue,
    required this.statusOptions,
    required this.textController,
    required this.wideLayout,
    required this.onStatusChanged,
    required this.onOperationChanged,
    required this.onRemove,
    required this.onDraftChanged,
    this.dateYear,
  });

  final _AnnualBatchFieldDefinition definition;
  final int? dateYear;
  final BatchFieldMutationOperation operation;
  final String? statusValue;
  final List<String> statusOptions;
  final TextEditingController? textController;
  final bool wideLayout;
  final ValueChanged<String?> onStatusChanged;
  final void Function(String, BatchFieldMutationOperation) onOperationChanged;
  final ValueChanged<String> onRemove;
  final VoidCallback onDraftChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isClear = operation == BatchFieldMutationOperation.clear;
    final value = isClear
        ? Container(
            constraints: const BoxConstraints(minHeight: 48),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
            alignment: Alignment.centerLeft,
            decoration: BoxDecoration(
              color: theme.colorScheme.surfaceContainerLowest,
              border: Border.all(color: theme.colorScheme.outlineVariant),
              borderRadius: BorderRadius.circular(4),
            ),
            child: Text(
              '执行后变为未填写',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          )
        : definition.valueType == _AnnualBatchFieldValueType.status
        ? _BatchAnnualDropdownField(
            keyValue: 'batch-annual-${definition.key}-${statusValue ?? 'none'}',
            semanticLabel: '${definition.label}目标值',
            value: statusValue,
            options: statusOptions,
            optionLabel: AnnualRecordOptions.statusLabel,
            onChanged: onStatusChanged,
          )
        : definition.valueType == _AnnualBatchFieldValueType.date
        ? _BatchDatePickerField(
            semanticLabel: '${definition.label}目标值',
            value: textController!.text.trim(),
            enabled: dateYear != null,
            firstDate: DateTime(dateYear ?? DateTime.now().year),
            lastDate: DateTime(dateYear ?? DateTime.now().year, 12, 31),
            helpText: dateYear == null
                ? '请先选择年度'
                : '选择 $dateYear 年${definition.label}',
            disabledHint: dateYear == null ? '请先选择年度' : null,
            onChanged: (value) {
              textController!.text = value;
              onDraftChanged();
            },
          )
        : _BatchAnnualTextField(
            semanticLabel: '${definition.label}目标值',
            controller: textController!,
            hintText: definition.hintText,
            keyboardType:
                definition.valueType == _AnnualBatchFieldValueType.amount
                ? const TextInputType.numberWithOptions(decimal: true)
                : null,
            onChanged: onDraftChanged,
          );
    return _BatchSettingRowLayout(
      wideLayout: wideLayout,
      identity: _BatchAnnualFieldIdentity(
        label: definition.label,
        detail: definition.canClear ? definition.groupLabel : '不可清空',
        requiredField: !definition.canClear,
      ),
      operation: _AnnualMutationOperationField(
        definition: definition,
        operation: operation,
        onChanged: onOperationChanged,
      ),
      value: value,
      trailing: IconButton(
        tooltip: '移除${definition.label}',
        onPressed: () => onRemove(definition.key),
        icon: const Icon(Icons.delete_outline_rounded),
      ),
    );
  }
}

class _AnnualMutationOperationField extends StatelessWidget {
  const _AnnualMutationOperationField({
    required this.definition,
    required this.operation,
    required this.onChanged,
  });

  final _AnnualBatchFieldDefinition definition;
  final BatchFieldMutationOperation operation;
  final void Function(String, BatchFieldMutationOperation) onChanged;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: '${definition.label}处理方式',
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 48),
        child: DropdownButtonFormField<BatchFieldMutationOperation>(
          key: ValueKey('annual-operation-${definition.key}-${operation.name}'),
          initialValue: operation,
          isExpanded: true,
          itemHeight: null,
          decoration: const InputDecoration(border: OutlineInputBorder()),
          items: [
            const DropdownMenuItem(
              value: BatchFieldMutationOperation.set,
              child: Text('设置为'),
            ),
            if (definition.canClear)
              const DropdownMenuItem(
                value: BatchFieldMutationOperation.clear,
                child: Text('清空'),
              ),
          ],
          onChanged: (value) {
            if (value != null) onChanged(definition.key, value);
          },
        ),
      ),
    );
  }
}

class _BatchSecurityTypeField extends StatelessWidget {
  const _BatchSecurityTypeField({
    required this.securityType,
    required this.enabled,
    required this.onChanged,
  });

  final String? securityType;
  final bool enabled;
  final ValueChanged<String?> onChanged;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: '社保记录险种',
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 48),
        child: DropdownButtonFormField<String>(
          key: ValueKey('batch-target-security-${securityType ?? 'none'}'),
          initialValue: securityType ?? '',
          isExpanded: true,
          itemHeight: null,
          decoration: const InputDecoration(
            border: OutlineInputBorder(),
            prefixIcon: Icon(Icons.account_balance_wallet_outlined),
          ),
          items: [
            const DropdownMenuItem(value: '', child: Text('选择社保险种')),
            for (final item in {
              ...AnnualRecordOptions.securityTypes,
              ?securityType,
            })
              DropdownMenuItem(
                value: item,
                child: Text(item, maxLines: 1, overflow: TextOverflow.ellipsis),
              ),
          ],
          onChanged: enabled
              ? (value) =>
                    onChanged(value == null || value.isEmpty ? null : value)
              : null,
        ),
      ),
    );
  }
}

class _BatchAnnualFieldIdentity extends StatelessWidget {
  const _BatchAnnualFieldIdentity({
    required this.label,
    required this.detail,
    this.requiredField = false,
  });

  final String label;
  final String detail;
  final bool requiredField;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: theme.textTheme.bodyMedium?.copyWith(
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          detail,
          style: theme.textTheme.bodySmall?.copyWith(
            color: requiredField
                ? theme.colorScheme.primary
                : theme.colorScheme.onSurfaceVariant,
            fontWeight: requiredField ? FontWeight.w600 : null,
          ),
        ),
      ],
    );
  }
}

class _BatchAnnualDropdownField extends StatelessWidget {
  const _BatchAnnualDropdownField({
    required this.keyValue,
    required this.semanticLabel,
    required this.value,
    required this.options,
    required this.optionLabel,
    required this.onChanged,
  });

  final String keyValue;
  final String semanticLabel;
  final String? value;
  final List<String> options;
  final String Function(String) optionLabel;
  final ValueChanged<String?> onChanged;

  @override
  Widget build(BuildContext context) {
    final validValue = options.contains(value) ? value : null;
    return Semantics(
      label: semanticLabel,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 48),
        child: DropdownButtonFormField<String>(
          key: ValueKey(keyValue),
          initialValue: validValue ?? '',
          isExpanded: true,
          itemHeight: null,
          decoration: const InputDecoration(border: OutlineInputBorder()),
          items: [
            const DropdownMenuItem(value: '', child: Text('未选择')),
            for (final option in options)
              DropdownMenuItem(
                value: option,
                child: Text(
                  optionLabel(option),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
          ],
          onChanged: (next) =>
              onChanged(next == null || next.isEmpty ? null : next),
        ),
      ),
    );
  }
}

class _BatchAnnualTextField extends StatelessWidget {
  const _BatchAnnualTextField({
    required this.semanticLabel,
    required this.controller,
    required this.hintText,
    required this.onChanged,
    this.keyboardType,
  });

  final String semanticLabel;
  final TextEditingController controller;
  final String hintText;
  final VoidCallback onChanged;
  final TextInputType? keyboardType;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: semanticLabel,
      textField: true,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 48),
        child: TextField(
          controller: controller,
          keyboardType: keyboardType,
          onChanged: (_) => onChanged(),
          decoration: InputDecoration(
            hintText: hintText,
            border: const OutlineInputBorder(),
          ),
        ),
      ),
    );
  }
}

class _BatchDatePickerField extends StatefulWidget {
  const _BatchDatePickerField({
    required this.semanticLabel,
    required this.value,
    required this.enabled,
    required this.firstDate,
    required this.lastDate,
    required this.helpText,
    required this.onChanged,
    this.disabledHint,
  });

  final String semanticLabel;
  final String? value;
  final bool enabled;
  final DateTime firstDate;
  final DateTime lastDate;
  final String helpText;
  final ValueChanged<String> onChanged;
  final String? disabledHint;

  @override
  State<_BatchDatePickerField> createState() => _BatchDatePickerFieldState();
}

class _BatchDatePickerFieldState extends State<_BatchDatePickerField> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.value?.trim() ?? '');
  }

  @override
  void didUpdateWidget(covariant _BatchDatePickerField oldWidget) {
    super.didUpdateWidget(oldWidget);
    final value = widget.value?.trim() ?? '';
    if (_controller.text != value) _controller.text = value;
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    if (!widget.enabled) return;
    final firstDate = PersonAgeRules.dateOnly(widget.firstDate);
    final lastDate = PersonAgeRules.dateOnly(widget.lastDate);
    final current = PersonAgeRules.parseIsoDate(_controller.text);
    final today = PersonAgeRules.dateOnly(DateTime.now());
    final fallback = today.isBefore(firstDate)
        ? firstDate
        : today.isAfter(lastDate)
        ? lastDate
        : today;
    final initialDate =
        current != null &&
            !current.isBefore(firstDate) &&
            !current.isAfter(lastDate)
        ? current
        : fallback;
    final selected = await showDatePicker(
      context: context,
      initialDate: initialDate,
      firstDate: firstDate,
      lastDate: lastDate,
      helpText: widget.helpText,
      cancelText: '取消',
      confirmText: '确定',
    );
    if (selected == null || !mounted) return;
    final value = PersonAgeRules.isoDate(selected);
    _controller.text = value;
    widget.onChanged(value);
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: widget.semanticLabel,
      textField: true,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 48),
        child: TextField(
          controller: _controller,
          enabled: widget.enabled,
          readOnly: true,
          enableInteractiveSelection: false,
          onTap: widget.enabled ? _pickDate : null,
          decoration: InputDecoration(
            hintText: widget.enabled ? '选择日期' : widget.disabledHint ?? '选择日期',
            border: const OutlineInputBorder(),
            prefixIcon: const Icon(Icons.calendar_today_outlined),
          ),
        ),
      ),
    );
  }
}

class _BatchMutationPlanNote extends StatelessWidget {
  const _BatchMutationPlanNote();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(
          Icons.info_outline_rounded,
          size: 17,
          color: theme.colorScheme.onSurfaceVariant,
        ),
        const SizedBox(width: 7),
        Expanded(
          child: Text(
            '未添加的字段不会修改；需要移除原值时，请明确选择“清空”。',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ),
      ],
    );
  }
}

class _BatchConfirmationDialog extends StatefulWidget {
  const _BatchConfirmationDialog({required this.snapshot});

  final _BatchExecutionSnapshot snapshot;

  @override
  State<_BatchConfirmationDialog> createState() =>
      _BatchConfirmationDialogState();
}

class _BatchConfirmationDialogState extends State<_BatchConfirmationDialog> {
  bool _highRiskAcknowledged = false;
  bool _isClosing = false;

  Future<void> _close(bool confirmed) async {
    if (_isClosing) return;
    _isClosing = true;
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted) return;
    Navigator.of(context).pop(confirmed);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final snapshot = widget.snapshot;
    final action = snapshot.action;
    final personPreview = snapshot.personPreview;
    final annualPreview = snapshot.annualPreview;
    final requiresHighRiskAcknowledgement =
        action == _BatchAction.updatePerson &&
        (personPreview?.hasHighRiskChanges ?? false);
    final previewCanExecute = switch (action) {
      _BatchAction.updatePerson => personPreview?.canExecute ?? false,
      _BatchAction.updateMedical ||
      _BatchAction.updateSocial => annualPreview?.canExecute ?? false,
      _BatchAction.exportCsv => snapshot.targetPreview.matchedCount > 0,
    };
    final canConfirm =
        previewCanExecute &&
        (!requiresHighRiskAcknowledgement || _highRiskAcknowledged);
    final isExport = action == _BatchAction.exportCsv;
    final criteriaLabels = snapshot.criteriaLabels;

    return AlertDialog(
      icon: Icon(_batchActionIcon(action), color: colors.primary),
      title: Text(isExport ? '确认导出名单' : '确认执行${_batchActionLabel(action)}修改'),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 660),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _ReviewMetricRow(items: _metrics(context)),
              const SizedBox(height: 16),
              _BatchInlineMessage(
                icon: isExport
                    ? Icons.info_outline_rounded
                    : Icons.verified_user_outlined,
                text: isExport
                    ? '导出时将按当前条件重新读取全部 ${snapshot.targetPreview.matchedCount} 名人员。'
                    : '执行范围是全部 ${snapshot.targetPreview.matchedCount} 名命中人员，不受当前列表页码影响；执行前会再次校验数据指纹并自动备份。',
                color: colors.primary,
              ),
              if (snapshot.reviewDetails.isNotEmpty) ...[
                const SizedBox(height: 18),
                Text('本次设置', style: theme.textTheme.titleSmall),
                const SizedBox(height: 10),
                _ReviewDetailWrap(items: snapshot.reviewDetails),
              ],
              if (requiresHighRiskAcknowledgement) ...[
                const SizedBox(height: 16),
                Container(
                  decoration: BoxDecoration(
                    color: colors.errorContainer.withValues(alpha: 0.22),
                    border: Border(
                      left: BorderSide(color: colors.error, width: 3),
                    ),
                  ),
                  child: CheckboxListTile(
                    value: _highRiskAcknowledged,
                    onChanged: (value) =>
                        setState(() => _highRiskAcknowledged = value ?? false),
                    controlAffinity: ListTileControlAffinity.leading,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 10),
                    title: const Text('已在命中人员列表核对高风险字段'),
                    subtitle: const Text('本次方案包含身份、归属或人口状态等高风险字段。'),
                  ),
                ),
              ],
              if (criteriaLabels.isNotEmpty) ...[
                const SizedBox(height: 10),
                Theme(
                  data: theme.copyWith(dividerColor: Colors.transparent),
                  child: ExpansionTile(
                    tilePadding: EdgeInsets.zero,
                    childrenPadding: const EdgeInsets.only(bottom: 4),
                    leading: const Icon(Icons.filter_alt_outlined, size: 20),
                    title: const Text('目标条件'),
                    subtitle: Text('${criteriaLabels.length} 项明确条件'),
                    children: [
                      _BatchCriteriaDefinitionList(labels: criteriaLabels),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: () => _close(false), child: const Text('取消')),
        FilledButton.icon(
          onPressed: canConfirm ? () => _close(true) : null,
          icon: Icon(
            isExport ? Icons.save_alt_rounded : Icons.play_arrow_rounded,
          ),
          label: Text(isExport ? '选择位置并导出' : '执行并自动备份'),
        ),
      ],
    );
  }

  List<_ReviewMetricData> _metrics(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final snapshot = widget.snapshot;
    final personPreview = snapshot.personPreview;
    if (personPreview != null) {
      return [
        _ReviewMetricData(
          label: '命中人员',
          value: '${personPreview.matchedCount}',
        ),
        _ReviewMetricData(
          label: '实际修改',
          value: '${personPreview.changedCount}',
        ),
        _ReviewMetricData(
          label: '保持不变',
          value: '${personPreview.unchangedCount}',
        ),
        _ReviewMetricData(
          label: '校验失败',
          value: '${personPreview.invalidCount}',
          valueColor: personPreview.invalidCount > 0 ? colors.error : null,
        ),
      ];
    }
    final annualPreview = snapshot.annualPreview;
    if (annualPreview != null) {
      return [
        _ReviewMetricData(
          label: '命中人员',
          value: '${annualPreview.matchedCount}',
        ),
        _ReviewMetricData(
          label: '新增记录',
          value: '${annualPreview.createdCount}',
        ),
        _ReviewMetricData(
          label: '更新记录',
          value: '${annualPreview.updatedCount}',
        ),
        _ReviewMetricData(
          label: '保持不变',
          value: '${annualPreview.unchangedCount}',
        ),
      ];
    }
    return [
      _ReviewMetricData(
        label: '导出人员',
        value: '${snapshot.targetPreview.matchedCount}',
      ),
      _ReviewMetricData(
        label: '异常标记',
        value: '${snapshot.targetPreview.issueCount}',
      ),
    ];
  }
}

class _VillageDropdown extends StatelessWidget {
  const _VillageDropdown({
    required this.width,
    required this.villages,
    required this.villageId,
    required this.onVillageChanged,
  });

  final double width;
  final AsyncValue<List<VillageOption>> villages;
  final String? villageId;
  final ValueChanged<String?> onVillageChanged;

  @override
  Widget build(BuildContext context) {
    return _LabeledControl(
      width: width,
      label: '所属村',
      child: villages.when(
        data: (items) {
          final effectiveVillageId = villageId == _batchAllFilterValue
              ? _batchAllFilterValue
              : items.any((item) => item.id == villageId)
              ? villageId
              : null;
          return ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: DropdownButtonFormField<String>(
              key: ValueKey('batch-village-${effectiveVillageId ?? 'none'}'),
              initialValue: effectiveVillageId ?? '',
              isExpanded: true,
              itemHeight: null,
              decoration: const InputDecoration(border: OutlineInputBorder()),
              items: [
                const DropdownMenuItem(value: '', child: Text('未选择')),
                const DropdownMenuItem(
                  value: _batchAllFilterValue,
                  child: Text('全部'),
                ),
                for (final village in items)
                  DropdownMenuItem(
                    value: village.id,
                    child: Text(village.name),
                  ),
              ],
              onChanged: (value) => onVillageChanged(
                value == null || value.isEmpty ? null : value,
              ),
            ),
          );
        },
        loading: () => ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: TextField(
            enabled: false,
            decoration: InputDecoration(
              hintText: '正在加载',
              border: OutlineInputBorder(),
            ),
          ),
        ),
        error: (error, stackTrace) => ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: TextField(
            enabled: false,
            decoration: InputDecoration(
              hintText: '加载失败',
              border: OutlineInputBorder(),
            ),
          ),
        ),
      ),
    );
  }
}

class _DropdownField<T> extends StatelessWidget {
  const _DropdownField({
    required this.width,
    required this.keyValue,
    required this.label,
    required this.value,
    required this.items,
    this.disabledHint,
    this.onChanged,
  });

  final double width;
  final String keyValue;
  final String label;
  final T? value;
  final List<DropdownMenuItem<T>> items;
  final String? disabledHint;
  final ValueChanged<T?>? onChanged;

  @override
  Widget build(BuildContext context) {
    return _LabeledControl(
      width: width,
      label: label,
      enabled: onChanged != null,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 48),
        child: DropdownButtonFormField<T>(
          key: ValueKey(keyValue),
          initialValue: value,
          isExpanded: true,
          itemHeight: null,
          decoration: const InputDecoration(border: OutlineInputBorder()),
          items: items,
          disabledHint: disabledHint == null ? null : Text(disabledHint!),
          onChanged: onChanged,
        ),
      ),
    );
  }
}

class _LabeledControl extends StatelessWidget {
  const _LabeledControl({
    required this.width,
    required this.label,
    required this.child,
    this.enabled = true,
    this.headerMinHeight,
  });

  final double width;
  final String label;
  final Widget child;
  final bool enabled;
  final double? headerMinHeight;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SizedBox(
      width: width,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(left: 2, bottom: 6),
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: headerMinHeight ?? 0),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: enabled
                        ? theme.colorScheme.onSurfaceVariant
                        : theme.disabledColor,
                  ),
                ),
              ),
            ),
          ),
          child,
        ],
      ),
    );
  }
}

class _BatchQuickClearButton extends StatelessWidget {
  const _BatchQuickClearButton({
    required this.tooltip,
    required this.onPressed,
  });

  final String tooltip;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Tooltip(
      message: tooltip,
      child: TextButton.icon(
        onPressed: onPressed,
        style: TextButton.styleFrom(
          minimumSize: const Size(0, 28),
          padding: const EdgeInsets.symmetric(horizontal: 6),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          visualDensity: VisualDensity.compact,
          foregroundColor: theme.colorScheme.onSurfaceVariant,
          textStyle: theme.textTheme.labelSmall,
        ),
        icon: const Icon(Icons.clear_all_rounded, size: 16),
        label: const Text('清除'),
      ),
    );
  }
}

class _PersonMutationDraft {
  _PersonMutationDraft({
    required this.id,
    required this.fieldKey,
    required this.operation,
    required this.value,
  });

  final String id;
  final String fieldKey;
  BatchFieldMutationOperation operation;
  Object? value;
}

List<String> _batchCriteriaLabels(
  AdvancedQueryCriteria criteria, {
  bool villageAll = false,
  Map<String, String> villageNames = const <String, String>{},
  Map<String, String> tagNames = const <String, String>{},
  bool includeSelectionValues = false,
}) {
  final labels = <String>[
    if (_hasText(criteria.keyword))
      '关键词：${_safeBatchKeyword(criteria.keyword!.trim())}',
    if (criteria.villageIds.isNotEmpty)
      includeSelectionValues
          ? '所属村：${villageAll ? '全部（${_batchNamedValues(criteria.villageIds, villageNames).join('、')}）' : _batchNamedValues(criteria.villageIds, villageNames).join('、')}'
          : villageAll
          ? '所属村：全部（${criteria.villageIds.length} 个）'
          : '所属村：${criteria.villageIds.length} 个',
    if (criteria.genders.isNotEmpty)
      _batchOptionSetLabel(
        '性别',
        criteria.genders,
        PersonOptions.genders,
        includeValues: includeSelectionValues,
      ),
    if (criteria.minimumAge != null || criteria.maximumAge != null)
      _batchAgeRangeLabel(criteria.minimumAge, criteria.maximumAge),
    if (criteria.populationStatuses.isNotEmpty)
      _batchOptionSetLabel(
        '人口状态',
        criteria.populationStatuses,
        PersonOptions.populationStatuses,
        includeValues: includeSelectionValues,
      ),
    if (criteria.residenceStatuses.isNotEmpty)
      _batchOptionSetLabel(
        '居住状态',
        criteria.residenceStatuses,
        PersonOptions.residenceStatuses,
        includeValues: includeSelectionValues,
      ),
    if (criteria.educationLevels.isNotEmpty)
      _batchOptionSetLabel(
        '学历',
        criteria.educationLevels,
        PersonOptions.educationLevels,
        includeValues: includeSelectionValues,
      ),
    if (criteria.schoolStatuses.isNotEmpty)
      _batchOptionSetLabel(
        '在校',
        criteria.schoolStatuses,
        PersonOptions.schoolStatuses,
        includeValues: includeSelectionValues,
      ),
    if (criteria.maritalStatuses.isNotEmpty)
      _batchOptionSetLabel(
        '婚姻',
        criteria.maritalStatuses,
        PersonOptions.maritalStatuses,
        includeValues: includeSelectionValues,
      ),
    if (criteria.workAbilityStatuses.isNotEmpty)
      _batchOptionSetLabel(
        '劳动能力',
        criteria.workAbilityStatuses,
        PersonOptions.workAbilityStatuses,
        includeValues: includeSelectionValues,
      ),
    if (criteria.employmentStatuses.isNotEmpty)
      _batchOptionSetLabel(
        '就业',
        criteria.employmentStatuses,
        PersonOptions.employmentStatuses,
        includeValues: includeSelectionValues,
      ),
    if (criteria.civilAssistanceTypes.isNotEmpty)
      _batchOptionSetLabel(
        '民政救助',
        criteria.civilAssistanceTypes,
        PersonOptions.civilAssistanceTypes,
        includeValues: includeSelectionValues,
      ),
    if (criteria.disabilityTypes.isNotEmpty)
      _batchOptionSetLabel(
        '残疾类型',
        criteria.disabilityTypes,
        PersonOptions.disabilityTypes,
        includeValues: includeSelectionValues,
      ),
    if (criteria.disabilityLevels.isNotEmpty)
      _batchOptionSetLabel(
        '残疾等级',
        criteria.disabilityLevels,
        PersonOptions.disabilityLevels,
        includeValues: includeSelectionValues,
      ),
    if (criteria.specificIdentities.isNotEmpty)
      _batchOptionSetLabel(
        '特定身份',
        criteria.specificIdentities,
        PersonOptions.specificIdentities,
        includeValues: includeSelectionValues,
      ),
    if (criteria.specialGroupCodes.isNotEmpty)
      includeSelectionValues
          ? '专项群体：任意满足 ${_batchCodeLabels(criteria.specialGroupCodes, QuerySpecialGroupOptions.label).join('、')}'
          : '专项群体：任意 ${criteria.specialGroupCodes.length} 项',
    if (criteria.householdFilter == HouseholdFilter.inHousehold) '已入户',
    if (criteria.householdFilter == HouseholdFilter.notInHousehold) '未入户',
    if (criteria.householdFilter == HouseholdFilter.all)
      includeSelectionValues ? '入户状态：全部（已入户、未入户）' : '入户状态：全部 2 项',
    if (criteria.householdHeadFilter == HouseholdHeadFilter.head) '户主',
    if (criteria.householdHeadFilter == HouseholdHeadFilter.member) '非户主成员',
    if (criteria.householdHeadFilter == HouseholdHeadFilter.all)
      includeSelectionValues ? '户主身份：全部（户主、非户主成员）' : '户主身份：全部 2 项',
    if (criteria.medicalStatuses.isNotEmpty)
      '${criteria.year} 医保：${_batchStatusSetLabel(criteria.medicalStatuses, AnnualRecordOptions.medicalStatuses, includeValues: includeSelectionValues)}',
    if (criteria.socialStatuses.isNotEmpty)
      '${criteria.year} ${criteria.securityType}：${_batchStatusSetLabel(criteria.socialStatuses, AnnualRecordOptions.socialStatuses, includeValues: includeSelectionValues)}',
    if (criteria.tagIds.isNotEmpty)
      includeSelectionValues
          ? '标签：${_batchMatchModeLabel(criteria.tagMatchMode)} ${_batchNamedValues(criteria.tagIds, tagNames).join('、')}'
          : '标签：${_batchMatchModeLabel(criteria.tagMatchMode)} ${criteria.tagIds.length} 项',
    if (criteria.issueCodes.isNotEmpty)
      '异常：${_batchMatchModeLabel(criteria.issueMatchMode)} ${includeSelectionValues ? _batchCodeLabels(criteria.issueCodes, QueryIssueOptions.label).join('、') : '${criteria.issueCodes.length} 项'}'
          '${criteria.issueCodes.contains(QueryIssueOptions.deceasedWithActiveInsurance) ? '（${criteria.year} 年 · ${criteria.securityType}）' : ''}',
  ];
  return labels;
}

String _batchAgeRangeLabel(int? minimum, int? maximum) {
  if (minimum != null && maximum != null) {
    if (minimum == maximum) return '年龄：$minimum 周岁';
    return '年龄：$minimum 至 $maximum 周岁';
  }
  if (minimum != null) return '年龄：$minimum 周岁及以上';
  return '年龄：$maximum 周岁及以下';
}

bool _sameWriteContextIdentity(WriteContext? left, WriteContext? right) {
  if (identical(left, right)) return true;
  if (left == null || right == null) return false;
  return identical(left.database, right.database) &&
      left.replicaId == right.replicaId &&
      left.userId == right.userId &&
      _batchBytesEqual(left.hmacKey, right.hmacKey) &&
      left.allowedVillageIds.length == right.allowedVillageIds.length &&
      left.allowedVillageIds.every(right.allowedVillageIds.contains);
}

bool _batchBytesEqual(List<int> left, List<int> right) {
  if (identical(left, right)) return true;
  if (left.length != right.length) return false;
  for (var index = 0; index < left.length; index++) {
    if (left[index] != right[index]) return false;
  }
  return true;
}

class _BatchGridMetrics {
  const _BatchGridMetrics({required this.maxWidth, required this.columns});

  factory _BatchGridMetrics.from(
    BuildContext context,
    BoxConstraints constraints,
  ) {
    final hasLargeText = MediaQuery.textScalerOf(context).scale(14) > 18;
    final columns = constraints.maxWidth < 720
        ? 1
        : constraints.maxWidth < 1200
        ? hasLargeText
              ? 1
              : 2
        : hasLargeText
        ? 2
        : 6;
    return _BatchGridMetrics(maxWidth: constraints.maxWidth, columns: columns);
  }

  final double maxWidth;
  final int columns;

  double width({int wideSpan = 1, int mediumSpan = 1}) {
    const gap = 12.0;
    final requestedSpan = columns == 6
        ? wideSpan
        : columns == 2
        ? mediumSpan
        : 1;
    final span = requestedSpan < 1
        ? 1
        : requestedSpan > columns
        ? columns
        : requestedSpan;
    final unitWidth = (maxWidth - gap * (columns - 1)) / columns;
    return unitWidth * span + gap * (span - 1);
  }
}

AdvancedQueryCriteria _normalizeBatchCriteria(AdvancedQueryCriteria criteria) {
  return BatchTargetCriteriaPolicy.normalize(criteria);
}

int _batchReviewPageSize(
  AdvancedQueryCriteria? criteria, {
  required int configuredFieldCount,
}) {
  if (criteria == null || !criteria.hasExplicitFilters) return 20;
  final conditionCount = criteria.explicitFilterCount;
  final selectionOverflow =
      (_batchCriteriaSelectionCount(criteria) - conditionCount)
          .clamp(0, 1 << 20)
          .toInt();
  final highContentConditions = <bool>[
    _hasText(criteria.keyword),
    criteria.villageIds.length > 4,
    criteria.civilAssistanceTypes.length > 3,
    criteria.specificIdentities.length > 3,
    criteria.specialGroupCodes.isNotEmpty,
    criteria.tagIds.isNotEmpty,
    criteria.issueCodes.length > 2,
  ].where((selected) => selected).length;
  final reviewComplexity =
      conditionCount +
      configuredFieldCount +
      highContentConditions * 2 +
      ((selectionOverflow + 3) ~/ 4);
  if (reviewComplexity <= 8) return 20;
  if (reviewComplexity <= 16) return 15;
  return 10;
}

int _batchCriteriaSelectionCount(AdvancedQueryCriteria criteria) {
  return <int>[
    if (_hasText(criteria.keyword)) 1,
    criteria.villageIds.length,
    criteria.genders.length,
    if (criteria.minimumAge != null || criteria.maximumAge != null) 1,
    criteria.populationStatuses.length,
    criteria.residenceStatuses.length,
    criteria.educationLevels.length,
    criteria.schoolStatuses.length,
    criteria.maritalStatuses.length,
    criteria.workAbilityStatuses.length,
    criteria.employmentStatuses.length,
    criteria.civilAssistanceTypes.length,
    criteria.disabilityTypes.length,
    criteria.disabilityLevels.length,
    criteria.specificIdentities.length,
    criteria.specialGroupCodes.length,
    if (criteria.householdFilter != HouseholdFilter.any) 1,
    if (criteria.householdHeadFilter != HouseholdHeadFilter.any) 1,
    criteria.medicalStatuses.length,
    criteria.socialStatuses.length,
    criteria.tagIds.length,
    criteria.issueCodes.length,
  ].fold(0, (total, count) => total + count);
}

String _batchCompactCriteriaSummary(List<String> labels) {
  if (labels.isEmpty) return '';
  const visibleCount = 3;
  final visible = labels.take(visibleCount).join(' · ');
  final remaining = labels.length - visibleCount;
  return remaining > 0 ? '$visible · 另 $remaining 项' : visible;
}

Set<String> _batchExpandedFilterSet(
  String? value, {
  required Iterable<String> allValues,
}) {
  if (value == null) return const <String>{};
  if (value == _batchAllFilterValue) {
    return Set<String>.unmodifiable(allValues);
  }
  return Set<String>.unmodifiable(<String>{value});
}

bool _hasText(String? value) => value != null && value.trim().isNotEmpty;

String _safeBatchKeyword(String value) {
  final compact = value.replaceAll(RegExp(r'[\s-]'), '');
  if (!RegExp(r'^\d{14,17}[\dXx]$').hasMatch(compact)) return value;
  return '${compact.substring(0, 4)}********'
      '${compact.substring(compact.length - 4)}';
}

String _batchOptionSetLabel(
  String field,
  Set<String> values,
  List<PersonOption> options, {
  bool includeValues = false,
}) {
  final allValues = {for (final option in options) option.code};
  if (includeValues) {
    final labels = <String>[
      for (final option in options)
        if (values.contains(option.code)) option.label,
      ..._batchUnknownValues(values, allValues),
    ];
    final prefix = _batchSetEquals(values, allValues) ? '全部（' : '';
    final suffix = prefix.isEmpty ? '' : '）';
    return '$field：$prefix${labels.join('、')}$suffix';
  }
  if (_batchSetEquals(values, allValues)) {
    return '$field：全部 ${values.length} 项';
  }
  if (values.length == 1) {
    final value = values.single;
    for (final option in options) {
      if (option.code == value) return '$field：${option.label}';
    }
    return '$field：$value';
  }
  return '$field：${values.length} 项';
}

String _batchStatusSetLabel(
  Set<String> values,
  List<String> statuses, {
  bool includeValues = false,
}) {
  final allValues = <String>{'not_recorded', ...statuses};
  if (includeValues) {
    final orderedCodes = <String>['not_recorded', ...statuses];
    final labels = <String>[
      for (final code in orderedCodes)
        if (values.contains(code)) AnnualRecordOptions.statusLabel(code),
      ..._batchUnknownValues(values, allValues),
    ];
    return _batchSetEquals(values, allValues)
        ? '全部（${labels.join('、')}）'
        : labels.join('、');
  }
  if (_batchSetEquals(values, allValues)) {
    return '全部 ${values.length} 项';
  }
  if (values.length == 1) {
    return AnnualRecordOptions.statusLabel(values.single);
  }
  return '${values.length} 项';
}

List<String> _batchNamedValues(Set<String> values, Map<String, String> names) {
  final labels = [for (final value in values) names[value] ?? value];
  labels.sort();
  return labels;
}

List<String> _batchCodeLabels(
  Set<String> values,
  String Function(String) labelForCode,
) {
  final labels = [for (final value in values) labelForCode(value)];
  labels.sort();
  return labels;
}

List<String> _batchUnknownValues(Set<String> values, Set<String> knownValues) {
  final unknown = values
      .where((value) => !knownValues.contains(value))
      .toList();
  unknown.sort();
  return unknown;
}

bool _batchSetEquals(Set<String> left, Set<String> right) {
  return left.length == right.length && left.every(right.contains);
}

String _batchMatchModeLabel(QueryMatchMode mode) {
  return mode == QueryMatchMode.any ? '任意满足' : '同时满足';
}

List<DropdownMenuItem<String>> _statusFilterItems(List<String> statuses) {
  return [
    const DropdownMenuItem(value: '', child: Text('未选择')),
    const DropdownMenuItem(value: _batchAllFilterValue, child: Text('全部')),
    const DropdownMenuItem(value: 'not_recorded', child: Text('未录入')),
    for (final status in statuses)
      DropdownMenuItem(
        value: status,
        child: Text(AnnualRecordOptions.statusLabel(status)),
      ),
  ];
}

int? _parseYuanToCents(String value) {
  final trimmed = value.trim();
  if (trimmed.isEmpty) return null;
  final match = RegExp(r'^(\d+)(?:\.(\d{1,2}))?$').firstMatch(trimmed);
  if (match == null) {
    throw const BatchException('金额必须为非负数字，最多保留两位小数');
  }
  final yuan = int.parse(match.group(1)!);
  final fenText = (match.group(2) ?? '').padRight(2, '0');
  final fen = fenText.isEmpty ? 0 : int.parse(fenText);
  return yuan * 100 + fen;
}
