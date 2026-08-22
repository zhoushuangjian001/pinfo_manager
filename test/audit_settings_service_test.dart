import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:population_workbench/application/audit/audit_models.dart';
import 'package:population_workbench/application/audit/audit_service.dart';
import 'package:population_workbench/application/common/write_context.dart';
import 'package:population_workbench/application/people/people_service.dart';
import 'package:population_workbench/application/people/person_models.dart';
import 'package:population_workbench/application/settings/settings_service.dart';
import 'package:population_workbench/core/security/password_crypto.dart';
import 'package:population_workbench/data/db/app_database.dart';
import 'package:population_workbench/data/package/data_package_store.dart';

void main() {
  test(
    'audit service reads security logs, business logs, and changes',
    () async {
      final fixture = await _openFixture('population_audit_test_');
      addTearDown(fixture.dispose);

      final peopleService = PeopleService();
      final villages = await peopleService.listVillages(fixture.context);
      final personId = await peopleService.createPerson(
        fixture.context,
        CreatePersonInput(
          name: '张兰英',
          gender: '女',
          villageId: villages.first.id,
          idCardNo: '110101199001011234',
        ),
      );
      final now = DateTime.now().toUtc().toIso8601String();
      fixture.context.database.raw.execute(
        '''
        INSERT INTO export_logs (
          id, export_type, target_object_type, query_json, row_count,
          file_name, file_digest_hmac, created_by, created_at, batch_id
        ) VALUES (?, 'report_csv', 'person', '{}', 1, 'people.csv',
                  'digest-1', ?, ?, 'export-batch-1');
        ''',
        ['export-1', fixture.context.userId, now],
      );
      fixture.context.database.raw.execute(
        '''
        INSERT INTO sync_sessions (
          id, local_replica_id, remote_replica_id, remote_package_path,
          started_by, started_at, finished_at, status, summary_json
        ) VALUES ('sync-1', ?, 'remote-replica', '/Volumes/USB/package',
                  ?, ?, ?, 'finished', '{"change_count":1}');
        ''',
        [fixture.context.replicaId, fixture.context.userId, now, now],
      );

      final service = AuditService();
      final report = await service.getAuditReport(
        fixture.context,
        const AuditQuery(limit: 40),
      );

      expect(report.summary.securityCount, 2);
      expect(report.summary.businessCount, 1);
      expect(report.summary.exportCount, 1);
      expect(report.summary.syncCount, 1);
      expect(report.summary.auditLogCount, 3);
      expect(report.summary.changeCount, 1);
      expect(report.summary.isChainContinuous, isTrue);
      expect(
        report.logs.map((entry) => entry.action),
        containsAll(['package.create', 'auth.login', 'person.create']),
      );
      final loginLog = report.logs.singleWhere(
        (entry) => entry.action == 'auth.login',
      );
      expect(loginLog.detailJson, contains('"result":"success"'));
      expect(loginLog.detailJson, contains('"computer_name"'));
      expect(report.changes.single.objectType, 'person');
      expect(report.changes.single.objectId, personId);
      expect(report.changes.single.operation, 'create');
      expect(report.exports.single.fileName, 'people.csv');
      expect(report.syncSessions.single.status, 'finished');

      final changeOnly = await service.getAuditReport(
        fixture.context,
        const AuditQuery(
          category: AuditLogCategory.change,
          objectType: 'person',
        ),
      );
      expect(changeOnly.logs, isEmpty);
      expect(changeOnly.changes, hasLength(1));

      final securityOnly = await service.getAuditReport(
        fixture.context,
        const AuditQuery(category: AuditLogCategory.security),
      );
      expect(securityOnly.logs, hasLength(2));
      expect(securityOnly.changes, isEmpty);

      final exportOnly = await service.getAuditReport(
        fixture.context,
        const AuditQuery(
          category: AuditLogCategory.export,
          account: '管理员',
          batchId: 'export-batch-1',
        ),
      );
      expect(exportOnly.logs, isEmpty);
      expect(exportOnly.exports.single.id, 'export-1');

      final outsideRange = await service.getAuditReport(
        fixture.context,
        AuditQuery(
          startedAt: DateTime.utc(2030),
          endedAt: DateTime.utc(2030, 1, 2),
        ),
      );
      expect(outsideRange.logs, isEmpty);
      expect(outsideRange.changes, isEmpty);
      expect(outsideRange.exports, isEmpty);
      expect(outsideRange.syncSessions, isEmpty);
    },
  );

  test(
    'settings service reads package, region, user, and schema overview',
    () async {
      final fixture = await _openFixture('population_settings_test_');
      addTearDown(fixture.dispose);

      final overview = await SettingsService().getOverview(fixture.context);

      expect(overview.packageInfo.packageName, '塘河镇人口库');
      expect(overview.packageInfo.dataFamilyId, isNotEmpty);
      expect(overview.packageInfo.localReplicaId, isNotEmpty);
      expect(overview.packageInfo.encryptionKeyId, isNotEmpty);
      expect(overview.packageInfo.lastOpenedAt, isNotNull);
      expect(overview.packageInfo.lastTrustedTime, isNotNull);
      expect(overview.townInfo.name, '塘河镇');
      expect(overview.activeVillageCount, 4);
      expect(overview.inactiveVillageCount, 0);
      expect(overview.villages.map((village) => village.name), [
        '东桥村',
        '北湾村',
        '南岭村',
        '西河村',
      ]);
      expect(overview.users, hasLength(1));
      expect(overview.users.single.username, 'admin');
      expect(overview.users.single.displayName, '管理员');
      expect(overview.users.single.roleNames, ['管理员']);
      expect(overview.roleCount, 5);
      expect(overview.permissionCount, 1);
      expect(overview.replicaCount, 1);
      expect(overview.auditLogCount, 2);
      expect(overview.changeCount, 0);
      expect(overview.schemaVersion, AppDatabase.schemaVersion);
      expect(overview.schemaMatches, isTrue);
    },
  );

  test('settings service toggles village status with tracing', () async {
    final fixture = await _openFixture('population_settings_toggle_test_');
    addTearDown(fixture.dispose);

    final service = SettingsService();
    final before = await service.getOverview(fixture.context);
    final village = before.villages.first;

    await service.setVillageActive(
      fixture.context,
      villageId: village.id,
      isActive: false,
    );

    final disabled = await service.getOverview(fixture.context);
    expect(disabled.activeVillageCount, 3);
    expect(disabled.inactiveVillageCount, 1);
    expect(
      disabled.villages.singleWhere((item) => item.id == village.id).status,
      'inactive',
    );
    final villageRow = fixture.context.database.raw.select(
      'SELECT status, object_version FROM villages WHERE id = ?;',
      [village.id],
    ).single;
    expect(villageRow['status'], 'inactive');
    expect(villageRow['object_version'], 2);
    final change = fixture.context.database.raw
        .select(
          '''
      SELECT operation, base_object_version, new_object_version
      FROM change_events
      WHERE object_type = 'village' AND object_id = ?;
      ''',
          [village.id],
        )
        .single;
    expect(change['operation'], 'update');
    expect(change['base_object_version'], 1);
    expect(change['new_object_version'], 2);
    final audit = fixture.context.database.raw
        .select(
          '''
      SELECT action
      FROM audit_logs
      WHERE object_type = 'village' AND object_id = ?
      ORDER BY created_at DESC
      LIMIT 1;
      ''',
          [village.id],
        )
        .single;
    expect(audit['action'], 'village.deactivate');

    await service.setVillageActive(
      fixture.context,
      villageId: village.id,
      isActive: true,
    );
    final enabled = await service.getOverview(fixture.context);
    expect(enabled.activeVillageCount, 4);
    expect(enabled.inactiveVillageCount, 0);
  });

  test('settings service keeps at least one active village', () async {
    final fixture = await _openFixture('population_settings_guard_test_');
    addTearDown(fixture.dispose);

    final service = SettingsService();
    final villages = (await service.getOverview(fixture.context)).villages;
    for (final village in villages.take(villages.length - 1)) {
      await service.setVillageActive(
        fixture.context,
        villageId: village.id,
        isActive: false,
      );
    }

    final lastVillage = villages.last;
    await expectLater(
      service.setVillageActive(
        fixture.context,
        villageId: lastVillage.id,
        isActive: false,
      ),
      throwsA(
        isA<SettingsException>().having(
          (error) => error.message,
          'message',
          '至少保留一个启用的行政村',
        ),
      ),
    );

    final overview = await service.getOverview(fixture.context);
    expect(overview.activeVillageCount, 1);
    expect(
      overview.villages.singleWhere((item) => item.id == lastVillage.id).status,
      'active',
    );
  });
}

Future<_PackageFixture> _openFixture(String prefix) async {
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
  return _PackageFixture(
    directory: directory,
    store: store,
    authenticated: authenticated,
    context: context,
  );
}

class _PackageFixture {
  const _PackageFixture({
    required this.directory,
    required this.store,
    required this.authenticated,
    required this.context,
  });

  final Directory directory;
  final DataPackageStore store;
  final AuthenticatedDataPackage authenticated;
  final WriteContext context;

  void dispose() {
    store.closeAuthenticatedPackage(authenticated);
    if (directory.existsSync()) {
      directory.deleteSync(recursive: true);
    }
  }
}
