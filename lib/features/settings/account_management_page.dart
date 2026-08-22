import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/session/package_session.dart';
import '../../application/settings/account_management_service.dart';
import '../../application/settings/settings_service.dart';
import '../shared/app_notifications.dart';
import '../shared/page_layout/workbench_page_scaffold.dart';

class AccountManagementPage extends ConsumerStatefulWidget {
  const AccountManagementPage({super.key});

  @override
  ConsumerState<AccountManagementPage> createState() =>
      _AccountManagementPageState();
}

class _AccountManagementPageState extends ConsumerState<AccountManagementPage> {
  bool _isRunning = false;

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(packageSessionControllerProvider);
    if (session.userType != 'admin') {
      return WorkbenchPageScaffold(
        title: '账号管理',
        description: '当前账号没有账号管理权限。',
        type: WorkbenchPageType.workflow,
        parentLabel: '系统设置',
        onBack: () => context.go('/app/dashboard/town'),
        backTooltip: '返回看板',
        children: const [_AccessDeniedNotice()],
      );
    }

    final snapshot = ref.watch(accountManagementProvider);
    return WorkbenchPageScaffold(
      title: '账号管理',
      description: '管理账号身份、角色、行政村范围、有效期和启用状态。',
      type: WorkbenchPageType.workflow,
      parentLabel: '系统设置',
      showBackButton: true,
      onBack: _isRunning ? null : () => context.go('/app/settings'),
      backTooltip: '返回系统设置',
      backButtonKey: const ValueKey('account-management-back'),
      secondaryActions: [
        _AccountHeaderActions(
          isRunning: _isRunning,
          canCreate: snapshot.valueOrNull != null,
          onRefresh: () => ref.invalidate(accountManagementProvider),
          onCreate: () => _openEditor(snapshot.requireValue),
        ),
      ],
      children: [
        snapshot.when(
          data: (data) => _AccountLedgerPanel(
            snapshot: data,
            isRunning: _isRunning,
            onEdit: (account) => _openEditor(data, account),
            onDelete: _deleteAccount,
          ),
          loading: () => const _AccountLoadingPanel(),
          error: (error, stackTrace) => _AccountErrorPanel(
            error: error,
            onRetry: () => ref.invalidate(accountManagementProvider),
          ),
        ),
      ],
    );
  }

  Future<void> _openEditor(
    AccountManagementSnapshot snapshot, [
    ManagedAccount? account,
  ]) async {
    if (_isRunning) return;
    final draft = await showDialog<AccountDraft>(
      context: context,
      barrierDismissible: false,
      builder: (context) =>
          AccountEditorDialog(snapshot: snapshot, initial: account),
    );
    if (draft == null || !mounted) return;

    await _runMutation(() async {
      final writeContext = ref.read(currentWriteContextProvider);
      final packagePath = ref
          .read(packageSessionControllerProvider)
          .packagePath;
      if (writeContext == null || packagePath == null) {
        throw const AccountManagementException('当前没有可写入的数据包');
      }
      final service = ref.read(accountManagementServiceProvider);
      if (account == null) {
        await service.createAccount(
          writeContext,
          packageDirectory: Directory(packagePath),
          draft: draft,
        );
      } else {
        await service.updateAccount(
          writeContext,
          packageDirectory: Directory(packagePath),
          accountId: account.id,
          draft: draft,
        );
      }
      _showMessage(account == null ? '账号已新增。' : '账号信息已更新。');
    });
  }

  Future<void> _deleteAccount(ManagedAccount account) async {
    if (_isRunning || account.isAdmin) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('删除账号'),
        content: Text('确认删除账号“${account.username}”？删除后该账号将无法登录，历史审计记录仍会保留。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('取消'),
          ),
          FilledButton.icon(
            onPressed: () => Navigator.of(context).pop(true),
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(context).colorScheme.error,
            ),
            icon: const Icon(Icons.delete_outline_rounded),
            label: const Text('删除账号'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    await _runMutation(() async {
      final writeContext = ref.read(currentWriteContextProvider);
      final packagePath = ref
          .read(packageSessionControllerProvider)
          .packagePath;
      if (writeContext == null || packagePath == null) {
        throw const AccountManagementException('当前没有可写入的数据包');
      }
      await ref
          .read(accountManagementServiceProvider)
          .deleteAccount(
            writeContext,
            packageDirectory: Directory(packagePath),
            accountId: account.id,
          );
      _showMessage('账号已删除。');
    });
  }

  Future<void> _runMutation(Future<void> Function() operation) async {
    setState(() => _isRunning = true);
    try {
      await operation();
      ref.invalidate(accountManagementProvider);
      ref.invalidate(settingsOverviewProvider);
    } on Object catch (error) {
      _showMessage('$error', isError: true);
    } finally {
      if (mounted) setState(() => _isRunning = false);
    }
  }

  void _showMessage(String message, {bool isError = false}) {
    if (!mounted) return;
    if (isError) {
      AppNotifications.error(message);
    } else {
      AppNotifications.success(message);
    }
  }
}

class _AccountHeaderActions extends StatelessWidget {
  const _AccountHeaderActions({
    required this.isRunning,
    required this.canCreate,
    required this.onRefresh,
    required this.onCreate,
  });

  final bool isRunning;
  final bool canCreate;
  final VoidCallback onRefresh;
  final VoidCallback onCreate;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final iconButtonStyle = IconButton.styleFrom(
      fixedSize: const Size.square(40),
      minimumSize: const Size.square(40),
      maximumSize: const Size.square(40),
      padding: EdgeInsets.zero,
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      visualDensity: VisualDensity.compact,
      foregroundColor: colorScheme.primary,
      disabledForegroundColor: _AccountTone.muted,
      side: BorderSide(color: colorScheme.outlineVariant),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(7)),
    );
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton.outlined(
          key: const ValueKey('account-management-refresh'),
          onPressed: isRunning ? null : onRefresh,
          tooltip: '刷新账号',
          style: iconButtonStyle,
          icon: const Icon(Icons.refresh_rounded, size: 18),
        ),
        const SizedBox(width: 8),
        SizedBox(
          height: 40,
          child: FilledButton.icon(
            key: const ValueKey('account-management-create'),
            onPressed: isRunning || !canCreate ? null : onCreate,
            style: FilledButton.styleFrom(
              minimumSize: const Size(0, 40),
              padding: const EdgeInsets.symmetric(horizontal: 13),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              visualDensity: VisualDensity.compact,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(7),
              ),
            ),
            icon: const Icon(Icons.person_add_alt_1_rounded, size: 18),
            label: const Text('新增账号'),
          ),
        ),
      ],
    );
  }
}

class _AccountLedgerPanel extends StatelessWidget {
  const _AccountLedgerPanel({
    required this.snapshot,
    required this.isRunning,
    required this.onEdit,
    required this.onDelete,
  });

  final AccountManagementSnapshot snapshot;
  final bool isRunning;
  final ValueChanged<ManagedAccount> onEdit;
  final ValueChanged<ManagedAccount> onDelete;

  @override
  Widget build(BuildContext context) {
    final ruleColor = Theme.of(context).colorScheme.outlineVariant;
    return Container(
      key: const ValueKey('account-ledger-panel'),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(8),
      ),
      foregroundDecoration: BoxDecoration(
        border: Border.all(color: ruleColor),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
            child: Row(
              children: [
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: _AccountTone.primary.withValues(alpha: 0.09),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: const SizedBox.square(
                    dimension: 30,
                    child: Icon(
                      Icons.manage_accounts_outlined,
                      size: 18,
                      color: _AccountTone.primary,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    '全部账号',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0,
                    ),
                  ),
                ),
                Text(
                  '共 ${snapshot.accounts.length} 个',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: _AccountTone.muted,
                    fontWeight: FontWeight.w700,
                    fontFeatures: const [FontFeature.tabularFigures()],
                    letterSpacing: 0,
                  ),
                ),
              ],
            ),
          ),
          Divider(height: 1, color: ruleColor),
          if (snapshot.accounts.isEmpty)
            const Padding(
              padding: EdgeInsets.all(24),
              child: Center(child: Text('暂无账号')),
            )
          else
            LayoutBuilder(
              builder: (context, constraints) {
                if (constraints.maxWidth < 860) {
                  return _CompactAccountList(
                    snapshot: snapshot,
                    isRunning: isRunning,
                    onEdit: onEdit,
                    onDelete: onDelete,
                  );
                }
                return _DesktopAccountTable(
                  snapshot: snapshot,
                  isRunning: isRunning,
                  onEdit: onEdit,
                  onDelete: onDelete,
                );
              },
            ),
        ],
      ),
    );
  }
}

class _DesktopAccountTable extends StatelessWidget {
  const _DesktopAccountTable({
    required this.snapshot,
    required this.isRunning,
    required this.onEdit,
    required this.onDelete,
  });

  final AccountManagementSnapshot snapshot;
  final bool isRunning;
  final ValueChanged<ManagedAccount> onEdit;
  final ValueChanged<ManagedAccount> onDelete;

  @override
  Widget build(BuildContext context) {
    final rule = BorderSide(
      color: Theme.of(context).colorScheme.outlineVariant,
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        final tableWidth = constraints.maxWidth < 1200
            ? 1200.0
            : constraints.maxWidth;
        return SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: SizedBox(
            width: tableWidth,
            child: Table(
              key: const ValueKey('account-management-table'),
              columnWidths: const {
                0: FlexColumnWidth(1.15),
                1: FlexColumnWidth(1.05),
                2: FlexColumnWidth(1.15),
                3: FlexColumnWidth(1.65),
                4: FlexColumnWidth(1.75),
                5: FlexColumnWidth(1.35),
                6: FlexColumnWidth(0.85),
              },
              border: TableBorder(horizontalInside: rule, verticalInside: rule),
              defaultVerticalAlignment: TableCellVerticalAlignment.middle,
              children: [
                const TableRow(
                  children: [
                    _TableHeading('账号'),
                    _TableHeading('角色'),
                    _TableHeading('状态'),
                    _TableHeading('有效期'),
                    _TableHeading('权限范围'),
                    _TableHeading('最近更新'),
                    _TableHeading('操作', center: true),
                  ],
                ),
                for (final account in snapshot.accounts)
                  _accountRow(context, account),
              ],
            ),
          ),
        );
      },
    );
  }

  TableRow _accountRow(BuildContext context, ManagedAccount account) {
    return TableRow(
      key: ValueKey('managed-account-row-${account.id}'),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerLowest,
      ),
      children: [
        _PlainCell(
          account.username,
          key: ValueKey('account-table-row-anchor-${account.id}'),
          strong: true,
          tabular: true,
        ),
        _PlainCell(
          account.roleNames.isEmpty ? '未分配' : account.roleNames.join('、'),
        ),
        _AccountStatusCell(account: account),
        _PlainCell(
          _validRange(account.validFrom, account.validTo),
          tabular: true,
        ),
        _AccountPermissionCell(
          account: account,
          roles: _rolesForAccount(snapshot, account),
        ),
        _PlainCell(_dateTime(account.updatedAt), tabular: true),
        _AccountActionsCell(
          account: account,
          enabled: !isRunning,
          onEdit: () => onEdit(account),
          onDelete: () => onDelete(account),
        ),
      ],
    );
  }
}

class _CompactAccountList extends StatelessWidget {
  const _CompactAccountList({
    required this.snapshot,
    required this.isRunning,
    required this.onEdit,
    required this.onDelete,
  });

  final AccountManagementSnapshot snapshot;
  final bool isRunning;
  final ValueChanged<ManagedAccount> onEdit;
  final ValueChanged<ManagedAccount> onDelete;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        for (var index = 0; index < snapshot.accounts.length; index++) ...[
          ColoredBox(
            key: ValueKey(
              'compact-managed-account-surface-${snapshot.accounts[index].id}',
            ),
            color: Theme.of(context).colorScheme.surfaceContainerLowest,
            child: Padding(
              key: ValueKey(
                'compact-managed-account-${snapshot.accounts[index].id}',
              ),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              child: _CompactAccountRecord(
                account: snapshot.accounts[index],
                roles: _rolesForAccount(snapshot, snapshot.accounts[index]),
                enabled: !isRunning,
                onEdit: () => onEdit(snapshot.accounts[index]),
                onDelete: () => onDelete(snapshot.accounts[index]),
              ),
            ),
          ),
          if (index != snapshot.accounts.length - 1)
            Divider(
              height: 1,
              color: Theme.of(context).colorScheme.outlineVariant,
            ),
        ],
      ],
    );
  }
}

class _CompactAccountRecord extends StatelessWidget {
  const _CompactAccountRecord({
    required this.account,
    required this.roles,
    required this.enabled,
    required this.onEdit,
    required this.onDelete,
  });

  final ManagedAccount account;
  final List<AccountRoleOption> roles;
  final bool enabled;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                account.username,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                  fontWeight: FontWeight.w800,
                  fontFeatures: const [FontFeature.tabularFigures()],
                  letterSpacing: 0,
                ),
              ),
            ),
            _AccountActionsCell(
              account: account,
              enabled: enabled,
              onEdit: onEdit,
              onDelete: onDelete,
              compact: true,
            ),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: _CompactField(
                label: '角色',
                value: account.roleNames.isEmpty
                    ? '未分配'
                    : account.roleNames.join('、'),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _CompactPermissionField(account: account, roles: roles),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: _CompactField(
                label: '有效期',
                value: _validRange(account.validFrom, account.validTo),
                tabular: true,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _CompactField(
                label: '最近更新',
                value: _dateTime(account.updatedAt),
                tabular: true,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            const _CompactFieldLabel('状态'),
            const SizedBox(width: 12),
            Expanded(
              child: _AccountStatusCell(account: account, compact: true),
            ),
          ],
        ),
      ],
    );
  }
}

class _TableHeading extends StatelessWidget {
  const _TableHeading(this.text, {this.center = false});

  final String text;
  final bool center;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      key: ValueKey('account-table-heading-$text'),
      height: 40,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        child: Align(
          alignment: center ? Alignment.center : Alignment.centerLeft,
          child: Text(
            text,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.labelMedium?.copyWith(
              fontWeight: FontWeight.w800,
              letterSpacing: 0,
            ),
          ),
        ),
      ),
    );
  }
}

class _PlainCell extends StatelessWidget {
  const _PlainCell(
    this.text, {
    super.key,
    this.strong = false,
    this.tabular = false,
  });

  final String text;
  final bool strong;
  final bool tabular;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: _accountTableRowHeight,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        child: Align(
          alignment: Alignment.centerLeft,
          child: Text(
            text,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              fontWeight: strong ? FontWeight.w800 : FontWeight.w600,
              fontFeatures: tabular
                  ? const [FontFeature.tabularFigures()]
                  : null,
              letterSpacing: 0,
            ),
          ),
        ),
      ),
    );
  }
}

class _AccountStatusCell extends StatelessWidget {
  const _AccountStatusCell({required this.account, this.compact = false});

  final ManagedAccount account;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final isActive = account.status == 'active';
    final content = Text(
      isActive ? '启用' : '停用',
      key: ValueKey('account-status-${account.id}'),
      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
        fontWeight: FontWeight.w600,
        letterSpacing: 0,
      ),
    );
    if (compact) return content;
    return SizedBox(
      height: _accountTableRowHeight,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        child: Align(alignment: Alignment.centerLeft, child: content),
      ),
    );
  }
}

class _AccountPermissionCell extends StatelessWidget {
  const _AccountPermissionCell({required this.account, required this.roles});

  final ManagedAccount account;
  final List<AccountRoleOption> roles;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: _accountTableRowHeight,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        child: Align(
          alignment: Alignment.centerLeft,
          child: _AccountPermissionIndicator(account: account, roles: roles),
        ),
      ),
    );
  }
}

class _AccountPermissionIndicator extends StatelessWidget {
  const _AccountPermissionIndicator({
    required this.account,
    required this.roles,
  });

  final ManagedAccount account;
  final List<AccountRoleOption> roles;

  @override
  Widget build(BuildContext context) {
    final definitions = [
      for (final role in roles)
        ..._accountRoleDefinitions.where(
          (definition) => definition.code == role.code,
        ),
    ];
    final labels = <String>[];
    for (final definition in definitions) {
      for (final permission in definition.permissions) {
        if (!labels.contains(permission)) labels.add(permission);
      }
    }

    late final String tooltip;
    late final Color tone;
    if (account.isAdmin) {
      labels
        ..clear()
        ..add('全部权限');
      tooltip = '拥有人员、家庭、年度业务、报表、附件、数据管理、账号管理和系统设置等全部权限。';
      tone = _AccountTone.primary;
    } else if (labels.isNotEmpty) {
      tooltip = definitions
          .map((definition) => definition.description)
          .join('\n');
      tone = _AccountTone.primary;
    } else if (account.roleNames.isNotEmpty) {
      labels.add('权限待确认');
      tooltip = '${account.roleNames.join('、')}不是当前可分配角色，请重新分配角色以确认权限范围。';
      tone = Theme.of(context).colorScheme.error;
    } else {
      labels.add('无权限');
      tooltip = '当前账号未分配角色，没有业务访问权限。';
      tone = _AccountTone.muted;
    }

    return Tooltip(
      key: ValueKey('account-permission-${account.id}'),
      message: tooltip,
      child: Semantics(
        label: '账号权限：${labels.join('、')}',
        child: Wrap(
          spacing: 4,
          runSpacing: 4,
          children: [
            for (final label in labels)
              _AccountPermissionTag(
                key: ValueKey('account-permission-${account.id}-$label'),
                label: label,
                tone: tone,
              ),
          ],
        ),
      ),
    );
  }
}

class _AccountPermissionTag extends StatelessWidget {
  const _AccountPermissionTag({
    super.key,
    required this.label,
    required this.tone,
  });

  final String label;
  final Color tone;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: tone.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(5),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
        child: Text(
          label,
          style: Theme.of(context).textTheme.labelSmall?.copyWith(
            color: tone,
            fontWeight: FontWeight.w700,
            letterSpacing: 0,
          ),
        ),
      ),
    );
  }
}

class _AccountActionsCell extends StatelessWidget {
  const _AccountActionsCell({
    required this.account,
    required this.enabled,
    required this.onEdit,
    required this.onDelete,
    this.compact = false,
  });

  final ManagedAccount account;
  final bool enabled;
  final VoidCallback onEdit;
  final VoidCallback onDelete;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final height = compact ? 32.0 : _accountTableRowHeight;
    final buttonStyle = compact
        ? IconButton.styleFrom(
            fixedSize: const Size.square(32),
            minimumSize: const Size.square(32),
            maximumSize: const Size.square(32),
            padding: EdgeInsets.zero,
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          )
        : null;
    if (account.isAdmin) {
      return SizedBox(
        height: height,
        child: const Tooltip(
          message: '管理员账号受保护',
          child: Icon(
            Icons.lock_outline_rounded,
            key: ValueKey('protected-admin-account'),
            size: 18,
            color: _AccountTone.muted,
          ),
        ),
      );
    }
    return SizedBox(
      height: height,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          IconButton(
            key: ValueKey('edit-account-${account.id}'),
            onPressed: enabled ? onEdit : null,
            tooltip: '编辑账号',
            style: buttonStyle,
            icon: const Icon(Icons.edit_outlined, size: 18),
          ),
          IconButton(
            key: ValueKey('delete-account-${account.id}'),
            onPressed: enabled ? onDelete : null,
            tooltip: '删除账号',
            color: _AccountTone.danger,
            style: buttonStyle,
            icon: const Icon(Icons.delete_outline_rounded, size: 18),
          ),
        ],
      ),
    );
  }
}

class _CompactField extends StatelessWidget {
  const _CompactField({
    required this.label,
    required this.value,
    this.tabular = false,
  });

  final String label;
  final String value;
  final bool tabular;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: Theme.of(context).textTheme.labelSmall?.copyWith(
            color: _AccountTone.muted,
            fontWeight: FontWeight.w700,
            letterSpacing: 0,
          ),
        ),
        const SizedBox(height: 3),
        Text(
          value,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
            fontWeight: FontWeight.w600,
            fontFeatures: tabular ? const [FontFeature.tabularFigures()] : null,
            letterSpacing: 0,
          ),
        ),
      ],
    );
  }
}

class _CompactPermissionField extends StatelessWidget {
  const _CompactPermissionField({required this.account, required this.roles});

  final ManagedAccount account;
  final List<AccountRoleOption> roles;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const _CompactFieldLabel('权限范围'),
        const SizedBox(height: 3),
        _AccountPermissionIndicator(account: account, roles: roles),
      ],
    );
  }
}

class _CompactFieldLabel extends StatelessWidget {
  const _CompactFieldLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: Theme.of(context).textTheme.labelSmall?.copyWith(
        color: _AccountTone.muted,
        fontWeight: FontWeight.w700,
        letterSpacing: 0,
      ),
    );
  }
}

class AccountEditorDialog extends StatefulWidget {
  const AccountEditorDialog({super.key, required this.snapshot, this.initial});

  final AccountManagementSnapshot snapshot;
  final ManagedAccount? initial;

  @override
  State<AccountEditorDialog> createState() => _AccountEditorDialogState();
}

class _AccountEditorDialogState extends State<AccountEditorDialog> {
  late final TextEditingController _usernameController;
  late final TextEditingController _passwordController;
  late String _roleId;
  late Set<String> _villageIds;
  late bool _isActive;
  DateTime? _validFrom;
  DateTime? _validTo;
  String? _errorText;
  late bool _obscurePassword;

  bool get _isEditing => widget.initial != null;

  @override
  void initState() {
    super.initState();
    final initial = widget.initial;
    _usernameController = TextEditingController(text: initial?.username ?? '');
    _passwordController = TextEditingController();
    _obscurePassword = !_isEditing;
    _roleId = initial?.roleId ?? '';
    _villageIds = {...?initial?.allowedVillageIds};
    _isActive = initial?.status != 'disabled';
    _validFrom = initial?.validFrom;
    _validTo = initial?.validTo;
  }

  @override
  void dispose() {
    _usernameController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final controlFillColor = colorScheme.surfaceContainerLow;
    final rolesById = <String, AccountRoleOption>{};
    for (final role in widget.snapshot.assignableRoles) {
      if (role.id.isNotEmpty) rolesById.putIfAbsent(role.id, () => role);
    }
    final roles = rolesById.values.toList();
    final selectedRole = roles.where((role) => role.id == _roleId).firstOrNull;
    final unavailableRoleName = _roleId.isNotEmpty && selectedRole == null
        ? widget.initial?.roleNames.firstOrNull ?? '历史角色'
        : null;
    final villages = widget.snapshot.villages
        .where(
          (village) => village.isActive || _villageIds.contains(village.id),
        )
        .toList();
    return Dialog(
      key: const ValueKey('account-editor-dialog'),
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      backgroundColor: colorScheme.surfaceContainerLowest,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        side: BorderSide(color: colorScheme.outlineVariant),
        borderRadius: BorderRadius.circular(8),
      ),
      elevation: 8,
      clipBehavior: Clip.antiAlias,
      child: ConstrainedBox(
        key: const ValueKey('account-editor-surface'),
        constraints: const BoxConstraints(maxWidth: 780, maxHeight: 720),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _AccountEditorHeader(
              title: _isEditing ? '编辑账号' : '新增账号',
              subtitle: _isEditing
                  ? '账号 ${widget.initial!.username}'
                  : '创建临时登录账号',
              subtitleIcon: _isEditing
                  ? Icons.alternate_email_rounded
                  : Icons.person_add_alt_1_outlined,
              onClose: () => Navigator.of(context).pop(),
            ),
            Flexible(
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _AccountEditorSection(
                      key: const ValueKey('account-editor-identity-pane'),
                      icon: Icons.badge_outlined,
                      tone: _AccountTone.primary,
                      title: '登录身份',
                      bottomPadding: 12,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _ResponsiveEditorFields(
                            children: [
                              TextField(
                                key: const ValueKey('account-editor-username'),
                                controller: _usernameController,
                                autofocus: !_isEditing,
                                decoration: _editorDecoration(
                                  context,
                                  label: '账号',
                                  icon: Icons.person_outline_rounded,
                                  iconColor: _AccountTone.primary,
                                  fillColor: controlFillColor,
                                ),
                              ),
                              TextField(
                                key: const ValueKey('account-editor-password'),
                                controller: _passwordController,
                                obscureText: _obscurePassword,
                                decoration:
                                    _editorDecoration(
                                      context,
                                      label: _isEditing
                                          ? '新密码（不修改请留空）'
                                          : '登录密码',
                                      icon: Icons.lock_outline_rounded,
                                      iconColor: _AccountTone.primary,
                                      fillColor: controlFillColor,
                                    ).copyWith(
                                      suffixIcon: IconButton(
                                        onPressed: () => setState(
                                          () => _obscurePassword =
                                              !_obscurePassword,
                                        ),
                                        tooltip: _obscurePassword
                                            ? '显示密码'
                                            : '隐藏密码',
                                        icon: Icon(
                                          _obscurePassword
                                              ? Icons.visibility_outlined
                                              : Icons.visibility_off_outlined,
                                          size: 18,
                                        ),
                                      ),
                                    ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 14),
                          Align(
                            alignment: Alignment.centerLeft,
                            child: _AccountEditorStatusField(
                              isActive: _isActive,
                              onChanged: (value) =>
                                  setState(() => _isActive = value),
                            ),
                          ),
                        ],
                      ),
                    ),
                    _AccountEditorSection(
                      key: const ValueKey('account-editor-policy-pane'),
                      icon: Icons.admin_panel_settings_outlined,
                      tone: _AccountTone.primary,
                      title: '访问策略',
                      topPadding: 12,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _ConstrainedEditorField(
                            maxWidth: 360,
                            child: DropdownButtonFormField<String>(
                              key: const ValueKey('account-editor-role'),
                              initialValue: _roleId,
                              decoration: _editorDecoration(
                                context,
                                label: '角色',
                                fillColor: controlFillColor,
                              ),
                              items: [
                                const DropdownMenuItem(
                                  value: '',
                                  child: Text('未分配角色'),
                                ),
                                if (unavailableRoleName != null)
                                  DropdownMenuItem(
                                    value: _roleId,
                                    enabled: false,
                                    child: Text('$unavailableRoleName（不可分配）'),
                                  ),
                                for (final role in roles)
                                  DropdownMenuItem(
                                    value: role.id,
                                    child: Text(role.name),
                                  ),
                              ],
                              onChanged: (value) =>
                                  setState(() => _roleId = value ?? ''),
                            ),
                          ),
                          const SizedBox(height: 14),
                          _AccountRoleAccessGuide(
                            selectedCode: selectedRole?.code,
                          ),
                          const SizedBox(height: 22),
                          const _EditorSubheading(
                            key: ValueKey('account-editor-validity-heading'),
                            icon: Icons.event_available_outlined,
                            tone: _AccountTone.primary,
                            title: '有效期',
                          ),
                          const SizedBox(height: 10),
                          _ValidityEditor(
                            validFrom: _validFrom,
                            validTo: _validTo,
                            fillColor: controlFillColor,
                            onFromChanged: (value) =>
                                setState(() => _validFrom = value),
                            onToChanged: (value) =>
                                setState(() => _validTo = value),
                          ),
                          const SizedBox(height: 22),
                          _EditorSubheading(
                            icon: Icons.location_city_outlined,
                            tone: _AccountTone.primary,
                            title: '行政村权限',
                            value: _villageIds.isEmpty
                                ? '全部行政村'
                                : '已选择 ${_villageIds.length} 个',
                          ),
                          const SizedBox(height: 10),
                          _VillageScopeGrid(
                            villages: villages,
                            selectedIds: _villageIds,
                            tone: _AccountTone.primary,
                            onAllSelected: () =>
                                setState(() => _villageIds.clear()),
                            onChanged: (village, selected) => setState(() {
                              if (selected) {
                                _villageIds.add(village.id);
                              } else {
                                _villageIds.remove(village.id);
                              }
                            }),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            if (_errorText != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 10, 20, 10),
                child: _AccountEditorError(message: _errorText!),
              ),
            _AccountEditorFooter(
              submitLabel: _isEditing ? '保存修改' : '新增账号',
              onCancel: () => Navigator.of(context).pop(),
              onSubmit: _submit,
            ),
          ],
        ),
      ),
    );
  }

  void _submit() {
    final username = _usernameController.text.trim();
    final displayName = widget.initial?.displayName ?? username;
    final password = _passwordController.text;
    String? error;
    if (username.isEmpty) {
      error = '请输入账号';
    } else if (!RegExp(r'^[A-Za-z0-9._-]+$').hasMatch(username)) {
      error = '账号只能包含字母、数字、点、下划线和短横线';
    } else if (!_isEditing && password.isEmpty) {
      error = '请输入登录密码';
    } else if (password.isNotEmpty && password.length < 8) {
      error = '密码至少需要 8 位';
    } else if (_validFrom != null &&
        _validTo != null &&
        _validTo!.isBefore(_validFrom!)) {
      error = '有效期结束日期不能早于开始日期';
    }
    if (error != null) {
      setState(() => _errorText = error);
      return;
    }
    Navigator.of(context).pop(
      AccountDraft(
        username: username,
        displayName: displayName,
        roleId: _roleId.isEmpty ? null : _roleId,
        allowedVillageIds: _villageIds,
        validFrom: _validFrom,
        validTo: _validTo,
        status: _isActive ? 'active' : 'disabled',
        password: password.isEmpty ? null : password,
      ),
    );
  }
}

InputDecoration _editorDecoration(
  BuildContext context, {
  required String label,
  IconData? icon,
  required Color fillColor,
  Color? iconColor,
}) {
  final colorScheme = Theme.of(context).colorScheme;
  final border = OutlineInputBorder(
    borderRadius: BorderRadius.circular(8),
    borderSide: BorderSide(color: colorScheme.outlineVariant),
  );
  return InputDecoration(
    labelText: label,
    prefixIcon: icon == null ? null : Icon(icon, size: 18, color: iconColor),
    prefixIconConstraints: const BoxConstraints.tightFor(
      width: _editorControlHeight,
      height: _editorControlHeight,
    ),
    suffixIconConstraints: const BoxConstraints.tightFor(
      width: _editorControlHeight,
      height: _editorControlHeight,
    ),
    visualDensity: VisualDensity.standard,
    isDense: true,
    filled: true,
    fillColor: fillColor,
    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
    border: border,
    enabledBorder: border,
    disabledBorder: border,
    focusedBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(8),
      borderSide: BorderSide(color: colorScheme.primary, width: 1.3),
    ),
    constraints: const BoxConstraints.tightFor(height: _editorControlHeight),
  );
}

class _EditorIconBadge extends StatelessWidget {
  const _EditorIconBadge({
    super.key,
    required this.icon,
    required this.tone,
    this.dimension = 28,
    this.iconSize = 17,
  });

  final IconData icon;
  final Color tone;
  final double dimension;
  final double iconSize;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: tone.withValues(alpha: 0.11),
        borderRadius: BorderRadius.circular(dimension > 32 ? 8 : 6),
      ),
      child: SizedBox.square(
        dimension: dimension,
        child: Icon(icon, size: iconSize, color: tone),
      ),
    );
  }
}

class _AccountEditorHeader extends StatelessWidget {
  const _AccountEditorHeader({
    required this.title,
    required this.subtitle,
    required this.subtitleIcon,
    required this.onClose,
  });

  final String title;
  final String subtitle;
  final IconData subtitleIcon;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return ColoredBox(
      key: const ValueKey('account-editor-header'),
      color: colorScheme.surfaceContainerLowest,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 18, 16, 18),
        child: Row(
          children: [
            const _EditorIconBadge(
              icon: Icons.manage_accounts_outlined,
              tone: _AccountTone.primary,
              dimension: 40,
              iconSize: 21,
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w900,
                      letterSpacing: 0,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      Icon(subtitleIcon, size: 14, color: _AccountTone.muted),
                      const SizedBox(width: 5),
                      Flexible(
                        child: Text(
                          subtitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(
                                color: _AccountTone.muted,
                                fontWeight: FontWeight.w600,
                                letterSpacing: 0,
                              ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            IconButton(
              key: const ValueKey('account-editor-close'),
              onPressed: onClose,
              tooltip: '关闭',
              style: IconButton.styleFrom(
                fixedSize: const Size.square(36),
                minimumSize: const Size.square(36),
                maximumSize: const Size.square(36),
                padding: EdgeInsets.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                foregroundColor: _AccountTone.muted,
                backgroundColor: colorScheme.surfaceContainerLowest,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(7),
                ),
              ),
              icon: const Icon(Icons.close_rounded, size: 19),
            ),
          ],
        ),
      ),
    );
  }
}

class _AccountEditorSection extends StatelessWidget {
  const _AccountEditorSection({
    super.key,
    required this.icon,
    required this.tone,
    required this.title,
    required this.child,
    this.topPadding = 18,
    this.bottomPadding = 22,
  });

  final IconData icon;
  final Color tone;
  final String title;
  final Widget child;
  final double topPadding;
  final double bottomPadding;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: Theme.of(context).colorScheme.surfaceContainerLowest,
      child: Padding(
        padding: EdgeInsets.fromLTRB(20, topPadding, 20, bottomPadding),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                _EditorIconBadge(
                  key: ValueKey('account-editor-section-icon-$title'),
                  icon: icon,
                  tone: tone,
                ),
                const SizedBox(width: 9),
                Expanded(
                  child: Text(
                    title,
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w900,
                      letterSpacing: 0,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            child,
          ],
        ),
      ),
    );
  }
}

class _EditorSubheading extends StatelessWidget {
  const _EditorSubheading({
    super.key,
    required this.icon,
    required this.tone,
    required this.title,
    this.value,
  });

  final IconData icon;
  final Color tone;
  final String title;
  final String? value;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        _EditorIconBadge(
          key: ValueKey('account-editor-subheading-icon-$title'),
          icon: icon,
          tone: tone,
        ),
        const SizedBox(width: 9),
        Expanded(
          child: Text(
            title,
            style: Theme.of(context).textTheme.labelLarge?.copyWith(
              fontWeight: FontWeight.w800,
              letterSpacing: 0,
            ),
          ),
        ),
        if (value != null)
          Text(
            value!,
            style: Theme.of(context).textTheme.labelMedium?.copyWith(
              color: _AccountTone.muted,
              fontWeight: FontWeight.w700,
              fontFeatures: const [FontFeature.tabularFigures()],
              letterSpacing: 0,
            ),
          ),
      ],
    );
  }
}

class _ResponsiveEditorFields extends StatelessWidget {
  const _ResponsiveEditorFields({
    required this.children,
    this.breakpoint = 520,
    this.flexes,
  }) : assert(flexes == null || flexes.length == children.length);

  final List<Widget> children;
  final double breakpoint;
  final List<int>? flexes;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < breakpoint) {
          return Column(
            children: [
              for (var index = 0; index < children.length; index++) ...[
                children[index],
                if (index != children.length - 1) const SizedBox(height: 12),
              ],
            ],
          );
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (var index = 0; index < children.length; index++) ...[
              Expanded(flex: flexes?[index] ?? 1, child: children[index]),
              if (index != children.length - 1) const SizedBox(width: 12),
            ],
          ],
        );
      },
    );
  }
}

class _ConstrainedEditorField extends StatelessWidget {
  const _ConstrainedEditorField({required this.maxWidth, required this.child});

  final double maxWidth;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) => Align(
        alignment: Alignment.centerLeft,
        child: SizedBox(
          width: constraints.maxWidth < maxWidth
              ? constraints.maxWidth
              : maxWidth,
          child: child,
        ),
      ),
    );
  }
}

class _AccountRoleAccessGuide extends StatelessWidget {
  const _AccountRoleAccessGuide({required this.selectedCode});

  final String? selectedCode;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return LayoutBuilder(
      builder: (context, constraints) {
        final isWide = constraints.maxWidth >= 560;
        return Column(
          key: const ValueKey('account-editor-role-access-guide'),
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (isWide)
              const _AccountRoleGuideHeader()
            else
              Text(
                '角色权限范围',
                style: Theme.of(context).textTheme.labelLarge?.copyWith(
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0,
                ),
              ),
            const SizedBox(height: 8),
            Divider(height: 1, color: colorScheme.outlineVariant),
            for (final role in _accountRoleDefinitions) ...[
              _AccountRoleGuideRow(
                role: role,
                isWide: isWide,
                selected: role.code == selectedCode,
              ),
              Divider(height: 1, color: colorScheme.outlineVariant),
            ],
            const SizedBox(height: 10),
            Text(
              '所有普通账号均受有效期和行政村范围限制；账号管理、系统设置、审计、备份、恢复、迁移和同步仅限管理员。',
              key: const ValueKey('account-editor-role-admin-boundary'),
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: _AccountTone.muted,
                height: 1.5,
                letterSpacing: 0,
              ),
            ),
          ],
        );
      },
    );
  }
}

class _AccountRoleGuideHeader extends StatelessWidget {
  const _AccountRoleGuideHeader();

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.labelLarge?.copyWith(
      fontWeight: FontWeight.w800,
      letterSpacing: 0,
    );
    return Row(
      children: [
        SizedBox(width: 210, child: Text('角色', style: style)),
        Expanded(child: Text('权限范围', style: style)),
      ],
    );
  }
}

class _AccountRoleGuideRow extends StatelessWidget {
  const _AccountRoleGuideRow({
    required this.role,
    required this.isWide,
    required this.selected,
  });

  final _AccountRoleDefinition role;
  final bool isWide;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final content = isWide
        ? Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(width: 210, child: _AccountRoleIdentity(role: role)),
              Expanded(child: _AccountRolePermissionText(role: role)),
            ],
          )
        : Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _AccountRoleIdentity(role: role),
              const SizedBox(height: 8),
              _AccountRolePermissionText(role: role),
            ],
          );
    return ColoredBox(
      key: ValueKey('account-editor-role-guide-${role.code}'),
      color: selected
          ? Theme.of(context).colorScheme.primary.withValues(alpha: 0.06)
          : Colors.transparent,
      child: Padding(
        padding: EdgeInsets.symmetric(
          horizontal: selected ? 10 : 0,
          vertical: 12,
        ),
        child: content,
      ),
    );
  }
}

class _AccountRoleIdentity extends StatelessWidget {
  const _AccountRoleIdentity({required this.role});

  final _AccountRoleDefinition role;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          role.name,
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
            fontWeight: FontWeight.w800,
            letterSpacing: 0,
          ),
        ),
        const SizedBox(height: 5),
        DecoratedBox(
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(5),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
            child: Text(
              role.code,
              style: Theme.of(context).textTheme.labelMedium?.copyWith(
                fontFamily: 'monospace',
                fontWeight: FontWeight.w700,
                letterSpacing: 0,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _AccountRolePermissionText extends StatelessWidget {
  const _AccountRolePermissionText({required this.role});

  final _AccountRoleDefinition role;

  @override
  Widget build(BuildContext context) {
    return Text(
      role.description,
      key: ValueKey('account-editor-role-permission-${role.code}'),
      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
        height: 1.55,
        fontWeight: FontWeight.w600,
        letterSpacing: 0,
      ),
    );
  }
}

class _AccountRoleDefinition {
  const _AccountRoleDefinition({
    required this.code,
    required this.name,
    required this.description,
    required this.permissions,
  });

  final String code;
  final String name;
  final String description;
  final List<String> permissions;
}

const _accountRoleDefinitions = [
  _AccountRoleDefinition(
    code: 'reader',
    name: '只读账号',
    description: '查看看板、人员、家庭、年度信息和基础查询；不能新增、修改、删除、执行批量操作或导出数据。',
    permissions: ['查看', '查询'],
  ),
  _AccountRoleDefinition(
    code: 'editor',
    name: '录入账号',
    description:
        '包含只读权限；可新增和修改授权范围内的人员、家庭、年度记录，并可上传附件；不能删除数据、执行批量操作、导出数据、迁移或恢复数据包。',
    permissions: ['查看', '新增', '修改', '附件'],
  ),
  _AccountRoleDefinition(
    code: 'reporter',
    name: '报表账号',
    description: '包含只读和查询权限；可生成、预览和导出授权范围内的报表；不能新增、修改或删除业务数据，也不能管理报表模板。',
    permissions: ['查看', '查询', '报表', '导出'],
  ),
];

class _VillageScopeGrid extends StatelessWidget {
  const _VillageScopeGrid({
    required this.villages,
    required this.selectedIds,
    required this.tone,
    required this.onAllSelected,
    required this.onChanged,
  });

  final List<AccountVillageOption> villages;
  final Set<String> selectedIds;
  final Color tone;
  final VoidCallback onAllSelected;
  final void Function(AccountVillageOption village, bool selected) onChanged;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = constraints.maxWidth >= 600
            ? 4
            : constraints.maxWidth >= 360
            ? 2
            : 1;
        const spacing = 8.0;
        final itemWidth =
            (constraints.maxWidth - spacing * (columns - 1)) / columns;
        return Wrap(
          spacing: spacing,
          runSpacing: spacing,
          children: [
            SizedBox(
              width: itemWidth,
              child: _VillageScopeOption(
                key: const ValueKey('account-editor-village-all'),
                label: '全部行政村',
                selected: selectedIds.isEmpty,
                tone: tone,
                onChanged: (selected) {
                  if (selected) onAllSelected();
                },
              ),
            ),
            for (final village in villages)
              SizedBox(
                width: itemWidth,
                child: _VillageScopeOption(
                  key: ValueKey('account-editor-village-${village.id}'),
                  label: village.name,
                  selected: selectedIds.contains(village.id),
                  tone: tone,
                  enabled: village.isActive,
                  onChanged: (selected) => onChanged(village, selected),
                ),
              ),
          ],
        );
      },
    );
  }
}

class _VillageScopeOption extends StatelessWidget {
  const _VillageScopeOption({
    super.key,
    required this.label,
    required this.selected,
    required this.tone,
    required this.onChanged,
    this.enabled = true,
  });

  final String label;
  final bool selected;
  final Color tone;
  final bool enabled;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Semantics(
      checked: selected,
      enabled: enabled,
      child: InkWell(
        onTap: enabled ? () => onChanged(!selected) : null,
        borderRadius: BorderRadius.circular(7),
        child: Ink(
          height: 40,
          decoration: BoxDecoration(
            color: selected
                ? tone.withValues(alpha: 0.09)
                : colorScheme.surfaceContainerLow,
            borderRadius: BorderRadius.circular(7),
          ),
          child: Row(
            children: [
              Checkbox(
                value: selected,
                fillColor: WidgetStateProperty.resolveWith((states) {
                  if (states.contains(WidgetState.selected)) return tone;
                  return null;
                }),
                onChanged: enabled
                    ? (value) => onChanged(value ?? false)
                    : null,
                visualDensity: VisualDensity.compact,
                materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: !enabled
                        ? _AccountTone.muted
                        : selected
                        ? tone
                        : null,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                    letterSpacing: 0,
                  ),
                ),
              ),
              const SizedBox(width: 10),
            ],
          ),
        ),
      ),
    );
  }
}

class _AccountEditorStatusControl extends StatelessWidget {
  const _AccountEditorStatusControl({
    required this.isActive,
    required this.onChanged,
  });

  final bool isActive;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final statusColor = isActive ? _AccountTone.primary : _AccountTone.danger;
    return _ConstrainedEditorField(
      maxWidth: 360,
      child: SizedBox(
        height: _editorControlHeight,
        child: InputDecorator(
          key: const ValueKey('account-editor-active'),
          decoration:
              _editorDecoration(
                context,
                label: '账号状态',
                fillColor: colorScheme.surfaceContainerLow,
              ).copyWith(
                suffixIconConstraints: const BoxConstraints.tightFor(
                  width: _editorControlHeight,
                  height: _editorControlHeight,
                ),
                suffixIcon: Center(
                  child: SizedBox(
                    key: const ValueKey('account-editor-active-switch'),
                    width: 38,
                    child: FittedBox(
                      fit: BoxFit.contain,
                      child: Switch(
                        value: isActive,
                        onChanged: onChanged,
                        activeThumbColor: Colors.white,
                        activeTrackColor: statusColor,
                        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                    ),
                  ),
                ),
              ),
          child: Text(
            isActive ? '已启用' : '已停用',
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              color: statusColor,
              fontWeight: FontWeight.w800,
              letterSpacing: 0,
            ),
          ),
        ),
      ),
    );
  }
}

class _AccountEditorStatusField extends StatelessWidget {
  const _AccountEditorStatusField({
    required this.isActive,
    required this.onChanged,
  });

  final bool isActive;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return KeyedSubtree(
      key: const ValueKey('account-editor-status-field'),
      child: _AccountEditorStatusControl(
        isActive: isActive,
        onChanged: onChanged,
      ),
    );
  }
}

class _AccountEditorError extends StatelessWidget {
  const _AccountEditorError({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    final error = Theme.of(context).colorScheme.error;
    return Semantics(
      liveRegion: true,
      label: message,
      child: Container(
        key: const ValueKey('account-editor-error'),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: error.withValues(alpha: 0.06),
          borderRadius: BorderRadius.circular(7),
        ),
        child: Row(
          children: [
            Icon(Icons.error_outline_rounded, size: 18, color: error),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                message,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: error,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 0,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _AccountEditorFooter extends StatelessWidget {
  const _AccountEditorFooter({
    required this.submitLabel,
    required this.onCancel,
    required this.onSubmit,
  });

  final String submitLabel;
  final VoidCallback onCancel;
  final VoidCallback onSubmit;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final buttonShape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(8),
    );
    return ColoredBox(
      key: const ValueKey('account-editor-footer'),
      color: colorScheme.surfaceContainerLow,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            SizedBox(
              height: 40,
              child: OutlinedButton.icon(
                key: const ValueKey('account-editor-cancel'),
                onPressed: onCancel,
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(88, 40),
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  visualDensity: VisualDensity.compact,
                  foregroundColor: colorScheme.onSurfaceVariant,
                  backgroundColor: colorScheme.surfaceContainerLowest,
                  side: BorderSide(color: colorScheme.outlineVariant),
                  shape: buttonShape,
                ),
                icon: const Icon(Icons.close_rounded, size: 17),
                label: const Text('取消'),
              ),
            ),
            const SizedBox(width: 10),
            SizedBox(
              height: 40,
              child: FilledButton.icon(
                key: const ValueKey('account-editor-submit'),
                onPressed: onSubmit,
                style: FilledButton.styleFrom(
                  minimumSize: const Size(112, 40),
                  padding: const EdgeInsets.symmetric(horizontal: 18),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  visualDensity: VisualDensity.compact,
                  foregroundColor: Colors.white,
                  backgroundColor: _AccountTone.primary,
                  shape: buttonShape,
                ),
                icon: const Icon(Icons.save_outlined, size: 18),
                label: Text(submitLabel),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ValidityEditor extends StatelessWidget {
  const _ValidityEditor({
    required this.validFrom,
    required this.validTo,
    required this.fillColor,
    required this.onFromChanged,
    required this.onToChanged,
  });

  final DateTime? validFrom;
  final DateTime? validTo;
  final Color fillColor;
  final ValueChanged<DateTime?> onFromChanged;
  final ValueChanged<DateTime?> onToChanged;

  @override
  Widget build(BuildContext context) {
    return _ResponsiveEditorFields(
      breakpoint: 420,
      children: [
        _DateField(
          key: const ValueKey('account-editor-valid-from'),
          label: '生效日期',
          value: validFrom,
          fillColor: fillColor,
          onPick: () => _pick(context, validFrom, onFromChanged, false),
          onClear: validFrom == null ? null : () => onFromChanged(null),
        ),
        _DateField(
          key: const ValueKey('account-editor-valid-to'),
          label: '失效日期',
          value: validTo,
          fillColor: fillColor,
          onPick: () => _pick(context, validTo, onToChanged, true),
          onClear: validTo == null ? null : () => onToChanged(null),
        ),
      ],
    );
  }

  Future<void> _pick(
    BuildContext context,
    DateTime? current,
    ValueChanged<DateTime?> onChanged,
    bool endOfDay,
  ) async {
    final selected = await showDatePicker(
      context: context,
      initialDate: current ?? DateTime.now(),
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (selected == null) return;
    onChanged(
      endOfDay
          ? DateTime(selected.year, selected.month, selected.day, 23, 59, 59)
          : selected,
    );
  }
}

class _DateField extends StatelessWidget {
  const _DateField({
    super.key,
    required this.label,
    required this.value,
    required this.fillColor,
    required this.onPick,
    required this.onClear,
  });

  final String label;
  final DateTime? value;
  final Color fillColor;
  final VoidCallback onPick;
  final VoidCallback? onClear;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onPick,
      borderRadius: BorderRadius.circular(8),
      child: InputDecorator(
        decoration:
            _editorDecoration(
              context,
              label: label,
              fillColor: fillColor,
            ).copyWith(
              suffixIcon: value == null
                  ? const Icon(Icons.chevron_right_rounded, size: 18)
                  : IconButton(
                      onPressed: onClear,
                      tooltip: '清除日期',
                      icon: const Icon(Icons.close_rounded, size: 18),
                    ),
            ),
        child: Text(value == null ? '不限制' : _date(value)),
      ),
    );
  }
}

class _AccountLoadingPanel extends StatelessWidget {
  const _AccountLoadingPanel();

  @override
  Widget build(BuildContext context) {
    return const SizedBox(
      height: 180,
      child: Center(child: CircularProgressIndicator()),
    );
  }
}

class _AccountErrorPanel extends StatelessWidget {
  const _AccountErrorPanel({required this.error, required this.onRetry});

  final Object error;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      leading: Icon(
        Icons.error_outline_rounded,
        color: Theme.of(context).colorScheme.error,
      ),
      title: const Text('账号数据加载失败'),
      subtitle: Text('$error'),
      trailing: IconButton(
        onPressed: onRetry,
        tooltip: '重试',
        icon: const Icon(Icons.refresh_rounded),
      ),
    );
  }
}

class _AccessDeniedNotice extends StatelessWidget {
  const _AccessDeniedNotice();

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerLowest,
        border: Border.all(color: Theme.of(context).colorScheme.outlineVariant),
        borderRadius: BorderRadius.circular(8),
      ),
      child: const Padding(
        padding: EdgeInsets.all(20),
        child: Row(
          children: [
            Icon(Icons.lock_outline_rounded),
            SizedBox(width: 12),
            Expanded(child: Text('仅管理员可以查看和操作账号管理页面。')),
          ],
        ),
      ),
    );
  }
}

class _AccountTone {
  const _AccountTone._();

  static const muted = Color(0xFF68756D);
  static const primary = Color(0xFF264D3B);
  static const danger = Color(0xFFB23B3B);
}

List<AccountRoleOption> _rolesForAccount(
  AccountManagementSnapshot snapshot,
  ManagedAccount account,
) {
  final roleIds = account.roleIds.toSet();
  return snapshot.roles.where((role) => roleIds.contains(role.id)).toList();
}

const _editorControlHeight = 40.0;
const _accountTableRowHeight = 52.0;

String _validRange(DateTime? from, DateTime? to) {
  if (from == null && to == null) return '长期';
  return '${_date(from)} 至 ${_date(to)}';
}

String _dateTime(DateTime value) {
  final local = value.toLocal();
  return '${_date(local)} ${_two(local.hour)}:${_two(local.minute)}';
}

String _date(DateTime? value) {
  if (value == null) return '-';
  final local = value.toLocal();
  return '${local.year}-${_two(local.month)}-${_two(local.day)}';
}

String _two(int value) => value.toString().padLeft(2, '0');
