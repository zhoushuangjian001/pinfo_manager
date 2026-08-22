import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:population_workbench/application/annual/annual_models.dart';
import 'package:population_workbench/application/annual/annual_service.dart';
import 'package:population_workbench/application/common/write_context.dart';
import 'package:population_workbench/application/people/person_models.dart';
import 'package:population_workbench/application/people/people_service.dart';
import 'package:population_workbench/core/security/password_crypto.dart';
import 'package:population_workbench/data/package/data_package_store.dart';

void main() {
  test(
    'annual service maintains medical and social records with tracing',
    () async {
      final directory = await Directory.systemTemp.createTemp(
        'population_annual_test_',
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
      final annualService = AnnualService();

      final villages = await peopleService.listVillages(context);
      final personId = await peopleService.createPerson(
        context,
        CreatePersonInput(
          name: '李建国',
          gender: '男',
          villageId: villages.first.id,
          idCardNo: '110101198001011111',
        ),
      );
      final missingRecordPersonId = await peopleService.createPerson(
        context,
        CreatePersonInput(
          name: '王桂花',
          gender: '女',
          villageId: villages.first.id,
          idCardNo: '110101198202022222',
        ),
      );

      final emptyAnnualRecord = await annualService.getPersonAnnualRecord(
        context,
        personId: missingRecordPersonId,
        year: 2026,
      );
      expect(emptyAnnualRecord.personId, missingRecordPersonId);
      expect(emptyAnnualRecord.medicalRecord, isNull);
      expect(emptyAnnualRecord.socialSecurityRecord, isNull);

      final medicalId = await annualService.upsertMedicalRecord(
        context,
        UpsertMedicalRecordInput(
          personId: personId,
          year: 2026,
          status: 'paid',
          paidAt: '2026-01-15',
          amountCents: 38000,
          paymentPlace: '塘河镇便民服务中心',
        ),
      );
      final updatedMedicalId = await annualService.upsertMedicalRecord(
        context,
        UpsertMedicalRecordInput(
          personId: personId,
          year: 2026,
          status: 'exempt',
          exemptReason: '重点优抚对象',
        ),
      );
      expect(updatedMedicalId, medicalId);

      await annualService.upsertSocialSecurityRecord(
        context,
        UpsertSocialSecurityRecordInput(
          personId: personId,
          year: 2026,
          securityType: AnnualRecordOptions.defaultSecurityType,
          status: 'active',
          paymentPlace: '塘河镇',
          paymentSource: '个人缴纳',
        ),
      );

      final exemptMedical = await annualService.listAnnualRecords(
        context,
        const AnnualRecordFilter(year: 2026, medicalStatus: 'exempt'),
      );
      expect(
        exemptMedical.map((record) => record.personId),
        contains(personId),
      );
      expect(
        exemptMedical
            .firstWhere((record) => record.personId == personId)
            .medicalRecord
            ?.objectVersion,
        2,
      );

      final notRecordedMedical = await annualService.listAnnualRecords(
        context,
        const AnnualRecordFilter(year: 2026, medicalStatus: 'not_recorded'),
      );
      expect(
        notRecordedMedical.map((record) => record.personId),
        contains(missingRecordPersonId),
      );
      expect(
        notRecordedMedical.map((record) => record.personId),
        isNot(contains(personId)),
      );

      final personAnnualRecords = await annualService.listPersonAnnualRecords(
        context,
        personId,
      );
      expect(personAnnualRecords.single.year, 2026);
      expect(personAnnualRecords.single.medicalRecord?.status, 'exempt');
      expect(
        personAnnualRecords.single.socialSecurityRecords.single.status,
        'active',
      );

      await expectLater(
        annualService.upsertMedicalRecord(
          context,
          UpsertMedicalRecordInput(
            personId: personId,
            year: 2026,
            status: 'paid',
            paidAt: '2026-02-31',
          ),
        ),
        throwsA(isA<AnnualException>()),
      );

      await annualService.deleteSocialSecurityRecord(
        context,
        personId: personId,
        year: 2026,
        securityType: AnnualRecordOptions.defaultSecurityType,
      );
      await annualService.deleteMedicalRecord(
        context,
        personId: personId,
        year: 2026,
      );

      final raw = authenticated.database.raw;
      final annualEvents = raw.select('''
      SELECT object_type, operation
      FROM change_events
      WHERE object_type IN ('medical_record', 'social_security_record')
      ORDER BY sequence_no;
      ''');
      expect(
        [
          for (final row in annualEvents)
            '${row['object_type']}:${row['operation']}',
        ],
        [
          'medical_record:create',
          'medical_record:update',
          'social_security_record:create',
          'social_security_record:delete',
          'medical_record:delete',
        ],
      );

      final annualAuditCount =
          raw.select('''
                  SELECT COUNT(*) AS count
                  FROM audit_logs
                  WHERE object_type IN ('medical_record', 'social_security_record');
                  ''').single['count']
              as int;
      expect(annualAuditCount, 5);
    },
  );
}
