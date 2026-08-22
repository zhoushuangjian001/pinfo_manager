class HouseholdSummary {
  const HouseholdSummary({
    required this.id,
    required this.householdNo,
    required this.townName,
    required this.villageId,
    required this.villageName,
    required this.memberCount,
    required this.householdStatus,
    required this.updatedAt,
    this.headName,
    this.currentAddress,
  });

  final String id;
  final String householdNo;
  final String? townName;
  final String villageId;
  final String villageName;
  final int memberCount;
  final String householdStatus;
  final DateTime updatedAt;
  final String? headName;
  final String? currentAddress;
}

class HouseholdListCursor {
  const HouseholdListCursor({
    required this.updatedAt,
    required this.householdId,
  });

  final String updatedAt;
  final String householdId;

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is HouseholdListCursor &&
            updatedAt == other.updatedAt &&
            householdId == other.householdId;
  }

  @override
  int get hashCode => Object.hash(updatedAt, householdId);
}

class HouseholdListQuery {
  const HouseholdListQuery({
    this.keyword,
    this.villageId,
    this.hasHead,
    this.cursor,
    this.page = 1,
    this.pageSize = 10,
  });

  final String? keyword;
  final String? villageId;
  final bool? hasHead;
  final HouseholdListCursor? cursor;
  final int page;
  final int pageSize;

  int get safePage => page < 1 ? 1 : page;
  int get safePageSize => pageSize.clamp(5, 15);
  bool get hasFilters =>
      _clean(keyword) != null || _clean(villageId) != null || hasHead != null;

  HouseholdListQuery normalized() {
    return HouseholdListQuery(
      keyword: _clean(keyword),
      villageId: _clean(villageId),
      hasHead: hasHead,
      cursor: cursor,
      page: safePage,
      pageSize: safePageSize,
    );
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is HouseholdListQuery &&
            keyword == other.keyword &&
            villageId == other.villageId &&
            hasHead == other.hasHead &&
            cursor == other.cursor &&
            page == other.page &&
            pageSize == other.pageSize;
  }

  @override
  int get hashCode =>
      Object.hash(keyword, villageId, hasHead, cursor, page, pageSize);

  static String? _clean(String? value) {
    final trimmed = value?.trim();
    return trimmed == null || trimmed.isEmpty ? null : trimmed;
  }
}

class HouseholdListResult {
  const HouseholdListResult({
    required this.query,
    required this.items,
    required this.hasMore,
    this.nextCursor,
  });

  factory HouseholdListResult.empty(HouseholdListQuery query) {
    return HouseholdListResult(
      query: query.normalized(),
      items: const [],
      hasMore: false,
    );
  }

  final HouseholdListQuery query;
  final List<HouseholdSummary> items;
  final bool hasMore;
  final HouseholdListCursor? nextCursor;

  bool get hasPreviousPage => query.safePage > 1;
}

class HouseholdPersonCandidateQuery {
  const HouseholdPersonCandidateQuery({
    required this.villageId,
    required this.keyword,
    this.limit = 24,
  });

  final String villageId;
  final String keyword;
  final int limit;

  String get normalizedVillageId => villageId.trim();
  String get normalizedKeyword => keyword.trim();
  int get safeLimit => limit.clamp(10, 50);

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is HouseholdPersonCandidateQuery &&
            villageId == other.villageId &&
            keyword == other.keyword &&
            limit == other.limit;
  }

  @override
  int get hashCode => Object.hash(villageId, keyword, limit);
}

class HouseholdPersonCandidateResult {
  const HouseholdPersonCandidateResult({
    required this.items,
    required this.hasMore,
  });

  static const empty = HouseholdPersonCandidateResult(
    items: [],
    hasMore: false,
  );

  final List<HouseholdPersonCandidate> items;
  final bool hasMore;
}

class HouseholdPersonCandidate {
  const HouseholdPersonCandidate({
    required this.id,
    required this.name,
    required this.gender,
    this.birthYear,
    this.maskedIdCard,
    this.maskedPhone,
  });

  final String id;
  final String name;
  final String gender;
  final String? birthYear;
  final String? maskedIdCard;
  final String? maskedPhone;

  String get detailLabel {
    final parts = <String>[
      gender,
      if (birthYear != null) '$birthYear年生',
      if (maskedIdCard != null) '身份证 $maskedIdCard',
      if (maskedIdCard == null && maskedPhone != null) '手机 $maskedPhone',
    ];
    return parts.join(' · ');
  }
}

class HouseholdRelationOptions {
  const HouseholdRelationOptions._();

  static const head = '户主';
  static const defaultRelation = '其他';

  static const values = [
    head,
    '配偶',
    '子女',
    '父母',
    '兄弟姐妹',
    '祖父母/外祖父母',
    '孙子女/外孙子女',
    '儿媳/女婿',
    '其他亲属',
    '非亲属',
    defaultRelation,
  ];

  static List<String> selectable({required bool allowHead}) {
    if (allowHead) return values;
    return [
      for (final value in values)
        if (value != head) value,
    ];
  }
}

class HouseholdDetail {
  const HouseholdDetail({
    required this.id,
    required this.householdNo,
    required this.villageId,
    required this.villageName,
    required this.householdStatus,
    required this.objectVersion,
    required this.createdAt,
    required this.updatedAt,
    required this.members,
    required this.membershipHistory,
    this.registeredAddress,
    this.currentAddress,
  });

  final String id;
  final String householdNo;
  final String villageId;
  final String villageName;
  final String householdStatus;
  final int objectVersion;
  final DateTime createdAt;
  final DateTime updatedAt;
  final List<HouseholdMember> members;
  final List<HouseholdMember> membershipHistory;
  final String? registeredAddress;
  final String? currentAddress;
}

class HouseholdMember {
  const HouseholdMember({
    required this.membershipId,
    required this.personId,
    required this.personName,
    required this.relationToHead,
    required this.isHouseholdHead,
    required this.effectiveFrom,
    required this.changeReason,
    this.effectiveTo,
  });

  final String membershipId;
  final String personId;
  final String personName;
  final String relationToHead;
  final bool isHouseholdHead;
  final DateTime effectiveFrom;
  final DateTime? effectiveTo;
  final String changeReason;

  bool get isCurrent => effectiveTo == null;
}

class CreateHouseholdInput {
  const CreateHouseholdInput({
    required this.householdNo,
    required this.villageId,
    this.registeredAddress,
    this.currentAddress,
    this.headPersonId,
  });

  final String householdNo;
  final String villageId;
  final String? registeredAddress;
  final String? currentAddress;
  final String? headPersonId;
}

class AddHouseholdMemberInput {
  const AddHouseholdMemberInput({
    required this.householdId,
    required this.personId,
    required this.relationToHead,
    this.isHouseholdHead = false,
  });

  final String householdId;
  final String personId;
  final String relationToHead;
  final bool isHouseholdHead;
}

class UpdateHouseholdMemberRelationInput {
  const UpdateHouseholdMemberRelationInput({
    required this.householdId,
    required this.membershipId,
    required this.relationToHead,
    required this.changeReason,
  });

  final String householdId;
  final String membershipId;
  final String relationToHead;
  final String changeReason;
}

class SetHouseholdHeadInput {
  const SetHouseholdHeadInput({
    required this.householdId,
    required this.personId,
    required this.relationsToNewHead,
    required this.changeReason,
  });

  final String householdId;
  final String personId;
  final Map<String, String> relationsToNewHead;
  final String changeReason;
}

class EndHouseholdMemberInput {
  const EndHouseholdMemberInput({
    required this.householdId,
    required this.membershipId,
    required this.changeReason,
  });

  final String householdId;
  final String membershipId;
  final String changeReason;
}
