class VillageOption {
  const VillageOption({
    required this.id,
    required this.townId,
    required this.name,
  });

  final String id;
  final String townId;
  final String name;
}

class PersonSummary {
  const PersonSummary({
    required this.id,
    required this.name,
    required this.gender,
    required this.populationStatus,
    required this.residenceStatus,
    required this.villageId,
    required this.villageName,
    required this.updatedAt,
    this.employmentStatus,
    this.educationLevel,
    this.schoolStatus,
    this.maritalStatus,
    this.workAbilityStatus,
    this.laborSkillType,
    this.receivesDibao = false,
    this.receivesExtremePovertySupport = false,
    this.civilAssistanceType = 'none',
    this.hasDisability = false,
    this.isLeftBehindChild = false,
    this.isVeteran = false,
    this.specificIdentity = 'none',
    this.contactPhone,
    this.idCardNo,
    this.birthDate,
    this.deathDate,
    this.householdNo,
    this.isHouseholdHead = false,
    this.tagSummary,
  });

  final String id;
  final String name;
  final String gender;
  final String populationStatus;
  final String residenceStatus;
  final String villageId;
  final String villageName;
  final DateTime updatedAt;
  final String? employmentStatus;
  final String? educationLevel;
  final String? schoolStatus;
  final String? maritalStatus;
  final String? workAbilityStatus;
  final String? laborSkillType;
  final bool receivesDibao;
  final bool receivesExtremePovertySupport;
  final String? civilAssistanceType;
  final bool hasDisability;
  final bool isLeftBehindChild;
  final bool isVeteran;
  final String? specificIdentity;
  final String? contactPhone;
  final String? idCardNo;
  final String? birthDate;
  final String? deathDate;
  final String? householdNo;
  final bool isHouseholdHead;
  final String? tagSummary;
}

enum PersonAgeOperator {
  lessThan,
  lessThanOrEqual,
  equal,
  greaterThanOrEqual,
  greaterThan,
  range,
}

class PersonAgeFilter {
  const PersonAgeFilter({required this.operator, this.value, this.upperValue});

  final PersonAgeOperator operator;
  final int? value;
  final int? upperValue;

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is PersonAgeFilter &&
            operator == other.operator &&
            value == other.value &&
            upperValue == other.upperValue;
  }

  @override
  int get hashCode => Object.hash(operator, value, upperValue);
}

class PeopleListCursor {
  const PeopleListCursor({required this.updatedAt, required this.personId});

  final String updatedAt;
  final String personId;

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is PeopleListCursor &&
            updatedAt == other.updatedAt &&
            personId == other.personId;
  }

  @override
  int get hashCode => Object.hash(updatedAt, personId);
}

class PeopleListQuery {
  const PeopleListQuery({
    this.keyword,
    this.villageId,
    this.gender,
    this.populationStatus,
    this.residenceStatus,
    this.employmentStatus,
    this.educationLevel,
    this.schoolStatus,
    this.schoolStage,
    this.maritalStatus,
    this.workAbilityStatus,
    this.ethnicity,
    this.politicalStatus,
    this.laborSkillType,
    this.civilAssistanceType,
    this.disabilityLevel,
    this.disabilityType,
    this.specificIdentity,
    this.ageFilter,
    this.minAge,
    this.maxAge,
    this.isReturnEntrepreneur,
    this.isNewProfessionalFarmer,
    this.tagIds = const <String>{},
    this.withoutHouseholdOnly = false,
    this.inHouseholdOnly = false,
    this.isHouseholdHead,
    this.cursor,
    this.page = 1,
    this.pageSize = 30,
  });

  final String? keyword;
  final String? villageId;
  final String? gender;
  final String? populationStatus;
  final String? residenceStatus;
  final String? employmentStatus;
  final String? educationLevel;
  final String? schoolStatus;
  final String? schoolStage;
  final String? maritalStatus;
  final String? workAbilityStatus;
  final String? ethnicity;
  final String? politicalStatus;
  final String? laborSkillType;
  final String? civilAssistanceType;
  final String? disabilityLevel;
  final String? disabilityType;
  final String? specificIdentity;
  final PersonAgeFilter? ageFilter;
  final int? minAge;
  final int? maxAge;
  final bool? isReturnEntrepreneur;
  final bool? isNewProfessionalFarmer;
  final Set<String> tagIds;
  final bool withoutHouseholdOnly;
  final bool inHouseholdOnly;
  final bool? isHouseholdHead;
  final PeopleListCursor? cursor;
  final int page;
  final int pageSize;

  int get safePage => page < 1 ? 1 : page;
  int get safePageSize => pageSize.clamp(1, 5000);
  int get offset => (safePage - 1) * safePageSize;
  bool get hasFilters =>
      _clean(keyword) != null ||
      _clean(villageId) != null ||
      _clean(gender) != null ||
      _clean(populationStatus) != null ||
      _clean(residenceStatus) != null ||
      _clean(employmentStatus) != null ||
      _clean(educationLevel) != null ||
      _clean(schoolStatus) != null ||
      _clean(schoolStage) != null ||
      _clean(maritalStatus) != null ||
      _clean(workAbilityStatus) != null ||
      _clean(ethnicity) != null ||
      _clean(politicalStatus) != null ||
      _clean(laborSkillType) != null ||
      _clean(civilAssistanceType) != null ||
      _clean(disabilityLevel) != null ||
      _clean(disabilityType) != null ||
      _clean(specificIdentity) != null ||
      ageFilter != null ||
      minAge != null ||
      maxAge != null ||
      isReturnEntrepreneur != null ||
      isNewProfessionalFarmer != null ||
      tagIds.isNotEmpty ||
      withoutHouseholdOnly ||
      inHouseholdOnly ||
      isHouseholdHead != null;

  PeopleListQuery normalized() {
    return PeopleListQuery(
      keyword: _clean(keyword),
      villageId: _clean(villageId),
      gender: _clean(gender),
      populationStatus: _clean(populationStatus),
      residenceStatus: _clean(residenceStatus),
      employmentStatus: _clean(employmentStatus),
      educationLevel: _clean(educationLevel),
      schoolStatus: _clean(schoolStatus),
      schoolStage: _clean(schoolStage),
      maritalStatus: _clean(maritalStatus),
      workAbilityStatus: _clean(workAbilityStatus),
      ethnicity: _clean(ethnicity),
      politicalStatus: _clean(politicalStatus),
      laborSkillType: _clean(laborSkillType),
      civilAssistanceType: _clean(civilAssistanceType),
      disabilityLevel: _clean(disabilityLevel),
      disabilityType: _clean(disabilityType),
      specificIdentity: _clean(specificIdentity),
      ageFilter: ageFilter,
      minAge: minAge,
      maxAge: maxAge,
      isReturnEntrepreneur: isReturnEntrepreneur,
      isNewProfessionalFarmer: isNewProfessionalFarmer,
      tagIds: {
        for (final tagId in tagIds)
          if (_clean(tagId) case final String value) value,
      },
      withoutHouseholdOnly: withoutHouseholdOnly,
      inHouseholdOnly: inHouseholdOnly,
      isHouseholdHead: isHouseholdHead,
      cursor: cursor,
      page: safePage,
      pageSize: safePageSize,
    );
  }

  PeopleListQuery copyWith({
    String? keyword,
    String? villageId,
    String? gender,
    String? populationStatus,
    String? residenceStatus,
    String? employmentStatus,
    String? educationLevel,
    String? schoolStatus,
    String? schoolStage,
    String? maritalStatus,
    String? workAbilityStatus,
    String? ethnicity,
    String? politicalStatus,
    String? laborSkillType,
    String? civilAssistanceType,
    String? disabilityLevel,
    String? disabilityType,
    String? specificIdentity,
    PersonAgeFilter? ageFilter,
    int? minAge,
    int? maxAge,
    bool? isReturnEntrepreneur,
    bool? isNewProfessionalFarmer,
    Set<String>? tagIds,
    bool? withoutHouseholdOnly,
    bool? inHouseholdOnly,
    bool? isHouseholdHead,
    PeopleListCursor? cursor,
    int? page,
    int? pageSize,
    bool clearKeyword = false,
    bool clearVillageId = false,
    bool clearGender = false,
    bool clearPopulationStatus = false,
    bool clearResidenceStatus = false,
    bool clearEmploymentStatus = false,
    bool clearEducationLevel = false,
    bool clearSchoolStatus = false,
    bool clearSchoolStage = false,
    bool clearMaritalStatus = false,
    bool clearWorkAbilityStatus = false,
    bool clearEthnicity = false,
    bool clearPoliticalStatus = false,
    bool clearLaborSkillType = false,
    bool clearCivilAssistanceType = false,
    bool clearDisabilityLevel = false,
    bool clearDisabilityType = false,
    bool clearSpecificIdentity = false,
    bool clearAgeFilter = false,
    bool clearMinAge = false,
    bool clearMaxAge = false,
    bool clearIsReturnEntrepreneur = false,
    bool clearIsNewProfessionalFarmer = false,
    bool clearTagIds = false,
    bool clearIsHouseholdHead = false,
    bool clearCursor = false,
  }) {
    return PeopleListQuery(
      keyword: clearKeyword ? null : keyword ?? this.keyword,
      villageId: clearVillageId ? null : villageId ?? this.villageId,
      gender: clearGender ? null : gender ?? this.gender,
      populationStatus: clearPopulationStatus
          ? null
          : populationStatus ?? this.populationStatus,
      residenceStatus: clearResidenceStatus
          ? null
          : residenceStatus ?? this.residenceStatus,
      employmentStatus: clearEmploymentStatus
          ? null
          : employmentStatus ?? this.employmentStatus,
      educationLevel: clearEducationLevel
          ? null
          : educationLevel ?? this.educationLevel,
      schoolStatus: clearSchoolStatus
          ? null
          : schoolStatus ?? this.schoolStatus,
      schoolStage: clearSchoolStage ? null : schoolStage ?? this.schoolStage,
      maritalStatus: clearMaritalStatus
          ? null
          : maritalStatus ?? this.maritalStatus,
      workAbilityStatus: clearWorkAbilityStatus
          ? null
          : workAbilityStatus ?? this.workAbilityStatus,
      ethnicity: clearEthnicity ? null : ethnicity ?? this.ethnicity,
      politicalStatus: clearPoliticalStatus
          ? null
          : politicalStatus ?? this.politicalStatus,
      laborSkillType: clearLaborSkillType
          ? null
          : laborSkillType ?? this.laborSkillType,
      civilAssistanceType: clearCivilAssistanceType
          ? null
          : civilAssistanceType ?? this.civilAssistanceType,
      disabilityLevel: clearDisabilityLevel
          ? null
          : disabilityLevel ?? this.disabilityLevel,
      disabilityType: clearDisabilityType
          ? null
          : disabilityType ?? this.disabilityType,
      specificIdentity: clearSpecificIdentity
          ? null
          : specificIdentity ?? this.specificIdentity,
      ageFilter: clearAgeFilter ? null : ageFilter ?? this.ageFilter,
      minAge: clearMinAge ? null : minAge ?? this.minAge,
      maxAge: clearMaxAge ? null : maxAge ?? this.maxAge,
      isReturnEntrepreneur: clearIsReturnEntrepreneur
          ? null
          : isReturnEntrepreneur ?? this.isReturnEntrepreneur,
      isNewProfessionalFarmer: clearIsNewProfessionalFarmer
          ? null
          : isNewProfessionalFarmer ?? this.isNewProfessionalFarmer,
      tagIds: clearTagIds ? const <String>{} : tagIds ?? this.tagIds,
      withoutHouseholdOnly: withoutHouseholdOnly ?? this.withoutHouseholdOnly,
      inHouseholdOnly: inHouseholdOnly ?? this.inHouseholdOnly,
      isHouseholdHead: clearIsHouseholdHead
          ? null
          : isHouseholdHead ?? this.isHouseholdHead,
      cursor: clearCursor ? null : cursor ?? this.cursor,
      page: page ?? this.page,
      pageSize: pageSize ?? this.pageSize,
    );
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is PeopleListQuery &&
            keyword == other.keyword &&
            villageId == other.villageId &&
            gender == other.gender &&
            populationStatus == other.populationStatus &&
            residenceStatus == other.residenceStatus &&
            employmentStatus == other.employmentStatus &&
            educationLevel == other.educationLevel &&
            schoolStatus == other.schoolStatus &&
            schoolStage == other.schoolStage &&
            maritalStatus == other.maritalStatus &&
            workAbilityStatus == other.workAbilityStatus &&
            ethnicity == other.ethnicity &&
            politicalStatus == other.politicalStatus &&
            laborSkillType == other.laborSkillType &&
            civilAssistanceType == other.civilAssistanceType &&
            disabilityLevel == other.disabilityLevel &&
            disabilityType == other.disabilityType &&
            specificIdentity == other.specificIdentity &&
            ageFilter == other.ageFilter &&
            minAge == other.minAge &&
            maxAge == other.maxAge &&
            isReturnEntrepreneur == other.isReturnEntrepreneur &&
            isNewProfessionalFarmer == other.isNewProfessionalFarmer &&
            _setEquals(tagIds, other.tagIds) &&
            withoutHouseholdOnly == other.withoutHouseholdOnly &&
            inHouseholdOnly == other.inHouseholdOnly &&
            isHouseholdHead == other.isHouseholdHead &&
            cursor == other.cursor &&
            page == other.page &&
            pageSize == other.pageSize;
  }

  @override
  int get hashCode => Object.hashAll([
    keyword,
    villageId,
    gender,
    populationStatus,
    residenceStatus,
    employmentStatus,
    educationLevel,
    schoolStatus,
    schoolStage,
    maritalStatus,
    workAbilityStatus,
    ethnicity,
    politicalStatus,
    laborSkillType,
    civilAssistanceType,
    disabilityLevel,
    disabilityType,
    specificIdentity,
    ageFilter,
    minAge,
    maxAge,
    isReturnEntrepreneur,
    isNewProfessionalFarmer,
    Object.hashAll(tagIds.toList()..sort()),
    withoutHouseholdOnly,
    inHouseholdOnly,
    isHouseholdHead,
    cursor,
    page,
    pageSize,
  ]);

  static String? _clean(String? value) {
    final trimmed = value?.trim();
    if (trimmed == null || trimmed.isEmpty) return null;
    return trimmed;
  }

  static bool _setEquals(Set<String> left, Set<String> right) {
    return left.length == right.length && left.containsAll(right);
  }
}

class PeopleListResult {
  const PeopleListResult({
    required this.query,
    required this.items,
    this.total,
    this.nextCursor,
    bool? hasMore,
  }) : _hasMore = hasMore;

  factory PeopleListResult.empty(PeopleListQuery query) {
    return PeopleListResult(
      query: query.normalized(),
      items: const [],
      total: 0,
      hasMore: false,
    );
  }

  final PeopleListQuery query;
  final List<PersonSummary> items;
  final int? total;
  final PeopleListCursor? nextCursor;
  final bool? _hasMore;

  int get startIndex => items.isEmpty ? 0 : query.offset + 1;
  int get endIndex => items.isEmpty ? 0 : query.offset + items.length;

  int get totalPages {
    final knownTotal = total;
    if (knownTotal == null || knownTotal == 0) return 1;
    return ((knownTotal - 1) ~/ query.safePageSize) + 1;
  }

  bool get hasPreviousPage => query.safePage > 1;
  bool get hasNextPage {
    final explicit = _hasMore;
    if (explicit != null) return explicit;
    final knownTotal = total;
    return knownTotal != null && query.safePage < totalPages;
  }
}

class PersonDetail {
  const PersonDetail({
    required this.id,
    required this.name,
    required this.gender,
    required this.populationStatus,
    required this.residenceStatus,
    required this.status,
    required this.villageId,
    required this.villageName,
    required this.objectVersion,
    required this.createdAt,
    required this.updatedAt,
    this.formerName,
    this.idCardNo,
    this.birthDate,
    this.ethnicity,
    this.politicalStatus,
    this.photoAttachmentId,
    this.registeredAddress,
    this.currentAddress,
    this.contactPhone,
    this.employmentStatus,
    this.educationLevel,
    this.schoolStatus,
    this.schoolStage,
    this.schoolName,
    this.schoolGrade,
    this.maritalStatus,
    this.deathDate,
    this.workAbilityStatus,
    this.laborSkillType,
    this.isReturnEntrepreneur = false,
    this.isNewProfessionalFarmer = false,
    this.receivesDibao = false,
    this.receivesExtremePovertySupport = false,
    this.civilAssistanceType = 'none',
    this.disabilityLevel,
    this.disabilityType,
    this.isLeftBehindChild = false,
    this.isVeteran = false,
    this.specificIdentity = 'none',
    this.remark,
    this.householdId,
    this.householdNo,
    this.relationToHead,
    this.isHouseholdHead = false,
  });

  final String id;
  final String name;
  final String gender;
  final String populationStatus;
  final String residenceStatus;
  final String status;
  final String villageId;
  final String villageName;
  final int objectVersion;
  final DateTime createdAt;
  final DateTime updatedAt;
  final String? formerName;
  final String? idCardNo;
  final String? birthDate;
  final String? ethnicity;
  final String? politicalStatus;
  final String? photoAttachmentId;
  final String? registeredAddress;
  final String? currentAddress;
  final String? contactPhone;
  final String? employmentStatus;
  final String? educationLevel;
  final String? schoolStatus;
  final String? schoolStage;
  final String? schoolName;
  final String? schoolGrade;
  final String? maritalStatus;
  final String? deathDate;
  final String? workAbilityStatus;
  final String? laborSkillType;
  final bool isReturnEntrepreneur;
  final bool isNewProfessionalFarmer;
  final bool receivesDibao;
  final bool receivesExtremePovertySupport;
  final String? civilAssistanceType;
  final String? disabilityLevel;
  final String? disabilityType;
  final bool isLeftBehindChild;
  final bool isVeteran;
  final String? specificIdentity;
  final String? remark;
  final String? householdId;
  final String? householdNo;
  final String? relationToHead;
  final bool isHouseholdHead;
}

class CreatePersonInput {
  const CreatePersonInput({
    required this.name,
    required this.gender,
    required this.villageId,
    this.populationStatus = 'normal',
    this.residenceStatus = 'resident_village',
    this.formerName,
    this.idCardNo,
    this.birthDate,
    this.ethnicity,
    this.politicalStatus,
    this.photoAttachmentId,
    this.registeredAddress,
    this.currentAddress,
    this.contactPhone,
    this.employmentStatus,
    this.educationLevel = 'unknown',
    this.schoolStatus = 'unknown',
    this.schoolStage,
    this.schoolName,
    this.schoolGrade,
    this.maritalStatus = 'unknown',
    this.deathDate,
    this.workAbilityStatus = 'able',
    this.laborSkillType,
    this.isReturnEntrepreneur = false,
    this.isNewProfessionalFarmer = false,
    this.receivesDibao = false,
    this.receivesExtremePovertySupport = false,
    this.civilAssistanceType = 'none',
    this.disabilityLevel,
    this.disabilityType,
    this.isLeftBehindChild = false,
    this.isVeteran = false,
    this.specificIdentity = 'none',
    this.remark,
  });

  final String name;
  final String gender;
  final String villageId;
  final String populationStatus;
  final String residenceStatus;
  final String? formerName;
  final String? idCardNo;
  final String? birthDate;
  final String? ethnicity;
  final String? politicalStatus;
  final String? photoAttachmentId;
  final String? registeredAddress;
  final String? currentAddress;
  final String? contactPhone;
  final String? employmentStatus;
  final String? educationLevel;
  final String? schoolStatus;
  final String? schoolStage;
  final String? schoolName;
  final String? schoolGrade;
  final String? maritalStatus;
  final String? deathDate;
  final String? workAbilityStatus;
  final String? laborSkillType;
  final bool isReturnEntrepreneur;
  final bool isNewProfessionalFarmer;
  final bool receivesDibao;
  final bool receivesExtremePovertySupport;
  final String civilAssistanceType;
  final String? disabilityLevel;
  final String? disabilityType;
  final bool isLeftBehindChild;
  final bool isVeteran;
  final String specificIdentity;
  final String? remark;
}

class UpdatePersonInput {
  const UpdatePersonInput({
    required this.personId,
    required this.name,
    required this.gender,
    required this.villageId,
    required this.populationStatus,
    this.residenceStatus = 'resident_village',
    this.formerName,
    this.idCardNo,
    this.birthDate,
    this.ethnicity,
    this.politicalStatus,
    this.photoAttachmentId,
    this.registeredAddress,
    this.currentAddress,
    this.contactPhone,
    this.employmentStatus,
    this.educationLevel = 'unknown',
    this.schoolStatus = 'unknown',
    this.schoolStage,
    this.schoolName,
    this.schoolGrade,
    this.maritalStatus = 'unknown',
    this.deathDate,
    this.workAbilityStatus = 'able',
    this.laborSkillType,
    this.isReturnEntrepreneur = false,
    this.isNewProfessionalFarmer = false,
    this.receivesDibao = false,
    this.receivesExtremePovertySupport = false,
    this.civilAssistanceType = 'none',
    this.disabilityLevel,
    this.disabilityType,
    this.isLeftBehindChild = false,
    this.isVeteran = false,
    this.specificIdentity = 'none',
    this.remark,
  });

  final String personId;
  final String name;
  final String gender;
  final String villageId;
  final String populationStatus;
  final String residenceStatus;
  final String? formerName;
  final String? idCardNo;
  final String? birthDate;
  final String? ethnicity;
  final String? politicalStatus;
  final String? photoAttachmentId;
  final String? registeredAddress;
  final String? currentAddress;
  final String? contactPhone;
  final String? employmentStatus;
  final String? educationLevel;
  final String? schoolStatus;
  final String? schoolStage;
  final String? schoolName;
  final String? schoolGrade;
  final String? maritalStatus;
  final String? deathDate;
  final String? workAbilityStatus;
  final String? laborSkillType;
  final bool isReturnEntrepreneur;
  final bool isNewProfessionalFarmer;
  final bool receivesDibao;
  final bool receivesExtremePovertySupport;
  final String civilAssistanceType;
  final String? disabilityLevel;
  final String? disabilityType;
  final bool isLeftBehindChild;
  final bool isVeteran;
  final String specificIdentity;
  final String? remark;
}
