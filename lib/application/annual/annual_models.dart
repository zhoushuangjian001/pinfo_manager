class AnnualRecordOptions {
  const AnnualRecordOptions._();

  static const defaultSecurityType = '城乡居民养老保险';

  static const medicalStatuses = [
    'paid',
    'unpaid',
    'exempt',
    'remote_paid',
    'pending',
  ];

  static const socialStatuses = [
    'active',
    'paid',
    'unpaid',
    'exempt',
    'retired',
    'remote_paid',
    'pending',
    'not_required',
  ];

  static const securityTypes = [
    defaultSecurityType,
    '职工养老保险',
    '灵活就业社保',
    '机关事业养老保险',
    '其他',
  ];

  static String statusLabel(String? status) {
    return switch (status) {
      null => '未录入',
      'not_recorded' => '未录入',
      'paid' => '已缴',
      'unpaid' => '未缴',
      'exempt' => '免缴',
      'remote_paid' => '异地缴纳',
      'pending' => '待确认',
      'active' => '正常参保',
      'retired' => '已退休',
      'not_required' => '无需参保',
      _ => status,
    };
  }
}

class AnnualRecordFilter {
  const AnnualRecordFilter({
    required this.year,
    this.villageId,
    this.keyword,
    this.medicalStatus,
    this.socialStatus,
    this.securityType = AnnualRecordOptions.defaultSecurityType,
  });

  final int year;
  final String? villageId;
  final String? keyword;
  final String? medicalStatus;
  final String? socialStatus;
  final String securityType;

  AnnualRecordFilter copyWith({
    int? year,
    String? villageId,
    String? keyword,
    String? medicalStatus,
    String? socialStatus,
    String? securityType,
    bool clearVillageId = false,
    bool clearKeyword = false,
    bool clearMedicalStatus = false,
    bool clearSocialStatus = false,
  }) {
    return AnnualRecordFilter(
      year: year ?? this.year,
      villageId: clearVillageId ? null : villageId ?? this.villageId,
      keyword: clearKeyword ? null : keyword ?? this.keyword,
      medicalStatus: clearMedicalStatus
          ? null
          : medicalStatus ?? this.medicalStatus,
      socialStatus: clearSocialStatus
          ? null
          : socialStatus ?? this.socialStatus,
      securityType: securityType ?? this.securityType,
    );
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is AnnualRecordFilter &&
            year == other.year &&
            villageId == other.villageId &&
            keyword == other.keyword &&
            medicalStatus == other.medicalStatus &&
            socialStatus == other.socialStatus &&
            securityType == other.securityType;
  }

  @override
  int get hashCode => Object.hash(
    year,
    villageId,
    keyword,
    medicalStatus,
    socialStatus,
    securityType,
  );
}

class AnnualPersonRecord {
  const AnnualPersonRecord({
    required this.personId,
    required this.personName,
    required this.gender,
    required this.populationStatus,
    required this.villageId,
    required this.villageName,
    required this.year,
    required this.securityType,
    this.idCardNo,
    this.medicalRecord,
    this.socialSecurityRecord,
  });

  final String personId;
  final String personName;
  final String gender;
  final String populationStatus;
  final String villageId;
  final String villageName;
  final int year;
  final String securityType;
  final String? idCardNo;
  final MedicalRecord? medicalRecord;
  final SocialSecurityRecord? socialSecurityRecord;
}

class PersonAnnualRecordSet {
  const PersonAnnualRecordSet({
    required this.year,
    this.medicalRecord,
    this.socialSecurityRecords = const [],
  });

  final int year;
  final MedicalRecord? medicalRecord;
  final List<SocialSecurityRecord> socialSecurityRecords;
}

class MedicalRecord {
  const MedicalRecord({
    required this.id,
    required this.personId,
    required this.year,
    required this.status,
    required this.createdAt,
    required this.updatedAt,
    required this.objectVersion,
    this.paidAt,
    this.amountCents,
    this.paymentPlace,
    this.exemptReason,
    this.proofAttachmentId,
  });

  final String id;
  final String personId;
  final int year;
  final String status;
  final DateTime createdAt;
  final DateTime updatedAt;
  final int objectVersion;
  final String? paidAt;
  final int? amountCents;
  final String? paymentPlace;
  final String? exemptReason;
  final String? proofAttachmentId;
}

class SocialSecurityRecord {
  const SocialSecurityRecord({
    required this.id,
    required this.personId,
    required this.year,
    required this.securityType,
    required this.status,
    required this.createdAt,
    required this.updatedAt,
    required this.objectVersion,
    this.paymentPlace,
    this.paymentSource,
    this.remark,
  });

  final String id;
  final String personId;
  final int year;
  final String securityType;
  final String status;
  final DateTime createdAt;
  final DateTime updatedAt;
  final int objectVersion;
  final String? paymentPlace;
  final String? paymentSource;
  final String? remark;
}

class UpsertMedicalRecordInput {
  const UpsertMedicalRecordInput({
    required this.personId,
    required this.year,
    required this.status,
    this.paidAt,
    this.amountCents,
    this.paymentPlace,
    this.exemptReason,
    this.proofAttachmentId,
  });

  final String personId;
  final int year;
  final String status;
  final String? paidAt;
  final int? amountCents;
  final String? paymentPlace;
  final String? exemptReason;
  final String? proofAttachmentId;
}

class UpsertSocialSecurityRecordInput {
  const UpsertSocialSecurityRecordInput({
    required this.personId,
    required this.year,
    required this.securityType,
    required this.status,
    this.paymentPlace,
    this.paymentSource,
    this.remark,
  });

  final String personId;
  final int year;
  final String securityType;
  final String status;
  final String? paymentPlace;
  final String? paymentSource;
  final String? remark;
}
