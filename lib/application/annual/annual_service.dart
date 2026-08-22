import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sqlite3/sqlite3.dart';

import '../../app/session/package_session.dart';
import '../../core/ids/id_generator.dart';
import '../common/trace_recorder.dart';
import '../common/write_context.dart';
import 'annual_models.dart';

final annualServiceProvider = Provider<AnnualService>((ref) => AnnualService());

final annualRecordsProvider = FutureProvider.autoDispose
    .family<List<AnnualPersonRecord>, AnnualRecordFilter>((ref, filter) async {
      final context = ref.watch(currentWriteContextProvider);
      if (context == null) return const <AnnualPersonRecord>[];
      return ref
          .watch(annualServiceProvider)
          .listAnnualRecords(context, filter);
    });

final personAnnualRecordsProvider = FutureProvider.autoDispose
    .family<List<PersonAnnualRecordSet>, String>((ref, personId) async {
      final context = ref.watch(currentWriteContextProvider);
      if (context == null) return const <PersonAnnualRecordSet>[];
      return ref
          .watch(annualServiceProvider)
          .listPersonAnnualRecords(context, personId, limitYears: 3);
    });

class AnnualService {
  AnnualService({
    IdGenerator idGenerator = const IdGenerator(),
    TraceRecorder traceRecorder = const TraceRecorder(),
  }) : _idGenerator = idGenerator,
       _traceRecorder = traceRecorder;

  final IdGenerator _idGenerator;
  final TraceRecorder _traceRecorder;

  Future<List<AnnualPersonRecord>> listAnnualRecords(
    WriteContext context,
    AnnualRecordFilter filter,
  ) async {
    _validateYear(filter.year);
    _validateSecurityType(filter.securityType);
    _validateFilterStatus(filter.medicalStatus, allowMedical: true);
    _validateFilterStatus(filter.socialStatus, allowMedical: false);

    final args = <Object?>[filter.year, filter.year, filter.securityType];
    final where = <String>['p.status <> ?'];
    args.add('deleted');

    final villageId = _blankToNull(filter.villageId);
    if (villageId != null) {
      where.add('p.current_village_id = ?');
      args.add(villageId);
    }

    final keyword = _blankToNull(filter.keyword);
    if (keyword != null) {
      where.add('(p.name LIKE ? OR p.id_card_no LIKE ?)');
      args.add('%$keyword%');
      args.add('%$keyword%');
    }

    _appendRecordStatusFilter(
      where: where,
      args: args,
      tableAlias: 'mr',
      status: filter.medicalStatus,
    );
    _appendRecordStatusFilter(
      where: where,
      args: args,
      tableAlias: 'sr',
      status: filter.socialStatus,
    );

    final rows = context.database.raw.select('''
      SELECT p.id AS person_id, p.name AS person_name, p.gender,
             p.id_card_no, p.population_status,
             v.id AS village_id, v.name AS village_name,
             mr.id AS medical_id, mr.status AS medical_status,
             mr.paid_at AS medical_paid_at, mr.amount AS medical_amount,
             mr.payment_place AS medical_payment_place,
             mr.exempt_reason AS medical_exempt_reason,
             mr.proof_attachment_id AS medical_proof_attachment_id,
             mr.created_at AS medical_created_at,
             mr.updated_at AS medical_updated_at,
             mr.object_version AS medical_object_version,
             sr.id AS social_id, sr.security_type AS social_security_type,
             sr.status AS social_status,
             sr.payment_place AS social_payment_place,
             sr.payment_source AS social_payment_source,
             sr.remark AS social_remark,
             sr.created_at AS social_created_at,
             sr.updated_at AS social_updated_at,
             sr.object_version AS social_object_version
      FROM persons p
      JOIN villages v ON v.id = p.current_village_id
      LEFT JOIN medical_records mr
        ON mr.person_id = p.id AND mr.year = ?
      LEFT JOIN social_security_records sr
        ON sr.person_id = p.id AND sr.year = ? AND sr.security_type = ?
      WHERE ${where.join(' AND ')}
      ORDER BY v.name, p.name, p.id;
      ''', args);

    return [
      for (final row in rows)
        AnnualPersonRecord(
          personId: row['person_id'] as String,
          personName: row['person_name'] as String,
          gender: row['gender'] as String,
          populationStatus: row['population_status'] as String,
          villageId: row['village_id'] as String,
          villageName: row['village_name'] as String,
          year: filter.year,
          securityType: filter.securityType,
          idCardNo: row['id_card_no'] as String?,
          medicalRecord: _medicalRecordFromJoinedRow(
            row,
            personId: row['person_id'] as String,
            year: filter.year,
          ),
          socialSecurityRecord: _socialRecordFromJoinedRow(
            row,
            personId: row['person_id'] as String,
            year: filter.year,
            fallbackSecurityType: filter.securityType,
          ),
        ),
    ];
  }

  Future<List<PersonAnnualRecordSet>> listPersonAnnualRecords(
    WriteContext context,
    String personId, {
    int? limitYears,
  }) async {
    _requirePerson(context.database.raw, personId);

    final medicalRows = context.database.raw.select(
      '''
      SELECT *
      FROM medical_records
      WHERE person_id = ?
      ORDER BY year DESC;
      ''',
      [personId],
    );
    final socialRows = context.database.raw.select(
      '''
      SELECT *
      FROM social_security_records
      WHERE person_id = ?
      ORDER BY year DESC, security_type;
      ''',
      [personId],
    );

    final medicalByYear = <int, MedicalRecord>{
      for (final row in medicalRows)
        row['year'] as int: _medicalRecordFromRow(row),
    };
    final socialByYear = <int, List<SocialSecurityRecord>>{};
    for (final row in socialRows) {
      final year = row['year'] as int;
      socialByYear.putIfAbsent(year, () => []).add(_socialRecordFromRow(row));
    }

    final years = <int>{...medicalByYear.keys, ...socialByYear.keys}.toList()
      ..sort((a, b) => b.compareTo(a));
    final selectedYears = limitYears == null ? years : years.take(limitYears);

    return [
      for (final year in selectedYears)
        PersonAnnualRecordSet(
          year: year,
          medicalRecord: medicalByYear[year],
          socialSecurityRecords: List.unmodifiable(socialByYear[year] ?? []),
        ),
    ];
  }

  Future<AnnualPersonRecord> getPersonAnnualRecord(
    WriteContext context, {
    required String personId,
    required int year,
    String securityType = AnnualRecordOptions.defaultSecurityType,
  }) async {
    _validateYear(year);
    _validateSecurityType(securityType);

    final rows = context.database.raw.select(
      '''
      SELECT p.id AS person_id, p.name AS person_name, p.gender,
             p.id_card_no, p.population_status,
             v.id AS village_id, v.name AS village_name,
             mr.id AS medical_id, mr.status AS medical_status,
             mr.paid_at AS medical_paid_at, mr.amount AS medical_amount,
             mr.payment_place AS medical_payment_place,
             mr.exempt_reason AS medical_exempt_reason,
             mr.proof_attachment_id AS medical_proof_attachment_id,
             mr.created_at AS medical_created_at,
             mr.updated_at AS medical_updated_at,
             mr.object_version AS medical_object_version,
             sr.id AS social_id, sr.security_type AS social_security_type,
             sr.status AS social_status,
             sr.payment_place AS social_payment_place,
             sr.payment_source AS social_payment_source,
             sr.remark AS social_remark,
             sr.created_at AS social_created_at,
             sr.updated_at AS social_updated_at,
             sr.object_version AS social_object_version
      FROM persons p
      JOIN villages v ON v.id = p.current_village_id
      LEFT JOIN medical_records mr
        ON mr.person_id = p.id AND mr.year = ?
      LEFT JOIN social_security_records sr
        ON sr.person_id = p.id AND sr.year = ? AND sr.security_type = ?
      WHERE p.id = ? AND p.status <> 'deleted'
      LIMIT 1;
      ''',
      [year, year, securityType, personId],
    );
    if (rows.isEmpty) {
      throw const AnnualException('人员不存在或已删除');
    }

    final row = rows.first;
    return AnnualPersonRecord(
      personId: row['person_id'] as String,
      personName: row['person_name'] as String,
      gender: row['gender'] as String,
      populationStatus: row['population_status'] as String,
      villageId: row['village_id'] as String,
      villageName: row['village_name'] as String,
      year: year,
      securityType: securityType,
      idCardNo: row['id_card_no'] as String?,
      medicalRecord: _medicalRecordFromJoinedRow(
        row,
        personId: row['person_id'] as String,
        year: year,
      ),
      socialSecurityRecord: _socialRecordFromJoinedRow(
        row,
        personId: row['person_id'] as String,
        year: year,
        fallbackSecurityType: securityType,
      ),
    );
  }

  Future<String> upsertMedicalRecord(
    WriteContext context,
    UpsertMedicalRecordInput input,
  ) async {
    _validateMedicalInput(input);
    final database = context.database.raw;
    _requirePerson(database, input.personId);

    final existing = _findMedicalRecord(database, input.personId, input.year);
    final now = DateTime.now().toUtc();
    final timestamp = now.toIso8601String();
    final batchId = _traceRecorder.newBatchId();

    database.execute('BEGIN IMMEDIATE;');
    try {
      final recordId = existing == null
          ? _idGenerator.newId()
          : existing['id'] as String;
      final oldVersion = existing == null
          ? 0
          : existing['object_version'] as int;
      final newVersion = oldVersion + 1;

      if (existing == null) {
        database.execute(
          '''
	          INSERT INTO medical_records (
	            id, person_id, year, status, paid_at, amount, payment_place,
	            exempt_reason, proof_attachment_id, created_at, created_by,
	            updated_at, updated_by, object_version, batch_id
	          ) VALUES (
	            ?, ?, ?, ?, NULLIF(?, ''), CAST(NULLIF(?, '') AS INTEGER),
	            NULLIF(?, ''), NULLIF(?, ''), NULLIF(?, ''),
	            ?, ?, ?, ?, 1, ?
	          );
	          ''',
          [
            recordId,
            input.personId,
            input.year,
            input.status,
            _nullableTextParam(input.paidAt),
            _nullableIntParam(input.amountCents),
            _nullableTextParam(input.paymentPlace),
            _nullableTextParam(input.exemptReason),
            _nullableTextParam(input.proofAttachmentId),
            timestamp,
            context.userId,
            timestamp,
            context.userId,
            batchId,
          ],
        );
      } else {
        database.execute(
          '''
	          UPDATE medical_records
	          SET status = ?, paid_at = NULLIF(?, ''),
	              amount = CAST(NULLIF(?, '') AS INTEGER),
	              payment_place = NULLIF(?, ''),
	              exempt_reason = NULLIF(?, ''),
	              proof_attachment_id = NULLIF(?, ''), updated_at = ?,
	              updated_by = ?, object_version = ?, batch_id = ?
	          WHERE id = ?;
	          ''',
          [
            input.status,
            _nullableTextParam(input.paidAt),
            _nullableIntParam(input.amountCents),
            _nullableTextParam(input.paymentPlace),
            _nullableTextParam(input.exemptReason),
            _nullableTextParam(input.proofAttachmentId),
            timestamp,
            context.userId,
            newVersion,
            batchId,
            recordId,
          ],
        );
      }

      _traceRecorder.recordChange(
        context: context,
        objectType: 'medical_record',
        objectId: recordId,
        operation: existing == null ? 'create' : 'update',
        fieldChanges: {
          if (existing != null) 'before': _rowChangeJson(existing),
          'after': _medicalChangeJson(input, objectVersion: newVersion),
        },
        baseObjectVersion: oldVersion,
        newObjectVersion: newVersion,
        batchId: batchId,
        action: existing == null
            ? 'medical_record.create'
            : 'medical_record.update',
        now: now,
      );
      database.execute('COMMIT;');
      return recordId;
    } catch (_) {
      database.execute('ROLLBACK;');
      rethrow;
    }
  }

  Future<String> upsertSocialSecurityRecord(
    WriteContext context,
    UpsertSocialSecurityRecordInput input,
  ) async {
    _validateSocialInput(input);
    final database = context.database.raw;
    _requirePerson(database, input.personId);

    final existing = _findSocialSecurityRecord(
      database,
      input.personId,
      input.year,
      input.securityType,
    );
    final now = DateTime.now().toUtc();
    final timestamp = now.toIso8601String();
    final batchId = _traceRecorder.newBatchId();

    database.execute('BEGIN IMMEDIATE;');
    try {
      final recordId = existing == null
          ? _idGenerator.newId()
          : existing['id'] as String;
      final oldVersion = existing == null
          ? 0
          : existing['object_version'] as int;
      final newVersion = oldVersion + 1;

      if (existing == null) {
        database.execute(
          '''
	          INSERT INTO social_security_records (
	            id, person_id, year, security_type, status, payment_place,
	            payment_source, remark, created_at, created_by, updated_at,
	            updated_by, object_version, batch_id
	          ) VALUES (
	            ?, ?, ?, ?, ?, NULLIF(?, ''), NULLIF(?, ''), NULLIF(?, ''),
	            ?, ?, ?, ?, 1, ?
	          );
	          ''',
          [
            recordId,
            input.personId,
            input.year,
            input.securityType,
            input.status,
            _nullableTextParam(input.paymentPlace),
            _nullableTextParam(input.paymentSource),
            _nullableTextParam(input.remark),
            timestamp,
            context.userId,
            timestamp,
            context.userId,
            batchId,
          ],
        );
      } else {
        database.execute(
          '''
	          UPDATE social_security_records
	          SET status = ?, payment_place = NULLIF(?, ''),
	              payment_source = NULLIF(?, ''), remark = NULLIF(?, ''),
	              updated_at = ?, updated_by = ?, object_version = ?, batch_id = ?
	          WHERE id = ?;
	          ''',
          [
            input.status,
            _nullableTextParam(input.paymentPlace),
            _nullableTextParam(input.paymentSource),
            _nullableTextParam(input.remark),
            timestamp,
            context.userId,
            newVersion,
            batchId,
            recordId,
          ],
        );
      }

      _traceRecorder.recordChange(
        context: context,
        objectType: 'social_security_record',
        objectId: recordId,
        operation: existing == null ? 'create' : 'update',
        fieldChanges: {
          if (existing != null) 'before': _rowChangeJson(existing),
          'after': _socialChangeJson(input, objectVersion: newVersion),
        },
        baseObjectVersion: oldVersion,
        newObjectVersion: newVersion,
        batchId: batchId,
        action: existing == null
            ? 'social_security_record.create'
            : 'social_security_record.update',
        now: now,
      );
      database.execute('COMMIT;');
      return recordId;
    } catch (_) {
      database.execute('ROLLBACK;');
      rethrow;
    }
  }

  Future<void> deleteMedicalRecord(
    WriteContext context, {
    required String personId,
    required int year,
  }) async {
    _validateYear(year);
    final database = context.database.raw;
    final before = _requireMedicalRecord(database, personId, year);
    final oldVersion = before['object_version'] as int;
    final now = DateTime.now().toUtc();
    final batchId = _traceRecorder.newBatchId();

    database.execute('BEGIN IMMEDIATE;');
    try {
      database.execute('DELETE FROM medical_records WHERE id = ?;', [
        before['id'] as String,
      ]);
      _traceRecorder.recordChange(
        context: context,
        objectType: 'medical_record',
        objectId: before['id'] as String,
        operation: 'delete',
        fieldChanges: {
          'before': _rowChangeJson(before),
          'after': {'deleted': true},
        },
        baseObjectVersion: oldVersion,
        newObjectVersion: oldVersion + 1,
        batchId: batchId,
        action: 'medical_record.delete',
        now: now,
      );
      database.execute('COMMIT;');
    } catch (_) {
      database.execute('ROLLBACK;');
      rethrow;
    }
  }

  Future<void> deleteSocialSecurityRecord(
    WriteContext context, {
    required String personId,
    required int year,
    required String securityType,
  }) async {
    _validateYear(year);
    _validateSecurityType(securityType);
    final database = context.database.raw;
    final before = _requireSocialSecurityRecord(
      database,
      personId,
      year,
      securityType,
    );
    final oldVersion = before['object_version'] as int;
    final now = DateTime.now().toUtc();
    final batchId = _traceRecorder.newBatchId();

    database.execute('BEGIN IMMEDIATE;');
    try {
      database.execute('DELETE FROM social_security_records WHERE id = ?;', [
        before['id'] as String,
      ]);
      _traceRecorder.recordChange(
        context: context,
        objectType: 'social_security_record',
        objectId: before['id'] as String,
        operation: 'delete',
        fieldChanges: {
          'before': _rowChangeJson(before),
          'after': {'deleted': true},
        },
        baseObjectVersion: oldVersion,
        newObjectVersion: oldVersion + 1,
        batchId: batchId,
        action: 'social_security_record.delete',
        now: now,
      );
      database.execute('COMMIT;');
    } catch (_) {
      database.execute('ROLLBACK;');
      rethrow;
    }
  }

  void _appendRecordStatusFilter({
    required List<String> where,
    required List<Object?> args,
    required String tableAlias,
    required String? status,
  }) {
    final normalized = _blankToNull(status);
    if (normalized == null) return;
    if (normalized == 'not_recorded') {
      where.add('$tableAlias.id IS NULL');
      return;
    }
    where.add('$tableAlias.status = ?');
    args.add(normalized);
  }

  Row? _findMedicalRecord(Database database, String personId, int year) {
    final rows = database.select(
      '''
      SELECT *
      FROM medical_records
      WHERE person_id = ? AND year = ?
      LIMIT 1;
      ''',
      [personId, year],
    );
    return rows.isEmpty ? null : rows.first;
  }

  Row? _findSocialSecurityRecord(
    Database database,
    String personId,
    int year,
    String securityType,
  ) {
    final rows = database.select(
      '''
      SELECT *
      FROM social_security_records
      WHERE person_id = ? AND year = ? AND security_type = ?
      LIMIT 1;
      ''',
      [personId, year, securityType],
    );
    return rows.isEmpty ? null : rows.first;
  }

  Row _requireMedicalRecord(Database database, String personId, int year) {
    final row = _findMedicalRecord(database, personId, year);
    if (row == null) {
      throw const AnnualException('医保记录不存在');
    }
    return row;
  }

  Row _requireSocialSecurityRecord(
    Database database,
    String personId,
    int year,
    String securityType,
  ) {
    final row = _findSocialSecurityRecord(
      database,
      personId,
      year,
      securityType,
    );
    if (row == null) {
      throw const AnnualException('社保记录不存在');
    }
    return row;
  }

  Row _requirePerson(Database database, String personId) {
    final rows = database.select(
      '''
      SELECT id, name
      FROM persons
      WHERE id = ? AND status <> 'deleted'
      LIMIT 1;
      ''',
      [personId],
    );
    if (rows.isEmpty) {
      throw const AnnualException('人员不存在或已删除');
    }
    return rows.first;
  }

  void _validateMedicalInput(UpsertMedicalRecordInput input) {
    _validateYear(input.year);
    _validateStatus(input.status, AnnualRecordOptions.medicalStatuses, '医保状态');
    _validateDate(input.paidAt, '缴费日期');
    final amount = input.amountCents;
    if (amount != null && amount < 0) {
      throw const AnnualException('缴费金额不能为负数');
    }
  }

  void _validateSocialInput(UpsertSocialSecurityRecordInput input) {
    _validateYear(input.year);
    _validateSecurityType(input.securityType);
    _validateStatus(input.status, AnnualRecordOptions.socialStatuses, '社保状态');
  }

  void _validateYear(int year) {
    if (year < 1900 || year > 2100) {
      throw const AnnualException('年度必须在 1900 到 2100 之间');
    }
  }

  void _validateSecurityType(String securityType) {
    if (_blankToNull(securityType) == null) {
      throw const AnnualException('社保险种不能为空');
    }
  }

  void _validateFilterStatus(String? status, {required bool allowMedical}) {
    final normalized = _blankToNull(status);
    if (normalized == null || normalized == 'not_recorded') return;
    _validateStatus(
      normalized,
      allowMedical
          ? AnnualRecordOptions.medicalStatuses
          : AnnualRecordOptions.socialStatuses,
      allowMedical ? '医保状态' : '社保状态',
    );
  }

  void _validateStatus(String status, List<String> allowed, String fieldName) {
    if (!allowed.contains(status)) {
      throw AnnualException('$fieldName不合法');
    }
  }

  void _validateDate(String? value, String fieldName) {
    final normalized = _blankToNull(value);
    if (normalized == null) return;
    final match = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(normalized);
    if (match == null) {
      throw AnnualException('$fieldName必须为 YYYY-MM-DD');
    }
    final year = int.parse(match.group(1)!);
    final month = int.parse(match.group(2)!);
    final day = int.parse(match.group(3)!);
    final parsed = DateTime.tryParse(normalized);
    if (parsed == null ||
        parsed.year != year ||
        parsed.month != month ||
        parsed.day != day) {
      throw AnnualException('$fieldName不合法');
    }
  }

  MedicalRecord? _medicalRecordFromJoinedRow(
    Row row, {
    required String personId,
    required int year,
  }) {
    final id = row['medical_id'] as String?;
    if (id == null) return null;
    return MedicalRecord(
      id: id,
      personId: personId,
      year: year,
      status: row['medical_status'] as String,
      paidAt: row['medical_paid_at'] as String?,
      amountCents: row['medical_amount'] as int?,
      paymentPlace: row['medical_payment_place'] as String?,
      exemptReason: row['medical_exempt_reason'] as String?,
      proofAttachmentId: row['medical_proof_attachment_id'] as String?,
      createdAt: DateTime.parse(row['medical_created_at'] as String),
      updatedAt: DateTime.parse(row['medical_updated_at'] as String),
      objectVersion: row['medical_object_version'] as int,
    );
  }

  SocialSecurityRecord? _socialRecordFromJoinedRow(
    Row row, {
    required String personId,
    required int year,
    required String fallbackSecurityType,
  }) {
    final id = row['social_id'] as String?;
    if (id == null) return null;
    return SocialSecurityRecord(
      id: id,
      personId: personId,
      year: year,
      securityType:
          row['social_security_type'] as String? ?? fallbackSecurityType,
      status: row['social_status'] as String,
      paymentPlace: row['social_payment_place'] as String?,
      paymentSource: row['social_payment_source'] as String?,
      remark: row['social_remark'] as String?,
      createdAt: DateTime.parse(row['social_created_at'] as String),
      updatedAt: DateTime.parse(row['social_updated_at'] as String),
      objectVersion: row['social_object_version'] as int,
    );
  }

  MedicalRecord _medicalRecordFromRow(Row row) {
    return MedicalRecord(
      id: row['id'] as String,
      personId: row['person_id'] as String,
      year: row['year'] as int,
      status: row['status'] as String,
      paidAt: row['paid_at'] as String?,
      amountCents: row['amount'] as int?,
      paymentPlace: row['payment_place'] as String?,
      exemptReason: row['exempt_reason'] as String?,
      proofAttachmentId: row['proof_attachment_id'] as String?,
      createdAt: DateTime.parse(row['created_at'] as String),
      updatedAt: DateTime.parse(row['updated_at'] as String),
      objectVersion: row['object_version'] as int,
    );
  }

  SocialSecurityRecord _socialRecordFromRow(Row row) {
    return SocialSecurityRecord(
      id: row['id'] as String,
      personId: row['person_id'] as String,
      year: row['year'] as int,
      securityType: row['security_type'] as String,
      status: row['status'] as String,
      paymentPlace: row['payment_place'] as String?,
      paymentSource: row['payment_source'] as String?,
      remark: row['remark'] as String?,
      createdAt: DateTime.parse(row['created_at'] as String),
      updatedAt: DateTime.parse(row['updated_at'] as String),
      objectVersion: row['object_version'] as int,
    );
  }

  Map<String, Object?> _medicalChangeJson(
    UpsertMedicalRecordInput input, {
    required int objectVersion,
  }) {
    return {
      'person_id': input.personId,
      'year': input.year,
      'status': input.status,
      'paid_at': _blankToNull(input.paidAt),
      'amount': input.amountCents,
      'payment_place': _blankToNull(input.paymentPlace),
      'exempt_reason': _blankToNull(input.exemptReason),
      'proof_attachment_id': _blankToNull(input.proofAttachmentId),
      'object_version': objectVersion,
    };
  }

  Map<String, Object?> _socialChangeJson(
    UpsertSocialSecurityRecordInput input, {
    required int objectVersion,
  }) {
    return {
      'person_id': input.personId,
      'year': input.year,
      'security_type': input.securityType,
      'status': input.status,
      'payment_place': _blankToNull(input.paymentPlace),
      'payment_source': _blankToNull(input.paymentSource),
      'remark': _blankToNull(input.remark),
      'object_version': objectVersion,
    };
  }

  Map<String, Object?> _rowChangeJson(Row row) {
    return {for (final entry in row.entries) entry.key: entry.value};
  }

  String? _blankToNull(String? value) {
    final trimmed = value?.trim();
    if (trimmed == null || trimmed.isEmpty) return null;
    return trimmed;
  }

  String _nullableTextParam(String? value) => _blankToNull(value) ?? '';

  String _nullableIntParam(int? value) => value?.toString() ?? '';
}

class AnnualException implements Exception {
  const AnnualException(this.message);

  final String message;

  @override
  String toString() => message;
}
