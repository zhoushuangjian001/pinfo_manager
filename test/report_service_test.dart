import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:population_workbench/application/annual/annual_models.dart';
import 'package:population_workbench/application/annual/annual_service.dart';
import 'package:population_workbench/application/common/write_context.dart';
import 'package:population_workbench/application/people/person_models.dart';
import 'package:population_workbench/application/people/people_service.dart';
import 'package:population_workbench/application/reports/report_models.dart';
import 'package:population_workbench/application/reports/report_service.dart';
import 'package:population_workbench/core/security/password_crypto.dart';
import 'package:population_workbench/data/package/data_package_store.dart';

void main() {
  test(
    'report service seeds templates, previews, exports, and logs version',
    () async {
      final directory = await Directory.systemTemp.createTemp(
        'population_report_test_',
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
      final reportService = ReportService();

      final villages = await peopleService.listVillages(context);
      final firstVillage = villages.first;
      final unpaidPersonId = await peopleService.createPerson(
        context,
        CreatePersonInput(
          name: '刘建国',
          gender: '男',
          villageId: firstVillage.id,
          idCardNo: '110101197001011111',
        ),
      );
      final paidPersonId = await peopleService.createPerson(
        context,
        CreatePersonInput(
          name: '陈桂花',
          gender: '女',
          villageId: firstVillage.id,
          idCardNo: '110101197202022222',
        ),
      );
      await annualService.upsertMedicalRecord(
        context,
        UpsertMedicalRecordInput(
          personId: unpaidPersonId,
          year: 2026,
          status: 'unpaid',
        ),
      );
      await annualService.upsertMedicalRecord(
        context,
        UpsertMedicalRecordInput(
          personId: paidPersonId,
          year: 2026,
          status: 'paid',
        ),
      );

      final snapshot = await reportService.loadCenterSnapshot(context);
      expect(snapshot.templates.length, greaterThanOrEqualTo(4));
      final template = snapshot.templates.firstWhere(
        (item) => item.name == '医保未缴核查表',
      );
      expect(template.templateVersion, 1);
      expect(template.isActive, isTrue);

      final preview = await reportService.preview(
        context,
        ReportTemplatePreviewRequest(
          templateId: template.id,
          year: 2026,
          villageId: firstVillage.id,
        ),
      );
      expect(preview.rowCount, 1);
      expect(preview.rows.single.personId, unpaidPersonId);

      final output = File('${directory.path}/medical_unpaid.csv');
      final exportResult = await reportService.exportTemplateCsv(
        context,
        templateId: template.id,
        year: 2026,
        villageId: firstVillage.id,
        outputFile: output,
        columns: const [
          ReportColumnCatalog.villageName,
          ReportColumnCatalog.name,
        ],
      );
      expect(await output.exists(), isTrue);
      expect((await output.readAsBytes()).take(3), [0xEF, 0xBB, 0xBF]);
      final csv = await output.readAsString();
      expect(csv, contains('刘建国'));
      expect(csv, isNot(contains('陈桂花')));
      expect(csv, startsWith('"\u6240\u5c5e\u6751","\u59d3\u540d"'));
      expect(csv, isNot(contains('身份证号')));
      expect(exportResult.rowCount, 1);

      final exportRows = authenticated.database.raw.select(
        '''
      SELECT export_type, target_object_type, row_count, template_id,
             template_version, file_name, batch_id, query_json
      FROM export_logs
      WHERE id = ?;
      ''',
        [exportResult.exportId],
      );
      expect(exportRows, hasLength(1));
      expect(exportRows.single['export_type'], 'report_csv');
      expect(exportRows.single['target_object_type'], 'person');
      expect(exportRows.single['row_count'], 1);
      expect(exportRows.single['template_id'], template.id);
      expect(exportRows.single['template_version'], template.templateVersion);
      expect(exportRows.single['file_name'], 'medical_unpaid.csv');
      expect(exportRows.single['batch_id'], isNotNull);
      final loggedQuery =
          jsonDecode(exportRows.single['query_json'] as String)
              as Map<String, Object?>;
      expect(loggedQuery['export_columns'], [
        ReportColumnCatalog.villageName,
        ReportColumnCatalog.name,
      ]);

      final auditRows = authenticated.database.raw.select(
        '''
      SELECT action
      FROM audit_logs
      WHERE object_id = ?;
      ''',
        [exportResult.exportId],
      );
      expect(
        auditRows.map((row) => row['action']),
        contains('reports.export_template_csv'),
      );

      final existingOutput = File('${directory.path}/existing.csv');
      await existingOutput.writeAsString('已有内容');
      final exportCountBefore =
          authenticated.database.raw
                  .select('SELECT COUNT(*) AS count FROM export_logs;')
                  .single['count']
              as int;
      await expectLater(
        reportService.exportTemplateCsv(
          context,
          templateId: template.id,
          year: 2026,
          villageId: firstVillage.id,
          outputFile: existingOutput,
        ),
        throwsA(isA<ReportException>()),
      );
      expect(await existingOutput.readAsString(), '已有内容');
      final exportCountAfter =
          authenticated.database.raw
                  .select('SELECT COUNT(*) AS count FROM export_logs;')
                  .single['count']
              as int;
      expect(exportCountAfter, exportCountBefore);
    },
  );

  test(
    'report template edit creates a new version and supersedes old one',
    () async {
      final directory = await Directory.systemTemp.createTemp(
        'population_report_template_test_',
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
      final reportService = ReportService();
      final templateId = await reportService.createTemplate(
        context,
        const ReportTemplateDraft(
          name: '自定义人员核查表',
          templateType: ReportTemplateType.custom,
          description: '只导出姓名和所属村。',
          criteriaJson: {
            'security_type': AnnualRecordOptions.defaultSecurityType,
            'household_filter': 'any',
          },
          columns: [ReportColumnCatalog.name, ReportColumnCatalog.villageName],
        ),
      );

      final newTemplateId = await reportService.createTemplateVersion(
        context,
        templateId: templateId,
        draft: const ReportTemplateDraft(
          name: '自定义人员核查表',
          templateType: ReportTemplateType.custom,
          description: '新增身份证号字段。',
          criteriaJson: {
            'security_type': AnnualRecordOptions.defaultSecurityType,
            'household_filter': 'any',
          },
          columns: [
            ReportColumnCatalog.name,
            ReportColumnCatalog.idCardNo,
            ReportColumnCatalog.villageName,
          ],
        ),
      );

      final templates = await reportService.listTemplates(
        context,
        includeInactive: true,
      );
      final oldTemplate = templates.firstWhere((item) => item.id == templateId);
      final newTemplate = templates.firstWhere(
        (item) => item.id == newTemplateId,
      );
      expect(oldTemplate.status, ReportTemplateStatus.superseded);
      expect(newTemplate.status, ReportTemplateStatus.active);
      expect(newTemplate.templateVersion, 2);
      expect(
        newTemplate.definition.columns,
        contains(ReportColumnCatalog.idCardNo),
      );

      await expectLater(
        reportService.setTemplateActive(
          context,
          templateId: oldTemplate.id,
          isActive: true,
        ),
        throwsA(isA<ReportException>()),
      );
    },
  );

  test(
    'report template rename still increments from previous version',
    () async {
      final directory = await Directory.systemTemp.createTemp(
        'population_report_template_rename_test_',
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
      final reportService = ReportService();
      final templateId = await reportService.createTemplate(
        context,
        const ReportTemplateDraft(
          name: '待改名模板',
          templateType: ReportTemplateType.custom,
          description: '原始模板。',
          criteriaJson: {
            'security_type': AnnualRecordOptions.defaultSecurityType,
            'household_filter': 'any',
          },
          columns: [ReportColumnCatalog.name],
        ),
      );

      final newTemplateId = await reportService.createTemplateVersion(
        context,
        templateId: templateId,
        draft: const ReportTemplateDraft(
          name: '改名后模板',
          templateType: ReportTemplateType.custom,
          description: '模板改名后仍属于下一版本。',
          criteriaJson: {
            'security_type': AnnualRecordOptions.defaultSecurityType,
            'household_filter': 'any',
          },
          columns: [ReportColumnCatalog.name, ReportColumnCatalog.villageName],
        ),
      );

      final templates = await reportService.listTemplates(
        context,
        includeInactive: true,
      );
      final newTemplate = templates.firstWhere(
        (item) => item.id == newTemplateId,
      );
      expect(newTemplate.name, '改名后模板');
      expect(newTemplate.templateVersion, 2);
    },
  );

  test(
    'builtin template version preserves builtin key and restore ignores superseded',
    () async {
      final directory = await Directory.systemTemp.createTemp(
        'population_report_builtin_restore_test_',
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
      final reportService = ReportService();
      final snapshot = await reportService.loadCenterSnapshot(context);
      final specialTemplate = snapshot.templates.firstWhere(
        (item) => item.definition.builtinKey == 'special_group_roster',
      );

      final editedId = await reportService.createTemplateVersion(
        context,
        templateId: specialTemplate.id,
        draft: ReportTemplateDraft(
          name: specialTemplate.name,
          templateType: specialTemplate.templateType,
          description: '更新说明但保留特殊群体筛选。',
          criteriaJson: {...specialTemplate.definition.criteriaJson},
          columns: specialTemplate.definition.columns,
        ),
      );
      final edited = (await reportService.listTemplates(
        context,
        includeInactive: true,
      )).firstWhere((item) => item.id == editedId);
      expect(edited.definition.builtinKey, 'special_group_roster');
      expect(edited.definition.criteriaJson['special_group_only'], isTrue);

      await reportService.deleteTemplate(context, templateId: edited.id);
      await reportService.restoreDefaultTemplates(context);

      final activeBuiltinKeys = (await reportService.listTemplates(
        context,
        includeInactive: false,
      )).map((item) => item.definition.builtinKey).whereType<String>().toList();
      expect(
        activeBuiltinKeys.where((key) => key == 'special_group_roster'),
        hasLength(1),
      );
    },
  );
}
