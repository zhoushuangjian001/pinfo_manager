import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/session/package_session.dart';
import '../../application/data_backup/data_backup_models.dart';
import '../../application/data_backup/data_backup_service.dart';
import '../shared/page_layout/workbench_page_scaffold.dart';

class DataRestorePage extends ConsumerStatefulWidget {
  const DataRestorePage({super.key});

  @override
  ConsumerState<DataRestorePage> createState() => _DataRestorePageState();
}

class _DataRestorePageState extends ConsumerState<DataRestorePage> {
  String? _selectedBackupId;
  String? _verifyingBackupId;
  bool _isRestoring = false;
  String? _notice;
  String? _error;
  final Map<String, DataBackupVerification> _verificationById = {};

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(packageSessionControllerProvider);
    final writeContext = ref.watch(currentWriteContextProvider);
    final backups = ref.watch(dataBackupListProvider);

    return WorkbenchPageScaffold(
      title: '数据恢复',
      description: '从已校验的备份点恢复数据库与附件，恢复前自动保留当前数据快照。',
      type: WorkbenchPageType.workflow,
      parentLabel: '数据管理',
      showBackButton: true,
      onBack: _isRestoring ? null : () => context.go('/app/data'),
      backTooltip: '返回数据管理',
      secondaryActions: [
        WorkbenchPageAction.icon(
          onPressed: _isRestoring
              ? null
              : () => ref.invalidate(dataBackupListProvider),
          icon: Icons.refresh_rounded,
          tooltip: '刷新恢复点',
        ),
        WorkbenchPageAction.secondary(
          onPressed: _isRestoring ? null : () => context.go('/app/data/backup'),
          icon: Icons.backup_outlined,
          label: '备份管理',
        ),
      ],
      children: [
        if (writeContext == null || session.packagePath == null)
          const _RestoreUnavailable()
        else
          backups.when(
            data: (points) => _buildContent(
              session: session,
              points: points,
              databaseKey: writeContext.hmacKey,
            ),
            loading: () => const _RestoreLoading(),
            error: (error, stackTrace) => _RestoreLoadError(
              message: '$error',
              onRetry: () => ref.invalidate(dataBackupListProvider),
            ),
          ),
      ],
    );
  }

  Widget _buildContent({
    required PackageSessionState session,
    required List<DataBackupPoint> points,
    required List<int> databaseKey,
  }) {
    if (points.isEmpty) {
      return _RestoreEmpty(
        onCreateBackup: () => context.go('/app/data/backup'),
      );
    }

    final selected = points
        .where((point) => point.backupId == _selectedBackupId)
        .firstOrNull;
    final effectiveSelected = selected ?? points.first;
    final verification = _verificationById[effectiveSelected.backupId];
    final compatible = _isCompatible(effectiveSelected, session);
    final canRestore =
        compatible &&
        !_isRestoring &&
        effectiveSelected.status != DataBackupStatus.invalid;

    final list = _RestorePointList(
      points: points,
      selectedId: effectiveSelected.backupId,
      session: session,
      verificationById: _verificationById,
      onSelected: (point) => setState(() {
        _selectedBackupId = point.backupId;
        _notice = null;
        _error = null;
      }),
    );
    final detail = _RestoreDetailPanel(
      point: effectiveSelected,
      compatible: compatible,
      verification: verification,
      isVerifying: _verifyingBackupId == effectiveSelected.backupId,
      isRestoring: _isRestoring,
      notice: _notice,
      error: _error,
      onVerify: () => _verify(effectiveSelected, databaseKey),
      onRestore: canRestore
          ? () => _restore(effectiveSelected, session, databaseKey)
          : null,
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        final isWide = constraints.maxWidth >= 900;
        if (!isWide) {
          return Column(
            key: const ValueKey('restore-layout-1-column'),
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [list, const SizedBox(height: 16), detail],
          );
        }
        return Row(
          key: const ValueKey('restore-layout-2-columns'),
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(width: 372, child: list),
            const SizedBox(width: 16),
            Expanded(child: detail),
          ],
        );
      },
    );
  }

  bool _isCompatible(DataBackupPoint point, PackageSessionState session) {
    return point.packageId == session.packageId &&
        point.dataFamilyId == session.dataFamilyId;
  }

  Future<void> _verify(DataBackupPoint point, List<int> databaseKey) async {
    setState(() {
      _verifyingBackupId = point.backupId;
      _notice = null;
      _error = null;
    });
    try {
      final verification = await ref
          .read(dataBackupServiceProvider)
          .verifyBackup(
            Directory(point.directoryPath),
            databaseKey: databaseKey,
          );
      if (!mounted) return;
      setState(() {
        _verificationById[point.backupId] = verification;
        if (verification.isValid) {
          _notice = '${point.backupName} 校验通过，可以执行恢复。';
        } else {
          _error = '${point.backupName} 校验失败：${verification.summary}。';
        }
      });
    } on Object catch (error) {
      if (mounted) setState(() => _error = '$error');
    } finally {
      if (mounted) setState(() => _verifyingBackupId = null);
    }
  }

  Future<void> _restore(
    DataBackupPoint point,
    PackageSessionState session,
    List<int> databaseKey,
  ) async {
    final confirmed = await _confirmRestore(
      point,
      session.packageName ?? '当前数据包',
    );
    if (!confirmed || !mounted) return;

    final writeContext = ref.read(currentWriteContextProvider);
    final packagePath = session.packagePath;
    final packageId = session.packageId;
    final dataFamilyId = session.dataFamilyId;
    if (writeContext == null ||
        packagePath == null ||
        packageId == null ||
        dataFamilyId == null) {
      setState(() => _error = '当前数据包会话已失效，请重新登录后再试。');
      return;
    }

    var databaseClosed = false;
    setState(() {
      _isRestoring = true;
      _notice = '正在创建恢复前快照…';
      _error = null;
    });

    try {
      final service = ref.read(dataBackupServiceProvider);
      await service.createBackup(
        writeContext,
        packageDirectory: Directory(packagePath),
        backupName: '恢复前自动快照',
      );
      if (!mounted) return;
      setState(() => _notice = '快照已创建，正在校验并提交恢复…');

      ref
          .read(packageSessionControllerProvider.notifier)
          .closeForMaintenance(MaintenanceMode.restore);
      databaseClosed = true;
      await service.restoreBackup(
        packageDirectory: Directory(packagePath),
        point: point,
        databaseKey: databaseKey,
        expectedPackageId: packageId,
        expectedDataFamilyId: dataFamilyId,
      );
      await ref
          .read(packageSessionControllerProvider.notifier)
          .selectPackageDirectory(packagePath);
      if (mounted) {
        context.go(
          Uri(
            path: '/login',
            queryParameters: const {'notice': '数据恢复已完成，请重新登录并核对数据。'},
          ).toString(),
        );
      }
    } on Object catch (error) {
      if (databaseClosed) {
        await ref
            .read(packageSessionControllerProvider.notifier)
            .selectPackageDirectory(packagePath);
        if (mounted) context.go('/login');
      } else if (mounted) {
        setState(() {
          _isRestoring = false;
          _notice = null;
          _error = '$error';
        });
      }
    }
  }

  Future<bool> _confirmRestore(
    DataBackupPoint point,
    String packageName,
  ) async {
    final result = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (context) =>
          _RestoreConfirmDialog(point: point, packageName: packageName),
    );
    return result ?? false;
  }
}

class _RestorePointList extends StatelessWidget {
  const _RestorePointList({
    required this.points,
    required this.selectedId,
    required this.session,
    required this.verificationById,
    required this.onSelected,
  });

  final List<DataBackupPoint> points;
  final String selectedId;
  final PackageSessionState session;
  final Map<String, DataBackupVerification> verificationById;
  final ValueChanged<DataBackupPoint> onSelected;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerLowest,
        border: Border.all(color: colorScheme.outlineVariant),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
            child: Row(
              children: [
                Icon(
                  Icons.history_rounded,
                  size: 20,
                  color: colorScheme.primary,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '可用恢复点',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                _CountBadge(count: points.length),
              ],
            ),
          ),
          Divider(height: 1, color: colorScheme.outlineVariant),
          ListView.separated(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: points.length,
            separatorBuilder: (context, index) => Divider(
              height: 1,
              indent: 16,
              endIndent: 16,
              color: colorScheme.outlineVariant,
            ),
            itemBuilder: (context, index) {
              final point = points[index];
              final compatible =
                  point.packageId == session.packageId &&
                  point.dataFamilyId == session.dataFamilyId;
              return _RestorePointTile(
                point: point,
                selected: point.backupId == selectedId,
                compatible: compatible,
                verification: verificationById[point.backupId],
                onTap: () => onSelected(point),
              );
            },
          ),
        ],
      ),
    );
  }
}

class _RestorePointTile extends StatelessWidget {
  const _RestorePointTile({
    required this.point,
    required this.selected,
    required this.compatible,
    required this.onTap,
    this.verification,
  });

  final DataBackupPoint point;
  final bool selected;
  final bool compatible;
  final DataBackupVerification? verification;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final status = _pointStatus(point, compatible, verification);
    return Material(
      color: selected
          ? colorScheme.primary.withValues(alpha: 0.065)
          : Colors.transparent,
      child: InkWell(
        key: ValueKey('restore-point-${point.backupId}'),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: status.color.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(7),
                ),
                child: Icon(status.icon, size: 19, color: status.color),
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            point.backupName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.titleSmall
                                ?.copyWith(fontWeight: FontWeight.w800),
                          ),
                        ),
                        const SizedBox(width: 8),
                        _StatusLabel(label: status.label, color: status.color),
                      ],
                    ),
                    const SizedBox(height: 5),
                    Text(
                      _formatDateTime(point.createdAt.toLocal()),
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                    const SizedBox(height: 3),
                    Text(
                      '${_formatBytes(point.totalSizeBytes)} · ${point.fileCount} 个文件',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 4),
              Icon(
                Icons.chevron_right_rounded,
                size: 19,
                color: selected ? colorScheme.primary : colorScheme.outline,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _RestoreDetailPanel extends StatelessWidget {
  const _RestoreDetailPanel({
    required this.point,
    required this.compatible,
    required this.verification,
    required this.isVerifying,
    required this.isRestoring,
    required this.onVerify,
    required this.onRestore,
    this.notice,
    this.error,
  });

  final DataBackupPoint point;
  final bool compatible;
  final DataBackupVerification? verification;
  final bool isVerifying;
  final bool isRestoring;
  final VoidCallback onVerify;
  final VoidCallback? onRestore;
  final String? notice;
  final String? error;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final status = _pointStatus(point, compatible, verification);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerLowest,
        border: Border.all(color: colorScheme.outlineVariant),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: status.color.withValues(alpha: 0.07),
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(7),
              ),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: status.color.withValues(alpha: 0.13),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Icon(status.icon, color: status.color, size: 23),
                ),
                const SizedBox(width: 13),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        point.backupName,
                        style: Theme.of(context).textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        compatible ? '备份来源匹配当前数据包' : '备份来源与当前数据包不匹配',
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: status.color,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
                _StatusLabel(label: status.label, color: status.color),
              ],
            ),
          ),
          Divider(height: 1, color: colorScheme.outlineVariant),
          Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _SectionLabel(icon: Icons.info_outline_rounded, text: '恢复点信息'),
                const SizedBox(height: 12),
                _InfoGrid(point: point),
                const SizedBox(height: 20),
                _SectionLabel(icon: Icons.layers_outlined, text: '恢复影响'),
                const SizedBox(height: 10),
                const _ImpactList(),
                if (notice != null) ...[
                  const SizedBox(height: 14),
                  _InlineMessage(
                    color: const Color(0xFF267447),
                    icon: Icons.check_circle_outline_rounded,
                    text: notice!,
                  ),
                ],
                if (error != null) ...[
                  const SizedBox(height: 14),
                  _InlineMessage(
                    color: colorScheme.error,
                    icon: Icons.error_outline_rounded,
                    text: error!,
                  ),
                ],
                const SizedBox(height: 18),
                Wrap(
                  alignment: WrapAlignment.end,
                  spacing: 10,
                  runSpacing: 10,
                  children: [
                    OutlinedButton.icon(
                      onPressed: isVerifying || isRestoring ? null : onVerify,
                      icon: Icon(
                        isVerifying
                            ? Icons.hourglass_top_rounded
                            : Icons.verified_outlined,
                      ),
                      label: Text(isVerifying ? '正在校验' : '重新校验'),
                    ),
                    FilledButton.icon(
                      onPressed: isRestoring ? null : onRestore,
                      icon: Icon(
                        isRestoring
                            ? Icons.hourglass_top_rounded
                            : Icons.restore_rounded,
                      ),
                      label: Text(isRestoring ? '正在恢复' : '恢复到此时间点'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _InfoGrid extends StatelessWidget {
  const _InfoGrid({required this.point});

  final DataBackupPoint point;

  @override
  Widget build(BuildContext context) {
    final items = [
      ('创建时间', _formatDateTime(point.createdAt.toLocal())),
      ('创建账号', point.createdBy.isEmpty ? '未知' : point.createdBy),
      ('数据包', point.packageName.isEmpty ? '未知' : point.packageName),
      (
        '数据规模',
        '${_formatBytes(point.totalSizeBytes)} / ${point.fileCount} 个文件',
      ),
      ('数据库', _formatBytes(point.databaseSizeBytes)),
      ('备份体检', '${point.healthErrorCount} 错误 / ${point.healthWarningCount} 警告'),
    ];
    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = constraints.maxWidth >= 560 ? 3 : 2;
        const spacing = 12.0;
        final width =
            (constraints.maxWidth - spacing * (columns - 1)) / columns;
        return Wrap(
          spacing: spacing,
          runSpacing: 12,
          children: [
            for (final item in items)
              SizedBox(
                width: width,
                child: _InfoItem(label: item.$1, value: item.$2),
              ),
          ],
        );
      },
    );
  }
}

class _InfoItem extends StatelessWidget {
  const _InfoItem({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: Theme.of(context).textTheme.bodySmall),
        const SizedBox(height: 3),
        Text(
          value,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: Theme.of(
            context,
          ).textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w700),
        ),
      ],
    );
  }
}

class _ImpactList extends StatelessWidget {
  const _ImpactList();

  @override
  Widget build(BuildContext context) {
    return const Column(
      children: [
        _ImpactRow(
          icon: Icons.storage_outlined,
          title: '业务数据库',
          detail: '人员、家庭、年度、账号及操作记录恢复至备份时状态',
        ),
        SizedBox(height: 8),
        _ImpactRow(
          icon: Icons.attach_file_rounded,
          title: '附件资料',
          detail: '附件目录按备份内容整体恢复',
        ),
        SizedBox(height: 8),
        _ImpactRow(
          icon: Icons.shield_outlined,
          title: '当前数据保护',
          detail: '执行前自动创建“恢复前自动快照”，可再次回退',
        ),
      ],
    );
  }
}

class _ImpactRow extends StatelessWidget {
  const _ImpactRow({
    required this.icon,
    required this.title,
    required this.detail,
  });

  final IconData icon;
  final String title;
  final String detail;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerLow,
        border: Border.all(color: colorScheme.outlineVariant),
        borderRadius: BorderRadius.circular(7),
      ),
      child: Row(
        children: [
          Icon(icon, size: 19, color: colorScheme.primary),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: Theme.of(
                    context,
                  ).textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 2),
                Text(detail, style: Theme.of(context).textTheme.bodySmall),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _RestoreConfirmDialog extends StatefulWidget {
  const _RestoreConfirmDialog({required this.point, required this.packageName});

  final DataBackupPoint point;
  final String packageName;

  @override
  State<_RestoreConfirmDialog> createState() => _RestoreConfirmDialogState();
}

class _RestoreConfirmDialogState extends State<_RestoreConfirmDialog> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final confirmed = _controller.text.trim() == '恢复';
    return AlertDialog(
      icon: Icon(Icons.warning_amber_rounded, color: colorScheme.error),
      title: const Text('确认恢复数据'),
      content: SizedBox(
        width: 470,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '“${widget.packageName}”将恢复到 ${_formatDateTime(widget.point.createdAt.toLocal())}。当前状态会先自动备份。',
              style: Theme.of(
                context,
              ).textTheme.bodyMedium?.copyWith(height: 1.5),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: _controller,
              autofocus: true,
              onChanged: (_) => setState(() {}),
              decoration: const InputDecoration(
                labelText: '输入“恢复”确认',
                border: OutlineInputBorder(),
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: const Text('取消'),
        ),
        FilledButton.icon(
          onPressed: confirmed ? () => Navigator.of(context).pop(true) : null,
          icon: const Icon(Icons.restore_rounded),
          label: const Text('确认恢复'),
        ),
      ],
    );
  }
}

class _RestoreUnavailable extends StatelessWidget {
  const _RestoreUnavailable();

  @override
  Widget build(BuildContext context) {
    return const _CenteredState(
      icon: Icons.lock_outline_rounded,
      title: '请先打开并登录数据包',
      detail: '恢复操作需要管理员会话和当前数据包密钥。',
    );
  }
}

class _RestoreEmpty extends StatelessWidget {
  const _RestoreEmpty({required this.onCreateBackup});

  final VoidCallback onCreateBackup;

  @override
  Widget build(BuildContext context) {
    return _CenteredState(
      icon: Icons.restore_page_outlined,
      title: '暂无可用恢复点',
      detail: '创建首个备份后，即可在这里校验并恢复。',
      action: FilledButton.icon(
        onPressed: onCreateBackup,
        icon: const Icon(Icons.backup_outlined),
        label: const Text('创建备份'),
      ),
    );
  }
}

class _RestoreLoading extends StatelessWidget {
  const _RestoreLoading();

  @override
  Widget build(BuildContext context) {
    return const _CenteredState(
      icon: Icons.history_rounded,
      title: '正在读取恢复点',
      detail: '正在检查本数据包内的软件备份。',
      loading: true,
    );
  }
}

class _RestoreLoadError extends StatelessWidget {
  const _RestoreLoadError({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return _CenteredState(
      icon: Icons.error_outline_rounded,
      title: '恢复点读取失败',
      detail: message,
      action: OutlinedButton.icon(
        onPressed: onRetry,
        icon: const Icon(Icons.refresh_rounded),
        label: const Text('重试'),
      ),
    );
  }
}

class _CenteredState extends StatelessWidget {
  const _CenteredState({
    required this.icon,
    required this.title,
    required this.detail,
    this.action,
    this.loading = false,
  });

  final IconData icon;
  final String title;
  final String detail;
  final Widget? action;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 54),
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerLowest,
        border: Border.all(color: colorScheme.outlineVariant),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        children: [
          Icon(icon, size: 34, color: colorScheme.primary),
          const SizedBox(height: 12),
          Text(title, style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 5),
          Text(
            detail,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodySmall,
          ),
          if (loading) ...[
            const SizedBox(height: 18),
            const SizedBox(width: 180, child: LinearProgressIndicator()),
          ],
          if (action != null) ...[const SizedBox(height: 18), action!],
        ],
      ),
    );
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, size: 18, color: Theme.of(context).colorScheme.primary),
        const SizedBox(width: 7),
        Text(
          text,
          style: Theme.of(
            context,
          ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w800),
        ),
      ],
    );
  }
}

class _InlineMessage extends StatelessWidget {
  const _InlineMessage({
    required this.color,
    required this.icon,
    required this.text,
  });

  final Color color;
  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(11),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.07),
        border: Border.all(color: color.withValues(alpha: 0.24)),
        borderRadius: BorderRadius.circular(7),
      ),
      child: Row(
        children: [
          Icon(icon, size: 18, color: color),
          const SizedBox(width: 8),
          Expanded(
            child: Text(text, style: Theme.of(context).textTheme.bodySmall),
          ),
        ],
      ),
    );
  }
}

class _CountBadge extends StatelessWidget {
  const _CountBadge({required this.count});

  final int count;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainer,
        borderRadius: BorderRadius.circular(7),
      ),
      child: Text('$count', style: Theme.of(context).textTheme.labelSmall),
    );
  }
}

class _StatusLabel extends StatelessWidget {
  const _StatusLabel({required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.09),
        border: Border.all(color: color.withValues(alpha: 0.22)),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        label,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
          color: color,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

_PointStatus _pointStatus(
  DataBackupPoint point,
  bool compatible,
  DataBackupVerification? verification,
) {
  if (!compatible) {
    return const _PointStatus('不匹配', Icons.link_off_rounded, Color(0xFFA94438));
  }
  if (verification != null && !verification.isValid) {
    return const _PointStatus(
      '校验失败',
      Icons.error_outline_rounded,
      Color(0xFFA94438),
    );
  }
  if (verification?.isValid == true || point.isVerified) {
    return const _PointStatus('已校验', Icons.verified_rounded, Color(0xFF267447));
  }
  if (point.status == DataBackupStatus.invalid) {
    return const _PointStatus(
      '不可用',
      Icons.error_outline_rounded,
      Color(0xFFA94438),
    );
  }
  return const _PointStatus('待校验', Icons.shield_outlined, Color(0xFFA2630A));
}

class _PointStatus {
  const _PointStatus(this.label, this.icon, this.color);

  final String label;
  final IconData icon;
  final Color color;
}

String _formatDateTime(DateTime value) {
  String two(int value) => value.toString().padLeft(2, '0');
  return '${value.year}-${two(value.month)}-${two(value.day)} ${two(value.hour)}:${two(value.minute)}';
}

String _formatBytes(int value) {
  if (value < 1024) return '$value B';
  if (value < 1024 * 1024) return '${(value / 1024).toStringAsFixed(1)} KB';
  if (value < 1024 * 1024 * 1024) {
    return '${(value / (1024 * 1024)).toStringAsFixed(1)} MB';
  }
  return '${(value / (1024 * 1024 * 1024)).toStringAsFixed(1)} GB';
}
