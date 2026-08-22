import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart';

import '../../app/session/package_session.dart';
import '../../core/ids/id_generator.dart';
import '../annual/annual_models.dart';
import '../common/trace_recorder.dart';
import '../common/write_context.dart';
import '../data_backup/data_backup_service.dart';
import '../people/person_age.dart';
import '../people/person_options.dart';
import '../query/query_models.dart';
import '../query/query_service.dart';
import 'batch_models.dart';
import 'batch_person_fields.dart';

const _medicalAnnualFieldLabels = <String, String>{
  'status': '医保状态',
  'paid_at': '缴费日期',
  'amount': '缴费金额',
  'payment_place': '缴费地',
  'exempt_reason': '免缴原因',
  'proof_attachment_id': '凭证附件',
};

const _socialAnnualFieldLabels = <String, String>{
  'status': '社保状态',
  'payment_place': '缴费地',
  'payment_source': '缴费来源',
  'remark': '备注',
};

const _medicalAnnualMutableFieldKeys = <String>{
  'status',
  'paid_at',
  'amount',
  'payment_place',
  'exempt_reason',
};

const _socialAnnualMutableFieldKeys = <String>{
  'status',
  'payment_place',
  'payment_source',
  'remark',
};

const _personSummarySourceFields = <String>{
  'current_village_id',
  'population_status',
  'residence_status',
  'employment_status',
  'education_level',
  'marital_status',
  'work_ability_status',
};

const _personRelationshipSourceFields = <String>{
  'id_card_no',
  'birth_date',
  'population_status',
  'death_date',
};

const _personBooleanStorageFields = <String>{
  'is_return_entrepreneur',
  'is_new_professional_farmer',
  'receives_dibao',
  'receives_extreme_poverty_support',
  'is_left_behind_child',
  'is_veteran',
};

const _personDerivedStorageFields = <String>{
  'current_town_id',
  'id_card_hmac',
  'receives_dibao',
  'receives_extreme_poverty_support',
  'is_left_behind_child',
  'is_veteran',
  'current_summary',
};

final batchServiceProvider = Provider.autoDispose<BatchService>(
  (ref) => BatchService(),
);

final batchPreviewProvider = FutureProvider.autoDispose
    .family<BatchPreview, AdvancedQueryCriteria>((ref, criteria) async {
      final context = ref.watch(currentWriteContextProvider);
      if (context == null) {
        return BatchPreview.fromQueryResult(
          AdvancedQueryResult(
            criteria: criteria,
            rows: const [],
            summary: const AdvancedQuerySummary(
              totalCount: 0,
              medicalExistingCount: 0,
              socialExistingCount: 0,
              issueCount: 0,
              targetFingerprint: '',
            ),
          ),
        );
      }
      return ref.watch(batchServiceProvider).preview(context, criteria);
    });

class BatchService {
  BatchService({
    AdvancedQueryService queryService = const AdvancedQueryService(),
    IdGenerator idGenerator = const IdGenerator(),
    TraceRecorder traceRecorder = const TraceRecorder(),
    DataBackupService? dataBackupService,
  }) : _queryService = queryService,
       _idGenerator = idGenerator,
       _traceRecorder = traceRecorder,
       _dataBackupService = dataBackupService ?? DataBackupService();

  final AdvancedQueryService _queryService;
  final IdGenerator _idGenerator;
  final TraceRecorder _traceRecorder;
  final DataBackupService _dataBackupService;
  _BatchPreviewCacheEntry<_PreparedPersonChanges>? _personPreviewCache;
  _BatchPreviewCacheEntry<_PreparedAnnualChanges>? _medicalPreviewCache;
  _BatchPreviewCacheEntry<_PreparedAnnualChanges>? _socialPreviewCache;

  void clearPreviewCache() {
    _personPreviewCache = null;
    _medicalPreviewCache = null;
    _socialPreviewCache = null;
  }

  Future<BatchPreview> preview(
    WriteContext context,
    AdvancedQueryCriteria criteria, {
    int offset = 0,
    int limit = 30,
  }) async {
    _requireExplicitCriteria(criteria);
    _validatePreviewPage(offset: offset, limit: limit);
    final result = await _queryService.searchPeople(
      context,
      criteria,
      limit: limit,
      offset: offset,
      includeSummary: true,
    );
    return BatchPreview.fromQueryResult(result, rowOffset: offset);
  }

  Future<BatchPersonChangePreview> previewPersonChanges(
    WriteContext context,
    AdvancedQueryCriteria criteria,
    List<BatchPersonFieldMutation> mutations, {
    int offset = 0,
    int limit = 30,
    required String expectedTargetFingerprint,
  }) async {
    _requireExplicitCriteria(criteria);
    _validatePreviewPage(offset: offset, limit: limit);
    final normalizedMutations = _normalizePersonMutations(mutations);
    final expectedFingerprint = _requirePreviewTargetFingerprint(
      expectedTargetFingerprint,
    );
    final key = _previewCacheKey(
      context,
      recordKind: 'person',
      criteria: criteria,
      plan: [for (final mutation in normalizedMutations) mutation.toJson()],
      expectedTargetFingerprint: expectedFingerprint,
    );
    final prepared = await _cachedPersonPreview(
      key,
      context,
      criteria,
      normalizedMutations,
      expectedFingerprint,
    );
    return prepared.toPreview(offset: offset, limit: limit);
  }

  Future<BatchAnnualChangePreview> previewMedicalChanges(
    WriteContext context,
    BatchMedicalUpdateInput input, {
    int offset = 0,
    int limit = 30,
    required String expectedTargetFingerprint,
  }) async {
    _requireExplicitCriteria(input.criteria);
    _validatePreviewPage(offset: offset, limit: limit);
    final mutations = _normalizeMedicalMutations(
      input.mutations,
      year: input.criteria.year,
    );
    final expectedFingerprint = _requirePreviewTargetFingerprint(
      expectedTargetFingerprint,
    );
    final key = _previewCacheKey(
      context,
      recordKind: BatchAnnualRecordKind.medical.name,
      criteria: input.criteria,
      plan: {
        'year': input.criteria.year,
        'mutations': [for (final mutation in mutations) mutation.toJson()],
      },
      expectedTargetFingerprint: expectedFingerprint,
    );
    final prepared = await _cachedMedicalPreview(
      key,
      context,
      input,
      expectedFingerprint,
    );
    return prepared.toPreview(offset: offset, limit: limit);
  }

  Future<BatchAnnualChangePreview> previewSocialChanges(
    WriteContext context,
    BatchSocialUpdateInput input, {
    int offset = 0,
    int limit = 30,
    required String expectedTargetFingerprint,
  }) async {
    _requireExplicitCriteria(input.criteria);
    _validatePreviewPage(offset: offset, limit: limit);
    final mutations = _normalizeSocialInput(input);
    final expectedFingerprint = _requirePreviewTargetFingerprint(
      expectedTargetFingerprint,
    );
    final securityType = _blankToNull(input.securityType)!;
    final key = _previewCacheKey(
      context,
      recordKind: BatchAnnualRecordKind.socialSecurity.name,
      criteria: input.criteria,
      plan: {
        'year': input.criteria.year,
        'security_type': securityType,
        'mutations': [for (final mutation in mutations) mutation.toJson()],
      },
      expectedTargetFingerprint: expectedFingerprint,
    );
    final prepared = await _cachedSocialPreview(
      key,
      context,
      input,
      expectedFingerprint,
    );
    return prepared.toPreview(offset: offset, limit: limit);
  }

  Future<_PreparedPersonChanges> _cachedPersonPreview(
    _BatchPreviewCacheKey key,
    WriteContext context,
    AdvancedQueryCriteria criteria,
    List<BatchPersonFieldMutation> mutations,
    String expectedTargetFingerprint,
  ) async {
    final cached = _personPreviewCache;
    if (cached != null && cached.key == key) {
      return cached.prepared;
    }

    final preparedFuture = _preparePersonChanges(context, criteria, mutations)
        .then((prepared) {
          _requireExpectedPreviewTarget(
            expectedTargetFingerprint,
            prepared.targetFingerprint,
          );
          return prepared;
        });
    final entry = _BatchPreviewCacheEntry(key: key, prepared: preparedFuture);
    _medicalPreviewCache = null;
    _socialPreviewCache = null;
    _personPreviewCache = entry;
    try {
      return await entry.prepared;
    } catch (_) {
      if (identical(_personPreviewCache, entry)) {
        _personPreviewCache = null;
      }
      rethrow;
    }
  }

  Future<_PreparedAnnualChanges> _cachedMedicalPreview(
    _BatchPreviewCacheKey key,
    WriteContext context,
    BatchMedicalUpdateInput input,
    String expectedTargetFingerprint,
  ) async {
    final cached = _medicalPreviewCache;
    if (cached != null && cached.key == key) {
      return cached.prepared;
    }

    final preparedFuture = _prepareMedicalChanges(context, input).then((
      prepared,
    ) {
      _requireExpectedPreviewTarget(
        expectedTargetFingerprint,
        prepared.targetFingerprint,
      );
      return prepared;
    });
    final entry = _BatchPreviewCacheEntry(key: key, prepared: preparedFuture);
    _personPreviewCache = null;
    _socialPreviewCache = null;
    _medicalPreviewCache = entry;
    try {
      return await entry.prepared;
    } catch (_) {
      if (identical(_medicalPreviewCache, entry)) {
        _medicalPreviewCache = null;
      }
      rethrow;
    }
  }

  Future<_PreparedAnnualChanges> _cachedSocialPreview(
    _BatchPreviewCacheKey key,
    WriteContext context,
    BatchSocialUpdateInput input,
    String expectedTargetFingerprint,
  ) async {
    final cached = _socialPreviewCache;
    if (cached != null && cached.key == key) {
      return cached.prepared;
    }

    final preparedFuture = _prepareSocialChanges(context, input).then((
      prepared,
    ) {
      _requireExpectedPreviewTarget(
        expectedTargetFingerprint,
        prepared.targetFingerprint,
      );
      return prepared;
    });
    final entry = _BatchPreviewCacheEntry(key: key, prepared: preparedFuture);
    _personPreviewCache = null;
    _medicalPreviewCache = null;
    _socialPreviewCache = entry;
    try {
      return await entry.prepared;
    } catch (_) {
      if (identical(_socialPreviewCache, entry)) {
        _socialPreviewCache = null;
      }
      rethrow;
    }
  }

  _BatchPreviewCacheKey _previewCacheKey(
    WriteContext context, {
    required String recordKind,
    required AdvancedQueryCriteria criteria,
    required Object plan,
    required String expectedTargetFingerprint,
  }) {
    final allowedVillageIds = context.allowedVillageIds.toList()..sort();
    return _BatchPreviewCacheKey(
      databaseIdentity: context.database,
      accountIdentity: jsonEncode({
        'replica_id': context.replicaId,
        'user_id': context.userId,
        'allowed_village_ids': allowedVillageIds,
        'hmac_key_fingerprint': sha256.convert(context.hmacKey).toString(),
      }),
      recordKind: recordKind,
      criteria: jsonEncode(criteria.toJson()),
      plan: jsonEncode(plan),
      expectedTargetFingerprint: expectedTargetFingerprint,
    );
  }

  void _requireExpectedPreviewTarget(
    String expectedTargetFingerprint,
    String actualTargetFingerprint,
  ) {
    if (expectedTargetFingerprint != actualTargetFingerprint) {
      throw const BatchException('目标数据在预览后发生变化，请刷新预览后重新确认');
    }
  }

  String _requirePreviewTargetFingerprint(String value) {
    final fingerprint = _blankToNull(value);
    if (fingerprint == null) {
      throw const BatchException('目标范围尚未就绪，请先查询目标人员');
    }
    return fingerprint;
  }

  Future<BatchOperationResult> batchUpdatePersonFields(
    WriteContext context,
    BatchPersonUpdateInput input,
  ) async {
    _requireBatchModifyPermission(context);
    _requireExplicitCriteria(input.criteria);
    final initial = await _preparePersonChanges(
      context,
      input.criteria,
      input.mutations,
    );
    _requireExecutablePersonPreview(initial, input);

    final packagePath = _blankToNull(input.packageDirectoryPath);
    if (packagePath != null) {
      await _dataBackupService.createBackup(
        context,
        packageDirectory: Directory(packagePath),
        backupName: '批量修改人员信息前自动备份',
      );
    }

    final operationId = _traceRecorder.newBatchId();
    final rollbackPointId = _idGenerator.newId();
    final createdAt = DateTime.now().toUtc();
    _insertPreparedPersonBatchOperation(
      context.database.raw,
      context: context,
      operationId: operationId,
      criteria: input.criteria,
      mutations: initial.mutations,
      now: createdAt,
    );

    try {
      final database = context.database.raw;
      database.execute('BEGIN IMMEDIATE;');
      try {
        await _assertTargetUnchanged(
          context,
          input.criteria,
          input.expectedTargetFingerprint,
        );
        final prepared = await _preparePersonChanges(
          context,
          input.criteria,
          input.mutations,
        );
        _requireExecutablePersonPreview(prepared, input);

        final now = DateTime.now().toUtc();
        final timestamp = now.toIso8601String();
        _markBatchOperationRunning(database, operationId);
        _insertRollbackPoint(
          database,
          rollbackPointId: rollbackPointId,
          operationId: operationId,
          context: context,
          now: now,
        );

        var updatedCount = 0;
        for (final person in prepared.people) {
          if (person.error != null || person.changes.isEmpty) continue;
          final before = person.before;
          final afterValues = person.after;
          final oldVersion = before['object_version'] as int;
          final newVersion = oldVersion + 1;
          final changedFieldKeys = {
            for (final change in person.changes) change.fieldKey,
          };
          final writeFieldKeys = _personStorageFieldKeys(changedFieldKeys)
              .where(
                (fieldKey) =>
                    !_batchValuesEqual(before[fieldKey], afterValues[fieldKey]),
              )
              .toSet();
          _updatePersonFromBatch(
            database,
            context: context,
            personId: person.personId,
            values: afterValues,
            fieldKeys: writeFieldKeys,
            expectedVersion: oldVersion,
            newVersion: newVersion,
            operationId: operationId,
            timestamp: timestamp,
          );
          final after = _requirePersonRow(database, person.personId);

          _insertRollbackItem(
            database,
            rollbackPointId: rollbackPointId,
            objectType: 'person',
            objectId: person.personId,
            beforeJson: _personRowJson(before),
            reverseChangeJson: {
              'operation': 'restore',
              'object_type': 'person',
              'object_id': person.personId,
              'values': _personRowJson(before),
            },
          );

          final oldPopulationStatus = before['population_status'] as String;
          final newPopulationStatus = after['population_status'] as String;
          if (oldPopulationStatus != newPopulationStatus) {
            database.execute(
              '''
              INSERT INTO person_status_events (
                id, person_id, event_type, event_date, old_status, new_status,
                created_at, created_by, batch_id
              ) VALUES (?, ?, 'status_change', ?, ?, ?, ?, ?, ?);
              ''',
              [
                _idGenerator.newId(),
                person.personId,
                timestamp,
                oldPopulationStatus,
                newPopulationStatus,
                timestamp,
                context.userId,
                operationId,
              ],
            );
          }

          _traceRecorder.recordChange(
            context: context,
            objectType: 'person',
            objectId: person.personId,
            operation: 'update',
            fieldChanges: {
              'before': _personChangedValues(before, writeFieldKeys),
              'after': _personChangedValues(
                Map<String, Object?>.fromEntries(after.entries),
                writeFieldKeys,
              ),
            },
            baseObjectVersion: oldVersion,
            newObjectVersion: newVersion,
            batchId: operationId,
            action: 'batch.person_fields.update',
            now: now,
          );
          updatedCount += 1;
        }

        final operationResult = BatchOperationResult(
          operationId: operationId,
          operationType: 'person_fields_update',
          matchedCount: prepared.matchedCount,
          changedCount: updatedCount,
          createdCount: 0,
          updatedCount: updatedCount,
          skippedCount: prepared.unchangedCount,
          rollbackPointId: rollbackPointId,
        );
        final summary = {
          ...operationResult.toSummaryJson(),
          'field_mutations': [
            for (final mutation in prepared.mutations)
              _mutationAuditJson(mutation),
          ],
          'plan_fingerprint': prepared.planFingerprint,
        };
        _commitBatchOperation(
          database,
          operationId: operationId,
          summary: summary,
          now: now,
        );
        _traceRecorder.recordAudit(
          context: context,
          logType: 'business',
          objectType: 'batch_operation',
          objectId: operationId,
          action: 'batch.person_fields_update',
          detail: summary,
          now: now,
        );
        database.execute('COMMIT;');
        return operationResult;
      } catch (_) {
        database.execute('ROLLBACK;');
        rethrow;
      }
    } catch (error) {
      _markBatchOperationFailed(
        context.database.raw,
        operationId: operationId,
        error: error,
      );
      rethrow;
    }
  }

  Future<BatchOperationResult> batchUpdateMedical(
    WriteContext context,
    BatchMedicalUpdateInput input,
  ) async {
    _requireBatchModifyPermission(context);
    final mutations = _normalizeMedicalMutations(
      input.mutations,
      year: input.criteria.year,
    );
    _requireExplicitCriteria(input.criteria);
    final initial = await _prepareMedicalChanges(context, input);
    _requireExecutableAnnualPreview(
      initial,
      expectedTargetFingerprint: input.expectedTargetFingerprint,
      expectedImpactFingerprint: input.expectedImpactFingerprint,
    );
    if (_blankToNull(input.packageDirectoryPath) != null) {
      await _createAutomaticBatchBackup(
        context,
        input.packageDirectoryPath!,
        '批量维护医保前自动备份',
      );
    }
    final database = context.database.raw;
    final operationId = _traceRecorder.newBatchId();
    final rollbackPointId = _idGenerator.newId();
    final preparedSummary = <String, Object?>{
      'field_mutations': [for (final mutation in mutations) mutation.toJson()],
      'year': input.criteria.year,
    };
    _insertPreparedAnnualBatchOperation(
      database,
      context: context,
      operationId: operationId,
      operationType: 'medical_fields_update',
      criteria: input.criteria,
      planSummary: preparedSummary,
      now: DateTime.now().toUtc(),
    );
    try {
      database.execute('BEGIN IMMEDIATE;');
      try {
        final prepared = await _prepareMedicalChanges(context, input);
        _requireExecutableAnnualPreview(
          prepared,
          expectedTargetFingerprint: input.expectedTargetFingerprint,
          expectedImpactFingerprint: input.expectedImpactFingerprint,
        );

        final now = DateTime.now().toUtc();
        final timestamp = now.toIso8601String();

        var createdCount = 0;
        var updatedCount = 0;
        var skippedCount = 0;

        _markBatchOperationRunning(database, operationId);
        _insertRollbackPoint(
          database,
          rollbackPointId: rollbackPointId,
          operationId: operationId,
          context: context,
          now: now,
        );

        for (final person in prepared.people) {
          if (person.changeKind == BatchAnnualChangeKind.invalid) {
            throw BatchException(person.error ?? '医保记录未通过校验');
          }
          if (person.changeKind == BatchAnnualChangeKind.unchanged) {
            skippedCount += 1;
            continue;
          }
          final values = person.afterValues;
          if (person.changeKind == BatchAnnualChangeKind.create) {
            final recordId = _idGenerator.newId();
            database.execute(
              '''
            INSERT INTO medical_records (
              id, person_id, year, status, paid_at, amount, payment_place,
              exempt_reason, proof_attachment_id, created_at, created_by,
              updated_at, updated_by, object_version, batch_id
            ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, 1, ?);
            ''',
              [
                recordId,
                person.personId,
                input.criteria.year,
                values['status'],
                values['paid_at'],
                values['amount'],
                values['payment_place'],
                values['exempt_reason'],
                values['proof_attachment_id'],
                timestamp,
                context.userId,
                timestamp,
                context.userId,
                operationId,
              ],
            );
            final after = _requireMedicalRecord(
              database,
              person.personId,
              input.criteria.year,
            );
            _insertRollbackItem(
              database,
              rollbackPointId: rollbackPointId,
              objectType: 'medical_record',
              objectId: recordId,
              beforeJson: const {'exists': false},
              reverseChangeJson: {
                'operation': 'delete',
                'object_type': 'medical_record',
                'object_id': recordId,
              },
            );
            _traceRecorder.recordChange(
              context: context,
              objectType: 'medical_record',
              objectId: recordId,
              operation: 'create',
              fieldChanges: {'after': _rowJson(after)},
              baseObjectVersion: 0,
              newObjectVersion: 1,
              batchId: operationId,
              action: 'batch.medical_record.create',
              now: now,
            );
            createdCount += 1;
            continue;
          }

          final existing = person.beforeRow;
          if (existing == null) {
            throw const BatchException('医保预览与执行状态不一致，请重新预览');
          }
          final recordId = existing['id'] as String;
          final oldVersion = existing['object_version'] as int;
          final newVersion = oldVersion + 1;
          database.execute(
            '''
          UPDATE medical_records
          SET status = ?, paid_at = ?, amount = ?, payment_place = ?,
              exempt_reason = ?, proof_attachment_id = ?, updated_at = ?,
              updated_by = ?, object_version = ?, batch_id = ?
          WHERE id = ?;
          ''',
            [
              values['status'],
              values['paid_at'],
              values['amount'],
              values['payment_place'],
              values['exempt_reason'],
              values['proof_attachment_id'],
              timestamp,
              context.userId,
              newVersion,
              operationId,
              recordId,
            ],
          );
          final after = _requireMedicalRecord(
            database,
            person.personId,
            input.criteria.year,
          );
          _insertRollbackItem(
            database,
            rollbackPointId: rollbackPointId,
            objectType: 'medical_record',
            objectId: recordId,
            beforeJson: _rowJson(existing),
            reverseChangeJson: {
              'operation': 'restore',
              'object_type': 'medical_record',
              'object_id': recordId,
              'values': _rowJson(existing),
            },
          );
          _traceRecorder.recordChange(
            context: context,
            objectType: 'medical_record',
            objectId: recordId,
            operation: 'update',
            fieldChanges: {
              'before': _rowJson(existing),
              'after': _rowJson(after),
            },
            baseObjectVersion: oldVersion,
            newObjectVersion: newVersion,
            batchId: operationId,
            action: 'batch.medical_record.update',
            now: now,
          );
          updatedCount += 1;
        }

        final operationResult = BatchOperationResult(
          operationId: operationId,
          operationType: 'medical_fields_update',
          matchedCount: prepared.matchedCount,
          changedCount: createdCount + updatedCount,
          createdCount: createdCount,
          updatedCount: updatedCount,
          skippedCount: skippedCount,
          rollbackPointId: rollbackPointId,
        );
        final summary = {
          ...operationResult.toSummaryJson(),
          'field_mutations': [
            for (final mutation in mutations) mutation.toJson(),
          ],
          'year': input.criteria.year,
          'impact_fingerprint': prepared.impactFingerprint,
        };
        _commitBatchOperation(
          database,
          operationId: operationId,
          summary: summary,
          now: now,
        );
        _traceRecorder.recordAudit(
          context: context,
          logType: 'business',
          objectType: 'batch_operation',
          objectId: operationId,
          action: 'batch.medical_fields_update',
          detail: summary,
          now: now,
        );
        database.execute('COMMIT;');
        return operationResult;
      } catch (_) {
        database.execute('ROLLBACK;');
        rethrow;
      }
    } catch (error) {
      _markBatchOperationFailed(
        database,
        operationId: operationId,
        error: error,
        summary: preparedSummary,
      );
      rethrow;
    }
  }

  Future<BatchOperationResult> batchUpdateSocial(
    WriteContext context,
    BatchSocialUpdateInput input,
  ) async {
    _requireBatchModifyPermission(context);
    final mutations = _normalizeSocialInput(input);
    final criteria = input.criteria;
    _requireExplicitCriteria(criteria);
    final initial = await _prepareSocialChanges(context, input);
    _requireExecutableAnnualPreview(
      initial,
      expectedTargetFingerprint: input.expectedTargetFingerprint,
      expectedImpactFingerprint: input.expectedImpactFingerprint,
    );
    if (_blankToNull(input.packageDirectoryPath) != null) {
      await _createAutomaticBatchBackup(
        context,
        input.packageDirectoryPath!,
        '批量维护社保前自动备份',
      );
    }
    final database = context.database.raw;
    final operationId = _traceRecorder.newBatchId();
    final rollbackPointId = _idGenerator.newId();
    final securityType = _blankToNull(input.securityType)!;
    final preparedSummary = <String, Object?>{
      'field_mutations': [for (final mutation in mutations) mutation.toJson()],
      'security_type': securityType,
      'year': criteria.year,
    };
    _insertPreparedAnnualBatchOperation(
      database,
      context: context,
      operationId: operationId,
      operationType: 'social_fields_update',
      criteria: criteria,
      planSummary: preparedSummary,
      now: DateTime.now().toUtc(),
    );
    try {
      database.execute('BEGIN IMMEDIATE;');
      try {
        final prepared = await _prepareSocialChanges(context, input);
        _requireExecutableAnnualPreview(
          prepared,
          expectedTargetFingerprint: input.expectedTargetFingerprint,
          expectedImpactFingerprint: input.expectedImpactFingerprint,
        );

        final now = DateTime.now().toUtc();
        final timestamp = now.toIso8601String();
        if (prepared.securityType != securityType) {
          throw const BatchException('社保预览险种与执行计划不一致，请重新预览');
        }

        var createdCount = 0;
        var updatedCount = 0;
        var skippedCount = 0;

        _markBatchOperationRunning(database, operationId);
        _insertRollbackPoint(
          database,
          rollbackPointId: rollbackPointId,
          operationId: operationId,
          context: context,
          now: now,
        );

        for (final person in prepared.people) {
          if (person.changeKind == BatchAnnualChangeKind.invalid) {
            throw BatchException(person.error ?? '社保记录未通过校验');
          }
          if (person.changeKind == BatchAnnualChangeKind.unchanged) {
            skippedCount += 1;
            continue;
          }
          final values = person.afterValues;
          if (person.changeKind == BatchAnnualChangeKind.create) {
            final recordId = _idGenerator.newId();
            database.execute(
              '''
            INSERT INTO social_security_records (
              id, person_id, year, security_type, status, payment_place,
              payment_source, remark, created_at, created_by, updated_at,
              updated_by, object_version, batch_id
            ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, 1, ?);
            ''',
              [
                recordId,
                person.personId,
                criteria.year,
                securityType,
                values['status'],
                values['payment_place'],
                values['payment_source'],
                values['remark'],
                timestamp,
                context.userId,
                timestamp,
                context.userId,
                operationId,
              ],
            );
            final after = _requireSocialSecurityRecord(
              database,
              person.personId,
              criteria.year,
              securityType,
            );
            _insertRollbackItem(
              database,
              rollbackPointId: rollbackPointId,
              objectType: 'social_security_record',
              objectId: recordId,
              beforeJson: const {'exists': false},
              reverseChangeJson: {
                'operation': 'delete',
                'object_type': 'social_security_record',
                'object_id': recordId,
              },
            );
            _traceRecorder.recordChange(
              context: context,
              objectType: 'social_security_record',
              objectId: recordId,
              operation: 'create',
              fieldChanges: {'after': _rowJson(after)},
              baseObjectVersion: 0,
              newObjectVersion: 1,
              batchId: operationId,
              action: 'batch.social_security_record.create',
              now: now,
            );
            createdCount += 1;
            continue;
          }

          final existing = person.beforeRow;
          if (existing == null) {
            throw const BatchException('社保预览与执行状态不一致，请重新预览');
          }
          final recordId = existing['id'] as String;
          final oldVersion = existing['object_version'] as int;
          final newVersion = oldVersion + 1;
          database.execute(
            '''
          UPDATE social_security_records
          SET status = ?, payment_place = ?, payment_source = ?, remark = ?,
              updated_at = ?, updated_by = ?, object_version = ?, batch_id = ?
          WHERE id = ?;
          ''',
            [
              values['status'],
              values['payment_place'],
              values['payment_source'],
              values['remark'],
              timestamp,
              context.userId,
              newVersion,
              operationId,
              recordId,
            ],
          );
          final after = _requireSocialSecurityRecord(
            database,
            person.personId,
            criteria.year,
            securityType,
          );
          _insertRollbackItem(
            database,
            rollbackPointId: rollbackPointId,
            objectType: 'social_security_record',
            objectId: recordId,
            beforeJson: _rowJson(existing),
            reverseChangeJson: {
              'operation': 'restore',
              'object_type': 'social_security_record',
              'object_id': recordId,
              'values': _rowJson(existing),
            },
          );
          _traceRecorder.recordChange(
            context: context,
            objectType: 'social_security_record',
            objectId: recordId,
            operation: 'update',
            fieldChanges: {
              'before': _rowJson(existing),
              'after': _rowJson(after),
            },
            baseObjectVersion: oldVersion,
            newObjectVersion: newVersion,
            batchId: operationId,
            action: 'batch.social_security_record.update',
            now: now,
          );
          updatedCount += 1;
        }

        final operationResult = BatchOperationResult(
          operationId: operationId,
          operationType: 'social_fields_update',
          matchedCount: prepared.matchedCount,
          changedCount: createdCount + updatedCount,
          createdCount: createdCount,
          updatedCount: updatedCount,
          skippedCount: skippedCount,
          rollbackPointId: rollbackPointId,
        );
        final summary = {
          ...operationResult.toSummaryJson(),
          'field_mutations': [
            for (final mutation in mutations) mutation.toJson(),
          ],
          'security_type': securityType,
          'year': criteria.year,
          'impact_fingerprint': prepared.impactFingerprint,
        };
        _commitBatchOperation(
          database,
          operationId: operationId,
          summary: summary,
          now: now,
        );
        _traceRecorder.recordAudit(
          context: context,
          logType: 'business',
          objectType: 'batch_operation',
          objectId: operationId,
          action: 'batch.social_fields_update',
          detail: summary,
          now: now,
        );
        database.execute('COMMIT;');
        return operationResult;
      } catch (_) {
        database.execute('ROLLBACK;');
        rethrow;
      }
    } catch (error) {
      _markBatchOperationFailed(
        database,
        operationId: operationId,
        error: error,
        summary: preparedSummary,
      );
      rethrow;
    }
  }

  Future<BatchExportResult> exportPeopleCsv(
    WriteContext context,
    AdvancedQueryCriteria criteria,
    File outputFile,
  ) async {
    _requireBatchExportPermission(context);
    _requireExplicitCriteria(criteria);
    final result = await _queryService.searchPeople(context, criteria);
    final operationId = _traceRecorder.newBatchId();
    final exportId = _idGenerator.newId();
    final fileName = p.basename(outputFile.path);
    final csvText = _buildPeopleCsv(result);
    final bytes = utf8.encode(csvText);
    final digest = Hmac(sha256, context.hmacKey).convert(bytes).toString();

    final parent = outputFile.parent;
    if (!await parent.exists()) {
      throw const BatchException('导出目录不存在');
    }
    await outputFile.writeAsBytes(bytes, flush: true);

    final database = context.database.raw;
    final now = DateTime.now().toUtc();
    final summary = {
      'operation_id': operationId,
      'operation_type': 'export_people_csv',
      'row_count': result.rows.length,
      'file_name': fileName,
      'file_digest_hmac': digest,
    };

    database.execute('BEGIN IMMEDIATE;');
    try {
      _insertBatchOperation(
        database,
        context: context,
        operationId: operationId,
        operationType: 'export_people_csv',
        criteria: criteria,
        now: now,
      );
      database.execute(
        '''
        INSERT INTO export_logs (
          id, export_type, target_object_type, query_json, row_count,
          file_name, file_digest_hmac, created_by, created_at, batch_id
        ) VALUES (?, 'csv', 'person', ?, ?, ?, ?, ?, ?, ?);
        ''',
        [
          exportId,
          jsonEncode(criteria.toJson()),
          result.rows.length,
          fileName,
          digest,
          context.userId,
          now.toIso8601String(),
          operationId,
        ],
      );
      _commitBatchOperation(
        database,
        operationId: operationId,
        summary: summary,
        now: now,
      );
      _traceRecorder.recordAudit(
        context: context,
        logType: 'export',
        objectType: 'export_log',
        objectId: exportId,
        action: 'batch.export_people_csv',
        detail: {
          ...summary,
          'query': criteria.toJson(),
          'file_path': outputFile.path,
        },
        now: now,
      );
      database.execute('COMMIT;');
    } catch (_) {
      database.execute('ROLLBACK;');
      rethrow;
    }

    return BatchExportResult(
      exportId: exportId,
      batchId: operationId,
      filePath: outputFile.path,
      fileName: fileName,
      rowCount: result.rows.length,
      fileDigestHmac: digest,
    );
  }

  Future<_PreparedAnnualChanges> _prepareMedicalChanges(
    WriteContext context,
    BatchMedicalUpdateInput input,
  ) async {
    final mutations = _normalizeMedicalMutations(
      input.mutations,
      year: input.criteria.year,
    );
    _requireExplicitCriteria(input.criteria);
    final result = await _queryService.searchPeople(
      context,
      input.criteria,
      includeSummary: true,
    );
    _requireMatchedRows(result.rows);

    final database = context.database.raw;
    final updateValues = _MedicalUpdateValues(mutations);
    final setsNonStatusField = mutations.any(
      (mutation) =>
          mutation.fieldKey != 'status' &&
          mutation.operation == BatchFieldMutationOperation.set,
    );
    final plan = <String, Object?>{
      'record_kind': BatchAnnualRecordKind.medical.name,
      'year': input.criteria.year,
      'mutations': [for (final mutation in mutations) mutation.toJson()],
    };
    final people = <_PreparedAnnualChange>[];
    final recordStates = <Map<String, Object?>>[];

    for (final person in result.rows) {
      final existing = _findMedicalRecord(
        database,
        person.personId,
        input.criteria.year,
      );
      final resolved = existing == null
          ? updateValues.resolveNew()
          : updateValues.resolveExisting(existing);
      final beforeValues = existing == null
          ? _emptyAnnualBusinessValues(_medicalAnnualFieldLabels)
          : _medicalBusinessValuesFromRow(existing);
      final afterValues = _medicalBusinessValues(resolved);
      final changes = _annualFieldChanges(
        beforeValues: beforeValues,
        afterValues: afterValues,
        labels: _medicalAnnualFieldLabels,
      );
      final error =
          existing == null && resolved.status == null && setsNonStatusField
          ? '该人员没有 ${input.criteria.year} 年医保记录，创建记录时必须设置医保状态'
          : null;
      final changeKind = error != null
          ? BatchAnnualChangeKind.invalid
          : existing == null
          ? changes.isEmpty
                ? BatchAnnualChangeKind.unchanged
                : BatchAnnualChangeKind.create
          : changes.isEmpty
          ? BatchAnnualChangeKind.unchanged
          : BatchAnnualChangeKind.update;
      people.add(
        _PreparedAnnualChange(
          personId: person.personId,
          name: person.name,
          villageName: person.villageName,
          targetPerson: person,
          changeKind: changeKind,
          beforeRow: existing,
          afterValues: afterValues,
          changes: changes,
          error: error,
        ),
      );
      recordStates.add(
        _annualRecordImpactState(
          personId: person.personId,
          existing: existing,
          beforeValues: beforeValues,
        ),
      );
    }

    final targetFingerprint = result.summary?.targetFingerprint ?? '';
    return _PreparedAnnualChanges(
      criteria: input.criteria,
      recordKind: BatchAnnualRecordKind.medical,
      year: input.criteria.year,
      people: people,
      targetFingerprint: targetFingerprint,
      impactFingerprint: _annualImpactFingerprint(
        targetFingerprint: targetFingerprint,
        plan: plan,
        recordStates: recordStates,
      ),
    );
  }

  Future<_PreparedAnnualChanges> _prepareSocialChanges(
    WriteContext context,
    BatchSocialUpdateInput input,
  ) async {
    final mutations = _normalizeSocialInput(input);
    _requireExplicitCriteria(input.criteria);
    final securityType = _blankToNull(input.securityType)!;
    final result = await _queryService.searchPeople(
      context,
      input.criteria,
      includeSummary: true,
    );
    _requireMatchedRows(result.rows);

    final database = context.database.raw;
    final updateValues = _SocialUpdateValues(mutations);
    final setsNonStatusField = mutations.any(
      (mutation) =>
          mutation.fieldKey != 'status' &&
          mutation.operation == BatchFieldMutationOperation.set,
    );
    final plan = <String, Object?>{
      'record_kind': BatchAnnualRecordKind.socialSecurity.name,
      'year': input.criteria.year,
      'security_type': securityType,
      'mutations': [for (final mutation in mutations) mutation.toJson()],
    };
    final people = <_PreparedAnnualChange>[];
    final recordStates = <Map<String, Object?>>[];

    for (final person in result.rows) {
      final existing = _findSocialSecurityRecord(
        database,
        person.personId,
        input.criteria.year,
        securityType,
      );
      final resolved = existing == null
          ? updateValues.resolveNew()
          : updateValues.resolveExisting(existing);
      final beforeValues = existing == null
          ? _emptyAnnualBusinessValues(_socialAnnualFieldLabels)
          : _socialBusinessValuesFromRow(existing);
      final afterValues = _socialBusinessValues(resolved);
      final changes = _annualFieldChanges(
        beforeValues: beforeValues,
        afterValues: afterValues,
        labels: _socialAnnualFieldLabels,
      );
      final error =
          existing == null && resolved.status == null && setsNonStatusField
          ? '该人员没有 ${input.criteria.year} 年$securityType记录，创建记录时必须设置社保状态'
          : null;
      final changeKind = error != null
          ? BatchAnnualChangeKind.invalid
          : existing == null
          ? changes.isEmpty
                ? BatchAnnualChangeKind.unchanged
                : BatchAnnualChangeKind.create
          : changes.isEmpty
          ? BatchAnnualChangeKind.unchanged
          : BatchAnnualChangeKind.update;
      people.add(
        _PreparedAnnualChange(
          personId: person.personId,
          name: person.name,
          villageName: person.villageName,
          targetPerson: person,
          changeKind: changeKind,
          beforeRow: existing,
          afterValues: afterValues,
          changes: changes,
          error: error,
        ),
      );
      recordStates.add(
        _annualRecordImpactState(
          personId: person.personId,
          existing: existing,
          beforeValues: beforeValues,
        ),
      );
    }

    final targetFingerprint = result.summary?.targetFingerprint ?? '';
    return _PreparedAnnualChanges(
      criteria: input.criteria,
      recordKind: BatchAnnualRecordKind.socialSecurity,
      year: input.criteria.year,
      securityType: securityType,
      people: people,
      targetFingerprint: targetFingerprint,
      impactFingerprint: _annualImpactFingerprint(
        targetFingerprint: targetFingerprint,
        plan: plan,
        recordStates: recordStates,
      ),
    );
  }

  Map<String, Object?> _emptyAnnualBusinessValues(Map<String, String> labels) {
    return {for (final fieldKey in labels.keys) fieldKey: null};
  }

  Map<String, Object?> _medicalBusinessValues(
    _ResolvedMedicalUpdateValues values,
  ) {
    return {
      'status': values.status,
      'paid_at': values.paidAt,
      'amount': values.amountCents,
      'payment_place': values.paymentPlace,
      'exempt_reason': values.exemptReason,
      'proof_attachment_id': values.proofAttachmentId,
    };
  }

  Map<String, Object?> _medicalBusinessValuesFromRow(Row row) {
    return {
      'status': row['status'],
      'paid_at': row['paid_at'],
      'amount': row['amount'],
      'payment_place': row['payment_place'],
      'exempt_reason': row['exempt_reason'],
      'proof_attachment_id': row['proof_attachment_id'],
    };
  }

  Map<String, Object?> _socialBusinessValues(
    _ResolvedSocialUpdateValues values,
  ) {
    return {
      'status': values.status,
      'payment_place': values.paymentPlace,
      'payment_source': values.paymentSource,
      'remark': values.remark,
    };
  }

  Map<String, Object?> _socialBusinessValuesFromRow(Row row) {
    return {
      'status': row['status'],
      'payment_place': row['payment_place'],
      'payment_source': row['payment_source'],
      'remark': row['remark'],
    };
  }

  List<BatchAnnualFieldChange> _annualFieldChanges({
    required Map<String, Object?> beforeValues,
    required Map<String, Object?> afterValues,
    required Map<String, String> labels,
  }) {
    return [
      for (final entry in labels.entries)
        if (!_batchValuesEqual(beforeValues[entry.key], afterValues[entry.key]))
          BatchAnnualFieldChange(
            fieldKey: entry.key,
            fieldLabel: entry.value,
            beforeValue: beforeValues[entry.key],
            afterValue: afterValues[entry.key],
          ),
    ];
  }

  Map<String, Object?> _annualRecordImpactState({
    required String personId,
    required Row? existing,
    required Map<String, Object?> beforeValues,
  }) {
    return {
      'person_id': personId,
      'record_id': existing?['id'],
      'object_version': existing?['object_version'] ?? 0,
      'values': beforeValues,
    };
  }

  String _annualImpactFingerprint({
    required String targetFingerprint,
    required Map<String, Object?> plan,
    required List<Map<String, Object?>> recordStates,
  }) {
    recordStates.sort(
      (first, second) => (first['person_id'] as String).compareTo(
        second['person_id'] as String,
      ),
    );
    return sha256
        .convert(
          utf8.encode(
            jsonEncode({
              'target_fingerprint': targetFingerprint,
              'plan': plan,
              'target_records': recordStates,
            }),
          ),
        )
        .toString();
  }

  Future<_PreparedPersonChanges> _preparePersonChanges(
    WriteContext context,
    AdvancedQueryCriteria criteria,
    List<BatchPersonFieldMutation> mutations,
  ) async {
    final normalizedMutations = _normalizePersonMutations(mutations);
    final mutationFieldKeys = {
      for (final mutation in normalizedMutations) mutation.fieldKey,
    };
    final result = await _queryService.searchPeople(
      context,
      criteria,
      includeSummary: true,
    );
    _requireMatchedRows(result.rows);
    final database = context.database.raw;
    final personIds = [for (final row in result.rows) row.personId];
    final personRows = _loadPersonRows(database, personIds);
    final needsVillageData = mutationFieldKeys.contains('current_village_id');
    final villageIds = needsVillageData
        ? <String>{
            for (final row in personRows.values)
              if (row['current_village_id'] case final String value) value,
            for (final mutation in normalizedMutations)
              if (mutation.fieldKey == 'current_village_id' &&
                  mutation.value is String)
                mutation.value! as String,
          }
        : const <String>{};
    final villages = _loadVillages(database, villageIds);
    final householdVillageIds = mutationFieldKeys.contains('current_village_id')
        ? _loadCurrentHouseholdVillages(database, personIds)
        : const <String, String>{};
    final planFingerprint = _personPlanFingerprint(normalizedMutations);
    final proposedIdCard = _proposedIdCardValue(normalizedMutations);
    final sharedIdCardError =
        proposedIdCard != null &&
            PersonAgeRules.isValidIdCard(proposedIdCard) &&
            personIds.length > 1
        ? '身份证号不能把同一个值写入多个人员，请缩小到单人或使用逐人导入'
        : null;

    final people = <_PreparedPersonChange>[];
    for (final queryRow in result.rows) {
      final before = personRows[queryRow.personId];
      if (before == null) {
        people.add(
          _PreparedPersonChange(
            personId: queryRow.personId,
            name: queryRow.name,
            villageName: queryRow.villageName,
            targetPerson: queryRow,
            before: const <String, Object?>{},
            after: const <String, Object?>{},
            changes: const <BatchPersonFieldChange>[],
            error: '人员在预览过程中已不存在',
          ),
        );
        continue;
      }

      final after = Map<String, Object?>.from(before);
      for (final mutation in normalizedMutations) {
        after[mutation.fieldKey] =
            mutation.operation == BatchFieldMutationOperation.clear
            ? null
            : mutation.value;
      }
      final changedFieldKeys = <String>{
        for (final mutation in normalizedMutations)
          if (!_batchValuesEqual(
            before[mutation.fieldKey],
            after[mutation.fieldKey],
          ))
            mutation.fieldKey,
      };

      String? error = changedFieldKeys.contains('id_card_no')
          ? sharedIdCardError
          : null;
      if (changedFieldKeys.isNotEmpty) {
        try {
          for (final fieldKey in changedFieldKeys) {
            _validateChangedPersonValue(
              BatchPersonFieldCatalog.find(fieldKey),
              after[fieldKey],
            );
          }
          _applyDerivedPersonValues(
            context,
            after,
            villages,
            changedFieldKeys: changedFieldKeys,
          );
          _validatePreparedPerson(
            context,
            database,
            personId: queryRow.personId,
            before: before,
            values: after,
            villages: villages,
            householdVillageId: householdVillageIds[queryRow.personId],
            changedFieldKeys: changedFieldKeys,
          );
        } on BatchException catch (validationError) {
          error ??= validationError.message;
        }
      }

      final changes = <BatchPersonFieldChange>[];
      for (final mutation in normalizedMutations) {
        final definition = BatchPersonFieldCatalog.find(mutation.fieldKey);
        final beforeValue = before[mutation.fieldKey];
        final afterValue = after[mutation.fieldKey];
        if (_batchValuesEqual(beforeValue, afterValue)) continue;
        changes.add(
          BatchPersonFieldChange(
            fieldKey: mutation.fieldKey,
            fieldLabel: definition.label,
            beforeValue:
                definition.valueType == BatchPersonFieldValueType.village
                ? villages[beforeValue]?.name ?? beforeValue
                : beforeValue,
            afterValue:
                definition.valueType == BatchPersonFieldValueType.village
                ? villages[afterValue]?.name ?? afterValue
                : afterValue,
            isSensitive: definition.isSensitive,
          ),
        );
      }
      people.add(
        _PreparedPersonChange(
          personId: queryRow.personId,
          name: queryRow.name,
          villageName: queryRow.villageName,
          targetPerson: queryRow,
          before: before,
          after: after,
          changes: changes,
          error: error,
        ),
      );
    }

    return _PreparedPersonChanges(
      criteria: criteria,
      mutations: normalizedMutations,
      people: people,
      targetFingerprint: result.summary?.targetFingerprint ?? '',
      planFingerprint: planFingerprint,
      hasHighRiskChanges: normalizedMutations.any(
        (mutation) =>
            BatchPersonFieldCatalog.find(mutation.fieldKey).isHighRisk,
      ),
    );
  }

  List<BatchPersonFieldMutation> _normalizePersonMutations(
    List<BatchPersonFieldMutation> mutations,
  ) {
    if (mutations.isEmpty) {
      throw const BatchException('请至少添加一个人员修改字段');
    }
    final normalized = <BatchPersonFieldMutation>[];
    final fieldKeys = <String>{};
    for (final mutation in mutations) {
      final definition = BatchPersonFieldCatalog.tryFind(mutation.fieldKey);
      if (definition == null) {
        throw BatchException('不支持批量修改字段：${mutation.fieldKey}');
      }
      if (!fieldKeys.add(mutation.fieldKey)) {
        throw BatchException('${definition.label}重复添加');
      }
      if (mutation.operation == BatchFieldMutationOperation.clear) {
        normalized.add(
          BatchPersonFieldMutation(
            fieldKey: mutation.fieldKey,
            operation: mutation.operation,
          ),
        );
        continue;
      }

      final value = _normalizePersonMutationValue(definition, mutation.value);
      normalized.add(
        BatchPersonFieldMutation(
          fieldKey: mutation.fieldKey,
          operation: mutation.operation,
          value: value,
        ),
      );
    }
    normalized.sort(
      (first, second) => first.fieldKey.compareTo(second.fieldKey),
    );
    return List.unmodifiable(normalized);
  }

  Object? _normalizePersonMutationValue(
    BatchPersonFieldDefinition definition,
    Object? value,
  ) {
    if (definition.valueType == BatchPersonFieldValueType.boolean) {
      if (value is bool) return value;
      if (value == 'true' || value == 1) return true;
      if (value == 'false' || value == 0) return false;
      return value;
    }
    var textValue = value?.toString().trim() ?? '';
    if (definition.key == 'id_card_no') {
      textValue = textValue.replaceAll(RegExp(r'[\s-]'), '').toUpperCase();
    }
    if (definition.key == 'contact_phone') {
      textValue = textValue.replaceAll(RegExp(r'\s+'), '');
    }
    return textValue;
  }

  Map<String, Map<String, Object?>> _loadPersonRows(
    Database database,
    List<String> personIds,
  ) {
    final result = <String, Map<String, Object?>>{};
    for (var start = 0; start < personIds.length; start += 400) {
      final end = (start + 400).clamp(0, personIds.length);
      final ids = personIds.sublist(start, end);
      final placeholders = List.filled(ids.length, '?').join(', ');
      final rows = database.select(
        'SELECT * FROM persons WHERE id IN ($placeholders) AND status <> \'deleted\';',
        ids,
      );
      for (final row in rows) {
        result[row['id'] as String] = Map<String, Object?>.fromEntries(
          row.entries,
        );
      }
    }
    return result;
  }

  Map<String, _BatchVillage> _loadVillages(
    Database database,
    Set<String> villageIds,
  ) {
    if (villageIds.isEmpty) return const <String, _BatchVillage>{};
    final sortedIds = villageIds.toList()..sort();
    final placeholders = List.filled(sortedIds.length, '?').join(', ');
    final rows = database.select('''
      SELECT id, town_id, name, status, deleted_at
      FROM villages
      WHERE id IN ($placeholders);
      ''', sortedIds);
    return {
      for (final row in rows)
        row['id'] as String: _BatchVillage(
          id: row['id'] as String,
          townId: row['town_id'] as String,
          name: row['name'] as String,
          isActive: row['status'] == 'active' && row['deleted_at'] == null,
        ),
    };
  }

  Map<String, String> _loadCurrentHouseholdVillages(
    Database database,
    List<String> personIds,
  ) {
    final result = <String, String>{};
    for (var start = 0; start < personIds.length; start += 400) {
      final end = (start + 400).clamp(0, personIds.length);
      final ids = personIds.sublist(start, end);
      final placeholders = List.filled(ids.length, '?').join(', ');
      final rows = database.select('''
        SELECT hm.person_id, h.village_id
        FROM household_memberships hm
        JOIN households h ON h.id = hm.household_id
        WHERE hm.person_id IN ($placeholders)
          AND hm.is_current = 1
          AND h.household_status <> 'deleted';
        ''', ids);
      for (final row in rows) {
        result[row['person_id'] as String] = row['village_id'] as String;
      }
    }
    return result;
  }

  void _applyDerivedPersonValues(
    WriteContext context,
    Map<String, Object?> values,
    Map<String, _BatchVillage> villages, {
    required Set<String> changedFieldKeys,
  }) {
    _BatchVillage? changedVillage;
    if (changedFieldKeys.contains('current_village_id')) {
      final villageId = values['current_village_id'] as String?;
      changedVillage = villages[villageId];
      if (changedVillage == null || !changedVillage.isActive) {
        throw const BatchException('所属村不存在或已停用');
      }
      values['current_town_id'] = changedVillage.townId;
    }

    if (changedFieldKeys.contains('civil_assistance_type')) {
      final civilAssistanceType = values['civil_assistance_type'] as String;
      values['receives_dibao'] = civilAssistanceType == 'dibao' ? 1 : 0;
      values['receives_extreme_poverty_support'] =
          civilAssistanceType == 'extreme_poverty_support' ? 1 : 0;
    }
    if (changedFieldKeys.contains('specific_identity')) {
      final specificIdentity = values['specific_identity'] as String;
      values['is_left_behind_child'] = specificIdentity == 'left_behind_child'
          ? 1
          : 0;
      values['is_veteran'] = specificIdentity == 'veteran' ? 1 : 0;
    }
    if (changedFieldKeys.contains('id_card_no')) {
      values['id_card_hmac'] = _idCardHmac(
        context,
        values['id_card_no'] as String?,
      );
    }

    if (changedFieldKeys.any(_personSummarySourceFields.contains)) {
      final summary = _decodePersonSummary(values['current_summary']);
      if (changedFieldKeys.contains('current_village_id')) {
        summary['village_name'] = changedVillage!.name;
      }
      if (changedFieldKeys.contains('population_status')) {
        summary['population_status'] = PersonOptions.populationStatusLabel(
          values['population_status'] as String,
        );
      }
      if (changedFieldKeys.contains('residence_status')) {
        summary['residence_status'] = PersonOptions.residenceStatusLabel(
          values['residence_status'] as String?,
        );
      }
      if (changedFieldKeys.contains('employment_status')) {
        summary['employment_status'] = PersonOptions.employmentStatusLabel(
          values['employment_status'] as String?,
        );
      }
      if (changedFieldKeys.contains('education_level')) {
        summary['education_level'] = PersonOptions.educationLevelLabel(
          values['education_level'] as String?,
        );
      }
      if (changedFieldKeys.contains('marital_status')) {
        summary['marital_status'] = PersonOptions.maritalStatusLabel(
          values['marital_status'] as String?,
        );
      }
      if (changedFieldKeys.contains('work_ability_status')) {
        summary['work_ability_status'] = PersonOptions.workAbilityStatusLabel(
          values['work_ability_status'] as String?,
        );
      }
      values['current_summary'] = jsonEncode(summary);
    }
  }

  Map<String, Object?> _decodePersonSummary(Object? value) {
    if (value is! String || value.trim().isEmpty) {
      return <String, Object?>{};
    }
    try {
      final decoded = jsonDecode(value);
      if (decoded is Map<String, Object?>) {
        return Map<String, Object?>.from(decoded);
      }
    } on FormatException {
      // A malformed legacy summary must not block its source-field update.
    }
    return <String, Object?>{};
  }

  void _validatePreparedPerson(
    WriteContext context,
    Database database, {
    required String personId,
    required Map<String, Object?> before,
    required Map<String, Object?> values,
    required Map<String, _BatchVillage> villages,
    required String? householdVillageId,
    required Set<String> changedFieldKeys,
  }) {
    _validateChangedPersonRelationships(
      before: before,
      values: values,
      changedFieldKeys: changedFieldKeys,
    );

    if (changedFieldKeys.contains('current_village_id')) {
      final villageId = values['current_village_id'] as String;
      final village = villages[villageId];
      if (village == null || !village.isActive) {
        throw const BatchException('所属村不存在或已停用');
      }
      if (context.hasVillageRestrictions &&
          !context.allowedVillageIds.contains(villageId)) {
        throw const BatchException('无权把人员调整到所选行政村');
      }
      if (householdVillageId != null && householdVillageId != villageId) {
        throw const BatchException('人员当前已入户，所属村与家庭不一致；请先通过家庭业务调整归属');
      }
    }

    if (changedFieldKeys.contains('id_card_no')) {
      final idCardHmac = values['id_card_hmac'] as String?;
      if (idCardHmac == null) {
        throw const BatchException('身份证号格式不正确');
      }
      final duplicate = database.select(
        '''
        SELECT id FROM persons
        WHERE id_card_hmac = ? AND id <> ? AND status <> 'deleted'
        LIMIT 1;
        ''',
        [idCardHmac, personId],
      );
      if (duplicate.isNotEmpty) throw const BatchException('身份证号已存在');
    }
  }

  void _validateChangedPersonValue(
    BatchPersonFieldDefinition definition,
    Object? value,
  ) {
    if (value == null) {
      if (!definition.canClear) {
        throw BatchException('${definition.label}不能为空');
      }
      return;
    }

    switch (definition.valueType) {
      case BatchPersonFieldValueType.text:
        if (value is! String || value.trim().isEmpty) {
          throw BatchException('${definition.label}不能为空');
        }
        if (definition.key == 'id_card_no' &&
            !PersonAgeRules.isValidIdCard(value)) {
          throw const BatchException('身份证号格式不正确');
        }
        if (definition.key == 'contact_phone' &&
            !RegExp(r'^1[3-9]\d{9}$').hasMatch(value)) {
          throw const BatchException('请输入有效的 11 位手机号');
        }
        return;
      case BatchPersonFieldValueType.date:
        if (value is! String || PersonAgeRules.parseIsoDate(value) == null) {
          throw BatchException('${definition.label}必须为有效的 YYYY-MM-DD 日期');
        }
        return;
      case BatchPersonFieldValueType.option:
        if (value is! String ||
            !definition.options.any((option) => option.code == value)) {
          throw BatchException('${definition.label}的目标值不合法');
        }
        return;
      case BatchPersonFieldValueType.boolean:
        if (value is! bool) {
          throw BatchException('${definition.label}必须选择“是”或“否”');
        }
        return;
      case BatchPersonFieldValueType.village:
        if (value is! String || value.trim().isEmpty) {
          throw const BatchException('请选择所属村');
        }
        return;
    }
  }

  void _validateChangedPersonRelationships({
    required Map<String, Object?> before,
    required Map<String, Object?> values,
    required Set<String> changedFieldKeys,
  }) {
    if (!changedFieldKeys.any(_personRelationshipSourceFields.contains)) {
      return;
    }
    final idCardChanged = changedFieldKeys.contains('id_card_no');
    final birthDateChanged = changedFieldKeys.contains('birth_date');
    final deathDateChanged = changedFieldKeys.contains('death_date');
    final populationStatusChanged = changedFieldKeys.contains(
      'population_status',
    );
    var isDeceased = false;
    var enteringDeceased = false;
    if (birthDateChanged || deathDateChanged || populationStatusChanged) {
      final wasDeceased = PersonAgeRules.isDeceased(
        _personStringValue(before['population_status']),
      );
      isDeceased = PersonAgeRules.isDeceased(
        _personStringValue(values['population_status']),
      );
      enteringDeceased = populationStatusChanged && !wasDeceased && isDeceased;
    }
    final shouldValidateDeathTimeline =
        birthDateChanged || deathDateChanged || enteringDeceased;

    DateTime? deathReference;
    if (shouldValidateDeathTimeline) {
      final deathDate = _personStringValue(values['death_date']);
      final normalizedDeathDate = deathDate?.trim() ?? '';
      deathReference = PersonAgeRules.parseIsoDate(normalizedDeathDate);
      if (isDeceased && normalizedDeathDate.isEmpty) {
        throw const BatchException('死亡状态需填写死亡日期');
      }
      if (normalizedDeathDate.isNotEmpty && deathReference == null) {
        throw const BatchException('死亡日期格式应为 YYYY-MM-DD');
      }
      if (deathReference != null &&
          deathReference.isAfter(PersonAgeRules.dateOnly(DateTime.now()))) {
        throw const BatchException('死亡日期不能晚于今天');
      }
      final birthDate = _personStringValue(values['birth_date']);
      final normalizedBirthDate = birthDate?.trim() ?? '';
      final parsedBirthDate = PersonAgeRules.parseIsoDate(normalizedBirthDate);
      if (deathReference != null &&
          normalizedBirthDate.isNotEmpty &&
          parsedBirthDate == null) {
        throw const BatchException('出生日期格式应为 YYYY-MM-DD');
      }
      if (deathReference != null &&
          parsedBirthDate != null &&
          deathReference.isBefore(parsedBirthDate)) {
        throw const BatchException('死亡日期不能早于出生日期');
      }
    }

    final shouldValidateBirthDate =
        idCardChanged ||
        birthDateChanged ||
        (isDeceased && (deathDateChanged || enteringDeceased));
    if (!shouldValidateBirthDate) return;

    final birthError = PersonAgeRules.validationError(
      _personStringValue(values['birth_date']),
      idCardNo: idCardChanged || birthDateChanged
          ? _personStringValue(values['id_card_no'])
          : null,
      referenceDate:
          isDeceased &&
              (birthDateChanged || deathDateChanged || enteringDeceased)
          ? deathReference
          : null,
    );
    if (birthError != null) throw BatchException(birthError);
  }

  String? _personStringValue(Object? value) {
    if (value == null) return null;
    return value is String ? value : value.toString();
  }

  String? _proposedIdCardValue(List<BatchPersonFieldMutation> mutations) {
    for (final mutation in mutations) {
      if (mutation.fieldKey == 'id_card_no' &&
          mutation.operation == BatchFieldMutationOperation.set) {
        return mutation.value as String;
      }
    }
    return null;
  }

  String _personPlanFingerprint(List<BatchPersonFieldMutation> mutations) {
    return sha256
        .convert(
          utf8.encode(
            jsonEncode([for (final item in mutations) item.toJson()]),
          ),
        )
        .toString();
  }

  void _requireExecutablePersonPreview(
    _PreparedPersonChanges prepared,
    BatchPersonUpdateInput input,
  ) {
    if (prepared.invalidCount > 0) {
      throw BatchException('有 ${prepared.invalidCount} 人未通过校验，请先处理预览中的问题');
    }
    if (prepared.changedCount == 0) {
      throw const BatchException('目标人员的字段值已经符合设置，无需修改');
    }
    if (_blankToNull(input.expectedTargetFingerprint) !=
        prepared.targetFingerprint) {
      throw const BatchException('目标数据在预览后发生变化，请刷新预览后重新确认');
    }
    if (_blankToNull(input.expectedPlanFingerprint) !=
        prepared.planFingerprint) {
      throw const BatchException('修改内容在预览后发生变化，请重新生成修改预览');
    }
  }

  void _requireExecutableAnnualPreview(
    _PreparedAnnualChanges prepared, {
    required String? expectedTargetFingerprint,
    required String? expectedImpactFingerprint,
  }) {
    if (prepared.invalidCount > 0) {
      throw BatchException('有 ${prepared.invalidCount} 人未通过年度记录校验，请先处理预览中的问题');
    }
    if (prepared.changedCount == 0) {
      throw const BatchException('目标人员的年度记录已经符合设置，无需修改');
    }
    if (_blankToNull(expectedTargetFingerprint) != prepared.targetFingerprint) {
      throw const BatchException('目标数据在预览后发生变化，请刷新预览后重新确认');
    }
    if (_blankToNull(expectedImpactFingerprint) != prepared.impactFingerprint) {
      throw const BatchException('目标年度记录或修改内容已变化，请重新生成影响预览');
    }
  }

  void _insertPreparedPersonBatchOperation(
    Database database, {
    required WriteContext context,
    required String operationId,
    required AdvancedQueryCriteria criteria,
    required List<BatchPersonFieldMutation> mutations,
    required DateTime now,
  }) {
    database.execute(
      '''
      INSERT INTO batch_operations (
        id, operation_type, query_json, summary_json, status, created_by,
        created_at
      ) VALUES (?, 'person_fields_update', ?, ?, 'prepared', ?, ?);
      ''',
      [
        operationId,
        jsonEncode(criteria.toJson()),
        jsonEncode({
          'field_mutations': [
            for (final mutation in mutations) _mutationAuditJson(mutation),
          ],
        }),
        context.userId,
        now.toIso8601String(),
      ],
    );
  }

  void _insertPreparedAnnualBatchOperation(
    Database database, {
    required WriteContext context,
    required String operationId,
    required String operationType,
    required AdvancedQueryCriteria criteria,
    required Map<String, Object?> planSummary,
    required DateTime now,
  }) {
    database.execute(
      '''
      INSERT INTO batch_operations (
        id, operation_type, query_json, summary_json, status, created_by,
        created_at
      ) VALUES (?, ?, ?, ?, 'prepared', ?, ?);
      ''',
      [
        operationId,
        operationType,
        jsonEncode(criteria.toJson()),
        jsonEncode(planSummary),
        context.userId,
        now.toIso8601String(),
      ],
    );
  }

  void _markBatchOperationRunning(Database database, String operationId) {
    database.execute(
      "UPDATE batch_operations SET status = 'running' WHERE id = ?;",
      [operationId],
    );
  }

  void _markBatchOperationFailed(
    Database database, {
    required String operationId,
    required Object error,
    Map<String, Object?>? summary,
  }) {
    database.execute(
      '''
      UPDATE batch_operations
      SET status = 'failed', summary_json = ?, committed_at = ?
      WHERE id = ? AND status <> 'committed';
      ''',
      [
        jsonEncode({...?summary, 'error': '$error'}),
        DateTime.now().toUtc().toIso8601String(),
        operationId,
      ],
    );
  }

  Map<String, Object?> _mutationAuditJson(BatchPersonFieldMutation mutation) {
    final definition = BatchPersonFieldCatalog.find(mutation.fieldKey);
    return {
      'field_key': mutation.fieldKey,
      'field_label': definition.label,
      'operation': mutation.operation.name,
      'value': definition.isSensitive && mutation.value != null
          ? '<sensitive>'
          : mutation.value,
    };
  }

  Set<String> _personStorageFieldKeys(Set<String> changedFieldKeys) {
    final storageFieldKeys = <String>{};
    for (final fieldKey in changedFieldKeys) {
      if (BatchPersonFieldCatalog.tryFind(fieldKey) == null) {
        throw StateError('Unknown batch person field: $fieldKey');
      }
      storageFieldKeys.add(fieldKey);
    }
    if (changedFieldKeys.contains('current_village_id')) {
      storageFieldKeys.add('current_town_id');
    }
    if (changedFieldKeys.contains('id_card_no')) {
      storageFieldKeys.add('id_card_hmac');
    }
    if (changedFieldKeys.contains('civil_assistance_type')) {
      storageFieldKeys.addAll({
        'receives_dibao',
        'receives_extreme_poverty_support',
      });
    }
    if (changedFieldKeys.contains('specific_identity')) {
      storageFieldKeys.addAll({'is_left_behind_child', 'is_veteran'});
    }
    if (changedFieldKeys.any(_personSummarySourceFields.contains)) {
      storageFieldKeys.add('current_summary');
    }
    return storageFieldKeys;
  }

  void _updatePersonFromBatch(
    Database database, {
    required WriteContext context,
    required String personId,
    required Map<String, Object?> values,
    required Set<String> fieldKeys,
    required int expectedVersion,
    required int newVersion,
    required String operationId,
    required String timestamp,
  }) {
    if (fieldKeys.isEmpty) {
      throw const BatchException('没有可写入的人员字段变化');
    }
    final orderedFieldKeys = fieldKeys.toList()..sort();
    for (final fieldKey in orderedFieldKeys) {
      final isDirectField = BatchPersonFieldCatalog.tryFind(fieldKey) != null;
      if (!isDirectField && !_personDerivedStorageFields.contains(fieldKey)) {
        throw StateError('Unsafe batch person storage field: $fieldKey');
      }
    }
    final assignments = [
      for (final fieldKey in orderedFieldKeys) '$fieldKey = ?',
      'updated_at = ?',
      'updated_by = ?',
      'object_version = ?',
      'batch_id = ?',
    ];
    final parameters = <Object?>[
      for (final fieldKey in orderedFieldKeys)
        _personDatabaseValue(fieldKey, values[fieldKey]),
      timestamp,
      context.userId,
      newVersion,
      operationId,
      personId,
      expectedVersion,
    ];
    database.execute('''
      UPDATE persons
      SET ${assignments.join(', ')}
      WHERE id = ? AND status <> 'deleted' AND object_version = ?;
      ''', parameters);
    if (database.updatedRows != 1) {
      throw const BatchException('人员数据已发生变化，请重新生成修改预览');
    }
  }

  Object? _personDatabaseValue(String fieldKey, Object? value) {
    return _personBooleanStorageFields.contains(fieldKey)
        ? _boolDatabaseValue(value)
        : value;
  }

  int _boolDatabaseValue(Object? value) {
    if (value == true || value == 1) return 1;
    return 0;
  }

  Row _requirePersonRow(Database database, String personId) {
    final rows = database.select(
      "SELECT * FROM persons WHERE id = ? AND status <> 'deleted' LIMIT 1;",
      [personId],
    );
    if (rows.isEmpty) throw const BatchException('人员不存在或已删除');
    return rows.first;
  }

  Map<String, Object?> _personRowJson(Map<String, Object?> row) {
    return {
      for (final entry in row.entries)
        if (entry.key != 'id_card_hmac') entry.key: entry.value,
    };
  }

  Map<String, Object?> _personChangedValues(
    Map<String, Object?> row,
    Set<String> fieldKeys,
  ) {
    final orderedFieldKeys = fieldKeys.toList()..sort();
    return {
      for (final fieldKey in orderedFieldKeys)
        if (fieldKey != 'id_card_hmac') fieldKey: row[fieldKey],
    };
  }

  String? _idCardHmac(WriteContext context, String? value) {
    final normalized = value?.replaceAll(RegExp(r'\s+'), '').toUpperCase();
    if (normalized == null || normalized.isEmpty) return null;
    return Hmac(
      sha256,
      context.hmacKey,
    ).convert(utf8.encode('id-card:$normalized')).toString();
  }

  bool _batchValuesEqual(Object? first, Object? second) {
    if (first is int && second is bool) return (first != 0) == second;
    if (first is bool && second is int) return first == (second != 0);
    return first == second;
  }

  void _validatePreviewPage({required int offset, required int limit}) {
    if (offset < 0) {
      throw const BatchException('预览分页位置不能小于 0');
    }
    if (limit < 10 || limit > 50) {
      throw const BatchException('预览每页数量必须在 10 到 50 之间');
    }
  }

  List<BatchAnnualFieldMutation> _normalizeMedicalMutations(
    List<BatchAnnualFieldMutation> mutations, {
    required int year,
  }) {
    return _normalizeAnnualMutations(
      mutations,
      allowedFieldKeys: _medicalAnnualMutableFieldKeys,
      labels: _medicalAnnualFieldLabels,
      allowedStatuses: AnnualRecordOptions.medicalStatuses,
      statusLabel: '医保状态',
      expectedDateYear: year,
    );
  }

  void _requireBatchModifyPermission(WriteContext context) {
    final access = _loadBatchAccess(context);
    if (access.isAdmin || access.roleCodes.contains('editor')) return;
    throw const BatchException('当前账号没有批量修改权限');
  }

  void _requireBatchExportPermission(WriteContext context) {
    final access = _loadBatchAccess(context);
    if (access.isAdmin || access.roleCodes.contains('reporter')) return;
    throw const BatchException('当前账号没有批量导出权限');
  }

  _BatchAccess _loadBatchAccess(WriteContext context) {
    final database = context.database.raw;
    final userRows = database.select(
      "SELECT account_type FROM users WHERE id = ? AND status = 'active' LIMIT 1;",
      [context.userId],
    );
    if (userRows.isEmpty) throw const BatchException('当前账号不存在或已停用');
    final roleRows = database.select(
      '''
      SELECT r.code
      FROM user_roles ur
      JOIN roles r ON r.id = ur.role_id
      WHERE ur.user_id = ? AND ur.status = 'active' AND r.status = 'active';
      ''',
      [context.userId],
    );
    return _BatchAccess(
      isAdmin: userRows.first['account_type'] == 'admin',
      roleCodes: {for (final row in roleRows) row['code'] as String},
    );
  }

  Future<void> _createAutomaticBatchBackup(
    WriteContext context,
    String packageDirectoryPath,
    String backupName,
  ) async {
    await _dataBackupService.createBackup(
      context,
      packageDirectory: Directory(packageDirectoryPath),
      backupName: backupName,
    );
  }

  void _requireExplicitCriteria(AdvancedQueryCriteria criteria) {
    final effectiveCriteria = BatchTargetCriteriaPolicy.normalize(criteria);
    if (!effectiveCriteria.hasExplicitFilters) {
      throw const BatchException('批量处理必须至少选择一个明确条件');
    }
  }

  Future<void> _assertTargetUnchanged(
    WriteContext context,
    AdvancedQueryCriteria criteria,
    String? expectedFingerprint,
  ) async {
    final expected = _blankToNull(expectedFingerprint);
    if (expected == null) {
      throw const BatchException('请先完成影响预览再执行批量修改');
    }
    final current = await _queryService.searchPeople(
      context,
      criteria,
      limit: 1,
      includeSummary: true,
    );
    if (current.summary?.targetFingerprint != expected) {
      throw const BatchException('目标数据在预览后发生变化，请刷新预览后重新确认');
    }
  }

  List<BatchAnnualFieldMutation> _normalizeSocialInput(
    BatchSocialUpdateInput input,
  ) {
    final securityType = _blankToNull(input.securityType);
    if (securityType == null) {
      throw const BatchException('社保险种不能为空');
    }
    return _normalizeAnnualMutations(
      input.mutations,
      allowedFieldKeys: _socialAnnualMutableFieldKeys,
      labels: _socialAnnualFieldLabels,
      allowedStatuses: AnnualRecordOptions.socialStatuses,
      statusLabel: '社保状态',
    );
  }

  List<BatchAnnualFieldMutation> _normalizeAnnualMutations(
    List<BatchAnnualFieldMutation> mutations, {
    required Set<String> allowedFieldKeys,
    required Map<String, String> labels,
    required List<String> allowedStatuses,
    required String statusLabel,
    int? expectedDateYear,
  }) {
    if (mutations.isEmpty) {
      throw const BatchException('请至少添加一个年度修改字段');
    }
    final normalized = <BatchAnnualFieldMutation>[];
    final fieldKeys = <String>{};
    for (final mutation in mutations) {
      final fieldKey = mutation.fieldKey.trim();
      final fieldLabel = labels[fieldKey] ?? fieldKey;
      if (!allowedFieldKeys.contains(fieldKey)) {
        throw BatchException('不支持批量修改字段：$fieldLabel');
      }
      if (!fieldKeys.add(fieldKey)) {
        throw BatchException('$fieldLabel重复添加');
      }
      if (mutation.operation == BatchFieldMutationOperation.clear) {
        if (fieldKey == 'status') {
          throw BatchException('$statusLabel不能为空');
        }
        normalized.add(
          BatchAnnualFieldMutation(
            fieldKey: fieldKey,
            operation: BatchFieldMutationOperation.clear,
          ),
        );
        continue;
      }

      final value = switch (fieldKey) {
        'status' => _normalizeAnnualStatus(
          mutation.value,
          allowedStatuses,
          statusLabel,
        ),
        'paid_at' => _normalizeAnnualDate(
          mutation.value,
          '缴费日期',
          expectedYear: expectedDateYear,
        ),
        'amount' => _normalizeAnnualAmount(mutation.value),
        _ => _normalizeAnnualText(mutation.value, fieldLabel),
      };
      normalized.add(
        BatchAnnualFieldMutation(
          fieldKey: fieldKey,
          operation: BatchFieldMutationOperation.set,
          value: value,
        ),
      );
    }
    normalized.sort(
      (first, second) => first.fieldKey.compareTo(second.fieldKey),
    );
    return List<BatchAnnualFieldMutation>.unmodifiable(normalized);
  }

  String _normalizeAnnualStatus(
    Object? value,
    List<String> allowed,
    String fieldName,
  ) {
    if (value is! String) throw BatchException('$fieldName不合法');
    final normalized = value.trim();
    _validateStatus(normalized, allowed, fieldName);
    return normalized;
  }

  String _normalizeAnnualDate(
    Object? value,
    String fieldName, {
    int? expectedYear,
  }) {
    if (value is! String) throw BatchException('$fieldName不能为空');
    final normalized = _blankToNull(value);
    if (normalized == null) throw BatchException('$fieldName不能为空');
    _validateDate(normalized, fieldName);
    final parsed = PersonAgeRules.parseIsoDate(normalized);
    if (parsed == null) throw BatchException('$fieldName不合法');
    if (expectedYear != null && parsed.year != expectedYear) {
      throw BatchException('$fieldName必须属于 $expectedYear 年');
    }
    return normalized;
  }

  int _normalizeAnnualAmount(Object? value) {
    if (value is! int) throw const BatchException('缴费金额必须为有效金额');
    if (value < 0) throw const BatchException('缴费金额不能为负数');
    return value;
  }

  String _normalizeAnnualText(Object? value, String fieldName) {
    if (value is! String) throw BatchException('$fieldName不能为空');
    final normalized = _blankToNull(value);
    if (normalized == null) throw BatchException('$fieldName不能为空');
    return normalized;
  }

  void _validateStatus(String status, List<String> allowed, String fieldName) {
    if (!allowed.contains(status)) {
      throw BatchException('$fieldName不合法');
    }
  }

  void _validateDate(String? value, String fieldName) {
    final normalized = _blankToNull(value);
    if (normalized == null) return;
    final match = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(normalized);
    if (match == null) {
      throw BatchException('$fieldName必须为 YYYY-MM-DD');
    }
    final year = int.parse(match.group(1)!);
    final month = int.parse(match.group(2)!);
    final day = int.parse(match.group(3)!);
    final parsed = DateTime.tryParse(normalized);
    if (parsed == null ||
        parsed.year != year ||
        parsed.month != month ||
        parsed.day != day) {
      throw BatchException('$fieldName不合法');
    }
  }

  void _requireMatchedRows(List<AdvancedQueryPersonRow> rows) {
    if (rows.isEmpty) {
      throw const BatchException('没有匹配人员，不能执行批量修改');
    }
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

  Row _requireMedicalRecord(Database database, String personId, int year) {
    final row = _findMedicalRecord(database, personId, year);
    if (row == null) {
      throw const BatchException('医保记录写入后无法读取');
    }
    return row;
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
      throw const BatchException('社保记录写入后无法读取');
    }
    return row;
  }

  void _insertBatchOperation(
    Database database, {
    required WriteContext context,
    required String operationId,
    required String operationType,
    required AdvancedQueryCriteria criteria,
    required DateTime now,
  }) {
    database.execute(
      '''
      INSERT INTO batch_operations (
        id, operation_type, query_json, summary_json, status, created_by,
        created_at
      ) VALUES (?, ?, ?, '{}', 'running', ?, ?);
      ''',
      [
        operationId,
        operationType,
        jsonEncode(criteria.toJson()),
        context.userId,
        now.toIso8601String(),
      ],
    );
  }

  void _insertRollbackPoint(
    Database database, {
    required String rollbackPointId,
    required String operationId,
    required WriteContext context,
    required DateTime now,
  }) {
    database.execute(
      '''
      INSERT INTO rollback_points (
        id, batch_operation_id, status, created_at, created_by
      ) VALUES (?, ?, 'available', ?, ?);
      ''',
      [rollbackPointId, operationId, now.toIso8601String(), context.userId],
    );
  }

  void _insertRollbackItem(
    Database database, {
    required String rollbackPointId,
    required String objectType,
    required String objectId,
    required Map<String, Object?> beforeJson,
    required Map<String, Object?> reverseChangeJson,
  }) {
    database.execute(
      '''
      INSERT INTO rollback_items (
        id, rollback_point_id, object_type, object_id, before_json,
        reverse_change_json
      ) VALUES (?, ?, ?, ?, ?, ?);
      ''',
      [
        _idGenerator.newId(),
        rollbackPointId,
        objectType,
        objectId,
        jsonEncode(beforeJson),
        jsonEncode(reverseChangeJson),
      ],
    );
  }

  void _commitBatchOperation(
    Database database, {
    required String operationId,
    required Map<String, Object?> summary,
    required DateTime now,
  }) {
    database.execute(
      '''
      UPDATE batch_operations
      SET summary_json = ?, status = 'committed', committed_at = ?
      WHERE id = ?;
      ''',
      [jsonEncode(summary), now.toIso8601String(), operationId],
    );
  }

  String _buildPeopleCsv(AdvancedQueryResult result) {
    final lines = <List<Object?>>[
      const [
        '年度',
        '社保险种',
        '人员ID',
        '姓名',
        '性别',
        '身份证号',
        '人口状态',
        '所属村',
        '户号',
        '与户主关系',
        '是否户主',
        '医保状态码',
        '医保状态',
        '社保状态码',
        '社保状态',
        '异常标签',
      ],
      for (final row in result.rows)
        [
          result.criteria.year,
          result.criteria.securityType,
          row.personId,
          row.name,
          row.gender,
          row.idCardNo,
          row.populationStatus,
          row.villageName,
          row.householdNo,
          row.relationToHead,
          row.isHouseholdHead ? '是' : '否',
          row.medicalStatus ?? 'not_recorded',
          AnnualRecordOptions.statusLabel(row.medicalStatus),
          row.socialSecurityStatus ?? 'not_recorded',
          AnnualRecordOptions.statusLabel(row.socialSecurityStatus),
          _issueText(row.matchedIssueCodes),
        ],
    ];
    return '\ufeff${lines.map((row) => row.map(_csvCell).join(',')).join('\n')}\n';
  }

  String _csvCell(Object? value) {
    final text = value?.toString() ?? '';
    final safeText = _protectSpreadsheetFormula(text);
    final escaped = safeText.replaceAll('"', '""');
    return '"$escaped"';
  }

  String _protectSpreadsheetFormula(String text) {
    if (text.isEmpty) return text;
    return switch (text[0]) {
      '=' || '+' || '-' || '@' => "'$text",
      _ => text,
    };
  }

  String _issueText(Set<String> issueCodes) {
    if (issueCodes.isEmpty) return '';
    final sorted = issueCodes.toList()..sort();
    return sorted.map(QueryIssueOptions.label).join('；');
  }

  Map<String, Object?> _rowJson(Row row) {
    return {for (final entry in row.entries) entry.key: entry.value};
  }
}

class _MedicalUpdateValues {
  _MedicalUpdateValues(List<BatchAnnualFieldMutation> mutations)
    : _mutations = {
        for (final mutation in mutations) mutation.fieldKey: mutation,
      };

  final Map<String, BatchAnnualFieldMutation> _mutations;

  _ResolvedMedicalUpdateValues resolveNew() {
    return _ResolvedMedicalUpdateValues(
      status: _resolve('status', null) as String?,
      paidAt: _resolve('paid_at', null) as String?,
      amountCents: _resolve('amount', null) as int?,
      paymentPlace: _resolve('payment_place', null) as String?,
      exemptReason: _resolve('exempt_reason', null) as String?,
      proofAttachmentId: null,
    );
  }

  _ResolvedMedicalUpdateValues resolveExisting(Row row) {
    return _ResolvedMedicalUpdateValues(
      status: _resolve('status', row['status']) as String?,
      paidAt: _resolve('paid_at', row['paid_at']) as String?,
      amountCents: _resolve('amount', row['amount']) as int?,
      paymentPlace: _resolve('payment_place', row['payment_place']) as String?,
      exemptReason: _resolve('exempt_reason', row['exempt_reason']) as String?,
      proofAttachmentId: row['proof_attachment_id'] as String?,
    );
  }

  Object? _resolve(String fieldKey, Object? existingValue) {
    final mutation = _mutations[fieldKey];
    if (mutation == null) return existingValue;
    return mutation.operation == BatchFieldMutationOperation.clear
        ? null
        : mutation.value;
  }
}

class _ResolvedMedicalUpdateValues {
  const _ResolvedMedicalUpdateValues({
    this.status,
    this.paidAt,
    this.amountCents,
    this.paymentPlace,
    this.exemptReason,
    this.proofAttachmentId,
  });

  final String? status;
  final String? paidAt;
  final int? amountCents;
  final String? paymentPlace;
  final String? exemptReason;
  final String? proofAttachmentId;
}

class _SocialUpdateValues {
  _SocialUpdateValues(List<BatchAnnualFieldMutation> mutations)
    : _mutations = {
        for (final mutation in mutations) mutation.fieldKey: mutation,
      };

  final Map<String, BatchAnnualFieldMutation> _mutations;

  _ResolvedSocialUpdateValues resolveNew() {
    return _ResolvedSocialUpdateValues(
      status: _resolve('status', null) as String?,
      paymentPlace: _resolve('payment_place', null) as String?,
      paymentSource: _resolve('payment_source', null) as String?,
      remark: _resolve('remark', null) as String?,
    );
  }

  _ResolvedSocialUpdateValues resolveExisting(Row row) {
    return _ResolvedSocialUpdateValues(
      status: _resolve('status', row['status']) as String?,
      paymentPlace: _resolve('payment_place', row['payment_place']) as String?,
      paymentSource:
          _resolve('payment_source', row['payment_source']) as String?,
      remark: _resolve('remark', row['remark']) as String?,
    );
  }

  Object? _resolve(String fieldKey, Object? existingValue) {
    final mutation = _mutations[fieldKey];
    if (mutation == null) return existingValue;
    return mutation.operation == BatchFieldMutationOperation.clear
        ? null
        : mutation.value;
  }
}

class _ResolvedSocialUpdateValues {
  const _ResolvedSocialUpdateValues({
    this.status,
    this.paymentPlace,
    this.paymentSource,
    this.remark,
  });

  final String? status;
  final String? paymentPlace;
  final String? paymentSource;
  final String? remark;
}

class _BatchPreviewCacheKey {
  const _BatchPreviewCacheKey({
    required this.databaseIdentity,
    required this.accountIdentity,
    required this.recordKind,
    required this.criteria,
    required this.plan,
    required this.expectedTargetFingerprint,
  });

  final Object databaseIdentity;
  final String accountIdentity;
  final String recordKind;
  final String criteria;
  final String plan;
  final String expectedTargetFingerprint;

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is _BatchPreviewCacheKey &&
            identical(databaseIdentity, other.databaseIdentity) &&
            accountIdentity == other.accountIdentity &&
            recordKind == other.recordKind &&
            criteria == other.criteria &&
            plan == other.plan &&
            expectedTargetFingerprint == other.expectedTargetFingerprint;
  }

  @override
  int get hashCode => Object.hash(
    identityHashCode(databaseIdentity),
    accountIdentity,
    recordKind,
    criteria,
    plan,
    expectedTargetFingerprint,
  );
}

class _BatchPreviewCacheEntry<T> {
  const _BatchPreviewCacheEntry({required this.key, required this.prepared});

  final _BatchPreviewCacheKey key;
  final Future<T> prepared;
}

class _PreparedAnnualChanges {
  _PreparedAnnualChanges({
    required this.criteria,
    required this.recordKind,
    required this.year,
    required this.people,
    required this.targetFingerprint,
    required this.impactFingerprint,
    this.securityType,
  });

  final AdvancedQueryCriteria criteria;
  final BatchAnnualRecordKind recordKind;
  final int year;
  final String? securityType;
  final List<_PreparedAnnualChange> people;
  final String targetFingerprint;
  final String impactFingerprint;

  late final int matchedCount = people.length;
  late final int createdCount = people
      .where((person) => person.changeKind == BatchAnnualChangeKind.create)
      .length;
  late final int updatedCount = people
      .where((person) => person.changeKind == BatchAnnualChangeKind.update)
      .length;
  late final int unchangedCount = people
      .where((person) => person.changeKind == BatchAnnualChangeKind.unchanged)
      .length;
  late final int invalidCount = people
      .where((person) => person.changeKind == BatchAnnualChangeKind.invalid)
      .length;
  int get changedCount => createdCount + updatedCount;

  BatchAnnualChangePreview toPreview({
    required int offset,
    required int limit,
  }) {
    return BatchAnnualChangePreview(
      criteria: criteria,
      recordKind: recordKind,
      year: year,
      securityType: securityType,
      rows: [
        for (final person in people.skip(offset).take(limit))
          BatchAnnualChangePreviewRow(
            personId: person.personId,
            name: person.name,
            villageName: person.villageName,
            targetPerson: person.targetPerson,
            changeKind: person.changeKind,
            changes: List<BatchAnnualFieldChange>.unmodifiable(person.changes),
            error: person.error,
          ),
      ],
      matchedCount: matchedCount,
      createdCount: createdCount,
      updatedCount: updatedCount,
      unchangedCount: unchangedCount,
      invalidCount: invalidCount,
      targetFingerprint: targetFingerprint,
      impactFingerprint: impactFingerprint,
      rowOffset: offset,
    );
  }
}

class _PreparedAnnualChange {
  const _PreparedAnnualChange({
    required this.personId,
    required this.name,
    required this.villageName,
    required this.targetPerson,
    required this.changeKind,
    required this.beforeRow,
    required this.afterValues,
    required this.changes,
    required this.error,
  });

  final String personId;
  final String name;
  final String villageName;
  final AdvancedQueryPersonRow targetPerson;
  final BatchAnnualChangeKind changeKind;
  final Row? beforeRow;
  final Map<String, Object?> afterValues;
  final List<BatchAnnualFieldChange> changes;
  final String? error;
}

class _PreparedPersonChanges {
  _PreparedPersonChanges({
    required this.criteria,
    required this.mutations,
    required this.people,
    required this.targetFingerprint,
    required this.planFingerprint,
    required this.hasHighRiskChanges,
  });

  final AdvancedQueryCriteria criteria;
  final List<BatchPersonFieldMutation> mutations;
  final List<_PreparedPersonChange> people;
  final String targetFingerprint;
  final String planFingerprint;
  final bool hasHighRiskChanges;

  late final int matchedCount = people.length;
  late final int changedCount = people
      .where((person) => person.error == null && person.changes.isNotEmpty)
      .length;
  late final int unchangedCount = people
      .where((person) => person.error == null && person.changes.isEmpty)
      .length;
  late final int invalidCount = people
      .where((person) => person.error != null)
      .length;

  BatchPersonChangePreview toPreview({
    required int offset,
    required int limit,
  }) {
    return BatchPersonChangePreview(
      criteria: criteria,
      mutations: List<BatchPersonFieldMutation>.unmodifiable(mutations),
      rows: [
        for (final person in people.skip(offset).take(limit))
          BatchPersonChangePreviewRow(
            personId: person.personId,
            name: person.name,
            villageName: person.villageName,
            targetPerson: person.targetPerson,
            changes: List<BatchPersonFieldChange>.unmodifiable(person.changes),
            error: person.error,
          ),
      ],
      matchedCount: matchedCount,
      changedCount: changedCount,
      unchangedCount: unchangedCount,
      invalidCount: invalidCount,
      targetFingerprint: targetFingerprint,
      planFingerprint: planFingerprint,
      hasHighRiskChanges: hasHighRiskChanges,
      rowOffset: offset,
    );
  }
}

class _PreparedPersonChange {
  const _PreparedPersonChange({
    required this.personId,
    required this.name,
    required this.villageName,
    required this.targetPerson,
    required this.before,
    required this.after,
    required this.changes,
    this.error,
  });

  final String personId;
  final String name;
  final String villageName;
  final AdvancedQueryPersonRow targetPerson;
  final Map<String, Object?> before;
  final Map<String, Object?> after;
  final List<BatchPersonFieldChange> changes;
  final String? error;
}

class _BatchVillage {
  const _BatchVillage({
    required this.id,
    required this.townId,
    required this.name,
    required this.isActive,
  });

  final String id;
  final String townId;
  final String name;
  final bool isActive;
}

class _BatchAccess {
  const _BatchAccess({required this.isAdmin, required this.roleCodes});

  final bool isAdmin;
  final Set<String> roleCodes;
}

String? _blankToNull(String? value) {
  final trimmed = value?.trim();
  if (trimmed == null || trimmed.isEmpty) return null;
  return trimmed;
}

class BatchException implements Exception {
  const BatchException(this.message);

  final String message;

  @override
  String toString() => message;
}
