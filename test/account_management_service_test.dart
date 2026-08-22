import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:population_workbench/application/common/write_context.dart';
import 'package:population_workbench/application/settings/account_management_service.dart';
import 'package:population_workbench/core/security/password_crypto.dart';
import 'package:population_workbench/data/package/data_package_store.dart';

void main() {
  test('account management creates an account that can log in', () async {
    final fixture = await _openFixture('population_account_create_test_');
    addTearDown(fixture.dispose);
    final service = AccountManagementService(
      passwordCrypto: PasswordCrypto(iterations: 1000),
    );
    final villageId =
        fixture.context.database.raw
                .select(
                  "SELECT id FROM villages WHERE status = 'active' LIMIT 1;",
                )
                .single['id']
            as String;
    final initialSnapshot = await service.getSnapshot(fixture.context);
    expect(initialSnapshot.assignableRoles.map((role) => role.name), [
      '只读账号',
      '录入账号',
      '报表账号',
    ]);
    final readerRoleId = initialSnapshot.assignableRoles
        .singleWhere((role) => role.code == 'reader')
        .id;

    await service.createAccount(
      fixture.context,
      packageDirectory: fixture.packageDirectory,
      draft: AccountDraft(
        username: 'village_reader',
        displayName: '村级查询员',
        roleId: readerRoleId,
        allowedVillageIds: {villageId},
        validFrom: DateTime.now().subtract(const Duration(days: 1)),
        validTo: DateTime.now().add(const Duration(days: 30)),
        status: 'active',
        password: 'reader123',
      ),
    );

    final snapshot = await service.getSnapshot(fixture.context);
    expect(snapshot.accounts, hasLength(2));
    final reader = snapshot.accounts.singleWhere(
      (account) => account.username == 'village_reader',
    );
    expect(reader.displayName, '村级查询员');
    expect(reader.allowedVillageIds, {villageId});
    expect(reader.roleNames, ['只读账号']);
    expect(reader.isAdmin, isFalse);

    fixture.closeAuthenticated();
    final metadata = await fixture.store.inspectPackage(
      fixture.packageDirectory,
    );
    expect(metadata.manifest.keySlots, hasLength(2));
    expect(
      metadata.manifest.keySlots
          .singleWhere((slot) => slot.username == 'village_reader')
          .slotType,
      'account_password',
    );
    final authenticated = await fixture.store.authenticate(
      metadata: metadata,
      username: 'village_reader',
      password: 'reader123',
    );
    expect(authenticated.user.displayName, '村级查询员');
    expect(authenticated.user.allowedVillageIds, {villageId});
    fixture.store.closeAuthenticatedPackage(authenticated);
  });

  test(
    'account management updates credentials and soft deletes account',
    () async {
      final fixture = await _openFixture('population_account_update_test_');
      addTearDown(fixture.dispose);
      final service = AccountManagementService(
        passwordCrypto: PasswordCrypto(iterations: 1000),
      );
      await service.createAccount(
        fixture.context,
        packageDirectory: fixture.packageDirectory,
        draft: const AccountDraft(
          username: 'operator_old',
          displayName: '旧名称',
          roleId: null,
          allowedVillageIds: {},
          validFrom: null,
          validTo: null,
          status: 'active',
          password: 'password123',
        ),
      );
      final account = (await service.getSnapshot(
        fixture.context,
      )).accounts.singleWhere((item) => item.username == 'operator_old');

      await service.updateAccount(
        fixture.context,
        packageDirectory: fixture.packageDirectory,
        accountId: account.id,
        draft: const AccountDraft(
          username: 'operator_new',
          displayName: '新名称',
          roleId: null,
          allowedVillageIds: {},
          validFrom: null,
          validTo: null,
          status: 'active',
          password: 'newpassword123',
        ),
      );
      final updated = (await service.getSnapshot(
        fixture.context,
      )).accounts.singleWhere((item) => item.id == account.id);
      expect(updated.username, 'operator_new');
      expect(updated.displayName, '新名称');
      expect(updated.objectVersion, 2);

      fixture.closeAuthenticated();
      var metadata = await fixture.store.inspectPackage(
        fixture.packageDirectory,
      );
      await expectLater(
        fixture.store.authenticate(
          metadata: metadata,
          username: 'operator_old',
          password: 'password123',
        ),
        throwsA(isA<DataPackageAuthenticationException>()),
      );
      final updatedLogin = await fixture.store.authenticate(
        metadata: metadata,
        username: 'operator_new',
        password: 'newpassword123',
      );
      fixture.store.closeAuthenticatedPackage(updatedLogin);

      final adminLogin = await fixture.store.authenticate(
        metadata: metadata,
        username: 'admin',
        password: 'password123',
      );
      fixture.replaceAuthenticated(adminLogin);
      await service.deleteAccount(
        fixture.context,
        packageDirectory: fixture.packageDirectory,
        accountId: account.id,
      );
      expect(
        fixture.context.database.raw.select(
          'SELECT status, deleted_at FROM users WHERE id = ?;',
          [account.id],
        ).single['status'],
        'deleted',
      );
      fixture.closeAuthenticated();
      metadata = await fixture.store.inspectPackage(fixture.packageDirectory);
      await expectLater(
        fixture.store.authenticate(
          metadata: metadata,
          username: 'operator_new',
          password: 'newpassword123',
        ),
        throwsA(isA<DataPackageAuthenticationException>()),
      );
    },
  );

  test(
    'account management protects admin and rejects non-admin actor',
    () async {
      final fixture = await _openFixture('population_account_guard_test_');
      addTearDown(fixture.dispose);
      final service = AccountManagementService(
        passwordCrypto: PasswordCrypto(iterations: 1000),
      );
      final admin = (await service.getSnapshot(
        fixture.context,
      )).accounts.single;
      const draft = AccountDraft(
        username: 'admin',
        displayName: '管理员',
        roleId: null,
        allowedVillageIds: {},
        validFrom: null,
        validTo: null,
        status: 'active',
        password: null,
      );

      await expectLater(
        service.updateAccount(
          fixture.context,
          packageDirectory: fixture.packageDirectory,
          accountId: admin.id,
          draft: draft,
        ),
        throwsA(
          isA<AccountManagementException>().having(
            (error) => error.message,
            'message',
            contains('管理员账号受保护'),
          ),
        ),
      );
      await expectLater(
        service.deleteAccount(
          fixture.context,
          packageDirectory: fixture.packageDirectory,
          accountId: admin.id,
        ),
        throwsA(isA<AccountManagementException>()),
      );

      final nonAdminContext = WriteContext(
        database: fixture.context.database,
        replicaId: fixture.context.replicaId,
        userId: 'not-an-admin',
        hmacKey: fixture.context.hmacKey,
      );
      await expectLater(
        service.createAccount(
          nonAdminContext,
          packageDirectory: fixture.packageDirectory,
          draft: const AccountDraft(
            username: 'blocked',
            displayName: '无权限账号',
            roleId: null,
            allowedVillageIds: {},
            validFrom: null,
            validTo: null,
            status: 'active',
            password: 'password123',
          ),
        ),
        throwsA(
          isA<AccountManagementException>().having(
            (error) => error.message,
            'message',
            '仅管理员可以管理账号',
          ),
        ),
      );
    },
  );
}

Future<_PackageFixture> _openFixture(String prefix) async {
  final parentDirectory = await Directory.systemTemp.createTemp(prefix);
  final store = DataPackageStore(
    passwordCrypto: PasswordCrypto(iterations: 1000),
  );
  final metadata = await store.createPackage(
    CreateDataPackageRequest(
      parentDirectory: parentDirectory,
      packageName: '塘河镇人口库',
      townName: '塘河镇',
      adminUsername: 'admin',
      adminDisplayName: '管理员',
      adminPassword: 'password123',
    ),
  );
  final authenticated = await store.authenticate(
    metadata: metadata,
    username: 'admin',
    password: 'password123',
  );
  return _PackageFixture(
    parentDirectory: parentDirectory,
    packageDirectory: metadata.packageDirectory,
    store: store,
    authenticated: authenticated,
  );
}

class _PackageFixture {
  _PackageFixture({
    required this.parentDirectory,
    required this.packageDirectory,
    required this.store,
    required AuthenticatedDataPackage authenticated,
  }) : _authenticated = authenticated;

  final Directory parentDirectory;
  final Directory packageDirectory;
  final DataPackageStore store;
  AuthenticatedDataPackage? _authenticated;

  WriteContext get context {
    final authenticated = _authenticated!;
    return WriteContext(
      database: authenticated.database,
      replicaId: authenticated.metadata.manifest.localReplicaId,
      userId: authenticated.user.id,
      hmacKey: authenticated.databaseKey,
    );
  }

  void replaceAuthenticated(AuthenticatedDataPackage value) {
    _authenticated = value;
  }

  void closeAuthenticated() {
    final authenticated = _authenticated;
    if (authenticated == null) return;
    store.closeAuthenticatedPackage(authenticated);
    _authenticated = null;
  }

  void dispose() {
    closeAuthenticated();
    if (parentDirectory.existsSync()) {
      parentDirectory.deleteSync(recursive: true);
    }
  }
}
