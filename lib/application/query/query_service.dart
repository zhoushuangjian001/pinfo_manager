import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sqlite3/sqlite3.dart';

import '../../app/session/package_session.dart';
import '../annual/annual_models.dart';
import '../common/write_context.dart';
import '../people/person_age.dart';
import '../people/person_options.dart';
import 'query_models.dart';

final advancedQueryServiceProvider = Provider<AdvancedQueryService>(
  (ref) => const AdvancedQueryService(),
);

final advancedQueryProvider = FutureProvider.autoDispose
    .family<AdvancedQueryResult, AdvancedQueryCriteria>((ref, criteria) async {
      final context = ref.watch(currentWriteContextProvider);
      if (context == null) {
        return AdvancedQueryResult(criteria: criteria, rows: const []);
      }
      return ref
          .watch(advancedQueryServiceProvider)
          .searchPeople(context, criteria);
    });

final advancedQueryPageProvider = FutureProvider.autoDispose
    .family<AdvancedQueryPage, AdvancedQueryPageRequest>((ref, request) async {
      final context = ref.watch(currentWriteContextProvider);
      if (context == null) {
        return AdvancedQueryPage(
          criteria: request.criteria,
          rows: const [],
          pageIndex: request.pageIndex,
          pageSize: request.pageSize,
          hasMore: false,
        );
      }
      return ref
          .watch(advancedQueryServiceProvider)
          .searchPeoplePage(context, request);
    });

class AdvancedQueryService {
  const AdvancedQueryService();

  Future<AdvancedQueryResult> searchPeople(
    WriteContext context,
    AdvancedQueryCriteria criteria, {
    int? limit,
    int offset = 0,
    bool includeSummary = false,
  }) async {
    _validateCriteria(criteria);
    if (limit != null && limit <= 0) {
      throw const AdvancedQueryException('每页数量必须大于 0');
    }
    if (offset < 0) {
      throw const AdvancedQueryException('分页位置不能小于 0');
    }
    final database = context.database.raw;
    final args = <Object?>[criteria.year, criteria.year, criteria.securityType];
    final where = <String>["p.status <> 'deleted'"];

    final allowedVillageIds = context.allowedVillageIds.toList()..sort();
    if (allowedVillageIds.isNotEmpty) {
      if (criteria.villageIds.any(
        (villageId) => !context.allowedVillageIds.contains(villageId),
      )) {
        throw const AdvancedQueryException('无权访问所选行政村');
      }
      _appendInCondition(
        where: where,
        args: args,
        column: 'p.current_village_id',
        values: allowedVillageIds,
      );
    }

    _appendInCondition(
      where: where,
      args: args,
      column: 'p.current_village_id',
      values: criteria.villageIds,
    );

    final keyword = _blankToNull(criteria.keyword);
    if (keyword != null) {
      where.add(
        '(p.name LIKE ? OR p.id_card_no LIKE ? OR h.household_no LIKE ?)',
      );
      args.add('%$keyword%');
      args.add('%$keyword%');
      args.add('%$keyword%');
    }

    _appendInCondition(
      where: where,
      args: args,
      column: 'p.gender',
      values: criteria.genders,
    );
    final ageReferenceDate = PersonAgeRules.dateOnly(DateTime.now());
    final minimumAge = criteria.minimumAge;
    final maximumAge = criteria.maximumAge;
    if (minimumAge != null || maximumAge != null) {
      where.add('p.birth_date <= ?');
      args.add(PersonAgeRules.isoDate(ageReferenceDate));
      where.add('p.birth_date > ?');
      args.add(
        PersonAgeRules.isoDate(
          PersonAgeRules.subtractYears(
            ageReferenceDate,
            PersonAgeRules.maxAge + 1,
          ),
        ),
      );
    }
    if (minimumAge != null) {
      where.add('p.birth_date <= ?');
      args.add(
        PersonAgeRules.isoDate(
          PersonAgeRules.subtractYears(ageReferenceDate, minimumAge),
        ),
      );
    }
    if (maximumAge != null) {
      where.add('p.birth_date > ?');
      args.add(
        PersonAgeRules.isoDate(
          PersonAgeRules.subtractYears(ageReferenceDate, maximumAge + 1),
        ),
      );
    }
    _appendInCondition(
      where: where,
      args: args,
      column: 'p.population_status',
      values: criteria.populationStatuses.expand(_populationStatusQueryValues),
    );
    _appendInCondition(
      where: where,
      args: args,
      column: 'p.residence_status',
      values: criteria.residenceStatuses,
    );
    _appendInCondition(
      where: where,
      args: args,
      column: 'p.education_level',
      values: criteria.educationLevels,
    );
    _appendInCondition(
      where: where,
      args: args,
      column: 'p.school_status',
      values: criteria.schoolStatuses,
    );
    _appendInCondition(
      where: where,
      args: args,
      column: 'p.marital_status',
      values: criteria.maritalStatuses,
    );
    _appendInCondition(
      where: where,
      args: args,
      column: 'p.work_ability_status',
      values: criteria.workAbilityStatuses,
    );
    _appendInCondition(
      where: where,
      args: args,
      column: 'p.employment_status',
      values: criteria.employmentStatuses,
    );
    _appendCivilAssistanceConditions(
      where: where,
      args: args,
      values: criteria.civilAssistanceTypes,
    );
    _appendNullableOptionConditions(
      where: where,
      args: args,
      column: 'p.disability_type',
      values: criteria.disabilityTypes,
    );
    _appendNullableOptionConditions(
      where: where,
      args: args,
      column: 'p.disability_level',
      values: criteria.disabilityLevels,
    );
    _appendSpecificIdentityConditions(
      where: where,
      args: args,
      values: criteria.specificIdentities,
    );

    if (criteria.specialGroupCodes.isNotEmpty) {
      final conditions = criteria.specialGroupCodes
          .map(_specialGroupCondition)
          .map((condition) => '($condition)')
          .join(' OR ');
      where.add('($conditions)');
    }

    switch (criteria.householdFilter) {
      case HouseholdFilter.any:
      case HouseholdFilter.all:
        break;
      case HouseholdFilter.inHousehold:
        where.add('h.id IS NOT NULL');
        break;
      case HouseholdFilter.notInHousehold:
        where.add('h.id IS NULL');
        break;
    }

    switch (criteria.householdHeadFilter) {
      case HouseholdHeadFilter.any:
        break;
      case HouseholdHeadFilter.all:
        where.add('h.id IS NOT NULL');
        break;
      case HouseholdHeadFilter.head:
        where.add('h.id IS NOT NULL AND hm.is_household_head = 1');
        break;
      case HouseholdHeadFilter.member:
        where.add('h.id IS NOT NULL AND hm.is_household_head = 0');
        break;
    }

    _appendAnnualStatusConditions(
      where: where,
      args: args,
      tableAlias: 'mr',
      statuses: criteria.medicalStatuses,
    );
    _appendAnnualStatusConditions(
      where: where,
      args: args,
      tableAlias: 'sr',
      statuses: criteria.socialStatuses,
    );

    final tagIds = criteria.tagIds.toList()..sort();
    if (tagIds.isNotEmpty && criteria.tagMatchMode == QueryMatchMode.any) {
      where.add('''
        EXISTS (
          SELECT 1
          FROM tag_assignments filter_ta
          JOIN tags filter_t ON filter_t.id = filter_ta.tag_id
          WHERE filter_ta.object_type = 'person'
            AND filter_ta.object_id = p.id
            AND filter_ta.tag_id IN
              (${List.filled(tagIds.length, '?').join(', ')})
            AND filter_ta.status = 'active'
            AND filter_ta.removed_at IS NULL
            AND filter_t.status = 'active'
        )
      ''');
      args.addAll(tagIds);
    } else {
      for (final tagId in tagIds) {
        where.add('''
          EXISTS (
            SELECT 1
            FROM tag_assignments filter_ta
            JOIN tags filter_t ON filter_t.id = filter_ta.tag_id
            WHERE filter_ta.object_type = 'person'
              AND filter_ta.object_id = p.id
              AND filter_ta.tag_id = ?
              AND filter_ta.status = 'active'
              AND filter_ta.removed_at IS NULL
              AND filter_t.status = 'active'
          )
        ''');
        args.add(tagId);
      }
    }

    final issueCodes = criteria.issueCodes.toList()..sort();
    if (issueCodes.isNotEmpty &&
        criteria.issueMatchMode == QueryMatchMode.any) {
      final condition = issueCodes
          .map(_issueCondition)
          .map((value) => '($value)')
          .join(' OR ');
      where.add('($condition)');
    } else {
      for (final issueCode in issueCodes) {
        where.add(_issueCondition(issueCode));
      }
    }

    final fromSql = '''
      FROM persons p
      JOIN villages v ON v.id = p.current_village_id
      LEFT JOIN household_memberships hm
        ON hm.person_id = p.id AND hm.is_current = 1
      LEFT JOIN households h
        ON h.id = hm.household_id
       AND h.household_status <> 'deleted'
       AND h.deleted_at IS NULL
      LEFT JOIN medical_records mr
        ON mr.person_id = p.id AND mr.year = ?
      LEFT JOIN social_security_records sr
        ON sr.person_id = p.id AND sr.year = ? AND sr.security_type = ?
    ''';
    final whereSql = 'WHERE ${where.join(' AND ')}';
    final summary = includeSummary
        ? _summarizeQuery(database, fromSql, whereSql, args)
        : null;

    final pagination = limit == null ? '' : 'LIMIT ? OFFSET ?';
    if (limit != null) {
      args.add(limit);
      args.add(offset);
    }

    final keywordPattern = keyword == null ? null : '%$keyword%';
    final keywordEvidenceSql = keywordPattern == null
        ? '''
          0 AS keyword_name_match,
          0 AS keyword_id_card_match,
          0 AS keyword_household_no_match
        '''
        : '''
          CASE WHEN p.name LIKE ? THEN 1 ELSE 0 END AS keyword_name_match,
          CASE WHEN p.id_card_no LIKE ? THEN 1 ELSE 0 END AS keyword_id_card_match,
          CASE WHEN h.household_no LIKE ? THEN 1 ELSE 0 END
            AS keyword_household_no_match
        ''';
    final selectedTagIds = criteria.tagIds.toList()..sort();
    final matchedTagSummarySql = selectedTagIds.isEmpty
        ? 'NULL AS matched_tag_summary'
        : '''
          (
            SELECT GROUP_CONCAT(matched_tag_rows.label, '；')
            FROM (
              SELECT matched_t.category || ' · ' || matched_t.name AS label
              FROM tag_assignments matched_ta
              JOIN tags matched_t ON matched_t.id = matched_ta.tag_id
              WHERE matched_ta.object_type = 'person'
                AND matched_ta.object_id = p.id
                AND matched_ta.tag_id IN
                  (${List.filled(selectedTagIds.length, '?').join(', ')})
                AND matched_ta.status = 'active'
                AND matched_ta.removed_at IS NULL
                AND matched_t.status = 'active'
              ORDER BY matched_t.category, matched_t.name
            ) matched_tag_rows
          ) AS matched_tag_summary
        ''';
    final rowArgs = <Object?>[
      if (keywordPattern != null) ...[
        keywordPattern,
        keywordPattern,
        keywordPattern,
      ],
      ...selectedTagIds,
      ...args,
    ];

    final rows = database.select('''
      SELECT p.id AS person_id, p.name, p.gender, p.id_card_no, p.birth_date,
             p.population_status, v.id AS village_id, v.name AS village_name,
             p.residence_status, p.education_level, p.school_status,
             p.marital_status,
             p.work_ability_status, p.employment_status,
             p.receives_dibao, p.receives_extreme_poverty_support,
             p.civil_assistance_type,
             p.disability_level, p.disability_type,
             p.is_left_behind_child, p.is_veteran, p.specific_identity,
             h.id AS household_id, h.household_no, hm.relation_to_head,
             COALESCE(hm.is_household_head, 0) AS is_household_head,
             $keywordEvidenceSql,
             CASE
               WHEN h.id IS NOT NULL AND EXISTS (
                 SELECT 1
                 FROM household_memberships head_hm
                 WHERE head_hm.household_id = h.id
                   AND head_hm.is_current = 1
                   AND head_hm.is_household_head = 1
               )
               THEN 1 ELSE 0
             END AS household_has_head,
             mr.id AS medical_record_id, mr.status AS medical_status,
             sr.id AS social_security_record_id,
             sr.status AS social_security_status,
             (
               SELECT GROUP_CONCAT(tag_rows.label, '；')
               FROM (
                 SELECT t.category || ' · ' || t.name AS label
                 FROM tag_assignments ta
                 JOIN tags t ON t.id = ta.tag_id
                 WHERE ta.object_type = 'person'
                   AND ta.object_id = p.id
                   AND ta.status = 'active'
                   AND ta.removed_at IS NULL
                   AND t.status = 'active'
                 ORDER BY t.category, t.name
               ) tag_rows
             ) AS tag_summary,
             $matchedTagSummarySql
      $fromSql
      $whereSql
      ORDER BY v.name, p.name, p.id
      $pagination;
      ''', rowArgs);

    return AdvancedQueryResult(
      criteria: criteria,
      rows: [for (final row in rows) _rowFromSql(row, criteria)],
      summary: summary,
    );
  }

  AdvancedQuerySummary _summarizeQuery(
    Database database,
    String fromSql,
    String whereSql,
    List<Object?> args,
  ) {
    final anyIssueCondition = QueryIssueOptions.all
        .map(_issueCondition)
        .map((condition) => '($condition)')
        .join(' OR ');
    final row = database.select('''
      SELECT COUNT(*) AS total_count,
             COALESCE(SUM(CASE WHEN mr.id IS NOT NULL THEN 1 ELSE 0 END), 0)
               AS medical_existing_count,
             COALESCE(SUM(CASE WHEN sr.id IS NOT NULL THEN 1 ELSE 0 END), 0)
               AS social_existing_count,
             COALESCE(SUM(CASE WHEN $anyIssueCondition THEN 1 ELSE 0 END), 0)
               AS issue_count
      $fromSql
      $whereSql;
      ''', args).single;
    final versionRows = database.select('''
      SELECT p.id AS person_id, p.object_version AS person_version,
             COALESCE(hm.object_version, 0) AS membership_version,
             COALESCE(h.object_version, 0) AS household_version,
             COALESCE(mr.object_version, 0) AS medical_version,
             COALESCE(sr.object_version, 0) AS social_version
      $fromSql
      $whereSql
      ORDER BY p.id;
      ''', args);
    final fingerprintSource = versionRows
        .map((versionRow) {
          return '${versionRow['person_id']}:'
              '${versionRow['person_version']}:'
              '${versionRow['membership_version']}:'
              '${versionRow['household_version']}:'
              '${versionRow['medical_version']}:'
              '${versionRow['social_version']}';
        })
        .join('|');

    return AdvancedQuerySummary(
      totalCount: row['total_count'] as int,
      medicalExistingCount: row['medical_existing_count'] as int,
      socialExistingCount: row['social_existing_count'] as int,
      issueCount: row['issue_count'] as int,
      targetFingerprint: sha256
          .convert(utf8.encode(fingerprintSource))
          .toString(),
    );
  }

  Future<AdvancedQueryPage> searchPeoplePage(
    WriteContext context,
    AdvancedQueryPageRequest request,
  ) async {
    if (!request.criteria.hasExplicitFilters) {
      throw const AdvancedQueryException('请至少选择一个查询条件');
    }
    if (request.pageIndex < 0) {
      throw const AdvancedQueryException('页码不能小于 0');
    }
    if (request.pageSize <= 0 || request.pageSize > 100) {
      throw const AdvancedQueryException('每页数量必须在 1 到 100 之间');
    }

    final result = await searchPeople(
      context,
      request.criteria,
      limit: request.pageSize + 1,
      offset: request.pageIndex * request.pageSize,
    );
    final hasMore = result.rows.length > request.pageSize;

    return AdvancedQueryPage(
      criteria: request.criteria,
      rows: result.rows.take(request.pageSize).toList(growable: false),
      pageIndex: request.pageIndex,
      pageSize: request.pageSize,
      hasMore: hasMore,
    );
  }

  void _appendInCondition({
    required List<String> where,
    required List<Object?> args,
    required String column,
    required Iterable<String> values,
  }) {
    final sorted = values.where((value) => value.trim().isNotEmpty).toList()
      ..sort();
    if (sorted.isEmpty) return;
    where.add('$column IN (${List.filled(sorted.length, '?').join(', ')})');
    args.addAll(sorted);
  }

  void _appendCivilAssistanceConditions({
    required List<String> where,
    required List<Object?> args,
    required Set<String> values,
  }) {
    if (values.isEmpty) return;
    final conditions = <String>[];
    final sorted = values.toList()..sort();
    for (final value in sorted) {
      switch (value) {
        case 'none':
          conditions.add('''
            p.civil_assistance_type = 'none'
            AND p.receives_dibao = 0
            AND p.receives_extreme_poverty_support = 0
          ''');
        case 'dibao':
          conditions.add(
            '(p.civil_assistance_type = ? OR p.receives_dibao = 1)',
          );
          args.add(value);
        case 'extreme_poverty_support':
          conditions.add(
            '(p.civil_assistance_type = ? '
            'OR p.receives_extreme_poverty_support = 1)',
          );
          args.add(value);
        default:
          conditions.add('p.civil_assistance_type = ?');
          args.add(value);
      }
    }
    where.add('(${conditions.map((value) => '($value)').join(' OR ')})');
  }

  void _appendNullableOptionConditions({
    required List<String> where,
    required List<Object?> args,
    required String column,
    required Set<String> values,
  }) {
    if (values.isEmpty) return;
    final selected = values.toList()..sort();
    final includesNone = selected.remove('none');
    final conditions = <String>[];
    if (includesNone) {
      conditions.add(
        "($column IS NULL OR TRIM($column) = '' OR $column = 'none')",
      );
    }
    if (selected.isNotEmpty) {
      conditions.add(
        '$column IN (${List.filled(selected.length, '?').join(', ')})',
      );
      args.addAll(selected);
    }
    where.add('(${conditions.join(' OR ')})');
  }

  void _appendSpecificIdentityConditions({
    required List<String> where,
    required List<Object?> args,
    required Set<String> values,
  }) {
    if (values.isEmpty) return;
    final conditions = <String>[];
    final sorted = values.toList()..sort();
    for (final value in sorted) {
      switch (value) {
        case 'none':
          conditions.add('''
            p.specific_identity = 'none'
            AND p.is_left_behind_child = 0
            AND p.is_veteran = 0
          ''');
        case 'left_behind_child':
          conditions.add(
            '(p.specific_identity = ? OR p.is_left_behind_child = 1)',
          );
          args.add(value);
        case 'veteran':
          conditions.add('(p.specific_identity = ? OR p.is_veteran = 1)');
          args.add(value);
        default:
          conditions.add('p.specific_identity = ?');
          args.add(value);
      }
    }
    where.add('(${conditions.map((value) => '($value)').join(' OR ')})');
  }

  Iterable<String> _populationStatusQueryValues(String status) {
    return switch (status) {
      'normal' => const ['normal', '正常'],
      '迁入' => const ['迁入', 'moved_in'],
      '迁出' => const ['迁出', 'moved_out'],
      '死亡' => const ['死亡', 'dead', 'death', 'deceased'],
      '注销' => const ['注销', 'cancelled'],
      '失联' => const ['失联', 'missing'],
      '暂住' => const ['暂住', 'temporary'],
      _ => [status],
    };
  }

  void _appendAnnualStatusConditions({
    required List<String> where,
    required List<Object?> args,
    required String tableAlias,
    required Set<String> statuses,
  }) {
    if (statuses.isEmpty) return;
    final sorted = statuses.toList()..sort();
    final includesMissing = sorted.remove('not_recorded');
    final conditions = <String>[];
    if (includesMissing) {
      conditions.add('$tableAlias.id IS NULL');
    }
    if (sorted.isNotEmpty) {
      conditions.add(
        '$tableAlias.status IN '
        '(${List.filled(sorted.length, '?').join(', ')})',
      );
      args.addAll(sorted);
    }
    where.add('(${conditions.join(' OR ')})');
  }

  String _specialGroupCondition(String code) {
    return switch (code) {
      QuerySpecialGroupOptions.dibao =>
        "p.receives_dibao = 1 OR p.civil_assistance_type = 'dibao'",
      QuerySpecialGroupOptions.extremePovertySupport =>
        "p.receives_extreme_poverty_support = 1 OR p.civil_assistance_type = 'extreme_poverty_support'",
      QuerySpecialGroupOptions.lowIncomeEdge =>
        "p.civil_assistance_type = 'low_income_edge'",
      QuerySpecialGroupOptions.rigidExpenditureDifficulty =>
        "p.civil_assistance_type = 'rigid_expenditure_difficulty'",
      QuerySpecialGroupOptions.temporaryAssistance =>
        "p.civil_assistance_type = 'temporary_assistance'",
      QuerySpecialGroupOptions.disability =>
        '''
        (p.disability_level IS NOT NULL AND p.disability_level <> 'none')
        OR (p.disability_type IS NOT NULL AND p.disability_type <> 'none')
      ''',
      QuerySpecialGroupOptions.leftBehindChild =>
        "p.is_left_behind_child = 1 OR p.specific_identity = 'left_behind_child'",
      QuerySpecialGroupOptions.veteran =>
        "p.is_veteran = 1 OR p.specific_identity = 'veteran'",
      QuerySpecialGroupOptions.preferentialCare =>
        "p.specific_identity = 'preferential_care'",
      QuerySpecialGroupOptions.returnedOverseasChinese =>
        "p.specific_identity = 'returned_overseas_chinese'",
      QuerySpecialGroupOptions.hongKongMacaoTaiwanResident =>
        "p.specific_identity = 'hong_kong_macao_taiwan_resident'",
      QuerySpecialGroupOptions.foreignNational =>
        "p.specific_identity = 'foreign_national'",
      _ => throw AdvancedQueryException('不支持的专项条件：$code'),
    };
  }

  String _issueCondition(String issueCode) {
    return switch (issueCode) {
      QueryIssueOptions.personWithoutHousehold => 'h.id IS NULL',
      QueryIssueOptions.householdWithoutHead =>
        '''
        h.id IS NOT NULL AND NOT EXISTS (
          SELECT 1
          FROM household_memberships head_hm
          WHERE head_hm.household_id = h.id
            AND head_hm.is_current = 1
            AND head_hm.is_household_head = 1
        )
      ''',
      QueryIssueOptions.missingIdCard =>
        "(p.id_card_no IS NULL OR TRIM(p.id_card_no) = '')",
      QueryIssueOptions.deceasedWithActiveInsurance =>
        '''
        p.population_status IN ('dead', 'death', 'deceased', '死亡') AND (
          mr.status IN ('paid', 'remote_paid') OR
          sr.status IN ('active', 'paid', 'remote_paid')
        )
      ''',
      _ => throw AdvancedQueryException('不支持的异常条件：$issueCode'),
    };
  }

  AdvancedQueryPersonRow _rowFromSql(Row row, AdvancedQueryCriteria criteria) {
    final issueCodes = <String>{};
    final householdId = row['household_id'] as String?;
    final idCardNo = row['id_card_no'] as String?;
    final populationStatus = row['population_status'] as String;
    final medicalStatus = row['medical_status'] as String?;
    final socialStatus = row['social_security_status'] as String?;

    if (householdId == null) {
      issueCodes.add(QueryIssueOptions.personWithoutHousehold);
    }
    if (householdId != null && (row['household_has_head'] as int) == 0) {
      issueCodes.add(QueryIssueOptions.householdWithoutHead);
    }
    if (idCardNo == null || idCardNo.trim().isEmpty) {
      issueCodes.add(QueryIssueOptions.missingIdCard);
    }
    if (_isDeceased(populationStatus) &&
        (_isActiveMedicalStatus(medicalStatus) ||
            _isActiveSocialStatus(socialStatus))) {
      issueCodes.add(QueryIssueOptions.deceasedWithActiveInsurance);
    }

    return AdvancedQueryPersonRow(
      personId: row['person_id'] as String,
      name: row['name'] as String,
      gender: row['gender'] as String,
      age: _ageFromBirthDate(row['birth_date'] as String?),
      idCardNo: idCardNo,
      populationStatus: populationStatus,
      villageId: row['village_id'] as String,
      villageName: row['village_name'] as String,
      educationLevel: row['education_level'] as String?,
      residenceStatus: row['residence_status'] as String?,
      schoolStatus: row['school_status'] as String?,
      maritalStatus: row['marital_status'] as String?,
      workAbilityStatus: row['work_ability_status'] as String?,
      employmentStatus: row['employment_status'] as String?,
      civilAssistanceType: _resolvedCivilAssistanceType(row),
      disabilityType: row['disability_type'] as String?,
      disabilityLevel: row['disability_level'] as String?,
      specificIdentity: _resolvedSpecificIdentity(row),
      specialGroupSummary: _specialGroupSummary(row),
      householdId: householdId,
      householdNo: row['household_no'] as String?,
      relationToHead: householdId == null
          ? null
          : row['relation_to_head'] as String?,
      isHouseholdHead:
          householdId != null && (row['is_household_head'] as int) == 1,
      medicalRecordId: row['medical_record_id'] as String?,
      medicalStatus: medicalStatus,
      socialSecurityRecordId: row['social_security_record_id'] as String?,
      socialSecurityStatus: socialStatus,
      tagSummary: row['tag_summary'] as String?,
      matchedKeywordFields: {
        if ((row['keyword_name_match'] as int) == 1) QueryKeywordField.name,
        if ((row['keyword_id_card_match'] as int) == 1)
          QueryKeywordField.idCardNo,
        if ((row['keyword_household_no_match'] as int) == 1)
          QueryKeywordField.householdNo,
      },
      matchedCivilAssistanceTypes: {
        for (final type in criteria.civilAssistanceTypes)
          if (_matchesCivilAssistanceType(row, type)) type,
      },
      matchedSpecificIdentities: {
        for (final identity in criteria.specificIdentities)
          if (_matchesSpecificIdentity(row, identity)) identity,
      },
      matchedSpecialGroupCodes: {
        for (final code in criteria.specialGroupCodes)
          if (_matchesSpecialGroup(row, code)) code,
      },
      matchedTagSummary: row['matched_tag_summary'] as String?,
      matchedIssueCodes: issueCodes,
    );
  }

  bool _matchesCivilAssistanceType(Row row, String type) {
    final current = row['civil_assistance_type'] as String?;
    return switch (type) {
      'none' =>
        current == 'none' &&
            row['receives_dibao'] == 0 &&
            row['receives_extreme_poverty_support'] == 0,
      'dibao' => current == type || _isTrue(row['receives_dibao']),
      'extreme_poverty_support' =>
        current == type || _isTrue(row['receives_extreme_poverty_support']),
      _ => current == type,
    };
  }

  bool _matchesSpecificIdentity(Row row, String identity) {
    final current = row['specific_identity'] as String?;
    return switch (identity) {
      'none' =>
        current == 'none' &&
            row['is_left_behind_child'] == 0 &&
            row['is_veteran'] == 0,
      'left_behind_child' =>
        current == identity || _isTrue(row['is_left_behind_child']),
      'veteran' => current == identity || _isTrue(row['is_veteran']),
      _ => current == identity,
    };
  }

  bool _matchesSpecialGroup(Row row, String code) {
    final civilAssistanceType = row['civil_assistance_type'] as String?;
    final specificIdentity = row['specific_identity'] as String?;
    return switch (code) {
      QuerySpecialGroupOptions.dibao =>
        civilAssistanceType == 'dibao' || _isTrue(row['receives_dibao']),
      QuerySpecialGroupOptions.extremePovertySupport =>
        civilAssistanceType == 'extreme_poverty_support' ||
            _isTrue(row['receives_extreme_poverty_support']),
      QuerySpecialGroupOptions.lowIncomeEdge ||
      QuerySpecialGroupOptions.rigidExpenditureDifficulty ||
      QuerySpecialGroupOptions.temporaryAssistance =>
        civilAssistanceType == code,
      QuerySpecialGroupOptions.disability =>
        _hasRegisteredDisability(row['disability_type'] as String?) ||
            _hasRegisteredDisability(row['disability_level'] as String?),
      QuerySpecialGroupOptions.leftBehindChild =>
        specificIdentity == 'left_behind_child' ||
            _isTrue(row['is_left_behind_child']),
      QuerySpecialGroupOptions.veteran =>
        specificIdentity == 'veteran' || _isTrue(row['is_veteran']),
      QuerySpecialGroupOptions.preferentialCare ||
      QuerySpecialGroupOptions.returnedOverseasChinese ||
      QuerySpecialGroupOptions.hongKongMacaoTaiwanResident ||
      QuerySpecialGroupOptions.foreignNational => specificIdentity == code,
      _ => false,
    };
  }

  bool _hasRegisteredDisability(String? value) {
    return value != null && value != 'none';
  }

  void _validateCriteria(AdvancedQueryCriteria criteria) {
    if (criteria.year < 1900 || criteria.year > 2100) {
      throw const AdvancedQueryException('年度必须在 1900 到 2100 之间');
    }
    if (criteria.securityType.trim().isEmpty) {
      throw const AdvancedQueryException('社保险种不能为空');
    }
    final ageRangeError = criteria.ageRangeError;
    if (ageRangeError != null) {
      throw AdvancedQueryException(ageRangeError);
    }
    if (criteria.villageIds.any((value) => _blankToNull(value) == null)) {
      throw const AdvancedQueryException('行政村条件不能为空');
    }
    _validateOptions(criteria.genders, PersonOptions.genders, '性别');
    _validateOptions(
      criteria.populationStatuses,
      PersonOptions.populationStatuses,
      '人口状态',
    );
    _validateOptions(
      criteria.residenceStatuses,
      PersonOptions.residenceStatuses,
      '居住状态',
    );
    _validateOptions(
      criteria.educationLevels,
      PersonOptions.educationLevels,
      '学历',
    );
    _validateOptions(
      criteria.schoolStatuses,
      PersonOptions.schoolStatuses,
      '在校状态',
    );
    _validateOptions(
      criteria.maritalStatuses,
      PersonOptions.maritalStatuses,
      '婚姻状态',
    );
    _validateOptions(
      criteria.workAbilityStatuses,
      PersonOptions.workAbilityStatuses,
      '劳动能力',
    );
    _validateOptions(
      criteria.employmentStatuses,
      PersonOptions.employmentStatuses,
      '就业状态',
    );
    _validateOptions(
      criteria.civilAssistanceTypes,
      PersonOptions.civilAssistanceTypes,
      '民政救助',
    );
    _validateOptions(
      criteria.disabilityTypes,
      PersonOptions.disabilityTypes,
      '残疾类型',
    );
    _validateOptions(
      criteria.disabilityLevels,
      PersonOptions.disabilityLevels,
      '残疾等级',
    );
    _validateOptions(
      criteria.specificIdentities,
      PersonOptions.specificIdentities,
      '特定身份',
    );
    for (final status in criteria.medicalStatuses) {
      _validateAnnualStatus(status, isMedical: true);
    }
    for (final status in criteria.socialStatuses) {
      _validateAnnualStatus(status, isMedical: false);
    }
    for (final code in criteria.specialGroupCodes) {
      if (!QuerySpecialGroupOptions.all.contains(code)) {
        throw AdvancedQueryException('不支持的专项条件：$code');
      }
    }
    for (final tagId in criteria.tagIds) {
      if (_blankToNull(tagId) == null) {
        throw const AdvancedQueryException('标签条件不能为空');
      }
    }
    for (final issueCode in criteria.issueCodes) {
      if (!QueryIssueOptions.all.contains(issueCode)) {
        throw AdvancedQueryException('不支持的异常条件：$issueCode');
      }
    }
  }

  int? _ageFromBirthDate(String? value) {
    final birthDate = PersonAgeRules.parseIsoDate(value);
    if (birthDate == null) return null;
    return PersonAgeRules.completedYears(
      birthDate,
      PersonAgeRules.dateOnly(DateTime.now()),
    );
  }

  void _validateOptions(
    Set<String> values,
    List<PersonOption> options,
    String fieldName,
  ) {
    final allowed = options.map((option) => option.code).toSet();
    if (values.any((value) => !allowed.contains(value))) {
      throw AdvancedQueryException('$fieldName条件不合法');
    }
  }

  void _validateAnnualStatus(String? status, {required bool isMedical}) {
    final normalized = _blankToNull(status);
    if (normalized == null) {
      throw AdvancedQueryException(isMedical ? '医保状态不能为空' : '社保状态不能为空');
    }
    if (normalized == 'not_recorded') return;
    final allowed = isMedical
        ? AnnualRecordOptions.medicalStatuses
        : AnnualRecordOptions.socialStatuses;
    if (!allowed.contains(normalized)) {
      throw AdvancedQueryException(isMedical ? '医保状态不合法' : '社保状态不合法');
    }
  }

  bool _isDeceased(String status) {
    return const {'dead', 'death', 'deceased', '死亡'}.contains(status);
  }

  bool _isActiveMedicalStatus(String? status) {
    return const {'paid', 'remote_paid'}.contains(status);
  }

  bool _isActiveSocialStatus(String? status) {
    return const {'active', 'paid', 'remote_paid'}.contains(status);
  }

  String _resolvedCivilAssistanceType(Row row) {
    final normalized = PersonOptions.normalizeCivilAssistanceType(
      row['civil_assistance_type'] as String?,
    );
    if (normalized != 'none') return normalized;
    if (_isTrue(row['receives_extreme_poverty_support'])) {
      return 'extreme_poverty_support';
    }
    if (_isTrue(row['receives_dibao'])) return 'dibao';
    return 'none';
  }

  String _resolvedSpecificIdentity(Row row) {
    final normalized = PersonOptions.normalizeSpecificIdentity(
      row['specific_identity'] as String?,
    );
    if (normalized != 'none') return normalized;
    if (_isTrue(row['is_left_behind_child'])) return 'left_behind_child';
    if (_isTrue(row['is_veteran'])) return 'veteran';
    return 'none';
  }

  String _specialGroupSummary(Row row) {
    final civilAssistanceType = PersonOptions.normalizeCivilAssistanceType(
      row['civil_assistance_type'] as String?,
    );
    final disabilityLevel = row['disability_level'] as String?;
    final disabilityType = row['disability_type'] as String?;
    final specificIdentity = PersonOptions.normalizeSpecificIdentity(
      row['specific_identity'] as String?,
    );
    final labels = <String>{};
    if (civilAssistanceType != 'none') {
      labels.add(PersonOptions.civilAssistanceTypeLabel(civilAssistanceType));
    }
    if (_isTrue(row['receives_dibao']) && civilAssistanceType != 'dibao') {
      labels.add('低保人口');
    }
    if (_isTrue(row['receives_extreme_poverty_support']) &&
        civilAssistanceType != 'extreme_poverty_support') {
      labels.add('特困供养');
    }
    if ((disabilityLevel != null && disabilityLevel != 'none') ||
        (disabilityType != null && disabilityType != 'none')) {
      labels.add('残疾');
    }
    if (specificIdentity != 'none') {
      labels.add(PersonOptions.specificIdentityLabel(specificIdentity));
    } else {
      if (_isTrue(row['is_left_behind_child'])) labels.add('留守儿童');
      if (_isTrue(row['is_veteran'])) labels.add('退役军人');
    }
    return labels.join('；');
  }

  bool _isTrue(Object? value) {
    return switch (value) {
      bool value => value,
      int value => value == 1,
      num value => value.toInt() == 1,
      String value => value == '1' || value.toLowerCase() == 'true',
      _ => false,
    };
  }

  String? _blankToNull(String? value) {
    final trimmed = value?.trim();
    if (trimmed == null || trimmed.isEmpty) return null;
    return trimmed;
  }
}

class AdvancedQueryException implements Exception {
  const AdvancedQueryException(this.message);

  final String message;

  @override
  String toString() => message;
}
