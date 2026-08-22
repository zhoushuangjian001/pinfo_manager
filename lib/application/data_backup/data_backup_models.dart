class DataBackupPoint {
  const DataBackupPoint({
    required this.backupId,
    required this.backupName,
    required this.packageId,
    required this.dataFamilyId,
    required this.sourceReplicaId,
    required this.packageName,
    required this.townName,
    required this.createdAt,
    required this.createdBy,
    required this.directoryPath,
    required this.databaseSizeBytes,
    required this.totalSizeBytes,
    required this.fileCount,
    required this.healthErrorCount,
    required this.healthWarningCount,
    required this.status,
    required this.fileDigests,
    this.verificationMessage,
  });

  final String backupId;
  final String backupName;
  final String packageId;
  final String dataFamilyId;
  final String sourceReplicaId;
  final String packageName;
  final String townName;
  final DateTime createdAt;
  final String createdBy;
  final String directoryPath;
  final int databaseSizeBytes;
  final int totalSizeBytes;
  final int fileCount;
  final int healthErrorCount;
  final int healthWarningCount;
  final String status;
  final Map<String, String> fileDigests;
  final String? verificationMessage;

  bool get isVerified => status == DataBackupStatus.verified;

  factory DataBackupPoint.fromJson(
    Map<String, Object?> json, {
    required String directoryPath,
  }) {
    final fileDigestsJson = json['file_digests'] as Map? ?? const {};
    return DataBackupPoint(
      backupId: json['backup_id'] as String,
      backupName: json['backup_name'] as String? ?? json['backup_id'] as String,
      packageId: json['package_id'] as String,
      dataFamilyId: json['data_family_id'] as String,
      sourceReplicaId: json['source_replica_id'] as String,
      packageName: json['package_name'] as String,
      townName: json['town_name'] as String,
      createdAt: DateTime.parse(json['created_at'] as String),
      createdBy: json['created_by'] as String,
      directoryPath: directoryPath,
      databaseSizeBytes: _intValue(json['database_size_bytes']),
      totalSizeBytes: _intValue(json['total_size_bytes']),
      fileCount: _intValue(json['file_count']),
      healthErrorCount: _intValue(json['health_error_count']),
      healthWarningCount: _intValue(json['health_warning_count']),
      status: json['status'] as String? ?? DataBackupStatus.unknown,
      verificationMessage: json['verification_message'] as String?,
      fileDigests: {
        for (final entry in fileDigestsJson.entries)
          entry.key.toString(): entry.value.toString(),
      },
    );
  }

  Map<String, Object?> toJson() {
    return {
      'manifest_version': 1,
      'backup_id': backupId,
      'backup_name': backupName,
      'package_id': packageId,
      'data_family_id': dataFamilyId,
      'source_replica_id': sourceReplicaId,
      'package_name': packageName,
      'town_name': townName,
      'created_at': createdAt.toIso8601String(),
      'created_by': createdBy,
      'database_size_bytes': databaseSizeBytes,
      'total_size_bytes': totalSizeBytes,
      'file_count': fileCount,
      'health_error_count': healthErrorCount,
      'health_warning_count': healthWarningCount,
      'status': status,
      'verification_message': verificationMessage,
      'file_digests': fileDigests,
    };
  }

  DataBackupPoint copyWith({
    String? status,
    String? verificationMessage,
    Map<String, String>? fileDigests,
    int? databaseSizeBytes,
    int? totalSizeBytes,
    int? fileCount,
  }) {
    return DataBackupPoint(
      backupId: backupId,
      backupName: backupName,
      packageId: packageId,
      dataFamilyId: dataFamilyId,
      sourceReplicaId: sourceReplicaId,
      packageName: packageName,
      townName: townName,
      createdAt: createdAt,
      createdBy: createdBy,
      directoryPath: directoryPath,
      databaseSizeBytes: databaseSizeBytes ?? this.databaseSizeBytes,
      totalSizeBytes: totalSizeBytes ?? this.totalSizeBytes,
      fileCount: fileCount ?? this.fileCount,
      healthErrorCount: healthErrorCount,
      healthWarningCount: healthWarningCount,
      status: status ?? this.status,
      fileDigests: fileDigests ?? this.fileDigests,
      verificationMessage: verificationMessage ?? this.verificationMessage,
    );
  }
}

class DataBackupVerification {
  const DataBackupVerification({required this.isValid, required this.messages});

  final bool isValid;
  final List<String> messages;

  String get summary => messages.join('；');
}

class DataBackupCreateResult {
  const DataBackupCreateResult({
    required this.point,
    required this.verification,
  });

  final DataBackupPoint point;
  final DataBackupVerification verification;
}

class DataRestoreResult {
  const DataRestoreResult({
    required this.restoredPoint,
    required this.completedAt,
  });

  final DataBackupPoint restoredPoint;
  final DateTime completedAt;
}

class DataBackupStatus {
  const DataBackupStatus._();

  static const verified = 'verified';
  static const invalid = 'invalid';
  static const unknown = 'unknown';
}

class DataBackupException implements Exception {
  const DataBackupException(this.message);

  final String message;

  @override
  String toString() => message;
}

int _intValue(Object? value) {
  return switch (value) {
    null => 0,
    int value => value,
    num value => value.toInt(),
    String value => int.tryParse(value) ?? 0,
    _ => 0,
  };
}
