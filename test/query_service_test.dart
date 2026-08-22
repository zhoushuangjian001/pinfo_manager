import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:population_workbench/application/annual/annual_models.dart';
import 'package:population_workbench/application/annual/annual_service.dart';
import 'package:population_workbench/application/common/write_context.dart';
import 'package:population_workbench/application/households/household_models.dart';
import 'package:population_workbench/application/households/household_service.dart';
import 'package:population_workbench/application/people/person_models.dart';
import 'package:population_workbench/application/people/people_service.dart';
import 'package:population_workbench/application/query/query_models.dart';
import 'package:population_workbench/application/query/query_service.dart';
import 'package:population_workbench/application/tags/tag_models.dart';
import 'package:population_workbench/application/tags/tag_service.dart';
import 'package:population_workbench/core/security/password_crypto.dart';
import 'package:population_workbench/data/package/data_package_store.dart';

void main() {
  test(
    'advanced query combines person, household, annual, and issue filters',
    () async {
      final directory = await Directory.systemTemp.createTemp(
        'population_query_test_',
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
      final annualService = AnnualService();
      final tagService = TagService();
      const queryService = AdvancedQueryService();

      final villages = await peopleService.listVillages(context);
      final firstVillage = villages.first;
      final secondVillage = villages[1];

      final headPersonId = await peopleService.createPerson(
        context,
        CreatePersonInput(
          name: '周建华',
          gender: '男',
          villageId: firstVillage.id,
          idCardNo: '110101197001011111',
        ),
      );
      await householdService.createHousehold(
        context,
        CreateHouseholdInput(
          householdNo: 'DQV001',
          villageId: firstVillage.id,
          headPersonId: headPersonId,
        ),
      );

      final unpaidNoHouseholdPersonId = await peopleService.createPerson(
        context,
        CreatePersonInput(name: '吴桂英', gender: '女', villageId: firstVillage.id),
      );
      await annualService.upsertMedicalRecord(
        context,
        UpsertMedicalRecordInput(
          personId: unpaidNoHouseholdPersonId,
          year: 2026,
          status: 'unpaid',
        ),
      );
      final focusTagId = await tagService.createTag(
        context,
        const CreateTagInput(name: '重点随访', category: '服务标签'),
      );
      await tagService.assignTagToPerson(
        context,
        AssignPersonTagInput(
          personId: unpaidNoHouseholdPersonId,
          tagId: focusTagId,
        ),
      );

      final noHeadMemberId = await peopleService.createPerson(
        context,
        CreatePersonInput(
          name: '郑明',
          gender: '男',
          villageId: firstVillage.id,
          idCardNo: '110101198001012222',
        ),
      );
      final noHeadHouseholdId = await householdService.createHousehold(
        context,
        CreateHouseholdInput(householdNo: 'DQV002', villageId: firstVillage.id),
      );
      await householdService.addMember(
        context,
        AddHouseholdMemberInput(
          householdId: noHeadHouseholdId,
          personId: noHeadMemberId,
          relationToHead: '成员',
        ),
      );

      final deceasedPersonId = await peopleService.createPerson(
        context,
        CreatePersonInput(
          name: '王德发',
          gender: '男',
          villageId: secondVillage.id,
          idCardNo: '110101196001013333',
        ),
      );
      authenticated.database.raw.execute(
        "UPDATE persons SET population_status = '死亡' WHERE id = ?;",
        [deceasedPersonId],
      );
      await annualService.upsertMedicalRecord(
        context,
        UpsertMedicalRecordInput(
          personId: deceasedPersonId,
          year: 2026,
          status: 'paid',
        ),
      );
      await annualService.upsertSocialSecurityRecord(
        context,
        UpsertSocialSecurityRecordInput(
          personId: deceasedPersonId,
          year: 2026,
          securityType: AnnualRecordOptions.defaultSecurityType,
          status: 'active',
        ),
      );

      final unpaidMedical = await queryService.searchPeople(
        context,
        const AdvancedQueryCriteria(year: 2026, medicalStatus: 'unpaid'),
      );
      expect(unpaidMedical.rows.map((row) => row.personId), [
        unpaidNoHouseholdPersonId,
      ]);
      expect(unpaidMedical.queryJson['medical_status'], 'unpaid');

      final missingIdWithoutHousehold = await queryService.searchPeople(
        context,
        const AdvancedQueryCriteria(
          year: 2026,
          householdFilter: HouseholdFilter.notInHousehold,
          issueCodes: {QueryIssueOptions.missingIdCard},
        ),
      );
      expect(
        missingIdWithoutHousehold.rows.single.personId,
        unpaidNoHouseholdPersonId,
      );
      expect(
        missingIdWithoutHousehold.rows.single.matchedIssueCodes,
        contains(QueryIssueOptions.personWithoutHousehold),
      );

      final taggedPeople = await queryService.searchPeople(
        context,
        AdvancedQueryCriteria(year: 2026, tagIds: {focusTagId}),
      );
      expect(taggedPeople.rows.map((row) => row.personId), [
        unpaidNoHouseholdPersonId,
      ]);
      expect(taggedPeople.rows.single.tagSummary, contains('重点随访'));
      expect(taggedPeople.queryJson['tag_ids'], [focusTagId]);

      final secondVillageActiveSocial = await queryService.searchPeople(
        context,
        AdvancedQueryCriteria(
          year: 2026,
          villageId: secondVillage.id,
          socialStatus: 'active',
        ),
      );
      expect(secondVillageActiveSocial.rows.single.personId, deceasedPersonId);

      final deceasedWithInsurance = await queryService.searchPeople(
        context,
        const AdvancedQueryCriteria(
          year: 2026,
          issueCodes: {QueryIssueOptions.deceasedWithActiveInsurance},
        ),
      );
      expect(deceasedWithInsurance.rows.single.personId, deceasedPersonId);
      expect(
        deceasedWithInsurance.rows.single.matchedIssueCodes,
        contains(QueryIssueOptions.deceasedWithActiveInsurance),
      );

      final householdWithoutHead = await queryService.searchPeople(
        context,
        const AdvancedQueryCriteria(
          year: 2026,
          issueCodes: {QueryIssueOptions.householdWithoutHead},
        ),
      );
      expect(householdWithoutHead.rows.single.personId, noHeadMemberId);
      expect(householdWithoutHead.rows.single.householdNo, 'DQV002');
    },
  );
}
