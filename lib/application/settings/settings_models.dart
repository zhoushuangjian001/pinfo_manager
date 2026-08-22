class SettingsOverview {
  const SettingsOverview({
    required this.packageInfo,
    required this.townInfo,
    required this.villages,
    required this.users,
    required this.roleCount,
    required this.permissionCount,
    required this.replicaCount,
    required this.changeCount,
    required this.auditLogCount,
    required this.schemaVersion,
    required this.expectedSchemaVersion,
  });

  factory SettingsOverview.empty() {
    return const SettingsOverview(
      packageInfo: PackageSettingsInfo(
        packageName: '未打开数据包',
        dataFamilyId: '',
        localReplicaId: '',
        encryptionKeyId: '',
        createdAt: null,
        lastOpenedAt: null,
        lastTrustedTime: null,
      ),
      townInfo: TownSettingsInfo(id: '', name: '未打开数据包', status: ''),
      villages: [],
      users: [],
      roleCount: 0,
      permissionCount: 0,
      replicaCount: 0,
      changeCount: 0,
      auditLogCount: 0,
      schemaVersion: 0,
      expectedSchemaVersion: 0,
    );
  }

  final PackageSettingsInfo packageInfo;
  final TownSettingsInfo townInfo;
  final List<VillageSettingsInfo> villages;
  final List<UserSettingsInfo> users;
  final int roleCount;
  final int permissionCount;
  final int replicaCount;
  final int changeCount;
  final int auditLogCount;
  final int schemaVersion;
  final int expectedSchemaVersion;

  int get activeVillageCount =>
      villages.where((item) => item.status == 'active').length;
  int get inactiveVillageCount => villages.length - activeVillageCount;
  int get adminUserCount =>
      users.where((item) => item.accountType == 'admin').length;
  int get temporaryUserCount =>
      users.where((item) => item.accountType == 'temporary').length;
  bool get schemaMatches => schemaVersion == expectedSchemaVersion;
}

class PackageSettingsInfo {
  const PackageSettingsInfo({
    required this.packageName,
    required this.dataFamilyId,
    required this.localReplicaId,
    required this.encryptionKeyId,
    required this.createdAt,
    required this.lastOpenedAt,
    required this.lastTrustedTime,
  });

  final String packageName;
  final String dataFamilyId;
  final String localReplicaId;
  final String encryptionKeyId;
  final DateTime? createdAt;
  final DateTime? lastOpenedAt;
  final DateTime? lastTrustedTime;
}

class TownSettingsInfo {
  const TownSettingsInfo({
    required this.id,
    required this.name,
    required this.status,
  });

  final String id;
  final String name;
  final String status;
}

class VillageSettingsInfo {
  const VillageSettingsInfo({
    required this.id,
    required this.name,
    required this.status,
  });

  final String id;
  final String name;
  final String status;
}

class UserSettingsInfo {
  const UserSettingsInfo({
    required this.id,
    required this.username,
    required this.displayName,
    required this.accountType,
    required this.status,
    required this.roleNames,
    required this.allowedVillageCount,
    required this.createdAt,
    required this.updatedAt,
    required this.validFrom,
    required this.validTo,
  });

  final String id;
  final String username;
  final String displayName;
  final String accountType;
  final String status;
  final List<String> roleNames;
  final int allowedVillageCount;
  final DateTime createdAt;
  final DateTime updatedAt;
  final DateTime? validFrom;
  final DateTime? validTo;
}
