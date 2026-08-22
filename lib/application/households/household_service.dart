import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sqlite3/sqlite3.dart';

import '../../app/session/package_session.dart';
import '../../core/ids/id_generator.dart';
import '../common/trace_recorder.dart';
import '../common/write_context.dart';
import 'household_models.dart';

final householdServiceProvider = Provider<HouseholdService>(
  (ref) => HouseholdService(),
);

final householdSearchProvider = FutureProvider.autoDispose
    .family<HouseholdListResult, HouseholdListQuery>((ref, query) async {
      final context = ref.watch(currentWriteContextProvider);
      if (context == null) return HouseholdListResult.empty(query);
      return ref
          .watch(householdServiceProvider)
          .searchHouseholds(context, query);
    });

final householdDetailProvider = FutureProvider.autoDispose
    .family<HouseholdDetail?, String>((ref, householdId) async {
      final context = ref.watch(currentWriteContextProvider);
      if (context == null) return null;
      return ref
          .watch(householdServiceProvider)
          .getHousehold(context, householdId);
    });

final householdPersonCandidateProvider = FutureProvider.autoDispose
    .family<HouseholdPersonCandidateResult, HouseholdPersonCandidateQuery>((
      ref,
      query,
    ) async {
      final context = ref.watch(currentWriteContextProvider);
      if (context == null) return HouseholdPersonCandidateResult.empty;
      return ref
          .watch(householdServiceProvider)
          .searchUnassignedPeople(context, query);
    });

class HouseholdService {
  HouseholdService({
    IdGenerator idGenerator = const IdGenerator(),
    TraceRecorder traceRecorder = const TraceRecorder(),
  }) : _idGenerator = idGenerator,
       _traceRecorder = traceRecorder;

  final IdGenerator _idGenerator;
  final TraceRecorder _traceRecorder;

  Future<HouseholdPersonCandidateResult> searchUnassignedPeople(
    WriteContext context,
    HouseholdPersonCandidateQuery query,
  ) async {
    final villageId = query.normalizedVillageId;
    final keyword = query.normalizedKeyword;
    if (villageId.isEmpty || keyword.isEmpty) {
      return HouseholdPersonCandidateResult.empty;
    }

    final compact = keyword.replaceAll(RegExp(r'[\s-]'), '').toUpperCase();
    final isIdentityNumber = RegExp(
      r'^(?:\d{15}|\d{17}[\dX])$',
    ).hasMatch(compact);
    final isNumeric = RegExp(r'^\d+$').hasMatch(compact);
    final whereClauses = <String>[
      "p.status <> 'deleted'",
      'p.current_village_id = ?',
      '''
        NOT EXISTS (
          SELECT 1
          FROM household_memberships current_membership
          WHERE current_membership.person_id = p.id
            AND current_membership.is_current = 1
        )
      ''',
    ];
    final parameters = <Object?>[villageId];
    var orderSql = 'p.name COLLATE NOCASE, p.birth_date, p.id';

    if (isIdentityNumber) {
      whereClauses.add('p.id_card_hmac = ?');
      parameters.add(_idCardHmac(context, compact));
    } else if (isNumeric) {
      if (compact.length < 7 || compact.length > 11) {
        return HouseholdPersonCandidateResult.empty;
      }
      whereClauses.add('p.contact_phone COLLATE NOCASE LIKE ? ESCAPE \'^\'');
      parameters.add('${_escapeLike(compact)}%');
      orderSql =
          'CASE WHEN p.contact_phone = ? THEN 0 ELSE 1 END, '
          'p.name COLLATE NOCASE, p.id';
      parameters.add(compact);
    } else {
      final escaped = _escapeLike(keyword);
      final prefix = '$escaped%';
      whereClauses.add('''
        (
          p.name COLLATE NOCASE LIKE ? ESCAPE '^'
          OR p.former_name COLLATE NOCASE LIKE ? ESCAPE '^'
        )
      ''');
      parameters.addAll([prefix, prefix]);
      orderSql =
          'CASE '
          'WHEN p.name COLLATE NOCASE = ? THEN 0 '
          'WHEN p.name COLLATE NOCASE LIKE ? ESCAPE \'^\' THEN 1 '
          'ELSE 2 END, '
          'p.name COLLATE NOCASE, p.birth_date, p.id';
      parameters.addAll([keyword, prefix]);
    }

    final rows = context.database.raw.select(
      '''
      SELECT p.id, p.name, p.gender, p.birth_date,
             p.id_card_no, p.contact_phone
      FROM persons p
      WHERE ${whereClauses.join(' AND ')}
      ORDER BY $orderSql
      LIMIT ?;
      ''',
      [...parameters, query.safeLimit + 1],
    );
    final hasMore = rows.length > query.safeLimit;
    return HouseholdPersonCandidateResult(
      hasMore: hasMore,
      items: [
        for (final row in rows.take(query.safeLimit))
          HouseholdPersonCandidate(
            id: row['id'] as String,
            name: row['name'] as String,
            gender: row['gender'] as String,
            birthYear: _birthYear(
              row['birth_date'] as String?,
              row['id_card_no'] as String?,
            ),
            maskedIdCard: _maskedIdCard(row['id_card_no'] as String?),
            maskedPhone: _maskedPhone(row['contact_phone'] as String?),
          ),
      ],
    );
  }

  Future<HouseholdListResult> searchHouseholds(
    WriteContext context,
    HouseholdListQuery query,
  ) async {
    final normalized = query.normalized();
    final whereClauses = <String>[
      "h.household_status <> 'deleted'",
      'h.deleted_at IS NULL',
    ];
    final parameters = <Object?>[];

    if (normalized.villageId != null) {
      whereClauses.add('h.village_id = ?');
      parameters.add(normalized.villageId);
    }
    if (normalized.hasHead != null) {
      final existsOperator = normalized.hasHead! ? 'EXISTS' : 'NOT EXISTS';
      whereClauses.add('''
        $existsOperator (
          SELECT 1
          FROM household_memberships filter_head
          WHERE filter_head.household_id = h.id
            AND filter_head.is_current = 1
            AND filter_head.is_household_head = 1
        )
      ''');
    }
    if (normalized.keyword != null) {
      final escaped = _escapeLike(normalized.keyword!);
      final prefixPattern = '$escaped%';
      final containsPattern = '%$escaped%';
      whereClauses.add('''
        (
          h.household_no COLLATE NOCASE LIKE ? ESCAPE '^'
          OR h.registered_address COLLATE NOCASE LIKE ? ESCAPE '^'
          OR h.current_address COLLATE NOCASE LIKE ? ESCAPE '^'
          OR EXISTS (
            SELECT 1
            FROM household_memberships filter_member
            JOIN persons filter_person ON filter_person.id = filter_member.person_id
            WHERE filter_member.household_id = h.id
              AND filter_member.is_current = 1
              AND filter_member.is_household_head = 1
              AND filter_person.status <> 'deleted'
              AND filter_person.name COLLATE NOCASE LIKE ? ESCAPE '^'
          )
        )
      ''');
      parameters.addAll([
        prefixPattern,
        containsPattern,
        containsPattern,
        containsPattern,
      ]);
    }
    if (normalized.cursor case final HouseholdListCursor cursor) {
      if (cursor.updatedAt.trim().isEmpty ||
          cursor.householdId.trim().isEmpty) {
        throw const HouseholdException('家庭列表游标无效');
      }
      whereClauses.add('''
        (
          h.updated_at < ?
          OR (h.updated_at = ? AND h.id < ?)
        )
      ''');
      parameters.addAll([
        cursor.updatedAt,
        cursor.updatedAt,
        cursor.householdId,
      ]);
    }

    final fetchedRows = context.database.raw.select(
      '''
      SELECT h.id, h.household_no, h.village_id, h.current_address,
             h.household_status, h.updated_at, t.name AS town_name,
             v.name AS village_name,
             (
               SELECT COUNT(*)
               FROM household_memberships count_member
               WHERE count_member.household_id = h.id
                 AND count_member.is_current = 1
             ) AS member_count,
             (
               SELECT head_person.name
               FROM household_memberships head_member
               JOIN persons head_person ON head_person.id = head_member.person_id
               WHERE head_member.household_id = h.id
                 AND head_member.is_current = 1
                 AND head_member.is_household_head = 1
                 AND head_person.status <> 'deleted'
               LIMIT 1
             ) AS head_name
      FROM households h
      JOIN towns t ON t.id = h.town_id
      JOIN villages v ON v.id = h.village_id
      WHERE ${whereClauses.join(' AND ')}
      ORDER BY h.updated_at DESC, h.id DESC
      LIMIT ?;
      ''',
      [...parameters, normalized.safePageSize + 1],
    );
    final hasMore = fetchedRows.length > normalized.safePageSize;
    final rows = fetchedRows.take(normalized.safePageSize).toList();
    final nextCursor = hasMore && rows.isNotEmpty
        ? HouseholdListCursor(
            updatedAt: rows.last['updated_at'] as String,
            householdId: rows.last['id'] as String,
          )
        : null;

    return HouseholdListResult(
      query: normalized,
      items: [for (final row in rows) _householdSummaryFromRow(row)],
      hasMore: hasMore,
      nextCursor: nextCursor,
    );
  }

  HouseholdSummary _householdSummaryFromRow(Row row) {
    return HouseholdSummary(
      id: row['id'] as String,
      householdNo: row['household_no'] as String,
      townName: row['town_name'] as String,
      villageId: row['village_id'] as String,
      villageName: row['village_name'] as String,
      memberCount: row['member_count'] as int,
      householdStatus: row['household_status'] as String,
      currentAddress: row['current_address'] as String?,
      headName: row['head_name'] as String?,
      updatedAt: DateTime.parse(row['updated_at'] as String),
    );
  }

  Future<HouseholdDetail?> getHousehold(
    WriteContext context,
    String householdId,
  ) async {
    final householdRows = context.database.raw.select(
      '''
      SELECT h.*, v.name AS village_name
      FROM households h
      JOIN villages v ON v.id = h.village_id
      WHERE h.id = ? AND h.household_status <> 'deleted'
      LIMIT 1;
      ''',
      [householdId],
    );
    if (householdRows.isEmpty) return null;
    final row = householdRows.first;
    final memberRows = context.database.raw.select(
      '''
      SELECT hm.id AS membership_id, hm.person_id, p.name AS person_name,
             hm.relation_to_head, hm.is_household_head, hm.effective_from,
             hm.effective_to, hm.change_reason
      FROM household_memberships hm
      JOIN persons p ON p.id = hm.person_id
      WHERE hm.household_id = ? AND hm.is_current = 1
      ORDER BY hm.is_household_head DESC, p.name;
      ''',
      [householdId],
    );
    final historyRows = context.database.raw.select(
      '''
      SELECT hm.id AS membership_id, hm.person_id, p.name AS person_name,
             hm.relation_to_head, hm.is_household_head, hm.effective_from,
             hm.effective_to, hm.change_reason
      FROM household_memberships hm
      JOIN persons p ON p.id = hm.person_id
      WHERE hm.household_id = ? AND hm.is_current = 0
      ORDER BY hm.effective_to DESC, hm.effective_from DESC, p.name;
      ''',
      [householdId],
    );
    return HouseholdDetail(
      id: row['id'] as String,
      householdNo: row['household_no'] as String,
      villageId: row['village_id'] as String,
      villageName: row['village_name'] as String,
      registeredAddress: row['registered_address'] as String?,
      currentAddress: row['current_address'] as String?,
      householdStatus: row['household_status'] as String,
      objectVersion: row['object_version'] as int,
      createdAt: DateTime.parse(row['created_at'] as String),
      updatedAt: DateTime.parse(row['updated_at'] as String),
      members: [
        for (final member in memberRows) _householdMemberFromRow(member),
      ],
      membershipHistory: [
        for (final member in historyRows) _householdMemberFromRow(member),
      ],
    );
  }

  HouseholdMember _householdMemberFromRow(Row row) {
    final effectiveTo = row['effective_to'] as String?;
    return HouseholdMember(
      membershipId: row['membership_id'] as String,
      personId: row['person_id'] as String,
      personName: row['person_name'] as String,
      relationToHead: row['relation_to_head'] as String,
      isHouseholdHead: (row['is_household_head'] as int) == 1,
      effectiveFrom: DateTime.parse(row['effective_from'] as String),
      effectiveTo: effectiveTo == null ? null : DateTime.parse(effectiveTo),
      changeReason: row['change_reason'] as String,
    );
  }

  Future<String> createHousehold(
    WriteContext context,
    CreateHouseholdInput input,
  ) async {
    _validateHouseholdInput(input.householdNo, input.villageId);
    final database = context.database.raw;
    final village = _requireVillage(database, input.villageId);
    _ensureHouseholdNoAvailable(database, input.villageId, input.householdNo);

    final householdId = _idGenerator.newId();
    final batchId = _traceRecorder.newBatchId();
    final now = DateTime.now().toUtc();
    final timestamp = now.toIso8601String();

    database.execute('BEGIN IMMEDIATE;');
    try {
      database.execute(
        '''
	        INSERT INTO households (
	          id, household_no, town_id, village_id, registered_address,
	          current_address, household_status, created_at, created_by,
	          updated_at, updated_by, object_version, batch_id
	        ) VALUES (
	          ?, ?, ?, ?, NULLIF(?, ''), NULLIF(?, ''), 'active',
	          ?, ?, ?, ?, 1, ?
	        );
	        ''',
        [
          householdId,
          input.householdNo.trim(),
          village.townId,
          village.id,
          _nullableTextParam(input.registeredAddress),
          _nullableTextParam(input.currentAddress),
          timestamp,
          context.userId,
          timestamp,
          context.userId,
          batchId,
        ],
      );
      _traceRecorder.recordChange(
        context: context,
        objectType: 'household',
        objectId: householdId,
        operation: 'create',
        fieldChanges: {
          'after': {
            'household_no': input.householdNo.trim(),
            'village_id': village.id,
            'village_name': village.name,
            'registered_address': _blankToNull(input.registeredAddress),
            'current_address': _blankToNull(input.currentAddress),
            'object_version': 1,
          },
        },
        baseObjectVersion: 0,
        newObjectVersion: 1,
        batchId: batchId,
        action: 'household.create',
        now: now,
      );

      final headPersonId = _blankToNull(input.headPersonId);
      if (headPersonId != null) {
        _addMemberInsideTransaction(
          context,
          householdId: householdId,
          personId: headPersonId,
          relationToHead: '户主',
          isHouseholdHead: true,
          batchId: batchId,
          now: now,
        );
      }

      database.execute('COMMIT;');
      return householdId;
    } catch (_) {
      database.execute('ROLLBACK;');
      rethrow;
    }
  }

  Future<String> addMember(
    WriteContext context,
    AddHouseholdMemberInput input,
  ) async {
    final relation = input.relationToHead.trim();
    if (relation.isEmpty) {
      throw const HouseholdException('成员与户主关系不能为空');
    }
    if (!input.isHouseholdHead && relation == HouseholdRelationOptions.head) {
      throw const HouseholdException('添加户主时必须明确设置户主身份');
    }
    if (!HouseholdRelationOptions.values.contains(relation)) {
      throw const HouseholdException('成员与户主关系无效');
    }
    final database = context.database.raw;
    final batchId = _traceRecorder.newBatchId();
    final now = DateTime.now().toUtc();

    database.execute('BEGIN IMMEDIATE;');
    try {
      final membershipId = _addMemberInsideTransaction(
        context,
        householdId: input.householdId,
        personId: input.personId,
        relationToHead: input.relationToHead,
        isHouseholdHead: input.isHouseholdHead,
        batchId: batchId,
        now: now,
      );
      database.execute('COMMIT;');
      return membershipId;
    } catch (_) {
      database.execute('ROLLBACK;');
      rethrow;
    }
  }

  Future<void> updateMemberRelation(
    WriteContext context,
    UpdateHouseholdMemberRelationInput input,
  ) async {
    final relation = input.relationToHead.trim();
    final reason = _requiredChangeReason(input.changeReason);
    if (!HouseholdRelationOptions.selectable(
      allowHead: false,
    ).contains(relation)) {
      throw const HouseholdException('请选择有效的非户主关系');
    }

    final database = context.database.raw;
    final batchId = _traceRecorder.newBatchId();
    final now = DateTime.now().toUtc();
    final timestamp = now.toIso8601String();

    database.execute('BEGIN IMMEDIATE;');
    try {
      final household = _requireHousehold(database, input.householdId);
      final membership = _requireCurrentMembership(
        database,
        input.householdId,
        input.membershipId,
      );
      if ((membership['is_household_head'] as int) == 1) {
        throw const HouseholdException('户主关系请通过“变更户主”操作调整');
      }
      final previousRelation = membership['relation_to_head'] as String;
      if (previousRelation == relation) {
        throw const HouseholdException('新关系与当前关系相同');
      }

      final oldMembershipVersion = membership['object_version'] as int;
      database.execute(
        '''
        UPDATE household_memberships
        SET is_current = 0, effective_to = ?, change_reason = ?,
            object_version = ?, batch_id = ?
        WHERE id = ? AND is_current = 1;
        ''',
        [
          timestamp,
          reason,
          oldMembershipVersion + 1,
          batchId,
          input.membershipId,
        ],
      );

      final nextMembershipId = _insertMembershipVersion(
        context,
        householdId: input.householdId,
        personId: membership['person_id'] as String,
        relationToHead: relation,
        isHouseholdHead: false,
        changeReason: reason,
        batchId: batchId,
        now: now,
      );
      final oldHouseholdVersion = household['object_version'] as int;
      final newHouseholdVersion = oldHouseholdVersion + 1;
      database.execute(
        '''
        UPDATE households
        SET updated_at = ?, updated_by = ?, object_version = ?, batch_id = ?
        WHERE id = ?;
        ''',
        [
          timestamp,
          context.userId,
          newHouseholdVersion,
          batchId,
          input.householdId,
        ],
      );

      _traceRecorder.recordChange(
        context: context,
        objectType: 'household_membership',
        objectId: input.membershipId,
        operation: 'update',
        fieldChanges: {
          'before': {
            'is_current': true,
            'effective_to': null,
            'relation_to_head': previousRelation,
          },
          'after': {
            'is_current': false,
            'effective_to': timestamp,
            'change_reason': reason,
            'object_version': oldMembershipVersion + 1,
          },
        },
        baseObjectVersion: oldMembershipVersion,
        newObjectVersion: oldMembershipVersion + 1,
        batchId: batchId,
        action: 'household.member.relation.end',
        now: now,
      );
      _traceRecorder.recordChange(
        context: context,
        objectType: 'household_membership',
        objectId: nextMembershipId,
        operation: 'create',
        fieldChanges: {
          'after': {
            'household_id': input.householdId,
            'person_id': membership['person_id'],
            'person_name': membership['person_name'],
            'relation_to_head': relation,
            'is_household_head': false,
            'effective_from': timestamp,
            'change_reason': reason,
          },
        },
        baseObjectVersion: 0,
        newObjectVersion: 1,
        batchId: batchId,
        action: 'household.member.relation.create',
        now: now,
      );
      _recordHouseholdMembershipChange(
        context,
        household: household,
        batchId: batchId,
        now: now,
        newVersion: newHouseholdVersion,
        action: 'household.member.relation.update',
        detail: {
          'person_id': membership['person_id'],
          'before_relation': previousRelation,
          'after_relation': relation,
          'change_reason': reason,
        },
      );
      database.execute('COMMIT;');
    } catch (_) {
      database.execute('ROLLBACK;');
      rethrow;
    }
  }

  Future<void> setHouseholdHead(
    WriteContext context,
    SetHouseholdHeadInput input,
  ) async {
    final reason = _requiredChangeReason(input.changeReason);
    final database = context.database.raw;
    final batchId = _traceRecorder.newBatchId();
    final now = DateTime.now().toUtc();
    final timestamp = now.toIso8601String();

    database.execute('BEGIN IMMEDIATE;');
    try {
      final household = _requireHousehold(database, input.householdId);
      final currentMemberships = _currentMemberships(
        database,
        input.householdId,
      );
      final targetRows = currentMemberships.where(
        (row) => row['person_id'] == input.personId,
      );
      if (targetRows.isEmpty) {
        throw const HouseholdException('该人员不是当前家庭成员');
      }
      final target = targetRows.single;
      if ((target['is_household_head'] as int) == 1) {
        throw const HouseholdException('该成员已经是当前户主');
      }

      for (final membership in currentMemberships) {
        final personId = membership['person_id'] as String;
        if (personId == input.personId) continue;
        final relation = input.relationsToNewHead[personId]?.trim();
        if (relation == null ||
            !HouseholdRelationOptions.selectable(
              allowHead: false,
            ).contains(relation)) {
          throw HouseholdException('请确认 ${membership['person_name']} 与新户主的关系');
        }
      }

      final previousHeadRows = currentMemberships.where(
        (row) => (row['is_household_head'] as int) == 1,
      );
      final previousHeadPersonId = previousHeadRows.isEmpty
          ? null
          : previousHeadRows.single['person_id'] as String;

      for (final membership in currentMemberships) {
        final membershipId = membership['id'] as String;
        final oldVersion = membership['object_version'] as int;
        database.execute(
          '''
          UPDATE household_memberships
          SET is_current = 0, effective_to = ?, change_reason = ?,
              object_version = ?, batch_id = ?
          WHERE id = ? AND is_current = 1;
          ''',
          [timestamp, reason, oldVersion + 1, batchId, membershipId],
        );
        _traceRecorder.recordChange(
          context: context,
          objectType: 'household_membership',
          objectId: membershipId,
          operation: 'update',
          fieldChanges: {
            'before': {
              'is_current': true,
              'effective_to': null,
              'relation_to_head': membership['relation_to_head'],
              'is_household_head':
                  (membership['is_household_head'] as int) == 1,
            },
            'after': {
              'is_current': false,
              'effective_to': timestamp,
              'change_reason': reason,
              'object_version': oldVersion + 1,
            },
          },
          baseObjectVersion: oldVersion,
          newObjectVersion: oldVersion + 1,
          batchId: batchId,
          action: 'household.head.change.membership.end',
          now: now,
        );
      }

      for (final membership in currentMemberships) {
        final personId = membership['person_id'] as String;
        final isNewHead = personId == input.personId;
        final relation = isNewHead
            ? HouseholdRelationOptions.head
            : input.relationsToNewHead[personId]!.trim();
        final membershipId = _insertMembershipVersion(
          context,
          householdId: input.householdId,
          personId: personId,
          relationToHead: relation,
          isHouseholdHead: isNewHead,
          changeReason: reason,
          batchId: batchId,
          now: now,
        );
        _traceRecorder.recordChange(
          context: context,
          objectType: 'household_membership',
          objectId: membershipId,
          operation: 'create',
          fieldChanges: {
            'after': {
              'household_id': input.householdId,
              'person_id': personId,
              'person_name': membership['person_name'],
              'relation_to_head': relation,
              'is_household_head': isNewHead,
              'effective_from': timestamp,
              'change_reason': reason,
            },
          },
          baseObjectVersion: 0,
          newObjectVersion: 1,
          batchId: batchId,
          action: 'household.head.change.membership.create',
          now: now,
        );
      }

      final oldHouseholdVersion = household['object_version'] as int;
      final newHouseholdVersion = oldHouseholdVersion + 1;
      database.execute(
        '''
        UPDATE households
        SET updated_at = ?, updated_by = ?, object_version = ?, batch_id = ?
        WHERE id = ?;
        ''',
        [
          timestamp,
          context.userId,
          newHouseholdVersion,
          batchId,
          input.householdId,
        ],
      );
      _recordHouseholdMembershipChange(
        context,
        household: household,
        batchId: batchId,
        now: now,
        newVersion: newHouseholdVersion,
        action: 'household.set_head',
        detail: {
          'before_head_person_id': previousHeadPersonId,
          'after_head_person_id': input.personId,
          'change_reason': reason,
        },
      );
      database.execute('COMMIT;');
    } catch (_) {
      database.execute('ROLLBACK;');
      rethrow;
    }
  }

  Future<void> endMember(
    WriteContext context,
    EndHouseholdMemberInput input,
  ) async {
    final reason = _requiredChangeReason(input.changeReason);
    final database = context.database.raw;
    final batchId = _traceRecorder.newBatchId();
    final now = DateTime.now().toUtc();
    final timestamp = now.toIso8601String();

    database.execute('BEGIN IMMEDIATE;');
    try {
      final household = _requireHousehold(database, input.householdId);
      final membership = _requireCurrentMembership(
        database,
        input.householdId,
        input.membershipId,
      );
      final currentMemberCount = _currentMemberships(
        database,
        input.householdId,
      ).length;
      final isHead = (membership['is_household_head'] as int) == 1;
      final householdIsActive = household['household_status'] == 'active';
      if (isHead && (householdIsActive || currentMemberCount > 1)) {
        throw const HouseholdException('请先指定新的户主，再移出当前户主');
      }
      if (!isHead && householdIsActive && currentMemberCount == 1) {
        throw const HouseholdException('正常家庭不能移出最后一名成员');
      }

      final oldMembershipVersion = membership['object_version'] as int;
      database.execute(
        '''
        UPDATE household_memberships
        SET is_current = 0, effective_to = ?, change_reason = ?,
            object_version = ?, batch_id = ?
        WHERE id = ? AND is_current = 1;
        ''',
        [
          timestamp,
          reason,
          oldMembershipVersion + 1,
          batchId,
          input.membershipId,
        ],
      );

      final oldHouseholdVersion = household['object_version'] as int;
      final newHouseholdVersion = oldHouseholdVersion + 1;
      database.execute(
        '''
        UPDATE households
        SET updated_at = ?, updated_by = ?, object_version = ?, batch_id = ?
        WHERE id = ?;
        ''',
        [
          timestamp,
          context.userId,
          newHouseholdVersion,
          batchId,
          input.householdId,
        ],
      );
      _traceRecorder.recordChange(
        context: context,
        objectType: 'household_membership',
        objectId: input.membershipId,
        operation: 'update',
        fieldChanges: {
          'before': {
            'is_current': true,
            'effective_to': null,
            'relation_to_head': membership['relation_to_head'],
          },
          'after': {
            'is_current': false,
            'effective_to': timestamp,
            'change_reason': reason,
            'object_version': oldMembershipVersion + 1,
          },
        },
        baseObjectVersion: oldMembershipVersion,
        newObjectVersion: oldMembershipVersion + 1,
        batchId: batchId,
        action: 'household.member.end',
        now: now,
      );
      _recordHouseholdMembershipChange(
        context,
        household: household,
        batchId: batchId,
        now: now,
        newVersion: newHouseholdVersion,
        action: 'household.member.remove',
        detail: {
          'person_id': membership['person_id'],
          'person_name': membership['person_name'],
          'relation_to_head': membership['relation_to_head'],
          'change_reason': reason,
        },
      );
      database.execute('COMMIT;');
    } catch (_) {
      database.execute('ROLLBACK;');
      rethrow;
    }
  }

  String _insertMembershipVersion(
    WriteContext context, {
    required String householdId,
    required String personId,
    required String relationToHead,
    required bool isHouseholdHead,
    required String changeReason,
    required String batchId,
    required DateTime now,
  }) {
    final membershipId = _idGenerator.newId();
    final timestamp = now.toIso8601String();
    context.database.raw.execute(
      '''
      INSERT INTO household_memberships (
        id, household_id, person_id, relation_to_head, is_household_head,
        is_current, effective_from, change_reason, created_at, created_by,
        object_version, batch_id
      ) VALUES (?, ?, ?, ?, ?, 1, ?, ?, ?, ?, 1, ?);
      ''',
      [
        membershipId,
        householdId,
        personId,
        relationToHead,
        isHouseholdHead ? 1 : 0,
        timestamp,
        changeReason,
        timestamp,
        context.userId,
        batchId,
      ],
    );
    return membershipId;
  }

  void _recordHouseholdMembershipChange(
    WriteContext context, {
    required Row household,
    required String batchId,
    required DateTime now,
    required int newVersion,
    required String action,
    required Map<String, Object?> detail,
  }) {
    final oldVersion = household['object_version'] as int;
    _traceRecorder.recordChange(
      context: context,
      objectType: 'household',
      objectId: household['id'] as String,
      operation: 'update',
      fieldChanges: {
        'before': {'object_version': oldVersion},
        'after': {'object_version': newVersion, ...detail},
      },
      baseObjectVersion: oldVersion,
      newObjectVersion: newVersion,
      batchId: batchId,
      action: action,
      now: now,
    );
  }

  String _addMemberInsideTransaction(
    WriteContext context, {
    required String householdId,
    required String personId,
    required String relationToHead,
    required bool isHouseholdHead,
    required String batchId,
    required DateTime now,
  }) {
    final database = context.database.raw;
    final household = _requireHousehold(database, householdId);
    final person = _requirePerson(database, personId);
    if (person['current_village_id'] != household['village_id']) {
      throw const HouseholdException('家庭成员必须与家庭属于同一个村');
    }
    _ensurePersonHasNoCurrentHousehold(database, personId);
    if (isHouseholdHead) {
      _ensureHouseholdHasNoCurrentHead(database, householdId);
    }

    final membershipId = _idGenerator.newId();
    final timestamp = now.toIso8601String();
    database.execute(
      '''
      INSERT INTO household_memberships (
        id, household_id, person_id, relation_to_head, is_household_head,
        is_current, effective_from, change_reason, created_at, created_by,
        object_version, batch_id
      ) VALUES (?, ?, ?, ?, ?, 1, ?, 'manual', ?, ?, 1, ?);
      ''',
      [
        membershipId,
        householdId,
        personId,
        isHouseholdHead ? '户主' : relationToHead.trim(),
        isHouseholdHead ? 1 : 0,
        timestamp,
        timestamp,
        context.userId,
        batchId,
      ],
    );

    final oldVersion = household['object_version'] as int;
    final newVersion = oldVersion + 1;
    database.execute(
      '''
      UPDATE households
      SET updated_at = ?, updated_by = ?, object_version = ?, batch_id = ?
      WHERE id = ?;
      ''',
      [timestamp, context.userId, newVersion, batchId, householdId],
    );

    _traceRecorder.recordChange(
      context: context,
      objectType: 'household_membership',
      objectId: membershipId,
      operation: 'create',
      fieldChanges: {
        'after': {
          'household_id': householdId,
          'household_no': household['household_no'],
          'person_id': personId,
          'person_name': person['name'],
          'relation_to_head': isHouseholdHead ? '户主' : relationToHead.trim(),
          'is_household_head': isHouseholdHead,
        },
      },
      baseObjectVersion: 0,
      newObjectVersion: 1,
      batchId: batchId,
      action: 'household.member.add',
      now: now,
    );

    return membershipId;
  }

  void _validateHouseholdInput(String householdNo, String villageId) {
    if (householdNo.trim().isEmpty) {
      throw const HouseholdException('户号不能为空');
    }
    if (villageId.trim().isEmpty) {
      throw const HouseholdException('请选择所属村');
    }
  }

  _VillageRef _requireVillage(Database database, String villageId) {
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
      throw const HouseholdException('所属村不存在或已停用');
    }
    final row = rows.first;
    return _VillageRef(
      id: row['id'] as String,
      townId: row['town_id'] as String,
      name: row['name'] as String,
    );
  }

  Row _requireHousehold(Database database, String householdId) {
    final rows = database.select(
      '''
      SELECT *
      FROM households
      WHERE id = ? AND household_status <> 'deleted'
      LIMIT 1;
      ''',
      [householdId],
    );
    if (rows.isEmpty) {
      throw const HouseholdException('家庭不存在或已删除');
    }
    return rows.first;
  }

  Row _requirePerson(Database database, String personId) {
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
      throw const HouseholdException('人员不存在或已删除');
    }
    return rows.first;
  }

  Row _requireCurrentMembership(
    Database database,
    String householdId,
    String membershipId,
  ) {
    final rows = database.select(
      '''
      SELECT hm.*, p.name AS person_name
      FROM household_memberships hm
      JOIN persons p ON p.id = hm.person_id
      WHERE hm.household_id = ? AND hm.id = ? AND hm.is_current = 1
      LIMIT 1;
      ''',
      [householdId, membershipId],
    );
    if (rows.isEmpty) {
      throw const HouseholdException('成员关系已变更，请刷新后重试');
    }
    return rows.single;
  }

  List<Row> _currentMemberships(Database database, String householdId) {
    return database.select(
      '''
      SELECT hm.*, p.name AS person_name
      FROM household_memberships hm
      JOIN persons p ON p.id = hm.person_id
      WHERE hm.household_id = ? AND hm.is_current = 1
      ORDER BY hm.is_household_head DESC, p.name;
      ''',
      [householdId],
    );
  }

  void _ensureHouseholdNoAvailable(
    Database database,
    String villageId,
    String householdNo,
  ) {
    final rows = database.select(
      '''
      SELECT id
      FROM households
      WHERE village_id = ? AND household_no = ? AND deleted_at IS NULL
      LIMIT 1;
      ''',
      [villageId, householdNo.trim()],
    );
    if (rows.isNotEmpty) {
      throw const HouseholdException('该村已存在相同户号');
    }
  }

  void _ensurePersonHasNoCurrentHousehold(Database database, String personId) {
    final rows = database.select(
      '''
      SELECT household_id
      FROM household_memberships
      WHERE person_id = ? AND is_current = 1
      LIMIT 1;
      ''',
      [personId],
    );
    if (rows.isNotEmpty) {
      throw const HouseholdException('该人员已经属于一个当前家庭');
    }
  }

  void _ensureHouseholdHasNoCurrentHead(Database database, String householdId) {
    final rows = database.select(
      '''
      SELECT id
      FROM household_memberships
      WHERE household_id = ? AND is_current = 1 AND is_household_head = 1
      LIMIT 1;
      ''',
      [householdId],
    );
    if (rows.isNotEmpty) {
      throw const HouseholdException('该家庭已经存在当前户主');
    }
  }

  String? _blankToNull(String? value) {
    final trimmed = value?.trim();
    if (trimmed == null || trimmed.isEmpty) return null;
    return trimmed;
  }

  String _requiredChangeReason(String value) {
    final trimmed = value.trim();
    if (trimmed.isEmpty) {
      throw const HouseholdException('请填写变更原因');
    }
    if (trimmed.length > 120) {
      throw const HouseholdException('变更原因不能超过 120 个字');
    }
    return trimmed;
  }

  String _escapeLike(String value) {
    return value
        .replaceAll('^', '^^')
        .replaceAll('%', '^%')
        .replaceAll('_', '^_');
  }

  String _idCardHmac(WriteContext context, String normalizedIdCard) {
    return Hmac(
      sha256,
      context.hmacKey,
    ).convert(utf8.encode('id-card:$normalizedIdCard')).toString();
  }

  String? _birthYear(String? birthDate, String? idCardNo) {
    final normalizedBirthDate = _blankToNull(birthDate);
    if (normalizedBirthDate != null &&
        RegExp(r'^\d{4}').hasMatch(normalizedBirthDate)) {
      return normalizedBirthDate.substring(0, 4);
    }
    final normalizedIdCard = idCardNo
        ?.replaceAll(RegExp(r'[\s-]'), '')
        .toUpperCase();
    if (normalizedIdCard != null && normalizedIdCard.length == 18) {
      return normalizedIdCard.substring(6, 10);
    }
    return null;
  }

  String? _maskedIdCard(String? value) {
    final normalized = value?.replaceAll(RegExp(r'[\s-]'), '').toUpperCase();
    if (normalized == null || normalized.isEmpty) return null;
    if (normalized.length <= 4) {
      return List.filled(normalized.length, '*').join();
    }
    return '尾号 ${normalized.substring(normalized.length - 4)}';
  }

  String? _maskedPhone(String? value) {
    final normalized = value?.trim();
    if (normalized == null || normalized.isEmpty) return null;
    if (normalized.length <= 4) {
      return List.filled(normalized.length, '*').join();
    }
    return '尾号 ${normalized.substring(normalized.length - 4)}';
  }

  String _nullableTextParam(String? value) => _blankToNull(value) ?? '';
}

class HouseholdException implements Exception {
  const HouseholdException(this.message);

  final String message;

  @override
  String toString() => message;
}

class _VillageRef {
  const _VillageRef({
    required this.id,
    required this.townId,
    required this.name,
  });

  final String id;
  final String townId;
  final String name;
}
