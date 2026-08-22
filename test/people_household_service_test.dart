import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:population_workbench/application/common/write_context.dart';
import 'package:population_workbench/application/households/household_models.dart';
import 'package:population_workbench/application/households/household_service.dart';
import 'package:population_workbench/application/people/person_models.dart';
import 'package:population_workbench/application/people/people_service.dart';
import 'package:population_workbench/application/tags/tag_models.dart';
import 'package:population_workbench/application/tags/tag_service.dart';
import 'package:population_workbench/core/security/password_crypto.dart';
import 'package:population_workbench/data/package/data_package_store.dart';

void main() {
  test('people and household services write business data and trace logs', () async {
    final directory = await Directory.systemTemp.createTemp(
      'population_business_test_',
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
    final householdService = HouseholdService();

    final villages = await peopleService.listVillages(context);
    expect(villages.length, 4);

    final personId = await peopleService.createPerson(
      context,
      CreatePersonInput(
        name: '张兰英',
        gender: '女',
        villageId: villages.first.id,
        formerName: '张英',
        idCardNo: '110101199001011234',
        birthDate: '1990-01-01',
        ethnicity: '汉族',
        politicalStatus: '群众',
        registeredAddress: '东桥村一组',
        currentAddress: '东桥村一组',
        contactPhone: '13800000001',
        residenceStatus: 'resident_village',
        employmentStatus: 'farming',
      ),
    );
    await expectLater(
      peopleService.createPerson(
        context,
        CreatePersonInput(
          name: '重复人员',
          gender: '女',
          villageId: villages.first.id,
          idCardNo: '110101199001011234',
        ),
      ),
      throwsA(isA<PeopleException>()),
    );

    await peopleService.updatePerson(
      context,
      UpdatePersonInput(
        personId: personId,
        name: '张兰英',
        gender: '女',
        villageId: villages.first.id,
        populationStatus: '死亡',
        formerName: '张英',
        idCardNo: '110101199001011234',
        birthDate: '1990-01-01',
        ethnicity: '汉族',
        politicalStatus: '群众',
        registeredAddress: '东桥村一组',
        currentAddress: '东桥村二组',
        contactPhone: '13800000002',
        residenceStatus: 'long_term_out',
        employmentStatus: 'migrant_work',
        remark: '已核验',
      ),
    );

    final householdId = await householdService.createHousehold(
      context,
      CreateHouseholdInput(
        householdNo: 'DQV001',
        villageId: villages.first.id,
        registeredAddress: '东桥村二组',
        currentAddress: '东桥村二组',
        headPersonId: personId,
      ),
    );

    final person = await peopleService.getPerson(context, personId);
    expect(person?.householdId, householdId);
    expect(person?.isHouseholdHead, isTrue);
    expect(person?.currentAddress, '东桥村二组');
    expect(person?.formerName, '张英');
    expect(person?.ethnicity, '汉族');
    expect(person?.politicalStatus, '群众');
    expect(person?.populationStatus, '死亡');
    expect(person?.contactPhone, '13800000002');
    expect(person?.residenceStatus, 'long_term_out');
    expect(person?.employmentStatus, 'migrant_work');

    final filteredPeople = await peopleService.listPeople(
      context,
      const PeopleListQuery(
        residenceStatus: 'long_term_out',
        employmentStatus: 'migrant_work',
      ),
    );
    expect(filteredPeople.total, 1);
    expect(filteredPeople.items.single.contactPhone, '13800000002');

    final households = await householdService.listHouseholds(context);
    expect(households.single.householdNo, 'DQV001');
    expect(households.single.memberCount, 1);
    expect(households.single.headName, '张兰英');

    final raw = authenticated.database.raw;
    final personRow = raw
        .select(
          '''
      SELECT id_card_no, id_card_hmac, contact_phone, residence_status,
             employment_status
      FROM persons
      WHERE id = ?;
      ''',
          [personId],
        )
        .single;
    expect(personRow['id_card_no'], '110101199001011234');
    expect(personRow['id_card_hmac'], isNotNull);
    expect(personRow['id_card_hmac'], isNot(personRow['id_card_no']));
    expect(personRow['contact_phone'], '13800000002');
    expect(personRow['residence_status'], 'long_term_out');
    expect(personRow['employment_status'], 'migrant_work');

    final changeEvents = raw.select(
      'SELECT sequence_no, object_type, operation FROM change_events ORDER BY sequence_no;',
    );
    expect([for (final row in changeEvents) row['sequence_no']], [1, 2, 3, 4]);
    expect(
      [for (final row in changeEvents) row['object_type']],
      ['person', 'person', 'household', 'household_membership'],
    );

    final businessAuditCount =
        raw
                .select(
                  "SELECT COUNT(*) AS count FROM audit_logs WHERE log_type = 'business';",
                )
                .single['count']
            as int;
    expect(businessAuditCount, 4);

    final statusEvents = raw.select(
      'SELECT old_status, new_status FROM person_status_events WHERE person_id = ?;',
      [personId],
    );
    expect(statusEvents.single['old_status'], 'normal');
    expect(statusEvents.single['new_status'], '死亡');

    await expectLater(
      householdService.addMember(
        context,
        AddHouseholdMemberInput(
          householdId: householdId,
          personId: personId,
          relationToHead: '户主',
        ),
      ),
      throwsA(isA<HouseholdException>()),
    );
  });

  test('people list query paginates and filters rows', () async {
    final directory = await Directory.systemTemp.createTemp(
      'population_people_list_test_',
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
    final householdService = HouseholdService();
    final tagService = TagService();
    final villages = await peopleService.listVillages(context);
    final firstVillage = villages.first;
    final secondVillage = villages[1];
    final currentYear = DateTime.now().year;

    final headPersonId = await peopleService.createPerson(
      context,
      CreatePersonInput(
        name: '周建华',
        gender: '男',
        villageId: firstVillage.id,
        idCardNo: '110101197001011111',
        birthDate: '${currentYear - 60}-01-01',
      ),
    );
    final taggedPersonId = await peopleService.createPerson(
      context,
      CreatePersonInput(
        name: '吴桂英',
        gender: '女',
        villageId: firstVillage.id,
        idCardNo: '110101197501012222',
        birthDate: '${currentYear - 40}-01-01',
      ),
    );
    await peopleService.createPerson(
      context,
      CreatePersonInput(
        name: '郑明',
        gender: '男',
        villageId: secondVillage.id,
        populationStatus: '迁出',
        idCardNo: '110101198001013333',
        birthDate: '${currentYear - 20}-01-01',
      ),
    );
    final tagId = await tagService.createTag(
      context,
      const CreateTagInput(name: '重点走访', category: '服务标签'),
    );
    await tagService.assignTagToPerson(
      context,
      AssignPersonTagInput(personId: taggedPersonId, tagId: tagId),
    );
    await householdService.createHousehold(
      context,
      CreateHouseholdInput(
        householdNo: 'DQV001',
        villageId: firstVillage.id,
        headPersonId: headPersonId,
      ),
    );

    final firstPage = await peopleService.listPeople(
      context,
      const PeopleListQuery(page: 1, pageSize: 2),
    );
    expect(firstPage.total, 3);
    expect(firstPage.items.length, 2);
    expect(firstPage.totalPages, 2);
    expect(firstPage.hasNextPage, isTrue);

    final secondPage = await peopleService.listPeople(
      context,
      const PeopleListQuery(page: 2, pageSize: 2),
    );
    expect(secondPage.items.length, 1);
    expect(secondPage.hasPreviousPage, isTrue);

    final keywordResult = await peopleService.listPeople(
      context,
      const PeopleListQuery(keyword: '桂英'),
    );
    expect(keywordResult.items.single.name, '吴桂英');

    final villageResult = await peopleService.listPeople(
      context,
      PeopleListQuery(villageId: firstVillage.id),
    );
    expect(villageResult.total, 2);

    final statusResult = await peopleService.listPeople(
      context,
      const PeopleListQuery(populationStatus: '迁出'),
    );
    expect(statusResult.items.single.name, '郑明');

    final ageAndGenderResult = await peopleService.listPeople(
      context,
      const PeopleListQuery(gender: '女', minAge: 35, maxAge: 45),
    );
    expect(ageAndGenderResult.items.single.name, '吴桂英');
    expect(ageAndGenderResult.items.single.birthDate, isNotNull);

    final tagResult = await peopleService.listPeople(
      context,
      PeopleListQuery(tagIds: {tagId}),
    );
    expect(tagResult.items.single.name, '吴桂英');
    expect(tagResult.items.single.tagSummary, '重点走访');

    final withoutHouseholdResult = await peopleService.listPeople(
      context,
      const PeopleListQuery(withoutHouseholdOnly: true),
    );
    expect(withoutHouseholdResult.total, 2);
    expect(
      withoutHouseholdResult.items.every(
        (person) => person.householdNo == null,
      ),
      isTrue,
    );
  });
}
