import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:population_workbench/application/common/write_context.dart';
import 'package:population_workbench/application/people/person_models.dart';
import 'package:population_workbench/application/people/people_service.dart';
import 'package:population_workbench/application/tags/tag_models.dart';
import 'package:population_workbench/application/tags/tag_service.dart';
import 'package:population_workbench/core/security/password_crypto.dart';
import 'package:population_workbench/data/package/data_package_store.dart';

void main() {
  test('tag service assigns and removes person tags with tracing', () async {
    final directory = await Directory.systemTemp.createTemp(
      'population_tag_test_',
    );
    addTearDown(() {
      if (directory.existsSync()) {
        directory.deleteSync(recursive: true);
      }
    });

    final store = DataPackageStore(
      passwordCrypto: PasswordCrypto(iterations: 1000),
    );
    final metadata = await store.createPackage(
      CreateDataPackageRequest(
        parentDirectory: directory,
        packageName: '塘河镇人口库',
        townName: '塘河镇',
        adminUsername: 'admin',
        adminDisplayName: '管理员',
        adminPassword: 'password123',
      ),
    );
    final authenticated = await store.authenticate(
      metadata: metadata,
      username: 'admin',
      password: 'password123',
    );
    addTearDown(() => store.closeAuthenticatedPackage(authenticated));

    final context = WriteContext(
      database: authenticated.database,
      replicaId: authenticated.metadata.manifest.localReplicaId,
      userId: authenticated.user.id,
      hmacKey: authenticated.databaseKey,
    );
    final peopleService = PeopleService();
    final tagService = TagService();

    final villages = await peopleService.listVillages(context);
    final personId = await peopleService.createPerson(
      context,
      CreatePersonInput(name: '赵秀兰', gender: '女', villageId: villages.first.id),
    );

    final tagId = await tagService.createTag(
      context,
      const CreateTagInput(name: '低保关注', category: '保障标签'),
    );
    final tags = await tagService.listActiveTags(context);
    expect(tags.single.name, '低保关注');

    final assignmentId = await tagService.assignTagToPerson(
      context,
      AssignPersonTagInput(personId: personId, tagId: tagId),
    );
    final duplicateAssignmentId = await tagService.assignTagToPerson(
      context,
      AssignPersonTagInput(personId: personId, tagId: tagId),
    );
    expect(duplicateAssignmentId, assignmentId);

    final assignments = await tagService.listPersonTags(context, personId);
    expect(assignments.single.name, '低保关注');
    expect(assignments.single.category, '保障标签');

    await tagService.removePersonTag(context, assignmentId: assignmentId);
    expect(await tagService.listPersonTags(context, personId), isEmpty);

    final raw = authenticated.database.raw;
    final events = raw.select('''
      SELECT object_type, operation
      FROM change_events
      WHERE object_type IN ('tag', 'tag_assignment')
      ORDER BY sequence_no;
      ''');
    expect(
      [for (final row in events) '${row['object_type']}:${row['operation']}'],
      ['tag:create', 'tag_assignment:create', 'tag_assignment:delete'],
    );

    final auditCount =
        raw.select('''
                  SELECT COUNT(*) AS count
                  FROM audit_logs
                  WHERE object_type IN ('tag', 'tag_assignment');
                  ''').single['count']
            as int;
    expect(auditCount, 3);
  });
}
