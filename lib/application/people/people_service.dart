import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sqlite3/sqlite3.dart';

import '../../app/session/package_session.dart';
import '../../core/ids/id_generator.dart';
import '../common/trace_recorder.dart';
import '../common/write_context.dart';
import '../attachments/attachment_models.dart';
import 'person_age.dart';
import 'person_models.dart';
import 'person_options.dart';

final peopleServiceProvider = Provider<PeopleService>((ref) => PeopleService());

final villageOptionsProvider = FutureProvider.autoDispose<List<VillageOption>>((
  ref,
) async {
  final context = ref.watch(currentWriteContextProvider);
  if (context == null) return const <VillageOption>[];
  return ref.watch(peopleServiceProvider).listVillages(context);
});

final peopleListProvider = FutureProvider.autoDispose
    .family<PeopleListResult, PeopleListQuery>((ref, query) async {
      final context = ref.watch(currentWriteContextProvider);
      if (context == null) return PeopleListResult.empty(query);
      return ref.watch(peopleServiceProvider).listPeople(context, query);
    });

final personDetailProvider = FutureProvider.autoDispose
    .family<PersonDetail?, String>((ref, personId) async {
      final context = ref.watch(currentWriteContextProvider);
      if (context == null) return null;
      return ref.watch(peopleServiceProvider).getPerson(context, personId);
    });

class PeopleService {
  PeopleService({
    IdGenerator idGenerator = const IdGenerator(),
    TraceRecorder traceRecorder = const TraceRecorder(),
  }) : _idGenerator = idGenerator,
       _traceRecorder = traceRecorder;

  final IdGenerator _idGenerator;
  final TraceRecorder _traceRecorder;

  static const _idCardBirthDateSql = '''
    CASE
      WHEN LENGTH(REPLACE(REPLACE(TRIM(p.id_card_no), ' ', ''), '-', '')) = 18
        THEN SUBSTR(REPLACE(REPLACE(TRIM(p.id_card_no), ' ', ''), '-', ''), 7, 4) || '-' ||
             SUBSTR(REPLACE(REPLACE(TRIM(p.id_card_no), ' ', ''), '-', ''), 11, 2) || '-' ||
             SUBSTR(REPLACE(REPLACE(TRIM(p.id_card_no), ' ', ''), '-', ''), 13, 2)
      WHEN LENGTH(REPLACE(REPLACE(TRIM(p.id_card_no), ' ', ''), '-', '')) = 15
        THEN '19' || SUBSTR(REPLACE(REPLACE(TRIM(p.id_card_no), ' ', ''), '-', ''), 7, 2) || '-' ||
             SUBSTR(REPLACE(REPLACE(TRIM(p.id_card_no), ' ', ''), '-', ''), 9, 2) || '-' ||
             SUBSTR(REPLACE(REPLACE(TRIM(p.id_card_no), ' ', ''), '-', ''), 11, 2)
      ELSE NULL
    END
  ''';

  Future<List<VillageOption>> listVillages(WriteContext context) async {
    final allowedVillageIds = context.allowedVillageIds.toList()..sort();
    final accessSql = allowedVillageIds.isEmpty
        ? ''
        : 'AND id IN (${List.filled(allowedVillageIds.length, '?').join(', ')})';
    final rows = context.database.raw.select('''
      SELECT id, town_id, name
      FROM villages
      WHERE status = 'active' AND deleted_at IS NULL $accessSql
      ORDER BY name;
      ''', allowedVillageIds);
    return [
      for (final row in rows)
        VillageOption(
          id: row['id'] as String,
          townId: row['town_id'] as String,
          name: row['name'] as String,
        ),
    ];
  }

  Future<PeopleListResult> listPeople(
    WriteContext context, [
    PeopleListQuery query = const PeopleListQuery(),
  ]) async {
    final normalized = query.normalized();
    final database = context.database.raw;
    final whereClauses = <String>["p.status <> 'deleted'"];
    final parameters = <Object?>[];

    if (normalized.villageId != null) {
      whereClauses.add('p.current_village_id = ?');
      parameters.add(normalized.villageId);
    }
    if (normalized.gender != null) {
      whereClauses.add('p.gender = ?');
      parameters.add(normalized.gender);
    }
    if (normalized.populationStatus != null) {
      whereClauses.add('p.population_status = ?');
      parameters.add(normalized.populationStatus);
    }
    if (normalized.residenceStatus != null) {
      whereClauses.add('p.residence_status = ?');
      parameters.add(normalized.residenceStatus);
    }
    if (normalized.employmentStatus != null) {
      whereClauses.add('p.employment_status = ?');
      parameters.add(normalized.employmentStatus);
    }
    if (normalized.educationLevel != null) {
      whereClauses.add('p.education_level = ?');
      parameters.add(normalized.educationLevel);
    }
    if (normalized.schoolStatus != null) {
      whereClauses.add('p.school_status = ?');
      parameters.add(normalized.schoolStatus);
    }
    if (normalized.schoolStage != null) {
      whereClauses.add('p.school_stage = ?');
      parameters.add(normalized.schoolStage);
    }
    if (normalized.maritalStatus != null) {
      whereClauses.add('p.marital_status = ?');
      parameters.add(normalized.maritalStatus);
    }
    if (normalized.workAbilityStatus != null) {
      whereClauses.add('p.work_ability_status = ?');
      parameters.add(normalized.workAbilityStatus);
    }
    if (normalized.ethnicity != null) {
      whereClauses.add('p.ethnicity = ?');
      parameters.add(normalized.ethnicity);
    }
    if (normalized.politicalStatus != null) {
      whereClauses.add('p.political_status = ?');
      parameters.add(normalized.politicalStatus);
    }
    if (normalized.laborSkillType != null) {
      if (normalized.laborSkillType == 'none') {
        whereClauses.add('''
          (
            p.labor_skill_type IS NULL
            OR TRIM(p.labor_skill_type) = ''
            OR p.labor_skill_type = 'none'
          )
        ''');
      } else {
        whereClauses.add('p.labor_skill_type = ?');
        parameters.add(normalized.laborSkillType);
      }
    }
    if (normalized.civilAssistanceType != null) {
      whereClauses.add('p.civil_assistance_type = ?');
      parameters.add(normalized.civilAssistanceType);
    }
    if (normalized.disabilityLevel != null) {
      if (normalized.disabilityLevel == 'none') {
        whereClauses.add('''
          (
            p.disability_level IS NULL
            OR TRIM(p.disability_level) = ''
            OR p.disability_level = 'none'
          )
        ''');
      } else {
        whereClauses.add('p.disability_level = ?');
        parameters.add(normalized.disabilityLevel);
      }
    }
    if (normalized.disabilityType != null) {
      if (normalized.disabilityType == 'none') {
        whereClauses.add('''
          (
            p.disability_type IS NULL
            OR TRIM(p.disability_type) = ''
            OR p.disability_type = 'none'
          )
        ''');
      } else {
        whereClauses.add('p.disability_type = ?');
        parameters.add(normalized.disabilityType);
      }
    }
    if (normalized.specificIdentity != null) {
      whereClauses.add('p.specific_identity = ?');
      parameters.add(normalized.specificIdentity);
    }
    if (normalized.isReturnEntrepreneur != null) {
      whereClauses.add('p.is_return_entrepreneur = ?');
      parameters.add(normalized.isReturnEntrepreneur! ? 1 : 0);
    }
    if (normalized.isNewProfessionalFarmer != null) {
      whereClauses.add('p.is_new_professional_farmer = ?');
      parameters.add(normalized.isNewProfessionalFarmer! ? 1 : 0);
    }
    if (normalized.ageFilter != null) {
      _applyAgeFilter(
        normalized.ageFilter!,
        whereClauses: whereClauses,
        parameters: parameters,
      );
    } else {
      _validateAgeRange(normalized.minAge, normalized.maxAge);
      final today = DateTime.now();
      if (normalized.minAge != null) {
        whereClauses.add('($_idCardBirthDateSql) <= ?');
        parameters.add(
          PersonAgeRules.isoDate(
            PersonAgeRules.subtractYears(today, normalized.minAge!),
          ),
        );
      }
      if (normalized.maxAge != null) {
        whereClauses.add('($_idCardBirthDateSql) > ?');
        parameters.add(
          PersonAgeRules.isoDate(
            PersonAgeRules.subtractYears(today, normalized.maxAge! + 1),
          ),
        );
      }
    }
    for (final tagId in normalized.tagIds.toList()..sort()) {
      whereClauses.add('''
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
      parameters.add(tagId);
    }
    if (normalized.withoutHouseholdOnly) {
      whereClauses.add('hm.person_id IS NULL');
    } else if (normalized.inHouseholdOnly) {
      whereClauses.add('hm.person_id IS NOT NULL');
    }
    if (normalized.isHouseholdHead != null) {
      whereClauses.add('hm.person_id IS NOT NULL');
      whereClauses.add('COALESCE(hm.is_household_head, 0) = ?');
      parameters.add(normalized.isHouseholdHead! ? 1 : 0);
    }
    if (normalized.keyword != null) {
      _applyKeywordFilter(
        context,
        normalized.keyword!,
        whereClauses: whereClauses,
        parameters: parameters,
      );
    }
    if (normalized.cursor case final PeopleListCursor cursor) {
      if (cursor.updatedAt.trim().isEmpty || cursor.personId.trim().isEmpty) {
        throw const PeopleException('人员列表游标无效');
      }
      whereClauses.add('''
        (
          p.updated_at < ?
          OR (p.updated_at = ? AND p.id < ?)
        )
      ''');
      parameters.addAll([cursor.updatedAt, cursor.updatedAt, cursor.personId]);
    }

    final fromSql = '''
      FROM persons p
      JOIN villages v ON v.id = p.current_village_id
      LEFT JOIN household_memberships hm
        ON hm.person_id = p.id AND hm.is_current = 1
      LEFT JOIN households h ON h.id = hm.household_id
    ''';
    final whereSql = 'WHERE ${whereClauses.join(' AND ')}';
    final fetchedRows = database.select(
      '''
      SELECT p.id, p.name, p.gender, p.id_card_no, p.contact_phone,
             p.birth_date, p.death_date,
             p.population_status, p.residence_status, p.employment_status,
             p.education_level, p.school_status, p.marital_status,
             p.work_ability_status, p.labor_skill_type, p.receives_dibao,
             p.receives_extreme_poverty_support, p.civil_assistance_type,
             p.disability_level,
             p.disability_type, p.is_left_behind_child,
             p.is_veteran, p.specific_identity,
             p.current_village_id,
             p.updated_at, v.name AS village_name, h.household_no,
             hm.is_household_head,
             (
               SELECT GROUP_CONCAT(tag_rows.name, '、')
               FROM (
                 SELECT t.name
                 FROM tag_assignments ta
                 JOIN tags t ON t.id = ta.tag_id
                 WHERE ta.object_type = 'person'
                   AND ta.object_id = p.id
                   AND ta.status = 'active'
                   AND ta.removed_at IS NULL
                   AND t.status = 'active'
                 ORDER BY t.category, t.name
               ) tag_rows
             ) AS tag_summary
      $fromSql
      $whereSql
      ORDER BY p.updated_at DESC, p.id DESC
      LIMIT ?;
      ''',
      [...parameters, normalized.safePageSize + 1],
    );
    final hasMore = fetchedRows.length > normalized.safePageSize;
    final rows = fetchedRows.take(normalized.safePageSize).toList();
    final nextCursor = hasMore && rows.isNotEmpty
        ? PeopleListCursor(
            updatedAt: rows.last['updated_at'] as String,
            personId: rows.last['id'] as String,
          )
        : null;
    return PeopleListResult(
      query: normalized,
      hasMore: hasMore,
      nextCursor: nextCursor,
      items: [
        for (final row in rows)
          PersonSummary(
            id: row['id'] as String,
            name: row['name'] as String,
            gender: row['gender'] as String,
            idCardNo: row['id_card_no'] as String?,
            contactPhone: row['contact_phone'] as String?,
            birthDate: row['birth_date'] as String?,
            deathDate: row['death_date'] as String?,
            populationStatus: row['population_status'] as String,
            residenceStatus: row['residence_status'] as String,
            employmentStatus: row['employment_status'] as String?,
            educationLevel: row['education_level'] as String?,
            schoolStatus: row['school_status'] as String?,
            maritalStatus: row['marital_status'] as String?,
            workAbilityStatus: row['work_ability_status'] as String?,
            laborSkillType: row['labor_skill_type'] as String?,
            receivesDibao: _boolValue(row['receives_dibao']),
            receivesExtremePovertySupport: _boolValue(
              row['receives_extreme_poverty_support'],
            ),
            civilAssistanceType: _resolvedCivilAssistanceType(
              row['civil_assistance_type'] as String?,
              receivesDibao: _boolValue(row['receives_dibao']),
              receivesExtremePovertySupport: _boolValue(
                row['receives_extreme_poverty_support'],
              ),
            ),
            hasDisability:
                _blankToNull(row['disability_level'] as String?) != null ||
                _blankToNull(row['disability_type'] as String?) != null,
            isLeftBehindChild: _boolValue(row['is_left_behind_child']),
            isVeteran: _boolValue(row['is_veteran']),
            specificIdentity: PersonOptions.normalizeSpecificIdentity(
              row['specific_identity'] as String?,
            ),
            villageId: row['current_village_id'] as String,
            villageName: row['village_name'] as String,
            householdNo: row['household_no'] as String?,
            isHouseholdHead: (row['is_household_head'] as int? ?? 0) == 1,
            tagSummary: row['tag_summary'] as String?,
            updatedAt: DateTime.parse(row['updated_at'] as String),
          ),
      ],
    );
  }

  void _applyKeywordFilter(
    WriteContext context,
    String keyword, {
    required List<String> whereClauses,
    required List<Object?> parameters,
  }) {
    final compact = keyword.replaceAll(RegExp(r'[\s\-]'), '');
    if (compact.isEmpty) {
      throw const PeopleException('请输入有效关键词');
    }
    final normalizedIdentity = compact.toUpperCase();
    final isIdentityNumber = RegExp(
      r'^(?:\d{15}|\d{17}[\dX])$',
    ).hasMatch(normalizedIdentity);
    if (isIdentityNumber) {
      whereClauses.add('p.id_card_hmac = ?');
      parameters.add(_idCardHmac(context, normalizedIdentity));
      return;
    }

    final isNumeric = RegExp(r'^\d+$').hasMatch(compact);
    if (isNumeric && compact.length == 11 && compact.startsWith('1')) {
      whereClauses.add('p.contact_phone COLLATE NOCASE = ?');
      parameters.add(compact);
      return;
    }

    final prefix = '${_escapeLikePattern(compact)}%';
    if (isNumeric) {
      if (compact.length >= 7) {
        whereClauses.add('''
          p.id IN (
            SELECT search_p.id
            FROM persons search_p
            WHERE search_p.status <> 'deleted'
              AND search_p.contact_phone COLLATE NOCASE LIKE ? ESCAPE '^'
            UNION
            SELECT search_hm.person_id
            FROM households search_h
            JOIN household_memberships search_hm
              ON search_hm.household_id = search_h.id
             AND search_hm.is_current = 1
            WHERE search_h.household_no COLLATE NOCASE LIKE ? ESCAPE '^'
          )
        ''');
        parameters.addAll([prefix, prefix]);
      } else {
        whereClauses.add('''
          p.id IN (
            SELECT search_hm.person_id
            FROM households search_h
            JOIN household_memberships search_hm
              ON search_hm.household_id = search_h.id
             AND search_hm.is_current = 1
            WHERE search_h.household_no COLLATE NOCASE LIKE ? ESCAPE '^'
          )
        ''');
        parameters.add(prefix);
      }
      return;
    }

    whereClauses.add('''
      p.id IN (
        SELECT search_p.id
        FROM persons search_p
        WHERE search_p.status <> 'deleted'
          AND search_p.name COLLATE NOCASE LIKE ? ESCAPE '^'
        UNION
        SELECT search_p.id
        FROM persons search_p
        WHERE search_p.status <> 'deleted'
          AND search_p.former_name COLLATE NOCASE LIKE ? ESCAPE '^'
        UNION
        SELECT search_hm.person_id
        FROM households search_h
        JOIN household_memberships search_hm
          ON search_hm.household_id = search_h.id
         AND search_hm.is_current = 1
        WHERE search_h.household_no COLLATE NOCASE LIKE ? ESCAPE '^'
      )
    ''');
    parameters.addAll([prefix, prefix, prefix]);
  }

  void _validateAgeRange(int? minAge, int? maxAge) {
    if (minAge != null && (minAge < 0 || minAge > 150)) {
      throw const PeopleException('最小年龄必须在 0 到 150 之间');
    }
    if (maxAge != null && (maxAge < 0 || maxAge > 150)) {
      throw const PeopleException('最大年龄必须在 0 到 150 之间');
    }
    if (minAge != null && maxAge != null && minAge > maxAge) {
      throw const PeopleException('最小年龄不能大于最大年龄');
    }
  }

  void _applyAgeFilter(
    PersonAgeFilter filter, {
    required List<String> whereClauses,
    required List<Object?> parameters,
  }) {
    final value = filter.value;
    final upperValue = filter.upperValue;
    if (value == null || value < 0 || value > 150) {
      throw const PeopleException('年龄必须在 0 到 150 之间');
    }
    if (filter.operator == PersonAgeOperator.range &&
        (upperValue == null ||
            upperValue < 0 ||
            upperValue > 150 ||
            value > upperValue)) {
      throw const PeopleException('年龄区间必须在 0 到 150 之间且起始值不能大于结束值');
    }

    final today = DateTime.now();
    void addAtLeast(int age) {
      whereClauses.add('($_idCardBirthDateSql) <= ?');
      parameters.add(
        PersonAgeRules.isoDate(PersonAgeRules.subtractYears(today, age)),
      );
    }

    void addAtMost(int age) {
      whereClauses.add('($_idCardBirthDateSql) > ?');
      parameters.add(
        PersonAgeRules.isoDate(PersonAgeRules.subtractYears(today, age + 1)),
      );
    }

    switch (filter.operator) {
      case PersonAgeOperator.lessThan:
        addAtMost(value - 1);
      case PersonAgeOperator.lessThanOrEqual:
        addAtMost(value);
      case PersonAgeOperator.equal:
        addAtLeast(value);
        addAtMost(value);
      case PersonAgeOperator.greaterThanOrEqual:
        addAtLeast(value);
      case PersonAgeOperator.greaterThan:
        addAtLeast(value + 1);
      case PersonAgeOperator.range:
        addAtLeast(value);
        addAtMost(upperValue!);
    }
  }

  Future<PersonDetail?> getPerson(WriteContext context, String personId) async {
    final rows = context.database.raw.select(
      '''
      SELECT p.*, v.name AS village_name, h.id AS household_id,
             h.household_no, hm.relation_to_head, hm.is_household_head
      FROM persons p
      JOIN villages v ON v.id = p.current_village_id
      LEFT JOIN household_memberships hm
        ON hm.person_id = p.id AND hm.is_current = 1
      LEFT JOIN households h ON h.id = hm.household_id
      WHERE p.id = ? AND p.status <> 'deleted'
      LIMIT 1;
      ''',
      [personId],
    );
    if (rows.isEmpty) return null;
    final row = rows.first;
    return PersonDetail(
      id: row['id'] as String,
      name: row['name'] as String,
      gender: row['gender'] as String,
      formerName: row['former_name'] as String?,
      idCardNo: row['id_card_no'] as String?,
      birthDate: row['birth_date'] as String?,
      ethnicity: row['ethnicity'] as String?,
      politicalStatus: row['political_status'] as String?,
      photoAttachmentId: row['photo_attachment_id'] as String?,
      registeredAddress: row['registered_address'] as String?,
      currentAddress: row['current_address'] as String?,
      populationStatus: row['population_status'] as String,
      residenceStatus: row['residence_status'] as String,
      contactPhone: row['contact_phone'] as String?,
      employmentStatus: row['employment_status'] as String?,
      educationLevel: row['education_level'] as String?,
      schoolStatus: row['school_status'] as String?,
      schoolStage: row['school_stage'] as String?,
      schoolName: row['school_name'] as String?,
      schoolGrade: row['school_grade'] as String?,
      maritalStatus: row['marital_status'] as String?,
      deathDate: row['death_date'] as String?,
      workAbilityStatus: row['work_ability_status'] as String?,
      laborSkillType: row['labor_skill_type'] as String?,
      isReturnEntrepreneur: _boolValue(row['is_return_entrepreneur']),
      isNewProfessionalFarmer: _boolValue(row['is_new_professional_farmer']),
      receivesDibao: _boolValue(row['receives_dibao']),
      receivesExtremePovertySupport: _boolValue(
        row['receives_extreme_poverty_support'],
      ),
      civilAssistanceType: _resolvedCivilAssistanceType(
        row['civil_assistance_type'] as String?,
        receivesDibao: _boolValue(row['receives_dibao']),
        receivesExtremePovertySupport: _boolValue(
          row['receives_extreme_poverty_support'],
        ),
      ),
      disabilityLevel: row['disability_level'] as String?,
      disabilityType: row['disability_type'] as String?,
      isLeftBehindChild: _boolValue(row['is_left_behind_child']),
      isVeteran: _boolValue(row['is_veteran']),
      specificIdentity: PersonOptions.normalizeSpecificIdentity(
        row['specific_identity'] as String?,
      ),
      status: row['status'] as String,
      villageId: row['current_village_id'] as String,
      villageName: row['village_name'] as String,
      objectVersion: row['object_version'] as int,
      createdAt: DateTime.parse(row['created_at'] as String),
      updatedAt: DateTime.parse(row['updated_at'] as String),
      remark: row['remark'] as String?,
      householdId: row['household_id'] as String?,
      householdNo: row['household_no'] as String?,
      relationToHead: row['relation_to_head'] as String?,
      isHouseholdHead: (row['is_household_head'] as int? ?? 0) == 1,
    );
  }

  Future<String> createPerson(
    WriteContext context,
    CreatePersonInput input,
  ) async {
    _validatePersonInput(
      name: input.name,
      gender: input.gender,
      villageId: input.villageId,
      populationStatus: input.populationStatus,
      residenceStatus: input.residenceStatus,
      idCardNo: input.idCardNo,
      birthDate: input.birthDate,
      deathDate: input.deathDate,
      employmentStatus: input.employmentStatus,
      educationLevel: input.educationLevel,
      schoolStatus: input.schoolStatus,
      schoolStage: input.schoolStage,
      maritalStatus: input.maritalStatus,
      workAbilityStatus: input.workAbilityStatus,
      laborSkillType: input.laborSkillType,
      disabilityLevel: input.disabilityLevel,
      disabilityType: input.disabilityType,
    );
    final database = context.database.raw;
    final now = DateTime.now().toUtc();
    final timestamp = now.toIso8601String();
    final personId = _idGenerator.newId();
    final batchId = _traceRecorder.newBatchId();
    final village = _requireVillage(database, input.villageId);
    final specificIdentity = _resolvedSpecificIdentity(
      input.specificIdentity,
      isLeftBehindChild: input.isLeftBehindChild,
      isVeteran: input.isVeteran,
    );
    final civilAssistanceType = _resolvedCivilAssistanceType(
      input.civilAssistanceType,
      receivesDibao: input.receivesDibao,
      receivesExtremePovertySupport: input.receivesExtremePovertySupport,
    );
    final idCardHmac = _idCardHmac(context, input.idCardNo);
    if (idCardHmac != null) {
      _ensureNoDuplicateIdCard(database, idCardHmac);
    }

    database.execute('BEGIN IMMEDIATE;');
    try {
      database.execute(
        '''
	        INSERT INTO persons (
	          id, name, former_name, gender, id_card_no, id_card_hmac,
		          birth_date, ethnicity, political_status, photo_attachment_id,
		          current_town_id,
		          current_village_id, registered_address, current_address,
		          contact_phone, residence_status, employment_status,
			          education_level, school_status, school_stage,
			          school_name, school_grade, marital_status, death_date,
			          work_ability_status,
		          labor_skill_type, is_return_entrepreneur,
	          is_new_professional_farmer, receives_dibao,
	          receives_extreme_poverty_support, disability_level,
	          disability_type, is_left_behind_child,
	          is_veteran, specific_identity, population_status,
		          current_summary, status, created_at,
	          created_by, updated_at, updated_by, object_version, source,
	          batch_id, remark
	        ) VALUES (
	          ?, ?, NULLIF(?, ''), ?, NULLIF(?, ''), NULLIF(?, ''),
		          NULLIF(?, ''), NULLIF(?, ''), NULLIF(?, ''), NULLIF(?, ''), ?, ?,
		          NULLIF(?, ''), NULLIF(?, ''), NULLIF(?, ''), ?,
			          NULLIF(?, ''), ?, ?, NULLIF(?, ''), NULLIF(?, ''),
			          NULLIF(?, ''), ?, NULLIF(?, ''),
		          ?, NULLIF(?, ''), ?, ?, ?, ?, NULLIF(?, ''),
	          NULLIF(?, ''), ?, ?, ?, ?, ?, 'active',
	          ?, ?, ?, ?, 1, 'manual', ?, NULLIF(?, '')
	        );
	        ''',
        [
          personId,
          input.name.trim(),
          _nullableTextParam(input.formerName),
          input.gender,
          _nullableTextParam(input.idCardNo),
          idCardHmac ?? '',
          _nullableTextParam(input.birthDate),
          _nullableTextParam(input.ethnicity),
          _nullableTextParam(input.politicalStatus),
          _nullableTextParam(input.photoAttachmentId),
          village.townId,
          village.id,
          _nullableTextParam(input.registeredAddress),
          _nullableTextParam(input.currentAddress),
          _nullableTextParam(input.contactPhone),
          input.residenceStatus,
          _nullableTextParam(input.employmentStatus),
          _normalizedOption(input.educationLevel, 'unknown'),
          _normalizedOption(input.schoolStatus, 'unknown'),
          _nullableTextParam(input.schoolStage),
          _nullableTextParam(input.schoolName),
          _nullableTextParam(input.schoolGrade),
          _normalizedOption(input.maritalStatus, 'unknown'),
          _nullableTextParam(input.deathDate),
          _normalizedOption(input.workAbilityStatus, 'able'),
          _nullableTextParam(input.laborSkillType),
          _boolParam(input.isReturnEntrepreneur),
          _boolParam(input.isNewProfessionalFarmer),
          _boolParam(input.receivesDibao),
          _boolParam(input.receivesExtremePovertySupport),
          _nullableTextParam(input.disabilityLevel),
          _nullableTextParam(input.disabilityType),
          _boolParam(specificIdentity == 'left_behind_child'),
          _boolParam(specificIdentity == 'veteran'),
          specificIdentity,
          input.populationStatus,
          _currentSummaryJson(
            villageName: village.name,
            populationStatus: input.populationStatus,
            residenceStatus: input.residenceStatus,
            employmentStatus: input.employmentStatus,
            educationLevel: input.educationLevel,
            maritalStatus: input.maritalStatus,
            workAbilityStatus: input.workAbilityStatus,
          ),
          timestamp,
          context.userId,
          timestamp,
          context.userId,
          batchId,
          _nullableTextParam(input.remark),
        ],
      );
      database.execute(
        'UPDATE persons SET civil_assistance_type = ? WHERE id = ?;',
        [civilAssistanceType, personId],
      );
      _syncPhotoLinkInsideTransaction(
        context,
        personId: personId,
        previousAttachmentId: null,
        attachmentId: input.photoAttachmentId,
        batchId: batchId,
        now: now,
      );
      _traceRecorder.recordChange(
        context: context,
        objectType: 'person',
        objectId: personId,
        operation: 'create',
        fieldChanges: {
          'after': _personChangeJson(
            input,
            villageName: village.name,
            objectVersion: 1,
          ),
        },
        baseObjectVersion: 0,
        newObjectVersion: 1,
        batchId: batchId,
        action: 'person.create',
        now: now,
      );
      database.execute('COMMIT;');
      return personId;
    } catch (_) {
      database.execute('ROLLBACK;');
      rethrow;
    }
  }

  Future<void> updatePerson(
    WriteContext context,
    UpdatePersonInput input,
  ) async {
    _validatePersonInput(
      name: input.name,
      gender: input.gender,
      villageId: input.villageId,
      populationStatus: input.populationStatus,
      residenceStatus: input.residenceStatus,
      idCardNo: input.idCardNo,
      birthDate: input.birthDate,
      deathDate: input.deathDate,
      employmentStatus: input.employmentStatus,
      educationLevel: input.educationLevel,
      schoolStatus: input.schoolStatus,
      schoolStage: input.schoolStage,
      maritalStatus: input.maritalStatus,
      workAbilityStatus: input.workAbilityStatus,
      laborSkillType: input.laborSkillType,
      disabilityLevel: input.disabilityLevel,
      disabilityType: input.disabilityType,
    );
    final database = context.database.raw;
    final before = _requirePersonRow(database, input.personId);
    final village = _requireVillage(database, input.villageId);
    final specificIdentity = _resolvedSpecificIdentity(
      input.specificIdentity,
      isLeftBehindChild: input.isLeftBehindChild,
      isVeteran: input.isVeteran,
    );
    final civilAssistanceType = _resolvedCivilAssistanceType(
      input.civilAssistanceType,
      receivesDibao: input.receivesDibao,
      receivesExtremePovertySupport: input.receivesExtremePovertySupport,
    );
    final idCardHmac = _idCardHmac(context, input.idCardNo);
    if (idCardHmac != null) {
      _ensureNoDuplicateIdCard(
        database,
        idCardHmac,
        excludingPersonId: input.personId,
      );
    }

    final now = DateTime.now().toUtc();
    final timestamp = now.toIso8601String();
    final batchId = _traceRecorder.newBatchId();
    final oldVersion = before['object_version'] as int;
    final newVersion = oldVersion + 1;

    database.execute('BEGIN IMMEDIATE;');
    try {
      database.execute(
        '''
	        UPDATE persons
	        SET name = ?, former_name = NULLIF(?, ''), gender = ?,
	            id_card_no = NULLIF(?, ''), id_card_hmac = NULLIF(?, ''),
		            birth_date = NULLIF(?, ''), ethnicity = NULLIF(?, ''),
		            political_status = NULLIF(?, ''),
		            photo_attachment_id = NULLIF(?, ''), current_town_id = ?,
		            current_village_id = ?, population_status = ?,
		            registered_address = NULLIF(?, ''),
		            current_address = NULLIF(?, ''),
		            contact_phone = NULLIF(?, ''), residence_status = ?,
		            employment_status = NULLIF(?, ''),
		            education_level = ?, school_status = ?,
		            school_stage = NULLIF(?, ''),
		            school_name = NULLIF(?, ''),
		            school_grade = NULLIF(?, ''), marital_status = ?,
		            death_date = NULLIF(?, ''), work_ability_status = ?,
		            labor_skill_type = NULLIF(?, ''),
		            is_return_entrepreneur = ?,
		            is_new_professional_farmer = ?,
		            receives_dibao = ?,
	            receives_extreme_poverty_support = ?,
	            disability_level = NULLIF(?, ''),
	            disability_type = NULLIF(?, ''),
	            is_left_behind_child = ?,
		            is_veteran = ?,
		            specific_identity = ?,
		            current_summary = ?, updated_at = ?, updated_by = ?,
	            object_version = ?, batch_id = ?, remark = NULLIF(?, '')
	        WHERE id = ? AND status <> 'deleted';
	        ''',
        [
          input.name.trim(),
          _nullableTextParam(input.formerName),
          input.gender,
          _nullableTextParam(input.idCardNo),
          idCardHmac ?? '',
          _nullableTextParam(input.birthDate),
          _nullableTextParam(input.ethnicity),
          _nullableTextParam(input.politicalStatus),
          _nullableTextParam(input.photoAttachmentId),
          village.townId,
          village.id,
          input.populationStatus,
          _nullableTextParam(input.registeredAddress),
          _nullableTextParam(input.currentAddress),
          _nullableTextParam(input.contactPhone),
          input.residenceStatus,
          _nullableTextParam(input.employmentStatus),
          _normalizedOption(input.educationLevel, 'unknown'),
          _normalizedOption(input.schoolStatus, 'unknown'),
          _nullableTextParam(input.schoolStage),
          _nullableTextParam(input.schoolName),
          _nullableTextParam(input.schoolGrade),
          _normalizedOption(input.maritalStatus, 'unknown'),
          _nullableTextParam(input.deathDate),
          _normalizedOption(input.workAbilityStatus, 'able'),
          _nullableTextParam(input.laborSkillType),
          _boolParam(input.isReturnEntrepreneur),
          _boolParam(input.isNewProfessionalFarmer),
          _boolParam(input.receivesDibao),
          _boolParam(input.receivesExtremePovertySupport),
          _nullableTextParam(input.disabilityLevel),
          _nullableTextParam(input.disabilityType),
          _boolParam(specificIdentity == 'left_behind_child'),
          _boolParam(specificIdentity == 'veteran'),
          specificIdentity,
          _currentSummaryJson(
            villageName: village.name,
            populationStatus: input.populationStatus,
            residenceStatus: input.residenceStatus,
            employmentStatus: input.employmentStatus,
            educationLevel: input.educationLevel,
            maritalStatus: input.maritalStatus,
            workAbilityStatus: input.workAbilityStatus,
          ),
          timestamp,
          context.userId,
          newVersion,
          batchId,
          _nullableTextParam(input.remark),
          input.personId,
        ],
      );
      database.execute(
        'UPDATE persons SET civil_assistance_type = ? WHERE id = ?;',
        [civilAssistanceType, input.personId],
      );
      _syncPhotoLinkInsideTransaction(
        context,
        personId: input.personId,
        previousAttachmentId: before['photo_attachment_id'] as String?,
        attachmentId: input.photoAttachmentId,
        batchId: batchId,
        now: now,
      );
      final oldPopulationStatus = before['population_status'] as String;
      if (oldPopulationStatus != input.populationStatus) {
        database.execute(
          '''
          INSERT INTO person_status_events (
            id, person_id, event_type, event_date, old_status, new_status,
            created_at, created_by, batch_id
          ) VALUES (?, ?, 'status_change', ?, ?, ?, ?, ?, ?);
          ''',
          [
            _idGenerator.newId(),
            input.personId,
            timestamp,
            oldPopulationStatus,
            input.populationStatus,
            timestamp,
            context.userId,
            batchId,
          ],
        );
      }
      _traceRecorder.recordChange(
        context: context,
        objectType: 'person',
        objectId: input.personId,
        operation: 'update',
        fieldChanges: {
          'before': _rowChangeJson(before),
          'after': _personChangeJson(
            CreatePersonInput(
              name: input.name,
              gender: input.gender,
              villageId: input.villageId,
              populationStatus: input.populationStatus,
              residenceStatus: input.residenceStatus,
              formerName: input.formerName,
              idCardNo: input.idCardNo,
              birthDate: input.birthDate,
              ethnicity: input.ethnicity,
              politicalStatus: input.politicalStatus,
              photoAttachmentId: input.photoAttachmentId,
              registeredAddress: input.registeredAddress,
              currentAddress: input.currentAddress,
              contactPhone: input.contactPhone,
              employmentStatus: input.employmentStatus,
              educationLevel: input.educationLevel,
              schoolStatus: input.schoolStatus,
              schoolStage: input.schoolStage,
              schoolName: input.schoolName,
              schoolGrade: input.schoolGrade,
              maritalStatus: input.maritalStatus,
              deathDate: input.deathDate,
              workAbilityStatus: input.workAbilityStatus,
              laborSkillType: input.laborSkillType,
              isReturnEntrepreneur: input.isReturnEntrepreneur,
              isNewProfessionalFarmer: input.isNewProfessionalFarmer,
              receivesDibao: input.receivesDibao,
              receivesExtremePovertySupport:
                  input.receivesExtremePovertySupport,
              civilAssistanceType: civilAssistanceType,
              disabilityLevel: input.disabilityLevel,
              disabilityType: input.disabilityType,
              isLeftBehindChild: input.isLeftBehindChild,
              isVeteran: input.isVeteran,
              specificIdentity: specificIdentity,
              remark: input.remark,
            ),
            villageName: village.name,
            objectVersion: newVersion,
          ),
        },
        baseObjectVersion: oldVersion,
        newObjectVersion: newVersion,
        batchId: batchId,
        action: 'person.update',
        now: now,
      );
      database.execute('COMMIT;');
    } catch (_) {
      database.execute('ROLLBACK;');
      rethrow;
    }
  }

  Future<void> softDeletePerson(WriteContext context, String personId) async {
    final database = context.database.raw;
    final before = _requirePersonRow(database, personId);
    final oldVersion = before['object_version'] as int;
    final newVersion = oldVersion + 1;
    final now = DateTime.now().toUtc();
    final timestamp = now.toIso8601String();
    final batchId = _traceRecorder.newBatchId();

    database.execute('BEGIN IMMEDIATE;');
    try {
      database.execute(
        '''
        UPDATE persons
        SET status = 'deleted', deleted_at = ?, updated_at = ?,
            updated_by = ?, object_version = ?, batch_id = ?
        WHERE id = ? AND status <> 'deleted';
        ''',
        [timestamp, timestamp, context.userId, newVersion, batchId, personId],
      );
      database.execute(
        '''
        UPDATE household_memberships
        SET is_current = 0, effective_to = ?
        WHERE person_id = ? AND is_current = 1;
        ''',
        [timestamp, personId],
      );
      _traceRecorder.recordChange(
        context: context,
        objectType: 'person',
        objectId: personId,
        operation: 'delete',
        fieldChanges: {
          'before': _rowChangeJson(before),
          'after': {'status': 'deleted', 'deleted_at': timestamp},
        },
        baseObjectVersion: oldVersion,
        newObjectVersion: newVersion,
        batchId: batchId,
        action: 'person.delete',
        now: now,
      );
      database.execute('COMMIT;');
    } catch (_) {
      database.execute('ROLLBACK;');
      rethrow;
    }
  }

  void _validatePersonInput({
    required String name,
    required String gender,
    required String villageId,
    required String populationStatus,
    required String residenceStatus,
    String? idCardNo,
    String? birthDate,
    String? deathDate,
    String? employmentStatus,
    String? educationLevel,
    String? schoolStatus,
    String? schoolStage,
    String? maritalStatus,
    String? workAbilityStatus,
    String? laborSkillType,
    String? disabilityLevel,
    String? disabilityType,
  }) {
    if (name.trim().isEmpty) {
      throw const PeopleException('姓名不能为空');
    }
    if (!PersonOptions.isGender(gender)) {
      throw const PeopleException('性别不合法');
    }
    if (villageId.trim().isEmpty) {
      throw const PeopleException('请选择所属村');
    }
    if (!PersonOptions.isPopulationStatus(populationStatus)) {
      throw const PeopleException('人口状态不合法');
    }
    if (!PersonOptions.isResidenceStatus(residenceStatus)) {
      throw const PeopleException('居住状态不合法');
    }
    final normalizedDeathDate = deathDate?.trim() ?? '';
    final deathReference = PersonAgeRules.parseIsoDate(normalizedDeathDate);
    final isDeceased = PersonAgeRules.isDeceased(populationStatus);
    if (isDeceased && normalizedDeathDate.isEmpty) {
      throw const PeopleException('死亡状态需填写死亡日期');
    }
    if (normalizedDeathDate.isNotEmpty && deathReference == null) {
      throw const PeopleException('死亡日期格式应为 YYYY-MM-DD');
    }
    if (deathReference != null &&
        deathReference.isAfter(PersonAgeRules.dateOnly(DateTime.now()))) {
      throw const PeopleException('死亡日期不能晚于今天');
    }
    final birthDateError = PersonAgeRules.validationError(
      birthDate,
      idCardNo: idCardNo,
      referenceDate: isDeceased ? deathReference : null,
    );
    if (birthDateError != null) {
      throw PeopleException(birthDateError);
    }
    final parsedBirthDate = PersonAgeRules.parseIsoDate(birthDate);
    if (deathReference != null &&
        parsedBirthDate != null &&
        deathReference.isBefore(parsedBirthDate)) {
      throw const PeopleException('死亡日期不能早于出生日期');
    }
    if (!PersonOptions.isEmploymentStatus(employmentStatus)) {
      throw const PeopleException('就业状态不合法');
    }
    if (!PersonOptions.isEducationLevel(educationLevel)) {
      throw const PeopleException('学历不合法');
    }
    if (!PersonOptions.isSchoolStatus(schoolStatus)) {
      throw const PeopleException('在校状态不合法');
    }
    if (!PersonOptions.isSchoolStage(schoolStage)) {
      throw const PeopleException('就读阶段不合法');
    }
    if (!PersonOptions.isMaritalStatus(maritalStatus)) {
      throw const PeopleException('婚姻状态不合法');
    }
    if (!PersonOptions.isWorkAbilityStatus(workAbilityStatus)) {
      throw const PeopleException('劳动能力状态不合法');
    }
    if (!PersonOptions.isLaborSkillType(laborSkillType)) {
      throw const PeopleException('技能类型不合法');
    }
    if (!PersonOptions.isDisabilityLevel(disabilityLevel)) {
      throw const PeopleException('残疾等级不合法');
    }
    if (!PersonOptions.isDisabilityType(disabilityType)) {
      throw const PeopleException('残疾类型不合法');
    }
  }

  VillageOption _requireVillage(Database database, String villageId) {
    final rows = database.select(
      '''
      SELECT id, town_id, name
      FROM villages
      WHERE id = ? AND status = 'active' AND deleted_at IS NULL
      LIMIT 1;
      ''',
      [villageId],
    );
    if (rows.isEmpty) {
      throw const PeopleException('所属村不存在或已停用');
    }
    final row = rows.first;
    return VillageOption(
      id: row['id'] as String,
      townId: row['town_id'] as String,
      name: row['name'] as String,
    );
  }

  Row _requirePersonRow(Database database, String personId) {
    final rows = database.select(
      '''
      SELECT *
      FROM persons
      WHERE id = ? AND status <> 'deleted'
      LIMIT 1;
      ''',
      [personId],
    );
    if (rows.isEmpty) {
      throw const PeopleException('人员不存在或已删除');
    }
    return rows.first;
  }

  void _ensureNoDuplicateIdCard(
    Database database,
    String idCardHmac, {
    String? excludingPersonId,
  }) {
    final rows = excludingPersonId == null
        ? database.select(
            '''
	          SELECT id
	          FROM persons
	          WHERE id_card_hmac = ?
	            AND status <> 'deleted'
	          LIMIT 1;
	          ''',
            [idCardHmac],
          )
        : database.select(
            '''
	          SELECT id
	          FROM persons
	          WHERE id_card_hmac = ?
	            AND status <> 'deleted'
	            AND id <> ?
	          LIMIT 1;
	          ''',
            [idCardHmac, excludingPersonId],
          );
    if (rows.isNotEmpty) {
      throw const PeopleException('身份证号已存在');
    }
  }

  String? _idCardHmac(WriteContext context, String? idCardNo) {
    final normalized = _normalizeIdCard(idCardNo);
    if (normalized == null) return null;
    return Hmac(
      sha256,
      context.hmacKey,
    ).convert(utf8.encode('id-card:$normalized')).toString();
  }

  String? _normalizeIdCard(String? value) {
    final normalized = value?.replaceAll(RegExp(r'\s+'), '').toUpperCase();
    if (normalized == null || normalized.isEmpty) return null;
    return normalized;
  }

  String? _blankToNull(String? value) {
    final trimmed = value?.trim();
    if (trimmed == null || trimmed.isEmpty) return null;
    return trimmed;
  }

  String _nullableTextParam(String? value) => _blankToNull(value) ?? '';

  String _normalizedOption(String? value, String fallback) {
    return _blankToNull(value) ?? fallback;
  }

  int _boolParam(bool value) => value ? 1 : 0;

  bool _boolValue(Object? value) {
    return switch (value) {
      bool value => value,
      int value => value == 1,
      num value => value.toInt() == 1,
      String value => value == '1' || value.toLowerCase() == 'true',
      _ => false,
    };
  }

  String _escapeLikePattern(String value) {
    return value
        .replaceAll('^', '^^')
        .replaceAll('%', '^%')
        .replaceAll('_', '^_');
  }

  String _currentSummaryJson({
    required String villageName,
    required String populationStatus,
    required String residenceStatus,
    String? employmentStatus,
    String? educationLevel,
    String? maritalStatus,
    String? workAbilityStatus,
  }) {
    return jsonEncode({
      'village_name': villageName,
      'population_status': PersonOptions.populationStatusLabel(
        populationStatus,
      ),
      'residence_status': PersonOptions.residenceStatusLabel(residenceStatus),
      'employment_status': PersonOptions.employmentStatusLabel(
        employmentStatus,
      ),
      'education_level': PersonOptions.educationLevelLabel(educationLevel),
      'marital_status': PersonOptions.maritalStatusLabel(maritalStatus),
      'work_ability_status': PersonOptions.workAbilityStatusLabel(
        workAbilityStatus,
      ),
    });
  }

  void _syncPhotoLinkInsideTransaction(
    WriteContext context, {
    required String personId,
    required String? previousAttachmentId,
    required String? attachmentId,
    required String batchId,
    required DateTime now,
  }) {
    final previous = _blankToNull(previousAttachmentId);
    final next = _blankToNull(attachmentId);
    if (previous == next) return;
    final database = context.database.raw;

    if (previous != null) {
      database.execute(
        '''
        UPDATE attachment_links
        SET status = 'inactive'
        WHERE attachment_id = ? AND object_type = 'person'
          AND object_id = ? AND link_type = ? AND status = 'active';
        ''',
        [previous, personId, AttachmentLinkTypeCatalog.personPhoto],
      );
    }
    if (next == null) return;

    final attachment = database.select(
      '''
      SELECT attachment_type, attachment_status
      FROM attachments
      WHERE id = ?
      LIMIT 1;
      ''',
      [next],
    );
    if (attachment.isEmpty ||
        attachment.single['attachment_status'] != AttachmentStatus.active ||
        attachment.single['attachment_type'] !=
            AttachmentTypeCatalog.personPhoto) {
      throw const PeopleException('所选头像附件不可用');
    }

    final existing = database.select(
      '''
      SELECT id, status
      FROM attachment_links
      WHERE attachment_id = ? AND object_type = 'person'
        AND object_id = ? AND link_type = ?
      LIMIT 1;
      ''',
      [next, personId, AttachmentLinkTypeCatalog.personPhoto],
    );
    if (existing.isNotEmpty) {
      database.execute(
        'UPDATE attachment_links SET status = \'active\' WHERE id = ?;',
        [existing.single['id'] as String],
      );
      return;
    }

    final linkId = _idGenerator.newId();
    database.execute(
      '''
      INSERT INTO attachment_links (
        id, attachment_id, object_type, object_id, link_type, status,
        created_at, created_by, batch_id
      ) VALUES (?, ?, 'person', ?, ?, 'active', ?, ?, ?);
      ''',
      [
        linkId,
        next,
        personId,
        AttachmentLinkTypeCatalog.personPhoto,
        now.toIso8601String(),
        context.userId,
        batchId,
      ],
    );
    _traceRecorder.recordChange(
      context: context,
      objectType: 'attachment_link',
      objectId: linkId,
      operation: 'create',
      fieldChanges: {
        'after': {
          'attachment_id': next,
          'object_type': 'person',
          'object_id': personId,
          'link_type': AttachmentLinkTypeCatalog.personPhoto,
          'status': 'active',
        },
      },
      baseObjectVersion: 0,
      newObjectVersion: 1,
      batchId: batchId,
      action: 'attachment.link.create',
      now: now,
    );
  }

  Map<String, Object?> _personChangeJson(
    CreatePersonInput input, {
    required String villageName,
    required int objectVersion,
  }) {
    final specificIdentity = _resolvedSpecificIdentity(
      input.specificIdentity,
      isLeftBehindChild: input.isLeftBehindChild,
      isVeteran: input.isVeteran,
    );
    final civilAssistanceType = _resolvedCivilAssistanceType(
      input.civilAssistanceType,
      receivesDibao: input.receivesDibao,
      receivesExtremePovertySupport: input.receivesExtremePovertySupport,
    );
    return {
      'name': input.name.trim(),
      'former_name': _blankToNull(input.formerName),
      'gender': input.gender,
      'id_card_no': _blankToNull(input.idCardNo),
      'birth_date': _blankToNull(input.birthDate),
      'ethnicity': _blankToNull(input.ethnicity),
      'political_status': _blankToNull(input.politicalStatus),
      'photo_attachment_id': _blankToNull(input.photoAttachmentId),
      'village_id': input.villageId,
      'village_name': villageName,
      'population_status': input.populationStatus,
      'residence_status': input.residenceStatus,
      'registered_address': _blankToNull(input.registeredAddress),
      'current_address': _blankToNull(input.currentAddress),
      'contact_phone': _blankToNull(input.contactPhone),
      'employment_status': _blankToNull(input.employmentStatus),
      'education_level': _normalizedOption(input.educationLevel, 'unknown'),
      'school_status': _normalizedOption(input.schoolStatus, 'unknown'),
      'school_stage': _blankToNull(input.schoolStage),
      'school_name': _blankToNull(input.schoolName),
      'school_grade': _blankToNull(input.schoolGrade),
      'marital_status': _normalizedOption(input.maritalStatus, 'unknown'),
      'death_date': _blankToNull(input.deathDate),
      'work_ability_status': _normalizedOption(input.workAbilityStatus, 'able'),
      'labor_skill_type': _blankToNull(input.laborSkillType),
      'is_return_entrepreneur': input.isReturnEntrepreneur,
      'is_new_professional_farmer': input.isNewProfessionalFarmer,
      'receives_dibao': input.receivesDibao,
      'receives_extreme_poverty_support': input.receivesExtremePovertySupport,
      'civil_assistance_type': civilAssistanceType,
      'disability_level': _blankToNull(input.disabilityLevel),
      'disability_type': _blankToNull(input.disabilityType),
      'is_left_behind_child': specificIdentity == 'left_behind_child',
      'is_veteran': specificIdentity == 'veteran',
      'specific_identity': specificIdentity,
      'remark': _blankToNull(input.remark),
      'object_version': objectVersion,
    };
  }

  String _resolvedSpecificIdentity(
    String value, {
    required bool isLeftBehindChild,
    required bool isVeteran,
  }) {
    final normalized = PersonOptions.normalizeSpecificIdentity(value);
    if (normalized != 'none') return normalized;
    if (isLeftBehindChild) return 'left_behind_child';
    if (isVeteran) return 'veteran';
    return 'none';
  }

  String _resolvedCivilAssistanceType(
    String? value, {
    required bool receivesDibao,
    required bool receivesExtremePovertySupport,
  }) {
    final normalized = PersonOptions.normalizeCivilAssistanceType(value);
    if (normalized != 'none') return normalized;
    if (receivesExtremePovertySupport) return 'extreme_poverty_support';
    if (receivesDibao) return 'dibao';
    return 'none';
  }

  Map<String, Object?> _rowChangeJson(Row row) {
    return {
      for (final entry in row.entries)
        if (entry.key != 'id_card_hmac') entry.key: entry.value,
    };
  }
}

class PeopleException implements Exception {
  const PeopleException(this.message);

  final String message;

  @override
  String toString() => message;
}
