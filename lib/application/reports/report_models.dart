import '../annual/annual_models.dart';
import '../people/person_options.dart';
import '../query/query_models.dart';

class ReportCenterSnapshot {
  const ReportCenterSnapshot({
    required this.templates,
    required this.recentExports,
  });

  const ReportCenterSnapshot.empty()
    : templates = const <ReportTemplate>[],
      recentExports = const <ReportExportLog>[];

  final List<ReportTemplate> templates;
  final List<ReportExportLog> recentExports;
}

class ReportTemplate {
  const ReportTemplate({
    required this.id,
    required this.name,
    required this.templateType,
    required this.templateVersion,
    required this.definition,
    required this.status,
    required this.createdBy,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String name;
  final String templateType;
  final int templateVersion;
  final ReportTemplateDefinition definition;
  final String status;
  final String createdBy;
  final DateTime createdAt;
  final DateTime updatedAt;

  bool get isActive => status == ReportTemplateStatus.active;

  AdvancedQueryCriteria criteriaFor({
    required int year,
    String? villageIdOverride,
  }) {
    return definition.criteriaFor(
      year: year,
      villageIdOverride: villageIdOverride,
    );
  }
}

class ReportTemplateDefinition {
  const ReportTemplateDefinition({
    required this.description,
    required this.criteriaJson,
    required this.columns,
    this.builtinKey,
  });

  factory ReportTemplateDefinition.fromJson(Map<String, Object?> json) {
    final criteria = json['criteria'];
    final columns = json['columns'];
    return ReportTemplateDefinition(
      description: (json['description'] as String?)?.trim() ?? '',
      builtinKey: (json['builtin_key'] as String?)?.trim(),
      criteriaJson: criteria is Map
          ? {
              for (final entry in criteria.entries)
                entry.key.toString(): entry.value,
            }
          : const <String, Object?>{},
      columns: columns is List
          ? [
              for (final column in columns)
                if (column is String && column.trim().isNotEmpty) column.trim(),
            ]
          : ReportColumnCatalog.defaultColumns,
    );
  }

  final String description;
  final String? builtinKey;
  final Map<String, Object?> criteriaJson;
  final List<String> columns;

  Map<String, Object?> toJson() {
    return {
      if (builtinKey != null) 'builtin_key': builtinKey,
      'description': description,
      'criteria': criteriaJson,
      'columns': columns,
    };
  }

  AdvancedQueryCriteria criteriaFor({
    required int year,
    String? villageIdOverride,
  }) {
    final householdFilterName =
        criteriaJson['household_filter'] as String? ?? HouseholdFilter.any.name;
    final householdHeadFilterName =
        criteriaJson['household_head_filter'] as String?;
    final legacyIsHouseholdHead = criteriaJson['is_household_head'] as bool?;
    final householdHeadFilter = householdHeadFilterName == null
        ? switch (legacyIsHouseholdHead) {
            true => HouseholdHeadFilter.head,
            false => HouseholdHeadFilter.member,
            null => HouseholdHeadFilter.any,
          }
        : HouseholdHeadFilter.values.firstWhere(
            (item) => item.name == householdHeadFilterName,
            orElse: () => HouseholdHeadFilter.any,
          );
    return AdvancedQueryCriteria(
      year: year,
      securityType:
          criteriaJson['security_type'] as String? ??
          AnnualRecordOptions.defaultSecurityType,
      keyword: _blankToNull(criteriaJson['keyword'] as String?),
      villageIds: villageIdOverride == null
          ? _criteriaSet(criteriaJson, 'village_ids', 'village_id')
          : {villageIdOverride},
      genders: _criteriaSet(criteriaJson, 'genders', 'gender'),
      minimumAge: _intOrNull(criteriaJson['minimum_age']),
      maximumAge: _intOrNull(criteriaJson['maximum_age']),
      populationStatuses: _criteriaSet(
        criteriaJson,
        'population_statuses',
        'population_status',
      ),
      residenceStatuses: _criteriaSet(
        criteriaJson,
        'residence_statuses',
        'residence_status',
      ),
      educationLevels: _criteriaSet(
        criteriaJson,
        'education_levels',
        'education_level',
      ),
      schoolStatuses: _criteriaSet(
        criteriaJson,
        'school_statuses',
        'school_status',
      ),
      maritalStatuses: _criteriaSet(
        criteriaJson,
        'marital_statuses',
        'marital_status',
      ),
      workAbilityStatuses: _criteriaSet(
        criteriaJson,
        'work_ability_statuses',
        'work_ability_status',
      ),
      employmentStatuses: _criteriaSet(
        criteriaJson,
        'employment_statuses',
        'employment_status',
      ),
      civilAssistanceTypes: _criteriaSet(
        criteriaJson,
        'civil_assistance_types',
        'civil_assistance_type',
      ),
      disabilityTypes: _criteriaSet(
        criteriaJson,
        'disability_types',
        'disability_type',
      ),
      disabilityLevels: _criteriaSet(
        criteriaJson,
        'disability_levels',
        'disability_level',
      ),
      specificIdentities: _criteriaSet(
        criteriaJson,
        'specific_identities',
        'specific_identity',
      ),
      specialGroupCodes: criteriaJson['special_group_only'] == true
          ? QuerySpecialGroupOptions.all.toSet()
          : _stringSet(criteriaJson['special_group_codes']),
      householdFilter: HouseholdFilter.values.firstWhere(
        (item) => item.name == householdFilterName,
        orElse: () => HouseholdFilter.any,
      ),
      householdHeadFilter: householdHeadFilter,
      medicalStatuses: _criteriaSet(
        criteriaJson,
        'medical_statuses',
        'medical_status',
      ),
      socialStatuses: _criteriaSet(
        criteriaJson,
        'social_statuses',
        'social_status',
      ),
      tagIds: _stringSet(criteriaJson['tag_ids']),
      issueCodes: _stringSet(criteriaJson['issue_codes']),
      tagMatchMode: _matchMode(criteriaJson['tag_match_mode']),
      issueMatchMode: _matchMode(criteriaJson['issue_match_mode']),
    );
  }
}

class ReportTemplateDraft {
  const ReportTemplateDraft({
    required this.name,
    required this.templateType,
    required this.description,
    required this.criteriaJson,
    required this.columns,
    this.builtinKey,
  });

  final String name;
  final String templateType;
  final String description;
  final Map<String, Object?> criteriaJson;
  final List<String> columns;
  final String? builtinKey;

  ReportTemplateDefinition get definition => ReportTemplateDefinition(
    description: description,
    builtinKey: builtinKey,
    criteriaJson: criteriaJson,
    columns: columns,
  );
}

class ReportTemplatePreviewRequest {
  const ReportTemplatePreviewRequest({
    required this.templateId,
    required this.year,
    this.villageId,
  });

  final String templateId;
  final int year;
  final String? villageId;

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is ReportTemplatePreviewRequest &&
            templateId == other.templateId &&
            year == other.year &&
            villageId == other.villageId;
  }

  @override
  int get hashCode => Object.hash(templateId, year, villageId);
}

class ReportPreview {
  const ReportPreview({
    required this.template,
    required this.criteria,
    required this.rows,
  });

  final ReportTemplate template;
  final AdvancedQueryCriteria criteria;
  final List<AdvancedQueryPersonRow> rows;

  int get rowCount => rows.length;
  int get issueCount =>
      rows.where((row) => row.matchedIssueCodes.isNotEmpty).length;
  int get medicalMissingCount =>
      rows.where((row) => row.medicalRecordId == null).length;
  int get socialMissingCount =>
      rows.where((row) => row.socialSecurityRecordId == null).length;
  int get villageCount => rows.map((row) => row.villageId).toSet().length;
  List<AdvancedQueryPersonRow> get sampleRows => rows.take(8).toList();
}

class ReportExportLog {
  const ReportExportLog({
    required this.id,
    required this.exportType,
    required this.targetObjectType,
    required this.rowCount,
    required this.fileName,
    required this.fileDigestHmac,
    required this.createdBy,
    required this.createdAt,
    this.queryJson,
    this.templateId,
    this.templateName,
    this.templateVersion,
    this.batchId,
  });

  final String id;
  final String exportType;
  final String targetObjectType;
  final String? queryJson;
  final int rowCount;
  final String fileName;
  final String fileDigestHmac;
  final String? templateId;
  final String? templateName;
  final int? templateVersion;
  final String createdBy;
  final DateTime createdAt;
  final String? batchId;
}

class ReportExportResult {
  const ReportExportResult({
    required this.exportId,
    required this.filePath,
    required this.fileName,
    required this.rowCount,
    required this.fileDigestHmac,
  });

  final String exportId;
  final String filePath;
  final String fileName;
  final int rowCount;
  final String fileDigestHmac;
}

class ReportTemplateStatus {
  const ReportTemplateStatus._();

  static const active = 'active';
  static const inactive = 'inactive';
  static const superseded = 'superseded';
  static const deleted = 'deleted';

  static String label(String status) {
    return switch (status) {
      active => '启用',
      inactive => '停用',
      superseded => '历史版本',
      deleted => '已删除',
      _ => status,
    };
  }
}

class ReportTemplateType {
  const ReportTemplateType._();

  static const personRoster = 'person_roster';
  static const insurance = 'insurance';
  static const dataQuality = 'data_quality';
  static const custom = 'custom';

  static const all = [personRoster, insurance, dataQuality, custom];

  static String label(String type) {
    return switch (type) {
      personRoster => '人口名册',
      insurance => '医保社保',
      dataQuality => '数据核查',
      custom => '自定义',
      _ => type,
    };
  }
}

class ReportColumnCatalog {
  const ReportColumnCatalog._();

  static const year = 'year';
  static const securityType = 'security_type';
  static const personId = 'person_id';
  static const name = 'name';
  static const gender = 'gender';
  static const idCardNo = 'id_card_no';
  static const populationStatus = 'population_status';
  static const educationLevel = 'education_level';
  static const schoolStatus = 'school_status';
  static const maritalStatus = 'marital_status';
  static const workAbilityStatus = 'work_ability_status';
  static const employmentStatus = 'employment_status';
  static const specialGroups = 'special_groups';
  static const villageName = 'village_name';
  static const householdNo = 'household_no';
  static const relationToHead = 'relation_to_head';
  static const isHouseholdHead = 'is_household_head';
  static const medicalStatusCode = 'medical_status_code';
  static const medicalStatus = 'medical_status';
  static const socialStatusCode = 'social_status_code';
  static const socialStatus = 'social_status';
  static const tags = 'tags';
  static const issues = 'issues';

  static const defaultColumns = [
    year,
    securityType,
    personId,
    name,
    gender,
    idCardNo,
    populationStatus,
    educationLevel,
    schoolStatus,
    maritalStatus,
    workAbilityStatus,
    employmentStatus,
    specialGroups,
    villageName,
    householdNo,
    relationToHead,
    isHouseholdHead,
    medicalStatusCode,
    medicalStatus,
    socialStatusCode,
    socialStatus,
    tags,
    issues,
  ];

  static const all = defaultColumns;

  static String label(String column) {
    return switch (column) {
      year => '年度',
      securityType => '社保险种',
      personId => '人员ID',
      name => '姓名',
      gender => '性别',
      idCardNo => '身份证号',
      populationStatus => '人口状态',
      educationLevel => '最高学历',
      schoolStatus => '在校状态',
      maritalStatus => '婚姻状态',
      workAbilityStatus => '劳动能力',
      employmentStatus => '就业状态',
      specialGroups => '特殊群体',
      villageName => '所属村',
      householdNo => '户号',
      relationToHead => '与户主关系',
      isHouseholdHead => '是否户主',
      medicalStatusCode => '医保状态码',
      medicalStatus => '医保状态',
      socialStatusCode => '社保状态码',
      socialStatus => '社保状态',
      tags => '扩展标签',
      issues => '异常标签',
      _ => column,
    };
  }

  static String groupLabel(String column) {
    return switch (column) {
      year || securityType || personId => '范围与标识',
      name || gender || idCardNo || populationStatus => '人员基本信息',
      educationLevel ||
      schoolStatus ||
      maritalStatus ||
      workAbilityStatus ||
      employmentStatus ||
      specialGroups => '人口画像',
      villageName || householdNo || relationToHead || isHouseholdHead => '村户信息',
      medicalStatusCode ||
      medicalStatus ||
      socialStatusCode ||
      socialStatus => '年度业务',
      tags || issues => '标签与核查',
      _ => '其他',
    };
  }

  static Object? valueFor(
    String column,
    AdvancedQueryCriteria criteria,
    AdvancedQueryPersonRow row,
  ) {
    return switch (column) {
      year => criteria.year,
      securityType => criteria.securityType,
      personId => row.personId,
      name => row.name,
      gender => row.gender,
      idCardNo => row.idCardNo,
      populationStatus => row.populationStatus,
      educationLevel => PersonOptions.educationLevelLabel(row.educationLevel),
      schoolStatus => PersonOptions.schoolStatusLabel(row.schoolStatus),
      maritalStatus => PersonOptions.maritalStatusLabel(row.maritalStatus),
      workAbilityStatus => PersonOptions.workAbilityStatusLabel(
        row.workAbilityStatus,
      ),
      employmentStatus => PersonOptions.employmentStatusLabel(
        row.employmentStatus,
      ),
      specialGroups => row.specialGroupSummary,
      villageName => row.villageName,
      householdNo => row.householdNo,
      relationToHead => row.relationToHead,
      isHouseholdHead => row.isHouseholdHead ? '是' : '否',
      medicalStatusCode => row.medicalStatus ?? 'not_recorded',
      medicalStatus => AnnualRecordOptions.statusLabel(row.medicalStatus),
      socialStatusCode => row.socialSecurityStatus ?? 'not_recorded',
      socialStatus => AnnualRecordOptions.statusLabel(row.socialSecurityStatus),
      tags => row.tagSummary,
      issues => _issueText(row.matchedIssueCodes),
      _ => '',
    };
  }

  static String _issueText(Set<String> issueCodes) {
    if (issueCodes.isEmpty) return '';
    final sorted = issueCodes.toList()..sort();
    return sorted.map(QueryIssueOptions.label).join('；');
  }
}

class ReportException implements Exception {
  const ReportException(this.message);

  final String message;

  @override
  String toString() => message;
}

Set<String> _stringSet(Object? value) {
  if (value is! List) return const <String>{};
  return {
    for (final item in value)
      if (item is String && item.trim().isNotEmpty) item.trim(),
  };
}

int? _intOrNull(Object? value) {
  if (value is int) return value;
  if (value is num) return value.toInt();
  if (value is String) return int.tryParse(value.trim());
  return null;
}

Set<String> _criteriaSet(
  Map<String, Object?> json,
  String pluralKey,
  String legacyKey,
) {
  final values = _stringSet(json[pluralKey]);
  if (values.isNotEmpty) return values;
  final legacy = _blankToNull(json[legacyKey] as String?);
  return legacy == null ? const <String>{} : {legacy};
}

QueryMatchMode _matchMode(Object? value) {
  return value == QueryMatchMode.all.name
      ? QueryMatchMode.all
      : QueryMatchMode.any;
}

String? _blankToNull(String? value) {
  final trimmed = value?.trim();
  return trimmed == null || trimmed.isEmpty ? null : trimmed;
}
