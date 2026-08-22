import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:population_workbench/application/annual/annual_models.dart';
import 'package:population_workbench/application/annual/annual_service.dart';
import 'package:population_workbench/application/common/write_context.dart';
import 'package:population_workbench/application/data_health/data_health_models.dart';
import 'package:population_workbench/application/data_health/data_health_service.dart';
import 'package:population_workbench/application/households/household_models.dart';
import 'package:population_workbench/application/households/household_service.dart';
import 'package:population_workbench/application/people/person_models.dart';
import 'package:population_workbench/application/people/people_service.dart';
import 'package:population_workbench/core/security/password_crypto.dart';
import 'package:population_workbench/data/package/data_package_store.dart';

void main() {
  test('reports clean package health without blocking issues', () async {
    final fixture = await _createFixture('population_health_clean_test_');
    addTearDown(fixture.dispose);

    const service = DataHealthService();
    final report = await service.run(
      fixture.context,
      packageDirectory: fixture.authenticated.metadata.packageDirectory,
    );

    expect(report.errorCount, 0);
    expect(report.hasBlockingIssues, isFalse);
    expect(
      _byCode(report, 'package_required_files').severity,
      DataHealthSeverity.pass,
    );
    expect(
      _byCode(report, 'package_session_lock').severity,
      DataHealthSeverity.pass,
    );
    expect(
      _byCode(report, 'database_integrity_check').severity,
      DataHealthSeverity.pass,
    );
    expect(
      _byCode(report, 'database_required_tables').severity,
      DataHealthSeverity.pass,
    );
    expect(
      _byCode(report, 'audit_log_hash_chain').severity,
      DataHealthSeverity.pass,
    );
  });

  test('surfaces business and direct-write data anomalies', () async {
    final fixture = await _createFixture('population_health_dirty_test_');
    addTearDown(fixture.dispose);

    final peopleService = PeopleService();
    final householdService = HouseholdService();
    final annualService = AnnualService();
    final villages = await peopleService.listVillages(fixture.context);
    final firstVillage = villages.first;
    final secondVillage = villages[1];

    final firstPersonId = await peopleService.createPerson(
      fixture.context,
      CreatePersonInput(
        name: '赵建军',
        gender: '男',
        villageId: firstVillage.id,
        idCardNo: '110101197001011111',
      ),
    );
    final duplicateTextPersonId = await peopleService.createPerson(
      fixture.context,
      CreatePersonInput(
        name: '赵建民',
        gender: '男',
        villageId: firstVillage.id,
        idCardNo: '110101197001012222',
      ),
    );
    final deceasedPersonId = await peopleService.createPerson(
      fixture.context,
      CreatePersonInput(
        name: '钱秀芳',
        gender: '女',
        villageId: firstVillage.id,
        populationStatus: '死亡',
      ),
    );

    final emptyHouseholdId = await householdService.createHousehold(
      fixture.context,
      CreateHouseholdInput(householdNo: 'DQV001', villageId: firstVillage.id),
    );
    expect(emptyHouseholdId, isNotEmpty);

    final mismatchHouseholdId = await householdService.createHousehold(
      fixture.context,
      CreateHouseholdInput(householdNo: 'XHV001', villageId: secondVillage.id),
    );

    await annualService.upsertMedicalRecord(
      fixture.context,
      UpsertMedicalRecordInput(
        personId: firstPersonId,
        year: 2026,
        status: 'paid',
      ),
    );
    await annualService.upsertSocialSecurityRecord(
      fixture.context,
      UpsertSocialSecurityRecordInput(
        personId: deceasedPersonId,
        year: 2026,
        securityType: AnnualRecordOptions.defaultSecurityType,
        status: 'active',
      ),
    );

    final database = fixture.authenticated.database.raw;
    database.execute(
      '''
      UPDATE persons
      SET id_card_no = ?, id_card_hmac = NULL
      WHERE id = ?;
      ''',
      ['110101197001011111', duplicateTextPersonId],
    );
    database.execute(
      '''
      INSERT INTO household_memberships (
        id, household_id, person_id, relation_to_head, is_household_head,
        is_current, effective_from, change_reason, created_at, created_by,
        object_version
      ) VALUES (
        'membership-mismatch', ?, ?, '其他', 0, 1, ?, 'test', ?, ?, 1
      );
      ''',
      [
        mismatchHouseholdId,
        duplicateTextPersonId,
        DateTime.now().toUtc().toIso8601String(),
        DateTime.now().toUtc().toIso8601String(),
        fixture.context.userId,
      ],
    );
    database.execute(
      '''
      UPDATE medical_records
      SET status = 'bad_status'
      WHERE person_id = ?;
      ''',
      [firstPersonId],
    );

    const service = DataHealthService();
    final report = await service.run(
      fixture.context,
      packageDirectory: fixture.authenticated.metadata.packageDirectory,
    );

    expect(_byCode(report, 'person_without_household').count, 2);
    expect(_byCode(report, 'household_without_head').count, 2);
    expect(_byCode(report, 'household_member_village_mismatch').count, 1);
    expect(_byCode(report, 'person_missing_id_card').count, 1);
    expect(_byCode(report, 'person_duplicate_id_card_text').count, 1);
    expect(
      _byCode(report, 'annual_record_quality').severity,
      DataHealthSeverity.error,
    );
    expect(_byCode(report, 'annual_record_quality').count, 2);
  });

  test('reports package file markers', () async {
    final fixture = await _createFixture('population_health_files_test_');
    addTearDown(fixture.dispose);

    File(
      p.join(
        fixture.authenticated.metadata.packageDirectory.path,
        DataPackageStore.pendingCommitName,
      ),
    ).writeAsStringSync('test');
    Directory(
      p.join(fixture.authenticated.metadata.packageDirectory.path, 'backups'),
    ).deleteSync(recursive: true);

    const service = DataHealthService();
    final report = await service.run(
      fixture.context,
      packageDirectory: fixture.authenticated.metadata.packageDirectory,
    );

    expect(
      _byCode(report, 'package_pending_commit').severity,
      DataHealthSeverity.error,
    );
    expect(_byCode(report, 'package_pending_commit').count, 1);
    expect(
      _byCode(report, 'package_workspace_directories').severity,
      DataHealthSeverity.warning,
    );
    expect(_byCode(report, 'package_workspace_directories').count, 1);
  });
}

DataHealthCheckResult _byCode(DataHealthReport report, String code) {
  return report.results.firstWhere((result) => result.code == code);
}

Future<_HealthFixture> _createFixture(String prefix) async {
  final directory = await Directory.systemTemp.createTemp(prefix);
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
  final context = WriteContext(
    database: authenticated.database,
    replicaId: authenticated.metadata.manifest.localReplicaId,
    userId: authenticated.user.id,
    hmacKey: authenticated.databaseKey,
  );
  return _HealthFixture(
    directory: directory,
    store: store,
    authenticated: authenticated,
    context: context,
  );
}

class _HealthFixture {
  const _HealthFixture({
    required this.directory,
    required this.store,
    required this.authenticated,
    required this.context,
  });

  final Directory directory;
  final DataPackageStore store;
  final AuthenticatedDataPackage authenticated;
  final WriteContext context;

  Future<void> dispose() async {
    store.closeAuthenticatedPackage(authenticated);
    if (directory.existsSync()) {
      directory.deleteSync(recursive: true);
    }
  }
}
