import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:sqlite3/sqlite3.dart';

import '../../core/ids/id_generator.dart';
import 'write_context.dart';

class TraceRecorder {
  const TraceRecorder({IdGenerator idGenerator = const IdGenerator()})
    : _idGenerator = idGenerator;

  final IdGenerator _idGenerator;

  String newBatchId() => _idGenerator.newId();

  void recordChange({
    required WriteContext context,
    required String objectType,
    required String objectId,
    required String operation,
    required Map<String, Object?> fieldChanges,
    required int baseObjectVersion,
    required int newObjectVersion,
    required String batchId,
    required String action,
    required DateTime now,
  }) {
    final database = context.database.raw;
    final sequenceNo = _nextSequenceNo(database, context.replicaId, now);
    final changeId = _idGenerator.newId();
    final timestamp = now.toIso8601String();
    final fieldChangesJson = jsonEncode(fieldChanges);
    final deviceInfoJson = jsonEncode({
      'platform': 'desktop',
      'client': 'population_workbench',
    });

    database.execute(
      '''
      INSERT INTO change_events (
        change_id, replica_id, sequence_no, object_type, object_id, operation,
        event_origin, field_changes_json, base_object_version,
        new_object_version, batch_id, actor, device_info_json, created_at
      ) VALUES (?, ?, ?, ?, ?, ?, 'local_edit', ?, ?, ?, ?, ?, ?, ?);
      ''',
      [
        changeId,
        context.replicaId,
        sequenceNo,
        objectType,
        objectId,
        operation,
        fieldChangesJson,
        baseObjectVersion,
        newObjectVersion,
        batchId,
        context.userId,
        deviceInfoJson,
        timestamp,
      ],
    );

    recordAudit(
      context: context,
      logType: 'business',
      objectType: objectType,
      objectId: objectId,
      action: action,
      detail: {
        'change_id': changeId,
        'batch_id': batchId,
        'operation': operation,
        'field_changes': fieldChanges,
      },
      now: now,
    );
  }

  void recordAudit({
    required WriteContext context,
    required String logType,
    required String? objectType,
    required String? objectId,
    required String action,
    required Map<String, Object?> detail,
    required DateTime now,
  }) {
    final database = context.database.raw;
    final timestamp = now.toIso8601String();
    final detailJson = jsonEncode(detail);
    final previousRows = database.select('''
	      SELECT sequence_no, log_hash
	      FROM audit_logs
	      ORDER BY sequence_no DESC
	      LIMIT 1;
	      ''');
    final previousHash = previousRows.isEmpty
        ? ''
        : previousRows.first['log_hash'] as String;
    final sequenceNo = previousRows.isEmpty
        ? 1
        : (previousRows.first['sequence_no'] as int) + 1;
    final logHash = Hmac(sha256, context.hmacKey).convert(
      utf8.encode(
        '$previousHash|${context.userId}|$objectType|$objectId|$action|$detailJson|$timestamp',
      ),
    );

    database.execute(
      '''
	      INSERT INTO audit_logs (
	        id, log_type, user_id, object_type, object_id, action, detail_json,
	        previous_hash, log_hash, created_at, sequence_no
	      ) VALUES (?, ?, ?, NULLIF(?, ''), NULLIF(?, ''), ?, ?, NULLIF(?, ''), ?, ?, ?);
	      ''',
      [
        _idGenerator.newId(),
        logType,
        context.userId,
        objectType ?? '',
        objectId ?? '',
        action,
        detailJson,
        previousHash,
        logHash.toString(),
        timestamp,
        sequenceNo,
      ],
    );
  }

  int _nextSequenceNo(Database database, String replicaId, DateTime now) {
    final rows = database.select(
      '''
      SELECT next_sequence_no
      FROM replica_sequence_counters
      WHERE replica_id = ?
      LIMIT 1;
      ''',
      [replicaId],
    );

    final sequenceNo = rows.isEmpty ? 1 : rows.first['next_sequence_no'] as int;
    if (rows.isEmpty) {
      database.execute(
        '''
        INSERT INTO replica_sequence_counters (
          replica_id, next_sequence_no, updated_at
        ) VALUES (?, ?, ?);
        ''',
        [replicaId, sequenceNo + 1, now.toIso8601String()],
      );
    } else {
      database.execute(
        '''
        UPDATE replica_sequence_counters
        SET next_sequence_no = ?, updated_at = ?
        WHERE replica_id = ?;
        ''',
        [sequenceNo + 1, now.toIso8601String(), replicaId],
      );
    }

    return sequenceNo;
  }
}
