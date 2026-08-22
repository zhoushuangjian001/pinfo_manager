import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:cryptography/cryptography.dart' hide Hmac;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart';

import '../../app/session/package_session.dart';
import '../../core/ids/id_generator.dart';
import '../common/trace_recorder.dart';
import '../common/write_context.dart';
import 'attachment_models.dart';

final attachmentServiceProvider = Provider<AttachmentService>(
  (ref) => AttachmentService(),
);

final attachmentListQueryProvider =
    StateProvider.autoDispose<AttachmentListQuery>(
      (ref) => const AttachmentListQuery(
        status: AttachmentStatus.active,
        pageSize: 30,
      ),
    );

final attachmentOverviewProvider =
    FutureProvider.autoDispose<AttachmentOverviewSnapshot>((ref) async {
      final context = ref.watch(currentWriteContextProvider);
      final session = ref.watch(packageSessionControllerProvider);
      final packagePath = session.packagePath;
      if (context == null || packagePath == null) {
        return const AttachmentOverviewSnapshot.empty();
      }
      final service = ref.watch(attachmentServiceProvider);
      final stats = await service.loadStats(
        context,
        packageDirectory: Directory(packagePath),
      );
      final issues = await service.listMissingProofIssues(context);
      return AttachmentOverviewSnapshot(
        stats: stats,
        missingProofIssues: issues,
      );
    });

final attachmentListProvider = FutureProvider.autoDispose<AttachmentListResult>(
  (ref) async {
    final query = ref.watch(attachmentListQueryProvider);
    final context = ref.watch(currentWriteContextProvider);
    final session = ref.watch(packageSessionControllerProvider);
    final packagePath = session.packagePath;
    if (context == null || packagePath == null) {
      return AttachmentListResult(query: query, total: 0, items: const []);
    }
    return ref
        .watch(attachmentServiceProvider)
        .listAttachments(
          context,
          packageDirectory: Directory(packagePath),
          query: query,
        );
  },
);

final attachmentCenterProvider = FutureProvider.autoDispose
    .family<AttachmentCenterSnapshot, AttachmentListQuery>((ref, query) async {
      final context = ref.watch(currentWriteContextProvider);
      final session = ref.watch(packageSessionControllerProvider);
      final packagePath = session.packagePath;
      if (context == null || packagePath == null) {
        return const AttachmentCenterSnapshot.empty();
      }
      return ref
          .watch(attachmentServiceProvider)
          .loadCenterSnapshot(
            context,
            packageDirectory: Directory(packagePath),
            query: query,
          );
    });

class AttachmentService {
  AttachmentService({
    IdGenerator idGenerator = const IdGenerator(),
    TraceRecorder traceRecorder = const TraceRecorder(),
  }) : _idGenerator = idGenerator,
       _traceRecorder = traceRecorder;

  final IdGenerator _idGenerator;
  final TraceRecorder _traceRecorder;

  static const maxAttachmentBytes = 50 * 1024 * 1024;
  static const _storageVersion = 1;

  Future<AttachmentCenterSnapshot> loadCenterSnapshot(
    WriteContext context, {
    required Directory packageDirectory,
    AttachmentListQuery query = const AttachmentListQuery(),
  }) async {
    final stats = await loadStats(context, packageDirectory: packageDirectory);
    final result = await listAttachments(
      context,
      packageDirectory: packageDirectory,
      query: query,
    );
    final issues = await listMissingProofIssues(context);
    return AttachmentCenterSnapshot(
      stats: stats,
      result: result,
      missingProofIssues: issues,
    );
  }

  Future<AttachmentStats> loadStats(
    WriteContext context, {
    required Directory packageDirectory,
  }) async {
    final database = context.database.raw;
    final row = database
        .select(
          '''
          SELECT
            COUNT(*) AS total_count,
            SUM(CASE WHEN attachment_status = ? THEN 1 ELSE 0 END) AS active_count,
            SUM(CASE WHEN attachment_status = ? THEN 1 ELSE 0 END) AS voided_count,
            SUM(CASE WHEN attachment_status = ? THEN 1 ELSE 0 END) AS deleted_count,
            COALESCE(SUM(size_bytes), 0) AS total_size_bytes
          FROM attachments;
          ''',
          [
            AttachmentStatus.active,
            AttachmentStatus.voided,
            AttachmentStatus.deleted,
          ],
        )
        .single;
    final unlinkedCount =
        database
                .select(
                  '''
              SELECT COUNT(*) AS count
              FROM attachments a
              WHERE a.attachment_status = ?
                AND NOT EXISTS (
                  SELECT 1
                  FROM attachment_links al
                  WHERE al.attachment_id = a.id AND al.status = 'active'
                );
              ''',
                  [AttachmentStatus.active],
                )
                .single['count']
            as int;
    final missingProofCount = await countMissingProofIssues(context);
    final missingFileCount = await _countMissingFiles(
      context,
      packageDirectory: packageDirectory,
    );
    return AttachmentStats(
      totalCount: row['total_count'] as int,
      activeCount: row['active_count'] as int? ?? 0,
      voidedCount: row['voided_count'] as int? ?? 0,
      deletedCount: row['deleted_count'] as int? ?? 0,
      unlinkedCount: unlinkedCount,
      missingFileCount: missingFileCount,
      missingProofCount: missingProofCount,
      totalSizeBytes: row['total_size_bytes'] as int? ?? 0,
    );
  }

  Future<AttachmentListResult> listAttachments(
    WriteContext context, {
    required Directory packageDirectory,
    AttachmentListQuery query = const AttachmentListQuery(),
  }) async {
    final normalized = query.normalized();
    final database = context.database.raw;
    final where = <String>[];
    final params = <Object?>[];

    if (normalized.status != null) {
      where.add('a.attachment_status = ?');
      params.add(normalized.status);
    }
    if (normalized.attachmentType != null) {
      where.add('a.attachment_type = ?');
      params.add(normalized.attachmentType);
    }
    if (normalized.objectType != null) {
      where.add('''
        EXISTS (
          SELECT 1 FROM attachment_links al
          WHERE al.attachment_id = a.id
            AND al.status = 'active'
            AND al.object_type = ?
        )
      ''');
      params.add(normalized.objectType);
    }
    if (normalized.onlyLinked) {
      where.add('''
        EXISTS (
          SELECT 1 FROM attachment_links al
          WHERE al.attachment_id = a.id AND al.status = 'active'
        )
      ''');
    }
    if (normalized.onlyUnlinked) {
      where.add('''
        NOT EXISTS (
          SELECT 1 FROM attachment_links al
          WHERE al.attachment_id = a.id AND al.status = 'active'
        )
      ''');
    }
    if (normalized.keyword != null) {
      final keyword = '%${_escapeLikePattern(normalized.keyword!)}%';
      where.add('''
        (
          a.original_name LIKE ? ESCAPE '^'
          OR a.content_hmac LIKE ? ESCAPE '^'
          OR EXISTS (
            SELECT 1
            FROM attachment_links al
            WHERE al.attachment_id = a.id
              AND (
                al.object_id LIKE ? ESCAPE '^'
                OR al.link_type LIKE ? ESCAPE '^'
              )
          )
        )
      ''');
      params.addAll([keyword, keyword, keyword, keyword]);
    }

    final whereSql = where.isEmpty ? '' : 'WHERE ${where.join(' AND ')}';
    final total =
        database.select('''
                  SELECT COUNT(*) AS count
                  FROM attachments a
                  $whereSql;
                  ''', params).single['count']
            as int;
    final totalPages = total == 0
        ? 1
        : ((total - 1) ~/ normalized.safePageSize) + 1;
    final effectivePage = normalized.safePage > totalPages
        ? totalPages
        : normalized.safePage;
    final effectiveQuery = normalized.copyWith(page: effectivePage);
    final rows = database.select(
      '''
      SELECT a.*, COALESCE(u.display_name, a.created_by) AS created_by_name
      FROM attachments a
      LEFT JOIN users u ON u.id = a.created_by
      $whereSql
      ORDER BY a.created_at DESC, a.id DESC
      LIMIT ? OFFSET ?;
      ''',
      [...params, effectiveQuery.safePageSize, effectiveQuery.offset],
    );

    final items = <AttachmentSummary>[];
    for (final row in rows) {
      final attachment = _attachmentFromRow(
        row,
        links: _linksForAttachment(database, row['id'] as String),
        packageDirectory: packageDirectory,
      );
      items.add(attachment);
    }
    return AttachmentListResult(
      query: effectiveQuery,
      total: total,
      items: List.unmodifiable(items),
    );
  }

  Future<List<AttachmentTargetOption>> searchTargets(
    WriteContext context, {
    required String objectType,
    String? keyword,
    int limit = AttachmentTargetSearchPolicy.resultLimit,
  }) async {
    final safeLimit = limit.clamp(1, AttachmentTargetSearchPolicy.resultLimit);
    final trimmed = AttachmentTargetSearchPolicy.normalize(keyword);
    final validationMessage = AttachmentTargetSearchPolicy.validationMessage(
      trimmed,
      objectType: objectType,
    );
    if (validationMessage != null) {
      throw AttachmentException(validationMessage);
    }
    final database = context.database.raw;
    if (objectType == AttachmentObjectType.person) {
      final escaped = _escapeLikePattern(trimmed);
      final containsLike = '%$escaped%';
      final prefixLike = '$escaped%';
      final canMatchIdCard = AttachmentTargetSearchPolicy.canMatchIdCard(
        trimmed,
      );
      final whereConditions = <String>[
        "p.name LIKE ? ESCAPE '^'",
        "h.household_no LIKE ? ESCAPE '^'",
      ];
      final whereParams = <Object?>[containsLike, prefixLike];
      late final String rankSql;
      late final List<Object?> rankParams;
      if (canMatchIdCard) {
        final identityKeyword = trimmed.toUpperCase();
        final identityPrefix = '${_escapeLikePattern(identityKeyword)}%';
        whereConditions.add("p.id_card_no LIKE ? ESCAPE '^'");
        whereParams.add(identityPrefix);
        rankSql = '''
          CASE
            WHEN p.id_card_no = ? OR p.name = ? OR h.household_no = ? THEN 1
            WHEN p.id_card_no LIKE ? ESCAPE '^'
              OR p.name LIKE ? ESCAPE '^'
              OR h.household_no LIKE ? ESCAPE '^' THEN 2
            ELSE 3
          END
        ''';
        rankParams = [
          identityKeyword,
          trimmed,
          trimmed,
          identityPrefix,
          prefixLike,
          prefixLike,
        ];
      } else {
        rankSql = '''
          CASE
            WHEN p.name = ? OR h.household_no = ? THEN 1
            WHEN p.name LIKE ? ESCAPE '^'
              OR h.household_no LIKE ? ESCAPE '^' THEN 2
            ELSE 3
          END
        ''';
        rankParams = [trimmed, trimmed, prefixLike, prefixLike];
      }
      final rows = database.select(
        '''
        SELECT p.id, p.name, p.gender, p.id_card_no, v.name AS village_name,
               h.household_no
        FROM persons p
        JOIN villages v ON v.id = p.current_village_id
        LEFT JOIN household_memberships hm
          ON hm.person_id = p.id AND hm.is_current = 1
        LEFT JOIN households h ON h.id = hm.household_id
        WHERE p.status <> 'deleted'
          AND (${whereConditions.join(' OR ')})
        ORDER BY $rankSql, p.updated_at DESC, p.name
        LIMIT ?;
        ''',
        [...whereParams, ...rankParams, safeLimit],
      );
      final today = DateTime.now();
      return [
        for (final row in rows)
          AttachmentTargetOption(
            objectType: AttachmentObjectType.person,
            objectId: row['id'] as String,
            label: row['name'] as String,
            detail:
                '${row['village_name']} · 户号 ${row['household_no'] ?? '未入户'} · 身份证号 ${_maskedIdCard(row['id_card_no'] as String?)}',
            gender: row['gender'] as String?,
            age: _ageFromIdCard(row['id_card_no'] as String?, today),
            villageName: row['village_name'] as String?,
            idCardDisplay: _maskedIdCard(row['id_card_no'] as String?),
            householdNo: row['household_no'] as String?,
          ),
      ];
    }

    if (objectType == AttachmentObjectType.household) {
      final escaped = _escapeLikePattern(trimmed);
      final containsLike = '%$escaped%';
      final prefixLike = '$escaped%';
      final rows = database.select(
        '''
        SELECT h.id, h.household_no, h.current_address, v.name AS village_name,
               t.name AS town_name,
               MAX(CASE WHEN hm.is_household_head = 1 THEN p.name END) AS head_name
        FROM households h
        JOIN villages v ON v.id = h.village_id
        JOIN towns t ON t.id = h.town_id
        LEFT JOIN household_memberships hm
          ON hm.household_id = h.id AND hm.is_current = 1
        LEFT JOIN persons p ON p.id = hm.person_id AND p.status <> 'deleted'
        WHERE h.household_status <> 'deleted'
          AND (
            h.household_no LIKE ? ESCAPE '^'
            OR h.current_address LIKE ? ESCAPE '^'
            OR (hm.is_household_head = 1 AND p.name LIKE ? ESCAPE '^')
          )
        GROUP BY h.id
        ORDER BY MIN(
          CASE
            WHEN h.household_no = ?
              OR (hm.is_household_head = 1 AND p.name = ?) THEN 1
            WHEN h.household_no LIKE ? ESCAPE '^'
              OR (hm.is_household_head = 1 AND p.name LIKE ? ESCAPE '^') THEN 2
            ELSE 3
          END
        ), h.updated_at DESC, h.household_no
        LIMIT ?;
        ''',
        [
          prefixLike,
          containsLike,
          containsLike,
          trimmed,
          trimmed,
          prefixLike,
          prefixLike,
          safeLimit,
        ],
      );
      return [
        for (final row in rows)
          AttachmentTargetOption(
            objectType: AttachmentObjectType.household,
            objectId: row['id'] as String,
            label: '户号 ${row['household_no']}',
            detail:
                '户主 ${row['head_name'] ?? '未设置'} · ${row['village_name']} · ${row['town_name']}',
            householdNo: row['household_no'] as String?,
            householdHeadName: row['head_name'] as String?,
            villageName: row['village_name'] as String?,
            townName: row['town_name'] as String?,
          ),
      ];
    }

    throw const AttachmentException('暂不支持该关联对象类型');
  }

  Future<String> uploadAttachment(
    WriteContext context, {
    required Directory packageDirectory,
    required UploadAttachmentInput input,
  }) async {
    _requirePackageDirectory(packageDirectory);
    final attachmentType = input.attachmentType.trim();
    if (!AttachmentTypeCatalog.all.contains(attachmentType)) {
      throw const AttachmentException('附件类型不合法');
    }
    final sourceFile = File(input.sourcePath);
    if (!sourceFile.existsSync()) {
      throw const AttachmentException('待上传文件不存在');
    }
    final sizeBytes = await sourceFile.length();
    if (sizeBytes <= 0) {
      throw const AttachmentException('不能上传空文件');
    }
    if (sizeBytes > maxAttachmentBytes) {
      throw const AttachmentException('单个附件不能超过 50MB');
    }

    final objectType = _blankToNull(input.objectType);
    final objectId = _blankToNull(input.objectId);
    final linkType =
        _blankToNull(input.linkType) ??
        AttachmentLinkTypeCatalog.defaultForAttachmentType(attachmentType);
    if ((objectType == null) != (objectId == null)) {
      throw const AttachmentException('关联对象类型和对象必须同时填写');
    }
    if (objectType != null) {
      _requireObject(context.database.raw, objectType, objectId!);
    }

    final plainBytes = await sourceFile.readAsBytes();
    final contentHmac = Hmac(
      sha256,
      context.hmacKey,
    ).convert(plainBytes).toString();
    final duplicateRows = context.database.raw.select(
      '''
      SELECT *
      FROM attachments
      WHERE content_hmac = ?
      LIMIT 1;
      ''',
      [contentHmac],
    );
    if (duplicateRows.isNotEmpty) {
      final existing = duplicateRows.first;
      final existingStatus = existing['attachment_status'] as String;
      if (existingStatus != AttachmentStatus.active) {
        throw AttachmentException(
          '已存在相同内容附件，当前状态为“${AttachmentStatus.label(existingStatus)}”，请先恢复后再关联。',
        );
      }
      final attachmentId = existing['id'] as String;
      if (objectType != null) {
        await linkAttachment(
          context,
          attachmentId: attachmentId,
          objectType: objectType,
          objectId: objectId!,
          linkType: linkType,
        );
      }
      _traceRecorder.recordAudit(
        context: context,
        logType: 'business',
        objectType: 'attachment',
        objectId: attachmentId,
        action: 'attachment.reuse_duplicate',
        detail: {
          'source_name': p.basename(sourceFile.path),
          'content_hmac': contentHmac,
        },
        now: DateTime.now().toUtc(),
      );
      return attachmentId;
    }

    final attachmentId = _idGenerator.newId();
    final encryptionKeyId = _currentEncryptionKeyId(context.database.raw);
    final originalName = p.basename(sourceFile.path);
    final mimeType = _mimeTypeFor(originalName);
    final encryptedPayload = await _encryptAttachment(plainBytes, context);
    final encryptedDigest = Hmac(
      sha256,
      context.hmacKey,
    ).convert(encryptedPayload).toString();
    final relativePath = p.join(
      'attachments',
      attachmentId.substring(0, 2),
      '$attachmentId.attachment',
    );
    final finalFile = File(p.join(packageDirectory.path, relativePath));
    final tempFile = File('${finalFile.path}.tmp');
    await finalFile.parent.create(recursive: true);
    if (await finalFile.exists()) {
      throw const AttachmentException('附件存储文件已存在，请稍后重试');
    }
    await tempFile.writeAsBytes(encryptedPayload, flush: true);

    final now = DateTime.now().toUtc();
    final timestamp = now.toIso8601String();
    final batchId = _traceRecorder.newBatchId();
    final database = context.database.raw;
    var finalFileWritten = false;
    database.execute('BEGIN IMMEDIATE;');
    try {
      database.execute(
        '''
        INSERT INTO attachments (
          id, original_name, attachment_type, storage_path, mime_type,
          size_bytes, content_hmac, encrypted_digest, encryption_key_id,
          attachment_status, created_at, created_by, object_version
        ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, 1);
        ''',
        [
          attachmentId,
          originalName,
          attachmentType,
          relativePath,
          mimeType,
          sizeBytes,
          contentHmac,
          encryptedDigest,
          encryptionKeyId,
          AttachmentStatus.active,
          timestamp,
          context.userId,
        ],
      );
      await tempFile.rename(finalFile.path);
      finalFileWritten = true;
      _traceRecorder.recordChange(
        context: context,
        objectType: 'attachment',
        objectId: attachmentId,
        operation: 'create',
        fieldChanges: {
          'after': {
            'original_name': originalName,
            'attachment_type': attachmentType,
            'storage_path': relativePath,
            'size_bytes': sizeBytes,
            'content_hmac': contentHmac,
            'encrypted_digest': encryptedDigest,
            'status': AttachmentStatus.active,
          },
        },
        baseObjectVersion: 0,
        newObjectVersion: 1,
        batchId: batchId,
        action: 'attachment.upload',
        now: now,
      );
      if (objectType != null) {
        _upsertLinkInsideTransaction(
          context,
          attachmentId: attachmentId,
          objectType: objectType,
          objectId: objectId!,
          linkType: linkType,
          batchId: batchId,
          now: now,
        );
      }
      database.execute('COMMIT;');
    } catch (error, stackTrace) {
      try {
        database.execute('ROLLBACK;');
      } catch (_) {
        // Keep the original upload failure; cleanup is best effort here.
      }
      try {
        if (await tempFile.exists()) await tempFile.delete();
        if (finalFileWritten && await finalFile.exists()) {
          await finalFile.delete();
        }
      } catch (_) {
        // Keep the original upload failure; cleanup is best effort here.
      }
      Error.throwWithStackTrace(error, stackTrace);
    }

    return attachmentId;
  }

  Future<void> linkAttachment(
    WriteContext context, {
    required String attachmentId,
    required String objectType,
    required String objectId,
    required String linkType,
  }) async {
    final database = context.database.raw;
    final attachment = _requireAttachment(database, attachmentId);
    if (attachment['attachment_status'] != AttachmentStatus.active) {
      throw const AttachmentException('只能关联有效附件');
    }
    _requireObject(database, objectType, objectId);
    if (!AttachmentLinkTypeCatalog.all.contains(linkType)) {
      throw const AttachmentException('附件关联类型不合法');
    }

    final now = DateTime.now().toUtc();
    final batchId = _traceRecorder.newBatchId();
    database.execute('BEGIN IMMEDIATE;');
    try {
      _upsertLinkInsideTransaction(
        context,
        attachmentId: attachmentId,
        objectType: objectType,
        objectId: objectId,
        linkType: linkType,
        batchId: batchId,
        now: now,
      );
      database.execute('COMMIT;');
    } catch (_) {
      database.execute('ROLLBACK;');
      rethrow;
    }
  }

  Future<void> setAttachmentStatus(
    WriteContext context, {
    required String attachmentId,
    required String status,
    String? reason,
  }) async {
    if (!AttachmentStatus.all.contains(status)) {
      throw const AttachmentException('附件状态不合法');
    }
    final database = context.database.raw;
    final attachment = _requireAttachment(database, attachmentId);
    final oldStatus = attachment['attachment_status'] as String;
    if (oldStatus == status) return;

    final now = DateTime.now().toUtc();
    final timestamp = now.toIso8601String();
    final batchId = _traceRecorder.newBatchId();
    final oldVersion = attachment['object_version'] as int? ?? 1;
    final newVersion = oldVersion + 1;
    database.execute('BEGIN IMMEDIATE;');
    try {
      database.execute(
        '''
        UPDATE attachments
        SET attachment_status = ?, object_version = ?
        WHERE id = ?;
        ''',
        [status, newVersion, attachmentId],
      );
      _traceRecorder.recordChange(
        context: context,
        objectType: 'attachment',
        objectId: attachmentId,
        operation: status == AttachmentStatus.deleted ? 'delete' : 'update',
        fieldChanges: {
          'attachment_status': {'before': oldStatus, 'after': status},
          if (_blankToNull(reason) != null) 'reason': _blankToNull(reason),
        },
        baseObjectVersion: oldVersion,
        newObjectVersion: newVersion,
        batchId: batchId,
        action: switch (status) {
          AttachmentStatus.active => 'attachment.restore',
          AttachmentStatus.voided => 'attachment.void',
          AttachmentStatus.deleted => 'attachment.delete',
          _ => 'attachment.status_change',
        },
        now: now,
      );
      _traceRecorder.recordAudit(
        context: context,
        logType: 'business',
        objectType: 'attachment',
        objectId: attachmentId,
        action: 'attachment.status_recorded',
        detail: {
          'from_status': oldStatus,
          'to_status': status,
          'reason': _blankToNull(reason),
          'recorded_at': timestamp,
        },
        now: now,
      );
      database.execute('COMMIT;');
    } catch (_) {
      database.execute('ROLLBACK;');
      rethrow;
    }
  }

  Future<AttachmentVerificationResult> verifyAttachment(
    WriteContext context, {
    required Directory packageDirectory,
    required String attachmentId,
  }) async {
    final attachment = _requireAttachment(context.database.raw, attachmentId);
    final file = File(
      p.join(packageDirectory.path, attachment['storage_path'] as String),
    );
    if (!await file.exists()) {
      return AttachmentVerificationResult(
        attachmentId: attachmentId,
        isValid: false,
        message: '附件文件缺失',
      );
    }
    final encryptedBytes = await file.readAsBytes();
    final encryptedDigest = Hmac(
      sha256,
      context.hmacKey,
    ).convert(encryptedBytes).toString();
    if (encryptedDigest != attachment['encrypted_digest']) {
      return AttachmentVerificationResult(
        attachmentId: attachmentId,
        isValid: false,
        message: '加密文件摘要不一致',
      );
    }
    try {
      final plainBytes = await _decryptAttachment(encryptedBytes, context);
      final contentHmac = Hmac(
        sha256,
        context.hmacKey,
      ).convert(plainBytes).toString();
      if (contentHmac != attachment['content_hmac']) {
        return AttachmentVerificationResult(
          attachmentId: attachmentId,
          isValid: false,
          message: '内容摘要不一致',
        );
      }
    } on Object catch (error) {
      return AttachmentVerificationResult(
        attachmentId: attachmentId,
        isValid: false,
        message: '附件解密失败：$error',
      );
    }

    _traceRecorder.recordAudit(
      context: context,
      logType: 'business',
      objectType: 'attachment',
      objectId: attachmentId,
      action: 'attachment.verify',
      detail: {'result': 'valid'},
      now: DateTime.now().toUtc(),
    );
    return AttachmentVerificationResult(
      attachmentId: attachmentId,
      isValid: true,
      message: '附件完整性通过',
    );
  }

  Future<Uint8List> readAttachmentBytes(
    WriteContext context, {
    required Directory packageDirectory,
    required String attachmentId,
  }) async {
    _requirePackageDirectory(packageDirectory);
    final attachment = _requireAttachment(context.database.raw, attachmentId);
    if (attachment['attachment_status'] != AttachmentStatus.active) {
      throw const AttachmentException('头像附件当前不可用');
    }
    final sourceFile = File(
      p.join(packageDirectory.path, attachment['storage_path'] as String),
    );
    if (!await sourceFile.exists()) {
      throw const AttachmentException('头像文件缺失');
    }
    final encryptedBytes = await sourceFile.readAsBytes();
    final encryptedDigest = Hmac(
      sha256,
      context.hmacKey,
    ).convert(encryptedBytes).toString();
    if (encryptedDigest != attachment['encrypted_digest']) {
      throw const AttachmentException('头像文件完整性校验失败');
    }
    final plainBytes = await _decryptAttachment(encryptedBytes, context);
    final contentHmac = Hmac(
      sha256,
      context.hmacKey,
    ).convert(plainBytes).toString();
    if (contentHmac != attachment['content_hmac']) {
      throw const AttachmentException('头像内容完整性校验失败');
    }
    return Uint8List.fromList(plainBytes);
  }

  Future<void> exportPlainCopy(
    WriteContext context, {
    required Directory packageDirectory,
    required String attachmentId,
    required File outputFile,
  }) async {
    final attachment = _requireAttachment(context.database.raw, attachmentId);
    if (attachment['attachment_status'] != AttachmentStatus.active) {
      throw const AttachmentException('只能导出有效附件');
    }
    if (await outputFile.exists()) {
      throw const AttachmentException('导出文件已存在，请更换文件名后重试');
    }
    final sourceFile = File(
      p.join(packageDirectory.path, attachment['storage_path'] as String),
    );
    if (!await sourceFile.exists()) {
      throw const AttachmentException('附件文件缺失，不能导出');
    }
    await outputFile.parent.create(recursive: true);
    final encryptedBytes = await sourceFile.readAsBytes();
    final plainBytes = await _decryptAttachment(encryptedBytes, context);
    final digest = Hmac(sha256, context.hmacKey).convert(plainBytes).toString();
    if (digest != attachment['content_hmac']) {
      throw const AttachmentException('附件内容摘要不一致，不能导出');
    }

    final tempFile = File('${outputFile.path}.$attachmentId.tmp');
    final now = DateTime.now().toUtc();
    final timestamp = now.toIso8601String();
    final exportId = _idGenerator.newId();
    final operationId = _traceRecorder.newBatchId();
    var finalFileWritten = false;
    final database = context.database.raw;
    database.execute('BEGIN IMMEDIATE;');
    try {
      database.execute(
        '''
        INSERT INTO batch_operations (
          id, operation_type, query_json, summary_json, status, created_by,
          created_at
        ) VALUES (?, 'attachment_export', ?, '{}', 'running', ?, ?);
        ''',
        [
          operationId,
          jsonEncode({'attachment_id': attachmentId}),
          context.userId,
          timestamp,
        ],
      );
      await tempFile.writeAsBytes(plainBytes, flush: true);
      if (await outputFile.exists()) {
        throw const AttachmentException('导出文件已存在，请更换文件名后重试');
      }
      await tempFile.rename(outputFile.path);
      finalFileWritten = true;
      database.execute(
        '''
        INSERT INTO export_logs (
          id, export_type, target_object_type, query_json, row_count,
          file_name, file_digest_hmac, created_by, created_at, batch_id
        ) VALUES (?, 'attachment_plain_copy', 'attachment', ?, 1, ?, ?, ?, ?, ?);
        ''',
        [
          exportId,
          jsonEncode({'attachment_id': attachmentId}),
          p.basename(outputFile.path),
          digest,
          context.userId,
          timestamp,
          operationId,
        ],
      );
      database.execute(
        '''
        UPDATE batch_operations
        SET summary_json = ?, status = 'committed', committed_at = ?
        WHERE id = ?;
        ''',
        [
          jsonEncode({
            'attachment_id': attachmentId,
            'source_name': attachment['original_name'] as String,
            'file_name': p.basename(outputFile.path),
            'file_digest_hmac': digest,
          }),
          timestamp,
          operationId,
        ],
      );
      _traceRecorder.recordAudit(
        context: context,
        logType: 'export',
        objectType: 'attachment',
        objectId: attachmentId,
        action: 'attachment.export_plain_copy',
        detail: {
          'export_id': exportId,
          'batch_id': operationId,
          'file_name': p.basename(outputFile.path),
          'file_digest_hmac': digest,
        },
        now: now,
      );
      database.execute('COMMIT;');
    } catch (error, stackTrace) {
      try {
        database.execute('ROLLBACK;');
      } catch (_) {
        // Keep the original export failure; cleanup is best effort here.
      }
      try {
        if (await tempFile.exists()) await tempFile.delete();
        if (finalFileWritten && await outputFile.exists()) {
          await outputFile.delete();
        }
      } catch (_) {
        // Keep the original export failure; cleanup is best effort here.
      }
      Error.throwWithStackTrace(error, stackTrace);
    }
  }

  Future<int> countMissingProofIssues(WriteContext context) async {
    final rows = await listMissingProofIssues(context, limit: 100000);
    return rows.length;
  }

  Future<List<AttachmentMissingProofIssue>> listMissingProofIssues(
    WriteContext context, {
    int limit = 20,
  }) async {
    final safeLimit = limit.clamp(1, 100000);
    final rows = context.database.raw.select(
      '''
      SELECT p.id, p.name, v.name AS village_name,
             CASE
               WHEN p.receives_dibao = 1 THEN 'dibao_proof'
               ELSE 'disability_proof'
             END AS issue_type
      FROM persons p
      JOIN villages v ON v.id = p.current_village_id
      WHERE p.status <> 'deleted'
        AND (
          (p.receives_dibao = 1 AND NOT EXISTS (
            SELECT 1
            FROM attachment_links al
            JOIN attachments a ON a.id = al.attachment_id
            WHERE al.object_type = 'person'
              AND al.object_id = p.id
              AND al.link_type = 'dibao_proof'
              AND al.status = 'active'
              AND a.attachment_status = 'active'
          ))
          OR
          (((p.disability_level IS NOT NULL AND p.disability_level <> '' AND p.disability_level <> 'none')
            OR (p.disability_type IS NOT NULL AND p.disability_type <> '' AND p.disability_type <> 'none'))
            AND NOT EXISTS (
              SELECT 1
              FROM attachment_links al
              JOIN attachments a ON a.id = al.attachment_id
              WHERE al.object_type = 'person'
                AND al.object_id = p.id
                AND al.link_type = 'disability_proof'
                AND al.status = 'active'
                AND a.attachment_status = 'active'
            ))
        )
      ORDER BY v.name, p.name
      LIMIT ?;
      ''',
      [safeLimit],
    );
    return [
      for (final row in rows)
        AttachmentMissingProofIssue(
          personId: row['id'] as String,
          personName: row['name'] as String,
          villageName: row['village_name'] as String,
          issueType: row['issue_type'] as String,
          issueLabel: AttachmentLinkTypeCatalog.label(
            row['issue_type'] as String,
          ),
        ),
    ];
  }

  void _upsertLinkInsideTransaction(
    WriteContext context, {
    required String attachmentId,
    required String objectType,
    required String objectId,
    required String linkType,
    required String batchId,
    required DateTime now,
  }) {
    final database = context.database.raw;
    final existingRows = database.select(
      '''
      SELECT *
      FROM attachment_links
      WHERE attachment_id = ?
        AND object_type = ?
        AND object_id = ?
        AND link_type = ?
      LIMIT 1;
      ''',
      [attachmentId, objectType, objectId, linkType],
    );
    if (existingRows.isNotEmpty) {
      final existing = existingRows.first;
      if (existing['status'] == 'active') return;
      database.execute(
        '''
        UPDATE attachment_links
        SET status = 'active'
        WHERE id = ?;
        ''',
        [existing['id']],
      );
      _traceRecorder.recordChange(
        context: context,
        objectType: 'attachment_link',
        objectId: existing['id'] as String,
        operation: 'restore',
        fieldChanges: {
          'status': {'before': existing['status'], 'after': 'active'},
          'attachment_id': attachmentId,
          'linked_object': {'object_type': objectType, 'object_id': objectId},
          'link_type': linkType,
        },
        baseObjectVersion: 1,
        newObjectVersion: 2,
        batchId: batchId,
        action: 'attachment.link.restore',
        now: now,
      );
      return;
    }

    final linkId = _idGenerator.newId();
    database.execute(
      '''
      INSERT INTO attachment_links (
        id, attachment_id, object_type, object_id, link_type, status,
        created_at, created_by, batch_id
      ) VALUES (?, ?, ?, ?, ?, 'active', ?, ?, ?);
      ''',
      [
        linkId,
        attachmentId,
        objectType,
        objectId,
        linkType,
        now.toIso8601String(),
        context.userId,
        batchId,
      ],
    );
    _traceRecorder.recordChange(
      context: context,
      objectType: 'attachment_link',
      objectId: linkId,
      operation: 'create',
      fieldChanges: {
        'after': {
          'attachment_id': attachmentId,
          'object_type': objectType,
          'object_id': objectId,
          'link_type': linkType,
          'status': 'active',
        },
      },
      baseObjectVersion: 0,
      newObjectVersion: 1,
      batchId: batchId,
      action: 'attachment.link.create',
      now: now,
    );
  }

  Row _requireAttachment(Database database, String attachmentId) {
    final rows = database.select(
      '''
      SELECT *
      FROM attachments
      WHERE id = ?
      LIMIT 1;
      ''',
      [attachmentId],
    );
    if (rows.isEmpty) {
      throw const AttachmentException('附件不存在');
    }
    return rows.first;
  }

  void _requireObject(Database database, String objectType, String objectId) {
    if (objectType == AttachmentObjectType.person) {
      final count =
          database
                  .select(
                    '''
                SELECT COUNT(*) AS count
                FROM persons
                WHERE id = ? AND status <> 'deleted';
                ''',
                    [objectId],
                  )
                  .single['count']
              as int;
      if (count == 0) throw const AttachmentException('关联人员不存在');
      return;
    }
    if (objectType == AttachmentObjectType.household) {
      final count =
          database
                  .select(
                    '''
                SELECT COUNT(*) AS count
                FROM households
                WHERE id = ? AND household_status <> 'deleted';
                ''',
                    [objectId],
                  )
                  .single['count']
              as int;
      if (count == 0) throw const AttachmentException('关联家庭不存在');
      return;
    }
    throw const AttachmentException('暂不支持该关联对象类型');
  }

  AttachmentSummary _attachmentFromRow(
    Row row, {
    required List<AttachmentLinkSummary> links,
    required Directory packageDirectory,
  }) {
    final storagePath = row['storage_path'] as String;
    final file = File(p.join(packageDirectory.path, storagePath));
    final fileExists = file.existsSync();
    final mimeType = row['mime_type'] as String;
    return AttachmentSummary(
      id: row['id'] as String,
      originalName: row['original_name'] as String,
      attachmentType: _attachmentTypeFromRow(row),
      mimeType: mimeType,
      sizeBytes: row['size_bytes'] as int,
      contentHmac: row['content_hmac'] as String,
      encryptedDigest: row['encrypted_digest'] as String,
      storagePath: storagePath,
      status: row['attachment_status'] as String,
      createdAt: DateTime.parse(row['created_at'] as String),
      createdBy:
          row['created_by_name'] as String? ?? row['created_by'] as String,
      links: links,
      fileExists: fileExists,
      integrityStatus: fileExists ? 'present' : 'missing_file',
    );
  }

  List<AttachmentLinkSummary> _linksForAttachment(
    Database database,
    String attachmentId,
  ) {
    final rows = database.select(
      '''
      SELECT *
      FROM attachment_links
      WHERE attachment_id = ?
      ORDER BY status = 'active' DESC, created_at DESC;
      ''',
      [attachmentId],
    );
    return [
      for (final row in rows)
        AttachmentLinkSummary(
          id: row['id'] as String,
          attachmentId: row['attachment_id'] as String,
          objectType: row['object_type'] as String,
          objectId: row['object_id'] as String,
          linkType: row['link_type'] as String,
          status: row['status'] as String,
          createdAt: DateTime.parse(row['created_at'] as String),
          objectLabel: _objectLabel(
            database,
            row['object_type'] as String,
            row['object_id'] as String,
          ),
        ),
    ];
  }

  String _objectLabel(Database database, String objectType, String objectId) {
    if (objectType == AttachmentObjectType.person) {
      final rows = database.select(
        '''
        SELECT p.name, v.name AS village_name
        FROM persons p
        JOIN villages v ON v.id = p.current_village_id
        WHERE p.id = ?
        LIMIT 1;
        ''',
        [objectId],
      );
      if (rows.isEmpty) return '人员已不存在';
      return '${rows.first['name']} · ${rows.first['village_name']}';
    }
    if (objectType == AttachmentObjectType.household) {
      final rows = database.select(
        '''
        SELECT h.household_no, v.name AS village_name
        FROM households h
        JOIN villages v ON v.id = h.village_id
        WHERE h.id = ?
        LIMIT 1;
        ''',
        [objectId],
      );
      if (rows.isEmpty) return '家庭已不存在';
      return '户号 ${rows.first['household_no']} · ${rows.first['village_name']}';
    }
    return objectId;
  }

  Future<int> _countMissingFiles(
    WriteContext context, {
    required Directory packageDirectory,
  }) async {
    var count = 0;
    final rows = context.database.raw.select(
      '''
      SELECT storage_path
      FROM attachments
      WHERE attachment_status <> ?;
      ''',
      [AttachmentStatus.deleted],
    );
    for (final row in rows) {
      final file = File(
        p.join(packageDirectory.path, row['storage_path'] as String),
      );
      if (!await file.exists()) count += 1;
    }
    return count;
  }

  String _currentEncryptionKeyId(Database database) {
    final rows = database.select('''
      SELECT encryption_key_id
      FROM package_meta
      LIMIT 1;
      ''');
    if (rows.isEmpty) return 'database_key';
    return rows.first['encryption_key_id'] as String;
  }

  Future<List<int>> _encryptAttachment(
    List<int> plainBytes,
    WriteContext context,
  ) async {
    final nonce = _randomBytes(12);
    final algorithm = AesGcm.with256bits();
    final box = await algorithm.encrypt(
      plainBytes,
      secretKey: SecretKey(context.hmacKey),
      nonce: nonce,
    );
    final payload = {
      'version': _storageVersion,
      'algorithm': 'aes_gcm_256',
      'nonce': base64Encode(box.nonce),
      'mac': base64Encode(box.mac.bytes),
      'cipher_text': base64Encode(box.cipherText),
    };
    return utf8.encode(jsonEncode(payload));
  }

  Future<List<int>> _decryptAttachment(
    List<int> encryptedBytes,
    WriteContext context,
  ) async {
    final decoded = jsonDecode(utf8.decode(encryptedBytes));
    if (decoded is! Map) {
      throw const AttachmentException('附件格式不正确');
    }
    if (decoded['version'] != _storageVersion ||
        decoded['algorithm'] != 'aes_gcm_256') {
      throw const AttachmentException('附件加密格式不支持');
    }
    final algorithm = AesGcm.with256bits();
    final box = SecretBox(
      base64Decode(decoded['cipher_text'] as String),
      nonce: base64Decode(decoded['nonce'] as String),
      mac: Mac(base64Decode(decoded['mac'] as String)),
    );
    return algorithm.decrypt(box, secretKey: SecretKey(context.hmacKey));
  }

  List<int> _randomBytes(int length) {
    final random = Random.secure();
    return List<int>.generate(length, (_) => random.nextInt(256));
  }

  void _requirePackageDirectory(Directory packageDirectory) {
    if (!packageDirectory.existsSync()) {
      throw const AttachmentException('数据包目录不存在');
    }
    final attachmentsDirectory = Directory(
      p.join(packageDirectory.path, 'attachments'),
    );
    if (!attachmentsDirectory.existsSync()) {
      throw const AttachmentException('附件目录不存在');
    }
  }
}

String _attachmentTypeFromRow(Row row) {
  final value = row['attachment_type'] as String?;
  if (value != null && AttachmentTypeCatalog.all.contains(value)) return value;
  return AttachmentTypeCatalog.other;
}

String _mimeTypeFor(String fileName) {
  return switch (p.extension(fileName).toLowerCase()) {
    '.pdf' => 'application/pdf',
    '.jpg' || '.jpeg' => 'image/jpeg',
    '.png' => 'image/png',
    '.webp' => 'image/webp',
    '.doc' => 'application/msword',
    '.docx' =>
      'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
    '.xls' => 'application/vnd.ms-excel',
    '.xlsx' =>
      'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
    '.csv' => 'text/csv',
    '.txt' => 'text/plain',
    _ => 'application/octet-stream',
  };
}

String? _blankToNull(String? value) {
  final trimmed = value?.trim();
  return trimmed == null || trimmed.isEmpty ? null : trimmed;
}

String _escapeLikePattern(String value) {
  return value
      .replaceAll('^', '^^')
      .replaceAll('%', '^%')
      .replaceAll('_', '^_');
}

String _maskedIdCard(String? value) {
  final normalized = value?.replaceAll(RegExp(r'\s+'), '');
  if (normalized == null || normalized.isEmpty) return '未登记';
  if (normalized.length <= 10) return normalized;
  final masked = List.filled(normalized.length - 10, '*').join();
  return '${normalized.substring(0, 6)}$masked${normalized.substring(normalized.length - 4)}';
}

int? _ageFromIdCard(String? value, DateTime today) {
  final normalized = value?.replaceAll(RegExp(r'\s+'), '');
  if (normalized == null) return null;

  final birthDigits = switch (normalized.length) {
    18 => normalized.substring(6, 14),
    15 => '19${normalized.substring(6, 12)}',
    _ => null,
  };
  if (birthDigits == null || !RegExp(r'^\d{8}$').hasMatch(birthDigits)) {
    return null;
  }

  final year = int.parse(birthDigits.substring(0, 4));
  final month = int.parse(birthDigits.substring(4, 6));
  final day = int.parse(birthDigits.substring(6, 8));
  final birthDate = DateTime(year, month, day);
  if (birthDate.year != year ||
      birthDate.month != month ||
      birthDate.day != day) {
    return null;
  }

  var age = today.year - birthDate.year;
  final birthdayPassed =
      today.month > birthDate.month ||
      (today.month == birthDate.month && today.day >= birthDate.day);
  if (!birthdayPassed) age -= 1;
  return age >= 0 && age <= 150 ? age : null;
}
