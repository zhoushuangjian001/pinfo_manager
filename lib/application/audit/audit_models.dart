class AuditQuery {
  const AuditQuery({
    this.category = AuditLogCategory.all,
    this.objectType,
    this.account,
    this.batchId,
    this.keyword,
    this.startedAt,
    this.endedAt,
    this.limit = 80,
  });

  final String category;
  final String? objectType;
  final String? account;
  final String? batchId;
  final String? keyword;
  final DateTime? startedAt;
  final DateTime? endedAt;
  final int limit;

  AuditQuery normalized() {
    return AuditQuery(
      category: AuditLogCategory.isValid(category)
          ? category
          : AuditLogCategory.all,
      objectType: _clean(objectType),
      account: _clean(account),
      batchId: _clean(batchId),
      keyword: _clean(keyword),
      startedAt: startedAt?.toUtc(),
      endedAt: endedAt?.toUtc(),
      limit: limit.clamp(20, 200).toInt(),
    );
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is AuditQuery &&
            category == other.category &&
            objectType == other.objectType &&
            account == other.account &&
            batchId == other.batchId &&
            keyword == other.keyword &&
            startedAt == other.startedAt &&
            endedAt == other.endedAt &&
            limit == other.limit;
  }

  @override
  int get hashCode => Object.hash(
    category,
    objectType,
    account,
    batchId,
    keyword,
    startedAt,
    endedAt,
    limit,
  );
}

class AuditLogCategory {
  const AuditLogCategory._();

  static const all = 'all';
  static const security = 'security';
  static const business = 'business';
  static const export = 'export';
  static const change = 'change';
  static const sync = 'sync';

  static const values = [all, security, business, change, export, sync];

  static bool isValid(String value) => values.contains(value);

  static String label(String value) {
    return switch (value) {
      all => '全部记录',
      security => '安全事件',
      business => '业务操作',
      export => '导出记录',
      change => '字段变更',
      sync => '同步会话',
      _ => value,
    };
  }
}

class AuditReport {
  const AuditReport({
    required this.query,
    required this.summary,
    required this.logs,
    required this.changes,
    required this.exports,
    required this.syncSessions,
  });

  factory AuditReport.empty(AuditQuery query) {
    return AuditReport(
      query: query.normalized(),
      summary: AuditSummary.empty,
      logs: const [],
      changes: const [],
      exports: const [],
      syncSessions: const [],
    );
  }

  final AuditQuery query;
  final AuditSummary summary;
  final List<AuditLogEntry> logs;
  final List<ChangeEventEntry> changes;
  final List<ExportLogEntry> exports;
  final List<SyncSessionEntry> syncSessions;
}

class AuditSummary {
  const AuditSummary({
    required this.auditLogCount,
    required this.securityCount,
    required this.businessCount,
    required this.exportCount,
    required this.changeCount,
    required this.syncCount,
    required this.brokenLinkCount,
  });

  static const empty = AuditSummary(
    auditLogCount: 0,
    securityCount: 0,
    businessCount: 0,
    exportCount: 0,
    changeCount: 0,
    syncCount: 0,
    brokenLinkCount: 0,
  );

  final int auditLogCount;
  final int securityCount;
  final int businessCount;
  final int exportCount;
  final int changeCount;
  final int syncCount;
  final int brokenLinkCount;

  int get evidenceCount =>
      auditLogCount + changeCount + exportCount + syncCount;

  bool get isChainContinuous => auditLogCount > 0 && brokenLinkCount == 0;
}

class AuditLogEntry {
  const AuditLogEntry({
    required this.id,
    required this.logType,
    required this.userId,
    required this.userName,
    required this.objectType,
    required this.objectId,
    required this.action,
    required this.detailJson,
    required this.previousHash,
    required this.logHash,
    required this.createdAt,
  });

  final String id;
  final String logType;
  final String? userId;
  final String userName;
  final String? objectType;
  final String? objectId;
  final String action;
  final String detailJson;
  final String? previousHash;
  final String logHash;
  final DateTime createdAt;
}

class ChangeEventEntry {
  const ChangeEventEntry({
    required this.changeId,
    required this.sequenceNo,
    required this.objectType,
    required this.objectId,
    required this.operation,
    required this.eventOrigin,
    required this.fieldChangesJson,
    required this.batchId,
    required this.actorId,
    required this.actorName,
    required this.createdAt,
  });

  final String changeId;
  final int sequenceNo;
  final String objectType;
  final String objectId;
  final String operation;
  final String eventOrigin;
  final String fieldChangesJson;
  final String? batchId;
  final String actorId;
  final String actorName;
  final DateTime createdAt;
}

class ExportLogEntry {
  const ExportLogEntry({
    required this.id,
    required this.exportType,
    required this.targetObjectType,
    required this.queryJson,
    required this.rowCount,
    required this.fileName,
    required this.fileDigestHmac,
    required this.templateId,
    required this.templateVersion,
    required this.createdBy,
    required this.userName,
    required this.createdAt,
    required this.batchId,
  });

  final String id;
  final String exportType;
  final String targetObjectType;
  final String? queryJson;
  final int rowCount;
  final String fileName;
  final String fileDigestHmac;
  final String? templateId;
  final int? templateVersion;
  final String createdBy;
  final String userName;
  final DateTime createdAt;
  final String? batchId;
}

class SyncSessionEntry {
  const SyncSessionEntry({
    required this.id,
    required this.localReplicaId,
    required this.remoteReplicaId,
    required this.remotePackagePath,
    required this.startedBy,
    required this.userName,
    required this.startedAt,
    required this.finishedAt,
    required this.status,
    required this.summaryJson,
  });

  final String id;
  final String localReplicaId;
  final String remoteReplicaId;
  final String remotePackagePath;
  final String startedBy;
  final String userName;
  final DateTime startedAt;
  final DateTime? finishedAt;
  final String status;
  final String summaryJson;
}

String? _clean(String? value) {
  final trimmed = value?.trim();
  if (trimmed == null || trimmed.isEmpty) return null;
  return trimmed;
}
