import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/session/package_session.dart';
import '../../application/data_backup/data_backup_models.dart';
import '../../application/data_backup/data_backup_service.dart';
import '../../application/data_health/data_health_models.dart';
import '../../application/data_health/data_health_service.dart';
import '../shared/page_layout/workbench_page_scaffold.dart';

class DataBackupPage extends ConsumerStatefulWidget {
  const DataBackupPage({super.key});

  @override
  ConsumerState<DataBackupPage> createState() => _DataBackupPageState();
}

class _DataBackupPageState extends ConsumerState<DataBackupPage> {
  final _nameController = TextEditingController();
  bool _isCreating = false;
  String? _resultText;
  String? _errorText;
  String? _verifyingPath;

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(packageSessionControllerProvider);
    final writeContext = ref.watch(currentWriteContextProvider);
    final health = ref.watch(dataHealthReportProvider);
    final backups = ref.watch(dataBackupListProvider);

    return WorkbenchPageScaffold(
      title: '数据备份',
      description: '在软件内创建可校验备份点，备份主数据库、数据包清单和附件，并写入导出日志与审计日志。',
      type: WorkbenchPageType.workflow,
      parentLabel: '数据管理',
      onBack: () => context.go('/app/data'),
      backTooltip: '返回数据管理',
      secondaryActions: [
        WorkbenchPageAction.icon(
          onPressed: () {
            ref.invalidate(dataHealthReportProvider);
            ref.invalidate(dataBackupListProvider);
          },
          icon: Icons.refresh_rounded,
          tooltip: '刷新备份状态',
        ),
        WorkbenchPageAction.secondary(
          onPressed: () => context.go('/app/data/health'),
          icon: Icons.health_and_safety_outlined,
          label: '数据体检',
        ),
      ],
      children: [
        if (writeContext == null || session.packagePath == null)
          const ListTile(
            leading: Icon(Icons.lock_outline_rounded),
            title: Text('请先打开并登录数据包'),
          )
        else
          LayoutBuilder(
            builder: (context, constraints) {
              final isWide = constraints.maxWidth >= 980;
              final createPanel = _BackupCreatePanel(
                controller: _nameController,
                health: health,
                isCreating: _isCreating,
                resultText: _resultText,
                errorText: _errorText,
                onCreate: () => _createBackup(session.packagePath!),
              );
              final listPanel = _BackupListPanel(
                backups: backups,
                verifyingPath: _verifyingPath,
                onVerify: _verifyBackup,
              );

              if (!isWide) {
                return Column(
                  children: [
                    createPanel,
                    const SizedBox(height: 16),
                    listPanel,
                  ],
                );
              }

              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(width: 420, child: createPanel),
                  const SizedBox(width: 16),
                  Expanded(child: listPanel),
                ],
              );
            },
          ),
      ],
    );
  }

  Future<void> _createBackup(String packagePath) async {
    final writeContext = ref.read(currentWriteContextProvider);
    if (writeContext == null) return;

    setState(() {
      _isCreating = true;
      _resultText = null;
      _errorText = null;
    });

    try {
      final packageDirectory = Directory(packagePath);
      final healthService = ref.read(dataHealthServiceProvider);
      final cachedHealth = healthService.loadLatest(
        writeContext,
        packageDirectory: packageDirectory,
      );
      final health =
          cachedHealth != null &&
              healthService.isCurrent(
                writeContext,
                cachedHealth,
                packageDirectory: packageDirectory,
              )
          ? cachedHealth
          : await ref
                .read(dataHealthWorkerProvider)
                .run(
                  packageDirectory: packageDirectory,
                  databaseKey: writeContext.hmacKey,
                  mode: cachedHealth == null
                      ? DataHealthMode.quick
                      : DataHealthMode.incremental,
                );
      if (!mounted) return;
      if (health.hasBlockingIssues) {
        setState(() {
          _errorText = '数据体检存在 ${health.errorCount} 个错误，请先处理后再备份。';
        });
        return;
      }
      if (health.warningCount > 0) {
        final confirmed = await _confirmBackupWithWarnings(health.warningCount);
        if (!confirmed || !mounted) return;
      }

      final result = await ref
          .read(dataBackupServiceProvider)
          .createBackup(
            writeContext,
            packageDirectory: packageDirectory,
            backupName: _nameController.text,
            healthReport: health,
          );
      if (!mounted) return;
      setState(() {
        _resultText =
            '已创建备份：${result.point.backupName}，校验结果：${result.verification.summary}。';
        _nameController.clear();
      });
      ref.invalidate(dataBackupListProvider);
      ref.invalidate(dataHealthReportProvider);
    } on Object catch (error) {
      if (!mounted) return;
      setState(() => _errorText = '$error');
    } finally {
      if (mounted) {
        setState(() => _isCreating = false);
      }
    }
  }

  Future<void> _verifyBackup(DataBackupPoint point) async {
    final writeContext = ref.read(currentWriteContextProvider);
    if (writeContext == null) return;

    setState(() {
      _verifyingPath = point.directoryPath;
      _resultText = null;
      _errorText = null;
    });

    try {
      final verification = await ref
          .read(dataBackupServiceProvider)
          .verifyBackup(
            Directory(point.directoryPath),
            databaseKey: writeContext.hmacKey,
          );
      if (!mounted) return;
      setState(() {
        if (verification.isValid) {
          _resultText = '${point.backupName} 校验通过：${verification.summary}。';
        } else {
          _errorText = '${point.backupName} 校验失败：${verification.summary}。';
        }
      });
    } on Object catch (error) {
      if (!mounted) return;
      setState(() => _errorText = '$error');
    } finally {
      if (mounted) {
        setState(() => _verifyingPath = null);
      }
    }
  }

  Future<bool> _confirmBackupWithWarnings(int warningCount) async {
    final result = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('存在体检警告'),
        content: Text('当前数据体检存在 $warningCount 个警告。警告不会阻止备份，但建议后续补齐业务数据。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('取消'),
          ),
          FilledButton.icon(
            onPressed: () => Navigator.of(context).pop(true),
            icon: const Icon(Icons.backup_rounded),
            label: const Text('继续备份'),
          ),
        ],
      ),
    );
    return result ?? false;
  }
}

class _BackupCreatePanel extends StatelessWidget {
  const _BackupCreatePanel({
    required this.controller,
    required this.health,
    required this.isCreating,
    required this.onCreate,
    this.resultText,
    this.errorText,
  });

  final TextEditingController controller;
  final AsyncValue<DataHealthReport> health;
  final bool isCreating;
  final VoidCallback onCreate;
  final String? resultText;
  final String? errorText;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerLowest,
        border: Border.all(color: Theme.of(context).colorScheme.outlineVariant),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  Icons.backup_rounded,
                  color: Theme.of(context).colorScheme.primary,
                  size: 20,
                ),
                const SizedBox(width: 8),
                Text('创建备份点', style: Theme.of(context).textTheme.titleMedium),
              ],
            ),
            const SizedBox(height: 14),
            TextField(
              controller: controller,
              enabled: !isCreating,
              decoration: const InputDecoration(
                labelText: '备份名称',
                hintText: '留空自动使用时间命名',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 14),
            health.when(
              data: (report) => _HealthGate(report: report),
              loading: () => const LinearProgressIndicator(),
              error: (error, stackTrace) => _InlineNotice(
                icon: Icons.error_outline_rounded,
                color: Theme.of(context).colorScheme.error,
                text: '体检状态读取失败：$error',
              ),
            ),
            if (resultText != null) ...[
              const SizedBox(height: 12),
              _InlineNotice(
                icon: Icons.check_circle_outline_rounded,
                color: const Color(0xFF1F7A3F),
                text: resultText!,
              ),
            ],
            if (errorText != null) ...[
              const SizedBox(height: 12),
              _InlineNotice(
                icon: Icons.error_outline_rounded,
                color: Theme.of(context).colorScheme.error,
                text: errorText!,
              ),
            ],
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: isCreating ? null : onCreate,
                icon: Icon(
                  isCreating
                      ? Icons.hourglass_top_rounded
                      : Icons.add_to_drive_rounded,
                ),
                label: Text(isCreating ? '正在备份' : '创建备份'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _HealthGate extends StatelessWidget {
  const _HealthGate({required this.report});

  final DataHealthReport report;

  @override
  Widget build(BuildContext context) {
    final hasErrors = report.errorCount > 0;
    final hasWarnings = report.warningCount > 0;
    final color = hasErrors
        ? Theme.of(context).colorScheme.error
        : hasWarnings
        ? const Color(0xFF9A5A00)
        : const Color(0xFF1F7A3F);
    final text = hasErrors
        ? '体检错误 ${report.errorCount} 个，备份已阻止'
        : hasWarnings
        ? '体检警告 ${report.warningCount} 个，可确认后备份'
        : '体检通过，可以备份';
    return _InlineNotice(
      icon: hasErrors
          ? Icons.error_outline_rounded
          : hasWarnings
          ? Icons.warning_amber_rounded
          : Icons.verified_rounded,
      color: color,
      text: text,
    );
  }
}

class _BackupListPanel extends StatelessWidget {
  const _BackupListPanel({
    required this.backups,
    required this.verifyingPath,
    required this.onVerify,
  });

  final AsyncValue<List<DataBackupPoint>> backups;
  final String? verifyingPath;
  final ValueChanged<DataBackupPoint> onVerify;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerLowest,
        border: Border.all(color: Theme.of(context).colorScheme.outlineVariant),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  Icons.inventory_2_outlined,
                  color: Theme.of(context).colorScheme.primary,
                  size: 20,
                ),
                const SizedBox(width: 8),
                Text('备份点', style: Theme.of(context).textTheme.titleMedium),
              ],
            ),
            const SizedBox(height: 12),
            backups.when(
              data: (items) {
                if (items.isEmpty) {
                  return const ListTile(
                    leading: Icon(Icons.inventory_2_outlined),
                    title: Text('暂无备份点'),
                    subtitle: Text('创建备份后会显示在这里。'),
                  );
                }
                return Column(
                  children: [
                    for (final item in items)
                      _BackupPointTile(
                        point: item,
                        isVerifying: verifyingPath == item.directoryPath,
                        onVerify: () => onVerify(item),
                      ),
                  ],
                );
              },
              loading: () => const LinearProgressIndicator(),
              error: (error, stackTrace) => ListTile(
                leading: Icon(
                  Icons.error_outline_rounded,
                  color: Theme.of(context).colorScheme.error,
                ),
                title: const Text('备份列表加载失败'),
                subtitle: Text('$error'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _BackupPointTile extends StatelessWidget {
  const _BackupPointTile({
    required this.point,
    required this.isVerifying,
    required this.onVerify,
  });

  final DataBackupPoint point;
  final bool isVerifying;
  final VoidCallback onVerify;

  @override
  Widget build(BuildContext context) {
    final statusColor = point.isVerified
        ? const Color(0xFF1F7A3F)
        : Theme.of(context).colorScheme.error;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: statusColor.withValues(alpha: point.isVerified ? 0.05 : 0.08),
          border: Border.all(color: statusColor.withValues(alpha: 0.22)),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                point.isVerified
                    ? Icons.check_circle_outline_rounded
                    : Icons.error_outline_rounded,
                color: statusColor,
                size: 20,
              ),
              const SizedBox(width: 10),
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
                            style: Theme.of(context).textTheme.titleSmall,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          point.isVerified ? '已校验' : '异常',
                          style: Theme.of(context).textTheme.labelSmall
                              ?.copyWith(
                                color: statusColor,
                                fontWeight: FontWeight.w700,
                              ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${_formatDateTime(point.createdAt.toLocal())} · '
                      '${_formatBytes(point.totalSizeBytes)} · '
                      '${point.fileCount} 个文件',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      point.directoryPath,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: const Color(0xFF58665C),
                      ),
                    ),
                    if (point.healthWarningCount > 0) ...[
                      const SizedBox(height: 4),
                      Text(
                        '创建时有 ${point.healthWarningCount} 个体检警告',
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: const Color(0xFF9A5A00),
                        ),
                      ),
                    ],
                    if (point.verificationMessage != null) ...[
                      const SizedBox(height: 4),
                      Text(
                        point.verificationMessage!,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 10),
              OutlinedButton.icon(
                onPressed: isVerifying ? null : onVerify,
                icon: Icon(
                  isVerifying
                      ? Icons.hourglass_top_rounded
                      : Icons.fact_check_outlined,
                  size: 16,
                ),
                label: Text(isVerifying ? '校验中' : '校验'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _InlineNotice extends StatelessWidget {
  const _InlineNotice({
    required this.icon,
    required this.color,
    required this.text,
  });

  final IconData icon;
  final Color color;
  final String text;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        border: Border.all(color: color.withValues(alpha: 0.24)),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Padding(
        padding: const EdgeInsets.all(10),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, color: color, size: 18),
            const SizedBox(width: 8),
            Expanded(child: Text(text)),
          ],
        ),
      ),
    );
  }
}

String _formatDateTime(DateTime value) {
  String twoDigits(int number) => number.toString().padLeft(2, '0');
  return '${value.year}-${twoDigits(value.month)}-${twoDigits(value.day)} '
      '${twoDigits(value.hour)}:${twoDigits(value.minute)}:${twoDigits(value.second)}';
}

String _formatBytes(int bytes) {
  if (bytes < 1024) return '$bytes B';
  final kb = bytes / 1024;
  if (kb < 1024) return '${kb.toStringAsFixed(1)} KB';
  final mb = kb / 1024;
  if (mb < 1024) return '${mb.toStringAsFixed(1)} MB';
  return '${(mb / 1024).toStringAsFixed(1)} GB';
}
