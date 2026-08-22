import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/session/package_session.dart';
import '../../application/people/person_age.dart';
import '../../application/people/person_models.dart';
import '../../application/people/person_options.dart';
import '../../application/people/people_service.dart';
import '../../application/tags/tag_models.dart';
import '../../application/tags/tag_service.dart';
import '../shared/app_notifications.dart';
import '../shared/page_layout/workbench_page_scaffold.dart';

class PeoplePage extends ConsumerStatefulWidget {
  const PeoplePage({super.key});

  @override
  ConsumerState<PeoplePage> createState() => _PeoplePageState();
}

class _PeoplePageState extends ConsumerState<PeoplePage> {
  static const _pageSize = 30;

  final _keywordController = TextEditingController();
  final _ageValueController = TextEditingController();
  final _ageUpperValueController = TextEditingController();

  String? _villageId;
  String? _gender;
  String? _populationStatus;
  String? _residenceStatus;
  String? _employmentStatus;
  String? _educationLevel;
  String? _maritalStatus;
  String? _ethnicity;
  String? _politicalStatus;
  String? _civilAssistanceType;
  String? _disabilityLevel;
  String? _disabilityType;
  String? _specificIdentity;
  PersonAgeOperator? _ageOperator;
  Set<String> _tagIds = const <String>{};
  _PeopleHouseholdSelection _householdSelection = _PeopleHouseholdSelection.any;
  bool? _isHouseholdHead;
  PeopleListQuery _appliedFilters = const PeopleListQuery();
  List<PeopleListCursor?> _pageCursors = <PeopleListCursor?>[null];
  int _page = 1;

  PeopleListQuery get _query => PeopleListQuery(
    keyword: _appliedFilters.keyword,
    villageId: _appliedFilters.villageId,
    gender: _appliedFilters.gender,
    populationStatus: _appliedFilters.populationStatus,
    residenceStatus: _appliedFilters.residenceStatus,
    employmentStatus: _appliedFilters.employmentStatus,
    educationLevel: _appliedFilters.educationLevel,
    maritalStatus: _appliedFilters.maritalStatus,
    ethnicity: _appliedFilters.ethnicity,
    politicalStatus: _appliedFilters.politicalStatus,
    civilAssistanceType: _appliedFilters.civilAssistanceType,
    disabilityLevel: _appliedFilters.disabilityLevel,
    disabilityType: _appliedFilters.disabilityType,
    specificIdentity: _appliedFilters.specificIdentity,
    ageFilter: _appliedFilters.ageFilter,
    minAge: _appliedFilters.minAge,
    maxAge: _appliedFilters.maxAge,
    tagIds: _appliedFilters.tagIds,
    withoutHouseholdOnly: _appliedFilters.withoutHouseholdOnly,
    inHouseholdOnly: _appliedFilters.inHouseholdOnly,
    isHouseholdHead: _appliedFilters.isHouseholdHead,
    cursor: _pageCursors[_page - 1],
    page: _page,
    pageSize: _pageSize,
  );

  @override
  void dispose() {
    _keywordController.dispose();
    _ageValueController.dispose();
    _ageUpperValueController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final writeContext = ref.watch(currentWriteContextProvider);
    final villages = ref.watch(villageOptionsProvider);
    final tags = ref.watch(activeTagsProvider);
    final query = _query;
    final people = ref.watch(peopleListProvider(query));

    return WorkbenchPageScaffold(
      title: '人员管理',
      description: '按行政村、人口状态和身份信息快速定位人员档案。',
      icon: Icons.people_outline_rounded,
      metadata: [
        WorkbenchPageMeta(
          label: '本页人数',
          value: people.valueOrNull == null
              ? '读取中'
              : '${people.valueOrNull!.items.length} 人',
        ),
      ],
      secondaryActions: [
        WorkbenchPageAction.icon(
          onPressed: writeContext == null
              ? null
              : () => ref.invalidate(peopleListProvider(query)),
          icon: Icons.refresh_rounded,
          tooltip: '刷新人员列表',
        ),
      ],
      primaryAction: WorkbenchPageAction.primary(
        onPressed: writeContext == null
            ? null
            : () => context.go('/app/people/new'),
        icon: Icons.person_add_alt_1_rounded,
        label: '新增人员',
      ),
      children: [
        if (writeContext == null)
          const ListTile(
            leading: Icon(Icons.lock_outline_rounded),
            title: Text('请先打开并登录数据包'),
          )
        else ...[
          _PeopleFilterPanel(
            villages: villages,
            tags: tags,
            appliedQuery: _appliedFilters,
            villageId: _villageId,
            gender: _gender,
            populationStatus: _populationStatus,
            residenceStatus: _residenceStatus,
            employmentStatus: _employmentStatus,
            educationLevel: _educationLevel,
            maritalStatus: _maritalStatus,
            ethnicity: _ethnicity,
            politicalStatus: _politicalStatus,
            civilAssistanceType: _civilAssistanceType,
            disabilityLevel: _disabilityLevel,
            disabilityType: _disabilityType,
            specificIdentity: _specificIdentity,
            ageOperator: _ageOperator,
            ageValueController: _ageValueController,
            ageUpperValueController: _ageUpperValueController,
            tagIds: _tagIds,
            householdSelection: _householdSelection,
            isHouseholdHead: _isHouseholdHead,
            keywordController: _keywordController,
            onVillageChanged: (value) => setState(() => _villageId = value),
            onGenderChanged: (value) => setState(() => _gender = value),
            onPopulationStatusChanged: (value) =>
                setState(() => _populationStatus = value),
            onResidenceStatusChanged: (value) =>
                setState(() => _residenceStatus = value),
            onEmploymentStatusChanged: (value) =>
                setState(() => _employmentStatus = value),
            onEducationLevelChanged: (value) =>
                setState(() => _educationLevel = value),
            onMaritalStatusChanged: (value) =>
                setState(() => _maritalStatus = value),
            onEthnicityChanged: (value) => setState(() => _ethnicity = value),
            onPoliticalStatusChanged: (value) =>
                setState(() => _politicalStatus = value),
            onCivilAssistanceTypeChanged: (value) =>
                setState(() => _civilAssistanceType = value),
            onDisabilityLevelChanged: (value) =>
                setState(() => _disabilityLevel = value),
            onDisabilityTypeChanged: (value) =>
                setState(() => _disabilityType = value),
            onSpecificIdentityChanged: (value) =>
                setState(() => _specificIdentity = value),
            onAgeOperatorChanged: (value) => setState(() {
              _ageOperator = value;
              if (value == null) {
                _ageValueController.clear();
                _ageUpperValueController.clear();
              } else if (value != PersonAgeOperator.range) {
                _ageUpperValueController.clear();
              }
            }),
            onTagIdsChanged: (value) => setState(() => _tagIds = value),
            onHouseholdSelectionChanged: (value) =>
                setState(() => _householdSelection = value),
            onHouseholdHeadChanged: (value) =>
                setState(() => _isHouseholdHead = value),
            onSearch: _applyFilters,
            onClear: _clearFilters,
            onRemoveApplied: _removeAppliedFilter,
          ),
          const SizedBox(height: 14),
          people.when(
            data: (result) => _PeopleResultPanel(
              result: result,
              onPreviousPage: result.hasPreviousPage ? _goToPreviousPage : null,
              onNextPage: result.hasNextPage && result.nextCursor != null
                  ? () => _goToNextPage(result.nextCursor!)
                  : null,
              onOpenPerson: (personId) => context.push('/app/people/$personId'),
            ),
            loading: () => const _PeopleLoadingPanel(),
            error: (error, stackTrace) => ListTile(
              leading: const Icon(Icons.error_outline_rounded),
              title: const Text('人员列表加载失败'),
              subtitle: Text('$error'),
            ),
          ),
        ],
      ],
    );
  }

  void _applyFilters() {
    final keyword = _keywordController.text.trim();
    final ageFilter = _validatedAgeFilter();
    if (_ageOperator != null && ageFilter == null) return;
    setState(() {
      _appliedFilters = PeopleListQuery(
        keyword: keyword.isEmpty ? null : keyword,
        villageId: _villageId,
        gender: _gender,
        populationStatus: _populationStatus,
        residenceStatus: _residenceStatus,
        employmentStatus: _employmentStatus,
        educationLevel: _educationLevel,
        maritalStatus: _maritalStatus,
        ethnicity: _ethnicity,
        politicalStatus: _politicalStatus,
        civilAssistanceType: _civilAssistanceType,
        disabilityLevel: _disabilityLevel,
        disabilityType: _disabilityType,
        specificIdentity: _specificIdentity,
        ageFilter: ageFilter,
        tagIds: _tagIds,
        withoutHouseholdOnly:
            _householdSelection == _PeopleHouseholdSelection.withoutHousehold,
        inHouseholdOnly:
            _householdSelection == _PeopleHouseholdSelection.inHousehold,
        isHouseholdHead: _isHouseholdHead,
      );
      _resetPagination();
    });
  }

  void _clearFilters() {
    _keywordController.clear();
    _ageValueController.clear();
    _ageUpperValueController.clear();
    setState(() {
      _villageId = null;
      _gender = null;
      _populationStatus = null;
      _residenceStatus = null;
      _employmentStatus = null;
      _educationLevel = null;
      _maritalStatus = null;
      _ethnicity = null;
      _politicalStatus = null;
      _civilAssistanceType = null;
      _disabilityLevel = null;
      _disabilityType = null;
      _specificIdentity = null;
      _ageOperator = null;
      _tagIds = const <String>{};
      _householdSelection = _PeopleHouseholdSelection.any;
      _isHouseholdHead = null;
      _appliedFilters = const PeopleListQuery();
      _resetPagination();
    });
  }

  PersonAgeFilter? _validatedAgeFilter() {
    final operator = _ageOperator;
    if (operator == null) return null;
    final valueText = _ageValueController.text.trim();
    final upperText = _ageUpperValueController.text.trim();
    final value = int.tryParse(valueText);
    final upperValue = int.tryParse(upperText);
    if (value == null || value < 0 || value > 150) {
      AppNotifications.warning('请输入 0 至 150 的有效年龄');
      return null;
    }
    if (operator == PersonAgeOperator.range &&
        (upperValue == null ||
            upperValue < 0 ||
            upperValue > 150 ||
            value > upperValue)) {
      AppNotifications.warning('请输入 0 至 150 的有效年龄区间');
      return null;
    }
    return PersonAgeFilter(
      operator: operator,
      value: value,
      upperValue: operator == PersonAgeOperator.range ? upperValue : null,
    );
  }

  void _removeAppliedFilter(_PeopleFilterField field, [String? value]) {
    setState(() {
      switch (field) {
        case _PeopleFilterField.keyword:
          _keywordController.clear();
          _appliedFilters = _appliedFilters.copyWith(clearKeyword: true);
        case _PeopleFilterField.village:
          _villageId = null;
          _appliedFilters = _appliedFilters.copyWith(clearVillageId: true);
        case _PeopleFilterField.gender:
          _gender = null;
          _appliedFilters = _appliedFilters.copyWith(clearGender: true);
        case _PeopleFilterField.populationStatus:
          _populationStatus = null;
          _appliedFilters = _appliedFilters.copyWith(
            clearPopulationStatus: true,
          );
        case _PeopleFilterField.residenceStatus:
          _residenceStatus = null;
          _appliedFilters = _appliedFilters.copyWith(
            clearResidenceStatus: true,
          );
        case _PeopleFilterField.employmentStatus:
          _employmentStatus = null;
          _appliedFilters = _appliedFilters.copyWith(
            clearEmploymentStatus: true,
          );
        case _PeopleFilterField.educationLevel:
          _educationLevel = null;
          _appliedFilters = _appliedFilters.copyWith(clearEducationLevel: true);
        case _PeopleFilterField.maritalStatus:
          _maritalStatus = null;
          _appliedFilters = _appliedFilters.copyWith(clearMaritalStatus: true);
        case _PeopleFilterField.ethnicity:
          _ethnicity = null;
          _appliedFilters = _appliedFilters.copyWith(clearEthnicity: true);
        case _PeopleFilterField.politicalStatus:
          _politicalStatus = null;
          _appliedFilters = _appliedFilters.copyWith(
            clearPoliticalStatus: true,
          );
        case _PeopleFilterField.civilAssistanceType:
          _civilAssistanceType = null;
          _appliedFilters = _appliedFilters.copyWith(
            clearCivilAssistanceType: true,
          );
        case _PeopleFilterField.disabilityLevel:
          _disabilityLevel = null;
          _appliedFilters = _appliedFilters.copyWith(
            clearDisabilityLevel: true,
          );
        case _PeopleFilterField.disabilityType:
          _disabilityType = null;
          _appliedFilters = _appliedFilters.copyWith(clearDisabilityType: true);
        case _PeopleFilterField.specificIdentity:
          _specificIdentity = null;
          _appliedFilters = _appliedFilters.copyWith(
            clearSpecificIdentity: true,
          );
        case _PeopleFilterField.age:
          _ageOperator = null;
          _ageValueController.clear();
          _ageUpperValueController.clear();
          _appliedFilters = _appliedFilters.copyWith(
            clearAgeFilter: true,
            clearMinAge: true,
            clearMaxAge: true,
          );
        case _PeopleFilterField.tag:
          if (value != null) {
            _tagIds = {..._tagIds}..remove(value);
            final appliedTagIds = {..._appliedFilters.tagIds}..remove(value);
            _appliedFilters = _appliedFilters.copyWith(tagIds: appliedTagIds);
          }
        case _PeopleFilterField.household:
          _householdSelection = _PeopleHouseholdSelection.any;
          _appliedFilters = _appliedFilters.copyWith(
            withoutHouseholdOnly: false,
            inHouseholdOnly: false,
          );
        case _PeopleFilterField.householdHead:
          _isHouseholdHead = null;
          _appliedFilters = _appliedFilters.copyWith(
            clearIsHouseholdHead: true,
          );
      }
      _resetPagination();
    });
  }

  void _goToPreviousPage() {
    if (_page <= 1) return;
    setState(() => _page -= 1);
  }

  void _goToNextPage(PeopleListCursor cursor) {
    setState(() {
      final nextPage = _page + 1;
      if (_pageCursors.length >= nextPage) {
        _pageCursors[nextPage - 1] = cursor;
        _pageCursors.removeRange(nextPage, _pageCursors.length);
      } else {
        _pageCursors.add(cursor);
      }
      _page = nextPage;
    });
  }

  void _resetPagination() {
    _page = 1;
    _pageCursors = <PeopleListCursor?>[null];
  }
}

enum _PeopleFilterField {
  keyword,
  village,
  gender,
  populationStatus,
  residenceStatus,
  employmentStatus,
  educationLevel,
  maritalStatus,
  ethnicity,
  politicalStatus,
  civilAssistanceType,
  disabilityLevel,
  disabilityType,
  specificIdentity,
  age,
  tag,
  household,
  householdHead,
}

enum _PeopleHouseholdSelection { any, inHousehold, withoutHousehold }

bool _sameStringSet(Set<String> left, Set<String> right) {
  return left.length == right.length && left.containsAll(right);
}

class _PeopleFilterPanel extends StatefulWidget {
  const _PeopleFilterPanel({
    required this.villages,
    required this.tags,
    required this.appliedQuery,
    required this.villageId,
    required this.gender,
    required this.populationStatus,
    required this.residenceStatus,
    required this.employmentStatus,
    required this.educationLevel,
    required this.maritalStatus,
    required this.ethnicity,
    required this.politicalStatus,
    required this.civilAssistanceType,
    required this.disabilityLevel,
    required this.disabilityType,
    required this.specificIdentity,
    required this.ageOperator,
    required this.ageValueController,
    required this.ageUpperValueController,
    required this.tagIds,
    required this.householdSelection,
    required this.isHouseholdHead,
    required this.keywordController,
    required this.onVillageChanged,
    required this.onGenderChanged,
    required this.onPopulationStatusChanged,
    required this.onResidenceStatusChanged,
    required this.onEmploymentStatusChanged,
    required this.onEducationLevelChanged,
    required this.onMaritalStatusChanged,
    required this.onEthnicityChanged,
    required this.onPoliticalStatusChanged,
    required this.onCivilAssistanceTypeChanged,
    required this.onDisabilityLevelChanged,
    required this.onDisabilityTypeChanged,
    required this.onSpecificIdentityChanged,
    required this.onAgeOperatorChanged,
    required this.onTagIdsChanged,
    required this.onHouseholdSelectionChanged,
    required this.onHouseholdHeadChanged,
    required this.onSearch,
    required this.onClear,
    required this.onRemoveApplied,
  });

  final AsyncValue<List<VillageOption>> villages;
  final AsyncValue<List<TagItem>> tags;
  final PeopleListQuery appliedQuery;
  final String? villageId;
  final String? gender;
  final String? populationStatus;
  final String? residenceStatus;
  final String? employmentStatus;
  final String? educationLevel;
  final String? maritalStatus;
  final String? ethnicity;
  final String? politicalStatus;
  final String? civilAssistanceType;
  final String? disabilityLevel;
  final String? disabilityType;
  final String? specificIdentity;
  final PersonAgeOperator? ageOperator;
  final TextEditingController ageValueController;
  final TextEditingController ageUpperValueController;
  final Set<String> tagIds;
  final _PeopleHouseholdSelection householdSelection;
  final bool? isHouseholdHead;
  final TextEditingController keywordController;
  final ValueChanged<String?> onVillageChanged;
  final ValueChanged<String?> onGenderChanged;
  final ValueChanged<String?> onPopulationStatusChanged;
  final ValueChanged<String?> onResidenceStatusChanged;
  final ValueChanged<String?> onEmploymentStatusChanged;
  final ValueChanged<String?> onEducationLevelChanged;
  final ValueChanged<String?> onMaritalStatusChanged;
  final ValueChanged<String?> onEthnicityChanged;
  final ValueChanged<String?> onPoliticalStatusChanged;
  final ValueChanged<String?> onCivilAssistanceTypeChanged;
  final ValueChanged<String?> onDisabilityLevelChanged;
  final ValueChanged<String?> onDisabilityTypeChanged;
  final ValueChanged<String?> onSpecificIdentityChanged;
  final ValueChanged<PersonAgeOperator?> onAgeOperatorChanged;
  final ValueChanged<Set<String>> onTagIdsChanged;
  final ValueChanged<_PeopleHouseholdSelection> onHouseholdSelectionChanged;
  final ValueChanged<bool?> onHouseholdHeadChanged;
  final VoidCallback onSearch;
  final VoidCallback onClear;
  final void Function(_PeopleFilterField field, [String? tagId])
  onRemoveApplied;

  @override
  State<_PeopleFilterPanel> createState() => _PeopleFilterPanelState();
}

class _PeopleFilterPanelState extends State<_PeopleFilterPanel> {
  bool _showMore = false;

  bool get _hasDraftFilters =>
      widget.keywordController.text.trim().isNotEmpty ||
      widget.villageId != null ||
      widget.gender != null ||
      widget.populationStatus != null ||
      widget.residenceStatus != null ||
      widget.employmentStatus != null ||
      widget.educationLevel != null ||
      widget.maritalStatus != null ||
      widget.ethnicity != null ||
      widget.politicalStatus != null ||
      widget.civilAssistanceType != null ||
      widget.disabilityLevel != null ||
      widget.disabilityType != null ||
      widget.specificIdentity != null ||
      widget.ageOperator != null ||
      widget.tagIds.isNotEmpty ||
      widget.householdSelection != _PeopleHouseholdSelection.any ||
      widget.isHouseholdHead != null;

  bool get _hasPendingChanges {
    final keyword = widget.keywordController.text.trim();
    final ageValueText = widget.ageValueController.text.trim();
    final ageUpperValueText = widget.ageUpperValueController.text.trim();
    final query = widget.appliedQuery;
    return (keyword.isEmpty ? null : keyword) != query.keyword ||
        widget.villageId != query.villageId ||
        widget.gender != query.gender ||
        widget.populationStatus != query.populationStatus ||
        widget.residenceStatus != query.residenceStatus ||
        widget.employmentStatus != query.employmentStatus ||
        widget.educationLevel != query.educationLevel ||
        widget.maritalStatus != query.maritalStatus ||
        widget.ethnicity != query.ethnicity ||
        widget.politicalStatus != query.politicalStatus ||
        widget.civilAssistanceType != query.civilAssistanceType ||
        widget.disabilityLevel != query.disabilityLevel ||
        widget.disabilityType != query.disabilityType ||
        widget.specificIdentity != query.specificIdentity ||
        widget.ageOperator != query.ageFilter?.operator ||
        ageValueText != (query.ageFilter?.value?.toString() ?? '') ||
        ageUpperValueText != (query.ageFilter?.upperValue?.toString() ?? '') ||
        !(_sameStringSet(widget.tagIds, query.tagIds)) ||
        widget.householdSelection != _householdSelectionFor(query) ||
        widget.isHouseholdHead != query.isHouseholdHead;
  }

  int get _appliedFilterCount {
    final query = widget.appliedQuery;
    return [
      query.keyword != null,
      query.villageId != null,
      query.gender != null,
      query.populationStatus != null,
      query.residenceStatus != null,
      query.employmentStatus != null,
      query.educationLevel != null,
      query.maritalStatus != null,
      query.ethnicity != null,
      query.politicalStatus != null,
      query.civilAssistanceType != null,
      query.disabilityLevel != null,
      query.disabilityType != null,
      query.specificIdentity != null,
      query.ageFilter != null || query.minAge != null || query.maxAge != null,
      ...query.tagIds.map((_) => true),
      query.withoutHouseholdOnly || query.inHouseholdOnly,
      query.isHouseholdHead != null,
    ].where((active) => active).length;
  }

  _PeopleHouseholdSelection _householdSelectionFor(PeopleListQuery query) {
    if (query.withoutHouseholdOnly) {
      return _PeopleHouseholdSelection.withoutHousehold;
    }
    if (query.inHouseholdOnly) return _PeopleHouseholdSelection.inHousehold;
    return _PeopleHouseholdSelection.any;
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(8),
      ),
      foregroundDecoration: BoxDecoration(
        border: Border.all(color: colorScheme.outlineVariant),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    color: colorScheme.primaryContainer,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Icon(
                    Icons.manage_search_rounded,
                    size: 19,
                    color: colorScheme.onPrimaryContainer,
                  ),
                ),
                const SizedBox(width: 10),
                Text(
                  '查找人员',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    color: const Color(0xFF25352B),
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0,
                  ),
                ),
                if (_hasPendingChanges) ...[
                  const SizedBox(width: 10),
                  const _PendingFilterBadge(),
                ],
                const Spacer(),
                if (_appliedFilterCount > 0)
                  _FilterCountBadge(count: _appliedFilterCount),
              ],
            ),
            const SizedBox(height: 14),
            Wrap(
              spacing: 12,
              runSpacing: 12,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                SizedBox(
                  width: 360,
                  child: TextField(
                    controller: widget.keywordController,
                    textInputAction: TextInputAction.search,
                    decoration: const InputDecoration(
                      labelText: '姓名/曾用名/身份证/手机号/户号',
                      prefixIcon: Icon(Icons.search_rounded),
                    ),
                    onChanged: (_) => setState(() {}),
                    onSubmitted: (_) => widget.onSearch(),
                  ),
                ),
                _VillageFilterField(
                  villages: widget.villages,
                  villageId: widget.villageId,
                  onChanged: widget.onVillageChanged,
                ),
                _PopulationStatusField(
                  value: widget.populationStatus,
                  onChanged: widget.onPopulationStatusChanged,
                ),
                SizedBox(
                  width: 108,
                  height: 48,
                  child: FilledButton.icon(
                    onPressed: widget.onSearch,
                    icon: const Icon(Icons.search_rounded, size: 18),
                    label: const Text('查询'),
                  ),
                ),
                SizedBox(
                  height: 48,
                  child: OutlinedButton.icon(
                    onPressed: () => setState(() => _showMore = !_showMore),
                    icon: Icon(
                      _showMore
                          ? Icons.expand_less_rounded
                          : Icons.tune_rounded,
                      size: 18,
                    ),
                    label: Text(_showMore ? '收起条件' : '更多条件'),
                  ),
                ),
                if (_hasDraftFilters || widget.appliedQuery.hasFilters)
                  SizedBox(
                    height: 48,
                    child: TextButton.icon(
                      onPressed: widget.onClear,
                      icon: const Icon(Icons.filter_alt_off_rounded, size: 18),
                      label: const Text('重置'),
                    ),
                  ),
              ],
            ),
            AnimatedCrossFade(
              duration: const Duration(milliseconds: 180),
              crossFadeState: _showMore
                  ? CrossFadeState.showSecond
                  : CrossFadeState.showFirst,
              firstChild: const SizedBox(width: double.infinity),
              secondChild: Padding(
                padding: const EdgeInsets.only(top: 14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Divider(height: 1, color: colorScheme.outlineVariant),
                    const SizedBox(height: 14),
                    _AdvancedFilterGroup(
                      icon: Icons.badge_outlined,
                      title: '基础身份',
                      children: [
                        _GenderFilterField(
                          value: widget.gender,
                          onChanged: widget.onGenderChanged,
                        ),
                        _AgeFilterField(
                          operator: widget.ageOperator,
                          valueController: widget.ageValueController,
                          upperValueController: widget.ageUpperValueController,
                          onOperatorChanged: widget.onAgeOperatorChanged,
                          onChanged: () => setState(() {}),
                          onSubmitted: widget.onSearch,
                        ),
                        _StringOptionFilterField(
                          label: '民族',
                          width: 150,
                          value: widget.ethnicity,
                          options: PersonOptions.ethnicityOptions,
                          onChanged: widget.onEthnicityChanged,
                        ),
                        _OptionFilterField(
                          label: '文化程度',
                          width: 150,
                          value: widget.educationLevel,
                          options: PersonOptions.educationLevels,
                          onChanged: widget.onEducationLevelChanged,
                        ),
                        _OptionFilterField(
                          label: '婚姻状况',
                          width: 150,
                          value: widget.maritalStatus,
                          options: PersonOptions.maritalStatuses,
                          onChanged: widget.onMaritalStatusChanged,
                        ),
                        _StringOptionFilterField(
                          label: '政治面貌',
                          width: 170,
                          value: widget.politicalStatus,
                          options: PersonOptions.politicalStatuses,
                          onChanged: widget.onPoliticalStatusChanged,
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    _AdvancedFilterGroup(
                      icon: Icons.assignment_ind_outlined,
                      title: '所属与状态',
                      children: [
                        _OptionFilterField(
                          label: '居住状态',
                          width: 160,
                          value: widget.residenceStatus,
                          options: PersonOptions.residenceStatuses,
                          onChanged: widget.onResidenceStatusChanged,
                        ),
                        _OptionFilterField(
                          label: '就业状态',
                          width: 160,
                          value: widget.employmentStatus,
                          options: PersonOptions.employmentStatuses,
                          onChanged: widget.onEmploymentStatusChanged,
                        ),
                        _HouseholdSelectionField(
                          value: widget.householdSelection,
                          onChanged: widget.onHouseholdSelectionChanged,
                        ),
                        _BooleanFilterField(
                          label: '家庭角色',
                          positiveLabel: '户主',
                          negativeLabel: '非户主',
                          value: widget.isHouseholdHead,
                          onChanged: widget.onHouseholdHeadChanged,
                        ),
                        _TagFilterButton(
                          tags: widget.tags,
                          selectedTagIds: widget.tagIds,
                          onChanged: widget.onTagIdsChanged,
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    _AdvancedFilterGroup(
                      icon: Icons.diversity_1_outlined,
                      title: '特殊群体',
                      children: [
                        _OptionFilterField(
                          label: '民政救助类型',
                          width: 180,
                          value: widget.civilAssistanceType,
                          options: PersonOptions.civilAssistanceTypes,
                          onChanged: widget.onCivilAssistanceTypeChanged,
                        ),
                        _OptionFilterField(
                          label: '残疾等级',
                          width: 150,
                          value: widget.disabilityLevel,
                          options: PersonOptions.disabilityLevels,
                          onChanged: widget.onDisabilityLevelChanged,
                        ),
                        _OptionFilterField(
                          label: '残疾类型',
                          width: 150,
                          value: widget.disabilityType,
                          options: PersonOptions.disabilityTypes,
                          onChanged: widget.onDisabilityTypeChanged,
                        ),
                        _OptionFilterField(
                          label: '特定身份',
                          width: 176,
                          value: widget.specificIdentity,
                          options: PersonOptions.specificIdentities,
                          onChanged: widget.onSpecificIdentityChanged,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            if (widget.appliedQuery.hasFilters) ...[
              const SizedBox(height: 16),
              Divider(height: 1, color: colorScheme.outlineVariant),
              const SizedBox(height: 12),
              _AppliedPeopleFilters(
                query: widget.appliedQuery,
                villages: widget.villages,
                tags: widget.tags,
                count: _appliedFilterCount,
                onRemove: widget.onRemoveApplied,
                onClear: widget.onClear,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _FilterCountBadge extends StatelessWidget {
  const _FilterCountBadge({required this.count});

  final int count;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: colorScheme.primaryContainer,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        child: Text(
          '已应用 $count 项',
          style: Theme.of(context).textTheme.labelSmall?.copyWith(
            color: colorScheme.onPrimaryContainer,
            fontWeight: FontWeight.w700,
            letterSpacing: 0,
          ),
        ),
      ),
    );
  }
}

class _PendingFilterBadge extends StatelessWidget {
  const _PendingFilterBadge();

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: colorScheme.secondaryContainer,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        child: Text(
          '条件待查询',
          style: Theme.of(context).textTheme.labelSmall?.copyWith(
            color: colorScheme.onSecondaryContainer,
            fontWeight: FontWeight.w700,
            letterSpacing: 0,
          ),
        ),
      ),
    );
  }
}

class _AdvancedFilterGroup extends StatelessWidget {
  const _AdvancedFilterGroup({
    required this.icon,
    required this.title,
    required this.children,
  });

  final IconData icon;
  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Icon(icon, size: 18, color: colorScheme.primary),
            const SizedBox(width: 7),
            Text(
              title,
              style: Theme.of(context).textTheme.labelLarge?.copyWith(
                color: const Color(0xFF25352B),
                fontWeight: FontWeight.w800,
                letterSpacing: 0,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(child: Divider(color: colorScheme.outlineVariant)),
          ],
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 12,
          runSpacing: 12,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: children,
        ),
      ],
    );
  }
}

class _AppliedPeopleFilters extends StatelessWidget {
  const _AppliedPeopleFilters({
    required this.query,
    required this.villages,
    required this.tags,
    required this.count,
    required this.onRemove,
    required this.onClear,
  });

  final PeopleListQuery query;
  final AsyncValue<List<VillageOption>> villages;
  final AsyncValue<List<TagItem>> tags;
  final int count;
  final void Function(_PeopleFilterField field, [String? tagId]) onRemove;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final chips = <Widget>[];

    void addChip(String label, _PeopleFilterField field, [String? tagId]) {
      chips.add(
        _AppliedFilterItem(
          label: label,
          onRemove: () => onRemove(field, tagId),
        ),
      );
    }

    if (query.keyword case final String keyword) {
      addChip('关键词：$keyword', _PeopleFilterField.keyword);
    }
    if (query.villageId case final String villageId) {
      addChip('所属村：${_villageName(villageId)}', _PeopleFilterField.village);
    }
    if (query.populationStatus case final String status) {
      addChip(
        '人口状态：${PersonOptions.populationStatusLabel(status)}',
        _PeopleFilterField.populationStatus,
      );
    }
    if (query.gender case final String gender) {
      addChip('性别：$gender', _PeopleFilterField.gender);
    }
    if (query.ageFilter case final PersonAgeFilter ageFilter) {
      addChip('年龄：${_ageFilterLabel(ageFilter)}', _PeopleFilterField.age);
    } else if (query.minAge != null || query.maxAge != null) {
      final ageLabel = switch ((query.minAge, query.maxAge)) {
        (final int min, final int max) => '$min-$max 岁',
        (final int min, null) => '$min 岁及以上',
        (null, final int max) => '$max 岁及以下',
        _ => '',
      };
      addChip('年龄：$ageLabel', _PeopleFilterField.age);
    }
    if (query.residenceStatus case final String status) {
      addChip(
        '居住状态：${PersonOptions.residenceStatusLabel(status)}',
        _PeopleFilterField.residenceStatus,
      );
    }
    if (query.employmentStatus case final String status) {
      addChip(
        '就业状态：${PersonOptions.employmentStatusLabel(status)}',
        _PeopleFilterField.employmentStatus,
      );
    }
    if (query.educationLevel case final String level) {
      addChip(
        '文化程度：${PersonOptions.educationLevelLabel(level)}',
        _PeopleFilterField.educationLevel,
      );
    }
    if (query.maritalStatus case final String status) {
      addChip(
        '婚姻状况：${PersonOptions.maritalStatusLabel(status)}',
        _PeopleFilterField.maritalStatus,
      );
    }
    if (query.ethnicity case final String ethnicity) {
      addChip('民族：$ethnicity', _PeopleFilterField.ethnicity);
    }
    if (query.politicalStatus case final String status) {
      addChip('政治面貌：$status', _PeopleFilterField.politicalStatus);
    }
    if (query.civilAssistanceType case final String type) {
      addChip(
        '民政救助：${PersonOptions.civilAssistanceTypeLabel(type)}',
        _PeopleFilterField.civilAssistanceType,
      );
    }
    if (query.disabilityLevel case final String level) {
      addChip(
        '残疾等级：${PersonOptions.disabilityLevelLabel(level)}',
        _PeopleFilterField.disabilityLevel,
      );
    }
    if (query.disabilityType case final String type) {
      addChip(
        '残疾类型：${PersonOptions.disabilityTypeLabel(type)}',
        _PeopleFilterField.disabilityType,
      );
    }
    if (query.specificIdentity case final String identity) {
      addChip(
        '特定身份：${PersonOptions.specificIdentityLabel(identity)}',
        _PeopleFilterField.specificIdentity,
      );
    }
    for (final tagId in query.tagIds.toList()..sort()) {
      addChip('标签：${_tagName(tagId)}', _PeopleFilterField.tag, tagId);
    }
    if (query.withoutHouseholdOnly) {
      addChip('家庭归属：未加入家庭', _PeopleFilterField.household);
    } else if (query.inHouseholdOnly) {
      addChip('家庭归属：已加入家庭', _PeopleFilterField.household);
    }
    if (query.isHouseholdHead case final bool value) {
      addChip('家庭角色：${value ? '户主' : '非户主'}', _PeopleFilterField.householdHead);
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Wrap(
                spacing: 8,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.filter_alt_outlined,
                        size: 17,
                        color: Theme.of(context).colorScheme.primary,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        '已应用条件',
                        style: Theme.of(context).textTheme.labelLarge?.copyWith(
                          color: const Color(0xFF25352B),
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0,
                        ),
                      ),
                    ],
                  ),
                  Text(
                    '共 $count 项',
                    style: Theme.of(context).textTheme.labelMedium?.copyWith(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                      fontWeight: FontWeight.w500,
                      letterSpacing: 0,
                    ),
                  ),
                ],
              ),
            ),
            TextButton.icon(
              onPressed: onClear,
              style: TextButton.styleFrom(
                minimumSize: const Size(0, 32),
                padding: const EdgeInsets.symmetric(horizontal: 8),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              icon: const Icon(Icons.clear_all_rounded, size: 17),
              label: const Text('清空全部'),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: chips,
        ),
      ],
    );
  }

  String _villageName(String villageId) {
    for (final village in villages.valueOrNull ?? const <VillageOption>[]) {
      if (village.id == villageId) return village.name;
    }
    return villageId;
  }

  String _tagName(String tagId) {
    for (final tag in tags.valueOrNull ?? const <TagItem>[]) {
      if (tag.id == tagId) return tag.name;
    }
    return tagId;
  }

  String _ageFilterLabel(PersonAgeFilter filter) {
    final value = filter.value;
    return switch (filter.operator) {
      PersonAgeOperator.lessThan => '小于 $value 岁',
      PersonAgeOperator.lessThanOrEqual => '小于等于 $value 岁',
      PersonAgeOperator.equal => '等于 $value 岁',
      PersonAgeOperator.greaterThanOrEqual => '大于等于 $value 岁',
      PersonAgeOperator.greaterThan => '大于 $value 岁',
      PersonAgeOperator.range => '$value-${filter.upperValue} 岁',
    };
  }
}

class _AppliedFilterItem extends StatelessWidget {
  const _AppliedFilterItem({required this.label, required this.onRemove});

  final String label;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final separatorIndex = label.indexOf('：');
    final fieldName = separatorIndex == -1
        ? ''
        : label.substring(0, separatorIndex);
    final value = separatorIndex == -1
        ? label
        : label.substring(separatorIndex + 1);

    return Material(
      color: colorScheme.surfaceContainer,
      borderRadius: BorderRadius.circular(6),
      clipBehavior: Clip.antiAlias,
      child: SizedBox(
        height: 32,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.only(left: 10, right: 2),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 240),
                child: Text.rich(
                  TextSpan(
                    children: [
                      if (fieldName.isNotEmpty)
                        TextSpan(
                          text: '$fieldName  ',
                          style: TextStyle(
                            color: colorScheme.onSurfaceVariant,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      TextSpan(
                        text: value,
                        style: TextStyle(
                          color: colorScheme.onSurface,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelMedium?.copyWith(
                    letterSpacing: 0,
                  ),
                ),
              ),
            ),
            Semantics(
              button: true,
              label: '移除$label',
              child: Material(
                color: Colors.transparent,
                borderRadius: BorderRadius.circular(6),
                clipBehavior: Clip.antiAlias,
                child: IconButton(
                  onPressed: onRemove,
                  icon: const Icon(Icons.close_rounded),
                  iconSize: 15,
                  color: colorScheme.onSurfaceVariant,
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints.tightFor(
                    width: 30,
                    height: 30,
                  ),
                  style: IconButton.styleFrom(
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    hoverColor: colorScheme.primary.withValues(alpha: 0.08),
                    highlightColor: colorScheme.primary.withValues(alpha: 0.12),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 1),
          ],
        ),
      ),
    );
  }
}

class _VillageFilterField extends StatelessWidget {
  const _VillageFilterField({
    required this.villages,
    required this.villageId,
    required this.onChanged,
  });

  static const _allVillageValue = '__all_villages__';

  final AsyncValue<List<VillageOption>> villages;
  final String? villageId;
  final ValueChanged<String?> onChanged;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 190,
      child: villages.when(
        data: (items) {
          final selectedValue = items.any((item) => item.id == villageId)
              ? villageId!
              : _allVillageValue;
          return DropdownButtonFormField<String>(
            key: ValueKey('people-village-${villageId ?? 'all'}'),
            initialValue: selectedValue,
            isExpanded: true,
            decoration: const InputDecoration(labelText: '所属村'),
            items: [
              const DropdownMenuItem(
                value: _allVillageValue,
                child: Text('全部村'),
              ),
              for (final village in items)
                DropdownMenuItem(
                  value: village.id,
                  child: Text(
                    village.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
            ],
            onChanged: (value) => onChanged(
              value == null || value == _allVillageValue ? null : value,
            ),
          );
        },
        loading: () => const TextField(
          enabled: false,
          decoration: InputDecoration(labelText: '所属村', hintText: '载入中'),
        ),
        error: (error, stackTrace) => const TextField(
          enabled: false,
          decoration: InputDecoration(labelText: '所属村', hintText: '读取失败'),
        ),
      ),
    );
  }
}

class _PopulationStatusField extends StatelessWidget {
  const _PopulationStatusField({required this.value, required this.onChanged});

  static const _allStatusValue = '__all_statuses__';

  final String? value;
  final ValueChanged<String?> onChanged;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 150,
      child: DropdownButtonFormField<String>(
        key: ValueKey('people-population-status-${value ?? 'all'}'),
        initialValue: value ?? _allStatusValue,
        isExpanded: true,
        decoration: const InputDecoration(labelText: '人口状态'),
        items: [
          const DropdownMenuItem(value: _allStatusValue, child: Text('全部')),
          for (final option in PersonOptions.populationStatuses)
            DropdownMenuItem(
              value: option.code,
              child: Text(
                option.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
        ],
        onChanged: (selected) => onChanged(
          selected == null || selected == _allStatusValue ? null : selected,
        ),
      ),
    );
  }
}

class _GenderFilterField extends StatelessWidget {
  const _GenderFilterField({required this.value, required this.onChanged});

  static const _allGenderValue = '__all_genders__';

  final String? value;
  final ValueChanged<String?> onChanged;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 128,
      child: DropdownButtonFormField<String>(
        key: ValueKey('people-gender-${value ?? 'all'}'),
        initialValue: value ?? _allGenderValue,
        isExpanded: true,
        decoration: const InputDecoration(labelText: '性别'),
        items: [
          const DropdownMenuItem(value: _allGenderValue, child: Text('全部')),
          for (final option in PersonOptions.genders)
            DropdownMenuItem(value: option.code, child: Text(option.label)),
        ],
        onChanged: (selected) => onChanged(
          selected == null || selected == _allGenderValue ? null : selected,
        ),
      ),
    );
  }
}

class _AgeFilterField extends StatelessWidget {
  const _AgeFilterField({
    required this.operator,
    required this.valueController,
    required this.upperValueController,
    required this.onOperatorChanged,
    required this.onChanged,
    required this.onSubmitted,
  });

  static const _allOperatorValue = '__all_age_operators__';

  final PersonAgeOperator? operator;
  final TextEditingController valueController;
  final TextEditingController upperValueController;
  final ValueChanged<PersonAgeOperator?> onOperatorChanged;
  final VoidCallback onChanged;
  final VoidCallback onSubmitted;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          width: 156,
          child: DropdownButtonFormField<String>(
            key: ValueKey('people-age-operator-${operator?.name ?? 'all'}'),
            initialValue: operator?.name ?? _allOperatorValue,
            isExpanded: true,
            decoration: const InputDecoration(labelText: '年龄条件'),
            items: [
              const DropdownMenuItem(
                value: _allOperatorValue,
                child: Text('不限'),
              ),
              for (final item in PersonAgeOperator.values)
                DropdownMenuItem(
                  value: item.name,
                  child: Text(
                    _operatorLabel(item),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
            ],
            onChanged: (selected) {
              if (selected == null || selected == _allOperatorValue) {
                onOperatorChanged(null);
                return;
              }
              onOperatorChanged(
                PersonAgeOperator.values.firstWhere(
                  (item) => item.name == selected,
                ),
              );
            },
          ),
        ),
        if (_requiresValue) ...[
          const SizedBox(width: 8),
          SizedBox(
            width: 104,
            child: TextField(
              controller: valueController,
              keyboardType: TextInputType.number,
              textInputAction: _requiresUpperValue
                  ? TextInputAction.next
                  : TextInputAction.search,
              decoration: InputDecoration(
                labelText: _requiresUpperValue ? '起始' : '年龄',
                suffixText: '岁',
              ),
              onChanged: (_) => onChanged(),
              onSubmitted: _requiresUpperValue ? null : (_) => onSubmitted(),
            ),
          ),
        ],
        if (_requiresUpperValue) ...[
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 8),
            child: Text('至'),
          ),
          SizedBox(
            width: 104,
            child: TextField(
              controller: upperValueController,
              keyboardType: TextInputType.number,
              textInputAction: TextInputAction.search,
              decoration: const InputDecoration(
                labelText: '结束',
                suffixText: '岁',
              ),
              onChanged: (_) => onChanged(),
              onSubmitted: (_) => onSubmitted(),
            ),
          ),
        ],
      ],
    );
  }

  bool get _requiresValue => operator != null;

  bool get _requiresUpperValue => operator == PersonAgeOperator.range;

  static String _operatorLabel(PersonAgeOperator operator) {
    return switch (operator) {
      PersonAgeOperator.lessThan => '小于',
      PersonAgeOperator.lessThanOrEqual => '小于等于',
      PersonAgeOperator.equal => '等于',
      PersonAgeOperator.greaterThanOrEqual => '大于等于',
      PersonAgeOperator.greaterThan => '大于',
      PersonAgeOperator.range => '区间（含边界）',
    };
  }
}

class _StringOptionFilterField extends StatelessWidget {
  const _StringOptionFilterField({
    required this.label,
    required this.width,
    required this.value,
    required this.options,
    required this.onChanged,
  });

  static const _allOptionValue = '__all_string_options__';

  final String label;
  final double width;
  final String? value;
  final List<String> options;
  final ValueChanged<String?> onChanged;

  @override
  Widget build(BuildContext context) {
    final selected = value == null ? _allOptionValue : value!;
    final values = <String>{...options};
    if (value != null) values.add(value!);
    return SizedBox(
      width: width,
      child: DropdownButtonFormField<String>(
        key: ValueKey('people-$label-${value ?? 'all'}'),
        initialValue: selected,
        isExpanded: true,
        decoration: InputDecoration(labelText: label),
        items: [
          const DropdownMenuItem(value: _allOptionValue, child: Text('全部')),
          for (final option in values)
            DropdownMenuItem(
              value: option,
              child: Text(option, maxLines: 1, overflow: TextOverflow.ellipsis),
            ),
        ],
        onChanged: (selected) => onChanged(
          selected == null || selected == _allOptionValue ? null : selected,
        ),
      ),
    );
  }
}

class _BooleanFilterField extends StatelessWidget {
  const _BooleanFilterField({
    required this.label,
    required this.positiveLabel,
    required this.negativeLabel,
    required this.value,
    required this.onChanged,
  });

  static const _allValue = 'all';
  static const _positiveValue = 'positive';
  static const _negativeValue = 'negative';

  final String label;
  final String positiveLabel;
  final String negativeLabel;
  final bool? value;
  final ValueChanged<bool?> onChanged;

  @override
  Widget build(BuildContext context) {
    final selected = value == null
        ? _allValue
        : value!
        ? _positiveValue
        : _negativeValue;
    return SizedBox(
      width: 150,
      child: DropdownButtonFormField<String>(
        key: ValueKey('people-$label-$selected'),
        initialValue: selected,
        isExpanded: true,
        decoration: InputDecoration(labelText: label),
        items: [
          const DropdownMenuItem(value: _allValue, child: Text('不限')),
          DropdownMenuItem(value: _positiveValue, child: Text(positiveLabel)),
          DropdownMenuItem(value: _negativeValue, child: Text(negativeLabel)),
        ],
        onChanged: (selected) => onChanged(switch (selected) {
          _positiveValue => true,
          _negativeValue => false,
          _ => null,
        }),
      ),
    );
  }
}

class _HouseholdSelectionField extends StatelessWidget {
  const _HouseholdSelectionField({
    required this.value,
    required this.onChanged,
  });

  final _PeopleHouseholdSelection value;
  final ValueChanged<_PeopleHouseholdSelection> onChanged;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 150,
      child: DropdownButtonFormField<_PeopleHouseholdSelection>(
        key: ValueKey('people-household-${value.name}'),
        initialValue: value,
        isExpanded: true,
        decoration: const InputDecoration(labelText: '家庭归属'),
        items: const [
          DropdownMenuItem(
            value: _PeopleHouseholdSelection.any,
            child: Text('不限'),
          ),
          DropdownMenuItem(
            value: _PeopleHouseholdSelection.inHousehold,
            child: Text('已加入家庭'),
          ),
          DropdownMenuItem(
            value: _PeopleHouseholdSelection.withoutHousehold,
            child: Text('未加入家庭'),
          ),
        ],
        onChanged: (selected) {
          if (selected != null) onChanged(selected);
        },
      ),
    );
  }
}

class _TagFilterButton extends StatelessWidget {
  const _TagFilterButton({
    required this.tags,
    required this.selectedTagIds,
    required this.onChanged,
  });

  final AsyncValue<List<TagItem>> tags;
  final Set<String> selectedTagIds;
  final ValueChanged<Set<String>> onChanged;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 168,
      height: 48,
      child: tags.when(
        data: (items) => OutlinedButton.icon(
          onPressed: items.isEmpty ? null : () => _openPicker(context, items),
          icon: const Icon(Icons.sell_outlined),
          label: Text(
            selectedTagIds.isEmpty ? '人员标签' : '人员标签 (${selectedTagIds.length})',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        loading: () =>
            const OutlinedButton(onPressed: null, child: Text('标签载入中')),
        error: (error, stackTrace) =>
            const OutlinedButton(onPressed: null, child: Text('标签读取失败')),
      ),
    );
  }

  Future<void> _openPicker(BuildContext context, List<TagItem> items) async {
    final result = await showDialog<Set<String>>(
      context: context,
      builder: (context) =>
          _TagPickerDialog(tags: items, initialSelection: selectedTagIds),
    );
    if (result != null) onChanged(result);
  }
}

class _TagPickerDialog extends StatefulWidget {
  const _TagPickerDialog({required this.tags, required this.initialSelection});

  final List<TagItem> tags;
  final Set<String> initialSelection;

  @override
  State<_TagPickerDialog> createState() => _TagPickerDialogState();
}

class _TagPickerDialogState extends State<_TagPickerDialog> {
  final _searchController = TextEditingController();
  late Set<String> _selection;

  @override
  void initState() {
    super.initState();
    _selection = {...widget.initialSelection};
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final keyword = _searchController.text.trim().toLowerCase();
    final visibleTags = widget.tags.where((tag) {
      return keyword.isEmpty ||
          tag.name.toLowerCase().contains(keyword) ||
          tag.category.toLowerCase().contains(keyword);
    }).toList();
    final grouped = <String, List<TagItem>>{};
    for (final tag in visibleTags) {
      grouped.putIfAbsent(tag.category, () => <TagItem>[]).add(tag);
    }

    return AlertDialog(
      title: const Text('选择人员标签'),
      content: SizedBox(
        width: 460,
        height: 480,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              controller: _searchController,
              autofocus: true,
              decoration: const InputDecoration(
                hintText: '搜索标签或分类',
                prefixIcon: Icon(Icons.search_rounded),
              ),
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 12),
            Expanded(
              child: visibleTags.isEmpty
                  ? const Center(child: Text('没有匹配标签'))
                  : ListView(
                      children: [
                        for (final entry in grouped.entries) ...[
                          Padding(
                            padding: const EdgeInsets.fromLTRB(8, 10, 8, 4),
                            child: Text(
                              entry.key,
                              style: Theme.of(context).textTheme.labelMedium
                                  ?.copyWith(fontWeight: FontWeight.w800),
                            ),
                          ),
                          for (final tag in entry.value)
                            CheckboxListTile(
                              dense: true,
                              controlAffinity: ListTileControlAffinity.leading,
                              value: _selection.contains(tag.id),
                              title: Text(tag.name),
                              onChanged: (selected) => setState(() {
                                if (selected ?? false) {
                                  _selection.add(tag.id);
                                } else {
                                  _selection.remove(tag.id);
                                }
                              }),
                            ),
                        ],
                      ],
                    ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _selection.isEmpty
              ? null
              : () => setState(() => _selection.clear()),
          child: const Text('清空'),
        ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('取消'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(_selection),
          child: const Text('确定'),
        ),
      ],
    );
  }
}

class _OptionFilterField extends StatelessWidget {
  const _OptionFilterField({
    required this.label,
    required this.width,
    required this.value,
    required this.options,
    required this.onChanged,
  });

  static const _allOptionValue = '__all_options__';

  final String label;
  final double width;
  final String? value;
  final List<PersonOption> options;
  final ValueChanged<String?> onChanged;

  @override
  Widget build(BuildContext context) {
    final selected = options.any((option) => option.code == value)
        ? value!
        : _allOptionValue;
    return SizedBox(
      width: width,
      child: DropdownButtonFormField<String>(
        key: ValueKey('people-$label-${value ?? 'all'}'),
        initialValue: selected,
        isExpanded: true,
        decoration: InputDecoration(labelText: label),
        items: [
          const DropdownMenuItem(value: _allOptionValue, child: Text('全部')),
          for (final option in options)
            DropdownMenuItem(
              value: option.code,
              child: Text(
                option.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
        ],
        onChanged: (selected) => onChanged(
          selected == null || selected == _allOptionValue ? null : selected,
        ),
      ),
    );
  }
}

class _PeopleResultPanel extends StatelessWidget {
  const _PeopleResultPanel({
    required this.result,
    required this.onPreviousPage,
    required this.onNextPage,
    required this.onOpenPerson,
  });

  final PeopleListResult result;
  final VoidCallback? onPreviousPage;
  final VoidCallback? onNextPage;
  final ValueChanged<String> onOpenPerson;

  static const int _informationColumnCount = 7;
  static const double _minimumInformationColumnWidth = 116;
  static const double _operationColumnWidth = 48;
  static const double _tableHorizontalMargin = 10;
  static const double _tableColumnSpacing = 14;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(8),
      ),
      foregroundDecoration: BoxDecoration(
        border: Border.all(color: colorScheme.outlineVariant),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 13, 16, 11),
            child: Text(
              _resultSummary(result),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.titleSmall?.copyWith(
                color: const Color(0xFF25352B),
                fontWeight: FontWeight.w800,
                letterSpacing: 0,
              ),
            ),
          ),
          Divider(height: 1, color: colorScheme.outlineVariant),
          if (result.items.isEmpty)
            _PeopleEmptyState(hasFilters: result.query.hasFilters)
          else
            LayoutBuilder(
              builder: (context, constraints) {
                final minimumTableWidth =
                    _informationColumnCount * _minimumInformationColumnWidth +
                    _operationColumnWidth +
                    _tableHorizontalMargin * 2 +
                    _tableColumnSpacing * _informationColumnCount;
                final availableWidth = constraints.maxWidth.isFinite
                    ? constraints.maxWidth
                    : minimumTableWidth;
                final tableWidth = availableWidth < minimumTableWidth
                    ? minimumTableWidth
                    : availableWidth;
                final informationColumnWidth =
                    (tableWidth -
                        _operationColumnWidth -
                        _tableHorizontalMargin * 2 -
                        _tableColumnSpacing * _informationColumnCount) /
                    _informationColumnCount;

                return SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: SizedBox(
                    width: tableWidth,
                    child: DataTable(
                      headingRowHeight: 38,
                      dataRowMinHeight: 58,
                      dataRowMaxHeight: 68,
                      horizontalMargin: _tableHorizontalMargin,
                      columnSpacing: _tableColumnSpacing,
                      dividerThickness: 0,
                      showCheckboxColumn: false,
                      headingRowColor: WidgetStateProperty.all(
                        const Color(0xFFF0F4EE),
                      ),
                      border: const TableBorder(
                        horizontalInside: BorderSide(
                          color: Color(0xFFE4E9E2),
                          width: 0.8,
                        ),
                      ),
                      columns: const [
                        DataColumn(label: _PeopleTableHeader('人员')),
                        DataColumn(label: _PeopleTableHeader('村 / 家庭')),
                        DataColumn(label: _PeopleTableHeader('人口 / 居住状态')),
                        DataColumn(
                          label: _PeopleTableHeader(
                            '当前情况',
                            helpSummary: '展示人员目前主要的学习或就业状态。',
                            helpDetails: ['学生：在校状态、文化程度', '其他人员：就业状态、劳动能力'],
                          ),
                        ),
                        DataColumn(
                          label: _PeopleTableHeader(
                            '重点标识',
                            helpSummary: '汇总需要重点关注的身份与情况。',
                            helpDetails: [
                              '政策关注：低保 / 特困',
                              '身份情况：残疾、特殊身份',
                              '扩展信息：人员自定义标签',
                            ],
                          ),
                        ),
                        DataColumn(label: _PeopleTableHeader('联系电话')),
                        DataColumn(label: _PeopleTableHeader('数据状态')),
                        DataColumn(
                          label: _PeopleTableHeader(
                            '操作',
                            width: _operationColumnWidth,
                            centered: true,
                          ),
                        ),
                      ],
                      rows: [
                        for (final person in result.items)
                          DataRow(
                            onSelectChanged: (_) => onOpenPerson(person.id),
                            mouseCursor: const WidgetStatePropertyAll(
                              SystemMouseCursors.click,
                            ),
                            color: WidgetStateProperty.resolveWith<Color?>((
                              states,
                            ) {
                              if (states.contains(WidgetState.hovered)) {
                                return const Color(0xFFE9F1E8);
                              }
                              return null;
                            }),
                            cells: [
                              DataCell(
                                _PersonIdentityCell(
                                  width: informationColumnWidth,
                                  name: person.name,
                                  gender: person.gender,
                                  age: _ageText(person),
                                ),
                              ),
                              DataCell(
                                _PeopleInfoCell(
                                  width: informationColumnWidth,
                                  primary: person.villageName,
                                  secondary: _householdText(person),
                                  secondaryTone: person.householdNo == null
                                      ? _PeopleCellTone.warning
                                      : _PeopleCellTone.muted,
                                ),
                              ),
                              DataCell(
                                _PopulationResidenceCell(
                                  width: informationColumnWidth,
                                  populationStatus: person.populationStatus,
                                  residenceStatus: person.residenceStatus,
                                ),
                              ),
                              DataCell(
                                _CurrentSituationCell(
                                  width: informationColumnWidth,
                                  employmentStatus: person.employmentStatus,
                                  schoolStatus: person.schoolStatus,
                                  educationLevel: person.educationLevel,
                                  workAbilityStatus: person.workAbilityStatus,
                                ),
                              ),
                              DataCell(
                                _FocusTagsCell(
                                  width: informationColumnWidth,
                                  labels: _focusLabels(person),
                                ),
                              ),
                              DataCell(
                                _PeopleInfoCell(
                                  width: informationColumnWidth,
                                  primary: _maskedPhone(person.contactPhone),
                                  secondary: _isBlank(person.contactPhone)
                                      ? '信息待补充'
                                      : null,
                                  tone: _isBlank(person.contactPhone)
                                      ? _PeopleCellTone.muted
                                      : _PeopleCellTone.neutral,
                                  tabular: true,
                                ),
                              ),
                              DataCell(
                                _DataStateCell(
                                  width: informationColumnWidth,
                                  person: person,
                                ),
                              ),
                              DataCell(
                                SizedBox(
                                  width: _operationColumnWidth,
                                  child: IconButton(
                                    tooltip: '查看档案',
                                    onPressed: () => onOpenPerson(person.id),
                                    style: IconButton.styleFrom(
                                      foregroundColor: const Color(0xFF486253),
                                      hoverColor: const Color(0xFFDDE9DC),
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(6),
                                      ),
                                    ),
                                    icon: const Icon(
                                      Icons.chevron_right_rounded,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                      ],
                    ),
                  ),
                );
              },
            ),
          if (result.hasPreviousPage || result.hasNextPage) ...[
            Divider(height: 1, color: colorScheme.outlineVariant),
            _PeoplePager(
              result: result,
              onPreviousPage: onPreviousPage,
              onNextPage: onNextPage,
            ),
          ],
        ],
      ),
    );
  }

  String _resultSummary(PeopleListResult result) {
    if (result.items.isEmpty) return '没有匹配人员';
    return '人员列表 · 本页 ${result.items.length} 人';
  }

  String _householdText(PersonSummary person) {
    final householdNo = person.householdNo;
    if (householdNo == null || householdNo.isEmpty) return '未入户';
    return person.isHouseholdHead ? '$householdNo · 户主' : householdNo;
  }

  String _maskedPhone(String? phone) {
    final normalized = phone?.trim();
    if (normalized == null || normalized.isEmpty) return '未登记';
    if (normalized.length == 11) {
      return '${normalized.substring(0, 3)}****${normalized.substring(7)}';
    }
    if (normalized.length > 7) {
      return '${normalized.substring(0, 3)}***${normalized.substring(normalized.length - 4)}';
    }
    if (normalized.length > 3) {
      return '${normalized.substring(0, 2)}***${normalized.substring(normalized.length - 1)}';
    }
    return '***';
  }

  String _ageText(PersonSummary person) {
    return PersonAgeRules.evaluate(
      birthDate: person.birthDate,
      idCardNo: person.idCardNo,
      deathDate: person.deathDate,
      populationStatus: person.populationStatus,
    ).displayText;
  }

  List<String> _focusLabels(PersonSummary person) {
    final specificIdentity = PersonOptions.normalizeSpecificIdentity(
      person.specificIdentity,
    );
    final civilAssistanceType = PersonOptions.normalizeCivilAssistanceType(
      person.civilAssistanceType,
    );
    final labels = <String>[
      if (civilAssistanceType != 'none')
        PersonOptions.civilAssistanceTypeLabel(civilAssistanceType),
      if (person.hasDisability) '残疾',
      if (specificIdentity != 'none')
        PersonOptions.specificIdentityLabel(specificIdentity)
      else ...[
        if (person.isLeftBehindChild) '留守儿童',
        if (person.isVeteran) '退役军人',
      ],
      ...?_splitTags(person.tagSummary),
    ];
    return labels.toSet().toList(growable: false);
  }

  List<String>? _splitTags(String? value) {
    final normalized = value?.trim();
    if (normalized == null || normalized.isEmpty) return null;
    return normalized
        .split('、')
        .map((item) => item.trim())
        .where((item) => item.isNotEmpty)
        .toList(growable: false);
  }

  bool _isBlank(String? value) {
    return value == null || value.trim().isEmpty;
  }
}

class _PeopleTableHeader extends StatelessWidget {
  const _PeopleTableHeader(
    this.label, {
    this.width,
    this.centered = false,
    this.helpSummary,
    this.helpDetails = const [],
  });

  final String label;
  final double? width;
  final bool centered;
  final String? helpSummary;
  final List<String> helpDetails;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: width,
      child: Padding(
        padding: centered ? EdgeInsets.zero : const EdgeInsets.only(left: 12),
        child: Align(
          alignment: centered ? Alignment.center : Alignment.centerLeft,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.labelMedium?.copyWith(
                    color: const Color(0xFF405548),
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0,
                  ),
                ),
              ),
              if (helpSummary case final String summary) ...[
                const SizedBox(width: 4),
                _PeopleHeaderHelp(
                  title: label,
                  summary: summary,
                  details: helpDetails,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _PeopleHeaderHelp extends StatelessWidget {
  const _PeopleHeaderHelp({
    required this.title,
    required this.summary,
    required this.details,
  });

  final String title;
  final String summary;
  final List<String> details;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      richMessage: TextSpan(
        style: Theme.of(context).textTheme.bodySmall?.copyWith(
          color: const Color(0xFFF7FAF7),
          height: 1.45,
          letterSpacing: 0,
        ),
        children: [
          TextSpan(
            text: title,
            style: const TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.w800,
              letterSpacing: 0,
            ),
          ),
          TextSpan(text: '\n$summary'),
          for (final detail in details)
            TextSpan(
              text: '\n· $detail',
              style: const TextStyle(color: Color(0xFFD9E5DC)),
            ),
        ],
      ),
      constraints: const BoxConstraints(minWidth: 220, maxWidth: 280),
      padding: const EdgeInsets.fromLTRB(12, 15, 12, 11),
      verticalOffset: 8,
      preferBelow: true,
      waitDuration: const Duration(milliseconds: 220),
      showDuration: const Duration(seconds: 8),
      textAlign: TextAlign.left,
      decoration: const ShapeDecoration(
        color: Color(0xFF25352B),
        shape: _PeopleHeaderHelpBorder(),
        shadows: [
          BoxShadow(
            color: Color(0x33000000),
            blurRadius: 10,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: const Icon(
        Icons.info_outline_rounded,
        size: 16,
        color: Color(0xFF718077),
      ),
    );
  }
}

class _PeopleHeaderHelpBorder extends ShapeBorder {
  const _PeopleHeaderHelpBorder();

  static const _arrowHeight = 7.0;
  static const _arrowHalfWidth = 7.0;
  static const _radius = 6.0;

  @override
  EdgeInsetsGeometry get dimensions => const EdgeInsets.only(top: _arrowHeight);

  @override
  Path getInnerPath(Rect rect, {TextDirection? textDirection}) {
    return Path()..addRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTRB(
          rect.left,
          rect.top + _arrowHeight,
          rect.right,
          rect.bottom,
        ),
        const Radius.circular(_radius),
      ),
    );
  }

  @override
  Path getOuterPath(Rect rect, {TextDirection? textDirection}) {
    final body = Rect.fromLTRB(
      rect.left,
      rect.top + _arrowHeight,
      rect.right,
      rect.bottom,
    );
    final centerX = rect.center.dx;
    return Path()
      ..addRRect(RRect.fromRectAndRadius(body, const Radius.circular(_radius)))
      ..moveTo(centerX - _arrowHalfWidth, body.top)
      ..lineTo(centerX, rect.top)
      ..lineTo(centerX + _arrowHalfWidth, body.top)
      ..close();
  }

  @override
  void paint(Canvas canvas, Rect rect, {TextDirection? textDirection}) {}

  @override
  ShapeBorder scale(double t) => const _PeopleHeaderHelpBorder();
}

enum _PeopleCellTone { neutral, muted, info, success, warning, danger, accent }

class _PeopleInfoCell extends StatelessWidget {
  const _PeopleInfoCell({
    required this.width,
    required this.primary,
    this.secondary,
    this.tone = _PeopleCellTone.neutral,
    this.secondaryTone = _PeopleCellTone.muted,
    this.primaryStrong = false,
    this.tabular = false,
    this.tooltip,
  });

  final double width;
  final String primary;
  final String? secondary;
  final _PeopleCellTone tone;
  final _PeopleCellTone secondaryTone;
  final bool primaryStrong;
  final bool tabular;
  final String? tooltip;

  @override
  Widget build(BuildContext context) {
    final content = SizedBox(
      width: width,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(left: 12),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(
                primary,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: _toneColor(tone),
                  fontWeight: primaryStrong ? FontWeight.w800 : FontWeight.w600,
                  fontFeatures: tabular
                      ? const [FontFeature.tabularFigures()]
                      : null,
                  letterSpacing: 0,
                ),
              ),
            ),
          ),
          const SizedBox(height: 2),
          SizedBox(
            height: 16,
            child: Padding(
              padding: const EdgeInsets.only(left: 12),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  secondary ?? '',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: _toneColor(secondaryTone),
                    fontWeight: secondaryTone == _PeopleCellTone.warning
                        ? FontWeight.w700
                        : FontWeight.w500,
                    fontFeatures: tabular
                        ? const [FontFeature.tabularFigures()]
                        : null,
                    letterSpacing: 0,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );

    final message = tooltip?.trim();
    if (message == null || message.isEmpty) return content;
    return Tooltip(message: message, child: content);
  }

  Color _toneColor(_PeopleCellTone value) {
    return switch (value) {
      _PeopleCellTone.neutral => const Color(0xFF25352B),
      _PeopleCellTone.muted => const Color(0xFF6B766E),
      _PeopleCellTone.info => const Color(0xFF3D6478),
      _PeopleCellTone.success => const Color(0xFF3F6B50),
      _PeopleCellTone.warning => const Color(0xFF95601D),
      _PeopleCellTone.danger => const Color(0xFF98473B),
      _PeopleCellTone.accent => const Color(0xFF745D25),
    };
  }
}

class _PersonIdentityCell extends StatelessWidget {
  const _PersonIdentityCell({
    required this.width,
    required this.name,
    required this.gender,
    required this.age,
  });

  final double width;
  final String name;
  final String gender;
  final String age;

  @override
  Widget build(BuildContext context) {
    return _PeopleInfoCell(
      width: width,
      primary: name,
      secondary: '$gender · $age',
      primaryStrong: true,
      tabular: true,
    );
  }
}

class _PopulationResidenceCell extends StatelessWidget {
  const _PopulationResidenceCell({
    required this.width,
    required this.populationStatus,
    required this.residenceStatus,
  });

  final double width;
  final String populationStatus;
  final String residenceStatus;

  @override
  Widget build(BuildContext context) {
    final residenceLabel = PersonOptions.residenceStatusLabel(residenceStatus);
    final needsVerification = residenceStatus == 'unknown';
    return _PeopleInfoCell(
      width: width,
      primary: PersonOptions.populationStatusLabel(populationStatus),
      secondary: residenceLabel,
      tone: _populationTone(populationStatus),
      secondaryTone: needsVerification
          ? _PeopleCellTone.warning
          : _PeopleCellTone.muted,
    );
  }

  _PeopleCellTone _populationTone(String status) {
    return switch (status) {
      'normal' || '正常' => _PeopleCellTone.success,
      '死亡' || 'dead' || 'death' || 'deceased' => _PeopleCellTone.danger,
      '迁出' || '注销' => _PeopleCellTone.warning,
      _ => _PeopleCellTone.info,
    };
  }
}

class _CurrentSituationCell extends StatelessWidget {
  const _CurrentSituationCell({
    required this.width,
    required this.employmentStatus,
    required this.schoolStatus,
    required this.educationLevel,
    required this.workAbilityStatus,
  });

  final double width;
  final String? employmentStatus;
  final String? schoolStatus;
  final String? educationLevel;
  final String? workAbilityStatus;

  @override
  Widget build(BuildContext context) {
    final isStudent =
        employmentStatus == 'student' ||
        schoolStatus == 'in_school' ||
        schoolStatus == 'dropout' ||
        schoolStatus == 'lost_school';
    final primary = isStudent
        ? PersonOptions.schoolStatusLabel(schoolStatus)
        : PersonOptions.employmentStatusLabel(employmentStatus);
    final isUnknown = primary == '未填写' || primary == '未核实';
    final secondary = isStudent
        ? PersonOptions.educationLevelLabel(educationLevel)
        : PersonOptions.workAbilityStatusLabel(workAbilityStatus);
    return _PeopleInfoCell(
      width: width,
      primary: primary,
      secondary: secondary,
      tone: isUnknown ? _PeopleCellTone.warning : _PeopleCellTone.info,
    );
  }
}

class _FocusTagsCell extends StatelessWidget {
  const _FocusTagsCell({required this.width, required this.labels});

  final double width;
  final List<String> labels;

  @override
  Widget build(BuildContext context) {
    if (labels.isEmpty) {
      return _PeopleInfoCell(
        width: width,
        primary: '无',
        tone: _PeopleCellTone.muted,
      );
    }

    final hiddenCount = labels.length - 2;
    final secondary = labels.length > 1
        ? '${labels[1]}${hiddenCount > 0 ? ' · +$hiddenCount' : ''}'
        : null;
    return _PeopleInfoCell(
      width: width,
      primary: labels.first,
      secondary: secondary,
      tone: _PeopleCellTone.accent,
      tooltip: labels.join('、'),
    );
  }
}

class _DataStateCell extends StatelessWidget {
  const _DataStateCell({required this.width, required this.person});

  final double width;
  final PersonSummary person;

  @override
  Widget build(BuildContext context) {
    final issues = _issues();
    final hasIssues = issues.isNotEmpty;
    final primary = hasIssues ? issues.first : '基础资料完整';
    final secondary = [
      if (issues.length > 1) '另 ${issues.length - 1} 项',
      _relativeUpdatedAt(person.updatedAt),
    ].join(' · ');

    return _PeopleInfoCell(
      width: width,
      primary: primary,
      secondary: secondary,
      tone: hasIssues ? _PeopleCellTone.warning : _PeopleCellTone.success,
      tabular: true,
      tooltip: hasIssues
          ? '${issues.join('、')}\n${_exactUpdatedAt(person.updatedAt)}'
          : _exactUpdatedAt(person.updatedAt),
    );
  }

  List<String> _issues() {
    final ageEvaluation = PersonAgeRules.evaluate(
      birthDate: person.birthDate,
      idCardNo: person.idCardNo,
      deathDate: person.deathDate,
      populationStatus: person.populationStatus,
    );
    final issues = <String>[
      if (_blank(person.householdNo)) '未入户',
      if (_blank(person.contactPhone)) '缺联系电话',
      if (ageEvaluation.issue == PersonAgeIssue.missingIdCard) '缺身份证号',
      if (ageEvaluation.issue == PersonAgeIssue.invalidIdCard) '身份证号异常',
      if (_blank(person.birthDate)) '缺出生日期',
      if (ageEvaluation.needsSourceCorrection) '出生日期待校正',
      if (!ageEvaluation.isValid &&
          ageEvaluation.issue != PersonAgeIssue.missingIdCard &&
          ageEvaluation.issue != PersonAgeIssue.invalidIdCard)
        '年龄数据异常',
      if (person.residenceStatus == 'unknown') '居住待核实',
    ];
    if (DateTime.now().difference(person.updatedAt.toLocal()).inDays >= 365) {
      issues.add('超过1年未更新');
    }
    return issues;
  }

  bool _blank(String? value) => value == null || value.trim().isEmpty;

  String _relativeUpdatedAt(DateTime value) {
    final difference = DateTime.now().difference(value.toLocal());
    if (difference.isNegative || difference.inMinutes < 1) return '刚刚更新';
    if (difference.inHours < 1) return '${difference.inMinutes}分钟前更新';
    if (difference.inDays < 1) return '${difference.inHours}小时前更新';
    if (difference.inDays < 30) return '${difference.inDays}天前更新';
    if (difference.inDays < 365) {
      return '${difference.inDays ~/ 30}个月前更新';
    }
    return '${difference.inDays ~/ 365}年前更新';
  }

  String _exactUpdatedAt(DateTime value) {
    final local = value.toLocal();
    String twoDigits(int number) => number.toString().padLeft(2, '0');
    return '更新于 ${local.year}-${twoDigits(local.month)}-${twoDigits(local.day)} '
        '${twoDigits(local.hour)}:${twoDigits(local.minute)}';
  }
}

class _PeoplePager extends StatelessWidget {
  const _PeoplePager({
    required this.result,
    required this.onPreviousPage,
    required this.onNextPage,
  });

  final PeopleListResult result;
  final VoidCallback? onPreviousPage;
  final VoidCallback? onNextPage;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final buttonStyle = IconButton.styleFrom(
      side: BorderSide(color: colorScheme.outlineVariant),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
    );
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      child: Row(
        children: [
          Expanded(
            child: Text(
              '本页 ${result.items.length} 人',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                fontFeatures: const [FontFeature.tabularFigures()],
                letterSpacing: 0,
              ),
            ),
          ),
          IconButton(
            tooltip: '上一页',
            onPressed: onPreviousPage,
            icon: const Icon(Icons.chevron_left_rounded),
            style: buttonStyle,
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: SizedBox(
              width: 76,
              child: Text(
                '第 ${result.query.safePage} 页',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.labelMedium?.copyWith(
                  color: const Color(0xFF25352B),
                  fontWeight: FontWeight.w800,
                  fontFeatures: const [FontFeature.tabularFigures()],
                  letterSpacing: 0,
                ),
              ),
            ),
          ),
          IconButton(
            tooltip: '下一页',
            onPressed: onNextPage,
            icon: const Icon(Icons.chevron_right_rounded),
            style: buttonStyle,
          ),
        ],
      ),
    );
  }
}

class _PeopleEmptyState extends StatelessWidget {
  const _PeopleEmptyState({required this.hasFilters});

  final bool hasFilters;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.all(18),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: colorScheme.surfaceContainerLow,
          border: Border.all(color: colorScheme.outlineVariant),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
          child: Row(
            children: [
              Icon(Icons.people_outline_rounded, color: colorScheme.primary),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      hasFilters ? '没有符合条件的人员' : '暂无人员数据',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        color: const Color(0xFF25352B),
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      hasFilters ? '调整筛选条件后重新查询。' : '点击右上角新增人员开始录入。',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: const Color(0xFF6B766E),
                        letterSpacing: 0,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PeopleLoadingPanel extends StatelessWidget {
  const _PeopleLoadingPanel();

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerLowest,
        border: Border.all(color: Theme.of(context).colorScheme.outlineVariant),
        borderRadius: BorderRadius.circular(8),
      ),
      child: const Padding(
        padding: EdgeInsets.all(24),
        child: Center(child: CircularProgressIndicator()),
      ),
    );
  }
}
