import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart';

import '../../app/session/package_session.dart';
import '../../core/ids/id_generator.dart';
import '../annual/annual_models.dart';
import '../common/trace_recorder.dart';
import '../common/write_context.dart';
import '../query/query_models.dart';
import '../query/query_service.dart';
import 'report_models.dart';

final reportServiceProvider = Provider<ReportService>((ref) => ReportService());

final reportCenterSnapshotProvider =
    FutureProvider.autoDispose<ReportCenterSnapshot>((ref) async {
      final context = ref.watch(currentWriteContextProvider);
      if (context == null) return const ReportCenterSnapshot.empty();
      return ref.watch(reportServiceProvider).loadCenterSnapshot(context);
    });

final activeReportTemplatesProvider =
    FutureProvider.autoDispose<List<ReportTemplate>>((ref) async {
      final context = ref.watch(currentWriteContextProvider);
      if (context == null) return const <ReportTemplate>[];
      return ref
          .watch(reportServiceProvider)
          .listTemplates(context, includeInactive: false);
    });

final reportTemplateManagementProvider =
    FutureProvider.autoDispose<List<ReportTemplate>>((ref) async {
      final context = ref.watch(currentWriteContextProvider);
      if (context == null) return const <ReportTemplate>[];
      return ref
          .watch(reportServiceProvider)
          .listTemplates(context, includeInactive: true);
    });

final recentReportExportsProvider =
    FutureProvider.autoDispose<List<ReportExportLog>>((ref) async {
      final context = ref.watch(currentWriteContextProvider);
      if (context == null) return const <ReportExportLog>[];
      return ref.watch(reportServiceProvider).listExportLogs(context);
    });

final reportPreviewProvider = FutureProvider.autoDispose
    .family<ReportPreview, ReportTemplatePreviewRequest>((ref, request) async {
      final context = ref.watch(currentWriteContextProvider);
      if (context == null) {
        throw const ReportException('请先打开并登录数据包');
      }
      return ref.watch(reportServiceProvider).preview(context, request);
    });

class ReportService {
  ReportService({
    AdvancedQueryService queryService = const AdvancedQueryService(),
    IdGenerator idGenerator = const IdGenerator(),
    TraceRecorder traceRecorder = const TraceRecorder(),
  }) : _queryService = queryService,
       _idGenerator = idGenerator,
       _traceRecorder = traceRecorder;

  final AdvancedQueryService _queryService;
  final IdGenerator _idGenerator;
  final TraceRecorder _traceRecorder;

  Future<ReportCenterSnapshot> loadCenterSnapshot(WriteContext context) async {
    await ensureDefaultTemplates(context);
    final templates = await listTemplates(context, includeInactive: false);
    final logs = await listExportLogs(context, limit: 10);
    return ReportCenterSnapshot(templates: templates, recentExports: logs);
  }

  Future<void> ensureDefaultTemplates(WriteContext context) async {
    _insertMissingDefaultTemplates(
      context,
      action: 'reports.seed_default_templates',
    );
  }

  Future<void> restoreDefaultTemplates(WriteContext context) async {
    _insertMissingDefaultTemplates(
      context,
      action: 'reports.restore_default_templates',
    );
  }

  void _insertMissingDefaultTemplates(
    WriteContext context, {
    required String action,
  }) {
    final database = context.database.raw;
    final missing = _missingDefaultTemplates(database);
    if (missing.isEmpty) return;

    final now = DateTime.now().toUtc();
    final timestamp = now.toIso8601String();
    database.execute('BEGIN IMMEDIATE;');
    try {
      for (final template in missing) {
        database.execute(
          '''
          INSERT INTO report_templates (
            id, name, template_type, template_version, definition_json, status,
            created_by, created_at, updated_at
          ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?);
          ''',
          [
            _idGenerator.newId(),
            template.name,
            template.templateType,
            _nextVersionForName(database, template.name),
            jsonEncode(template.definition.toJson()),
            ReportTemplateStatus.active,
            context.userId,
            timestamp,
            timestamp,
          ],
        );
      }
      _traceRecorder.recordAudit(
        context: context,
        logType: 'business',
        objectType: 'report_template',
        objectId: null,
        action: action,
        detail: {
          'template_count': missing.length,
          'template_names': [for (final item in missing) item.name],
        },
        now: now,
      );
      database.execute('COMMIT;');
    } catch (_) {
      database.execute('ROLLBACK;');
      rethrow;
    }
  }

  List<_BuiltinReportTemplate> _missingDefaultTemplates(Database database) {
    final existingBuiltinKeys = {
      for (final row in database.select(
        '''
        SELECT definition_json
        FROM report_templates
        WHERE status IN (?, ?);
        ''',
        [ReportTemplateStatus.active, ReportTemplateStatus.inactive],
      ))
        _definitionFromJson(row['definition_json'] as String).builtinKey,
    }..remove(null);

    return _defaultTemplates
        .where(
          (item) => !existingBuiltinKeys.contains(item.definition.builtinKey),
        )
        .toList();
  }

  Future<List<ReportTemplate>> listTemplates(
    WriteContext context, {
    bool includeInactive = true,
    bool includeDeleted = false,
  }) async {
    await ensureDefaultTemplates(context);
    final rows = context.database.raw.select(
      '''
      SELECT *
      FROM report_templates
      WHERE (? = 1 OR status = ?)
        AND (? = 1 OR status <> ?)
      ORDER BY
        CASE status
          WHEN 'active' THEN 0
          WHEN 'inactive' THEN 1
          WHEN 'superseded' THEN 2
          ELSE 3
        END,
        name COLLATE NOCASE,
        template_version DESC,
        updated_at DESC;
      ''',
      [
        includeInactive ? 1 : 0,
        ReportTemplateStatus.active,
        includeDeleted ? 1 : 0,
        ReportTemplateStatus.deleted,
      ],
    );
    return [for (final row in rows) _templateFromRow(row)];
  }

  Future<List<ReportExportLog>> listExportLogs(
    WriteContext context, {
    int limit = 30,
  }) async {
    final safeLimit = limit.clamp(1, 200);
    final rows = context.database.raw.select(
      '''
      SELECT e.*, rt.name AS template_name, u.display_name AS user_name
      FROM export_logs e
      LEFT JOIN report_templates rt ON rt.id = e.template_id
      LEFT JOIN users u ON u.id = e.created_by
      ORDER BY e.created_at DESC, e.id DESC
      LIMIT ?;
      ''',
      [safeLimit],
    );
    return [for (final row in rows) _exportLogFromRow(row)];
  }

  Future<ReportPreview> preview(
    WriteContext context,
    ReportTemplatePreviewRequest request,
  ) async {
    final template = _requireTemplate(context.database.raw, request.templateId);
    if (template.status == ReportTemplateStatus.deleted) {
      throw const ReportException('报表模板已删除');
    }
    final criteria = template.criteriaFor(
      year: request.year,
      villageIdOverride: request.villageId,
    );
    final result = await _queryService.searchPeople(context, criteria);
    return ReportPreview(
      template: template,
      criteria: criteria,
      rows: result.rows,
    );
  }

  Future<ReportExportResult> exportTemplateCsv(
    WriteContext context, {
    required String templateId,
    required int year,
    required File outputFile,
    String? villageId,
    List<String>? columns,
  }) async {
    final preview = await this.preview(
      context,
      ReportTemplatePreviewRequest(
        templateId: templateId,
        year: year,
        villageId: villageId,
      ),
    );
    final parent = outputFile.parent;
    if (!await parent.exists()) {
      throw const ReportException('导出目录不存在');
    }

    final exportColumns = _normalizeExportColumns(preview.template, columns);
    final exportQuery = {
      ...preview.criteria.toJson(),
      'export_columns': exportColumns,
    };
    final csvText = _buildCsv(preview, exportColumns);
    final bytes = utf8.encode(csvText);
    final digest = Hmac(sha256, context.hmacKey).convert(bytes).toString();

    final now = DateTime.now().toUtc();
    final timestamp = now.toIso8601String();
    final exportId = _idGenerator.newId();
    final operationId = _traceRecorder.newBatchId();
    final fileName = p.basename(outputFile.path);
    final tempFile = File('${outputFile.path}.$exportId.tmp');
    if (await outputFile.exists()) {
      throw const ReportException('导出文件已存在，请更换文件名后重试');
    }
    final summary = {
      'operation_id': operationId,
      'operation_type': 'report_template_csv',
      'template_id': preview.template.id,
      'template_name': preview.template.name,
      'template_version': preview.template.templateVersion,
      'row_count': preview.rowCount,
      'columns': exportColumns,
      'file_name': fileName,
      'file_digest_hmac': digest,
    };

    final database = context.database.raw;
    var finalFileWritten = false;
    database.execute('BEGIN IMMEDIATE;');
    try {
      database.execute(
        '''
        INSERT INTO batch_operations (
          id, operation_type, query_json, summary_json, status, created_by,
          created_at
        ) VALUES (?, 'report_template_csv', ?, '{}', 'running', ?, ?);
        ''',
        [operationId, jsonEncode(exportQuery), context.userId, timestamp],
      );
      await tempFile.writeAsBytes(bytes, flush: true);
      if (await outputFile.exists()) {
        throw const ReportException('导出文件已存在，请更换文件名后重试');
      }
      await tempFile.rename(outputFile.path);
      finalFileWritten = true;
      database.execute(
        '''
        INSERT INTO export_logs (
          id, export_type, target_object_type, query_json, row_count,
          file_name, file_digest_hmac, template_id, template_version,
          created_by, created_at, batch_id
        ) VALUES (?, 'report_csv', 'person', ?, ?, ?, ?, ?, ?, ?, ?, ?);
        ''',
        [
          exportId,
          jsonEncode(exportQuery),
          preview.rowCount,
          fileName,
          digest,
          preview.template.id,
          preview.template.templateVersion,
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
        [jsonEncode(summary), timestamp, operationId],
      );
      _traceRecorder.recordAudit(
        context: context,
        logType: 'export',
        objectType: 'export_log',
        objectId: exportId,
        action: 'reports.export_template_csv',
        detail: {
          ...summary,
          'query': exportQuery,
          'file_path': outputFile.path,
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
        if (await tempFile.exists()) {
          await tempFile.delete();
        }
        if (finalFileWritten && await outputFile.exists()) {
          await outputFile.delete();
        }
      } catch (_) {
        // Keep the original export failure; cleanup is best effort here.
      }
      Error.throwWithStackTrace(error, stackTrace);
    }

    return ReportExportResult(
      exportId: exportId,
      filePath: outputFile.path,
      fileName: fileName,
      rowCount: preview.rowCount,
      fileDigestHmac: digest,
    );
  }

  Future<String> createTemplate(
    WriteContext context,
    ReportTemplateDraft draft,
  ) async {
    final normalized = _validateDraft(draft);
    final database = context.database.raw;
    final now = DateTime.now().toUtc();
    final timestamp = now.toIso8601String();
    final id = _idGenerator.newId();
    final version = _nextVersionForName(database, normalized.name);

    database.execute('BEGIN IMMEDIATE;');
    try {
      database.execute(
        '''
        INSERT INTO report_templates (
          id, name, template_type, template_version, definition_json, status,
          created_by, created_at, updated_at
        ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?);
        ''',
        [
          id,
          normalized.name,
          normalized.templateType,
          version,
          jsonEncode(normalized.definition.toJson()),
          ReportTemplateStatus.active,
          context.userId,
          timestamp,
          timestamp,
        ],
      );
      _traceRecorder.recordAudit(
        context: context,
        logType: 'business',
        objectType: 'report_template',
        objectId: id,
        action: 'reports.template.create',
        detail: {
          'name': normalized.name,
          'template_type': normalized.templateType,
          'template_version': version,
          'definition': normalized.definition.toJson(),
        },
        now: now,
      );
      database.execute('COMMIT;');
    } catch (_) {
      database.execute('ROLLBACK;');
      rethrow;
    }
    return id;
  }

  Future<String> createTemplateVersion(
    WriteContext context, {
    required String templateId,
    required ReportTemplateDraft draft,
  }) async {
    final database = context.database.raw;
    final current = _requireTemplate(database, templateId);
    if (current.status == ReportTemplateStatus.deleted) {
      throw const ReportException('已删除模板不能编辑');
    }
    if (current.status == ReportTemplateStatus.superseded) {
      throw const ReportException('历史版本不能编辑');
    }
    final normalized = _validateDraft(draft);
    final definition = ReportTemplateDefinition(
      description: normalized.description,
      builtinKey: normalized.builtinKey ?? current.definition.builtinKey,
      criteriaJson: normalized.criteriaJson,
      columns: normalized.columns,
    );
    final now = DateTime.now().toUtc();
    final timestamp = now.toIso8601String();
    final id = _idGenerator.newId();
    final version = _nextVersionForEdit(database, current, normalized.name);

    database.execute('BEGIN IMMEDIATE;');
    try {
      database.execute(
        '''
        UPDATE report_templates
        SET status = ?, updated_at = ?
        WHERE id = ? AND status <> ?;
        ''',
        [
          ReportTemplateStatus.superseded,
          timestamp,
          current.id,
          ReportTemplateStatus.deleted,
        ],
      );
      database.execute(
        '''
        INSERT INTO report_templates (
          id, name, template_type, template_version, definition_json, status,
          created_by, created_at, updated_at
        ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?);
        ''',
        [
          id,
          normalized.name,
          normalized.templateType,
          version,
          jsonEncode(definition.toJson()),
          ReportTemplateStatus.active,
          context.userId,
          timestamp,
          timestamp,
        ],
      );
      _traceRecorder.recordAudit(
        context: context,
        logType: 'business',
        objectType: 'report_template',
        objectId: id,
        action: 'reports.template.create_version',
        detail: {
          'previous_template_id': current.id,
          'previous_template_version': current.templateVersion,
          'name': normalized.name,
          'template_type': normalized.templateType,
          'template_version': version,
          'definition': definition.toJson(),
        },
        now: now,
      );
      database.execute('COMMIT;');
    } catch (_) {
      database.execute('ROLLBACK;');
      rethrow;
    }
    return id;
  }

  Future<void> setTemplateActive(
    WriteContext context, {
    required String templateId,
    required bool isActive,
  }) async {
    final database = context.database.raw;
    final template = _requireTemplate(database, templateId);
    if (template.status == ReportTemplateStatus.deleted) {
      throw const ReportException('已删除模板不能变更状态');
    }
    if (template.status == ReportTemplateStatus.superseded) {
      throw const ReportException('历史版本不能变更启停状态');
    }
    final nextStatus = isActive
        ? ReportTemplateStatus.active
        : ReportTemplateStatus.inactive;
    if (template.status == nextStatus) return;

    final now = DateTime.now().toUtc();
    final timestamp = now.toIso8601String();
    database.execute('BEGIN IMMEDIATE;');
    try {
      database.execute(
        '''
        UPDATE report_templates
        SET status = ?, updated_at = ?
        WHERE id = ?;
        ''',
        [nextStatus, timestamp, templateId],
      );
      _traceRecorder.recordAudit(
        context: context,
        logType: 'business',
        objectType: 'report_template',
        objectId: templateId,
        action: isActive
            ? 'reports.template.activate'
            : 'reports.template.deactivate',
        detail: {
          'from_status': template.status,
          'to_status': nextStatus,
          'name': template.name,
          'template_version': template.templateVersion,
        },
        now: now,
      );
      database.execute('COMMIT;');
    } catch (_) {
      database.execute('ROLLBACK;');
      rethrow;
    }
  }

  Future<void> deleteTemplate(
    WriteContext context, {
    required String templateId,
  }) async {
    final database = context.database.raw;
    final template = _requireTemplate(database, templateId);
    if (template.status == ReportTemplateStatus.deleted) return;

    final now = DateTime.now().toUtc();
    final timestamp = now.toIso8601String();
    database.execute('BEGIN IMMEDIATE;');
    try {
      database.execute(
        '''
        UPDATE report_templates
        SET status = ?, updated_at = ?
        WHERE id = ?;
        ''',
        [ReportTemplateStatus.deleted, timestamp, templateId],
      );
      _traceRecorder.recordAudit(
        context: context,
        logType: 'business',
        objectType: 'report_template',
        objectId: templateId,
        action: 'reports.template.delete',
        detail: {
          'from_status': template.status,
          'name': template.name,
          'template_version': template.templateVersion,
        },
        now: now,
      );
      database.execute('COMMIT;');
    } catch (_) {
      database.execute('ROLLBACK;');
      rethrow;
    }
  }

  ReportTemplate _requireTemplate(Database database, String templateId) {
    final rows = database.select(
      '''
      SELECT *
      FROM report_templates
      WHERE id = ?
      LIMIT 1;
      ''',
      [templateId],
    );
    if (rows.isEmpty) {
      throw const ReportException('报表模板不存在');
    }
    return _templateFromRow(rows.first);
  }

  int _nextVersionForName(Database database, String name) {
    final row = database
        .select(
          '''
          SELECT COALESCE(MAX(template_version), 0) + 1 AS next_version
          FROM report_templates
          WHERE name = ?;
          ''',
          [name],
        )
        .single;
    return row['next_version'] as int;
  }

  int _nextVersionForEdit(
    Database database,
    ReportTemplate current,
    String nextName,
  ) {
    final nextByName = _nextVersionForName(database, nextName);
    final nextByCurrent = current.templateVersion + 1;
    return nextByName > nextByCurrent ? nextByName : nextByCurrent;
  }

  ReportTemplateDraft _validateDraft(ReportTemplateDraft draft) {
    final name = draft.name.trim();
    final description = draft.description.trim();
    if (name.isEmpty) {
      throw const ReportException('模板名称不能为空');
    }
    if (!ReportTemplateType.all.contains(draft.templateType)) {
      throw const ReportException('模板类型不合法');
    }
    final columns = [
      for (final column in draft.columns)
        if (column.trim().isNotEmpty) column.trim(),
    ];
    if (columns.isEmpty) {
      throw const ReportException('报表至少需要选择一个字段');
    }
    final invalidColumns = columns
        .where((column) => !ReportColumnCatalog.all.contains(column))
        .toList();
    if (invalidColumns.isNotEmpty) {
      throw ReportException('报表字段不合法：${invalidColumns.join('、')}');
    }
    return ReportTemplateDraft(
      name: name,
      templateType: draft.templateType,
      description: description,
      criteriaJson: {...draft.criteriaJson},
      columns: columns.toSet().toList(),
      builtinKey: _blankToNull(draft.builtinKey),
    );
  }

  ReportTemplate _templateFromRow(Row row) {
    return ReportTemplate(
      id: row['id'] as String,
      name: row['name'] as String,
      templateType: row['template_type'] as String,
      templateVersion: row['template_version'] as int,
      definition: _definitionFromJson(row['definition_json'] as String),
      status: row['status'] as String,
      createdBy: row['created_by'] as String,
      createdAt: DateTime.parse(row['created_at'] as String),
      updatedAt: DateTime.parse(row['updated_at'] as String),
    );
  }

  ReportTemplateDefinition _definitionFromJson(String jsonText) {
    try {
      final decoded = jsonDecode(jsonText);
      if (decoded is Map) {
        return ReportTemplateDefinition.fromJson({
          for (final entry in decoded.entries)
            entry.key.toString(): entry.value,
        });
      }
    } catch (_) {
      // Fall through to a defensive default so a bad template does not crash
      // the whole report center list.
    }
    return const ReportTemplateDefinition(
      description: '模板定义无法解析，请编辑后重新保存。',
      criteriaJson: <String, Object?>{},
      columns: ReportColumnCatalog.defaultColumns,
    );
  }

  ReportExportLog _exportLogFromRow(Row row) {
    return ReportExportLog(
      id: row['id'] as String,
      exportType: row['export_type'] as String,
      targetObjectType: row['target_object_type'] as String,
      queryJson: row['query_json'] as String?,
      rowCount: row['row_count'] as int,
      fileName: row['file_name'] as String,
      fileDigestHmac: row['file_digest_hmac'] as String,
      templateId: row['template_id'] as String?,
      templateName: row['template_name'] as String?,
      templateVersion: row['template_version'] as int?,
      createdBy: row['user_name'] as String? ?? row['created_by'] as String,
      createdAt: DateTime.parse(row['created_at'] as String),
      batchId: row['batch_id'] as String?,
    );
  }

  List<String> _normalizeExportColumns(
    ReportTemplate template,
    List<String>? requestedColumns,
  ) {
    final source = requestedColumns ?? template.definition.columns;
    final columns = <String>{
      for (final column in source)
        if (column.trim().isNotEmpty) column.trim(),
    }.toList();
    if (columns.isEmpty) {
      throw const ReportException('至少选择一个导出字段');
    }
    final invalidColumns = columns
        .where((column) => !ReportColumnCatalog.all.contains(column))
        .toList();
    if (invalidColumns.isNotEmpty) {
      throw ReportException('导出字段无效：${invalidColumns.join('、')}');
    }
    return columns;
  }

  String _buildCsv(ReportPreview preview, List<String> columns) {
    final lines = <List<Object?>>[
      [for (final column in columns) ReportColumnCatalog.label(column)],
      for (final row in preview.rows)
        [
          for (final column in columns)
            ReportColumnCatalog.valueFor(column, preview.criteria, row),
        ],
    ];
    return '\ufeff${lines.map((row) => row.map(_csvCell).join(',')).join('\n')}\n';
  }

  String _csvCell(Object? value) {
    final text = value?.toString() ?? '';
    final safeText = _protectSpreadsheetFormula(text);
    final escaped = safeText.replaceAll('"', '""');
    return '"$escaped"';
  }

  String _protectSpreadsheetFormula(String text) {
    if (text.isEmpty) return text;
    return switch (text[0]) {
      '=' || '+' || '-' || '@' => "'$text",
      _ => text,
    };
  }
}

String? _blankToNull(String? value) {
  final trimmed = value?.trim();
  return trimmed == null || trimmed.isEmpty ? null : trimmed;
}

class _BuiltinReportTemplate {
  const _BuiltinReportTemplate({
    required this.name,
    required this.templateType,
    required this.definition,
  });

  final String name;
  final String templateType;
  final ReportTemplateDefinition definition;
}

const _defaultTemplates = [
  _BuiltinReportTemplate(
    name: '全镇人口基础名册',
    templateType: ReportTemplateType.personRoster,
    definition: ReportTemplateDefinition(
      builtinKey: 'town_person_roster',
      description: '按年度导出全镇人口基础名册，适合常规摸底、纸质核对和村级分发。',
      criteriaJson: {
        'security_type': AnnualRecordOptions.defaultSecurityType,
        'household_filter': 'any',
      },
      columns: ReportColumnCatalog.defaultColumns,
    ),
  ),
  _BuiltinReportTemplate(
    name: '医保未缴核查表',
    templateType: ReportTemplateType.insurance,
    definition: ReportTemplateDefinition(
      builtinKey: 'medical_unpaid_check',
      description: '筛出年度医保未缴人员，便于村干部逐户核实缴费状态。',
      criteriaJson: {
        'security_type': AnnualRecordOptions.defaultSecurityType,
        'household_filter': 'any',
        'medical_status': 'unpaid',
      },
      columns: [
        ReportColumnCatalog.year,
        ReportColumnCatalog.name,
        ReportColumnCatalog.gender,
        ReportColumnCatalog.idCardNo,
        ReportColumnCatalog.villageName,
        ReportColumnCatalog.householdNo,
        ReportColumnCatalog.relationToHead,
        ReportColumnCatalog.medicalStatus,
        ReportColumnCatalog.tags,
        ReportColumnCatalog.issues,
      ],
    ),
  ),
  _BuiltinReportTemplate(
    name: '教育劳动力台账',
    templateType: ReportTemplateType.personRoster,
    definition: ReportTemplateDefinition(
      builtinKey: 'education_labor_roster',
      description: '导出学历、在校、婚姻、劳动能力、就业状态和特殊群体摘要，用于人口结构摸底。',
      criteriaJson: {
        'security_type': AnnualRecordOptions.defaultSecurityType,
        'household_filter': 'any',
      },
      columns: [
        ReportColumnCatalog.year,
        ReportColumnCatalog.name,
        ReportColumnCatalog.gender,
        ReportColumnCatalog.idCardNo,
        ReportColumnCatalog.villageName,
        ReportColumnCatalog.householdNo,
        ReportColumnCatalog.educationLevel,
        ReportColumnCatalog.schoolStatus,
        ReportColumnCatalog.maritalStatus,
        ReportColumnCatalog.workAbilityStatus,
        ReportColumnCatalog.employmentStatus,
        ReportColumnCatalog.specialGroups,
      ],
    ),
  ),
  _BuiltinReportTemplate(
    name: '特殊群体帮扶台账',
    templateType: ReportTemplateType.personRoster,
    definition: ReportTemplateDefinition(
      builtinKey: 'special_group_roster',
      description: '导出低保、特困、残疾、留守儿童和退役军人等重点对象。',
      criteriaJson: {
        'security_type': AnnualRecordOptions.defaultSecurityType,
        'household_filter': 'any',
        'special_group_only': true,
      },
      columns: [
        ReportColumnCatalog.year,
        ReportColumnCatalog.name,
        ReportColumnCatalog.gender,
        ReportColumnCatalog.idCardNo,
        ReportColumnCatalog.villageName,
        ReportColumnCatalog.householdNo,
        ReportColumnCatalog.relationToHead,
        ReportColumnCatalog.specialGroups,
        ReportColumnCatalog.tags,
        ReportColumnCatalog.issues,
      ],
    ),
  ),
  _BuiltinReportTemplate(
    name: '社保未录入核查表',
    templateType: ReportTemplateType.insurance,
    definition: ReportTemplateDefinition(
      builtinKey: 'social_missing_check',
      description: '筛出当前年度指定社保险种未录入人员，辅助补齐年度社保台账。',
      criteriaJson: {
        'security_type': AnnualRecordOptions.defaultSecurityType,
        'household_filter': 'any',
        'social_status': 'not_recorded',
      },
      columns: [
        ReportColumnCatalog.year,
        ReportColumnCatalog.securityType,
        ReportColumnCatalog.name,
        ReportColumnCatalog.gender,
        ReportColumnCatalog.idCardNo,
        ReportColumnCatalog.villageName,
        ReportColumnCatalog.householdNo,
        ReportColumnCatalog.socialStatus,
        ReportColumnCatalog.tags,
        ReportColumnCatalog.issues,
      ],
    ),
  ),
  _BuiltinReportTemplate(
    name: '数据异常核查表',
    templateType: ReportTemplateType.dataQuality,
    definition: ReportTemplateDefinition(
      builtinKey: 'data_quality_check',
      description: '集中导出未入户、缺身份证、死亡仍参保等问题人员，便于闭环整改。',
      criteriaJson: {
        'security_type': AnnualRecordOptions.defaultSecurityType,
        'household_filter': 'any',
        'issue_codes': QueryIssueOptions.all,
      },
      columns: [
        ReportColumnCatalog.year,
        ReportColumnCatalog.name,
        ReportColumnCatalog.gender,
        ReportColumnCatalog.idCardNo,
        ReportColumnCatalog.populationStatus,
        ReportColumnCatalog.villageName,
        ReportColumnCatalog.householdNo,
        ReportColumnCatalog.medicalStatus,
        ReportColumnCatalog.socialStatus,
        ReportColumnCatalog.tags,
        ReportColumnCatalog.issues,
      ],
    ),
  ),
];
