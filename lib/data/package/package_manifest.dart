class DataPackageManifest {
  const DataPackageManifest({
    required this.packageId,
    required this.dataFamilyId,
    required this.localReplicaId,
    required this.packageName,
    required this.townName,
    required this.schemaVersion,
    required this.databaseRelativePath,
    required this.createdAt,
    required this.keySlots,
  });

  final String packageId;
  final String dataFamilyId;
  final String localReplicaId;
  final String packageName;
  final String townName;
  final int schemaVersion;
  final String databaseRelativePath;
  final DateTime createdAt;
  final List<KeySlotEnvelope> keySlots;

  DataPackageManifest copyWith({
    int? schemaVersion,
    List<KeySlotEnvelope>? keySlots,
  }) {
    return DataPackageManifest(
      packageId: packageId,
      dataFamilyId: dataFamilyId,
      localReplicaId: localReplicaId,
      packageName: packageName,
      townName: townName,
      schemaVersion: schemaVersion ?? this.schemaVersion,
      databaseRelativePath: databaseRelativePath,
      createdAt: createdAt,
      keySlots: keySlots ?? this.keySlots,
    );
  }

  factory DataPackageManifest.fromJson(Map<String, Object?> json) {
    return DataPackageManifest(
      packageId: json['package_id'] as String,
      dataFamilyId: json['data_family_id'] as String,
      localReplicaId: json['local_replica_id'] as String,
      packageName: json['package_name'] as String,
      townName: json['town_name'] as String,
      schemaVersion: json['schema_version'] as int,
      databaseRelativePath: json['database_relative_path'] as String,
      createdAt: DateTime.parse(json['created_at'] as String),
      keySlots: [
        for (final slot in json['key_slots'] as List<Object?>)
          KeySlotEnvelope.fromJson(Map<String, Object?>.from(slot as Map)),
      ],
    );
  }

  Map<String, Object?> toJson() {
    return {
      'package_id': packageId,
      'data_family_id': dataFamilyId,
      'local_replica_id': localReplicaId,
      'package_name': packageName,
      'town_name': townName,
      'schema_version': schemaVersion,
      'database_relative_path': databaseRelativePath,
      'created_at': createdAt.toIso8601String(),
      'key_slots': [for (final slot in keySlots) slot.toJson()],
    };
  }
}

class KeySlotEnvelope {
  const KeySlotEnvelope({
    required this.id,
    required this.slotType,
    required this.username,
    required this.kdfSaltBase64,
    required this.kdfParams,
    required this.encryptedDatabaseKeyBase64,
    required this.nonceBase64,
    required this.macBase64,
    required this.status,
    this.userId,
  });

  final String id;
  final String slotType;
  final String? userId;
  final String username;
  final String kdfSaltBase64;
  final Map<String, Object?> kdfParams;
  final String encryptedDatabaseKeyBase64;
  final String nonceBase64;
  final String macBase64;
  final String status;

  KeySlotEnvelope copyWith({String? username, String? status}) {
    return KeySlotEnvelope(
      id: id,
      slotType: slotType,
      userId: userId,
      username: username ?? this.username,
      kdfSaltBase64: kdfSaltBase64,
      kdfParams: kdfParams,
      encryptedDatabaseKeyBase64: encryptedDatabaseKeyBase64,
      nonceBase64: nonceBase64,
      macBase64: macBase64,
      status: status ?? this.status,
    );
  }

  factory KeySlotEnvelope.fromJson(Map<String, Object?> json) {
    return KeySlotEnvelope(
      id: json['id'] as String,
      slotType: json['slot_type'] as String,
      userId: json['user_id'] as String?,
      username: json['username'] as String,
      kdfSaltBase64: json['kdf_salt_base64'] as String,
      kdfParams: Map<String, Object?>.from(json['kdf_params'] as Map),
      encryptedDatabaseKeyBase64:
          json['encrypted_database_key_base64'] as String,
      nonceBase64: json['nonce_base64'] as String,
      macBase64: json['mac_base64'] as String,
      status: json['status'] as String,
    );
  }

  Map<String, Object?> toJson() {
    return {
      'id': id,
      'slot_type': slotType,
      'user_id': userId,
      'username': username,
      'kdf_salt_base64': kdfSaltBase64,
      'kdf_params': kdfParams,
      'encrypted_database_key_base64': encryptedDatabaseKeyBase64,
      'nonce_base64': nonceBase64,
      'mac_base64': macBase64,
      'status': status,
    };
  }
}
