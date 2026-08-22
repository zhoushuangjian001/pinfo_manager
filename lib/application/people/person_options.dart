class PersonOption {
  const PersonOption({required this.code, required this.label});

  final String code;
  final String label;
}

class PersonOptions {
  const PersonOptions._();

  static const genders = [
    PersonOption(code: '男', label: '男'),
    PersonOption(code: '女', label: '女'),
    PersonOption(code: '未知', label: '未知'),
  ];

  static const populationStatuses = [
    PersonOption(code: 'normal', label: '正常'),
    PersonOption(code: '迁入', label: '迁入'),
    PersonOption(code: '迁出', label: '迁出'),
    PersonOption(code: '死亡', label: '死亡'),
    PersonOption(code: '注销', label: '注销'),
    PersonOption(code: '失联', label: '失联'),
    PersonOption(code: '暂住', label: '暂住'),
  ];

  static const residenceStatuses = [
    PersonOption(code: 'resident_village', label: '常住本村'),
    PersonOption(code: 'temporary_out', label: '临时外出'),
    PersonOption(code: 'long_term_out', label: '长期外出'),
    PersonOption(code: 'returned', label: '返乡居住'),
    PersonOption(code: 'inflow', label: '外来居住'),
    PersonOption(code: 'unknown', label: '未核实'),
  ];

  static const employmentStatuses = [
    PersonOption(code: 'farming', label: '务农'),
    PersonOption(code: 'migrant_work', label: '外出务工'),
    PersonOption(code: 'local_work', label: '本地务工'),
    PersonOption(code: 'flexible', label: '灵活就业'),
    PersonOption(code: 'self_employed', label: '个体经营'),
    PersonOption(code: 'unemployed', label: '无业'),
    PersonOption(code: 'student', label: '学生'),
    PersonOption(code: 'retired', label: '退休'),
    PersonOption(code: 'unable_to_work', label: '无劳动能力'),
    PersonOption(code: 'unknown', label: '未核实'),
  ];

  static const educationLevels = [
    PersonOption(code: 'no_school', label: '未上学'),
    PersonOption(code: 'primary', label: '小学'),
    PersonOption(code: 'junior_middle', label: '初中'),
    PersonOption(code: 'high_school', label: '高中'),
    PersonOption(code: 'secondary_vocational', label: '中专/中职'),
    PersonOption(code: 'college', label: '大专'),
    PersonOption(code: 'bachelor', label: '本科'),
    PersonOption(code: 'graduate', label: '研究生及以上'),
    PersonOption(code: 'unknown', label: '未核实'),
  ];

  static const schoolStatuses = [
    PersonOption(code: 'in_school', label: '在校'),
    PersonOption(code: 'not_in_school', label: '未在校'),
    PersonOption(code: 'dropout', label: '辍学'),
    PersonOption(code: 'lost_school', label: '失学'),
    PersonOption(code: 'graduated', label: '已毕业'),
    PersonOption(code: 'not_applicable', label: '不适用'),
    PersonOption(code: 'unknown', label: '未核实'),
  ];

  static const schoolStages = [
    PersonOption(code: 'kindergarten', label: '幼儿园'),
    PersonOption(code: 'primary', label: '小学'),
    PersonOption(code: 'junior_middle', label: '初中'),
    PersonOption(code: 'high_school', label: '高中'),
    PersonOption(code: 'college', label: '大学/高职'),
    PersonOption(code: 'other', label: '其他'),
    PersonOption(code: 'unknown', label: '未核实'),
  ];

  static const maritalStatuses = [
    PersonOption(code: 'unmarried', label: '未婚'),
    PersonOption(code: 'married', label: '已婚'),
    PersonOption(code: 'divorced', label: '离异'),
    PersonOption(code: 'widowed', label: '丧偶'),
    PersonOption(code: 'unknown', label: '未核实'),
  ];

  static const workAbilityStatuses = [
    PersonOption(code: 'able', label: '有劳动能力'),
    PersonOption(code: 'limited', label: '部分劳动能力'),
    PersonOption(code: 'unable', label: '无劳动能力'),
    PersonOption(code: 'unknown', label: '未核实'),
  ];

  static const laborSkillTypes = [
    PersonOption(code: 'electrician', label: '电工'),
    PersonOption(code: 'welder', label: '焊工'),
    PersonOption(code: 'driver', label: '驾驶员'),
    PersonOption(code: 'chef', label: '厨师'),
    PersonOption(code: 'nursing', label: '护理员'),
    PersonOption(code: 'ecommerce', label: '电商运营'),
    PersonOption(code: 'mechanic', label: '农机手'),
    PersonOption(code: 'other', label: '其他技能'),
    PersonOption(code: 'none', label: '无技能登记'),
  ];

  static const disabilityLevels = [
    PersonOption(code: 'level_1', label: '一级'),
    PersonOption(code: 'level_2', label: '二级'),
    PersonOption(code: 'level_3', label: '三级'),
    PersonOption(code: 'level_4', label: '四级'),
    PersonOption(code: 'unknown', label: '未核实'),
    PersonOption(code: 'none', label: '无'),
  ];

  static const disabilityTypes = [
    PersonOption(code: 'visual', label: '视力'),
    PersonOption(code: 'hearing', label: '听力'),
    PersonOption(code: 'speech', label: '言语'),
    PersonOption(code: 'physical', label: '肢体'),
    PersonOption(code: 'intellectual', label: '智力'),
    PersonOption(code: 'mental', label: '精神'),
    PersonOption(code: 'multiple', label: '多重'),
    PersonOption(code: 'other', label: '其他'),
    PersonOption(code: 'none', label: '无'),
  ];

  static const civilAssistanceTypes = [
    PersonOption(code: 'none', label: '无'),
    PersonOption(code: 'dibao', label: '低保人口'),
    PersonOption(code: 'extreme_poverty_support', label: '特困供养'),
    PersonOption(code: 'low_income_edge', label: '低保边缘'),
    PersonOption(code: 'rigid_expenditure_difficulty', label: '刚性支出困难'),
    PersonOption(code: 'temporary_assistance', label: '临时救助'),
  ];

  static const specificIdentities = [
    PersonOption(code: 'none', label: '无'),
    PersonOption(code: 'left_behind_child', label: '留守儿童'),
    PersonOption(code: 'veteran', label: '退役军人'),
    PersonOption(code: 'preferential_care', label: '优抚对象'),
    PersonOption(code: 'returned_overseas_chinese', label: '归侨侨眷'),
    PersonOption(code: 'hong_kong_macao_taiwan_resident', label: '港澳台居民'),
    PersonOption(code: 'foreign_national', label: '外籍人员'),
  ];

  static const ethnicityOptions = [
    '汉族',
    '蒙古族',
    '回族',
    '藏族',
    '维吾尔族',
    '苗族',
    '彝族',
    '壮族',
    '布依族',
    '朝鲜族',
    '满族',
    '侗族',
    '瑶族',
    '白族',
    '土家族',
    '哈尼族',
    '哈萨克族',
    '傣族',
    '黎族',
    '傈僳族',
    '佤族',
    '畲族',
    '高山族',
    '拉祜族',
    '水族',
    '东乡族',
    '纳西族',
    '景颇族',
    '柯尔克孜族',
    '土族',
    '达斡尔族',
    '仫佬族',
    '羌族',
    '布朗族',
    '撒拉族',
    '毛南族',
    '仡佬族',
    '锡伯族',
    '阿昌族',
    '普米族',
    '塔吉克族',
    '怒族',
    '乌孜别克族',
    '俄罗斯族',
    '鄂温克族',
    '德昂族',
    '保安族',
    '裕固族',
    '京族',
    '塔塔尔族',
    '独龙族',
    '鄂伦春族',
    '赫哲族',
    '门巴族',
    '珞巴族',
    '基诺族',
  ];

  static const politicalStatuses = [
    '中共党员',
    '中共预备党员',
    '共青团员',
    '民革党员',
    '民盟盟员',
    '民建会员',
    '民进会员',
    '农工党党员',
    '致公党党员',
    '九三学社社员',
    '台盟盟员',
    '无党派人士',
    '群众',
  ];

  static bool isGender(String value) => _containsCode(genders, value);

  static bool isPopulationStatus(String value) {
    final normalized = normalizePopulationStatus(value);
    return _containsCode(populationStatuses, normalized);
  }

  static bool isResidenceStatus(String value) =>
      _containsCode(residenceStatuses, value);

  static bool isEmploymentStatus(String? value) {
    final cleaned = value?.trim();
    if (cleaned == null || cleaned.isEmpty) return true;
    return _containsCode(employmentStatuses, cleaned);
  }

  static bool isEducationLevel(String? value) =>
      _nullableContainsCode(educationLevels, value);

  static bool isSchoolStatus(String? value) =>
      _nullableContainsCode(schoolStatuses, value);

  static bool isSchoolStage(String? value) =>
      _nullableContainsCode(schoolStages, value);

  static bool isMaritalStatus(String? value) =>
      _nullableContainsCode(maritalStatuses, value);

  static bool isWorkAbilityStatus(String? value) =>
      _nullableContainsCode(workAbilityStatuses, value);

  static bool isLaborSkillType(String? value) =>
      _nullableContainsCode(laborSkillTypes, value);

  static bool isDisabilityLevel(String? value) =>
      _nullableContainsCode(disabilityLevels, value);

  static bool isDisabilityType(String? value) =>
      _nullableContainsCode(disabilityTypes, value);

  static bool isSpecificIdentity(String? value) =>
      _nullableContainsCode(specificIdentities, value);

  static bool isCivilAssistanceType(String? value) =>
      _nullableContainsCode(civilAssistanceTypes, value);

  static String normalizeCivilAssistanceType(String? value) {
    final cleaned = value?.trim() ?? '';
    return _containsCode(civilAssistanceTypes, cleaned) ? cleaned : 'none';
  }

  static String normalizeSpecificIdentity(String? value) {
    final cleaned = value?.trim() ?? '';
    return _containsCode(specificIdentities, cleaned) ? cleaned : 'none';
  }

  static String normalizePopulationStatus(String value) {
    final cleaned = value.trim();
    return switch (cleaned) {
      '' => 'normal',
      '正常' => 'normal',
      'dead' || 'death' || 'deceased' => '死亡',
      'moved_in' => '迁入',
      'moved_out' => '迁出',
      'cancelled' => '注销',
      'missing' => '失联',
      'temporary' => '暂住',
      _ => cleaned,
    };
  }

  static String populationStatusLabel(String code) {
    return _labelFor(populationStatuses, normalizePopulationStatus(code));
  }

  static String residenceStatusLabel(String? code) {
    return _labelFor(residenceStatuses, code, emptyLabel: '未核实');
  }

  static String employmentStatusLabel(String? code) {
    return _labelFor(employmentStatuses, code, emptyLabel: '未填写');
  }

  static String educationLevelLabel(String? code) {
    return _labelFor(educationLevels, code, emptyLabel: '未核实');
  }

  static String schoolStatusLabel(String? code) {
    return _labelFor(schoolStatuses, code, emptyLabel: '未核实');
  }

  static String schoolStageLabel(String? code) {
    return _labelFor(schoolStages, code, emptyLabel: '未核实');
  }

  static String maritalStatusLabel(String? code) {
    return _labelFor(maritalStatuses, code, emptyLabel: '未核实');
  }

  static String workAbilityStatusLabel(String? code) {
    return _labelFor(workAbilityStatuses, code, emptyLabel: '未核实');
  }

  static String laborSkillTypeLabel(String? code) {
    return _labelFor(laborSkillTypes, code, emptyLabel: '无技能登记');
  }

  static String disabilityLevelLabel(String? code) {
    return _labelFor(disabilityLevels, code, emptyLabel: '无');
  }

  static String disabilityTypeLabel(String? code) {
    return _labelFor(disabilityTypes, code, emptyLabel: '无');
  }

  static String specificIdentityLabel(String? code) {
    return _labelFor(specificIdentities, code, emptyLabel: '无');
  }

  static String civilAssistanceTypeLabel(String? code) {
    return _labelFor(civilAssistanceTypes, code, emptyLabel: '无');
  }

  static bool _containsCode(List<PersonOption> options, String value) {
    final cleaned = value.trim();
    return options.any((option) => option.code == cleaned);
  }

  static bool _nullableContainsCode(List<PersonOption> options, String? value) {
    final cleaned = value?.trim();
    if (cleaned == null || cleaned.isEmpty) return true;
    return _containsCode(options, cleaned);
  }

  static String _labelFor(
    List<PersonOption> options,
    String? code, {
    String emptyLabel = '未填写',
  }) {
    final cleaned = code?.trim();
    if (cleaned == null || cleaned.isEmpty) return emptyLabel;
    for (final option in options) {
      if (option.code == cleaned) return option.label;
    }
    return cleaned;
  }
}
