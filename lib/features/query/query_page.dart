import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/session/package_session.dart';
import '../../application/annual/annual_models.dart';
import '../../application/people/person_models.dart';
import '../../application/people/person_options.dart';
import '../../application/people/people_service.dart';
import '../../application/query/query_models.dart';
import '../../application/query/query_service.dart';
import '../../application/tags/tag_models.dart';
import '../../application/tags/tag_service.dart';
import '../shared/page_layout/workbench_page_scaffold.dart';

enum _ActiveCriterionType {
  keyword,
  villages,
  genders,
  ageRange,
  populationStatuses,
  residenceStatuses,
  educationLevels,
  maritalStatuses,
  employmentStatuses,
  civilAssistanceTypes,
  disabilityTypes,
  disabilityLevels,
  specificIdentities,
  householdFilter,
  householdHead,
  medicalStatuses,
  socialStatuses,
  tags,
  issues,
}

class QueryPage extends ConsumerStatefulWidget {
  const QueryPage({super.key});

  @override
  ConsumerState<QueryPage> createState() => _QueryPageState();
}

class _QueryPageState extends ConsumerState<QueryPage> {
  static const _pageSize = 30;

  late int _year;
  String _securityType = AnnualRecordOptions.defaultSecurityType;
  String? _keyword;
  Set<String> _villageIds = const <String>{};
  Set<String> _genders = const <String>{};
  int? _minimumAge;
  int? _maximumAge;
  Set<String> _populationStatuses = const <String>{};
  Set<String> _residenceStatuses = const <String>{};
  Set<String> _educationLevels = const <String>{};
  Set<String> _maritalStatuses = const <String>{};
  Set<String> _employmentStatuses = const <String>{};
  Set<String> _civilAssistanceTypes = const <String>{};
  Set<String> _disabilityTypes = const <String>{};
  Set<String> _disabilityLevels = const <String>{};
  Set<String> _specificIdentities = const <String>{};
  HouseholdFilter _householdFilter = HouseholdFilter.any;
  HouseholdHeadFilter _householdHeadFilter = HouseholdHeadFilter.any;
  Set<String> _medicalStatuses = const <String>{};
  Set<String> _socialStatuses = const <String>{};
  Set<String> _tagIds = const <String>{};
  Set<String> _issueCodes = const <String>{};
  QueryMatchMode _tagMatchMode = QueryMatchMode.any;
  QueryMatchMode _issueMatchMode = QueryMatchMode.any;

  AdvancedQueryCriteria? _submittedCriteria;
  int _pageIndex = 0;
  final _keywordController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _year = DateTime.now().year;
  }

  @override
  void dispose() {
    _keywordController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final writeContext = ref.watch(currentWriteContextProvider);
    final villages = ref.watch(villageOptionsProvider);
    final tags = ref.watch(activeTagsProvider);
    final draftCriteria = _criteriaFromDraft();
    final submittedCriteria = _submittedCriteria;
    final request = submittedCriteria == null
        ? null
        : AdvancedQueryPageRequest(
            criteria: submittedCriteria,
            pageIndex: _pageIndex,
            pageSize: _pageSize,
          );
    final queryPage = request == null
        ? null
        : ref.watch(advancedQueryPageProvider(request));

    return WorkbenchPageScaffold(
      title: '高级查询',
      description: '按业务条件精确定位人员档案。',
      icon: Icons.manage_search_outlined,
      metadata: [
        WorkbenchPageMeta(
          label: '已选条件',
          value: '${draftCriteria.explicitFilterCount} 项',
        ),
        const WorkbenchPageMeta(label: '每页加载', value: '30 人'),
      ],
      secondaryActions: [
        WorkbenchPageAction.icon(
          onPressed: request == null
              ? null
              : () => ref.invalidate(advancedQueryPageProvider(request)),
          icon: Icons.refresh_rounded,
          tooltip: '刷新当前页',
        ),
      ],
      children: [
        if (writeContext == null)
          const _QueryStateMessage(
            icon: Icons.lock_outline_rounded,
            title: '请先打开并登录数据包',
            message: '高级查询仅在已登录的数据包中可用。',
          )
        else ...[
          _QueryFilterPanel(
            criteria: draftCriteria,
            villages: villages,
            tags: tags,
            keywordController: _keywordController,
            onKeywordChanged: (value) => _editDraft(
              () => _keyword = value.trim().isEmpty ? null : value,
            ),
            onYearChanged: (value) => _editDraft(() => _year = value),
            onSecurityTypeChanged: (value) =>
                _editDraft(() => _securityType = value),
            onVillageIdsChanged: (value) =>
                _editDraft(() => _villageIds = value),
            onGendersChanged: (value) => _editDraft(() => _genders = value),
            onAgeRangeChanged: (value) => _editDraft(() {
              _minimumAge = value.minimum;
              _maximumAge = value.maximum;
            }),
            onPopulationStatusChanged: (value) =>
                _editDraft(() => _populationStatuses = value),
            onResidenceStatusChanged: (value) =>
                _editDraft(() => _residenceStatuses = value),
            onEducationLevelChanged: (value) =>
                _editDraft(() => _educationLevels = value),
            onEmploymentStatusChanged: (value) =>
                _editDraft(() => _employmentStatuses = value),
            onMaritalStatusChanged: (value) =>
                _editDraft(() => _maritalStatuses = value),
            onCivilAssistanceTypesChanged: (value) =>
                _editDraft(() => _civilAssistanceTypes = value),
            onDisabilityTypesChanged: (value) =>
                _editDraft(() => _disabilityTypes = value),
            onDisabilityLevelsChanged: (value) =>
                _editDraft(() => _disabilityLevels = value),
            onSpecificIdentitiesChanged: (value) =>
                _editDraft(() => _specificIdentities = value),
            onHouseholdFilterChanged: (value) =>
                _editDraft(() => _householdFilter = value),
            onHouseholdHeadChanged: (value) =>
                _editDraft(() => _householdHeadFilter = value),
            onMedicalStatusChanged: (value) =>
                _editDraft(() => _medicalStatuses = value),
            onSocialStatusChanged: (value) =>
                _editDraft(() => _socialStatuses = value),
            onTagIdsChanged: (value) => _editDraft(() => _tagIds = value),
            onIssueCodesChanged: (value) =>
                _editDraft(() => _issueCodes = value),
            onTagMatchModeChanged: (value) =>
                _editDraft(() => _tagMatchMode = value),
            onIssueMatchModeChanged: (value) =>
                _editDraft(() => _issueMatchMode = value),
            onSearch: _submitQuery,
            onClear: _clearFilters,
          ),
          const SizedBox(height: 16),
          if (submittedCriteria == null)
            _QueryStateMessage(
              icon: draftCriteria.ageRangeError != null
                  ? Icons.error_outline_rounded
                  : draftCriteria.hasExplicitFilters
                  ? Icons.fact_check_outlined
                  : Icons.filter_alt_outlined,
              title: draftCriteria.ageRangeError != null
                  ? '请检查年龄范围'
                  : draftCriteria.hasExplicitFilters
                  ? '条件已就绪'
                  : '等待查询条件',
              message:
                  draftCriteria.ageRangeError ??
                  (draftCriteria.hasExplicitFilters
                      ? '当前未加载人员数据。'
                      : '选择至少一个业务条件后才会加载结果。'),
            )
          else ...[
            _ActiveCriteriaBar(
              criteria: submittedCriteria,
              onClearCriterion: _clearSubmittedCriterion,
              onSendToBatch: () =>
                  context.push('/app/batch', extra: submittedCriteria),
            ),
            const SizedBox(height: 12),
            queryPage!.when(
              data: (page) => _QueryResultTable(
                page: page,
                onPrevious: page.pageIndex == 0
                    ? null
                    : () => setState(() => _pageIndex -= 1),
                onNext: page.hasMore
                    ? () => setState(() => _pageIndex += 1)
                    : null,
              ),
              loading: () => const _QueryLoadingState(),
              error: (error, stackTrace) => _QueryStateMessage(
                icon: Icons.error_outline_rounded,
                title: '查询失败',
                message: '$error',
              ),
            ),
          ],
        ],
      ],
    );
  }

  AdvancedQueryCriteria _criteriaFromDraft() {
    return AdvancedQueryCriteria(
      year: _year,
      securityType: _securityType,
      keyword: _keyword,
      villageIds: _villageIds,
      genders: _genders,
      minimumAge: _minimumAge,
      maximumAge: _maximumAge,
      populationStatuses: _populationStatuses,
      residenceStatuses: _residenceStatuses,
      educationLevels: _educationLevels,
      maritalStatuses: _maritalStatuses,
      employmentStatuses: _employmentStatuses,
      civilAssistanceTypes: _civilAssistanceTypes,
      disabilityTypes: _disabilityTypes,
      disabilityLevels: _disabilityLevels,
      specificIdentities: _specificIdentities,
      householdFilter: _householdFilter,
      householdHeadFilter: _householdHeadFilter,
      medicalStatuses: _medicalStatuses,
      socialStatuses: _socialStatuses,
      tagIds: _tagIds,
      issueCodes: _issueCodes,
      tagMatchMode: _tagMatchMode,
      issueMatchMode: _issueMatchMode,
    );
  }

  void _editDraft(VoidCallback change) {
    setState(() {
      change();
      _submittedCriteria = null;
      _pageIndex = 0;
    });
  }

  void _submitQuery() {
    final keyword = _keywordController.text.trim();
    final criteria = AdvancedQueryCriteria(
      year: _year,
      securityType: _securityType,
      keyword: keyword.isEmpty ? null : keyword,
      villageIds: _villageIds,
      genders: _genders,
      minimumAge: _minimumAge,
      maximumAge: _maximumAge,
      populationStatuses: _populationStatuses,
      residenceStatuses: _residenceStatuses,
      educationLevels: _educationLevels,
      maritalStatuses: _maritalStatuses,
      employmentStatuses: _employmentStatuses,
      civilAssistanceTypes: _civilAssistanceTypes,
      disabilityTypes: _disabilityTypes,
      disabilityLevels: _disabilityLevels,
      specificIdentities: _specificIdentities,
      householdFilter: _householdFilter,
      householdHeadFilter: _householdHeadFilter,
      medicalStatuses: _medicalStatuses,
      socialStatuses: _socialStatuses,
      tagIds: _tagIds,
      issueCodes: _issueCodes,
      tagMatchMode: _tagMatchMode,
      issueMatchMode: _issueMatchMode,
    );
    if (!criteria.hasExplicitFilters || criteria.ageRangeError != null) return;
    setState(() {
      _keyword = criteria.keyword;
      _submittedCriteria = criteria;
      _pageIndex = 0;
    });
  }

  void _clearFilters() {
    setState(() {
      _year = DateTime.now().year;
      _securityType = AnnualRecordOptions.defaultSecurityType;
      _villageIds = const <String>{};
      _keyword = null;
      _genders = const <String>{};
      _minimumAge = null;
      _maximumAge = null;
      _populationStatuses = const <String>{};
      _residenceStatuses = const <String>{};
      _educationLevels = const <String>{};
      _maritalStatuses = const <String>{};
      _employmentStatuses = const <String>{};
      _civilAssistanceTypes = const <String>{};
      _disabilityTypes = const <String>{};
      _disabilityLevels = const <String>{};
      _specificIdentities = const <String>{};
      _householdFilter = HouseholdFilter.any;
      _householdHeadFilter = HouseholdHeadFilter.any;
      _medicalStatuses = const <String>{};
      _socialStatuses = const <String>{};
      _tagIds = const <String>{};
      _issueCodes = const <String>{};
      _tagMatchMode = QueryMatchMode.any;
      _issueMatchMode = QueryMatchMode.any;
      _submittedCriteria = null;
      _pageIndex = 0;
      _keywordController.clear();
    });
  }

  void _clearSubmittedCriterion(_ActiveCriterionType criterion) {
    setState(() {
      switch (criterion) {
        case _ActiveCriterionType.keyword:
          _keyword = null;
          _keywordController.clear();
        case _ActiveCriterionType.villages:
          _villageIds = const <String>{};
        case _ActiveCriterionType.genders:
          _genders = const <String>{};
        case _ActiveCriterionType.ageRange:
          _minimumAge = null;
          _maximumAge = null;
        case _ActiveCriterionType.populationStatuses:
          _populationStatuses = const <String>{};
        case _ActiveCriterionType.residenceStatuses:
          _residenceStatuses = const <String>{};
        case _ActiveCriterionType.educationLevels:
          _educationLevels = const <String>{};
        case _ActiveCriterionType.maritalStatuses:
          _maritalStatuses = const <String>{};
        case _ActiveCriterionType.employmentStatuses:
          _employmentStatuses = const <String>{};
        case _ActiveCriterionType.civilAssistanceTypes:
          _civilAssistanceTypes = const <String>{};
        case _ActiveCriterionType.disabilityTypes:
          _disabilityTypes = const <String>{};
        case _ActiveCriterionType.disabilityLevels:
          _disabilityLevels = const <String>{};
        case _ActiveCriterionType.specificIdentities:
          _specificIdentities = const <String>{};
        case _ActiveCriterionType.householdFilter:
          _householdFilter = HouseholdFilter.any;
        case _ActiveCriterionType.householdHead:
          _householdHeadFilter = HouseholdHeadFilter.any;
        case _ActiveCriterionType.medicalStatuses:
          _medicalStatuses = const <String>{};
        case _ActiveCriterionType.socialStatuses:
          _socialStatuses = const <String>{};
        case _ActiveCriterionType.tags:
          _tagIds = const <String>{};
          _tagMatchMode = QueryMatchMode.any;
        case _ActiveCriterionType.issues:
          _issueCodes = const <String>{};
          _issueMatchMode = QueryMatchMode.any;
      }

      final remaining = _criteriaFromDraft();
      _submittedCriteria = remaining.hasExplicitFilters ? remaining : null;
      _pageIndex = 0;
    });
  }
}

class _QueryFilterPanel extends StatelessWidget {
  const _QueryFilterPanel({
    required this.criteria,
    required this.villages,
    required this.tags,
    required this.keywordController,
    required this.onKeywordChanged,
    required this.onYearChanged,
    required this.onSecurityTypeChanged,
    required this.onVillageIdsChanged,
    required this.onGendersChanged,
    required this.onAgeRangeChanged,
    required this.onPopulationStatusChanged,
    required this.onResidenceStatusChanged,
    required this.onEducationLevelChanged,
    required this.onEmploymentStatusChanged,
    required this.onMaritalStatusChanged,
    required this.onCivilAssistanceTypesChanged,
    required this.onDisabilityTypesChanged,
    required this.onDisabilityLevelsChanged,
    required this.onSpecificIdentitiesChanged,
    required this.onHouseholdFilterChanged,
    required this.onHouseholdHeadChanged,
    required this.onMedicalStatusChanged,
    required this.onSocialStatusChanged,
    required this.onTagIdsChanged,
    required this.onIssueCodesChanged,
    required this.onTagMatchModeChanged,
    required this.onIssueMatchModeChanged,
    required this.onSearch,
    required this.onClear,
  });

  final AdvancedQueryCriteria criteria;
  final AsyncValue<List<VillageOption>> villages;
  final AsyncValue<List<TagItem>> tags;
  final TextEditingController keywordController;
  final ValueChanged<String> onKeywordChanged;
  final ValueChanged<int> onYearChanged;
  final ValueChanged<String> onSecurityTypeChanged;
  final ValueChanged<Set<String>> onVillageIdsChanged;
  final ValueChanged<Set<String>> onGendersChanged;
  final ValueChanged<_AgeRangeValue> onAgeRangeChanged;
  final ValueChanged<Set<String>> onPopulationStatusChanged;
  final ValueChanged<Set<String>> onResidenceStatusChanged;
  final ValueChanged<Set<String>> onEducationLevelChanged;
  final ValueChanged<Set<String>> onEmploymentStatusChanged;
  final ValueChanged<Set<String>> onMaritalStatusChanged;
  final ValueChanged<Set<String>> onCivilAssistanceTypesChanged;
  final ValueChanged<Set<String>> onDisabilityTypesChanged;
  final ValueChanged<Set<String>> onDisabilityLevelsChanged;
  final ValueChanged<Set<String>> onSpecificIdentitiesChanged;
  final ValueChanged<HouseholdFilter> onHouseholdFilterChanged;
  final ValueChanged<HouseholdHeadFilter> onHouseholdHeadChanged;
  final ValueChanged<Set<String>> onMedicalStatusChanged;
  final ValueChanged<Set<String>> onSocialStatusChanged;
  final ValueChanged<Set<String>> onTagIdsChanged;
  final ValueChanged<Set<String>> onIssueCodesChanged;
  final ValueChanged<QueryMatchMode> onTagMatchModeChanged;
  final ValueChanged<QueryMatchMode> onIssueMatchModeChanged;
  final VoidCallback onSearch;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final canSearch =
        criteria.hasExplicitFilters && criteria.ageRangeError == null;
    final currentYear = DateTime.now().year;
    final years = <int>{
      currentYear + 1,
      currentYear,
      currentYear - 1,
      currentYear - 2,
      currentYear - 3,
      currentYear - 4,
      currentYear - 5,
      criteria.year,
    }.toList()..sort((a, b) => b.compareTo(a));

    return Container(
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerLowest,
        border: Border.all(color: theme.colorScheme.outlineVariant),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 12, 14),
            child: Row(
              children: [
                Icon(
                  Icons.tune_rounded,
                  size: 20,
                  color: theme.colorScheme.primary,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    criteria.hasExplicitFilters
                        ? '已选择 ${criteria.explicitFilterCount} 项条件'
                        : '查询条件',
                    style: theme.textTheme.titleMedium,
                  ),
                ),
                IconButton(
                  onPressed: criteria.hasExplicitFilters ? onClear : null,
                  tooltip: '清空条件',
                  icon: const Icon(Icons.filter_alt_off_rounded),
                ),
                const SizedBox(width: 4),
                FilledButton.icon(
                  onPressed: canSearch ? onSearch : null,
                  icon: const Icon(Icons.search_rounded),
                  label: const Text('查询'),
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          _FilterSection(
            icon: Icons.person_search_outlined,
            title: '基础信息',
            initiallyExpanded: true,
            activeCount: <bool>[
              _hasText(criteria.keyword),
              criteria.villageIds.isNotEmpty,
              criteria.genders.isNotEmpty,
              criteria.minimumAge != null || criteria.maximumAge != null,
              criteria.populationStatuses.isNotEmpty,
              criteria.residenceStatuses.isNotEmpty,
            ].where((value) => value).length,
            child: Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [
                _LabeledControl(
                  width: 260,
                  label: '关键词',
                  child: SizedBox(
                    height: 48,
                    child: TextField(
                      controller: keywordController,
                      onChanged: onKeywordChanged,
                      onSubmitted: (_) {
                        if (canSearch) onSearch();
                      },
                      decoration: const InputDecoration(
                        hintText: '姓名 / 身份证 / 户号',
                        prefixIcon: Icon(Icons.search_rounded),
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ),
                ),
                _VillageMultiSelect(
                  villages: villages,
                  selectedIds: criteria.villageIds,
                  onChanged: onVillageIdsChanged,
                ),
                _MultiSelectField(
                  width: 140,
                  label: '性别',
                  selectedValues: criteria.genders,
                  options: _personSelectionOptions(PersonOptions.genders),
                  onChanged: onGendersChanged,
                ),
                _AgeConditionField(
                  minimumAge: criteria.minimumAge,
                  maximumAge: criteria.maximumAge,
                  onChanged: onAgeRangeChanged,
                ),
                _MultiSelectField(
                  width: 180,
                  label: '人口状态',
                  selectedValues: criteria.populationStatuses,
                  options: _personSelectionOptions(
                    PersonOptions.populationStatuses,
                  ),
                  onChanged: onPopulationStatusChanged,
                ),
                _MultiSelectField(
                  width: 180,
                  label: '居住状态',
                  selectedValues: criteria.residenceStatuses,
                  options: _personSelectionOptions(
                    PersonOptions.residenceStatuses,
                  ),
                  onChanged: onResidenceStatusChanged,
                ),
              ],
            ),
          ),
          _FilterSection(
            icon: Icons.school_outlined,
            title: '教育与劳动',
            activeCount: <bool>[
              criteria.educationLevels.isNotEmpty,
              criteria.employmentStatuses.isNotEmpty,
            ].where((value) => value).length,
            child: Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [
                _MultiSelectField(
                  width: 190,
                  label: '教育程度',
                  selectedValues: criteria.educationLevels,
                  options: _personSelectionOptions(
                    PersonOptions.educationLevels,
                  ),
                  onChanged: onEducationLevelChanged,
                ),
                _MultiSelectField(
                  width: 190,
                  label: '就业状态',
                  selectedValues: criteria.employmentStatuses,
                  options: _personSelectionOptions(
                    PersonOptions.employmentStatuses,
                  ),
                  onChanged: onEmploymentStatusChanged,
                ),
              ],
            ),
          ),
          _FilterSection(
            icon: Icons.home_work_outlined,
            title: '家庭关系',
            activeCount: <bool>[
              criteria.maritalStatuses.isNotEmpty,
              criteria.householdFilter != HouseholdFilter.any,
              criteria.householdHeadFilter != HouseholdHeadFilter.any,
            ].where((value) => value).length,
            child: Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [
                _MultiSelectField(
                  width: 180,
                  label: '婚姻状态',
                  selectedValues: criteria.maritalStatuses,
                  options: _personSelectionOptions(
                    PersonOptions.maritalStatuses,
                  ),
                  onChanged: onMaritalStatusChanged,
                ),
                _MultiSelectField(
                  width: 170,
                  label: '入户状态',
                  selectedValues: _householdFilterValues(
                    criteria.householdFilter,
                  ),
                  options: const [
                    _SelectionOption(value: 'inHousehold', label: '已入户'),
                    _SelectionOption(value: 'notInHousehold', label: '未入户'),
                  ],
                  onChanged: (values) => onHouseholdFilterChanged(
                    _householdFilterFromValues(values),
                  ),
                ),
                _MultiSelectField(
                  width: 180,
                  label: '户主身份',
                  selectedValues: _householdHeadFilterValues(
                    criteria.householdHeadFilter,
                  ),
                  options: const [
                    _SelectionOption(value: 'head', label: '户主'),
                    _SelectionOption(value: 'member', label: '非户主成员'),
                  ],
                  onChanged: (values) => onHouseholdHeadChanged(
                    _householdHeadFilterFromValues(values),
                  ),
                ),
              ],
            ),
          ),
          _FilterSection(
            icon: Icons.assignment_ind_outlined,
            title: '专项信息',
            activeCount: <bool>[
              criteria.civilAssistanceTypes.isNotEmpty,
              criteria.disabilityTypes.isNotEmpty,
              criteria.disabilityLevels.isNotEmpty,
              criteria.specificIdentities.isNotEmpty,
            ].where((value) => value).length,
            child: Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [
                _MultiSelectField(
                  width: 210,
                  label: '民政救助',
                  selectedValues: criteria.civilAssistanceTypes,
                  options: _personSelectionOptions(
                    PersonOptions.civilAssistanceTypes,
                  ),
                  onChanged: onCivilAssistanceTypesChanged,
                ),
                _MultiSelectField(
                  width: 190,
                  label: '残疾类型',
                  selectedValues: criteria.disabilityTypes,
                  options: _personSelectionOptions(
                    PersonOptions.disabilityTypes,
                  ),
                  onChanged: onDisabilityTypesChanged,
                ),
                _MultiSelectField(
                  width: 190,
                  label: '残疾等级',
                  selectedValues: criteria.disabilityLevels,
                  options: _personSelectionOptions(
                    PersonOptions.disabilityLevels,
                  ),
                  onChanged: onDisabilityLevelsChanged,
                ),
                _MultiSelectField(
                  width: 220,
                  label: '特定身份',
                  selectedValues: criteria.specificIdentities,
                  options: _personSelectionOptions(
                    PersonOptions.specificIdentities,
                  ),
                  onChanged: onSpecificIdentitiesChanged,
                ),
              ],
            ),
          ),
          _FilterSection(
            icon: Icons.verified_user_outlined,
            title: '年度保障',
            activeCount: <bool>[
              criteria.medicalStatuses.isNotEmpty,
              criteria.socialStatuses.isNotEmpty,
            ].where((value) => value).length,
            child: Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [
                _DropdownField<int>(
                  width: 140,
                  keyValue: 'query-year-${criteria.year}',
                  label: '年度口径',
                  value: criteria.year,
                  items: [
                    for (final item in years)
                      DropdownMenuItem(value: item, child: Text('$item 年')),
                  ],
                  onChanged: (value) {
                    if (value != null) onYearChanged(value);
                  },
                ),
                _MultiSelectField(
                  width: 190,
                  label: '医保状态',
                  selectedValues: criteria.medicalStatuses,
                  options: _statusSelectionOptions(
                    AnnualRecordOptions.medicalStatuses,
                  ),
                  onChanged: onMedicalStatusChanged,
                ),
                _DropdownField<String>(
                  width: 220,
                  keyValue: 'query-security-${criteria.securityType}',
                  label: '社保险种',
                  value: criteria.securityType,
                  items: [
                    for (final item in AnnualRecordOptions.securityTypes)
                      DropdownMenuItem(value: item, child: Text(item)),
                  ],
                  onChanged: (value) {
                    if (value != null) onSecurityTypeChanged(value);
                  },
                ),
                _MultiSelectField(
                  width: 190,
                  label: '社保状态',
                  selectedValues: criteria.socialStatuses,
                  options: _statusSelectionOptions(
                    AnnualRecordOptions.socialStatuses,
                  ),
                  onChanged: onSocialStatusChanged,
                ),
              ],
            ),
          ),
          _FilterSection(
            icon: Icons.flag_outlined,
            title: '异常与标签',
            activeCount: <bool>[
              criteria.tagIds.isNotEmpty,
              criteria.issueCodes.isNotEmpty,
            ].where((value) => value).length,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _SelectionGroupHeader(
                  title: '数据异常',
                  selectedCount: criteria.issueCodes.length,
                  totalCount: QueryIssueOptions.all.length,
                  matchMode: criteria.issueMatchMode,
                  onMatchModeChanged: onIssueMatchModeChanged,
                  onSelectAll: () =>
                      onIssueCodesChanged(QueryIssueOptions.all.toSet()),
                  onClear: () => onIssueCodesChanged(const <String>{}),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final code in QueryIssueOptions.all)
                      FilterChip(
                        selected: criteria.issueCodes.contains(code),
                        label: Text(QueryIssueOptions.label(code)),
                        onSelected: (selected) {
                          final next = {...criteria.issueCodes};
                          selected ? next.add(code) : next.remove(code);
                          onIssueCodesChanged(next);
                        },
                      ),
                  ],
                ),
                tags.when(
                  data: (items) {
                    if (items.isEmpty) return const SizedBox.shrink();
                    return Padding(
                      padding: const EdgeInsets.only(top: 18),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _SelectionGroupHeader(
                            title: '人员标签',
                            selectedCount: criteria.tagIds.length,
                            totalCount: items.length,
                            matchMode: criteria.tagMatchMode,
                            onMatchModeChanged: onTagMatchModeChanged,
                            onSelectAll: () => onTagIdsChanged(
                              items.map((item) => item.id).toSet(),
                            ),
                            onClear: () => onTagIdsChanged(const <String>{}),
                          ),
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              for (final tag in items)
                                FilterChip(
                                  selected: criteria.tagIds.contains(tag.id),
                                  label: Text('${tag.category} · ${tag.name}'),
                                  onSelected: (selected) {
                                    final next = {...criteria.tagIds};
                                    selected
                                        ? next.add(tag.id)
                                        : next.remove(tag.id);
                                    onTagIdsChanged(next);
                                  },
                                ),
                            ],
                          ),
                        ],
                      ),
                    );
                  },
                  loading: () => const Padding(
                    padding: EdgeInsets.only(top: 12),
                    child: SizedBox.square(
                      dimension: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  ),
                  error: (error, stackTrace) => Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: Text('标签加载失败：$error'),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  List<_SelectionOption> _statusSelectionOptions(List<String> statuses) {
    return [
      const _SelectionOption(value: 'not_recorded', label: '未录入'),
      for (final status in statuses)
        _SelectionOption(
          value: status,
          label: AnnualRecordOptions.statusLabel(status),
        ),
    ];
  }

  List<_SelectionOption> _personSelectionOptions(List<PersonOption> options) {
    return [
      for (final option in options)
        _SelectionOption(value: option.code, label: option.label),
    ];
  }

  Set<String> _householdFilterValues(HouseholdFilter value) {
    return switch (value) {
      HouseholdFilter.any => const <String>{},
      HouseholdFilter.all => const {'inHousehold', 'notInHousehold'},
      HouseholdFilter.inHousehold => const {'inHousehold'},
      HouseholdFilter.notInHousehold => const {'notInHousehold'},
    };
  }

  HouseholdFilter _householdFilterFromValues(Set<String> values) {
    if (values.length == 2) return HouseholdFilter.all;
    if (values.contains('inHousehold')) return HouseholdFilter.inHousehold;
    if (values.contains('notInHousehold')) {
      return HouseholdFilter.notInHousehold;
    }
    return HouseholdFilter.any;
  }

  Set<String> _householdHeadFilterValues(HouseholdHeadFilter value) {
    return switch (value) {
      HouseholdHeadFilter.any => const <String>{},
      HouseholdHeadFilter.all => const {'head', 'member'},
      HouseholdHeadFilter.head => const {'head'},
      HouseholdHeadFilter.member => const {'member'},
    };
  }

  HouseholdHeadFilter _householdHeadFilterFromValues(Set<String> values) {
    if (values.length == 2) return HouseholdHeadFilter.all;
    if (values.contains('head')) return HouseholdHeadFilter.head;
    if (values.contains('member')) return HouseholdHeadFilter.member;
    return HouseholdHeadFilter.any;
  }
}

class _FilterSection extends StatelessWidget {
  const _FilterSection({
    required this.icon,
    required this.title,
    required this.activeCount,
    required this.child,
    this.initiallyExpanded = false,
  });

  final IconData icon;
  final String title;
  final int activeCount;
  final Widget child;
  final bool initiallyExpanded;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ExpansionTile(
      key: PageStorageKey('query-filter-$title'),
      initiallyExpanded: initiallyExpanded || activeCount > 0,
      maintainState: true,
      shape: const Border(),
      collapsedShape: const Border(),
      tilePadding: const EdgeInsets.symmetric(horizontal: 20),
      minTileHeight: 52,
      leading: Icon(icon, size: 20),
      title: Row(
        children: [
          Text(title),
          if (activeCount > 0) ...[
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
              decoration: BoxDecoration(
                color: theme.colorScheme.primaryContainer,
                borderRadius: BorderRadius.circular(999),
              ),
              child: Text(
                '$activeCount',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: theme.colorScheme.onPrimaryContainer,
                ),
              ),
            ),
          ],
        ],
      ),
      childrenPadding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
      children: [Align(alignment: Alignment.centerLeft, child: child)],
    );
  }
}

class _VillageMultiSelect extends StatelessWidget {
  const _VillageMultiSelect({
    required this.villages,
    required this.selectedIds,
    required this.onChanged,
  });

  final AsyncValue<List<VillageOption>> villages;
  final Set<String> selectedIds;
  final ValueChanged<Set<String>> onChanged;

  @override
  Widget build(BuildContext context) {
    return _LabeledControl(
      width: 190,
      label: '所属村',
      child: villages.when(
        data: (items) => _MultiSelectButton(
          label: '所属村',
          selectedValues: selectedIds,
          options: [
            for (final village in items)
              _SelectionOption(value: village.id, label: village.name),
          ],
          onChanged: onChanged,
        ),
        loading: () => const SizedBox(
          height: 48,
          child: TextField(
            enabled: false,
            decoration: InputDecoration(
              hintText: '正在加载',
              border: OutlineInputBorder(),
            ),
          ),
        ),
        error: (error, stackTrace) => const SizedBox(
          height: 48,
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

class _SelectionOption {
  const _SelectionOption({required this.value, required this.label});

  final String value;
  final String label;
}

enum _AgeConditionMode { exact, range, atLeast, atMost }

const _ageCornerRadius = BorderRadius.all(Radius.circular(4));

class _AgeRangeValue {
  const _AgeRangeValue({this.minimum, this.maximum});

  final int? minimum;
  final int? maximum;
}

class _AgeConditionField extends StatelessWidget {
  const _AgeConditionField({
    required this.minimumAge,
    required this.maximumAge,
    required this.onChanged,
  });

  final int? minimumAge;
  final int? maximumAge;
  final ValueChanged<_AgeRangeValue> onChanged;

  bool get _isEmpty => minimumAge == null && maximumAge == null;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return _LabeledControl(
      width: 210,
      label: '年龄条件（周岁）',
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: () => _showAgeDialog(context),
          borderRadius: _ageCornerRadius,
          child: Container(
            height: 48,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            decoration: BoxDecoration(
              border: Border.all(color: theme.colorScheme.outline),
              borderRadius: _ageCornerRadius,
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    _summary(),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodyLarge?.copyWith(
                      color: _isEmpty
                          ? theme.colorScheme.onSurfaceVariant
                          : theme.colorScheme.onSurface,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Icon(
                  Icons.arrow_drop_down_rounded,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  String _summary() {
    final minimum = minimumAge;
    final maximum = maximumAge;
    if (minimum == null && maximum == null) return '未选择';
    if (minimum != null && maximum != null) {
      return minimum == maximum ? '$minimum 周岁' : '$minimum 至 $maximum 周岁';
    }
    if (minimum != null) return '$minimum 周岁及以上';
    return '$maximum 周岁及以下';
  }

  _AgeConditionMode _initialMode() {
    final minimum = minimumAge;
    final maximum = maximumAge;
    if (minimum != null && maximum != null) {
      return minimum == maximum
          ? _AgeConditionMode.exact
          : _AgeConditionMode.range;
    }
    if (minimum != null) return _AgeConditionMode.atLeast;
    if (maximum != null) return _AgeConditionMode.atMost;
    return _AgeConditionMode.exact;
  }

  Future<void> _showAgeDialog(BuildContext context) async {
    await WidgetsBinding.instance.endOfFrame;
    if (!context.mounted) return;

    var mode = _initialMode();
    String? errorText;
    final primaryController = TextEditingController(
      text: (minimumAge ?? maximumAge)?.toString() ?? '',
    );
    final maximumController = TextEditingController(
      text: minimumAge != null && maximumAge != null && minimumAge != maximumAge
          ? maximumAge.toString()
          : '',
    );

    try {
      final result = await showDialog<_AgeRangeValue>(
        context: context,
        builder: (dialogContext) => StatefulBuilder(
          builder: (context, setDialogState) {
            void submit() {
              final primary = int.tryParse(primaryController.text);
              final maximum = mode == _AgeConditionMode.range
                  ? int.tryParse(maximumController.text)
                  : null;
              final validationError = _validateAgeInput(
                mode: mode,
                primary: primary,
                maximum: maximum,
              );
              if (validationError != null) {
                setDialogState(() => errorText = validationError);
                return;
              }
              Navigator.of(dialogContext).pop(switch (mode) {
                _AgeConditionMode.exact => _AgeRangeValue(
                  minimum: primary,
                  maximum: primary,
                ),
                _AgeConditionMode.range => _AgeRangeValue(
                  minimum: primary,
                  maximum: maximum,
                ),
                _AgeConditionMode.atLeast => _AgeRangeValue(minimum: primary),
                _AgeConditionMode.atMost => _AgeRangeValue(maximum: primary),
              });
            }

            return AlertDialog(
              titlePadding: const EdgeInsets.fromLTRB(20, 18, 20, 0),
              contentPadding: const EdgeInsets.fromLTRB(20, 14, 20, 0),
              actionsPadding: const EdgeInsets.fromLTRB(12, 8, 20, 16),
              actionsAlignment: MainAxisAlignment.end,
              shape: RoundedRectangleBorder(
                side: BorderSide(
                  color: Theme.of(context).colorScheme.outlineVariant,
                ),
                borderRadius: _ageCornerRadius,
              ),
              title: const Text('年龄条件'),
              content: SizedBox(
                width: 400,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SegmentedButton<_AgeConditionMode>(
                      showSelectedIcon: false,
                      expandedInsets: EdgeInsets.zero,
                      style: const ButtonStyle(
                        visualDensity: VisualDensity.compact,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        shape: WidgetStatePropertyAll(
                          RoundedRectangleBorder(
                            borderRadius: _ageCornerRadius,
                          ),
                        ),
                      ),
                      segments: const [
                        ButtonSegment(
                          value: _AgeConditionMode.exact,
                          label: Text('等于'),
                        ),
                        ButtonSegment(
                          value: _AgeConditionMode.range,
                          label: Text('范围'),
                        ),
                        ButtonSegment(
                          value: _AgeConditionMode.atLeast,
                          label: Text('不少于'),
                        ),
                        ButtonSegment(
                          value: _AgeConditionMode.atMost,
                          label: Text('不超过'),
                        ),
                      ],
                      selected: {mode},
                      onSelectionChanged: (values) => setDialogState(() {
                        mode = values.single;
                        errorText = null;
                      }),
                    ),
                    const SizedBox(height: 14),
                    if (mode == _AgeConditionMode.range)
                      Row(
                        children: [
                          Expanded(
                            child: _AgeDialogInput(
                              controller: primaryController,
                              label: '最小年龄',
                              autofocus: true,
                              onChanged: (_) =>
                                  setDialogState(() => errorText = null),
                              onSubmitted: null,
                            ),
                          ),
                          const Padding(
                            padding: EdgeInsets.symmetric(horizontal: 10),
                            child: Text('至'),
                          ),
                          Expanded(
                            child: _AgeDialogInput(
                              controller: maximumController,
                              label: '最大年龄',
                              onChanged: (_) =>
                                  setDialogState(() => errorText = null),
                              onSubmitted: submit,
                            ),
                          ),
                        ],
                      )
                    else
                      Align(
                        alignment: Alignment.centerLeft,
                        child: SizedBox(
                          width: 180,
                          child: _AgeDialogInput(
                            controller: primaryController,
                            label: switch (mode) {
                              _AgeConditionMode.exact => '年龄',
                              _AgeConditionMode.range => '年龄',
                              _AgeConditionMode.atLeast => '起始年龄',
                              _AgeConditionMode.atMost => '截止年龄',
                            },
                            autofocus: true,
                            onChanged: (_) =>
                                setDialogState(() => errorText = null),
                            onSubmitted: submit,
                          ),
                        ),
                      ),
                    SizedBox(
                      height: 24,
                      child: errorText == null
                          ? null
                          : Padding(
                              padding: const EdgeInsets.only(top: 5),
                              child: Text(
                                errorText!,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(context).textTheme.labelMedium
                                    ?.copyWith(
                                      color: Theme.of(
                                        context,
                                      ).colorScheme.error,
                                    ),
                              ),
                            ),
                    ),
                  ],
                ),
              ),
              actions: [
                if (!_isEmpty)
                  TextButton.icon(
                    style: TextButton.styleFrom(
                      shape: const RoundedRectangleBorder(
                        borderRadius: _ageCornerRadius,
                      ),
                    ),
                    onPressed: () =>
                        Navigator.of(dialogContext).pop(const _AgeRangeValue()),
                    icon: const Icon(Icons.clear_all_rounded),
                    label: const Text('清除条件'),
                  ),
                TextButton(
                  style: TextButton.styleFrom(
                    shape: const RoundedRectangleBorder(
                      borderRadius: _ageCornerRadius,
                    ),
                  ),
                  onPressed: () => Navigator.of(dialogContext).pop(),
                  child: const Text('取消'),
                ),
                FilledButton.icon(
                  style: FilledButton.styleFrom(
                    shape: const RoundedRectangleBorder(
                      borderRadius: _ageCornerRadius,
                    ),
                  ),
                  onPressed: submit,
                  icon: const Icon(Icons.check_rounded),
                  label: const Text('应用'),
                ),
              ],
            );
          },
        ),
      );
      if (result != null) onChanged(result);
    } finally {
      primaryController.dispose();
      maximumController.dispose();
    }
  }

  String? _validateAgeInput({
    required _AgeConditionMode mode,
    required int? primary,
    required int? maximum,
  }) {
    if (primary == null ||
        (mode == _AgeConditionMode.range && maximum == null)) {
      return mode == _AgeConditionMode.range ? '请输入完整的年龄范围' : '请输入年龄';
    }
    if (primary < 0 || primary > 150 || (maximum != null && maximum > 150)) {
      return '年龄必须在 0 至 150 岁之间';
    }
    if (maximum != null && primary > maximum) {
      return '最小年龄不能大于最大年龄';
    }
    return null;
  }
}

class _AgeDialogInput extends StatelessWidget {
  const _AgeDialogInput({
    required this.controller,
    required this.label,
    required this.onChanged,
    required this.onSubmitted,
    this.autofocus = false,
  });

  final TextEditingController controller;
  final String label;
  final ValueChanged<String> onChanged;
  final VoidCallback? onSubmitted;
  final bool autofocus;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SizedBox(
      height: 44,
      child: TextField(
        controller: controller,
        autofocus: autofocus,
        keyboardType: TextInputType.number,
        inputFormatters: [
          FilteringTextInputFormatter.digitsOnly,
          LengthLimitingTextInputFormatter(3),
        ],
        textInputAction: onSubmitted == null
            ? TextInputAction.next
            : TextInputAction.done,
        onChanged: onChanged,
        onSubmitted: (_) => onSubmitted?.call(),
        decoration: InputDecoration(
          isDense: true,
          labelText: label,
          suffixText: '岁',
          contentPadding: const EdgeInsets.fromLTRB(12, 11, 12, 9),
          border: _ageInputBorder(theme.colorScheme.outlineVariant),
          enabledBorder: _ageInputBorder(theme.colorScheme.outlineVariant),
          focusedBorder: _ageInputBorder(theme.colorScheme.primary, width: 1.4),
          errorBorder: _ageInputBorder(theme.colorScheme.error),
          focusedErrorBorder: _ageInputBorder(
            theme.colorScheme.error,
            width: 1.4,
          ),
          disabledBorder: _ageInputBorder(theme.disabledColor),
        ),
      ),
    );
  }
}

OutlineInputBorder _ageInputBorder(Color color, {double width = 1}) {
  return OutlineInputBorder(
    borderRadius: _ageCornerRadius,
    borderSide: BorderSide(color: color, width: width),
  );
}

class _MultiSelectField extends StatelessWidget {
  const _MultiSelectField({
    required this.width,
    required this.label,
    required this.selectedValues,
    required this.options,
    required this.onChanged,
  });

  final double width;
  final String label;
  final Set<String> selectedValues;
  final List<_SelectionOption> options;
  final ValueChanged<Set<String>> onChanged;

  @override
  Widget build(BuildContext context) {
    return _LabeledControl(
      width: width,
      label: label,
      child: _MultiSelectButton(
        label: label,
        selectedValues: selectedValues,
        options: options,
        onChanged: onChanged,
      ),
    );
  }
}

class _MultiSelectButton extends StatelessWidget {
  const _MultiSelectButton({
    required this.label,
    required this.selectedValues,
    required this.options,
    required this.onChanged,
  });

  final String label;
  final Set<String> selectedValues;
  final List<_SelectionOption> options;
  final ValueChanged<Set<String>> onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final summary = _summary();
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () => _showSelectionDialog(context),
        borderRadius: BorderRadius.circular(6),
        child: Container(
          height: 48,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          decoration: BoxDecoration(
            border: Border.all(color: theme.colorScheme.outline),
            borderRadius: BorderRadius.circular(6),
          ),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  summary,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodyLarge?.copyWith(
                    color: selectedValues.isEmpty
                        ? theme.colorScheme.onSurfaceVariant
                        : theme.colorScheme.onSurface,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Icon(
                Icons.arrow_drop_down_rounded,
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _summary() {
    if (selectedValues.isEmpty) return '未选择';
    if (selectedValues.length == options.length && options.isNotEmpty) {
      return '全部 ${options.length} 项';
    }
    if (selectedValues.length == 1) {
      final selected = selectedValues.single;
      for (final option in options) {
        if (option.value == selected) return option.label;
      }
      return selected;
    }
    return '已选 ${selectedValues.length} 项';
  }

  Future<void> _showSelectionDialog(BuildContext context) async {
    // Opening a route while Flutter is updating desktop mouse annotations can
    // re-enter MouseTracker. Wait until the current pointer frame is complete.
    await WidgetsBinding.instance.endOfFrame;
    if (!context.mounted) return;

    var draft = {...selectedValues};
    final result = await showDialog<Set<String>>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) {
          return AlertDialog(
            title: Text(label),
            contentPadding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
            content: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420, maxHeight: 520),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        TextButton.icon(
                          onPressed: () => setDialogState(
                            () => draft = options
                                .map((option) => option.value)
                                .toSet(),
                          ),
                          icon: const Icon(Icons.done_all_rounded),
                          label: const Text('全选'),
                        ),
                        TextButton.icon(
                          onPressed: () =>
                              setDialogState(() => draft = <String>{}),
                          icon: const Icon(Icons.clear_all_rounded),
                          label: const Text('清空'),
                        ),
                        const Spacer(),
                        Text(
                          '已选 ${draft.length} 项',
                          style: Theme.of(context).textTheme.labelLarge,
                        ),
                      ],
                    ),
                    const Divider(height: 1),
                    for (final option in options)
                      CheckboxListTile(
                        value: draft.contains(option.value),
                        dense: true,
                        controlAffinity: ListTileControlAffinity.leading,
                        title: Text(option.label),
                        onChanged: (value) {
                          setDialogState(() {
                            final next = {...draft};
                            value == true
                                ? next.add(option.value)
                                : next.remove(option.value);
                            draft = next;
                          });
                        },
                      ),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(dialogContext).pop(),
                child: const Text('取消'),
              ),
              FilledButton.icon(
                onPressed: () => Navigator.of(dialogContext).pop(draft),
                icon: const Icon(Icons.check_rounded),
                label: const Text('确定'),
              ),
            ],
          );
        },
      ),
    );
    if (result != null && context.mounted) {
      onChanged(Set.unmodifiable(result));
    }
  }
}

class _SelectionGroupHeader extends StatelessWidget {
  const _SelectionGroupHeader({
    required this.title,
    required this.selectedCount,
    required this.totalCount,
    required this.onSelectAll,
    required this.onClear,
    this.matchMode,
    this.onMatchModeChanged,
  });

  final String title;
  final int selectedCount;
  final int totalCount;
  final VoidCallback onSelectAll;
  final VoidCallback onClear;
  final QueryMatchMode? matchMode;
  final ValueChanged<QueryMatchMode>? onMatchModeChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text(title, style: theme.textTheme.titleSmall),
        Text(
          selectedCount == 0 ? '未选择' : '$selectedCount / $totalCount',
          style: theme.textTheme.labelMedium?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        TextButton.icon(
          onPressed: selectedCount == totalCount ? null : onSelectAll,
          icon: const Icon(Icons.done_all_rounded, size: 18),
          label: const Text('全选'),
        ),
        IconButton(
          onPressed: selectedCount == 0 ? null : onClear,
          icon: const Icon(Icons.clear_all_rounded),
          tooltip: '清空本组',
        ),
        if (matchMode != null && onMatchModeChanged != null)
          SegmentedButton<QueryMatchMode>(
            showSelectedIcon: false,
            style: const ButtonStyle(
              visualDensity: VisualDensity.compact,
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            segments: const [
              ButtonSegment(value: QueryMatchMode.any, label: Text('任意')),
              ButtonSegment(value: QueryMatchMode.all, label: Text('全部')),
            ],
            selected: {matchMode!},
            onSelectionChanged: (values) => onMatchModeChanged!(values.single),
          ),
      ],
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
    required this.onChanged,
    this.enabled = true,
  });

  final double width;
  final String keyValue;
  final String label;
  final T value;
  final List<DropdownMenuItem<T>> items;
  final ValueChanged<T?> onChanged;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    return _LabeledControl(
      width: width,
      label: label,
      enabled: enabled,
      child: SizedBox(
        height: 48,
        child: DropdownButtonFormField<T>(
          key: ValueKey(keyValue),
          initialValue: value,
          isExpanded: true,
          decoration: const InputDecoration(border: OutlineInputBorder()),
          items: items,
          onChanged: enabled ? onChanged : null,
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
  });

  final double width;
  final String label;
  final Widget child;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final labelColor = enabled
        ? theme.colorScheme.onSurfaceVariant
        : theme.disabledColor;
    return SizedBox(
      width: width,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(left: 2, bottom: 6),
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.labelMedium?.copyWith(color: labelColor),
            ),
          ),
          child,
        ],
      ),
    );
  }
}

class _ActiveCriteriaBar extends StatelessWidget {
  const _ActiveCriteriaBar({
    required this.criteria,
    required this.onClearCriterion,
    required this.onSendToBatch,
  });

  final AdvancedQueryCriteria criteria;
  final ValueChanged<_ActiveCriterionType> onClearCriterion;
  final VoidCallback onSendToBatch;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final entries = _entries(criteria);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: theme.colorScheme.secondaryContainer.withValues(alpha: 0.35),
        border: Border.all(color: theme.colorScheme.outlineVariant),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Icon(
            Icons.check_circle_outline_rounded,
            size: 18,
            color: theme.colorScheme.secondary,
          ),
          Text('本次生效', style: theme.textTheme.labelLarge),
          for (final entry in entries)
            Chip(
              label: Text(entry.label),
              onDeleted: () => onClearCriterion(entry.type),
              deleteIcon: const Icon(Icons.close_rounded, size: 17),
              deleteButtonTooltipMessage: '清除此条件',
            ),
          OutlinedButton.icon(
            onPressed: onSendToBatch,
            icon: const Icon(Icons.playlist_add_check_rounded),
            label: const Text('转入批量处理'),
          ),
        ],
      ),
    );
  }

  List<_ActiveCriterionEntry> _entries(AdvancedQueryCriteria value) {
    final usesAnnualIssueContext = value.issueCodes.contains(
      QueryIssueOptions.deceasedWithActiveInsurance,
    );
    return [
      if (_hasText(value.keyword))
        _ActiveCriterionEntry(
          type: _ActiveCriterionType.keyword,
          label: '关键词：${_safeKeyword(value.keyword!.trim())}',
        ),
      if (value.villageIds.isNotEmpty)
        _ActiveCriterionEntry(
          type: _ActiveCriterionType.villages,
          label: '所属村：${value.villageIds.length} 个',
        ),
      if (value.genders.isNotEmpty)
        _ActiveCriterionEntry(
          type: _ActiveCriterionType.genders,
          label: _optionSetLabel('性别', value.genders, PersonOptions.genders),
        ),
      if (value.minimumAge != null || value.maximumAge != null)
        _ActiveCriterionEntry(
          type: _ActiveCriterionType.ageRange,
          label: _ageRangeLabel(value.minimumAge, value.maximumAge),
        ),
      if (value.populationStatuses.isNotEmpty)
        _ActiveCriterionEntry(
          type: _ActiveCriterionType.populationStatuses,
          label: _optionSetLabel(
            '人口状态',
            value.populationStatuses,
            PersonOptions.populationStatuses,
          ),
        ),
      if (value.residenceStatuses.isNotEmpty)
        _ActiveCriterionEntry(
          type: _ActiveCriterionType.residenceStatuses,
          label: _optionSetLabel(
            '居住状态',
            value.residenceStatuses,
            PersonOptions.residenceStatuses,
          ),
        ),
      if (value.educationLevels.isNotEmpty)
        _ActiveCriterionEntry(
          type: _ActiveCriterionType.educationLevels,
          label: _optionSetLabel(
            '教育程度',
            value.educationLevels,
            PersonOptions.educationLevels,
          ),
        ),
      if (value.maritalStatuses.isNotEmpty)
        _ActiveCriterionEntry(
          type: _ActiveCriterionType.maritalStatuses,
          label: _optionSetLabel(
            '婚姻状态',
            value.maritalStatuses,
            PersonOptions.maritalStatuses,
          ),
        ),
      if (value.employmentStatuses.isNotEmpty)
        _ActiveCriterionEntry(
          type: _ActiveCriterionType.employmentStatuses,
          label: _optionSetLabel(
            '就业状态',
            value.employmentStatuses,
            PersonOptions.employmentStatuses,
          ),
        ),
      if (value.civilAssistanceTypes.isNotEmpty)
        _ActiveCriterionEntry(
          type: _ActiveCriterionType.civilAssistanceTypes,
          label: _optionSetLabel(
            '民政救助',
            value.civilAssistanceTypes,
            PersonOptions.civilAssistanceTypes,
          ),
        ),
      if (value.disabilityTypes.isNotEmpty)
        _ActiveCriterionEntry(
          type: _ActiveCriterionType.disabilityTypes,
          label: _optionSetLabel(
            '残疾类型',
            value.disabilityTypes,
            PersonOptions.disabilityTypes,
          ),
        ),
      if (value.disabilityLevels.isNotEmpty)
        _ActiveCriterionEntry(
          type: _ActiveCriterionType.disabilityLevels,
          label: _optionSetLabel(
            '残疾等级',
            value.disabilityLevels,
            PersonOptions.disabilityLevels,
          ),
        ),
      if (value.specificIdentities.isNotEmpty)
        _ActiveCriterionEntry(
          type: _ActiveCriterionType.specificIdentities,
          label: _optionSetLabel(
            '特定身份',
            value.specificIdentities,
            PersonOptions.specificIdentities,
          ),
        ),
      if (value.householdFilter == HouseholdFilter.inHousehold)
        const _ActiveCriterionEntry(
          type: _ActiveCriterionType.householdFilter,
          label: '已入户',
        ),
      if (value.householdFilter == HouseholdFilter.notInHousehold)
        const _ActiveCriterionEntry(
          type: _ActiveCriterionType.householdFilter,
          label: '未入户',
        ),
      if (value.householdFilter == HouseholdFilter.all)
        const _ActiveCriterionEntry(
          type: _ActiveCriterionType.householdFilter,
          label: '入户状态：全部 2 项',
        ),
      if (value.householdHeadFilter == HouseholdHeadFilter.head)
        const _ActiveCriterionEntry(
          type: _ActiveCriterionType.householdHead,
          label: '户主',
        ),
      if (value.householdHeadFilter == HouseholdHeadFilter.member)
        const _ActiveCriterionEntry(
          type: _ActiveCriterionType.householdHead,
          label: '非户主成员',
        ),
      if (value.householdHeadFilter == HouseholdHeadFilter.all)
        const _ActiveCriterionEntry(
          type: _ActiveCriterionType.householdHead,
          label: '户主身份：全部 2 项',
        ),
      if (value.medicalStatuses.isNotEmpty)
        _ActiveCriterionEntry(
          type: _ActiveCriterionType.medicalStatuses,
          label: '${value.year} 医保：${_statusSetLabel(value.medicalStatuses)}',
        ),
      if (value.socialStatuses.isNotEmpty)
        _ActiveCriterionEntry(
          type: _ActiveCriterionType.socialStatuses,
          label:
              '${value.year} ${value.securityType}：${_statusSetLabel(value.socialStatuses)}',
        ),
      if (value.tagIds.isNotEmpty)
        _ActiveCriterionEntry(
          type: _ActiveCriterionType.tags,
          label:
              '标签：${_matchModeLabel(value.tagMatchMode)} ${value.tagIds.length} 项',
        ),
      if (value.issueCodes.isNotEmpty)
        _ActiveCriterionEntry(
          type: _ActiveCriterionType.issues,
          label:
              '异常：${_matchModeLabel(value.issueMatchMode)} ${value.issueCodes.length} 项${usesAnnualIssueContext ? ' · ${value.year} ${value.securityType}' : ''}',
        ),
    ];
  }

  String _optionSetLabel(
    String field,
    Set<String> values,
    List<PersonOption> options,
  ) {
    if (values.length == 1) {
      return '$field：${_personOptionLabel(options, values.single)}';
    }
    return '$field：${values.length} 项';
  }

  String _statusSetLabel(Set<String> values) {
    if (values.length == 1) {
      return AnnualRecordOptions.statusLabel(values.single);
    }
    return '${values.length} 项';
  }

  String _ageRangeLabel(int? minimum, int? maximum) {
    if (minimum != null && maximum != null) {
      if (minimum == maximum) return '年龄：$minimum 周岁';
      return '年龄：$minimum 至 $maximum 周岁';
    }
    if (minimum != null) return '年龄：$minimum 周岁及以上';
    return '年龄：$maximum 周岁及以下';
  }

  String _matchModeLabel(QueryMatchMode mode) {
    return mode == QueryMatchMode.any ? '任意满足' : '同时满足';
  }

  String _safeKeyword(String value) {
    final compact = value.replaceAll(RegExp(r'[\s-]'), '');
    final looksLikeIdCard = RegExp(r'^\d{14,17}[\dXx]$').hasMatch(compact);
    if (!looksLikeIdCard) return value;
    return '${compact.substring(0, 4)}********${compact.substring(compact.length - 4)}';
  }
}

class _ActiveCriterionEntry {
  const _ActiveCriterionEntry({required this.type, required this.label});

  final _ActiveCriterionType type;
  final String label;
}

class _QueryResultTable extends StatelessWidget {
  const _QueryResultTable({
    required this.page,
    required this.onPrevious,
    required this.onNext,
  });

  final AdvancedQueryPage page;
  final VoidCallback? onPrevious;
  final VoidCallback? onNext;

  @override
  Widget build(BuildContext context) {
    if (page.rows.isEmpty) {
      return const _QueryStateMessage(
        icon: Icons.search_off_rounded,
        title: '没有匹配的人员',
        message: '当前条件未命中有效人员档案。',
      );
    }

    final theme = Theme.of(context);
    final columns = _resultColumns(context, page.criteria);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('查询结果', style: theme.textTheme.titleMedium),
                  const SizedBox(height: 2),
                  Text(
                    '当前显示第 ${page.firstItemNumber}-${page.lastItemNumber} 人${page.hasMore ? '，后续仍有结果' : ''}',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            IconButton(
              onPressed: onPrevious,
              tooltip: '上一页',
              icon: const Icon(Icons.chevron_left_rounded),
            ),
            ConstrainedBox(
              constraints: const BoxConstraints(minWidth: 72),
              child: Text(
                '第 ${page.pageIndex + 1} 页',
                textAlign: TextAlign.center,
                style: theme.textTheme.labelLarge,
              ),
            ),
            IconButton(
              onPressed: onNext,
              tooltip: '下一页',
              icon: const Icon(Icons.chevron_right_rounded),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Container(
          width: double.infinity,
          decoration: BoxDecoration(
            color: theme.colorScheme.surface,
            border: Border.all(color: theme.colorScheme.outlineVariant),
            borderRadius: BorderRadius.circular(4),
          ),
          clipBehavior: Clip.antiAlias,
          child: LayoutBuilder(
            builder: (context, constraints) {
              final minimumWidth = columns.fold<double>(
                0,
                (total, column) => total + column.minimumWidth,
              );
              final tableWidth = constraints.maxWidth > minimumWidth
                  ? constraints.maxWidth
                  : minimumWidth;
              return SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: SizedBox(
                  width: tableWidth,
                  child: Table(
                    columnWidths: {
                      for (var index = 0; index < columns.length; index += 1)
                        index: columns[index].fixedWidth
                            ? FixedColumnWidth(columns[index].minimumWidth)
                            : FlexColumnWidth(columns[index].minimumWidth),
                    },
                    defaultVerticalAlignment: TableCellVerticalAlignment.middle,
                    border: TableBorder(
                      horizontalInside: BorderSide(
                        color: theme.colorScheme.outlineVariant,
                      ),
                      verticalInside: BorderSide(
                        color: theme.colorScheme.outlineVariant.withValues(
                          alpha: 0.55,
                        ),
                      ),
                    ),
                    children: [
                      TableRow(
                        decoration: BoxDecoration(
                          color: theme.colorScheme.surfaceContainerLow,
                        ),
                        children: [
                          for (final column in columns)
                            _ResultHeaderCell(
                              label: column.label,
                              centered: column.centeredHeader,
                            ),
                        ],
                      ),
                      for (final row in page.rows)
                        TableRow(
                          children: [
                            for (final column in columns)
                              column.cellBuilder(context, row),
                          ],
                        ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
        const SizedBox(height: 8),
        Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            OutlinedButton.icon(
              onPressed: onPrevious,
              icon: const Icon(Icons.chevron_left_rounded),
              label: const Text('上一页'),
            ),
            const SizedBox(width: 8),
            FilledButton.tonalIcon(
              onPressed: onNext,
              icon: const Icon(Icons.chevron_right_rounded),
              label: const Text('下一页'),
            ),
          ],
        ),
      ],
    );
  }

  List<_QueryResultColumn> _resultColumns(
    BuildContext context,
    AdvancedQueryCriteria criteria,
  ) {
    final hasBasicMatch =
        _hasText(criteria.keyword) ||
        criteria.genders.isNotEmpty ||
        criteria.minimumAge != null ||
        criteria.maximumAge != null ||
        criteria.populationStatuses.isNotEmpty ||
        criteria.residenceStatuses.isNotEmpty;
    final hasEducationAndEmployment =
        criteria.educationLevels.isNotEmpty ||
        criteria.schoolStatuses.isNotEmpty ||
        criteria.workAbilityStatuses.isNotEmpty ||
        criteria.employmentStatuses.isNotEmpty;
    final hasHousehold =
        criteria.maritalStatuses.isNotEmpty ||
        criteria.householdFilter != HouseholdFilter.any ||
        criteria.householdHeadFilter != HouseholdHeadFilter.any;
    final hasSpecialInformation =
        criteria.civilAssistanceTypes.isNotEmpty ||
        criteria.disabilityTypes.isNotEmpty ||
        criteria.disabilityLevels.isNotEmpty ||
        criteria.specificIdentities.isNotEmpty ||
        criteria.specialGroupCodes.isNotEmpty;
    final hasAnnualSecurity =
        criteria.medicalStatuses.isNotEmpty ||
        criteria.socialStatuses.isNotEmpty;
    final hasIssuesAndTags =
        criteria.tagIds.isNotEmpty || criteria.issueCodes.isNotEmpty;

    return [
      _QueryResultColumn(
        label: '人员',
        minimumWidth: 168,
        centeredHeader: true,
        cellBuilder: (context, row) => _ResultPrimaryCell(
          title: row.name,
          details: [
            if (criteria.genders.isEmpty) row.gender,
            if (criteria.minimumAge == null &&
                criteria.maximumAge == null &&
                row.age != null)
              '${row.age} 岁',
            if (criteria.populationStatuses.isEmpty)
              _populationStatusLabel(row.populationStatus),
          ],
        ),
      ),
      _QueryResultColumn(
        label: '村户位置',
        minimumWidth: 180,
        centeredHeader: true,
        cellBuilder: (context, row) => _ResultPrimaryCell(
          title: row.villageName,
          details: [
            if (row.householdId == null)
              '未入户'
            else ...[
              '户号 ${row.householdNo ?? '-'}',
              row.isHouseholdHead ? '户主' : row.relationToHead ?? '家庭成员',
            ],
          ],
        ),
      ),
      if (hasBasicMatch)
        _QueryResultColumn(
          label: '基础匹配',
          minimumWidth: 220,
          cellBuilder: (context, row) =>
              _ResultEvidenceCell(items: _basicEvidence(criteria, row)),
        ),
      if (hasEducationAndEmployment)
        _QueryResultColumn(
          label: '教育与就业',
          minimumWidth: 220,
          cellBuilder: (context, row) =>
              _ResultEvidenceCell(items: _educationEvidence(criteria, row)),
        ),
      if (hasHousehold)
        _QueryResultColumn(
          label: '家庭关系',
          minimumWidth: 210,
          cellBuilder: (context, row) =>
              _ResultEvidenceCell(items: _householdEvidence(criteria, row)),
        ),
      if (hasSpecialInformation)
        _QueryResultColumn(
          label: '专项信息',
          minimumWidth: 230,
          cellBuilder: (context, row) =>
              _ResultEvidenceCell(items: _specialEvidence(criteria, row)),
        ),
      if (hasAnnualSecurity)
        _QueryResultColumn(
          label: '${criteria.year} 年度保障',
          minimumWidth: 220,
          cellBuilder: (context, row) =>
              _ResultEvidenceCell(items: _annualEvidence(criteria, row)),
        ),
      if (hasIssuesAndTags)
        _QueryResultColumn(
          label: '异常与标签',
          minimumWidth: 240,
          cellBuilder: (context, row) =>
              _ResultEvidenceCell(items: _issueAndTagEvidence(criteria, row)),
        ),
      _QueryResultColumn(
        label: '档案',
        minimumWidth: 72,
        fixedWidth: true,
        centeredHeader: true,
        cellBuilder: (context, row) => _ResultActionCell(
          onPressed: () => context.push('/app/people/${row.personId}'),
        ),
      ),
    ];
  }

  List<String> _basicEvidence(
    AdvancedQueryCriteria criteria,
    AdvancedQueryPersonRow row,
  ) => [
    if (_hasText(criteria.keyword)) _keywordEvidence(criteria.keyword!, row),
    if (criteria.genders.isNotEmpty) '性别：${row.gender}',
    if (criteria.minimumAge != null || criteria.maximumAge != null)
      '年龄：${row.age == null ? '未登记' : '${row.age} 岁'}',
    if (criteria.populationStatuses.isNotEmpty)
      '人口状态：${_populationStatusLabel(row.populationStatus)}',
    if (criteria.residenceStatuses.isNotEmpty)
      '居住状态：${_personOptionLabel(PersonOptions.residenceStatuses, row.residenceStatus)}',
  ];

  List<String> _educationEvidence(
    AdvancedQueryCriteria criteria,
    AdvancedQueryPersonRow row,
  ) => [
    if (criteria.educationLevels.isNotEmpty)
      '教育程度：${_personOptionLabel(PersonOptions.educationLevels, row.educationLevel)}',
    if (criteria.schoolStatuses.isNotEmpty)
      '在校状态：${_personOptionLabel(PersonOptions.schoolStatuses, row.schoolStatus)}',
    if (criteria.workAbilityStatuses.isNotEmpty)
      '劳动能力：${_personOptionLabel(PersonOptions.workAbilityStatuses, row.workAbilityStatus)}',
    if (criteria.employmentStatuses.isNotEmpty)
      '就业状态：${_personOptionLabel(PersonOptions.employmentStatuses, row.employmentStatus)}',
  ];

  List<String> _householdEvidence(
    AdvancedQueryCriteria criteria,
    AdvancedQueryPersonRow row,
  ) => [
    if (criteria.maritalStatuses.isNotEmpty)
      '婚姻状态：${_personOptionLabel(PersonOptions.maritalStatuses, row.maritalStatus)}',
    if (criteria.householdFilter != HouseholdFilter.any)
      '入户状态：${row.householdId == null ? '未入户' : '已入户'}',
    if (criteria.householdHeadFilter != HouseholdHeadFilter.any)
      '户主身份：${row.isHouseholdHead ? '户主' : '非户主成员'}',
  ];

  List<String> _specialEvidence(
    AdvancedQueryCriteria criteria,
    AdvancedQueryPersonRow row,
  ) => [
    if (criteria.civilAssistanceTypes.isNotEmpty)
      '民政救助：${_personOptionLabel(PersonOptions.civilAssistanceTypes, row.civilAssistanceType)}',
    if (criteria.disabilityTypes.isNotEmpty)
      '残疾类型：${_personOptionLabel(PersonOptions.disabilityTypes, row.disabilityType)}',
    if (criteria.disabilityLevels.isNotEmpty)
      '残疾等级：${_personOptionLabel(PersonOptions.disabilityLevels, row.disabilityLevel)}',
    if (criteria.specificIdentities.isNotEmpty)
      '特定身份：${_personOptionLabel(PersonOptions.specificIdentities, row.specificIdentity)}',
    if (criteria.specialGroupCodes.isNotEmpty)
      '专项群体：${_compact(row.specialGroupSummary)}',
  ];

  List<String> _annualEvidence(
    AdvancedQueryCriteria criteria,
    AdvancedQueryPersonRow row,
  ) => [
    if (criteria.medicalStatuses.isNotEmpty)
      '医保：${AnnualRecordOptions.statusLabel(row.medicalStatus)}',
    if (criteria.socialStatuses.isNotEmpty)
      '${criteria.securityType}：${AnnualRecordOptions.statusLabel(row.socialSecurityStatus)}',
  ];

  List<String> _issueAndTagEvidence(
    AdvancedQueryCriteria criteria,
    AdvancedQueryPersonRow row,
  ) => [
    if (criteria.issueCodes.isNotEmpty)
      '数据异常：${_issueText(row.matchedIssueCodes.intersection(criteria.issueCodes))}',
    if (criteria.tagIds.isNotEmpty) '人员标签：${_compact(row.tagSummary)}',
  ];

  String _keywordEvidence(String keyword, AdvancedQueryPersonRow row) {
    final normalized = keyword.trim();
    if (row.name.contains(normalized)) return '姓名：${row.name}';
    final compactKeyword = normalized.replaceAll(RegExp(r'[\s-]'), '');
    final compactIdCard = row.idCardNo?.replaceAll(RegExp(r'[\s-]'), '');
    if (compactIdCard != null && compactIdCard.contains(compactKeyword)) {
      return '身份证：${_maskedIdCard(row.idCardNo!)}';
    }
    if (row.householdNo?.contains(normalized) == true) {
      return '户号：${row.householdNo}';
    }
    return '关键词：已匹配';
  }

  String _compact(String? value) {
    final text = value?.trim();
    if (text == null || text.isEmpty) return '-';
    return text.length > 26 ? '${text.substring(0, 26)}…' : text;
  }

  String _maskedIdCard(String value) {
    if (value.length < 10) return value;
    return '${value.substring(0, 4)}********${value.substring(value.length - 4)}';
  }

  String _issueText(Set<String> issueCodes) {
    if (issueCodes.isEmpty) return '-';
    final sorted = issueCodes.toList()..sort();
    return sorted.map(QueryIssueOptions.label).join('；');
  }
}

class _QueryResultColumn {
  const _QueryResultColumn({
    required this.label,
    required this.minimumWidth,
    required this.cellBuilder,
    this.fixedWidth = false,
    this.centeredHeader = false,
  });

  final String label;
  final double minimumWidth;
  final bool fixedWidth;
  final bool centeredHeader;
  final Widget Function(BuildContext, AdvancedQueryPersonRow) cellBuilder;
}

class _ResultHeaderCell extends StatelessWidget {
  const _ResultHeaderCell({required this.label, required this.centered});

  final String label;
  final bool centered;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SizedBox(
      height: 44,
      child: Align(
        alignment: centered ? Alignment.center : Alignment.centerLeft,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14),
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.labelMedium?.copyWith(
              color: theme.colorScheme.primary,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ),
    );
  }
}

class _ResultPrimaryCell extends StatelessWidget {
  const _ResultPrimaryCell({required this.title, required this.details});

  final String title;
  final List<String> details;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 64),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodyMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            if (details.isNotEmpty) ...[
              const SizedBox(height: 2),
              Text(
                details.join(' · '),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _ResultEvidenceCell extends StatelessWidget {
  const _ResultEvidenceCell({required this.items});

  final List<String> items;

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 64),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        child: Align(
          alignment: Alignment.centerLeft,
          child: Wrap(
            spacing: 12,
            runSpacing: 3,
            children: [
              for (final item in items) _ResultEvidenceLine(text: item),
            ],
          ),
        ),
      ),
    );
  }
}

class _ResultEvidenceLine extends StatelessWidget {
  const _ResultEvidenceLine({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final separatorIndex = text.indexOf('：');
    if (separatorIndex < 0) {
      return Text(
        text,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: theme.textTheme.bodyMedium,
      );
    }
    final label = text.substring(0, separatorIndex + 1);
    final value = text.substring(separatorIndex + 1);
    return Text.rich(
      TextSpan(
        children: [
          TextSpan(
            text: label,
            style: theme.textTheme.labelSmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          TextSpan(
            text: value,
            style: theme.textTheme.bodyMedium?.copyWith(
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
    );
  }
}

class _ResultActionCell extends StatelessWidget {
  const _ResultActionCell({required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SizedBox(
      height: 64,
      child: Center(
        child: IconButton(
          onPressed: onPressed,
          tooltip: '查看人员档案',
          style: IconButton.styleFrom(
            minimumSize: const Size.square(34),
            maximumSize: const Size.square(34),
            backgroundColor: theme.colorScheme.surfaceContainerHigh,
            foregroundColor: theme.colorScheme.primary,
            shape: const RoundedRectangleBorder(
              borderRadius: BorderRadius.all(Radius.circular(4)),
            ),
          ),
          icon: const Icon(Icons.open_in_new_rounded, size: 18),
        ),
      ),
    );
  }
}

class _QueryLoadingState extends StatelessWidget {
  const _QueryLoadingState();

  @override
  Widget build(BuildContext context) {
    return const SizedBox(
      height: 180,
      child: Center(child: CircularProgressIndicator()),
    );
  }
}

class _QueryStateMessage extends StatelessWidget {
  const _QueryStateMessage({
    required this.icon,
    required this.title,
    required this.message,
  });

  final IconData icon;
  final String title;
  final String message;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      width: double.infinity,
      constraints: const BoxConstraints(minHeight: 180),
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerLow,
        border: Border.all(color: theme.colorScheme.outlineVariant),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, size: 34, color: theme.colorScheme.onSurfaceVariant),
          const SizedBox(height: 12),
          Text(title, style: theme.textTheme.titleMedium),
          const SizedBox(height: 4),
          Text(
            message,
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

bool _hasText(String? value) => value?.trim().isNotEmpty ?? false;

String _populationStatusLabel(String code) {
  return _personOptionLabel(PersonOptions.populationStatuses, code);
}

String _personOptionLabel(List<PersonOption> options, String? code) {
  if (code == null || code.trim().isEmpty) return '-';
  for (final option in options) {
    if (option.code == code) return option.label;
  }
  return code;
}
