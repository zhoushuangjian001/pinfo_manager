import 'dart:typed_data';

import '../../data/db/app_database.dart';

class WriteContext {
  const WriteContext({
    required this.database,
    required this.replicaId,
    required this.userId,
    required this.hmacKey,
    this.allowedVillageIds = const <String>{},
  });

  final AppDatabase database;
  final String replicaId;
  final String userId;
  final Uint8List hmacKey;
  final Set<String> allowedVillageIds;

  bool get hasVillageRestrictions => allowedVillageIds.isNotEmpty;
}
