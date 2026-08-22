import '../query/query_models.dart';

class BatchTargetCriteriaPolicy {
  const BatchTargetCriteriaPolicy._();

  static AdvancedQueryCriteria normalize(AdvancedQueryCriteria criteria) {
    // A complete set is an explicit batch target chosen through “全部”.
    return criteria;
  }
}

enum BatchFieldMutationOperation { set, clear }

class BatchPersonFieldMutation {
  const BatchPersonFieldMutation({
    required this.fieldKey,
    required this.operation,
    this.value,
  });

  final String fieldKey;
  final BatchFieldMutationOperation operation;
  final Object? value;

  Map<String, Object?> toJson() {
    return {'field_key': fieldKey, 'operation': operation.name, 'value': value};
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is BatchPersonFieldMutation &&
            fieldKey == other.fieldKey &&
            operation == other.operation &&
            value == other.value;
  }

  @override
  int get hashCode => Object.hash(fieldKey, operation, value);
}

class BatchAnnualFieldMutation {
  const BatchAnnualFieldMutation({
    required this.fieldKey,
    required this.operation,
    this.value,
  });

  final String fieldKey;
  final BatchFieldMutationOperation operation;
  final Object? value;

  Map<String, Object?> toJson() {
    return {'field_key': fieldKey, 'operation': operation.name, 'value': value};
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is BatchAnnualFieldMutation &&
            fieldKey == other.fieldKey &&
            operation == other.operation &&
            value == other.value;
  }

  @override
  int get hashCode => Object.hash(fieldKey, operation, value);
}

class BatchPersonUpdateInput {
  const BatchPersonUpdateInput({
    required this.criteria,
    required this.mutations,
    required this.expectedTargetFingerprint,
    required this.expectedPlanFingerprint,
    this.packageDirectoryPath,
  });

  final AdvancedQueryCriteria criteria;
  final List<BatchPersonFieldMutation> mutations;
  final String? expectedTargetFingerprint;
  final String? expectedPlanFingerprint;
  final String? packageDirectoryPath;
}

class BatchPersonChangePreview {
  const BatchPersonChangePreview({
    required this.criteria,
    required this.mutations,
    required this.rows,
    required this.matchedCount,
    required this.changedCount,
    required this.unchangedCount,
    required this.invalidCount,
    required this.targetFingerprint,
    required this.planFingerprint,
    required this.hasHighRiskChanges,
    this.rowOffset = 0,
  });

  final AdvancedQueryCriteria criteria;
  final List<BatchPersonFieldMutation> mutations;
  final List<BatchPersonChangePreviewRow> rows;
  final int matchedCount;
  final int changedCount;
  final int unchangedCount;
  final int invalidCount;
  final String targetFingerprint;
  final String planFingerprint;
  final bool hasHighRiskChanges;
  final int rowOffset;

  bool get canExecute =>
      matchedCount > 0 && changedCount > 0 && invalidCount == 0;
  bool get hasMoreRows => rowOffset + rows.length < matchedCount;
}

class BatchPersonChangePreviewRow {
  const BatchPersonChangePreviewRow({
    required this.personId,
    required this.name,
    required this.villageName,
    required this.targetPerson,
    required this.changes,
    this.error,
  });

  final String personId;
  final String name;
  final String villageName;
  final AdvancedQueryPersonRow targetPerson;
  final List<BatchPersonFieldChange> changes;
  final String? error;

  bool get hasChanges => changes.isNotEmpty;
}

class BatchPersonFieldChange {
  const BatchPersonFieldChange({
    required this.fieldKey,
    required this.fieldLabel,
    required this.beforeValue,
    required this.afterValue,
    required this.isSensitive,
  });

  final String fieldKey;
  final String fieldLabel;
  final Object? beforeValue;
  final Object? afterValue;
  final bool isSensitive;
}

enum BatchAnnualRecordKind { medical, socialSecurity }

enum BatchAnnualChangeKind { create, update, unchanged, invalid }

class BatchAnnualChangePreview {
  const BatchAnnualChangePreview({
    required this.criteria,
    required this.recordKind,
    required this.year,
    required this.rows,
    required this.matchedCount,
    required this.createdCount,
    required this.updatedCount,
    required this.unchangedCount,
    required this.invalidCount,
    required this.targetFingerprint,
    required this.impactFingerprint,
    this.securityType,
    this.rowOffset = 0,
  });

  final AdvancedQueryCriteria criteria;
  final BatchAnnualRecordKind recordKind;
  final int year;
  final String? securityType;
  final List<BatchAnnualChangePreviewRow> rows;
  final int matchedCount;
  final int createdCount;
  final int updatedCount;
  final int unchangedCount;
  final int invalidCount;
  final String targetFingerprint;
  final String impactFingerprint;
  final int rowOffset;

  int get changedCount => createdCount + updatedCount;
  bool get canExecute =>
      matchedCount > 0 && changedCount > 0 && invalidCount == 0;
  bool get hasMoreRows => rowOffset + rows.length < matchedCount;
}

class BatchAnnualChangePreviewRow {
  const BatchAnnualChangePreviewRow({
    required this.personId,
    required this.name,
    required this.villageName,
    required this.targetPerson,
    required this.changeKind,
    required this.changes,
    this.error,
  });

  final String personId;
  final String name;
  final String villageName;
  final AdvancedQueryPersonRow targetPerson;
  final BatchAnnualChangeKind changeKind;
  final List<BatchAnnualFieldChange> changes;
  final String? error;

  bool get hasChanges =>
      changeKind == BatchAnnualChangeKind.create ||
      changeKind == BatchAnnualChangeKind.update;
}

class BatchAnnualFieldChange {
  const BatchAnnualFieldChange({
    required this.fieldKey,
    required this.fieldLabel,
    required this.beforeValue,
    required this.afterValue,
  });

  final String fieldKey;
  final String fieldLabel;
  final Object? beforeValue;
  final Object? afterValue;
}

class BatchPreview {
  const BatchPreview({
    required this.criteria,
    required this.rows,
    required this.matchedCount,
    required this.medicalExistingCount,
    required this.socialExistingCount,
    required this.issueCount,
    required this.targetFingerprint,
    this.rowOffset = 0,
  });

  factory BatchPreview.fromQueryResult(
    AdvancedQueryResult result, {
    int rowOffset = 0,
  }) {
    final summary = result.summary;
    final medicalExistingCount =
        summary?.medicalExistingCount ??
        result.rows.where((row) => row.medicalRecordId != null).length;
    final socialExistingCount =
        summary?.socialExistingCount ??
        result.rows.where((row) => row.socialSecurityRecordId != null).length;
    final issueCount =
        summary?.issueCount ??
        result.rows.where((row) => row.matchedIssueCodes.isNotEmpty).length;
    return BatchPreview(
      criteria: result.criteria,
      rows: result.rows,
      matchedCount: summary?.totalCount ?? result.rows.length,
      medicalExistingCount: medicalExistingCount,
      socialExistingCount: socialExistingCount,
      issueCount: issueCount,
      targetFingerprint: summary?.targetFingerprint ?? '',
      rowOffset: rowOffset,
    );
  }

  final AdvancedQueryCriteria criteria;
  final List<AdvancedQueryPersonRow> rows;
  final int matchedCount;
  final int medicalExistingCount;
  final int socialExistingCount;
  final int issueCount;
  final String targetFingerprint;
  final int rowOffset;

  int get medicalMissingCount => matchedCount - medicalExistingCount;
  int get socialMissingCount => matchedCount - socialExistingCount;
  bool get hasMoreRows => rowOffset + rows.length < matchedCount;
}

class BatchMedicalUpdateInput {
  const BatchMedicalUpdateInput({
    required this.criteria,
    required this.mutations,
    this.expectedTargetFingerprint,
    this.expectedImpactFingerprint,
    this.packageDirectoryPath,
  });

  final AdvancedQueryCriteria criteria;
  final List<BatchAnnualFieldMutation> mutations;
  final String? expectedTargetFingerprint;
  final String? expectedImpactFingerprint;
  final String? packageDirectoryPath;
}

class BatchSocialUpdateInput {
  const BatchSocialUpdateInput({
    required this.criteria,
    required this.securityType,
    required this.mutations,
    this.expectedTargetFingerprint,
    this.expectedImpactFingerprint,
    this.packageDirectoryPath,
  });

  final AdvancedQueryCriteria criteria;
  final String securityType;
  final List<BatchAnnualFieldMutation> mutations;
  final String? expectedTargetFingerprint;
  final String? expectedImpactFingerprint;
  final String? packageDirectoryPath;
}

class BatchOperationResult {
  const BatchOperationResult({
    required this.operationId,
    required this.operationType,
    required this.matchedCount,
    required this.changedCount,
    required this.createdCount,
    required this.updatedCount,
    required this.skippedCount,
    required this.rollbackPointId,
  });

  final String operationId;
  final String operationType;
  final int matchedCount;
  final int changedCount;
  final int createdCount;
  final int updatedCount;
  final int skippedCount;
  final String rollbackPointId;

  Map<String, Object?> toSummaryJson() {
    return {
      'operation_id': operationId,
      'operation_type': operationType,
      'matched_count': matchedCount,
      'changed_count': changedCount,
      'created_count': createdCount,
      'updated_count': updatedCount,
      'skipped_count': skippedCount,
      'rollback_point_id': rollbackPointId,
    };
  }
}

class BatchExportResult {
  const BatchExportResult({
    required this.exportId,
    required this.batchId,
    required this.filePath,
    required this.fileName,
    required this.rowCount,
    required this.fileDigestHmac,
  });

  final String exportId;
  final String batchId;
  final String filePath;
  final String fileName;
  final int rowCount;
  final String fileDigestHmac;
}
