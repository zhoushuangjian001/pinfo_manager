import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../application/common/write_context.dart';
import '../../application/package/package_discovery_service.dart';
import '../../data/db/app_database.dart';
import '../../data/package/data_package_store.dart';

enum PackageIntegrityStatus { unknown, valid, failed }

enum MaintenanceMode { none, backup, restore, sync, upgrade, healthCheck }

class PackageSessionState {
  const PackageSessionState({
    this.packageId,
    this.packagePath,
    this.dataFamilyId,
    this.replicaId,
    this.packageName,
    this.townName,
    this.userId,
    this.userDisplayName,
    this.userType,
    this.permissions = const <String>{},
    this.allowedVillageIds = const <String>{},
    this.integrityStatus = PackageIntegrityStatus.unknown,
    this.maintenanceMode = MaintenanceMode.none,
    this.isLocked = false,
    this.lockReason,
    this.hasPendingCommit = false,
    this.isReadonly = false,
    this.readonlyReason,
    this.isTrustedTimeValid = true,
    this.isBusy = false,
    this.lastError,
  });

  final String? packageId;
  final String? packagePath;
  final String? dataFamilyId;
  final String? replicaId;
  final String? packageName;
  final String? townName;
  final String? userId;
  final String? userDisplayName;
  final String? userType;
  final Set<String> permissions;
  final Set<String> allowedVillageIds;
  final PackageIntegrityStatus integrityStatus;
  final MaintenanceMode maintenanceMode;
  final bool isLocked;
  final String? lockReason;
  final bool hasPendingCommit;
  final bool isReadonly;
  final String? readonlyReason;
  final bool isTrustedTimeValid;
  final bool isBusy;
  final String? lastError;

  bool get hasPackage => packageId != null;
  bool get isAuthenticated => userId != null;
  bool get hasIntegrityFailure =>
      integrityStatus == PackageIntegrityStatus.failed;
  bool get isInMaintenance => maintenanceMode != MaintenanceMode.none;
  bool get requiresRepair =>
      hasIntegrityFailure || isLocked || hasPendingCommit;

  PackageSessionState copyWith({
    String? packageId,
    String? packagePath,
    String? dataFamilyId,
    String? replicaId,
    String? packageName,
    String? townName,
    String? userId,
    String? userDisplayName,
    String? userType,
    Set<String>? permissions,
    Set<String>? allowedVillageIds,
    PackageIntegrityStatus? integrityStatus,
    MaintenanceMode? maintenanceMode,
    bool? isLocked,
    String? lockReason,
    bool? hasPendingCommit,
    bool? isReadonly,
    String? readonlyReason,
    bool? isTrustedTimeValid,
    bool? isBusy,
    String? lastError,
    bool clearUser = false,
    bool clearLastError = false,
  }) {
    return PackageSessionState(
      packageId: packageId ?? this.packageId,
      packagePath: packagePath ?? this.packagePath,
      dataFamilyId: dataFamilyId ?? this.dataFamilyId,
      replicaId: replicaId ?? this.replicaId,
      packageName: packageName ?? this.packageName,
      townName: townName ?? this.townName,
      userId: clearUser ? null : userId ?? this.userId,
      userDisplayName: clearUser
          ? null
          : userDisplayName ?? this.userDisplayName,
      userType: clearUser ? null : userType ?? this.userType,
      permissions: clearUser
          ? const <String>{}
          : permissions ?? this.permissions,
      allowedVillageIds: clearUser
          ? const <String>{}
          : allowedVillageIds ?? this.allowedVillageIds,
      integrityStatus: integrityStatus ?? this.integrityStatus,
      maintenanceMode: maintenanceMode ?? this.maintenanceMode,
      isLocked: isLocked ?? this.isLocked,
      lockReason: lockReason ?? this.lockReason,
      hasPendingCommit: hasPendingCommit ?? this.hasPendingCommit,
      isReadonly: isReadonly ?? this.isReadonly,
      readonlyReason: readonlyReason ?? this.readonlyReason,
      isTrustedTimeValid: isTrustedTimeValid ?? this.isTrustedTimeValid,
      isBusy: isBusy ?? this.isBusy,
      lastError: clearLastError ? null : lastError ?? this.lastError,
    );
  }
}

class PackageSessionController extends StateNotifier<PackageSessionState> {
  PackageSessionController(this._store) : super(const PackageSessionState());

  final DataPackageStore _store;

  DataPackageMetadata? _selectedPackage;
  AuthenticatedDataPackage? _authenticatedPackage;

  AppDatabase? get database => _authenticatedPackage?.database;
  WriteContext? get writeContext {
    final authenticated = _authenticatedPackage;
    if (authenticated == null) return null;
    return WriteContext(
      database: authenticated.database,
      replicaId: authenticated.metadata.manifest.localReplicaId,
      userId: authenticated.user.id,
      hmacKey: authenticated.databaseKey,
      allowedVillageIds: authenticated.user.allowedVillageIds,
    );
  }

  Future<bool> selectPackageDirectory(String path) async {
    state = state.copyWith(isBusy: true, clearLastError: true, clearUser: true);
    _closeAuthenticatedPackage();
    _selectedPackage = null;
    try {
      final metadata = await _store.inspectPackage(Directory(path));
      _selectedPackage = metadata;
      _authenticatedPackage = null;
      state = _stateFromMetadata(metadata).copyWith(isBusy: false);
      return metadata.integrityStatus == DataPackageIntegrityStatus.valid &&
          !metadata.isLocked &&
          !metadata.hasPendingCommit;
    } on DataPackageException catch (error) {
      state = const PackageSessionState().copyWith(
        isBusy: false,
        lastError: error.message,
      );
      return false;
    } catch (error) {
      state = const PackageSessionState().copyWith(
        isBusy: false,
        lastError: '无法识别数据包：$error',
      );
      return false;
    }
  }

  Future<bool> createPackage({
    required String parentDirectoryPath,
    required String packageName,
    required String townName,
    required String adminUsername,
    required String adminDisplayName,
    required String adminPassword,
  }) async {
    state = state.copyWith(isBusy: true, clearLastError: true);
    _closeAuthenticatedPackage();
    _selectedPackage = null;
    try {
      final metadata = await _store.createPackage(
        CreateDataPackageRequest(
          parentDirectory: Directory(parentDirectoryPath),
          packageName: packageName.trim(),
          townName: townName.trim(),
          adminUsername: adminUsername.trim(),
          adminDisplayName: adminDisplayName.trim().isEmpty
              ? adminUsername.trim()
              : adminDisplayName.trim(),
          adminPassword: adminPassword,
        ),
      );
      _selectedPackage = metadata;
      _authenticatedPackage = null;
      state = _stateFromMetadata(metadata).copyWith(isBusy: false);
      return true;
    } on DataPackageException catch (error) {
      state = const PackageSessionState().copyWith(
        isBusy: false,
        lastError: error.message,
      );
      return false;
    } catch (error) {
      state = const PackageSessionState().copyWith(
        isBusy: false,
        lastError: '创建数据包失败：$error',
      );
      return false;
    }
  }

  Future<bool> login({
    required String username,
    required String password,
  }) async {
    final selected = _selectedPackage;
    if (selected == null) {
      state = state.copyWith(lastError: '请先选择数据包');
      return false;
    }

    state = state.copyWith(isBusy: true, clearLastError: true);
    try {
      final authenticated = await _store.authenticate(
        metadata: selected,
        username: username.trim(),
        password: password,
      );
      _authenticatedPackage = authenticated;
      state = _stateFromMetadata(authenticated.metadata).copyWith(
        userId: authenticated.user.id,
        userDisplayName: authenticated.user.displayName,
        userType: authenticated.user.accountType,
        permissions: authenticated.user.accountType == 'admin'
            ? const {'*'}
            : const <String>{},
        allowedVillageIds: authenticated.user.allowedVillageIds,
        isBusy: false,
      );
      return true;
    } on DataPackageNeedsRepairException catch (error) {
      state = _stateFromMetadata(selected).copyWith(
        isBusy: false,
        integrityStatus: PackageIntegrityStatus.failed,
        lastError: error.message,
      );
      return false;
    } on DataPackageException catch (error) {
      state = state.copyWith(isBusy: false, lastError: error.message);
      return false;
    } catch (error) {
      state = state.copyWith(isBusy: false, lastError: '登录失败：$error');
      return false;
    }
  }

  Future<bool> repairSelectedPackage() async {
    final selected = _selectedPackage;
    if (selected == null) {
      state = state.copyWith(lastError: '请先选择数据包');
      return false;
    }

    state = state.copyWith(isBusy: true, clearLastError: true);
    try {
      final metadata = await _store.clearRepairMarkers(
        selected.packageDirectory,
      );
      _selectedPackage = metadata;
      state = _stateFromMetadata(metadata).copyWith(isBusy: false);
      return true;
    } on DataPackageException catch (error) {
      state = state.copyWith(isBusy: false, lastError: error.message);
      return false;
    } catch (error) {
      state = state.copyWith(isBusy: false, lastError: '修复失败：$error');
      return false;
    }
  }

  void logout() {
    final selected = _selectedPackage;
    _closeAuthenticatedPackage();
    state = selected == null
        ? const PackageSessionState()
        : _stateFromMetadata(selected);
  }

  void closePackage() {
    _closeAuthenticatedPackage();
    _selectedPackage = null;
    state = const PackageSessionState();
  }

  void markIntegrityFailed() {
    state = state.copyWith(integrityStatus: PackageIntegrityStatus.failed);
  }

  void beginMaintenance(MaintenanceMode mode) {
    state = state.copyWith(maintenanceMode: mode);
  }

  void closeForMaintenance(MaintenanceMode mode) {
    state = state.copyWith(maintenanceMode: mode, isBusy: true);
    _closeAuthenticatedPackage();
  }

  void endMaintenance() {
    state = state.copyWith(maintenanceMode: MaintenanceMode.none);
  }

  PackageSessionState _stateFromMetadata(DataPackageMetadata metadata) {
    return PackageSessionState(
      packageId: metadata.manifest.packageId,
      packagePath: metadata.packageDirectory.path,
      dataFamilyId: metadata.manifest.dataFamilyId,
      replicaId: metadata.manifest.localReplicaId,
      packageName: metadata.manifest.packageName,
      townName: metadata.manifest.townName,
      integrityStatus:
          metadata.integrityStatus == DataPackageIntegrityStatus.valid
          ? PackageIntegrityStatus.valid
          : PackageIntegrityStatus.failed,
      isLocked: metadata.isLocked,
      lockReason: metadata.lockReason,
      hasPendingCommit: metadata.hasPendingCommit,
      readonlyReason: metadata.integrityMessage,
    );
  }

  void _closeAuthenticatedPackage() {
    final authenticated = _authenticatedPackage;
    if (authenticated != null) {
      _store.closeAuthenticatedPackage(authenticated);
      _authenticatedPackage = null;
    }
  }
}

final dataPackageStoreProvider = Provider<DataPackageStore>(
  (ref) => DataPackageStore(),
);

final packageDiscoveryServiceProvider = Provider<PackageDiscoveryService>(
  (ref) => PackageDiscoveryService(ref.watch(dataPackageStoreProvider)),
);

final packageDiscoveryProvider =
    FutureProvider.autoDispose<PackageDiscoveryResult>(
      (ref) => ref.watch(packageDiscoveryServiceProvider).scan(),
    );

final packageSessionControllerProvider =
    StateNotifierProvider<PackageSessionController, PackageSessionState>(
      (ref) => PackageSessionController(ref.watch(dataPackageStoreProvider)),
    );

final currentDatabaseProvider = Provider<AppDatabase?>((ref) {
  ref.watch(packageSessionControllerProvider);
  return ref.read(packageSessionControllerProvider.notifier).database;
});

final currentWriteContextProvider = Provider<WriteContext?>((ref) {
  ref.watch(packageSessionControllerProvider);
  return ref.read(packageSessionControllerProvider.notifier).writeContext;
});
