import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:population_workbench/application/annual/annual_models.dart';
import 'package:population_workbench/application/annual/annual_service.dart';
import 'package:population_workbench/application/common/write_context.dart';
import 'package:population_workbench/application/dashboard/dashboard_models.dart';
import 'package:population_workbench/application/dashboard/dashboard_service.dart';
import 'package:population_workbench/application/households/household_models.dart';
import 'package:population_workbench/application/households/household_service.dart';
import 'package:population_workbench/application/people/person_models.dart';
import 'package:population_workbench/application/people/people_service.dart';
import 'package:population_workbench/core/security/password_crypto.dart';
import 'package:population_workbench/data/package/data_package_store.dart';

void main() {
  test('dashboard service aggregates town and village statistics', () async {
    final directory = await Directory.systemTemp.createTemp(
      'population_dashboard_test_',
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
    const dashboardService = DashboardService();

    final villages = await peopleService.listVillages(context);
    final firstVillage = villages.first;
    final secondVillage = villages[1];

    final firstPersonId = await peopleService.createPerson(
      context,
      CreatePersonInput(
        name: '赵建军',
        gender: '男',
        villageId: firstVillage.id,
        idCardNo: '110101197001011111',
        birthDate: '1950-01-01',
        residenceStatus: 'resident_village',
        employmentStatus: 'retired',
        educationLevel: 'primary',
        schoolStatus: 'not_applicable',
        maritalStatus: 'widowed',
        workAbilityStatus: 'unable',
        receivesDibao: true,
        disabilityLevel: 'level_2',
        disabilityType: 'physical',
        hasDisabilityCaregiver: true,
        hasSeriousIllness: true,
      ),
    );
    final secondPersonId = await peopleService.createPerson(
      context,
      CreatePersonInput(
        name: '钱秀芳',
        gender: '女',
        villageId: firstVillage.id,
        idCardNo: '110101199005013333',
        birthDate: '1990-05-01',
        residenceStatus: 'resident_village',
        employmentStatus: 'farming',
        educationLevel: 'college',
        schoolStatus: 'graduated',
        maritalStatus: 'married',
        workAbilityStatus: 'able',
        laborSkillType: 'driver',
        isReturnEntrepreneur: true,
        isNewProfessionalFarmer: true,
      ),
    );
    final thirdPersonId = await peopleService.createPerson(
      context,
      CreatePersonInput(
        name: '孙明',
        gender: '男',
        villageId: secondVillage.id,
        idCardNo: '110101198001012222',
        birthDate: '1980-01-01',
        residenceStatus: 'long_term_out',
        employmentStatus: 'migrant_work',
      ),
    );
    await peopleService.createPerson(
      context,
      CreatePersonInput(
        name: '李小雨',
        gender: '女',
        villageId: firstVillage.id,
        idCardNo: '110101201509014444',
        birthDate: '2015-09-01',
        residenceStatus: 'resident_village',
        employmentStatus: 'student',
        educationLevel: 'primary',
        schoolStatus: 'in_school',
        schoolStage: 'primary',
        maritalStatus: 'unmarried',
        workAbilityStatus: 'unable',
        isLeftBehindChild: true,
      ),
    );
    await peopleService.createPerson(
      context,
      CreatePersonInput(
        name: '周新生',
        gender: '男',
        villageId: firstVillage.id,
        idCardNo: '110101202603015555',
        birthDate: '2026-03-01',
        residenceStatus: 'resident_village',
        educationLevel: 'no_school',
        schoolStatus: 'not_applicable',
        maritalStatus: 'unmarried',
        workAbilityStatus: 'unable',
      ),
    );
    await peopleService.createPerson(
      context,
      CreatePersonInput(
        name: '吴寿年',
        gender: '男',
        villageId: firstVillage.id,
        idCardNo: '110101194001016666',
        birthDate: '1940-01-01',
        populationStatus: '死亡',
        residenceStatus: 'resident_village',
        employmentStatus: 'retired',
        educationLevel: 'primary',
        schoolStatus: 'not_applicable',
        maritalStatus: 'widowed',
        deathDate: '2026-06-02',
        workAbilityStatus: 'unable',
      ),
    );

    await householdService.createHousehold(
      context,
      CreateHouseholdInput(
        householdNo: 'DQV001',
        villageId: firstVillage.id,
        headPersonId: firstPersonId,
      ),
    );

    await annualService.upsertMedicalRecord(
      context,
      UpsertMedicalRecordInput(
        personId: firstPersonId,
        year: 2026,
        status: 'paid',
        amountCents: 38000,
      ),
    );
    await annualService.upsertMedicalRecord(
      context,
      UpsertMedicalRecordInput(
        personId: secondPersonId,
        year: 2026,
        status: 'pending',
      ),
    );
    await annualService.upsertSocialSecurityRecord(
      context,
      UpsertSocialSecurityRecordInput(
        personId: firstPersonId,
        year: 2026,
        securityType: AnnualRecordOptions.defaultSecurityType,
        status: 'active',
      ),
    );
    await annualService.upsertSocialSecurityRecord(
      context,
      UpsertSocialSecurityRecordInput(
        personId: thirdPersonId,
        year: 2026,
        securityType: AnnualRecordOptions.defaultSecurityType,
        status: 'unpaid',
      ),
    );

    final town = await dashboardService.getTownDashboard(
      context,
      const DashboardFilter(year: 2026),
    );
    expect(town.townName, '塘河镇');
    expect(town.villageCount, 4);
    expect(town.totalPeople, 6);
    expect(town.residentPeople, 4);
    expect(town.householdCount, 1);
    expect(town.medicalPaidCount, 1);
    expect(town.medicalUnfinishedCount, 5);
    expect(town.medicalSettledCount, 1);
    expect(town.socialCoveredCount, 1);
    expect(town.socialUncoveredCount, 5);
    expect(town.elderlyPeopleCount, 1);
    expect(town.outboundPeopleCount, 1);
    expect(town.activeWorkerCount, 1);
    expect(town.ageStructure.workingAge15To59Count, 1);
    expect(town.ageStructure.elderly60PlusCount, 1);
    expect(town.ageStructure.elderly65PlusCount, 1);
    expect(town.ageStructure.elderly80PlusCount, 0);
    expect(
      town.ageStructure.segments.map((item) => item.code),
      orderedEquals([
        'age_0_6',
        'age_7_14',
        'age_15_35',
        'age_36_59',
        'age_60_plus',
      ]),
    );
    expect(
      town.ageStructure.segments
          .firstWhere((item) => item.code == 'age_0_6')
          .count,
      1,
    );
    expect(
      town.ageStructure.segments
          .firstWhere((item) => item.code == 'age_7_14')
          .count,
      1,
    );
    expect(
      town.ageStructure.segments
          .firstWhere((item) => item.code == 'age_15_35')
          .count,
      0,
    );
    expect(
      town.ageStructure.segments
          .firstWhere((item) => item.code == 'age_36_59')
          .count,
      1,
    );
    expect(
      _metric(town.ageStructure.metrics, 'working_age_15_59_ratio').numerator,
      1,
    );
    expect(
      _metric(town.ageStructure.metrics, 'working_age_15_59_ratio').denominator,
      4,
    );
    expect(town.education.studentCount, 1);
    expect(town.education.compulsoryAgeChildrenCount, 1);
    expect(town.education.enrolledCompulsoryAgeChildrenCount, 1);
    expect(
      _metric(town.education.metrics, 'high_school_plus_ratio').numerator,
      1,
    );
    expect(_metric(town.education.metrics, 'college_plus_ratio').numerator, 1);
    expect(
      _metric(
        town.education.metrics,
        'compulsory_enrollment_ratio',
      ).denominator,
      1,
    );
    expect(town.fertility.womenCount, 2);
    expect(town.fertility.reproductiveAgeWomenCount, 1);
    expect(town.fertility.newbornCount, 1);
    expect(town.fertility.deathCount, 1);
    expect(town.fertility.netGrowthCount, 0);
    expect(_metric(town.fertility.metrics, 'birth_rate').perMille, isTrue);
    expect(town.labor.laborCount, 1);
    expect(town.labor.farmingCount, 1);
    expect(town.labor.returnEntrepreneurCount, 1);
    expect(town.labor.skilledTalentCount, 1);
    expect(town.labor.newProfessionalFarmerCount, 1);
    expect(_metric(town.labor.metrics, 'labor_ratio').denominator, 4);
    expect(town.specialGroups.lowIncomeHouseholdCount, 1);
    expect(town.specialGroups.lowIncomePeopleCount, 1);
    expect(town.specialGroups.disabledPeopleCount, 1);
    expect(town.specialGroups.seriousIllnessPeopleCount, 1);
    expect(town.specialGroups.livingAloneElderlyCount, 1);
    expect(town.specialGroups.leftBehindChildrenCount, 1);
    expect(town.specialGroups.difficultPeopleCount, 1);
    expect(
      _metric(
        town.specialGroups.metrics,
        'living_alone_elderly_ratio',
      ).denominator,
      1,
    );
    expect(
      town.ageBandCounts.firstWhere((item) => item.code == 'age_60_plus').count,
      1,
    );
    expect(
      town.residenceStatusCounts
          .firstWhere((item) => item.code == 'long_term_out')
          .count,
      1,
    );
    expect(
      town.employmentStatusCounts
          .firstWhere((item) => item.code == 'migrant_work')
          .count,
      1,
    );
    expect(
      town.medicalStatusCounts
          .firstWhere((item) => item.code == 'not_recorded')
          .count,
      4,
    );
    expect(
      town.issues
          .firstWhere((item) => item.code == 'person_without_household')
          .count,
      5,
    );
    expect(
      town.issues.firstWhere((item) => item.code == 'missing_id_card').count,
      0,
    );
    expect(
      town.issues.firstWhere((item) => item.code == 'missing_birth_date').count,
      0,
    );

    final firstVillageSummary = town.villages.firstWhere(
      (item) => item.villageId == firstVillage.id,
    );
    expect(firstVillageSummary.peopleCount, 5);
    expect(firstVillageSummary.householdCount, 1);
    expect(firstVillageSummary.elderlyPeopleCount, 1);
    expect(firstVillageSummary.outboundPeopleCount, 0);
    expect(firstVillageSummary.medicalPaidCount, 1);
    expect(firstVillageSummary.medicalUnfinishedCount, 4);
    expect(firstVillageSummary.medicalSettledCount, 1);
    expect(firstVillageSummary.socialCoveredCount, 1);
    expect(firstVillageSummary.socialUncoveredCount, 4);
    expect(firstVillageSummary.workloadCount, 8);
    expect(firstVillageSummary.issueCount, 4);

    final village = await dashboardService.getVillageDashboard(
      context,
      firstVillage.id,
      const DashboardFilter(year: 2026),
    );
    expect(village?.villageName, firstVillage.name);
    expect(village?.totalPeople, 5);
    expect(village?.residentPeople, 4);
    expect(village?.householdCount, 1);
    expect(village?.medicalPaidCount, 1);
    expect(village?.medicalUnfinishedCount, 4);
    expect(village?.medicalSettledCount, 1);
    expect(village?.socialCoveredCount, 1);
    expect(village?.socialUncoveredCount, 4);
    expect(village?.totalIssueCount, 4);
    expect(village?.elderlyPeopleCount, 1);
    expect(village?.outboundPeopleCount, 0);
    expect(village?.education.studentCount, 1);
    expect(village?.fertility.newbornCount, 1);
    expect(village?.fertility.deathCount, 1);
    expect(village?.labor.laborCount, 1);
    expect(village?.specialGroups.lowIncomePeopleCount, 1);
    expect(
      village?.householdStructureCounts
          .firstWhere((item) => item.code == 'elderly_alone')
          .count,
      1,
    );

    final missingVillage = await dashboardService.getVillageDashboard(
      context,
      'missing-village',
      const DashboardFilter(year: 2026),
    );
    expect(missingVillage, isNull);
  });
}

DashboardFormulaMetric _metric(
  List<DashboardFormulaMetric> metrics,
  String code,
) {
  return metrics.firstWhere((metric) => metric.code == code);
}
