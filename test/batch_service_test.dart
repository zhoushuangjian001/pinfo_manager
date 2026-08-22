import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:population_workbench/application/annual/annual_models.dart';
import 'package:population_workbench/application/annual/annual_service.dart';
import 'package:population_workbench/application/batch/batch_models.dart';
import 'package:population_workbench/application/batch/batch_service.dart';
import 'package:population_workbench/application/common/write_context.dart';
import 'package:population_workbench/application/people/person_models.dart';
import 'package:population_workbench/application/people/people_service.dart';
import 'package:population_workbench/application/query/query_models.dart';
import 'package:population_workbench/core/security/password_crypto.dart';
import 'package:population_workbench/data/package/data_package_store.dart';

void main() {
  test(
    'batch service updates annual records and exports with tracing',
    () async {
      final directory = await Directory.systemTemp.createTemp(
        'population_batch_test_',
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
      final batchService = BatchService();

      final villages = await peopleService.listVillages(context);
      final firstVillage = villages.first;
      final secondVillage = villages[1];

      final existingMedicalPersonId = await peopleService.createPerson(
        context,
        CreatePersonInput(
          name: '刘建国',
          gender: '男',
          villageId: firstVillage.id,
          idCardNo: '110101197001011111',
        ),
      );
      final missingAnnualPersonId = await peopleService.createPerson(
        context,
        CreatePersonInput(
          name: '陈桂花',
          gender: '女',
          villageId: firstVillage.id,
          idCardNo: '110101197202022222',
        ),
      );
      await peopleService.createPerson(
        context,
        CreatePersonInput(
          name: '王明',
          gender: '男',
          villageId: secondVillage.id,
          idCardNo: '110101198003033333',
        ),
      );

      await annualService.upsertMedicalRecord(
        context,
        UpsertMedicalRecordInput(
          personId: existingMedicalPersonId,
          year: 2026,
          status: 'unpaid',
        ),
      );

      final criteria = AdvancedQueryCriteria(
        year: 2026,
        villageId: firstVillage.id,
      );
      final preview = await batchService.preview(context, criteria);
      expect(preview.matchedCount, 2);
      expect(preview.medicalExistingCount, 1);
      expect(preview.medicalMissingCount, 1);
      expect(preview.socialExistingCount, 0);

      final medicalResult = await batchService.batchUpdateMedical(
        context,
        BatchMedicalUpdateInput(
          criteria: criteria,
          status: 'paid',
          paidAt: '2026-01-18',
          amountCents: 38000,
          paymentPlace: '塘河镇便民服务中心',
        ),
      );
      expect(medicalResult.matchedCount, 2);
      expect(medicalResult.createdCount, 1);
      expect(medicalResult.updatedCount, 1);
      expect(medicalResult.skippedCount, 0);

      final raw = authenticated.database.raw;
      final medicalRows = raw.select(
        '''
      SELECT person_id, status, paid_at, amount, payment_place, object_version,
             batch_id
      FROM medical_records
      WHERE person_id IN (?, ?);
      ''',
        [existingMedicalPersonId, missingAnnualPersonId],
      );
      expect(medicalRows.length, 2);
      final updatedMedical = medicalRows.firstWhere(
        (row) => row['person_id'] == existingMedicalPersonId,
      );
      final createdMedical = medicalRows.firstWhere(
        (row) => row['person_id'] == missingAnnualPersonId,
      );
      expect(updatedMedical['status'], 'paid');
      expect(updatedMedical['object_version'], 2);
      expect(updatedMedical['batch_id'], medicalResult.operationId);
      expect(createdMedical['status'], 'paid');
      expect(createdMedical['object_version'], 1);
      expect(createdMedical['batch_id'], medicalResult.operationId);

      final medicalBatchRow = raw
          .select(
            '''
      SELECT status, summary_json
      FROM batch_operations
      WHERE id = ?;
      ''',
            [medicalResult.operationId],
          )
          .single;
      expect(medicalBatchRow['status'], 'committed');
      final medicalSummary =
          jsonDecode(medicalBatchRow['summary_json'] as String)
              as Map<String, Object?>;
      expect(medicalSummary['changed_count'], 2);
      expect(medicalSummary['target_status'], 'paid');

      final rollbackItemCount =
          raw
                  .select(
                    '''
      SELECT COUNT(*) AS count
      FROM rollback_items
      WHERE rollback_point_id = ?;
      ''',
                    [medicalResult.rollbackPointId],
                  )
                  .single['count']
              as int;
      expect(rollbackItemCount, 2);

      final medicalChangeCount =
          raw
                  .select(
                    '''
      SELECT COUNT(*) AS count
      FROM change_events
      WHERE batch_id = ? AND object_type = 'medical_record';
      ''',
                    [medicalResult.operationId],
                  )
                  .single['count']
              as int;
      expect(medicalChangeCount, 2);

      final socialResult = await batchService.batchUpdateSocial(
        context,
        BatchSocialUpdateInput(
          criteria: criteria,
          securityType: AnnualRecordOptions.defaultSecurityType,
          status: 'active',
          paymentPlace: '塘河镇',
          paymentSource: '个人缴纳',
        ),
      );
      expect(socialResult.createdCount, 2);
      expect(socialResult.updatedCount, 0);

      final socialCount =
          raw
                  .select(
                    '''
      SELECT COUNT(*) AS count
      FROM social_security_records
      WHERE year = 2026 AND security_type = ? AND status = 'active'
        AND batch_id = ?;
      ''',
                    [
                      AnnualRecordOptions.defaultSecurityType,
                      socialResult.operationId,
                    ],
                  )
                  .single['count']
              as int;
      expect(socialCount, 2);

      final exportFile = File('${directory.path}/batch_export.csv');
      final exportResult = await batchService.exportPeopleCsv(
        context,
        criteria,
        exportFile,
      );
      expect(exportResult.rowCount, 2);
      expect(exportFile.existsSync(), isTrue);
      final csvText = exportFile.readAsStringSync();
      expect(csvText, contains('姓名'));
      expect(csvText, contains('刘建国'));
      expect(csvText, contains('陈桂花'));

      final exportLog = raw
          .select(
            '''
      SELECT row_count, file_name, file_digest_hmac, batch_id
      FROM export_logs
      WHERE id = ?;
      ''',
            [exportResult.exportId],
          )
          .single;
      expect(exportLog['row_count'], 2);
      expect(exportLog['file_name'], 'batch_export.csv');
      expect(exportLog['file_digest_hmac'], exportResult.fileDigestHmac);
      expect(exportLog['batch_id'], exportResult.batchId);

      final batchAuditCount =
          raw
                  .select(
                    '''
      SELECT COUNT(*) AS count
      FROM audit_logs
      WHERE object_type IN ('batch_operation', 'export_log')
        AND object_id IN (?, ?, ?);
      ''',
                    [
                      medicalResult.operationId,
                      socialResult.operationId,
                      exportResult.exportId,
                    ],
                  )
                  .single['count']
              as int;
      expect(batchAuditCount, 3);
    },
  );
}
