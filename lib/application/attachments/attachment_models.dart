class AttachmentCenterSnapshot {
  const AttachmentCenterSnapshot({
    required this.stats,
    required this.result,
    required this.missingProofIssues,
  });

  const AttachmentCenterSnapshot.empty()
    : stats = const AttachmentStats.empty(),
      result = const AttachmentListResult.empty(),
      missingProofIssues = const <AttachmentMissingProofIssue>[];

  final AttachmentStats stats;
  final AttachmentListResult result;
  final List<AttachmentMissingProofIssue> missingProofIssues;
}

class AttachmentOverviewSnapshot {
  const AttachmentOverviewSnapshot({
    required this.stats,
    required this.missingProofIssues,
  });

  const AttachmentOverviewSnapshot.empty()
    : stats = const AttachmentStats.empty(),
      missingProofIssues = const <AttachmentMissingProofIssue>[];

  final AttachmentStats stats;
  final List<AttachmentMissingProofIssue> missingProofIssues;
}

class AttachmentStats {
  const AttachmentStats({
    required this.totalCount,
    required this.activeCount,
    required this.voidedCount,
    required this.deletedCount,
    required this.unlinkedCount,
    required this.missingFileCount,
    required this.missingProofCount,
    required this.totalSizeBytes,
  });

  const AttachmentStats.empty()
    : totalCount = 0,
      activeCount = 0,
      voidedCount = 0,
      deletedCount = 0,
      unlinkedCount = 0,
      missingFileCount = 0,
      missingProofCount = 0,
      totalSizeBytes = 0;

  final int totalCount;
  final int activeCount;
  final int voidedCount;
  final int deletedCount;
  final int unlinkedCount;
  final int missingFileCount;
  final int missingProofCount;
  final int totalSizeBytes;
}

class AttachmentListQuery {
  const AttachmentListQuery({
    this.keyword,
    this.attachmentType,
    this.status,
    this.objectType,
    this.onlyLinked = false,
    this.onlyUnlinked = false,
    this.page = 1,
    this.pageSize = 30,
  }) : assert(!(onlyLinked && onlyUnlinked));

  final String? keyword;
  final String? attachmentType;
  final String? status;
  final String? objectType;
  final bool onlyLinked;
  final bool onlyUnlinked;
  final int page;
  final int pageSize;

  int get safePage => page < 1 ? 1 : page;
  int get safePageSize => pageSize.clamp(10, 100);
  int get offset => (safePage - 1) * safePageSize;

  AttachmentListQuery normalized() {
    return AttachmentListQuery(
      keyword: _blankToNull(keyword),
      attachmentType: _blankToNull(attachmentType),
      status: _blankToNull(status),
      objectType: _blankToNull(objectType),
      onlyLinked: onlyLinked,
      onlyUnlinked: onlyUnlinked,
      page: safePage,
      pageSize: safePageSize,
    );
  }

  AttachmentListQuery copyWith({
    String? keyword,
    String? attachmentType,
    String? status,
    String? objectType,
    bool? onlyLinked,
    bool? onlyUnlinked,
    int? page,
    int? pageSize,
    bool clearKeyword = false,
    bool clearAttachmentType = false,
    bool clearStatus = false,
    bool clearObjectType = false,
  }) {
    return AttachmentListQuery(
      keyword: clearKeyword ? null : keyword ?? this.keyword,
      attachmentType: clearAttachmentType
          ? null
          : attachmentType ?? this.attachmentType,
      status: clearStatus ? null : status ?? this.status,
      objectType: clearObjectType ? null : objectType ?? this.objectType,
      onlyLinked: onlyLinked ?? this.onlyLinked,
      onlyUnlinked: onlyUnlinked ?? this.onlyUnlinked,
      page: page ?? this.page,
      pageSize: pageSize ?? this.pageSize,
    );
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is AttachmentListQuery &&
            keyword == other.keyword &&
            attachmentType == other.attachmentType &&
            status == other.status &&
            objectType == other.objectType &&
            onlyLinked == other.onlyLinked &&
            onlyUnlinked == other.onlyUnlinked &&
            page == other.page &&
            pageSize == other.pageSize;
  }

  @override
  int get hashCode => Object.hash(
    keyword,
    attachmentType,
    status,
    objectType,
    onlyLinked,
    onlyUnlinked,
    page,
    pageSize,
  );
}

class AttachmentListResult {
  const AttachmentListResult({
    required this.query,
    required this.total,
    required this.items,
  });

  const AttachmentListResult.empty()
    : query = const AttachmentListQuery(),
      total = 0,
      items = const <AttachmentSummary>[];

  final AttachmentListQuery query;
  final int total;
  final List<AttachmentSummary> items;

  int get totalPages =>
      total == 0 ? 1 : ((total - 1) ~/ query.safePageSize) + 1;
  bool get hasPreviousPage => query.safePage > 1;
  bool get hasNextPage => query.safePage < totalPages;
  int get startIndex => total == 0 ? 0 : query.offset + 1;
  int get endIndex {
    final end = query.offset + items.length;
    return end > total ? total : end;
  }
}

class AttachmentSummary {
  const AttachmentSummary({
    required this.id,
    required this.originalName,
    required this.attachmentType,
    required this.mimeType,
    required this.sizeBytes,
    required this.contentHmac,
    required this.encryptedDigest,
    required this.storagePath,
    required this.status,
    required this.createdAt,
    required this.createdBy,
    required this.links,
    required this.fileExists,
    required this.integrityStatus,
  });

  final String id;
  final String originalName;
  final String attachmentType;
  final String mimeType;
  final int sizeBytes;
  final String contentHmac;
  final String encryptedDigest;
  final String storagePath;
  final String status;
  final DateTime createdAt;
  final String createdBy;
  final List<AttachmentLinkSummary> links;
  final bool fileExists;
  final String integrityStatus;

  bool get isActive => status == AttachmentStatus.active;
  bool get hasActiveLinks => links.any((link) => link.status == 'active');
}

class AttachmentLinkSummary {
  const AttachmentLinkSummary({
    required this.id,
    required this.attachmentId,
    required this.objectType,
    required this.objectId,
    required this.linkType,
    required this.status,
    required this.createdAt,
    required this.objectLabel,
  });

  final String id;
  final String attachmentId;
  final String objectType;
  final String objectId;
  final String linkType;
  final String status;
  final DateTime createdAt;
  final String objectLabel;
}

class AttachmentTargetOption {
  const AttachmentTargetOption({
    required this.objectType,
    required this.objectId,
    required this.label,
    required this.detail,
    this.gender,
    this.age,
    this.villageName,
    this.idCardDisplay,
    this.householdNo,
    this.householdHeadName,
    this.townName,
  });

  final String objectType;
  final String objectId;
  final String label;
  final String detail;
  final String? gender;
  final int? age;
  final String? villageName;
  final String? idCardDisplay;
  final String? householdNo;
  final String? householdHeadName;
  final String? townName;
}

class AttachmentTargetSearchPolicy {
  const AttachmentTargetSearchPolicy._();

  static const resultLimit = 10;

  static String normalize(String? keyword) => keyword?.trim() ?? '';

  static String? validationMessage(String? keyword, {String? objectType}) {
    final normalized = normalize(keyword);
    if (normalized.isEmpty) {
      return objectType == AttachmentObjectType.household
          ? '请输入户号、住址或户主'
          : '请输入姓名、身份证号或户号';
    }
    if (normalized.runes.length < 2) return '请至少输入 2 个字符';
    return null;
  }

  static bool canMatchIdCard(String keyword) {
    return keyword.runes.length >= 4 && RegExp(r'^[0-9xX]+$').hasMatch(keyword);
  }
}

class AttachmentMissingProofIssue {
  const AttachmentMissingProofIssue({
    required this.personId,
    required this.personName,
    required this.villageName,
    required this.issueType,
    required this.issueLabel,
  });

  final String personId;
  final String personName;
  final String villageName;
  final String issueType;
  final String issueLabel;
}

class AttachmentVerificationResult {
  const AttachmentVerificationResult({
    required this.attachmentId,
    required this.isValid,
    required this.message,
  });

  final String attachmentId;
  final bool isValid;
  final String message;
}

class UploadAttachmentInput {
  const UploadAttachmentInput({
    required this.sourcePath,
    required this.attachmentType,
    this.objectType,
    this.objectId,
    this.linkType,
  });

  final String sourcePath;
  final String attachmentType;
  final String? objectType;
  final String? objectId;
  final String? linkType;
}

class AttachmentStatus {
  const AttachmentStatus._();

  static const active = 'active';
  static const voided = 'voided';
  static const deleted = 'deleted';

  static const all = [active, voided, deleted];

  static String label(String status) {
    return switch (status) {
      active => '有效',
      voided => '已作废',
      deleted => '已删除',
      _ => status,
    };
  }
}

class AttachmentObjectType {
  const AttachmentObjectType._();

  static const person = 'person';
  static const household = 'household';

  static const all = [person, household];

  static String label(String objectType) {
    return switch (objectType) {
      person => '人员',
      household => '家庭',
      _ => objectType,
    };
  }
}

class AttachmentTypeCatalog {
  const AttachmentTypeCatalog._();

  static const personPhoto = 'person_photo';
  static const idCard = 'id_card';
  static const householdRegister = 'household_register';
  static const dibaoProof = 'dibao_proof';
  static const disabilityProof = 'disability_proof';
  static const medicalProof = 'medical_proof';
  static const socialProof = 'social_proof';
  static const deathProof = 'death_proof';
  static const employmentProof = 'employment_proof';
  static const militaryProof = 'military_proof';
  static const other = 'other';

  static const all = [
    personPhoto,
    idCard,
    householdRegister,
    dibaoProof,
    disabilityProof,
    medicalProof,
    socialProof,
    deathProof,
    employmentProof,
    militaryProof,
    other,
  ];

  static String label(String type) {
    return switch (type) {
      personPhoto => '人员头像',
      idCard => '身份证',
      householdRegister => '户口页',
      dibaoProof => '低保证明',
      disabilityProof => '残疾证明',
      medicalProof => '医保凭证',
      socialProof => '社保凭证',
      deathProof => '死亡证明',
      employmentProof => '就业证明',
      militaryProof => '军人证明',
      other => '其他材料',
      _ => type,
    };
  }
}

class AttachmentLinkTypeCatalog {
  const AttachmentLinkTypeCatalog._();

  static const personPhoto = 'person_photo';
  static const idCard = 'id_card';
  static const householdRegister = 'household_register';
  static const dibaoProof = 'dibao_proof';
  static const disabilityProof = 'disability_proof';
  static const medicalProof = 'medical_proof';
  static const socialProof = 'social_proof';
  static const deathProof = 'death_proof';
  static const employmentProof = 'employment_proof';
  static const militaryProof = 'military_proof';
  static const other = 'other';

  static const all = [
    personPhoto,
    idCard,
    householdRegister,
    dibaoProof,
    disabilityProof,
    medicalProof,
    socialProof,
    deathProof,
    employmentProof,
    militaryProof,
    other,
  ];

  static String label(String type) {
    return AttachmentTypeCatalog.label(type);
  }

  static String defaultForAttachmentType(String type) {
    return all.contains(type) ? type : other;
  }
}

class AttachmentException implements Exception {
  const AttachmentException(this.message);

  final String message;

  @override
  String toString() => message;
}

String? _blankToNull(String? value) {
  final trimmed = value?.trim();
  return trimmed == null || trimmed.isEmpty ? null : trimmed;
}
