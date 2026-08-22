import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/session/package_session.dart';
import '../../application/people/people_service.dart';
import '../../application/settings/settings_models.dart';
import '../../application/settings/settings_service.dart';
import '../../application/tags/tag_service.dart';
import '../shared/app_notifications.dart';
import '../shared/page_layout/workbench_page_scaffold.dart';

class SettingsPage extends ConsumerWidget {
  const SettingsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final overview = ref.watch(settingsOverviewProvider);

    return WorkbenchPageScaffold(
      title: '系统设置',
      description: '维护数据包、行政区划、账号权限、安全追溯相关基础配置。',
      icon: Icons.settings_outlined,
      secondaryActions: [
        _SettingsRefreshAction(
          isBusy: overview.isLoading,
          isRefreshing: overview.isRefreshing,
          onRefresh: () => ref.invalidate(settingsOverviewProvider),
        ),
      ],
      children: [
        overview.when(
          data: (data) => _SettingsOverviewView(overview: data),
          loading: () => const _SettingsLoadingView(),
          error: (error, stackTrace) => _SettingsErrorView(error: error),
        ),
      ],
    );
  }
}

class _SettingsRefreshAction extends StatelessWidget {
  const _SettingsRefreshAction({
    required this.isBusy,
    required this.isRefreshing,
    required this.onRefresh,
  });

  final bool isBusy;
  final bool isRefreshing;
  final VoidCallback onRefresh;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return IconButton(
      key: const Key('settings-refresh-button'),
      onPressed: isBusy ? null : onRefresh,
      tooltip: isRefreshing
          ? '正在刷新系统设置'
          : isBusy
          ? '正在读取系统设置'
          : '刷新全部系统设置',
      icon: AnimatedSwitcher(
        duration: const Duration(milliseconds: 160),
        child: isBusy
            ? SizedBox(
                key: const ValueKey('settings-refresh-progress'),
                width: 17,
                height: 17,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: colorScheme.primary,
                ),
              )
            : const Icon(
                Icons.refresh_rounded,
                key: ValueKey('settings-refresh-icon'),
                size: 19,
              ),
      ),
      style: IconButton.styleFrom(
        minimumSize: const Size.square(40),
        maximumSize: const Size.square(40),
        foregroundColor: colorScheme.primary,
        disabledForegroundColor: _SettingsTone.muted,
        backgroundColor: colorScheme.surfaceContainerLow,
        disabledBackgroundColor: colorScheme.surfaceContainerLow,
        side: BorderSide(color: colorScheme.outlineVariant),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(7)),
      ),
    );
  }
}

class _SettingsOverviewView extends StatelessWidget {
  const _SettingsOverviewView({required this.overview});

  final SettingsOverview overview;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _PackageSection(info: overview.packageInfo),
        const SizedBox(height: 16),
        _RegionSection(overview: overview),
        const SizedBox(height: 16),
        const _TagLibrarySection(),
        const SizedBox(height: 16),
        _AccountSection(overview: overview),
        const SizedBox(height: 16),
        _TraceSection(overview: overview),
      ],
    );
  }
}

class _PackageSection extends StatelessWidget {
  const _PackageSection({required this.info});

  final PackageSettingsInfo info;

  @override
  Widget build(BuildContext context) {
    final hasPackageIdentity =
        info.packageName != '未打开数据包' && info.packageName != '未登记';
    return _SettingsSection(
      sectionKey: const ValueKey('package-section'),
      title: '数据包',
      subtitle: info.packageName,
      icon: Icons.inventory_2_outlined,
      accentColor: _SettingsTone.river,
      actions: [
        _SectionAction(
          icon: Icons.sync_alt_rounded,
          label: '同步',
          onPressed: () => context.go('/app/data/sync'),
        ),
        _SectionAction(
          icon: Icons.drive_file_move_rounded,
          label: '迁移',
          onPressed: () => context.go('/app/data/migrate'),
        ),
        _SectionAction(
          icon: Icons.backup_outlined,
          label: '备份',
          onPressed: () => context.go('/app/data/backup'),
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _SettingsLedger(
            keyPrefix: 'package',
            wideColumns: 3,
            mediumColumns: 2,
            compactColumns: 2,
            wideBreakpoint: 720,
            mediumBreakpoint: 480,
            items: [
              _SettingsLedgerItem(
                label: '数据族',
                value: _shortId(info.dataFamilyId),
                icon: Icons.fingerprint_rounded,
                color: _SettingsTone.river,
                semanticStatus: '数据包归属标识',
              ),
              _SettingsLedgerItem(
                label: '本机副本',
                value: _shortId(info.localReplicaId),
                icon: Icons.devices_other_outlined,
                color: _SettingsTone.ledger,
                semanticStatus: '当前设备副本标识',
              ),
              _SettingsLedgerItem(
                label: '加密密钥',
                value: _shortId(info.encryptionKeyId),
                icon: Icons.key_outlined,
                color: _SettingsTone.violet,
                semanticStatus: '数据库加密密钥标识',
              ),
              _SettingsLedgerItem(
                label: '创建时间',
                value: _dateTime(info.createdAt),
                icon: Icons.event_available_outlined,
                color: _SettingsTone.river,
                semanticStatus: '数据包创建时间',
              ),
              _SettingsLedgerItem(
                label: '最近打开',
                value: _dateTime(info.lastOpenedAt),
                icon: Icons.schedule_outlined,
                color: _SettingsTone.ledger,
                semanticStatus: '数据包最近打开时间',
              ),
              _SettingsLedgerItem(
                label: '可信时间',
                value: _dateTime(info.lastTrustedTime),
                icon: Icons.verified_user_outlined,
                color: _SettingsTone.moss,
                semanticStatus: '数据包最近可信时间',
              ),
            ],
          ),
          if (!hasPackageIdentity) ...[
            const SizedBox(height: 12),
            const _ActionNotice(
              icon: Icons.info_outline_rounded,
              text: '当前没有完整的数据包登记信息，请从数据包选择页重新打开或从备份恢复。',
              color: _SettingsTone.amber,
            ),
          ],
        ],
      ),
    );
  }
}

class _RegionSection extends ConsumerStatefulWidget {
  const _RegionSection({required this.overview});

  final SettingsOverview overview;

  @override
  ConsumerState<_RegionSection> createState() => _RegionSectionState();
}

class _RegionSectionState extends ConsumerState<_RegionSection> {
  String? _updatingVillageId;

  @override
  Widget build(BuildContext context) {
    final overview = widget.overview;
    return _SettingsSection(
      sectionKey: const ValueKey('region-section'),
      title: '行政区划',
      subtitle:
          '${overview.townInfo.name} · ${overview.villages.length} 个行政村 · '
          '启用 ${overview.activeVillageCount} 个 · '
          '停用 ${overview.inactiveVillageCount} 个',
      icon: Icons.account_balance_outlined,
      accentColor: _SettingsTone.ledger,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (overview.activeVillageCount == 0) ...[
            const _ActionNotice(
              icon: Icons.warning_amber_rounded,
              text: '当前没有启用的行政村，新增人员和家庭时将无法选择有效归属。',
              color: _SettingsTone.amber,
            ),
            const SizedBox(height: 12),
          ],
          _VillageMatrix(
            villages: overview.villages,
            activeVillageCount: overview.activeVillageCount,
            updatingVillageId: _updatingVillageId,
            onChanged: _setVillageActive,
          ),
        ],
      ),
    );
  }

  Future<void> _setVillageActive(
    VillageSettingsInfo village,
    bool isActive,
  ) async {
    if (_updatingVillageId != null) return;

    if (!isActive) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('停用行政村'),
          content: Text(
            '停用“${village.name}”后，已有人员和家庭数据会保留，'
            '但新增或编辑时不能再归属到该村。',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: const Text('确认停用'),
            ),
          ],
        ),
      );
      if (confirmed != true || !mounted) return;
    }

    final writeContext = ref.read(currentWriteContextProvider);
    if (writeContext == null) return;

    setState(() => _updatingVillageId = village.id);
    try {
      await ref
          .read(settingsServiceProvider)
          .setVillageActive(
            writeContext,
            villageId: village.id,
            isActive: isActive,
          );
      ref.invalidate(settingsOverviewProvider);
      ref.invalidate(villageOptionsProvider);
      if (!mounted) return;
      AppNotifications.success(isActive ? '行政村已启用。' : '行政村已停用。');
    } on Object catch (error) {
      if (!mounted) return;
      AppNotifications.error('$error');
    } finally {
      if (mounted) setState(() => _updatingVillageId = null);
    }
  }
}

class _TagLibrarySection extends ConsumerWidget {
  const _TagLibrarySection();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tags = ref.watch(activeTagsProvider);
    final items = tags.valueOrNull;
    final categoryCount = items?.map((item) => item.category).toSet().length;
    return _SettingsSection(
      title: '全局标签库',
      subtitle: items == null
          ? '正在读取标签定义'
          : '${items.length} 个启用标签 · $categoryCount 个分类',
      icon: Icons.label_outline_rounded,
      accentColor: _SettingsTone.moss,
      actions: [
        _SectionAction(
          icon: Icons.settings_outlined,
          label: '管理标签库',
          onPressed: () => context.go('/app/settings/tags'),
        ),
      ],
      child: tags.when(
        data: (items) => _SettingsLedger(
          keyPrefix: 'global-tags',
          wideColumns: 2,
          mediumColumns: 2,
          compactColumns: 2,
          wideBreakpoint: 0,
          mediumBreakpoint: 0,
          items: [
            _SettingsLedgerItem(
              label: '启用标签',
              value: '${items.length} 项',
              icon: Icons.label_outline_rounded,
              color: _SettingsTone.moss,
              semanticStatus: '全局可用标签定义',
            ),
            _SettingsLedgerItem(
              label: '标签分类',
              value: '${items.map((item) => item.category).toSet().length} 类',
              icon: Icons.category_outlined,
              color: _SettingsTone.river,
              semanticStatus: '全局标签分类',
            ),
          ],
        ),
        loading: () => const LinearProgressIndicator(minHeight: 2),
        error: (error, stackTrace) => _ActionNotice(
          icon: Icons.error_outline_rounded,
          text: '全局标签库读取失败：$error',
          color: _SettingsTone.amber,
        ),
      ),
    );
  }
}

class _AccountSection extends ConsumerWidget {
  const _AccountSection({required this.overview});

  final SettingsOverview overview;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final expiredTemporaryCount = _expiredTemporaryCount(overview.users);
    final canManageAccounts = ref.watch(
      packageSessionControllerProvider.select(
        (session) => session.userType == 'admin',
      ),
    );
    return _SettingsSection(
      title: '账号权限',
      subtitle:
          '管理员账号 ${overview.adminUserCount} · '
          '临时账号 ${overview.temporaryUserCount} · '
          '权限角色 ${overview.roleCount}',
      icon: Icons.manage_accounts_outlined,
      accentColor: _SettingsTone.violet,
      actions: [
        if (canManageAccounts)
          _SectionAction(
            icon: Icons.manage_accounts_outlined,
            label: '账号管理',
            onPressed: () => context.go('/app/settings/accounts'),
          ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (overview.adminUserCount == 0 || expiredTemporaryCount > 0) ...[
            if (overview.adminUserCount == 0)
              const _ActionNotice(
                icon: Icons.warning_amber_rounded,
                text: '当前没有管理员账号，后续权限维护和数据操作会失去责任主体。',
                color: _SettingsTone.amber,
              ),
            if (expiredTemporaryCount > 0) ...[
              if (overview.adminUserCount == 0) const SizedBox(height: 8),
              _ActionNotice(
                icon: Icons.event_busy_outlined,
                text: '$expiredTemporaryCount 个临时账号已过期但仍在列表中，请结合审计日志核对使用情况。',
                color: _SettingsTone.amber,
              ),
            ],
            const SizedBox(height: 10),
          ],
          _UserTable(users: overview.users),
        ],
      ),
    );
  }
}

class _TraceSection extends StatelessWidget {
  const _TraceSection({required this.overview});

  final SettingsOverview overview;

  @override
  Widget build(BuildContext context) {
    final hasIssue =
        !overview.schemaMatches ||
        overview.auditLogCount == 0 ||
        overview.replicaCount == 0;
    final items = [
      _SettingsLedgerItem(
        label: '数据库版本',
        value: '${overview.schemaVersion} / ${overview.expectedSchemaVersion}',
        icon: Icons.storage_rounded,
        color: overview.schemaMatches
            ? _SettingsTone.moss
            : _SettingsTone.amber,
        semanticStatus: overview.schemaMatches ? '结构一致' : '需要体检',
      ),
      _SettingsLedgerItem(
        label: '有效副本',
        value: '${overview.replicaCount} 个',
        icon: Icons.hub_outlined,
        color: overview.replicaCount == 0
            ? _SettingsTone.amber
            : _SettingsTone.river,
        semanticStatus: overview.replicaCount == 0 ? '缺少副本' : '状态正常',
      ),
      _SettingsLedgerItem(
        label: '审计日志',
        value: '${overview.auditLogCount} 条',
        icon: Icons.receipt_long_outlined,
        color: overview.auditLogCount == 0
            ? _SettingsTone.amber
            : _SettingsTone.violet,
        semanticStatus: overview.auditLogCount == 0 ? '暂无记录' : '已留存记录',
      ),
      _SettingsLedgerItem(
        label: '变更追溯',
        value: '${overview.changeCount} 条',
        icon: Icons.account_tree_outlined,
        color: _SettingsTone.ledger,
        semanticStatus: overview.changeCount == 0 ? '暂无变更' : '已留存变更',
      ),
    ];
    final warnings = [
      if (!overview.schemaMatches)
        const _TraceWarningItem(
          icon: Icons.warning_amber_rounded,
          text: '数据库版本与软件期望版本不一致，应先执行数据体检，确认是否需要迁移或恢复。',
        ),
      if (overview.auditLogCount == 0)
        const _TraceWarningItem(
          icon: Icons.history_toggle_off_outlined,
          text: '当前没有审计日志，无法满足关键操作追溯要求。',
        ),
      if (overview.replicaCount == 0)
        const _TraceWarningItem(
          icon: Icons.device_unknown_outlined,
          text: '当前没有有效副本记录，U 盘同步和冲突判断会缺少来源链路。',
        ),
    ];
    final ruleColor = Theme.of(context).colorScheme.outlineVariant;
    final color = hasIssue ? _SettingsTone.amber : _SettingsTone.moss;

    return _SettingsSection(
      sectionKey: const ValueKey('trace-section'),
      title: '安全追溯',
      subtitle: hasIssue ? '存在待处理项' : '基础状态正常',
      icon: Icons.security_outlined,
      accentColor: color,
      actions: [
        _SectionAction(
          icon: Icons.health_and_safety_outlined,
          label: '数据体检',
          onPressed: () => context.go('/app/data/health'),
        ),
        _SectionAction(
          icon: Icons.receipt_long_outlined,
          label: '审计日志',
          onPressed: () => context.go('/app/audit'),
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _SettingsLedger(
            keyPrefix: 'trace',
            wideColumns: 4,
            mediumColumns: 2,
            compactColumns: 2,
            wideBreakpoint: 600,
            mediumBreakpoint: 0,
            items: items,
          ),
          if (warnings.isNotEmpty) ...[
            Divider(height: 20, color: ruleColor),
            for (var index = 0; index < warnings.length; index++) ...[
              _TraceInlineWarning(item: warnings[index]),
              if (index != warnings.length - 1) const SizedBox(height: 8),
            ],
          ],
        ],
      ),
    );
  }
}

class _SettingsLedger extends StatelessWidget {
  const _SettingsLedger({
    required this.keyPrefix,
    required this.items,
    required this.wideColumns,
    required this.mediumColumns,
    required this.compactColumns,
    required this.wideBreakpoint,
    required this.mediumBreakpoint,
  });

  final String keyPrefix;
  final List<_SettingsLedgerItem> items;
  final int wideColumns;
  final int mediumColumns;
  final int compactColumns;
  final double wideBreakpoint;
  final double mediumBreakpoint;

  @override
  Widget build(BuildContext context) {
    final ruleColor = Theme.of(context).colorScheme.outlineVariant;
    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = constraints.maxWidth >= wideBreakpoint
            ? wideColumns
            : constraints.maxWidth >= mediumBreakpoint
            ? mediumColumns
            : compactColumns;
        final rowCount = (items.length + columns - 1) ~/ columns;
        return Column(
          key: ValueKey('$keyPrefix-ledger-$columns-columns'),
          children: [
            for (var row = 0; row < rowCount; row++) ...[
              _SettingsLedgerRow(
                keyPrefix: keyPrefix,
                items: items.skip(row * columns).take(columns).toList(),
              ),
              if (row != rowCount - 1) Divider(height: 1, color: ruleColor),
            ],
          ],
        );
      },
    );
  }
}

class _SettingsLedgerRow extends StatelessWidget {
  const _SettingsLedgerRow({required this.keyPrefix, required this.items});

  final String keyPrefix;
  final List<_SettingsLedgerItem> items;

  @override
  Widget build(BuildContext context) {
    final ruleColor = Theme.of(context).colorScheme.outlineVariant;
    return SizedBox(
      height: 54,
      child: Row(
        children: [
          for (var index = 0; index < items.length; index++) ...[
            Expanded(
              child: _SettingsLedgerMetric(
                keyPrefix: keyPrefix,
                item: items[index],
              ),
            ),
            if (index != items.length - 1)
              VerticalDivider(
                width: 1,
                thickness: 1,
                indent: 5,
                endIndent: 5,
                color: ruleColor,
              ),
          ],
        ],
      ),
    );
  }
}

class _SettingsLedgerMetric extends StatelessWidget {
  const _SettingsLedgerMetric({required this.keyPrefix, required this.item});

  final String keyPrefix;
  final _SettingsLedgerItem item;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Semantics(
      label: '${item.label}：${item.value}，${item.semanticStatus}',
      child: SizedBox(
        key: ValueKey('$keyPrefix-metric-${item.label}'),
        height: 54,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                item.value,
                maxLines: 1,
                style: textTheme.titleMedium?.copyWith(
                  color: _SettingsTone.ink,
                  fontWeight: FontWeight.w900,
                  fontFeatures: const [FontFeature.tabularFigures()],
                  letterSpacing: 0,
                ),
              ),
              const SizedBox(height: 4),
              Row(
                children: [
                  Tooltip(
                    message: item.semanticStatus,
                    child: Icon(item.icon, size: 13, color: item.color),
                  ),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      item.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: textTheme.labelSmall?.copyWith(
                        color: _SettingsTone.muted,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TraceInlineWarning extends StatelessWidget {
  const _TraceInlineWarning({required this.item});

  final _TraceWarningItem item;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(item.icon, size: 17, color: _SettingsTone.amber),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            item.text,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: _SettingsTone.ink,
              height: 1.35,
              letterSpacing: 0,
            ),
          ),
        ),
      ],
    );
  }
}

class _SettingsSection extends StatelessWidget {
  const _SettingsSection({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.accentColor,
    required this.child,
    this.actions = const [],
    this.sectionKey,
  });

  final String title;
  final String subtitle;
  final IconData icon;
  final Color accentColor;
  final Widget child;
  final List<Widget> actions;
  final Key? sectionKey;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return DecoratedBox(
      key: sectionKey,
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerLowest,
        border: Border.all(color: colorScheme.outlineVariant),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            LayoutBuilder(
              builder: (context, constraints) {
                final heading = _SectionHeading(
                  title: title,
                  subtitle: subtitle,
                  icon: icon,
                  accentColor: accentColor,
                );
                final actionRail = _SectionActionRail(
                  actions: actions,
                  compact: constraints.maxWidth < 760,
                );
                if (constraints.maxWidth < 760 || actions.isEmpty) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      heading,
                      if (actions.isNotEmpty) ...[
                        const SizedBox(height: 12),
                        actionRail,
                      ],
                    ],
                  );
                }
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: heading),
                    const SizedBox(width: 14),
                    Align(
                      alignment: Alignment.topRight,
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 420),
                        child: actionRail,
                      ),
                    ),
                  ],
                );
              },
            ),
            Divider(height: 22, color: colorScheme.outlineVariant),
            child,
          ],
        ),
      ),
    );
  }
}

class _SectionActionRail extends StatelessWidget {
  const _SectionActionRail({required this.actions, required this.compact});

  final List<Widget> actions;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    if (actions.isEmpty) return const SizedBox.shrink();
    final bar = Wrap(
      spacing: 8,
      runSpacing: 8,
      alignment: compact ? WrapAlignment.start : WrapAlignment.end,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: actions,
    );
    if (!compact) return bar;

    return SizedBox(
      width: double.infinity,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surfaceContainerLow,
          border: Border.all(
            color: Theme.of(context).colorScheme.outlineVariant,
          ),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Padding(padding: const EdgeInsets.all(8), child: bar),
      ),
    );
  }
}

class _SectionHeading extends StatelessWidget {
  const _SectionHeading({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.accentColor,
  });

  final String title;
  final String subtitle;
  final IconData icon;
  final Color accentColor;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        DecoratedBox(
          decoration: BoxDecoration(
            color: accentColor.withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(7),
          ),
          child: SizedBox(
            width: 34,
            height: 34,
            child: Icon(icon, size: 19, color: accentColor),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  color: _SettingsTone.ink,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 0,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                subtitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: _SettingsTone.muted,
                  letterSpacing: 0,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _SectionAction extends StatelessWidget {
  const _SectionAction({
    required this.icon,
    required this.label,
    required this.onPressed,
  });

  final IconData icon;
  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return OutlinedButton.icon(
      onPressed: onPressed,
      icon: Icon(icon, size: 17),
      label: Text(label),
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(0, 34),
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 0),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        visualDensity: VisualDensity.compact,
      ),
    );
  }
}

class _ActionNotice extends StatelessWidget {
  const _ActionNotice({
    required this.icon,
    required this.text,
    required this.color,
  });

  final IconData icon;
  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        border: Border.all(color: color.withValues(alpha: 0.22)),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, size: 18, color: color),
            const SizedBox(width: 9),
            Expanded(
              child: Text(
                text,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: _SettingsTone.ink,
                  height: 1.35,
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

class _VillageMatrix extends StatelessWidget {
  const _VillageMatrix({
    required this.villages,
    required this.activeVillageCount,
    required this.updatingVillageId,
    required this.onChanged,
  });

  final List<VillageSettingsInfo> villages;
  final int activeVillageCount;
  final String? updatingVillageId;
  final void Function(VillageSettingsInfo village, bool value) onChanged;

  @override
  Widget build(BuildContext context) {
    if (villages.isEmpty) return const _EmptyBlock(text: '暂无行政村配置');
    final colorScheme = Theme.of(context).colorScheme;
    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = constraints.maxWidth >= 900 ? 3 : 2;
        final rowCount = (villages.length + columns - 1) ~/ columns;
        return SizedBox(
          key: const Key('village-matrix'),
          width: double.infinity,
          child: Column(
            key: ValueKey('village-matrix-$columns-columns'),
            children: [
              for (var row = 0; row < rowCount; row++) ...[
                SizedBox(
                  height: 54,
                  child: Row(
                    children: [
                      for (var column = 0; column < columns; column++) ...[
                        Expanded(
                          child: row * columns + column < villages.length
                              ? _villageCell(
                                  context,
                                  villages[row * columns + column],
                                )
                              : const SizedBox(height: 54),
                        ),
                        if (column != columns - 1)
                          VerticalDivider(
                            width: 1,
                            thickness: 1,
                            indent: 5,
                            endIndent: 5,
                            color: colorScheme.outlineVariant,
                          ),
                      ],
                    ],
                  ),
                ),
                if (row != rowCount - 1)
                  Divider(height: 1, color: colorScheme.outlineVariant),
              ],
            ],
          ),
        );
      },
    );
  }

  Widget _villageCell(BuildContext context, VillageSettingsInfo village) {
    final isActive = village.status == 'active';
    final isUpdating = village.id == updatingVillageId;
    final isLastActive = isActive && activeVillageCount <= 1;
    final canChange = updatingVillageId == null && !isLastActive;
    final tooltip = isLastActive
        ? '至少保留一个启用的行政村'
        : isActive
        ? '停用${village.name}'
        : '启用${village.name}';
    return SizedBox(
      key: ValueKey('village-cell-${village.id}'),
      height: 54,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14),
        child: Row(
          children: [
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    village.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: _SettingsTone.ink,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Align(
                    key: ValueKey('village-status-cell-${village.id}'),
                    alignment: Alignment.centerLeft,
                    child: _VillageStatusIndicator(status: village.status),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            SizedBox(
              key: ValueKey('village-toggle-slot-${village.id}'),
              width: 40,
              height: 24,
              child: isUpdating
                  ? const Center(
                      child: SizedBox.square(
                        dimension: 14,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                    )
                  : Tooltip(
                      message: tooltip,
                      child: FittedBox(
                        fit: BoxFit.contain,
                        child: Switch(
                          key: ValueKey('village-active-switch-${village.id}'),
                          value: isActive,
                          onChanged: canChange
                              ? (value) => onChanged(village, value)
                              : null,
                          thumbColor: WidgetStateProperty.resolveWith((states) {
                            final color = isActive
                                ? _SettingsTone.ledger
                                : _SettingsTone.muted;
                            return states.contains(WidgetState.disabled)
                                ? color.withValues(alpha: 0.72)
                                : color;
                          }),
                          trackColor: WidgetStatePropertyAll(
                            (isActive
                                    ? _SettingsTone.ledger
                                    : _SettingsTone.muted)
                                .withValues(alpha: isActive ? 0.28 : 0.14),
                          ),
                          trackOutlineColor: WidgetStatePropertyAll(
                            (isActive
                                    ? _SettingsTone.ledger
                                    : _SettingsTone.muted)
                                .withValues(alpha: 0.4),
                          ),
                          materialTapTargetSize:
                              MaterialTapTargetSize.shrinkWrap,
                          padding: EdgeInsets.zero,
                        ),
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class _VillageStatusIndicator extends StatelessWidget {
  const _VillageStatusIndicator({required this.status});

  final String status;

  @override
  Widget build(BuildContext context) {
    final isActive = status == 'active';
    final label = _statusLabel(status);
    final color = isActive ? _SettingsTone.ledger : _SettingsTone.danger;
    return Semantics(
      label: '状态：$label',
      child: Row(
        key: ValueKey('village-status-$status'),
        mainAxisSize: MainAxisSize.min,
        children: [
          DecoratedBox(
            key: ValueKey('village-status-dot-$status'),
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
            child: const SizedBox.square(dimension: 9),
          ),
          const SizedBox(width: 7),
          Text(
            label,
            style: Theme.of(context).textTheme.labelMedium?.copyWith(
              color: color,
              fontWeight: FontWeight.w800,
              letterSpacing: 0,
            ),
          ),
        ],
      ),
    );
  }
}

class _UserTable extends StatelessWidget {
  const _UserTable({required this.users});

  final List<UserSettingsInfo> users;

  @override
  Widget build(BuildContext context) {
    if (users.isEmpty) return const _EmptyBlock(text: '暂无账号配置');
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < 760) {
          return _CompactUserLedger(users: users);
        }
        return _DesktopUserLedger(users: users);
      },
    );
  }
}

class _DesktopUserLedger extends StatelessWidget {
  const _DesktopUserLedger({required this.users});

  final List<UserSettingsInfo> users;

  @override
  Widget build(BuildContext context) {
    final rule = BorderSide(
      color: Theme.of(context).colorScheme.outlineVariant,
    );
    return _TableShell(
      minWidth: 900,
      child: Table(
        key: const ValueKey('user-ledger-table'),
        columnWidths: const {
          0: FlexColumnWidth(),
          1: FlexColumnWidth(0.9),
          2: FlexColumnWidth(0.75),
          3: FlexColumnWidth(1.35),
          4: FlexColumnWidth(1.7),
        },
        border: TableBorder(
          top: rule,
          right: rule,
          bottom: rule,
          left: rule,
          horizontalInside: rule,
          verticalInside: rule,
          borderRadius: BorderRadius.circular(6),
        ),
        defaultVerticalAlignment: TableCellVerticalAlignment.middle,
        children: [
          TableRow(
            key: const ValueKey('user-ledger-heading'),
            children: const [
              _UserLedgerHeading('账号'),
              _UserLedgerHeading('角色'),
              _UserLedgerHeading('状态'),
              _UserLedgerHeading('有效期'),
              _UserLedgerHeading('权限'),
            ],
          ),
          for (final user in users)
            TableRow(
              key: ValueKey('user-ledger-row-${user.id}'),
              children: [
                _UserLedgerCell(
                  primary: user.username,
                  strong: true,
                  tabular: true,
                ),
                _UserLedgerCell(primary: _roleLabel(user)),
                _UserLedgerStatusCell(status: user.status),
                _UserLedgerCell(
                  primary: _validRange(user.validFrom, user.validTo),
                  tabular: true,
                ),
                _UserLedgerCell(primary: _permissionLabel(user), maxLines: 2),
              ],
            ),
        ],
      ),
    );
  }
}

class _CompactUserLedger extends StatelessWidget {
  const _CompactUserLedger({required this.users});

  final List<UserSettingsInfo> users;

  @override
  Widget build(BuildContext context) {
    final ruleColor = Theme.of(context).colorScheme.outlineVariant;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: _SettingsTone.tableBody,
        border: Border.all(color: ruleColor),
        borderRadius: BorderRadius.circular(8),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: Column(
          children: [
            for (var index = 0; index < users.length; index++) ...[
              _CompactUserRecord(user: users[index]),
              if (index != users.length - 1)
                Divider(height: 1, color: ruleColor),
            ],
          ],
        ),
      ),
    );
  }
}

class _CompactUserRecord extends StatelessWidget {
  const _CompactUserRecord({required this.user});

  final UserSettingsInfo user;

  @override
  Widget build(BuildContext context) {
    return Padding(
      key: ValueKey('compact-user-record-${user.id}'),
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: _CompactUserField(
                  label: '账号',
                  value: user.username,
                  tabular: true,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(child: _CompactUserStatusField(status: user.status)),
            ],
          ),
          const SizedBox(height: 13),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: _CompactUserField(label: '角色', value: _roleLabel(user)),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _CompactUserField(
                  label: '权限',
                  value: _permissionLabel(user),
                ),
              ),
            ],
          ),
          const SizedBox(height: 11),
          _CompactUserField(
            label: '有效期',
            value: _validRange(user.validFrom, user.validTo),
            tabular: true,
          ),
        ],
      ),
    );
  }
}

class _CompactUserField extends StatelessWidget {
  const _CompactUserField({
    required this.label,
    required this.value,
    this.tabular = false,
  });

  final String label;
  final String value;
  final bool tabular;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: textTheme.labelSmall?.copyWith(
            color: _SettingsTone.muted,
            fontWeight: FontWeight.w700,
            letterSpacing: 0,
          ),
        ),
        const SizedBox(height: 3),
        Text(
          value,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: textTheme.bodySmall?.copyWith(
            color: _SettingsTone.ink,
            fontWeight: FontWeight.w600,
            fontFeatures: tabular ? const [FontFeature.tabularFigures()] : null,
            letterSpacing: 0,
          ),
        ),
      ],
    );
  }
}

class _CompactUserStatusField extends StatelessWidget {
  const _CompactUserStatusField({required this.status});

  final String status;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _CompactUserFieldLabel('状态'),
        const SizedBox(height: 3),
        _UserStatusIndicator(status: status),
      ],
    );
  }
}

class _CompactUserFieldLabel extends StatelessWidget {
  const _CompactUserFieldLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: Theme.of(context).textTheme.labelSmall?.copyWith(
        color: _SettingsTone.muted,
        fontWeight: FontWeight.w700,
        letterSpacing: 0,
      ),
    );
  }
}

class _UserLedgerHeading extends StatelessWidget {
  const _UserLedgerHeading(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      key: ValueKey('user-ledger-heading-$text'),
      height: 40,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14),
        child: Align(
          alignment: Alignment.centerLeft,
          child: Text(
            text,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.labelMedium?.copyWith(
              color: _SettingsTone.ink,
              fontWeight: FontWeight.w800,
              letterSpacing: 0,
            ),
          ),
        ),
      ),
    );
  }
}

class _UserLedgerCell extends StatelessWidget {
  const _UserLedgerCell({
    required this.primary,
    this.strong = false,
    this.tabular = false,
    this.maxLines = 1,
  });

  final String primary;
  final bool strong;
  final bool tabular;
  final int maxLines;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return SizedBox(
      height: 56,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              primary,
              maxLines: maxLines,
              overflow: TextOverflow.ellipsis,
              style: textTheme.bodyMedium?.copyWith(
                color: _SettingsTone.ink,
                fontWeight: strong ? FontWeight.w800 : FontWeight.w600,
                fontFeatures: tabular
                    ? const [FontFeature.tabularFigures()]
                    : null,
                letterSpacing: 0,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _UserLedgerStatusCell extends StatelessWidget {
  const _UserLedgerStatusCell({required this.status});

  final String status;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 56,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14),
        child: Align(
          alignment: Alignment.centerLeft,
          child: _UserStatusIndicator(status: status),
        ),
      ),
    );
  }
}

class _UserStatusIndicator extends StatelessWidget {
  const _UserStatusIndicator({required this.status});

  final String status;

  @override
  Widget build(BuildContext context) {
    final label = _statusLabel(status);
    final color = status == 'active'
        ? _SettingsTone.ledger
        : status == 'expired'
        ? _SettingsTone.amber
        : _SettingsTone.danger;
    final icon = status == 'active'
        ? Icons.check_circle_outline_rounded
        : status == 'expired'
        ? Icons.schedule_outlined
        : Icons.block_outlined;
    return Semantics(
      label: '账号状态：$label',
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            icon,
            key: ValueKey('user-status-icon-$status'),
            size: 16,
            color: color,
          ),
          const SizedBox(width: 7),
          Text(
            label,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              color: _SettingsTone.ink,
              fontWeight: FontWeight.w600,
              letterSpacing: 0,
            ),
          ),
        ],
      ),
    );
  }
}

class _TableShell extends StatelessWidget {
  const _TableShell({required this.child, required this.minWidth});

  final Widget child;
  final double minWidth;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: _SettingsTone.tableBody,
        borderRadius: BorderRadius.circular(6),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(6),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final width = constraints.maxWidth > minWidth
                ? constraints.maxWidth
                : minWidth;
            return SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: SizedBox(width: width, child: child),
            );
          },
        ),
      ),
    );
  }
}

class _EmptyBlock extends StatelessWidget {
  const _EmptyBlock({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerLow,
        border: Border.all(color: colorScheme.outlineVariant),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Row(
          children: [
            const Icon(Icons.inbox_outlined, color: _SettingsTone.muted),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                text,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: _SettingsTone.muted,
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

class _SettingsLoadingView extends StatelessWidget {
  const _SettingsLoadingView();

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerLowest,
        border: Border.all(color: Theme.of(context).colorScheme.outlineVariant),
        borderRadius: BorderRadius.circular(8),
      ),
      child: const Padding(
        padding: EdgeInsets.all(24),
        child: Center(child: CircularProgressIndicator()),
      ),
    );
  }
}

class _SettingsErrorView extends StatelessWidget {
  const _SettingsErrorView({required this.error});

  final Object error;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerLowest,
        border: Border.all(color: Theme.of(context).colorScheme.outlineVariant),
        borderRadius: BorderRadius.circular(8),
      ),
      child: ListTile(
        leading: Icon(
          Icons.error_outline_rounded,
          color: Theme.of(context).colorScheme.error,
        ),
        title: const Text('系统设置加载失败'),
        subtitle: Text('$error'),
      ),
    );
  }
}

class _SettingsTone {
  const _SettingsTone._();

  static const ink = Color(0xFF1D2520);
  static const muted = Color(0xFF68756D);
  static const ledger = Color(0xFF2E6E55);
  static const river = Color(0xFF2F6F9F);
  static const moss = Color(0xFF5C6E3A);
  static const amber = Color(0xFF7A5B21);
  static const danger = Color(0xFFB23B3B);
  static const violet = Color(0xFF6D5D92);
  static const tableBody = Color(0xFFFFFFFF);
}

class _SettingsLedgerItem {
  const _SettingsLedgerItem({
    required this.label,
    required this.value,
    required this.icon,
    required this.color,
    required this.semanticStatus,
  });

  final String label;
  final String value;
  final IconData icon;
  final Color color;
  final String semanticStatus;
}

class _TraceWarningItem {
  const _TraceWarningItem({required this.icon, required this.text});

  final IconData icon;
  final String text;
}

int _expiredTemporaryCount(List<UserSettingsInfo> users) {
  final now = DateTime.now();
  return users.where((user) {
    if (user.accountType != 'temporary' || user.status != 'active') {
      return false;
    }
    final validTo = user.validTo;
    return validTo != null && validTo.isBefore(now);
  }).length;
}

String _statusLabel(String value) {
  return switch (value) {
    'active' => '启用',
    'inactive' => '停用',
    'disabled' => '停用',
    'expired' => '已过期',
    'deleted' => '已删除',
    _ => value.isEmpty ? '-' : value,
  };
}

String _roleLabel(UserSettingsInfo user) {
  return user.roleNames.isEmpty ? '未分配' : user.roleNames.join('、');
}

String _permissionLabel(UserSettingsInfo user) {
  if (user.accountType == 'admin') return '全部权限';

  final permissions = <String>[];
  for (final role in user.roleNames) {
    final rolePermissions = switch (role) {
      '只读' || '只读账号' => const ['查看', '查询'],
      '录入' || '录入账号' => const ['查看', '新增', '修改', '附件'],
      '报表' || '报表账号' => const ['查看', '查询', '报表', '导出'],
      _ => const <String>[],
    };
    for (final permission in rolePermissions) {
      if (!permissions.contains(permission)) permissions.add(permission);
    }
  }
  if (permissions.isNotEmpty) return permissions.join('、');
  return user.roleNames.isEmpty ? '无权限' : '权限待确认';
}

String _shortId(String value) {
  if (value.isEmpty) return '-';
  if (value.length <= 12) return value;
  return '${value.substring(0, 8)}...${value.substring(value.length - 4)}';
}

String _dateTime(DateTime? value) {
  if (value == null) return '-';
  final local = value.toLocal();
  String two(int number) => number.toString().padLeft(2, '0');
  return '${local.year}-${two(local.month)}-${two(local.day)} '
      '${two(local.hour)}:${two(local.minute)}';
}

String _date(DateTime? value) {
  if (value == null) return '-';
  final local = value.toLocal();
  String two(int number) => number.toString().padLeft(2, '0');
  return '${local.year}-${two(local.month)}-${two(local.day)}';
}

String _validRange(DateTime? from, DateTime? to) {
  if (from == null && to == null) return '长期';
  return '${_date(from)} 至 ${_date(to)}';
}
