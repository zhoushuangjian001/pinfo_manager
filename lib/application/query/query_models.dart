import '../annual/annual_models.dart';

class AdvancedQueryCriteria {
  const AdvancedQueryCriteria({
    required this.year,
    this.securityType = AnnualRecordOptions.defaultSecurityType,
    this.keyword,
    this.villageIds = const <String>{},
    this.genders = const <String>{},
    this.minimumAge,
    this.maximumAge,
    this.populationStatuses = const <String>{},
    this.residenceStatuses = const <String>{},
    this.educationLevels = const <String>{},
    this.schoolStatuses = const <String>{},
    this.maritalStatuses = const <String>{},
    this.workAbilityStatuses = const <String>{},
    this.employmentStatuses = const <String>{},
    this.civilAssistanceTypes = const <String>{},
    this.disabilityTypes = const <String>{},
    this.disabilityLevels = const <String>{},
    this.specificIdentities = const <String>{},
    this.specialGroupCodes = const <String>{},
    this.householdFilter = HouseholdFilter.any,
    HouseholdHeadFilter householdHeadFilter = HouseholdHeadFilter.any,
    bool? isHouseholdHead,
    this.medicalStatuses = const <String>{},
    this.socialStatuses = const <String>{},
    this.tagIds = const <String>{},
    this.issueCodes = const <String>{},
    this.tagMatchMode = QueryMatchMode.any,
    this.issueMatchMode = QueryMatchMode.any,
  }) : householdHeadFilter = isHouseholdHead == null
           ? householdHeadFilter
           : isHouseholdHead
           ? HouseholdHeadFilter.head
           : HouseholdHeadFilter.member;

  final int year;
  final String securityType;
  final String? keyword;
  final Set<String> villageIds;
  final Set<String> genders;
  final int? minimumAge;
  final int? maximumAge;
  final Set<String> populationStatuses;
  final Set<String> residenceStatuses;
  final Set<String> educationLevels;
  final Set<String> schoolStatuses;
  final Set<String> maritalStatuses;
  final Set<String> workAbilityStatuses;
  final Set<String> employmentStatuses;
  final Set<String> civilAssistanceTypes;
  final Set<String> disabilityTypes;
  final Set<String> disabilityLevels;
  final Set<String> specificIdentities;
  // Retained for saved queries and report templates created before the
  // dedicated identity filters were introduced.
  final Set<String> specialGroupCodes;
  final HouseholdFilter householdFilter;
  final HouseholdHeadFilter householdHeadFilter;

  bool? get isHouseholdHead => switch (householdHeadFilter) {
    HouseholdHeadFilter.head => true,
    HouseholdHeadFilter.member => false,
    HouseholdHeadFilter.any || HouseholdHeadFilter.all => null,
  };
  final Set<String> medicalStatuses;
  final Set<String> socialStatuses;
  final Set<String> tagIds;
  final Set<String> issueCodes;
  final QueryMatchMode tagMatchMode;
  final QueryMatchMode issueMatchMode;

  String? get ageRangeError {
    final minimum = minimumAge;
    final maximum = maximumAge;
    if ((minimum != null && (minimum < 0 || minimum > 150)) ||
        (maximum != null && (maximum < 0 || maximum > 150))) {
      return '年龄必须在 0 至 150 岁之间';
    }
    if (minimum != null && maximum != null && minimum > maximum) {
      return '最小年龄不能大于最大年龄';
    }
    return null;
  }

  bool get hasExplicitFilters =>
      _hasText(keyword) ||
      villageIds.isNotEmpty ||
      genders.isNotEmpty ||
      minimumAge != null ||
      maximumAge != null ||
      populationStatuses.isNotEmpty ||
      residenceStatuses.isNotEmpty ||
      educationLevels.isNotEmpty ||
      schoolStatuses.isNotEmpty ||
      maritalStatuses.isNotEmpty ||
      workAbilityStatuses.isNotEmpty ||
      employmentStatuses.isNotEmpty ||
      civilAssistanceTypes.isNotEmpty ||
      disabilityTypes.isNotEmpty ||
      disabilityLevels.isNotEmpty ||
      specificIdentities.isNotEmpty ||
      specialGroupCodes.isNotEmpty ||
      householdFilter != HouseholdFilter.any ||
      householdHeadFilter != HouseholdHeadFilter.any ||
      medicalStatuses.isNotEmpty ||
      socialStatuses.isNotEmpty ||
      tagIds.isNotEmpty ||
      issueCodes.isNotEmpty;

  int get explicitFilterCount => <bool>[
    _hasText(keyword),
    villageIds.isNotEmpty,
    genders.isNotEmpty,
    minimumAge != null || maximumAge != null,
    populationStatuses.isNotEmpty,
    residenceStatuses.isNotEmpty,
    educationLevels.isNotEmpty,
    schoolStatuses.isNotEmpty,
    maritalStatuses.isNotEmpty,
    workAbilityStatuses.isNotEmpty,
    employmentStatuses.isNotEmpty,
    civilAssistanceTypes.isNotEmpty,
    disabilityTypes.isNotEmpty,
    disabilityLevels.isNotEmpty,
    specificIdentities.isNotEmpty,
    specialGroupCodes.isNotEmpty,
    householdFilter != HouseholdFilter.any,
    householdHeadFilter != HouseholdHeadFilter.any,
    medicalStatuses.isNotEmpty,
    socialStatuses.isNotEmpty,
    tagIds.isNotEmpty,
    issueCodes.isNotEmpty,
  ].where((selected) => selected).length;

  AdvancedQueryCriteria copyWith({
    int? year,
    String? securityType,
    String? keyword,
    Set<String>? villageIds,
    Set<String>? genders,
    int? minimumAge,
    int? maximumAge,
    Set<String>? populationStatuses,
    Set<String>? residenceStatuses,
    Set<String>? educationLevels,
    Set<String>? schoolStatuses,
    Set<String>? maritalStatuses,
    Set<String>? workAbilityStatuses,
    Set<String>? employmentStatuses,
    Set<String>? civilAssistanceTypes,
    Set<String>? disabilityTypes,
    Set<String>? disabilityLevels,
    Set<String>? specificIdentities,
    Set<String>? specialGroupCodes,
    HouseholdFilter? householdFilter,
    HouseholdHeadFilter? householdHeadFilter,
    bool? isHouseholdHead,
    Set<String>? medicalStatuses,
    Set<String>? socialStatuses,
    Set<String>? tagIds,
    Set<String>? issueCodes,
    QueryMatchMode? tagMatchMode,
    QueryMatchMode? issueMatchMode,
    bool clearKeyword = false,
    bool clearMinimumAge = false,
    bool clearMaximumAge = false,
    bool clearIsHouseholdHead = false,
  }) {
    return AdvancedQueryCriteria(
      year: year ?? this.year,
      securityType: securityType ?? this.securityType,
      keyword: clearKeyword ? null : keyword ?? this.keyword,
      villageIds: villageIds ?? this.villageIds,
      genders: genders ?? this.genders,
      minimumAge: clearMinimumAge ? null : minimumAge ?? this.minimumAge,
      maximumAge: clearMaximumAge ? null : maximumAge ?? this.maximumAge,
      populationStatuses: populationStatuses ?? this.populationStatuses,
      residenceStatuses: residenceStatuses ?? this.residenceStatuses,
      educationLevels: educationLevels ?? this.educationLevels,
      schoolStatuses: schoolStatuses ?? this.schoolStatuses,
      maritalStatuses: maritalStatuses ?? this.maritalStatuses,
      workAbilityStatuses: workAbilityStatuses ?? this.workAbilityStatuses,
      employmentStatuses: employmentStatuses ?? this.employmentStatuses,
      civilAssistanceTypes: civilAssistanceTypes ?? this.civilAssistanceTypes,
      disabilityTypes: disabilityTypes ?? this.disabilityTypes,
      disabilityLevels: disabilityLevels ?? this.disabilityLevels,
      specificIdentities: specificIdentities ?? this.specificIdentities,
      specialGroupCodes: specialGroupCodes ?? this.specialGroupCodes,
      householdFilter: householdFilter ?? this.householdFilter,
      householdHeadFilter: clearIsHouseholdHead
          ? HouseholdHeadFilter.any
          : isHouseholdHead == null
          ? householdHeadFilter ?? this.householdHeadFilter
          : isHouseholdHead
          ? HouseholdHeadFilter.head
          : HouseholdHeadFilter.member,
      medicalStatuses: medicalStatuses ?? this.medicalStatuses,
      socialStatuses: socialStatuses ?? this.socialStatuses,
      tagIds: tagIds ?? this.tagIds,
      issueCodes: issueCodes ?? this.issueCodes,
      tagMatchMode: tagMatchMode ?? this.tagMatchMode,
      issueMatchMode: issueMatchMode ?? this.issueMatchMode,
    );
  }

  Map<String, Object?> toJson() {
    return {
      'year': year,
      'security_type': securityType,
      if (keyword != null) 'keyword': keyword,
      if (villageIds.isNotEmpty) 'village_ids': _sorted(villageIds),
      if (genders.isNotEmpty) 'genders': _sorted(genders),
      if (minimumAge != null) 'minimum_age': minimumAge,
      if (maximumAge != null) 'maximum_age': maximumAge,
      if (populationStatuses.isNotEmpty)
        'population_statuses': _sorted(populationStatuses),
      if (residenceStatuses.isNotEmpty)
        'residence_statuses': _sorted(residenceStatuses),
      if (educationLevels.isNotEmpty)
        'education_levels': _sorted(educationLevels),
      if (schoolStatuses.isNotEmpty) 'school_statuses': _sorted(schoolStatuses),
      if (maritalStatuses.isNotEmpty)
        'marital_statuses': _sorted(maritalStatuses),
      if (workAbilityStatuses.isNotEmpty)
        'work_ability_statuses': _sorted(workAbilityStatuses),
      if (employmentStatuses.isNotEmpty)
        'employment_statuses': _sorted(employmentStatuses),
      if (civilAssistanceTypes.isNotEmpty)
        'civil_assistance_types': _sorted(civilAssistanceTypes),
      if (disabilityTypes.isNotEmpty)
        'disability_types': _sorted(disabilityTypes),
      if (disabilityLevels.isNotEmpty)
        'disability_levels': _sorted(disabilityLevels),
      if (specificIdentities.isNotEmpty)
        'specific_identities': _sorted(specificIdentities),
      if (specialGroupCodes.isNotEmpty)
        'special_group_codes': _sorted(specialGroupCodes),
      'household_filter': householdFilter.name,
      'household_head_filter': householdHeadFilter.name,
      if (householdHeadFilter == HouseholdHeadFilter.head)
        'is_household_head': true,
      if (householdHeadFilter == HouseholdHeadFilter.member)
        'is_household_head': false,
      if (medicalStatuses.isNotEmpty)
        'medical_statuses': _sorted(medicalStatuses),
      if (socialStatuses.isNotEmpty) 'social_statuses': _sorted(socialStatuses),
      if (tagIds.isNotEmpty) ...{
        'tag_ids': _sorted(tagIds),
        'tag_match_mode': tagMatchMode.name,
      },
      if (issueCodes.isNotEmpty) ...{
        'issue_codes': _sorted(issueCodes),
        'issue_match_mode': issueMatchMode.name,
      },
    };
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is AdvancedQueryCriteria &&
            year == other.year &&
            securityType == other.securityType &&
            keyword == other.keyword &&
            _setEquals(villageIds, other.villageIds) &&
            _setEquals(genders, other.genders) &&
            minimumAge == other.minimumAge &&
            maximumAge == other.maximumAge &&
            _setEquals(populationStatuses, other.populationStatuses) &&
            _setEquals(residenceStatuses, other.residenceStatuses) &&
            _setEquals(educationLevels, other.educationLevels) &&
            _setEquals(schoolStatuses, other.schoolStatuses) &&
            _setEquals(maritalStatuses, other.maritalStatuses) &&
            _setEquals(workAbilityStatuses, other.workAbilityStatuses) &&
            _setEquals(employmentStatuses, other.employmentStatuses) &&
            _setEquals(civilAssistanceTypes, other.civilAssistanceTypes) &&
            _setEquals(disabilityTypes, other.disabilityTypes) &&
            _setEquals(disabilityLevels, other.disabilityLevels) &&
            _setEquals(specificIdentities, other.specificIdentities) &&
            _setEquals(specialGroupCodes, other.specialGroupCodes) &&
            householdFilter == other.householdFilter &&
            householdHeadFilter == other.householdHeadFilter &&
            _setEquals(medicalStatuses, other.medicalStatuses) &&
            _setEquals(socialStatuses, other.socialStatuses) &&
            _setEquals(tagIds, other.tagIds) &&
            _setEquals(issueCodes, other.issueCodes) &&
            tagMatchMode == other.tagMatchMode &&
            issueMatchMode == other.issueMatchMode;
  }

  @override
  int get hashCode => Object.hashAll([
    year,
    securityType,
    keyword,
    Object.hashAll(_sorted(villageIds)),
    Object.hashAll(_sorted(genders)),
    minimumAge,
    maximumAge,
    Object.hashAll(_sorted(populationStatuses)),
    Object.hashAll(_sorted(residenceStatuses)),
    Object.hashAll(_sorted(educationLevels)),
    Object.hashAll(_sorted(schoolStatuses)),
    Object.hashAll(_sorted(maritalStatuses)),
    Object.hashAll(_sorted(workAbilityStatuses)),
    Object.hashAll(_sorted(employmentStatuses)),
    Object.hashAll(_sorted(civilAssistanceTypes)),
    Object.hashAll(_sorted(disabilityTypes)),
    Object.hashAll(_sorted(disabilityLevels)),
    Object.hashAll(_sorted(specificIdentities)),
    Object.hashAll(_sorted(specialGroupCodes)),
    householdFilter,
    householdHeadFilter,
    Object.hashAll(_sorted(medicalStatuses)),
    Object.hashAll(_sorted(socialStatuses)),
    Object.hashAll(_sorted(tagIds)),
    Object.hashAll(_sorted(issueCodes)),
    tagMatchMode,
    issueMatchMode,
  ]);
}

enum HouseholdFilter { any, all, inHousehold, notInHousehold }

enum HouseholdHeadFilter { any, all, head, member }

enum QueryMatchMode { any, all }

class AdvancedQueryPageRequest {
  const AdvancedQueryPageRequest({
    required this.criteria,
    required this.pageIndex,
    this.pageSize = 30,
  });

  final AdvancedQueryCriteria criteria;
  final int pageIndex;
  final int pageSize;

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is AdvancedQueryPageRequest &&
            criteria == other.criteria &&
            pageIndex == other.pageIndex &&
            pageSize == other.pageSize;
  }

  @override
  int get hashCode => Object.hash(criteria, pageIndex, pageSize);
}

class AdvancedQueryPage {
  const AdvancedQueryPage({
    required this.criteria,
    required this.rows,
    required this.pageIndex,
    required this.pageSize,
    required this.hasMore,
  });

  final AdvancedQueryCriteria criteria;
  final List<AdvancedQueryPersonRow> rows;
  final int pageIndex;
  final int pageSize;
  final bool hasMore;

  int get firstItemNumber => rows.isEmpty ? 0 : pageIndex * pageSize + 1;
  int get lastItemNumber => pageIndex * pageSize + rows.length;
}

class AdvancedQueryResult {
  const AdvancedQueryResult({
    required this.criteria,
    required this.rows,
    this.summary,
  });

  final AdvancedQueryCriteria criteria;
  final List<AdvancedQueryPersonRow> rows;
  final AdvancedQuerySummary? summary;

  Map<String, Object?> get queryJson => criteria.toJson();
}

class AdvancedQuerySummary {
  const AdvancedQuerySummary({
    required this.totalCount,
    required this.medicalExistingCount,
    required this.socialExistingCount,
    required this.issueCount,
    required this.targetFingerprint,
  });

  final int totalCount;
  final int medicalExistingCount;
  final int socialExistingCount;
  final int issueCount;
  final String targetFingerprint;
}

class AdvancedQueryPersonRow {
  const AdvancedQueryPersonRow({
    required this.personId,
    required this.name,
    required this.gender,
    required this.populationStatus,
    required this.villageId,
    required this.villageName,
    required this.matchedIssueCodes,
    this.age,
    this.educationLevel,
    this.residenceStatus,
    this.schoolStatus,
    this.maritalStatus,
    this.workAbilityStatus,
    this.employmentStatus,
    this.civilAssistanceType,
    this.disabilityType,
    this.disabilityLevel,
    this.specificIdentity,
    this.specialGroupSummary,
    this.idCardNo,
    this.householdId,
    this.householdNo,
    this.relationToHead,
    this.isHouseholdHead = false,
    this.medicalRecordId,
    this.medicalStatus,
    this.socialSecurityRecordId,
    this.socialSecurityStatus,
    this.tagSummary,
    this.matchedKeywordFields = const <QueryKeywordField>{},
    this.matchedCivilAssistanceTypes = const <String>{},
    this.matchedSpecificIdentities = const <String>{},
    this.matchedSpecialGroupCodes = const <String>{},
    this.matchedTagSummary,
  });

  final String personId;
  final String name;
  final String gender;
  final String populationStatus;
  final int? age;
  final String villageId;
  final String villageName;
  final Set<String> matchedIssueCodes;
  final String? educationLevel;
  final String? residenceStatus;
  final String? schoolStatus;
  final String? maritalStatus;
  final String? workAbilityStatus;
  final String? employmentStatus;
  final String? civilAssistanceType;
  final String? disabilityType;
  final String? disabilityLevel;
  final String? specificIdentity;
  final String? specialGroupSummary;
  final String? idCardNo;
  final String? householdId;
  final String? householdNo;
  final String? relationToHead;
  final bool isHouseholdHead;
  final String? medicalRecordId;
  final String? medicalStatus;
  final String? socialSecurityRecordId;
  final String? socialSecurityStatus;
  final String? tagSummary;
  final Set<QueryKeywordField> matchedKeywordFields;
  final Set<String> matchedCivilAssistanceTypes;
  final Set<String> matchedSpecificIdentities;
  final Set<String> matchedSpecialGroupCodes;
  final String? matchedTagSummary;
}

enum QueryKeywordField { name, idCardNo, householdNo }

class QueryIssueOptions {
  const QueryIssueOptions._();

  static const personWithoutHousehold = 'person_without_household';
  static const householdWithoutHead = 'household_without_head';
  static const missingIdCard = 'missing_id_card';
  static const deceasedWithActiveInsurance = 'deceased_with_active_insurance';

  static const all = [
    personWithoutHousehold,
    householdWithoutHead,
    missingIdCard,
    deceasedWithActiveInsurance,
  ];

  static String label(String code) {
    return switch (code) {
      personWithoutHousehold => '未入户人员',
      householdWithoutHead => '无户主家庭成员',
      missingIdCard => '缺少身份证号',
      deceasedWithActiveInsurance => '死亡仍参保/缴费',
      _ => code,
    };
  }
}

class QuerySpecialGroupOptions {
  const QuerySpecialGroupOptions._();

  static const dibao = 'dibao';
  static const extremePovertySupport = 'extreme_poverty_support';
  static const lowIncomeEdge = 'low_income_edge';
  static const rigidExpenditureDifficulty = 'rigid_expenditure_difficulty';
  static const temporaryAssistance = 'temporary_assistance';
  static const disability = 'disability';
  static const leftBehindChild = 'left_behind_child';
  static const veteran = 'veteran';
  static const preferentialCare = 'preferential_care';
  static const returnedOverseasChinese = 'returned_overseas_chinese';
  static const hongKongMacaoTaiwanResident = 'hong_kong_macao_taiwan_resident';
  static const foreignNational = 'foreign_national';

  static const all = [
    dibao,
    extremePovertySupport,
    lowIncomeEdge,
    rigidExpenditureDifficulty,
    temporaryAssistance,
    disability,
    leftBehindChild,
    veteran,
    preferentialCare,
    returnedOverseasChinese,
    hongKongMacaoTaiwanResident,
    foreignNational,
  ];

  static String label(String code) {
    return switch (code) {
      dibao => '低保人口',
      extremePovertySupport => '特困供养',
      lowIncomeEdge => '低保边缘',
      rigidExpenditureDifficulty => '刚性支出困难',
      temporaryAssistance => '临时救助',
      disability => '残疾人员',
      leftBehindChild => '留守儿童',
      veteran => '退役军人',
      preferentialCare => '优抚对象',
      returnedOverseasChinese => '归侨侨眷',
      hongKongMacaoTaiwanResident => '港澳台居民',
      foreignNational => '外籍人员',
      _ => code,
    };
  }
}

bool _setEquals(Set<String> left, Set<String> right) {
  if (left.length != right.length) return false;
  for (final value in left) {
    if (!right.contains(value)) return false;
  }
  return true;
}

bool _hasText(String? value) => value?.trim().isNotEmpty ?? false;

List<String> _sorted(Set<String> values) => values.toList()..sort();
