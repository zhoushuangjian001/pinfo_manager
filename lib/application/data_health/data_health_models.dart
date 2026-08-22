enum DataHealthSeverity { pass, info, warning, error }

enum DataHealthMode { incremental, quick, deep }

class DataHealthScope {
  const DataHealthScope({this.townId, this.villageId, this.year});

  final String? townId;
  final String? villageId;
  final int? year;

  bool get isGlobal => townId == null && villageId == null && year == null;
}

class DataHealthProgress {
  const DataHealthProgress({
    required this.label,
    required this.completedSteps,
    required this.totalSteps,
  });

  final String label;
  final int completedSteps;
  final int totalSteps;

  double get fraction => totalSteps == 0 ? 0 : completedSteps / totalSteps;
}

class DataHealthReport {
  const DataHealthReport({
    required this.generatedAt,
    required this.results,
    this.packagePath,
    this.mode = DataHealthMode.deep,
    this.duration = Duration.zero,
    this.pendingChangeCount = 0,
    this.isStale = false,
    this.runId,
  });

  final DateTime generatedAt;
  final String? packagePath;
  final List<DataHealthCheckResult> results;
  final DataHealthMode mode;
  final Duration duration;
  final int pendingChangeCount;
  final bool isStale;
  final String? runId;

  int get errorCount => _count(DataHealthSeverity.error);
  int get warningCount => _count(DataHealthSeverity.warning);
  int get infoCount => _count(DataHealthSeverity.info);
  int get passCount => _count(DataHealthSeverity.pass);
  int get issueCount => errorCount + warningCount;
  bool get hasBlockingIssues => errorCount > 0;

  List<DataHealthCheckResult> get issueResults => [
    for (final result in results)
      if (result.hasIssue) result,
  ];

  int _count(DataHealthSeverity severity) {
    return results.where((result) => result.severity == severity).length;
  }

  DataHealthReport copyWith({int? pendingChangeCount, bool? isStale}) {
    return DataHealthReport(
      generatedAt: generatedAt,
      packagePath: packagePath,
      results: results,
      mode: mode,
      duration: duration,
      pendingChangeCount: pendingChangeCount ?? this.pendingChangeCount,
      isStale: isStale ?? this.isStale,
      runId: runId,
    );
  }
}

class DataHealthCheckResult {
  const DataHealthCheckResult({
    required this.code,
    required this.category,
    required this.title,
    required this.severity,
    required this.count,
    required this.message,
    this.actionHint,
    this.actionRoute,
    this.duration = Duration.zero,
  });

  final String code;
  final String category;
  final String title;
  final DataHealthSeverity severity;
  final int count;
  final String message;
  final String? actionHint;
  final String? actionRoute;
  final Duration duration;

  bool get hasIssue =>
      severity == DataHealthSeverity.error ||
      severity == DataHealthSeverity.warning;

  DataHealthCheckResult copyWith({Duration? duration}) {
    return DataHealthCheckResult(
      code: code,
      category: category,
      title: title,
      severity: severity,
      count: count,
      message: message,
      actionHint: actionHint,
      actionRoute: actionRoute,
      duration: duration ?? this.duration,
    );
  }
}

class DataHealthIssue {
  const DataHealthIssue({
    required this.issueKey,
    required this.ruleCode,
    required this.entityType,
    required this.entityId,
    required this.severity,
    required this.message,
    required this.lastDetectedAt,
    this.villageId,
    this.year,
    this.actionRoute,
  });

  final String issueKey;
  final String ruleCode;
  final String entityType;
  final String entityId;
  final String? villageId;
  final int? year;
  final DataHealthSeverity severity;
  final String message;
  final DateTime lastDetectedAt;
  final String? actionRoute;
}
