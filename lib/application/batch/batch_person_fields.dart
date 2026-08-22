import '../people/person_options.dart';

enum BatchPersonFieldGroup {
  identity,
  locationAndStatus,
  contact,
  educationAndMarriage,
  employment,
  specialInformation,
  supplementary,
}

enum BatchPersonFieldValueType { text, date, option, boolean, village }

class BatchPersonFieldDefinition {
  const BatchPersonFieldDefinition({
    required this.key,
    required this.label,
    required this.group,
    required this.valueType,
    this.options = const <PersonOption>[],
    this.canClear = true,
    this.isSensitive = false,
    this.isHighRisk = false,
  });

  final String key;
  final String label;
  final BatchPersonFieldGroup group;
  final BatchPersonFieldValueType valueType;
  final List<PersonOption> options;
  final bool canClear;
  final bool isSensitive;
  final bool isHighRisk;

  String get groupLabel => switch (group) {
    BatchPersonFieldGroup.identity => '基础身份',
    BatchPersonFieldGroup.locationAndStatus => '归属与状态',
    BatchPersonFieldGroup.contact => '地址与联系',
    BatchPersonFieldGroup.educationAndMarriage => '教育与婚姻',
    BatchPersonFieldGroup.employment => '就业与劳动',
    BatchPersonFieldGroup.specialInformation => '专项信息',
    BatchPersonFieldGroup.supplementary => '补充信息',
  };
}

class BatchPersonFieldCatalog {
  const BatchPersonFieldCatalog._();

  static final fields = <BatchPersonFieldDefinition>[
    BatchPersonFieldDefinition(
      key: 'name',
      label: '姓名',
      group: BatchPersonFieldGroup.identity,
      valueType: BatchPersonFieldValueType.text,
      canClear: false,
      isSensitive: true,
      isHighRisk: true,
    ),
    BatchPersonFieldDefinition(
      key: 'former_name',
      label: '曾用名',
      group: BatchPersonFieldGroup.identity,
      valueType: BatchPersonFieldValueType.text,
      isSensitive: true,
    ),
    BatchPersonFieldDefinition(
      key: 'gender',
      label: '性别',
      group: BatchPersonFieldGroup.identity,
      valueType: BatchPersonFieldValueType.option,
      options: PersonOptions.genders,
      canClear: false,
    ),
    BatchPersonFieldDefinition(
      key: 'id_card_no',
      label: '身份证号',
      group: BatchPersonFieldGroup.identity,
      valueType: BatchPersonFieldValueType.text,
      canClear: false,
      isSensitive: true,
      isHighRisk: true,
    ),
    BatchPersonFieldDefinition(
      key: 'birth_date',
      label: '出生日期',
      group: BatchPersonFieldGroup.identity,
      valueType: BatchPersonFieldValueType.date,
      isSensitive: true,
      isHighRisk: true,
    ),
    BatchPersonFieldDefinition(
      key: 'ethnicity',
      label: '民族',
      group: BatchPersonFieldGroup.identity,
      valueType: BatchPersonFieldValueType.option,
      options: [
        for (final value in PersonOptions.ethnicityOptions)
          PersonOption(code: value, label: value),
      ],
      canClear: false,
    ),
    BatchPersonFieldDefinition(
      key: 'political_status',
      label: '政治面貌',
      group: BatchPersonFieldGroup.identity,
      valueType: BatchPersonFieldValueType.option,
      options: [
        for (final value in PersonOptions.politicalStatuses)
          PersonOption(code: value, label: value),
      ],
    ),
    BatchPersonFieldDefinition(
      key: 'current_village_id',
      label: '所属村',
      group: BatchPersonFieldGroup.locationAndStatus,
      valueType: BatchPersonFieldValueType.village,
      canClear: false,
      isHighRisk: true,
    ),
    BatchPersonFieldDefinition(
      key: 'population_status',
      label: '人口状态',
      group: BatchPersonFieldGroup.locationAndStatus,
      valueType: BatchPersonFieldValueType.option,
      options: PersonOptions.populationStatuses,
      canClear: false,
      isHighRisk: true,
    ),
    BatchPersonFieldDefinition(
      key: 'residence_status',
      label: '居住状态',
      group: BatchPersonFieldGroup.locationAndStatus,
      valueType: BatchPersonFieldValueType.option,
      options: PersonOptions.residenceStatuses,
      canClear: false,
    ),
    BatchPersonFieldDefinition(
      key: 'registered_address',
      label: '户籍地址',
      group: BatchPersonFieldGroup.contact,
      valueType: BatchPersonFieldValueType.text,
      canClear: false,
      isSensitive: true,
    ),
    BatchPersonFieldDefinition(
      key: 'current_address',
      label: '现住址',
      group: BatchPersonFieldGroup.contact,
      valueType: BatchPersonFieldValueType.text,
      canClear: false,
      isSensitive: true,
    ),
    BatchPersonFieldDefinition(
      key: 'contact_phone',
      label: '联系电话',
      group: BatchPersonFieldGroup.contact,
      valueType: BatchPersonFieldValueType.text,
      isSensitive: true,
      isHighRisk: true,
    ),
    BatchPersonFieldDefinition(
      key: 'education_level',
      label: '文化程度',
      group: BatchPersonFieldGroup.educationAndMarriage,
      valueType: BatchPersonFieldValueType.option,
      options: PersonOptions.educationLevels,
      canClear: false,
    ),
    BatchPersonFieldDefinition(
      key: 'school_status',
      label: '在校状态',
      group: BatchPersonFieldGroup.educationAndMarriage,
      valueType: BatchPersonFieldValueType.option,
      options: PersonOptions.schoolStatuses,
      canClear: false,
    ),
    BatchPersonFieldDefinition(
      key: 'school_stage',
      label: '就读阶段',
      group: BatchPersonFieldGroup.educationAndMarriage,
      valueType: BatchPersonFieldValueType.option,
      options: PersonOptions.schoolStages,
    ),
    BatchPersonFieldDefinition(
      key: 'school_name',
      label: '学校名称',
      group: BatchPersonFieldGroup.educationAndMarriage,
      valueType: BatchPersonFieldValueType.text,
    ),
    BatchPersonFieldDefinition(
      key: 'school_grade',
      label: '年级/班级',
      group: BatchPersonFieldGroup.educationAndMarriage,
      valueType: BatchPersonFieldValueType.text,
    ),
    BatchPersonFieldDefinition(
      key: 'marital_status',
      label: '婚姻状况',
      group: BatchPersonFieldGroup.educationAndMarriage,
      valueType: BatchPersonFieldValueType.option,
      options: PersonOptions.maritalStatuses,
      canClear: false,
    ),
    BatchPersonFieldDefinition(
      key: 'employment_status',
      label: '就业状态',
      group: BatchPersonFieldGroup.employment,
      valueType: BatchPersonFieldValueType.option,
      options: PersonOptions.employmentStatuses,
    ),
    BatchPersonFieldDefinition(
      key: 'work_ability_status',
      label: '劳动能力',
      group: BatchPersonFieldGroup.employment,
      valueType: BatchPersonFieldValueType.option,
      options: PersonOptions.workAbilityStatuses,
      canClear: false,
    ),
    BatchPersonFieldDefinition(
      key: 'labor_skill_type',
      label: '技能类型',
      group: BatchPersonFieldGroup.employment,
      valueType: BatchPersonFieldValueType.option,
      options: PersonOptions.laborSkillTypes,
    ),
    BatchPersonFieldDefinition(
      key: 'is_return_entrepreneur',
      label: '返乡创业',
      group: BatchPersonFieldGroup.employment,
      valueType: BatchPersonFieldValueType.boolean,
      canClear: false,
    ),
    BatchPersonFieldDefinition(
      key: 'is_new_professional_farmer',
      label: '新型职业农民',
      group: BatchPersonFieldGroup.employment,
      valueType: BatchPersonFieldValueType.boolean,
      canClear: false,
    ),
    BatchPersonFieldDefinition(
      key: 'civil_assistance_type',
      label: '民政救助',
      group: BatchPersonFieldGroup.specialInformation,
      valueType: BatchPersonFieldValueType.option,
      options: PersonOptions.civilAssistanceTypes,
      canClear: false,
    ),
    BatchPersonFieldDefinition(
      key: 'disability_type',
      label: '残疾类型',
      group: BatchPersonFieldGroup.specialInformation,
      valueType: BatchPersonFieldValueType.option,
      options: PersonOptions.disabilityTypes,
    ),
    BatchPersonFieldDefinition(
      key: 'disability_level',
      label: '残疾等级',
      group: BatchPersonFieldGroup.specialInformation,
      valueType: BatchPersonFieldValueType.option,
      options: PersonOptions.disabilityLevels,
    ),
    BatchPersonFieldDefinition(
      key: 'specific_identity',
      label: '特定身份',
      group: BatchPersonFieldGroup.specialInformation,
      valueType: BatchPersonFieldValueType.option,
      options: PersonOptions.specificIdentities,
      canClear: false,
    ),
    BatchPersonFieldDefinition(
      key: 'death_date',
      label: '死亡日期',
      group: BatchPersonFieldGroup.supplementary,
      valueType: BatchPersonFieldValueType.date,
      isHighRisk: true,
    ),
    BatchPersonFieldDefinition(
      key: 'remark',
      label: '备注',
      group: BatchPersonFieldGroup.supplementary,
      valueType: BatchPersonFieldValueType.text,
    ),
  ];

  static BatchPersonFieldDefinition? tryFind(String key) {
    for (final field in fields) {
      if (field.key == key) return field;
    }
    return null;
  }

  static BatchPersonFieldDefinition find(String key) {
    return tryFind(key) ?? (throw ArgumentError.value(key, 'key', '未知人员批量字段'));
  }
}
