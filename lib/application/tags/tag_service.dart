import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sqlite3/sqlite3.dart';

import '../../app/session/package_session.dart';
import '../../core/ids/id_generator.dart';
import '../common/trace_recorder.dart';
import '../common/write_context.dart';
import 'tag_models.dart';

final tagServiceProvider = Provider<TagService>((ref) => TagService());

final activeTagsProvider = FutureProvider.autoDispose<List<TagItem>>((
  ref,
) async {
  final context = ref.watch(currentWriteContextProvider);
  if (context == null) return const <TagItem>[];
  return ref.watch(tagServiceProvider).listActiveTags(context);
});

final personTagAssignmentsProvider = FutureProvider.autoDispose
    .family<List<PersonTagAssignment>, String>((ref, personId) async {
      final context = ref.watch(currentWriteContextProvider);
      if (context == null) return const <PersonTagAssignment>[];
      return ref.watch(tagServiceProvider).listPersonTags(context, personId);
    });

class TagService {
  TagService({
    IdGenerator idGenerator = const IdGenerator(),
    TraceRecorder traceRecorder = const TraceRecorder(),
  }) : _idGenerator = idGenerator,
       _traceRecorder = traceRecorder;

  final IdGenerator _idGenerator;
  final TraceRecorder _traceRecorder;

  Future<List<TagItem>> listActiveTags(WriteContext context) async {
    final rows = context.database.raw.select('''
      SELECT *
      FROM tags
      WHERE status = 'active'
      ORDER BY category, name;
      ''');
    return [for (final row in rows) _tagFromRow(row)];
  }

  Future<List<PersonTagAssignment>> listPersonTags(
    WriteContext context,
    String personId,
  ) async {
    final database = context.database.raw;
    _requirePerson(database, personId);
    final rows = database.select(
      '''
      SELECT ta.id, ta.tag_id, ta.year, ta.assigned_at, ta.status,
             t.name, t.category, t.tag_type
      FROM tag_assignments ta
      JOIN tags t ON t.id = ta.tag_id
      WHERE ta.object_type = 'person'
        AND ta.object_id = ?
        AND ta.status = 'active'
        AND ta.removed_at IS NULL
        AND t.status = 'active'
      ORDER BY t.category, t.name, ta.year DESC;
      ''',
      [personId],
    );
    return [for (final row in rows) _assignmentFromRow(row)];
  }

  Future<String> createTag(WriteContext context, CreateTagInput input) async {
    _validateTagInput(input);
    final database = context.database.raw;
    final name = input.name.trim();
    final category = input.category.trim();
    final tagType = input.tagType.trim();

    final existing = _findTagByName(database, category: category, name: name);
    if (existing != null) {
      throw const TagException('标签已存在');
    }

    final tagId = _idGenerator.newId();
    final batchId = _traceRecorder.newBatchId();
    final now = DateTime.now().toUtc();
    final timestamp = now.toIso8601String();

    database.execute('BEGIN IMMEDIATE;');
    try {
      database.execute(
        '''
        INSERT INTO tags (
          id, name, category, tag_type, status, created_at, created_by,
          updated_at, updated_by, object_version
        ) VALUES (?, ?, ?, ?, 'active', ?, ?, ?, ?, 1);
        ''',
        [
          tagId,
          name,
          category,
          tagType,
          timestamp,
          context.userId,
          timestamp,
          context.userId,
        ],
      );
      _traceRecorder.recordChange(
        context: context,
        objectType: 'tag',
        objectId: tagId,
        operation: 'create',
        fieldChanges: {
          'after': _tagChangeJson(
            name: name,
            category: category,
            tagType: tagType,
            status: 'active',
            objectVersion: 1,
          ),
        },
        baseObjectVersion: 0,
        newObjectVersion: 1,
        batchId: batchId,
        action: 'tag.create',
        now: now,
      );
      database.execute('COMMIT;');
      return tagId;
    } catch (_) {
      database.execute('ROLLBACK;');
      rethrow;
    }
  }

  Future<String> assignTagToPerson(
    WriteContext context,
    AssignPersonTagInput input,
  ) async {
    _validateAssignmentInput(input);
    final database = context.database.raw;
    final person = _requirePerson(database, input.personId);
    final tag = _requireActiveTag(database, input.tagId);
    final existing = _findPersonTagAssignment(
      database,
      personId: input.personId,
      tagId: input.tagId,
      year: input.year,
    );
    if (existing != null &&
        existing['status'] == 'active' &&
        existing['removed_at'] == null) {
      return existing['id'] as String;
    }

    final assignmentId = existing == null
        ? _idGenerator.newId()
        : existing['id'] as String;
    final batchId = _traceRecorder.newBatchId();
    final now = DateTime.now().toUtc();
    final timestamp = now.toIso8601String();

    database.execute('BEGIN IMMEDIATE;');
    try {
      if (existing == null) {
        database.execute(
          '''
          INSERT INTO tag_assignments (
            id, tag_id, object_type, object_id, year, assigned_at, removed_at,
            status, created_by, batch_id
          ) VALUES (?, ?, 'person', ?, ?, ?, NULL, 'active', ?, ?);
          ''',
          [
            assignmentId,
            input.tagId,
            input.personId,
            input.year,
            timestamp,
            context.userId,
            batchId,
          ],
        );
      } else {
        database.execute(
          '''
          UPDATE tag_assignments
          SET assigned_at = ?, removed_at = NULL, status = 'active',
              created_by = ?, batch_id = ?
          WHERE id = ?;
          ''',
          [timestamp, context.userId, batchId, assignmentId],
        );
      }

      _traceRecorder.recordChange(
        context: context,
        objectType: 'tag_assignment',
        objectId: assignmentId,
        operation: existing == null ? 'create' : 'update',
        fieldChanges: {
          if (existing != null) 'before': _rowChangeJson(existing),
          'after': _assignmentChangeJson(
            tagId: input.tagId,
            tagName: tag['name'] as String,
            category: tag['category'] as String,
            personId: input.personId,
            personName: person['name'] as String,
            year: input.year,
            status: 'active',
            assignedAt: timestamp,
          ),
        },
        baseObjectVersion: existing == null ? 0 : 1,
        newObjectVersion: existing == null ? 1 : 2,
        batchId: batchId,
        action: existing == null ? 'tag.person.assign' : 'tag.person.restore',
        now: now,
      );
      database.execute('COMMIT;');
      return assignmentId;
    } catch (_) {
      database.execute('ROLLBACK;');
      rethrow;
    }
  }

  Future<void> removePersonTag(
    WriteContext context, {
    required String assignmentId,
  }) async {
    final database = context.database.raw;
    final before = _requireActivePersonTagAssignment(database, assignmentId);
    final batchId = _traceRecorder.newBatchId();
    final now = DateTime.now().toUtc();
    final timestamp = now.toIso8601String();

    database.execute('BEGIN IMMEDIATE;');
    try {
      database.execute(
        '''
        UPDATE tag_assignments
        SET status = 'removed', removed_at = ?, batch_id = ?
        WHERE id = ?;
        ''',
        [timestamp, batchId, assignmentId],
      );
      _traceRecorder.recordChange(
        context: context,
        objectType: 'tag_assignment',
        objectId: assignmentId,
        operation: 'delete',
        fieldChanges: {
          'before': _rowChangeJson(before),
          'after': {'status': 'removed', 'removed_at': timestamp},
        },
        baseObjectVersion: 1,
        newObjectVersion: 2,
        batchId: batchId,
        action: 'tag.person.remove',
        now: now,
      );
      database.execute('COMMIT;');
    } catch (_) {
      database.execute('ROLLBACK;');
      rethrow;
    }
  }

  void _validateTagInput(CreateTagInput input) {
    if (_blankToNull(input.name) == null) {
      throw const TagException('标签名称不能为空');
    }
    if (_blankToNull(input.category) == null) {
      throw const TagException('标签分类不能为空');
    }
    if (_blankToNull(input.tagType) == null) {
      throw const TagException('标签类型不能为空');
    }
  }

  void _validateAssignmentInput(AssignPersonTagInput input) {
    if (_blankToNull(input.personId) == null) {
      throw const TagException('人员不能为空');
    }
    if (_blankToNull(input.tagId) == null) {
      throw const TagException('标签不能为空');
    }
    final year = input.year;
    if (year != null && (year < 1900 || year > 2100)) {
      throw const TagException('标签年度必须在 1900 到 2100 之间');
    }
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
      throw const TagException('人员不存在或已删除');
    }
    return rows.first;
  }

  Row _requireActiveTag(Database database, String tagId) {
    final rows = database.select(
      '''
      SELECT *
      FROM tags
      WHERE id = ? AND status = 'active'
      LIMIT 1;
      ''',
      [tagId],
    );
    if (rows.isEmpty) {
      throw const TagException('标签不存在或已停用');
    }
    return rows.first;
  }

  Row? _findTagByName(
    Database database, {
    required String category,
    required String name,
  }) {
    final rows = database.select(
      '''
      SELECT *
      FROM tags
      WHERE category = ? AND name = ?
      LIMIT 1;
      ''',
      [category, name],
    );
    return rows.isEmpty ? null : rows.first;
  }

  Row? _findPersonTagAssignment(
    Database database, {
    required String personId,
    required String tagId,
    required int? year,
  }) {
    final rows = year == null
        ? database.select(
            '''
            SELECT *
            FROM tag_assignments
            WHERE tag_id = ?
              AND object_type = 'person'
              AND object_id = ?
              AND year IS NULL
            LIMIT 1;
            ''',
            [tagId, personId],
          )
        : database.select(
            '''
            SELECT *
            FROM tag_assignments
            WHERE tag_id = ?
              AND object_type = 'person'
              AND object_id = ?
              AND year = ?
            LIMIT 1;
            ''',
            [tagId, personId, year],
          );
    return rows.isEmpty ? null : rows.first;
  }

  Row _requireActivePersonTagAssignment(
    Database database,
    String assignmentId,
  ) {
    final rows = database.select(
      '''
      SELECT ta.*, t.name AS tag_name, t.category, p.name AS person_name
      FROM tag_assignments ta
      JOIN tags t ON t.id = ta.tag_id
      JOIN persons p ON p.id = ta.object_id
      WHERE ta.id = ?
        AND ta.object_type = 'person'
        AND ta.status = 'active'
        AND ta.removed_at IS NULL
        AND p.status <> 'deleted'
      LIMIT 1;
      ''',
      [assignmentId],
    );
    if (rows.isEmpty) {
      throw const TagException('人员标签不存在或已移除');
    }
    return rows.first;
  }

  TagItem _tagFromRow(Row row) {
    return TagItem(
      id: row['id'] as String,
      name: row['name'] as String,
      category: row['category'] as String,
      tagType: row['tag_type'] as String,
      status: row['status'] as String,
      createdAt: DateTime.parse(row['created_at'] as String),
      updatedAt: DateTime.parse(row['updated_at'] as String),
      objectVersion: row['object_version'] as int,
    );
  }

  PersonTagAssignment _assignmentFromRow(Row row) {
    return PersonTagAssignment(
      id: row['id'] as String,
      tagId: row['tag_id'] as String,
      name: row['name'] as String,
      category: row['category'] as String,
      tagType: row['tag_type'] as String,
      status: row['status'] as String,
      assignedAt: DateTime.parse(row['assigned_at'] as String),
      year: row['year'] as int?,
    );
  }

  Map<String, Object?> _tagChangeJson({
    required String name,
    required String category,
    required String tagType,
    required String status,
    required int objectVersion,
  }) {
    return {
      'name': name,
      'category': category,
      'tag_type': tagType,
      'status': status,
      'object_version': objectVersion,
    };
  }

  Map<String, Object?> _assignmentChangeJson({
    required String tagId,
    required String tagName,
    required String category,
    required String personId,
    required String personName,
    required int? year,
    required String status,
    required String assignedAt,
  }) {
    return {
      'tag_id': tagId,
      'tag_name': tagName,
      'category': category,
      'object_type': 'person',
      'person_id': personId,
      'person_name': personName,
      'year': year,
      'status': status,
      'assigned_at': assignedAt,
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
}

class TagException implements Exception {
  const TagException(this.message);

  final String message;

  @override
  String toString() => message;
}
