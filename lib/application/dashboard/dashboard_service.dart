import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sqlite3/sqlite3.dart';

import '../../app/session/package_session.dart';
import '../annual/annual_models.dart';
import '../common/write_context.dart';
import '../people/person_options.dart';
import 'dashboard_models.dart';

final dashboardServiceProvider = Provider<DashboardService>(
  (ref) => const DashboardService(),
);

final townDashboardProvider = FutureProvider.autoDispose
    .family<TownDashboardData, DashboardFilter>((ref, filter) async {
      final context = ref.watch(currentWriteContextProvider);
      if (context == null) {
        return TownDashboardData.empty(filter);
      }
      return ref
          .watch(dashboardServiceProvider)
          .getTownDashboard(context, filter);
    });

final villageDashboardProvider = FutureProvider.autoDispose
    .family<VillageDashboardData?, VillageDashboardRequest>((
      ref,
      request,
    ) async {
      final context = ref.watch(currentWriteContextProvider);
      if (context == null) return null;
      return ref
          .watch(dashboardServiceProvider)
          .getVillageDashboard(context, request.villageId, request.filter);
    });

class DashboardService {
  const DashboardService();

  static const _ageStageCodes = [
    'age_0_6',
    'age_7_14',
    'age_15_35',
    'age_36_59',
    'age_60_plus',
  ];

  Future<TownDashboardData> getTownDashboard(
    WriteContext context,
    DashboardFilter filter,
  ) async {
    _validateFilter(filter);
    final database = context.database.raw;
    final stats = _personStats(database);

    return TownDashboardData(
      year: filter.year,
      securityType: filter.securityType,
      townName: _townName(database),
      villageCount: _villageCount(database),
      totalPeople: stats.totalPeople,
      residentPeople: stats.residentPeople,
      normalPeople: stats.normalPeople,
      deceasedPeople: stats.deceasedPeople,
      malePeople: stats.malePeople,
      femalePeople: stats.femalePeople,
      householdCount: _householdCount(database),
      populationStatusCounts: _personStatusCounts(database),
      genderCounts: _genderCounts(database),
      ageBandCounts: _ageBandCounts(database, filter: filter),
      residenceStatusCounts: _residenceStatusCounts(database),
      employmentStatusCounts: _employmentStatusCounts(database),
      householdStructureCounts: _householdStructureCounts(
        database,
        filter: filter,
      ),
      medicalStatusCounts: _medicalStatusCounts(database, filter: filter),
      socialStatusCounts: _socialStatusCounts(database, filter: filter),
      villages: _villageSummaries(database, filter),
      issues: _issueCounts(database, filter: filter),
      ageStructure: _ageStructure(database, filter: filter),
      education: _educationData(database, filter: filter),
      fertility: _fertilityData(database, filter: filter),
      labor: _laborData(database, filter: filter),
      specialGroups: _specialGroupData(database, filter: filter),
    );
  }

  Future<VillageDashboardData?> getVillageDashboard(
    WriteContext context,
    String villageId,
    DashboardFilter filter,
  ) async {
    _validateFilter(filter);
    final database = context.database.raw;
    final villageName = _villageName(database, villageId);
    if (villageName == null) return null;
    final stats = _personStats(database, villageId: villageId);

    return VillageDashboardData(
      year: filter.year,
      securityType: filter.securityType,
      villageId: villageId,
      villageName: villageName,
      totalPeople: stats.totalPeople,
      residentPeople: stats.residentPeople,
      normalPeople: stats.normalPeople,
      deceasedPeople: stats.deceasedPeople,
      malePeople: stats.malePeople,
      femalePeople: stats.femalePeople,
      householdCount: _householdCount(database, villageId: villageId),
      populationStatusCounts: _personStatusCounts(
        database,
        villageId: villageId,
      ),
      genderCounts: _genderCounts(database, villageId: villageId),
      ageBandCounts: _ageBandCounts(
        database,
        filter: filter,
        villageId: villageId,
      ),
      residenceStatusCounts: _residenceStatusCounts(
        database,
        villageId: villageId,
      ),
      employmentStatusCounts: _employmentStatusCounts(
        database,
        villageId: villageId,
      ),
      householdStructureCounts: _householdStructureCounts(
        database,
        filter: filter,
        villageId: villageId,
      ),
      medicalStatusCounts: _medicalStatusCounts(
        database,
        filter: filter,
        villageId: villageId,
      ),
      socialStatusCounts: _socialStatusCounts(
        database,
        filter: filter,
        villageId: villageId,
      ),
      issues: _issueCounts(database, filter: filter, villageId: villageId),
      ageStructure: _ageStructure(
        database,
        filter: filter,
        villageId: villageId,
      ),
      education: _educationData(database, filter: filter, villageId: villageId),
      fertility: _fertilityData(database, filter: filter, villageId: villageId),
      labor: _laborData(database, filter: filter, villageId: villageId),
      specialGroups: _specialGroupData(
        database,
        filter: filter,
        villageId: villageId,
      ),
    );
  }

  _PersonStats _personStats(Database database, {String? villageId}) {
    final rows = database.select(
      '''
      SELECT COUNT(*) AS total_people,
             SUM(CASE WHEN ${_residentPopulationCondition('p')} THEN 1 ELSE 0 END)
               AS resident_people,
             SUM(CASE WHEN p.population_status IN ('normal', '正常') THEN 1 ELSE 0 END)
               AS normal_people,
             SUM(CASE WHEN p.population_status IN ('dead', 'death', 'deceased', '死亡') THEN 1 ELSE 0 END)
               AS deceased_people,
             SUM(CASE WHEN p.gender = '男' THEN 1 ELSE 0 END) AS male_people,
             SUM(CASE WHEN p.gender = '女' THEN 1 ELSE 0 END) AS female_people
      FROM persons p
      WHERE p.status <> 'deleted'
        ${villageId == null ? '' : 'AND p.current_village_id = ?'};
      ''',
      [?villageId],
    );
    final row = rows.single;
    return _PersonStats(
      totalPeople: _intValue(row['total_people']),
      residentPeople: _intValue(row['resident_people']),
      normalPeople: _intValue(row['normal_people']),
      deceasedPeople: _intValue(row['deceased_people']),
      malePeople: _intValue(row['male_people']),
      femalePeople: _intValue(row['female_people']),
    );
  }

  List<DashboardStatusCount> _personStatusCounts(
    Database database, {
    String? villageId,
  }) {
    final rows = database.select(
      '''
      SELECT COALESCE(NULLIF(TRIM(p.population_status), ''), 'unknown') AS code,
             COUNT(*) AS count
      FROM persons p
      WHERE p.status <> 'deleted'
        ${villageId == null ? '' : 'AND p.current_village_id = ?'}
      GROUP BY code
      ORDER BY count DESC, code;
      ''',
      [?villageId],
    );
    return [
      for (final row in rows)
        DashboardStatusCount(
          code: row['code'] as String,
          label: _populationStatusLabel(row['code'] as String),
          count: _intValue(row['count']),
        ),
    ];
  }

  List<DashboardStatusCount> _genderCounts(
    Database database, {
    String? villageId,
  }) {
    final rows = database.select(
      '''
      SELECT COALESCE(NULLIF(TRIM(p.gender), ''), 'unknown') AS code,
             COUNT(*) AS count
      FROM persons p
      WHERE p.status <> 'deleted'
        ${villageId == null ? '' : 'AND p.current_village_id = ?'}
      GROUP BY code
      ORDER BY count DESC, code;
      ''',
      [?villageId],
    );
    return [
      for (final row in rows)
        DashboardStatusCount(
          code: row['code'] as String,
          label: _genderLabel(row['code'] as String),
          count: _intValue(row['count']),
        ),
    ];
  }

  List<DashboardStatusCount> _ageBandCounts(
    Database database, {
    required DashboardFilter filter,
    String? villageId,
  }) {
    final asOfDate = '${filter.year.toString().padLeft(4, '0')}-12-31';
    final rows = database.select(
      '''
      WITH person_age AS (
        SELECT CASE
                 WHEN p.birth_date IS NULL
                   OR TRIM(p.birth_date) = ''
                   OR date(p.birth_date) IS NULL
                 THEN NULL
                 ELSE
                   CAST(strftime('%Y', ?) AS INTEGER) -
                   CAST(strftime('%Y', p.birth_date) AS INTEGER) -
                   CASE
                     WHEN strftime('%m-%d', ?) < strftime('%m-%d', p.birth_date)
                     THEN 1 ELSE 0
                   END
               END AS age
        FROM persons p
        WHERE p.status <> 'deleted'
          AND ${_residentPopulationCondition('p')}
          ${villageId == null ? '' : 'AND p.current_village_id = ?'}
      ),
      age_bucket AS (
        SELECT CASE
                 WHEN age IS NULL OR age < 0 THEN 'unknown'
                 WHEN age <= 6 THEN 'age_0_6'
                 WHEN age <= 14 THEN 'age_7_14'
                 WHEN age <= 35 THEN 'age_15_35'
                 WHEN age <= 59 THEN 'age_36_59'
                 ELSE 'age_60_plus'
               END AS code,
               CASE
                 WHEN age IS NULL OR age < 0 THEN 6
                 WHEN age <= 6 THEN 1
                 WHEN age <= 14 THEN 2
                 WHEN age <= 35 THEN 3
                 WHEN age <= 59 THEN 4
                 ELSE 5
               END AS sort_order
        FROM person_age
      )
      SELECT code, COUNT(*) AS count
      FROM age_bucket
      GROUP BY code
      ORDER BY MIN(sort_order);
      ''',
      [asOfDate, asOfDate, ?villageId],
    );
    final countsByCode = {
      for (final row in rows) row['code'] as String: _intValue(row['count']),
    };
    final unknownCount = countsByCode['unknown'] ?? 0;
    return [
      for (final code in _ageStageCodes)
        DashboardStatusCount(
          code: code,
          label: _ageBandLabel(code),
          count: countsByCode[code] ?? 0,
        ),
      if (unknownCount > 0)
        DashboardStatusCount(
          code: 'unknown',
          label: _ageBandLabel('unknown'),
          count: unknownCount,
        ),
    ];
  }

  List<DashboardStatusCount> _residenceStatusCounts(
    Database database, {
    String? villageId,
  }) {
    final rows = database.select(
      '''
      SELECT COALESCE(NULLIF(TRIM(p.residence_status), ''), 'unknown') AS code,
             COUNT(*) AS count
      FROM persons p
      WHERE p.status <> 'deleted'
        ${villageId == null ? '' : 'AND p.current_village_id = ?'}
      GROUP BY code
      ORDER BY count DESC, code;
      ''',
      [?villageId],
    );
    return [
      for (final row in rows)
        DashboardStatusCount(
          code: row['code'] as String,
          label: PersonOptions.residenceStatusLabel(row['code'] as String),
          count: _intValue(row['count']),
        ),
    ];
  }

  List<DashboardStatusCount> _employmentStatusCounts(
    Database database, {
    String? villageId,
  }) {
    final rows = database.select(
      '''
      SELECT COALESCE(NULLIF(TRIM(p.employment_status), ''), 'unknown') AS code,
             COUNT(*) AS count
      FROM persons p
      WHERE p.status <> 'deleted'
        ${villageId == null ? '' : 'AND p.current_village_id = ?'}
      GROUP BY code
      ORDER BY count DESC, code;
      ''',
      [?villageId],
    );
    return [
      for (final row in rows)
        DashboardStatusCount(
          code: row['code'] as String,
          label: PersonOptions.employmentStatusLabel(row['code'] as String),
          count: _intValue(row['count']),
        ),
    ];
  }

  List<DashboardStatusCount> _householdStructureCounts(
    Database database, {
    required DashboardFilter filter,
    String? villageId,
  }) {
    final asOfDate = '${filter.year.toString().padLeft(4, '0')}-12-31';
    final rows = database.select(
      '''
      WITH member_age AS (
        SELECT h.id AS household_id,
               p.id AS person_id,
               CASE
                 WHEN p.birth_date IS NULL
                   OR TRIM(p.birth_date) = ''
                   OR date(p.birth_date) IS NULL
                 THEN NULL
                 ELSE
                   CAST(strftime('%Y', ?) AS INTEGER) -
                   CAST(strftime('%Y', p.birth_date) AS INTEGER) -
                   CASE
                     WHEN strftime('%m-%d', ?) < strftime('%m-%d', p.birth_date)
                     THEN 1 ELSE 0
                   END
               END AS age
        FROM households h
        LEFT JOIN household_memberships hm
          ON hm.household_id = h.id AND hm.is_current = 1
        LEFT JOIN persons p
          ON p.id = hm.person_id AND p.status <> 'deleted'
        WHERE h.household_status <> 'deleted'
          AND h.deleted_at IS NULL
          ${villageId == null ? '' : 'AND h.village_id = ?'}
      ),
      household_rollup AS (
        SELECT household_id,
               COUNT(person_id) AS member_count,
               SUM(CASE WHEN age >= 60 THEN 1 ELSE 0 END) AS elderly_count,
               SUM(CASE WHEN age BETWEEN 0 AND 17 THEN 1 ELSE 0 END)
                 AS child_count
        FROM member_age
        GROUP BY household_id
      ),
      household_bucket AS (
        SELECT CASE
                 WHEN member_count = 0 THEN 'empty_household'
                 WHEN member_count = 1 AND elderly_count = 1
                   THEN 'elderly_alone'
                 WHEN member_count > 0 AND elderly_count = member_count
                   THEN 'elderly_only'
                 WHEN member_count > 0
                   AND child_count > 0
                   AND elderly_count > 0
                   AND child_count + elderly_count = member_count
                   THEN 'elderly_child'
                 ELSE 'regular'
               END AS code,
               CASE
                 WHEN member_count = 0 THEN 5
                 WHEN member_count = 1 AND elderly_count = 1 THEN 1
                 WHEN member_count > 0 AND elderly_count = member_count THEN 2
                 WHEN member_count > 0
                   AND child_count > 0
                   AND elderly_count > 0
                   AND child_count + elderly_count = member_count
                   THEN 3
                 ELSE 4
               END AS sort_order
        FROM household_rollup
      )
      SELECT code, COUNT(*) AS count
      FROM household_bucket
      GROUP BY code
      ORDER BY MIN(sort_order);
      ''',
      [asOfDate, asOfDate, ?villageId],
    );
    return [
      for (final row in rows)
        DashboardStatusCount(
          code: row['code'] as String,
          label: _householdStructureLabel(row['code'] as String),
          count: _intValue(row['count']),
        ),
    ];
  }

  List<DashboardStatusCount> _medicalStatusCounts(
    Database database, {
    required DashboardFilter filter,
    String? villageId,
  }) {
    final rows = database.select(
      '''
      SELECT COALESCE(mr.status, 'not_recorded') AS code, COUNT(p.id) AS count
      FROM persons p
      LEFT JOIN medical_records mr
        ON mr.person_id = p.id AND mr.year = ?
      WHERE p.status <> 'deleted'
        ${villageId == null ? '' : 'AND p.current_village_id = ?'}
      GROUP BY code
      ORDER BY count DESC, code;
      ''',
      [filter.year, ?villageId],
    );
    return [
      for (final row in rows)
        DashboardStatusCount(
          code: row['code'] as String,
          label: AnnualRecordOptions.statusLabel(row['code'] as String),
          count: _intValue(row['count']),
        ),
    ];
  }

  List<DashboardStatusCount> _socialStatusCounts(
    Database database, {
    required DashboardFilter filter,
    String? villageId,
  }) {
    final rows = database.select(
      '''
      SELECT COALESCE(sr.status, 'not_recorded') AS code, COUNT(p.id) AS count
      FROM persons p
      LEFT JOIN social_security_records sr
        ON sr.person_id = p.id
       AND sr.year = ?
       AND sr.security_type = ?
      WHERE p.status <> 'deleted'
        ${villageId == null ? '' : 'AND p.current_village_id = ?'}
      GROUP BY code
      ORDER BY count DESC, code;
      ''',
      [filter.year, filter.securityType, ?villageId],
    );
    return [
      for (final row in rows)
        DashboardStatusCount(
          code: row['code'] as String,
          label: AnnualRecordOptions.statusLabel(row['code'] as String),
          count: _intValue(row['count']),
        ),
    ];
  }

  DashboardAgeStructure _ageStructure(
    Database database, {
    required DashboardFilter filter,
    String? villageId,
  }) {
    final residentPeople = _countResidentPeople(database, villageId: villageId);
    final workingAge15To59 = _ageRangeCount(
      database,
      filter: filter,
      villageId: villageId,
      minAge: 15,
      maxAge: 59,
      residentOnly: true,
    );
    final elderly60Plus = _ageRangeCount(
      database,
      filter: filter,
      villageId: villageId,
      minAge: 60,
      residentOnly: true,
    );
    final elderly65Plus = _ageRangeCount(
      database,
      filter: filter,
      villageId: villageId,
      minAge: 65,
      residentOnly: true,
    );
    final elderly80Plus = _ageRangeCount(
      database,
      filter: filter,
      villageId: villageId,
      minAge: 80,
      residentOnly: true,
    );

    return DashboardAgeStructure(
      segments: _ageBandCounts(database, filter: filter, villageId: villageId),
      workingAge15To59Count: workingAge15To59,
      elderly60PlusCount: elderly60Plus,
      elderly65PlusCount: elderly65Plus,
      elderly80PlusCount: elderly80Plus,
      metrics: [
        DashboardFormulaMetric(
          code: 'working_age_15_59_ratio',
          label: '劳动力年龄人口占比',
          numerator: workingAge15To59,
          denominator: residentPeople,
          formula: '15-59岁人口 / 常住人口',
          basis: '年龄按统计年度 12 月 31 日计算；15-59 岁为人口年龄结构常用劳动年龄口径。',
        ),
        DashboardFormulaMetric(
          code: 'aging_ratio',
          label: '老龄化率',
          numerator: elderly60Plus,
          denominator: residentPeople,
          formula: '60岁及以上人口 / 常住人口',
          basis: '60岁及以上人口用于衡量老年人口规模，分母采用当前常住人口。',
        ),
        DashboardFormulaMetric(
          code: 'elderly_65_plus_ratio',
          label: '65岁以上人口占比',
          numerator: elderly65Plus,
          denominator: residentPeople,
          formula: '65岁及以上人口 / 常住人口',
          basis: '65岁及以上是人口老龄化分析中的常用补充口径。',
        ),
        DashboardFormulaMetric(
          code: 'oldest_old_ratio',
          label: '高龄老人占比',
          numerator: elderly80Plus,
          denominator: residentPeople,
          formula: '80岁及以上人口 / 常住人口',
          basis: '80岁及以上用于识别养老照护和民政服务重点人群。',
        ),
      ],
    );
  }

  DashboardEducationData _educationData(
    Database database, {
    required DashboardFilter filter,
    String? villageId,
  }) {
    final age15Plus = _ageRangeCount(
      database,
      filter: filter,
      villageId: villageId,
      minAge: 15,
      residentOnly: true,
    );
    final highSchoolPlus = _educationLevelCount(
      database,
      villageId: villageId,
      codes: const [
        'high_school',
        'secondary_vocational',
        'college',
        'bachelor',
        'graduate',
      ],
    );
    final collegePlus = _educationLevelCount(
      database,
      villageId: villageId,
      codes: const ['college', 'bachelor', 'graduate'],
    );
    final studentCount = _schoolStatusCount(
      database,
      villageId: villageId,
      codes: const ['in_school'],
    );
    final dropoutOrLostMinor = _schoolAgeStatusCount(
      database,
      filter: filter,
      villageId: villageId,
      minAge: 0,
      maxAge: 17,
      statuses: const ['dropout', 'lost_school'],
    );
    final compulsoryAgeChildren = _ageRangeCount(
      database,
      filter: filter,
      villageId: villageId,
      minAge: 6,
      maxAge: 14,
      residentOnly: true,
    );
    final enrolledCompulsoryAgeChildren = _schoolAgeStatusCount(
      database,
      filter: filter,
      villageId: villageId,
      minAge: 6,
      maxAge: 14,
      statuses: const ['in_school'],
    );

    return DashboardEducationData(
      levelCounts: _educationLevelCounts(database, villageId: villageId),
      studentCount: studentCount,
      dropoutOrLostMinorCount: dropoutOrLostMinor,
      age15PlusCount: age15Plus,
      compulsoryAgeChildrenCount: compulsoryAgeChildren,
      enrolledCompulsoryAgeChildrenCount: enrolledCompulsoryAgeChildren,
      metrics: [
        DashboardFormulaMetric(
          code: 'high_school_plus_ratio',
          label: '高中及以上学历占比',
          numerator: highSchoolPlus,
          denominator: age15Plus,
          formula: '高中及以上人口 / 15岁以上人口',
          basis: '学历按个人档案最高学历统计；15岁以上人口按统计年度 12 月 31 日年龄计算。',
        ),
        DashboardFormulaMetric(
          code: 'college_plus_ratio',
          label: '大专及以上占比',
          numerator: collegePlus,
          denominator: age15Plus,
          formula: '大专及以上人口 / 15岁以上人口',
          basis: '大专、本科、研究生及以上合并为大专及以上。',
        ),
        DashboardFormulaMetric(
          code: 'compulsory_enrollment_ratio',
          label: '义务教育适龄儿童入学率',
          numerator: enrolledCompulsoryAgeChildren,
          denominator: compulsoryAgeChildren,
          formula: '已入学适龄儿童 / 适龄儿童总数',
          basis: '默认按 6-14 岁作为义务教育适龄口径；地方口径调整后可同步修改统计规则。',
        ),
      ],
    );
  }

  DashboardFertilityData _fertilityData(
    Database database, {
    required DashboardFilter filter,
    String? villageId,
  }) {
    final residentPeople = _countResidentPeople(database, villageId: villageId);
    final womenCount = _countPeopleByPredicate(
      database,
      villageId: villageId,
      residentOnly: true,
      predicate: "p.gender = '女'",
    );
    final reproductiveAgeWomen = _ageRangeCount(
      database,
      filter: filter,
      villageId: villageId,
      minAge: 15,
      maxAge: 49,
      residentOnly: true,
      extraPredicate: "p.gender = '女'",
    );
    final newbornCount = _yearDateCount(
      database,
      column: 'p.birth_date',
      year: filter.year,
      villageId: villageId,
    );
    final deathCount = _deathCount(
      database,
      filter: filter,
      villageId: villageId,
    );
    final netGrowth = newbornCount - deathCount;

    return DashboardFertilityData(
      maritalCounts: _maritalCounts(database, villageId: villageId),
      womenCount: womenCount,
      reproductiveAgeWomenCount: reproductiveAgeWomen,
      newbornCount: newbornCount,
      deathCount: deathCount,
      netGrowthCount: netGrowth,
      metrics: [
        DashboardFormulaMetric(
          code: 'birth_rate',
          label: '出生率',
          numerator: newbornCount,
          denominator: residentPeople,
          formula: '年出生人口 / 年平均人口',
          basis: '当前版本无完整年初年末快照时，以所选年度常住人口作为年平均人口近似分母。',
          perMille: true,
        ),
        DashboardFormulaMetric(
          code: 'death_rate',
          label: '死亡率',
          numerator: deathCount,
          denominator: residentPeople,
          formula: '年死亡人口 / 年平均人口',
          basis: '死亡人口优先取死亡日期，其次取当年人口状态变更为死亡的记录。',
          perMille: true,
        ),
        DashboardFormulaMetric(
          code: 'natural_growth_rate',
          label: '自然增长率',
          numerator: netGrowth,
          denominator: residentPeople,
          formula: '出生率 - 死亡率',
          basis: '等价于（年出生人口 - 年死亡人口）/ 年平均人口。',
          perMille: true,
        ),
        DashboardFormulaMetric(
          code: 'reproductive_women_ratio',
          label: '育龄妇女占比',
          numerator: reproductiveAgeWomen,
          denominator: womenCount,
          formula: '15-49岁女性 / 女性总人口',
          basis: '育龄妇女按 15-49 岁女性统计。',
        ),
      ],
    );
  }

  DashboardLaborData _laborData(
    Database database, {
    required DashboardFilter filter,
    String? villageId,
  }) {
    final residentPeople = _countResidentPeople(database, villageId: villageId);
    final laborCount = _ageRangeCount(
      database,
      filter: filter,
      villageId: villageId,
      minAge: 16,
      maxAge: 59,
      residentOnly: true,
      extraPredicate:
          "COALESCE(NULLIF(p.work_ability_status, ''), 'able') IN ('able', 'limited')",
    );
    final farming = _laborStatusCount(
      database,
      filter: filter,
      villageId: villageId,
      statuses: const ['farming'],
    );
    final localNonFarm = _laborStatusCount(
      database,
      filter: filter,
      villageId: villageId,
      statuses: const ['local_work', 'flexible', 'self_employed'],
    );
    final migrantWorker = _laborStatusCount(
      database,
      filter: filter,
      villageId: villageId,
      statuses: const ['migrant_work'],
    );
    final unemployed = _laborStatusCount(
      database,
      filter: filter,
      villageId: villageId,
      statuses: const ['unemployed'],
    );
    final returnEntrepreneur = _laborFlagCount(
      database,
      filter: filter,
      villageId: villageId,
      flagColumn: 'is_return_entrepreneur',
    );
    final skilledTalent = _ageRangeCount(
      database,
      filter: filter,
      villageId: villageId,
      minAge: 16,
      maxAge: 59,
      residentOnly: true,
      extraPredicate:
          "p.labor_skill_type IS NOT NULL AND TRIM(p.labor_skill_type) <> '' AND p.labor_skill_type <> 'none'",
    );
    final newProfessionalFarmer = _laborFlagCount(
      database,
      filter: filter,
      villageId: villageId,
      flagColumn: 'is_new_professional_farmer',
    );

    return DashboardLaborData(
      laborCount: laborCount,
      farmingCount: farming,
      localNonFarmCount: localNonFarm,
      migrantWorkerCount: migrantWorker,
      returnEntrepreneurCount: returnEntrepreneur,
      unemployedCount: unemployed,
      skilledTalentCount: skilledTalent,
      newProfessionalFarmerCount: newProfessionalFarmer,
      metrics: [
        DashboardFormulaMetric(
          code: 'labor_ratio',
          label: '劳动力占比',
          numerator: laborCount,
          denominator: residentPeople,
          formula: '劳动力人数 / 常住人口',
          basis: '劳动力人数默认指 16-59 岁且有劳动能力或部分劳动能力人口。',
        ),
        DashboardFormulaMetric(
          code: 'local_employment_ratio',
          label: '本地就业率',
          numerator: farming + localNonFarm,
          denominator: laborCount,
          formula: '本地就业人数 / 劳动力人数',
          basis: '本地就业人数包含本地务农、本地务工、灵活就业和个体经营。',
        ),
        DashboardFormulaMetric(
          code: 'migrant_worker_ratio',
          label: '外出务工率',
          numerator: migrantWorker,
          denominator: laborCount,
          formula: '外出务工人数 / 劳动力人数',
          basis: '外出务工取就业状态为外出务工且符合劳动力年龄和劳动能力口径的人口。',
        ),
        DashboardFormulaMetric(
          code: 'farming_ratio',
          label: '农业从业占比',
          numerator: farming,
          denominator: laborCount,
          formula: '务农人数 / 劳动力人数',
          basis: '务农人数取就业状态为务农的人口。',
        ),
        DashboardFormulaMetric(
          code: 'return_entrepreneur_ratio',
          label: '返乡创业率',
          numerator: returnEntrepreneur,
          denominator: migrantWorker + returnEntrepreneur,
          formula: '返乡创业人数 / 外出人口',
          basis: '外出人口当前按外出务工人数与返乡创业人数合并近似。',
        ),
      ],
    );
  }

  DashboardSpecialGroupData _specialGroupData(
    Database database, {
    required DashboardFilter filter,
    String? villageId,
  }) {
    final residentPeople = _countResidentPeople(database, villageId: villageId);
    final elderly60Plus = _ageRangeCount(
      database,
      filter: filter,
      villageId: villageId,
      minAge: 60,
      residentOnly: true,
    );
    final lowIncomePeople = _specialFlagCount(
      database,
      villageId: villageId,
      predicate: 'p.receives_dibao = 1',
    );
    final lowIncomeHouseholds = _lowIncomeHouseholdCount(
      database,
      villageId: villageId,
    );
    final extremeSupport = _specialFlagCount(
      database,
      villageId: villageId,
      predicate: 'p.receives_extreme_poverty_support = 1',
    );
    final disabled = _specialFlagCount(
      database,
      villageId: villageId,
      predicate:
          "((p.disability_level IS NOT NULL AND p.disability_level <> 'none') OR (p.disability_type IS NOT NULL AND p.disability_type <> 'none'))",
    );
    final livingAloneElderly = _livingAloneElderlyCount(
      database,
      filter: filter,
      villageId: villageId,
    );
    final leftBehindChildren = _specialFlagCount(
      database,
      villageId: villageId,
      predicate: 'p.is_left_behind_child = 1',
    );
    final veterans = _specialFlagCount(
      database,
      villageId: villageId,
      predicate: 'p.is_veteran = 1',
    );
    final difficultPeople = _specialFlagCount(
      database,
      villageId: villageId,
      predicate: '''
        (
          p.receives_dibao = 1
          OR p.receives_extreme_poverty_support = 1
          OR p.civil_assistance_type <> 'none'
          OR (p.disability_level IS NOT NULL AND p.disability_level <> 'none')
          OR (p.disability_type IS NOT NULL AND p.disability_type <> 'none')
        )
      ''',
    );

    return DashboardSpecialGroupData(
      lowIncomeHouseholdCount: lowIncomeHouseholds,
      lowIncomePeopleCount: lowIncomePeople,
      extremeSupportPeopleCount: extremeSupport,
      disabledPeopleCount: disabled,
      livingAloneElderlyCount: livingAloneElderly,
      leftBehindChildrenCount: leftBehindChildren,
      veteranCount: veterans,
      difficultPeopleCount: difficultPeople,
      metrics: [
        DashboardFormulaMetric(
          code: 'low_income_ratio',
          label: '低保人口占比',
          numerator: lowIncomePeople,
          denominator: residentPeople,
          formula: '低保人数 / 常住人口',
          basis: '低保人数取人员档案中的低保标记；低保户数按当前家庭去重。',
        ),
        DashboardFormulaMetric(
          code: 'disabled_ratio',
          label: '残疾人口占比',
          numerator: disabled,
          denominator: residentPeople,
          formula: '残疾人数 / 常住人口',
          basis: '残疾人数取已登记残疾等级或残疾类型的人口。',
        ),
        DashboardFormulaMetric(
          code: 'living_alone_elderly_ratio',
          label: '独居老人占比',
          numerator: livingAloneElderly,
          denominator: elderly60Plus,
          formula: '独居老人 / 老年人口',
          basis: '老年人口按 60 岁及以上；独居老人按当前家庭仅一名成员且本人 60 岁及以上识别。',
        ),
        DashboardFormulaMetric(
          code: 'difficult_people_ratio',
          label: '困难群众占比',
          numerator: difficultPeople,
          denominator: residentPeople,
          formula: '困难人口 / 常住人口',
          basis: '困难人口按低保、特困、残疾去重统计。',
        ),
      ],
    );
  }

  int _countResidentPeople(Database database, {String? villageId}) {
    return _countPeopleByPredicate(
      database,
      villageId: villageId,
      residentOnly: true,
    );
  }

  int _countPeopleByPredicate(
    Database database, {
    String? villageId,
    bool residentOnly = false,
    String? predicate,
    List<Object?> predicateArgs = const [],
  }) {
    final args = <Object?>[..._villageParameters(villageId), ...predicateArgs];
    final row = database.select('''
      SELECT COUNT(*) AS count
      FROM persons p
      WHERE ${_personWhereSql(alias: 'p', villageId: villageId, residentOnly: residentOnly, extraPredicate: predicate)};
      ''', args).single;
    return _intValue(row['count']);
  }

  int _ageRangeCount(
    Database database, {
    required DashboardFilter filter,
    String? villageId,
    required int minAge,
    int? maxAge,
    bool residentOnly = false,
    String? extraPredicate,
    List<Object?> extraArgs = const [],
  }) {
    final asOfDate = _asOfDate(filter);
    final where = _personWhereSql(
      alias: 'p',
      villageId: villageId,
      residentOnly: residentOnly,
      extraPredicate: extraPredicate,
    );
    final ageWhere = <String>['age IS NOT NULL', 'age >= ?'];
    final args = <Object?>[
      asOfDate,
      asOfDate,
      ..._villageParameters(villageId),
      ...extraArgs,
      minAge,
    ];
    if (maxAge != null) {
      ageWhere.add('age <= ?');
      args.add(maxAge);
    }

    final row = database.select('''
      WITH person_age AS (
        SELECT ${_ageExpression()} AS age
        FROM persons p
        WHERE $where
      )
      SELECT COUNT(*) AS count
      FROM person_age
      WHERE ${ageWhere.join(' AND ')};
      ''', args).single;
    return _intValue(row['count']);
  }

  List<DashboardStatusCount> _educationLevelCounts(
    Database database, {
    String? villageId,
  }) {
    final rows = database.select('''
      SELECT CASE
               WHEN p.education_level = 'no_school' THEN 'education_no_school'
               WHEN p.education_level = 'primary' THEN 'education_primary'
               WHEN p.education_level = 'junior_middle' THEN 'education_junior_middle'
               WHEN p.education_level IN ('high_school', 'secondary_vocational')
                 THEN 'education_high_secondary'
               WHEN p.education_level IN ('college', 'bachelor', 'graduate')
                 THEN 'education_college_plus'
               ELSE 'education_unknown'
             END AS code,
             COUNT(*) AS count
      FROM persons p
      WHERE ${_personWhereSql(alias: 'p', villageId: villageId, residentOnly: true)}
      GROUP BY code
      ORDER BY CASE code
        WHEN 'education_no_school' THEN 1
        WHEN 'education_primary' THEN 2
        WHEN 'education_junior_middle' THEN 3
        WHEN 'education_high_secondary' THEN 4
        WHEN 'education_college_plus' THEN 5
        ELSE 6
      END;
      ''', _villageParameters(villageId));
    return [
      for (final row in rows)
        DashboardStatusCount(
          code: row['code'] as String,
          label: _educationLevelLabel(row['code'] as String),
          count: _intValue(row['count']),
        ),
    ];
  }

  int _educationLevelCount(
    Database database, {
    required List<String> codes,
    String? villageId,
  }) {
    final row = database
        .select(
          '''
      SELECT COUNT(*) AS count
      FROM persons p
      WHERE ${_personWhereSql(alias: 'p', villageId: villageId, residentOnly: true)}
        AND p.education_level IN (${_placeholders(codes.length)});
      ''',
          [..._villageParameters(villageId), ...codes],
        )
        .single;
    return _intValue(row['count']);
  }

  int _schoolStatusCount(
    Database database, {
    required List<String> codes,
    String? villageId,
  }) {
    final row = database
        .select(
          '''
      SELECT COUNT(*) AS count
      FROM persons p
      WHERE ${_personWhereSql(alias: 'p', villageId: villageId, residentOnly: true)}
        AND p.school_status IN (${_placeholders(codes.length)});
      ''',
          [..._villageParameters(villageId), ...codes],
        )
        .single;
    return _intValue(row['count']);
  }

  int _schoolAgeStatusCount(
    Database database, {
    required DashboardFilter filter,
    required int minAge,
    required int maxAge,
    required List<String> statuses,
    String? villageId,
  }) {
    return _ageRangeCount(
      database,
      filter: filter,
      villageId: villageId,
      minAge: minAge,
      maxAge: maxAge,
      residentOnly: true,
      extraPredicate: 'p.school_status IN (${_placeholders(statuses.length)})',
      extraArgs: statuses,
    );
  }

  int _yearDateCount(
    Database database, {
    required String column,
    required int year,
    String? villageId,
  }) {
    final row = database
        .select(
          '''
      SELECT COUNT(*) AS count
      FROM persons p
      WHERE p.status <> 'deleted'
        ${villageId == null ? '' : 'AND p.current_village_id = ?'}
        AND date($column) BETWEEN ? AND ?;
      ''',
          [..._villageParameters(villageId), _yearStart(year), _yearEnd(year)],
        )
        .single;
    return _intValue(row['count']);
  }

  int _deathCount(
    Database database, {
    required DashboardFilter filter,
    String? villageId,
  }) {
    final start = _yearStart(filter.year);
    final end = _yearEnd(filter.year);
    final row = database
        .select(
          '''
      SELECT COUNT(DISTINCT p.id) AS count
      FROM persons p
      LEFT JOIN person_status_events pse
        ON pse.person_id = p.id
       AND pse.new_status IN ('dead', 'death', 'deceased', '死亡')
       AND date(pse.event_date) BETWEEN ? AND ?
      WHERE p.status <> 'deleted'
        ${villageId == null ? '' : 'AND p.current_village_id = ?'}
        AND (
          date(p.death_date) BETWEEN ? AND ?
          OR pse.id IS NOT NULL
        );
      ''',
          [start, end, ..._villageParameters(villageId), start, end],
        )
        .single;
    return _intValue(row['count']);
  }

  List<DashboardStatusCount> _maritalCounts(
    Database database, {
    String? villageId,
  }) {
    final rows = database.select('''
      SELECT COALESCE(NULLIF(TRIM(p.marital_status), ''), 'unknown') AS code,
             COUNT(*) AS count
      FROM persons p
      WHERE ${_personWhereSql(alias: 'p', villageId: villageId, residentOnly: true)}
      GROUP BY code
      ORDER BY CASE code
        WHEN 'unmarried' THEN 1
        WHEN 'married' THEN 2
        WHEN 'divorced' THEN 3
        WHEN 'widowed' THEN 4
        ELSE 5
      END;
      ''', _villageParameters(villageId));
    return [
      for (final row in rows)
        DashboardStatusCount(
          code: row['code'] as String,
          label: PersonOptions.maritalStatusLabel(row['code'] as String),
          count: _intValue(row['count']),
        ),
    ];
  }

  int _laborStatusCount(
    Database database, {
    required DashboardFilter filter,
    required List<String> statuses,
    String? villageId,
  }) {
    return _ageRangeCount(
      database,
      filter: filter,
      villageId: villageId,
      minAge: 16,
      maxAge: 59,
      residentOnly: true,
      extraPredicate:
          "COALESCE(NULLIF(p.work_ability_status, ''), 'able') IN ('able', 'limited') "
          'AND p.employment_status IN (${_placeholders(statuses.length)})',
      extraArgs: statuses,
    );
  }

  int _laborFlagCount(
    Database database, {
    required DashboardFilter filter,
    required String flagColumn,
    String? villageId,
  }) {
    return _ageRangeCount(
      database,
      filter: filter,
      villageId: villageId,
      minAge: 16,
      maxAge: 59,
      residentOnly: true,
      extraPredicate:
          "COALESCE(NULLIF(p.work_ability_status, ''), 'able') IN ('able', 'limited') "
          'AND p.$flagColumn = 1',
    );
  }

  int _specialFlagCount(
    Database database, {
    required String predicate,
    String? villageId,
  }) {
    return _countPeopleByPredicate(
      database,
      villageId: villageId,
      residentOnly: true,
      predicate: predicate,
    );
  }

  int _lowIncomeHouseholdCount(Database database, {String? villageId}) {
    final row = database.select('''
      SELECT COUNT(DISTINCT COALESCE(h.id, p.id)) AS count
      FROM persons p
      LEFT JOIN household_memberships hm
        ON hm.person_id = p.id AND hm.is_current = 1
      LEFT JOIN households h
        ON h.id = hm.household_id
       AND h.household_status <> 'deleted'
       AND h.deleted_at IS NULL
      WHERE ${_personWhereSql(alias: 'p', villageId: villageId, residentOnly: true, extraPredicate: 'p.receives_dibao = 1')};
      ''', _villageParameters(villageId)).single;
    return _intValue(row['count']);
  }

  int _livingAloneElderlyCount(
    Database database, {
    required DashboardFilter filter,
    String? villageId,
  }) {
    final asOfDate = _asOfDate(filter);
    final row = database
        .select(
          '''
      WITH household_size AS (
        SELECT hm.household_id, COUNT(DISTINCT p.id) AS member_count
        FROM household_memberships hm
        JOIN persons p
          ON p.id = hm.person_id
         AND p.status <> 'deleted'
        JOIN households h
          ON h.id = hm.household_id
         AND h.household_status <> 'deleted'
         AND h.deleted_at IS NULL
        WHERE hm.is_current = 1
          ${villageId == null ? '' : 'AND h.village_id = ?'}
        GROUP BY hm.household_id
      ),
      person_age AS (
        SELECT p.id AS person_id, hm.household_id, ${_ageExpression()} AS age
        FROM persons p
        JOIN household_memberships hm
          ON hm.person_id = p.id AND hm.is_current = 1
        WHERE ${_personWhereSql(alias: 'p', villageId: villageId, residentOnly: true)}
      )
      SELECT COUNT(DISTINCT pa.person_id) AS count
      FROM person_age pa
      JOIN household_size hs ON hs.household_id = pa.household_id
      WHERE pa.age >= 60 AND hs.member_count = 1;
      ''',
          [
            ..._villageParameters(villageId),
            asOfDate,
            asOfDate,
            ..._villageParameters(villageId),
          ],
        )
        .single;
    return _intValue(row['count']);
  }

  String _personWhereSql({
    required String alias,
    required String? villageId,
    required bool residentOnly,
    String? extraPredicate,
  }) {
    final clauses = <String>["$alias.status <> 'deleted'"];
    if (residentOnly) clauses.add(_residentPopulationCondition(alias));
    if (villageId != null) clauses.add('$alias.current_village_id = ?');
    final extra = extraPredicate?.trim();
    if (extra != null && extra.isNotEmpty) clauses.add('($extra)');
    return clauses.join(' AND ');
  }

  static String _residentPopulationCondition(String alias) {
    return "$alias.population_status NOT IN "
        "('dead', 'death', 'deceased', '死亡', '注销', '迁出') "
        "AND $alias.residence_status IN "
        "('resident_village', 'returned', 'inflow')";
  }

  String _ageExpression() {
    return '''
      CASE
        WHEN p.birth_date IS NULL
          OR TRIM(p.birth_date) = ''
          OR date(p.birth_date) IS NULL
        THEN NULL
        ELSE
          CAST(strftime('%Y', ?) AS INTEGER) -
          CAST(strftime('%Y', p.birth_date) AS INTEGER) -
          CASE
            WHEN strftime('%m-%d', ?) < strftime('%m-%d', p.birth_date)
            THEN 1 ELSE 0
          END
      END
    ''';
  }

  List<Object?> _villageParameters(String? villageId) {
    return villageId == null ? const [] : [villageId];
  }

  String _asOfDate(DashboardFilter filter) {
    return '${filter.year.toString().padLeft(4, '0')}-12-31';
  }

  String _yearStart(int year) => '${year.toString().padLeft(4, '0')}-01-01';

  String _yearEnd(int year) => '${year.toString().padLeft(4, '0')}-12-31';

  String _placeholders(int length) => List.filled(length, '?').join(', ');

  List<VillageDashboardSummary> _villageSummaries(
    Database database,
    DashboardFilter filter,
  ) {
    final asOfDate = '${filter.year.toString().padLeft(4, '0')}-12-31';
    final rows = database.select(
      '''
      SELECT v.id AS village_id, v.name AS village_name,
             (
               SELECT COUNT(*)
               FROM persons p
               WHERE p.current_village_id = v.id AND p.status <> 'deleted'
             ) AS people_count,
             (
               SELECT COUNT(*)
               FROM households h
               WHERE h.village_id = v.id
                 AND h.household_status <> 'deleted'
	                 AND h.deleted_at IS NULL
	             ) AS household_count,
	             (
	               SELECT COUNT(*)
	               FROM persons p
	               WHERE p.current_village_id = v.id
	                 AND p.status <> 'deleted'
	                 AND ${_residentPopulationCondition('p')}
	                 AND p.birth_date IS NOT NULL
	                 AND TRIM(p.birth_date) <> ''
	                 AND date(p.birth_date) IS NOT NULL
	                 AND (
	                   CAST(strftime('%Y', ?) AS INTEGER) -
	                   CAST(strftime('%Y', p.birth_date) AS INTEGER) -
	                   CASE
	                     WHEN strftime('%m-%d', ?) < strftime('%m-%d', p.birth_date)
	                     THEN 1 ELSE 0
	                   END
	                 ) >= 60
	             ) AS elderly_people_count,
	             (
	               SELECT COUNT(*)
	               FROM persons p
	               WHERE p.current_village_id = v.id
	                 AND p.status <> 'deleted'
	                 AND p.residence_status IN ('temporary_out', 'long_term_out')
	             ) AS outbound_people_count,
	             (
	               SELECT COUNT(*)
	               FROM persons p
               JOIN medical_records mr
                 ON mr.person_id = p.id AND mr.year = ?
               WHERE p.current_village_id = v.id
                 AND p.status <> 'deleted'
                 AND mr.status = 'paid'
             ) AS medical_paid_count,
             (
               SELECT COUNT(*)
               FROM persons p
               LEFT JOIN medical_records mr
                 ON mr.person_id = p.id AND mr.year = ?
               WHERE p.current_village_id = v.id
                 AND p.status <> 'deleted'
                 AND (mr.id IS NULL OR mr.status IN ('unpaid', 'pending'))
             ) AS medical_unfinished_count,
             (
               SELECT COUNT(*)
               FROM persons p
               JOIN social_security_records sr
                 ON sr.person_id = p.id
                AND sr.year = ?
                AND sr.security_type = ?
               WHERE p.current_village_id = v.id
                 AND p.status <> 'deleted'
                 AND sr.status IN (
                   'active', 'paid', 'remote_paid', 'retired', 'exempt',
                   'not_required'
                 )
             ) AS social_covered_count,
             (
               (
                 SELECT COUNT(*)
                 FROM persons p
                 LEFT JOIN household_memberships hm
                   ON hm.person_id = p.id AND hm.is_current = 1
                 WHERE p.current_village_id = v.id
                   AND p.status <> 'deleted'
                   AND hm.id IS NULL
               ) +
               (
                 SELECT COUNT(*)
                 FROM households h
                 LEFT JOIN household_memberships hm
                   ON hm.household_id = h.id
                  AND hm.is_current = 1
                  AND hm.is_household_head = 1
                 WHERE h.village_id = v.id
                   AND h.household_status <> 'deleted'
                   AND h.deleted_at IS NULL
                   AND hm.id IS NULL
               ) +
               (
                 SELECT COUNT(*)
                 FROM persons p
	                 WHERE p.current_village_id = v.id
	                   AND p.status <> 'deleted'
	                   AND (p.id_card_no IS NULL OR TRIM(p.id_card_no) = '')
	               ) +
	               (
	                 SELECT COUNT(*)
	                 FROM persons p
	                 WHERE p.current_village_id = v.id
	                   AND p.status <> 'deleted'
	                   AND (p.birth_date IS NULL OR TRIM(p.birth_date) = '')
	               )
	             ) AS issue_count
      FROM villages v
      WHERE v.status = 'active' AND v.deleted_at IS NULL
      ORDER BY v.name;
      ''',
      [
        asOfDate,
        asOfDate,
        filter.year,
        filter.year,
        filter.year,
        filter.securityType,
      ],
    );
    return [
      for (final row in rows)
        VillageDashboardSummary(
          villageId: row['village_id'] as String,
          villageName: row['village_name'] as String,
          peopleCount: _intValue(row['people_count']),
          householdCount: _intValue(row['household_count']),
          elderlyPeopleCount: _intValue(row['elderly_people_count']),
          outboundPeopleCount: _intValue(row['outbound_people_count']),
          medicalPaidCount: _intValue(row['medical_paid_count']),
          medicalUnfinishedCount: _intValue(row['medical_unfinished_count']),
          socialCoveredCount: _intValue(row['social_covered_count']),
          issueCount: _intValue(row['issue_count']),
        ),
    ];
  }

  List<DashboardIssueCount> _issueCounts(
    Database database, {
    required DashboardFilter filter,
    String? villageId,
  }) {
    final issues = [
      DashboardIssueCount(
        code: 'person_without_household',
        label: '未入户人员',
        count: _peopleWithoutHouseholdCount(database, villageId: villageId),
      ),
      DashboardIssueCount(
        code: 'household_without_head',
        label: '无户主家庭',
        count: _householdsWithoutHeadCount(database, villageId: villageId),
      ),
      DashboardIssueCount(
        code: 'missing_id_card',
        label: '缺少身份证号',
        count: _missingIdCardCount(database, villageId: villageId),
      ),
      DashboardIssueCount(
        code: 'missing_birth_date',
        label: '缺少出生日期',
        count: _missingBirthDateCount(database, villageId: villageId),
      ),
      DashboardIssueCount(
        code: 'deceased_with_active_insurance',
        label: '死亡仍参保/缴费',
        count: _deceasedWithActiveInsuranceCount(
          database,
          filter: filter,
          villageId: villageId,
        ),
      ),
    ];
    return List.unmodifiable(issues);
  }

  int _peopleWithoutHouseholdCount(Database database, {String? villageId}) {
    final row = database
        .select(
          '''
      SELECT COUNT(*) AS count
      FROM persons p
      LEFT JOIN household_memberships hm
        ON hm.person_id = p.id AND hm.is_current = 1
      WHERE p.status <> 'deleted'
        AND hm.id IS NULL
        ${villageId == null ? '' : 'AND p.current_village_id = ?'};
      ''',
          [?villageId],
        )
        .single;
    return _intValue(row['count']);
  }

  int _householdsWithoutHeadCount(Database database, {String? villageId}) {
    final row = database
        .select(
          '''
      SELECT COUNT(*) AS count
      FROM households h
      LEFT JOIN household_memberships hm
        ON hm.household_id = h.id
       AND hm.is_current = 1
       AND hm.is_household_head = 1
      WHERE h.household_status <> 'deleted'
        AND h.deleted_at IS NULL
        AND hm.id IS NULL
        ${villageId == null ? '' : 'AND h.village_id = ?'};
      ''',
          [?villageId],
        )
        .single;
    return _intValue(row['count']);
  }

  int _missingIdCardCount(Database database, {String? villageId}) {
    final row = database
        .select(
          '''
      SELECT COUNT(*) AS count
      FROM persons p
      WHERE p.status <> 'deleted'
        AND (p.id_card_no IS NULL OR TRIM(p.id_card_no) = '')
        ${villageId == null ? '' : 'AND p.current_village_id = ?'};
      ''',
          [?villageId],
        )
        .single;
    return _intValue(row['count']);
  }

  int _missingBirthDateCount(Database database, {String? villageId}) {
    final row = database
        .select(
          '''
      SELECT COUNT(*) AS count
      FROM persons p
      WHERE p.status <> 'deleted'
        AND (p.birth_date IS NULL OR TRIM(p.birth_date) = '')
        ${villageId == null ? '' : 'AND p.current_village_id = ?'};
      ''',
          [?villageId],
        )
        .single;
    return _intValue(row['count']);
  }

  int _deceasedWithActiveInsuranceCount(
    Database database, {
    required DashboardFilter filter,
    String? villageId,
  }) {
    final row = database
        .select(
          '''
      SELECT COUNT(DISTINCT p.id) AS count
      FROM persons p
      LEFT JOIN medical_records mr
        ON mr.person_id = p.id AND mr.year = ?
      LEFT JOIN social_security_records sr
        ON sr.person_id = p.id
       AND sr.year = ?
       AND sr.security_type = ?
      WHERE p.status <> 'deleted'
        AND p.population_status IN ('dead', 'death', 'deceased', '死亡')
        AND (
          mr.status IN ('paid', 'remote_paid') OR
          sr.status IN ('active', 'paid', 'remote_paid')
        )
        ${villageId == null ? '' : 'AND p.current_village_id = ?'};
      ''',
          [filter.year, filter.year, filter.securityType, ?villageId],
        )
        .single;
    return _intValue(row['count']);
  }

  int _householdCount(Database database, {String? villageId}) {
    final row = database
        .select(
          '''
      SELECT COUNT(*) AS count
      FROM households h
      WHERE h.household_status <> 'deleted'
        AND h.deleted_at IS NULL
        ${villageId == null ? '' : 'AND h.village_id = ?'};
      ''',
          [?villageId],
        )
        .single;
    return _intValue(row['count']);
  }

  int _villageCount(Database database) {
    final row = database.select('''
      SELECT COUNT(*) AS count
      FROM villages
      WHERE status = 'active' AND deleted_at IS NULL;
      ''').single;
    return _intValue(row['count']);
  }

  String _townName(Database database) {
    final rows = database.select('''
      SELECT name
      FROM towns
      WHERE status = 'active' AND deleted_at IS NULL
      ORDER BY created_at
      LIMIT 1;
      ''');
    if (rows.isEmpty) return '未配置乡镇';
    return rows.first['name'] as String;
  }

  String? _villageName(Database database, String villageId) {
    final rows = database.select(
      '''
      SELECT name
      FROM villages
      WHERE id = ? AND status = 'active' AND deleted_at IS NULL
      LIMIT 1;
      ''',
      [villageId],
    );
    if (rows.isEmpty) return null;
    return rows.first['name'] as String;
  }

  void _validateFilter(DashboardFilter filter) {
    if (filter.year < 1900 || filter.year > 2100) {
      throw const DashboardException('年度必须在 1900 到 2100 之间');
    }
    if (filter.securityType.trim().isEmpty) {
      throw const DashboardException('社保险种不能为空');
    }
  }

  String _populationStatusLabel(String code) {
    if (code == 'unknown') return '未填写';
    return PersonOptions.populationStatusLabel(code);
  }

  String _ageBandLabel(String code) {
    return switch (code) {
      'age_0_6' => '幼童（0-6岁）',
      'age_7_14' => '儿童（7-14岁）',
      'age_15_35' => '青年（15-35岁）',
      'age_36_59' => '中年（36-59岁）',
      'age_60_plus' => '老年（60岁以上）',
      'unknown' => '未填写',
      _ => code,
    };
  }

  String _educationLevelLabel(String code) {
    return switch (code) {
      'education_no_school' => '未上学人口',
      'education_primary' => '小学学历',
      'education_junior_middle' => '初中学历',
      'education_high_secondary' => '高中/中专',
      'education_college_plus' => '大专及以上',
      'education_unknown' => '未核实',
      _ => code,
    };
  }

  String _householdStructureLabel(String code) {
    return switch (code) {
      'elderly_alone' => '独居老人户',
      'elderly_only' => '纯老年户',
      'elderly_child' => '老幼户',
      'regular' => '一般家庭',
      'empty_household' => '空户',
      _ => code,
    };
  }

  String _genderLabel(String code) {
    return switch (code) {
      '男' => '男',
      '女' => '女',
      'male' => '男',
      'female' => '女',
      'unknown' => '未填写',
      _ => code,
    };
  }

  int _intValue(Object? value) {
    return switch (value) {
      null => 0,
      int value => value,
      num value => value.toInt(),
      String value => int.tryParse(value) ?? 0,
      _ => 0,
    };
  }
}

class _PersonStats {
  const _PersonStats({
    required this.totalPeople,
    required this.residentPeople,
    required this.normalPeople,
    required this.deceasedPeople,
    required this.malePeople,
    required this.femalePeople,
  });

  final int totalPeople;
  final int residentPeople;
  final int normalPeople;
  final int deceasedPeople;
  final int malePeople;
  final int femalePeople;
}

class DashboardException implements Exception {
  const DashboardException(this.message);

  final String message;

  @override
  String toString() => message;
}
