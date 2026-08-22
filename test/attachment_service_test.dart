import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:population_workbench/application/attachments/attachment_models.dart';
import 'package:population_workbench/application/attachments/attachment_service.dart';
import 'package:population_workbench/application/common/write_context.dart';
import 'package:population_workbench/application/households/household_models.dart';
import 'package:population_workbench/application/households/household_service.dart';
import 'package:population_workbench/application/people/person_models.dart';
import 'package:population_workbench/application/people/people_service.dart';
import 'package:population_workbench/core/security/password_crypto.dart';
import 'package:population_workbench/data/package/data_package_store.dart';

void main() {
  test(
    'attachment service uploads encrypted file, links, verifies, exports, and deduplicates',
    () async {
      final directory = await Directory.systemTemp.createTemp(
        'population_attachment_test_',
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
      final attachmentService = AttachmentService();
      final village = (await peopleService.listVillages(context)).first;
      final personWithProofId = await peopleService.createPerson(
        context,
        CreatePersonInput(
          name: '刘低保',
          gender: '男',
          villageId: village.id,
          idCardNo: '110101197001011111',
          receivesDibao: true,
        ),
      );
      await peopleService.createPerson(
        context,
        CreatePersonInput(
          name: '陈低保',
          gender: '女',
          villageId: village.id,
          idCardNo: '110101197202022222',
          receivesDibao: true,
        ),
      );
      final householdId = await householdService.createHousehold(
        context,
        CreateHouseholdInput(
          householdNo: 'TH-001',
          villageId: village.id,
          headPersonId: personWithProofId,
        ),
      );

      expect(await attachmentService.countMissingProofIssues(context), 2);

      final source = File(p.join(directory.path, 'dibao-proof.txt'));
      await source.writeAsString('低保证明材料-刘低保');
      final attachmentId = await attachmentService.uploadAttachment(
        context,
        packageDirectory: metadata.packageDirectory,
        input: UploadAttachmentInput(
          sourcePath: source.path,
          attachmentType: AttachmentTypeCatalog.dibaoProof,
          objectType: AttachmentObjectType.person,
          objectId: personWithProofId,
          linkType: AttachmentLinkTypeCatalog.dibaoProof,
        ),
      );

      final result = await attachmentService.listAttachments(
        context,
        packageDirectory: metadata.packageDirectory,
      );
      expect(result.total, 1);
      expect(result.items.single.id, attachmentId);
      expect(result.items.single.links, hasLength(1));
      expect(
        result.items.single.attachmentType,
        AttachmentTypeCatalog.dibaoProof,
      );
      expect(result.items.single.fileExists, isTrue);
      expect(await attachmentService.countMissingProofIssues(context), 1);

      final encryptedFile = File(
        p.join(metadata.packageDirectory.path, result.items.single.storagePath),
      );
      expect(await encryptedFile.exists(), isTrue);
      expect(await encryptedFile.readAsString(), isNot(contains('低保证明材料')));

      final verification = await attachmentService.verifyAttachment(
        context,
        packageDirectory: metadata.packageDirectory,
        attachmentId: attachmentId,
      );
      expect(verification.isValid, isTrue);

      final output = File(p.join(directory.path, 'exported-proof.txt'));
      await attachmentService.exportPlainCopy(
        context,
        packageDirectory: metadata.packageDirectory,
        attachmentId: attachmentId,
        outputFile: output,
      );
      expect(await output.readAsString(), '低保证明材料-刘低保');

      final duplicateId = await attachmentService.uploadAttachment(
        context,
        packageDirectory: metadata.packageDirectory,
        input: UploadAttachmentInput(
          sourcePath: source.path,
          attachmentType: AttachmentTypeCatalog.dibaoProof,
          objectType: AttachmentObjectType.household,
          objectId: householdId,
          linkType: AttachmentLinkTypeCatalog.householdRegister,
        ),
      );
      expect(duplicateId, attachmentId);
      final afterDuplicate = await attachmentService.listAttachments(
        context,
        packageDirectory: metadata.packageDirectory,
      );
      expect(afterDuplicate.total, 1);
      expect(afterDuplicate.items.single.links, hasLength(2));

      final unlinkedSource = File(p.join(directory.path, 'unlinked-note.txt'));
      await unlinkedSource.writeAsString('待归档的独立附件');
      final unlinkedAttachmentId = await attachmentService.uploadAttachment(
        context,
        packageDirectory: metadata.packageDirectory,
        input: UploadAttachmentInput(
          sourcePath: unlinkedSource.path,
          attachmentType: AttachmentTypeCatalog.other,
        ),
      );
      final linkedOnly = await attachmentService.listAttachments(
        context,
        packageDirectory: metadata.packageDirectory,
        query: const AttachmentListQuery(onlyLinked: true),
      );
      expect(linkedOnly.total, 1);
      expect(linkedOnly.items.single.id, attachmentId);
      final unlinkedOnly = await attachmentService.listAttachments(
        context,
        packageDirectory: metadata.packageDirectory,
        query: const AttachmentListQuery(onlyUnlinked: true),
      );
      expect(unlinkedOnly.total, 1);
      expect(unlinkedOnly.items.single.id, unlinkedAttachmentId);

      await attachmentService.setAttachmentStatus(
        context,
        attachmentId: attachmentId,
        status: AttachmentStatus.voided,
        reason: '上传材料过期',
      );
      final voided = await attachmentService.listAttachments(
        context,
        packageDirectory: metadata.packageDirectory,
        query: const AttachmentListQuery(status: AttachmentStatus.voided),
      );
      expect(voided.items.single.status, AttachmentStatus.voided);

      final auditRows = authenticated.database.raw.select(
        '''
        SELECT action
        FROM audit_logs
        WHERE object_id = ?;
        ''',
        [attachmentId],
      );
      expect(
        auditRows.map((row) => row['action']),
        contains('attachment.export_plain_copy'),
      );
    },
  );
}
