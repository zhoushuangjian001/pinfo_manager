import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/session/package_session.dart';
import '../../application/data_health/data_health_models.dart';
import '../../application/data_health/data_health_service.dart';
import '../shared/app_notifications.dart';
import '../shared/page_layout/workbench_page_scaffold.dart';

class DataHealthPage extends ConsumerStatefulWidget {
  const DataHealthPage({super.key});

  @override
  ConsumerState<DataHealthPage> createState() => _DataHealthPageState();
}

class _DataHealthPageState extends ConsumerState<DataHealthPage> {
  DataHealthMode? _runningMode;
  DataHealthProgress? _progress;

  @override
  Widget build(BuildContext context) {
    final report = ref.watch(dataHealthReportProvider);
    final issues = ref.watch(dataHealthIssuesProvider);
    final isRunning = _runningMode != null;

    return WorkbenchPageScaffold(
      title: '数据体检',
      description: '检查数据包文件、数据库结构、家庭关系、年度记录、标签扩展、追溯审计和同步状态。',
      type: WorkbenchPageType.workflow,
      parentLabel: '数据管理',
      onBack: () => context.go('/app/data'),
      backTooltip: '返回数据管理',
      primaryAction: WorkbenchPageAction.primary(
        onPressed: isRunning ? null : () => _runHealth(DataHealthMode.quick),
        icon: Icons.health_and_safety_outlined,
        label: '重新体检',
      ),
      secondaryActions: [
        WorkbenchPageAction.secondary(
          onPressed: isRunning ? null : () => _runHealth(DataHealthMode.deep),
          icon: Icons.manage_search_outlined,
          label: '深度体检',
        ),
      ],
      children: [
        if (isRunning) ...[
          _HealthRunningNotice(mode: _runningMode!, progress: _progress),
          const SizedBox(height: 12),
        ],
        report.when(
          data: (data) => _HealthReportView(report: data, issues: issues),
          loading: () => const _HealthLoadingView(),
          error: (error, stackTrace) => _HealthErrorView(error: error),
        ),
      ],
    );
  }

  Future<void> _runHealth(DataHealthMode mode) async {
    final writeContext = ref.read(currentWriteContextProvider);
    final session = ref.read(packageSessionControllerProvider);
    if (writeContext == null) return;

    setState(() {
      _runningMode = mode;
      _progress = const DataHealthProgress(
        label: '准备体检',
        completedSteps: 0,
        totalSteps: 4,
      );
    });
    if (mode == DataHealthMode.deep) {
      ref
          .read(packageSessionControllerProvider.notifier)
          .beginMaintenance(MaintenanceMode.healthCheck);
    }
    await Future<void>.delayed(const Duration(milliseconds: 16));
    try {
      final packagePath = session.packagePath;
      if (packagePath == null) {
        await ref.read(dataHealthServiceProvider).run(writeContext, mode: mode);
      } else {
        await ref
            .read(dataHealthWorkerProvider)
            .run(
              packageDirectory: Directory(packagePath),
              databaseKey: writeContext.hmacKey,
              mode: mode,
              onProgress: (progress) {
                if (mounted) setState(() => _progress = progress);
              },
            );
      }
      ref.invalidate(dataHealthReportProvider);
      ref.invalidate(dataHealthIssuesProvider);
    } on Object catch (error) {
      if (mounted) {
        AppNotifications.error('数据体检执行失败：$error');
      }
    } finally {
      if (mode == DataHealthMode.deep) {
        ref.read(packageSessionControllerProvider.notifier).endMaintenance();
      }
      if (mounted) {
        setState(() {
          _runningMode = null;
          _progress = null;
        });
      }
    }
  }
}

class _HealthRunningNotice extends StatelessWidget {
  const _HealthRunningNotice({required this.mode, required this.progress});

  final DataHealthMode mode;
  final DataHealthProgress? progress;

  @override
  Widget build(BuildContext context) {
    final current = progress;
    return LinearProgressIndicator(
      value: current?.fraction,
      semanticsLabel: current == null
          ? mode == DataHealthMode.deep
                ? '正在执行深度体检'
                : '正在执行快速体检'
          : '${current.label} ${current.completedSteps}/${current.totalSteps}',
    );
  }
}

class _HealthReportView extends StatelessWidget {
  const _HealthReportView({required this.report, required this.issues});

  final DataHealthReport report;
  final AsyncValue<List<DataHealthIssue>> issues;

  @override
  Widget build(BuildContext context) {
    final grouped = _groupByCategory(report.results);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (report.isStale) ...[
          _HealthStaleNotice(pendingChangeCount: report.pendingChangeCount),
          const SizedBox(height: 12),
        ],
        _HealthSummary(report: report),
        const SizedBox(height: 16),
        if (report.issueResults.isEmpty)
          const _HealthAllClear()
        else
          _IssueFocus(results: report.issueResults),
        issues.when(
          data: (items) => items.isEmpty
              ? const SizedBox.shrink()
              : Padding(
                  padding: const EdgeInsets.only(top: 16),
                  child: _HealthIssueDetails(issues: items),
                ),
          loading: () => const SizedBox.shrink(),
          error: (error, stackTrace) => const SizedBox.shrink(),
        ),
        const SizedBox(height: 20),
        _SectionTitle(
          icon: Icons.fact_check_outlined,
          title: '分类检查',
          detail: '${grouped.length} 个类别 · ${report.results.length} 个检查项',
        ),
        const SizedBox(height: 12),
        _HealthCategoryGrid(entries: grouped.entries.toList()),
      ],
    );
  }

  Map<String, List<DataHealthCheckResult>> _groupByCategory(
    List<DataHealthCheckResult> results,
  ) {
    final grouped = <String, List<DataHealthCheckResult>>{};
    for (final result in results) {
      grouped.putIfAbsent(result.category, () => []).add(result);
    }
    return grouped;
  }
}

class _HealthIssueDetails extends StatelessWidget {
  const _HealthIssueDetails({required this.issues});

  final List<DataHealthIssue> issues;

  @override
  Widget build(BuildContext context) {
    final visible = issues.take(20).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _SectionTitle(
          icon: Icons.manage_search_outlined,
          title: '异常明细',
          detail: issues.length > visible.length
              ? '显示 ${visible.length} 条，共 ${issues.length} 条'
              : '${issues.length} 条',
        ),
        const SizedBox(height: 10),
        DecoratedBox(
          decoration: BoxDecoration(
            border: Border.all(
              color: Theme.of(context).colorScheme.outlineVariant,
            ),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Column(
            children: [
              for (var index = 0; index < visible.length; index++) ...[
                if (index > 0) const Divider(height: 1),
                ListTile(
                  leading: Icon(
                    visible[index].severity == DataHealthSeverity.error
                        ? Icons.error_outline_rounded
                        : Icons.warning_amber_rounded,
                  ),
                  title: Text(visible[index].message),
                  subtitle: Text(
                    '${_entityTypeLabel(visible[index].entityType)} · ${visible[index].entityId}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => _openIssue(context, visible[index]),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  void _openIssue(BuildContext context, DataHealthIssue issue) {
    switch (issue.entityType) {
      case 'person':
        context.push('/app/people/${issue.entityId}');
      case 'household':
        context.go('/app/households/${issue.entityId}');
      default:
        if (issue.actionRoute != null) context.go(issue.actionRoute!);
    }
  }

  String _entityTypeLabel(String value) {
    return switch (value) {
      'person' => '人员',
      'household' => '家庭',
      _ => '数据记录',
    };
  }
}

class _HealthStaleNotice extends StatelessWidget {
  const _HealthStaleNotice({required this.pendingChangeCount});

  final int pendingChangeCount;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Theme.of(context).colorScheme.secondaryContainer,
      borderRadius: BorderRadius.circular(8),
      child: ListTile(
        leading: const Icon(Icons.update_rounded),
        title: const Text('数据已发生变化，当前展示的是上一次体检结果'),
        subtitle: Text('待检查变更 $pendingChangeCount 条，请执行快速体检更新结果。'),
      ),
    );
  }
}

class _HealthSummary extends StatelessWidget {
  const _HealthSummary({required this.report});

  final DataHealthReport report;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final statusColor = report.hasBlockingIssues
        ? colorScheme.error
        : report.warningCount > 0
        ? const Color(0xFFA2630A)
        : const Color(0xFF267447);
    final statusText = report.hasBlockingIssues
        ? '存在阻断问题'
        : report.warningCount > 0
        ? '存在待完善项'
        : '体检通过';
    final status = _HealthStatusPanel(
      report: report,
      statusColor: statusColor,
      statusText: statusText,
    );
    final metrics = _HealthMetrics(report: report);

    return ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: colorScheme.surfaceContainerLowest,
          border: Border.all(color: colorScheme.outlineVariant),
          borderRadius: BorderRadius.circular(8),
        ),
        child: LayoutBuilder(
          builder: (context, constraints) {
            if (constraints.maxWidth < 820) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  status,
                  Divider(height: 1, color: colorScheme.outlineVariant),
                  Padding(padding: const EdgeInsets.all(14), child: metrics),
                ],
              );
            }

            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(width: 300, child: status),
                Expanded(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      border: Border(
                        left: BorderSide(color: colorScheme.outlineVariant),
                      ),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: metrics,
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _HealthStatusPanel extends StatelessWidget {
  const _HealthStatusPanel({
    required this.report,
    required this.statusColor,
    required this.statusText,
  });

  final DataHealthReport report;
  final Color statusColor;
  final String statusText;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(color: statusColor.withValues(alpha: 0.075)),
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            DecoratedBox(
              decoration: BoxDecoration(
                color: statusColor.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(8),
              ),
              child: SizedBox(
                width: 42,
                height: 42,
                child: Icon(
                  Icons.health_and_safety_rounded,
                  color: statusColor,
                  size: 23,
                ),
              ),
            ),
            const SizedBox(height: 12),
            Text(
              statusText,
              style: Theme.of(context).textTheme.titleLarge?.copyWith(
                color: statusColor,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 5),
            Text(
              report.hasBlockingIssues
                  ? '请优先处理错误项，再执行备份或迁移。'
                  : report.warningCount > 0
                  ? '核心数据可用，仍有信息建议补充。'
                  : '所有核心检查均处于健康状态。',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: const Color(0xFF4F5D53),
                height: 1.45,
              ),
            ),
            const SizedBox(height: 12),
            _MetaLine(
              icon: Icons.schedule_rounded,
              text: _formatDateTime(report.generatedAt.toLocal()),
            ),
            const SizedBox(height: 5),
            _MetaLine(
              icon: Icons.timer_outlined,
              text:
                  '${_healthModeLabel(report.mode)} · ${report.duration.inMilliseconds} ms',
            ),
            if (report.packagePath != null) ...[
              const SizedBox(height: 5),
              _MetaLine(icon: Icons.folder_outlined, text: report.packagePath!),
            ],
          ],
        ),
      ),
    );
  }
}

class _MetaLine extends StatelessWidget {
  const _MetaLine({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, size: 15, color: const Color(0xFF6A756D)),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            text,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ),
      ],
    );
  }
}

class _HealthMetrics extends StatelessWidget {
  const _HealthMetrics({required this.report});

  final DataHealthReport report;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final items = [
      _SummaryMetric(
        label: '错误',
        value: report.errorCount,
        icon: Icons.error_outline_rounded,
        color: colorScheme.error,
      ),
      _SummaryMetric(
        label: '警告',
        value: report.warningCount,
        icon: Icons.warning_amber_rounded,
        color: const Color(0xFFA2630A),
      ),
      _SummaryMetric(
        label: '提示',
        value: report.infoCount,
        icon: Icons.info_outline_rounded,
        color: const Color(0xFF2476A6),
      ),
      _SummaryMetric(
        label: '通过',
        value: report.passCount,
        icon: Icons.check_circle_outline_rounded,
        color: const Color(0xFF267447),
      ),
      _SummaryMetric(
        label: '检查项',
        value: report.results.length,
        icon: Icons.fact_check_outlined,
        color: const Color(0xFF53649A),
      ),
    ];

    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth >= 390) {
          return Column(
            children: [
              _MetricRow(items: items.take(3).toList()),
              const SizedBox(height: 8),
              _MetricRow(items: items.skip(3).toList()),
            ],
          );
        }

        const columns = 2;
        const spacing = 8.0;
        final width =
            (constraints.maxWidth - spacing * (columns - 1)) / columns;
        return Wrap(
          spacing: spacing,
          runSpacing: spacing,
          children: [
            for (final item in items)
              SizedBox(width: width, height: 68, child: item),
          ],
        );
      },
    );
  }
}

class _MetricRow extends StatelessWidget {
  const _MetricRow({required this.items});

  final List<_SummaryMetric> items;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        for (var index = 0; index < items.length; index++) ...[
          if (index > 0) const SizedBox(width: 8),
          Expanded(child: SizedBox(height: 68, child: items[index])),
        ],
      ],
    );
  }
}

class _SummaryMetric extends StatelessWidget {
  const _SummaryMetric({
    required this.label,
    required this.value,
    required this.icon,
    required this.color,
  });

  final String label;
  final int value;
  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.07),
        borderRadius: BorderRadius.circular(7),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
        child: Row(
          children: [
            Icon(icon, color: color, size: 20),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    '$value',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      color: color,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _IssueFocus extends StatelessWidget {
  const _IssueFocus({required this.results});

  final List<DataHealthCheckResult> results;

  @override
  Widget build(BuildContext context) {
    final topIssues = results.take(5).toList();
    final errorColor = Theme.of(context).colorScheme.error;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: errorColor.withValues(alpha: 0.045),
        border: Border.all(color: errorColor.withValues(alpha: 0.22)),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.priority_high_rounded, color: errorColor, size: 20),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '优先处理',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                _CountBadge(
                  text: results.length > topIssues.length
                      ? '显示 ${topIssues.length} / ${results.length}'
                      : '${results.length} 项',
                  color: errorColor,
                ),
              ],
            ),
            const SizedBox(height: 8),
            for (var index = 0; index < topIssues.length; index++) ...[
              _CompactIssueRow(result: topIssues[index]),
              if (index < topIssues.length - 1)
                Divider(height: 1, color: errorColor.withValues(alpha: 0.14)),
            ],
          ],
        ),
      ),
    );
  }
}

class _CompactIssueRow extends StatelessWidget {
  const _CompactIssueRow({required this.result});

  final DataHealthCheckResult result;

  @override
  Widget build(BuildContext context) {
    final color = _severityColor(context, result.severity);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          Icon(_severityIcon(result.severity), color: color, size: 18),
          const SizedBox(width: 9),
          _CountBadge(text: _severityLabel(result.severity), color: color),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              '${result.category} · ${result.title} · ${result.count}',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          if (result.actionRoute != null) ...[
            const SizedBox(width: 6),
            IconButton(
              tooltip: '处理 ${result.title}',
              onPressed: () => context.go(result.actionRoute!),
              icon: const Icon(Icons.arrow_forward_rounded, size: 18),
            ),
          ],
        ],
      ),
    );
  }
}

class _HealthAllClear extends StatelessWidget {
  const _HealthAllClear();

  @override
  Widget build(BuildContext context) {
    const color = Color(0xFF267447);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        border: Border.all(color: color.withValues(alpha: 0.28)),
        borderRadius: BorderRadius.circular(8),
      ),
      child: const Padding(
        padding: EdgeInsets.all(16),
        child: Row(
          children: [
            Icon(Icons.verified_rounded, color: color),
            SizedBox(width: 10),
            Expanded(child: Text('当前数据包没有错误或警告，可以继续录入、查询、批量处理和导出。')),
          ],
        ),
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle({
    required this.icon,
    required this.title,
    required this.detail,
  });

  final IconData icon;
  final String title;
  final String detail;

  @override
  Widget build(BuildContext context) {
    final primary = Theme.of(context).colorScheme.primary;
    return Row(
      children: [
        DecoratedBox(
          decoration: BoxDecoration(
            color: primary.withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(6),
          ),
          child: SizedBox(
            width: 30,
            height: 30,
            child: Icon(icon, size: 17, color: primary),
          ),
        ),
        const SizedBox(width: 9),
        Expanded(
          child: Text(title, style: Theme.of(context).textTheme.titleMedium),
        ),
        Flexible(
          child: Text(
            detail,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.end,
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ),
      ],
    );
  }
}

class _HealthCategoryGrid extends StatelessWidget {
  const _HealthCategoryGrid({required this.entries});

  final List<MapEntry<String, List<DataHealthCheckResult>>> entries;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < 920 || entries.length < 2) {
          return Column(
            key: const ValueKey('health-category-columns-1'),
            children: [
              for (var index = 0; index < entries.length; index++) ...[
                _HealthCategorySection(
                  category: entries[index].key,
                  results: entries[index].value,
                ),
                if (index < entries.length - 1) const SizedBox(height: 12),
              ],
            ],
          );
        }

        final columns = <List<MapEntry<String, List<DataHealthCheckResult>>>>[
          [],
          [],
        ];
        final weights = [0, 0];
        for (final entry in entries) {
          final target = weights[0] <= weights[1] ? 0 : 1;
          columns[target].add(entry);
          weights[target] += entry.value.length + 1;
        }

        return Row(
          key: const ValueKey('health-category-columns-2'),
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (
              var columnIndex = 0;
              columnIndex < columns.length;
              columnIndex++
            ) ...[
              if (columnIndex > 0) const SizedBox(width: 14),
              Expanded(
                child: Column(
                  children: [
                    for (
                      var entryIndex = 0;
                      entryIndex < columns[columnIndex].length;
                      entryIndex++
                    ) ...[
                      _HealthCategorySection(
                        category: columns[columnIndex][entryIndex].key,
                        results: columns[columnIndex][entryIndex].value,
                      ),
                      if (entryIndex < columns[columnIndex].length - 1)
                        const SizedBox(height: 14),
                    ],
                  ],
                ),
              ),
            ],
          ],
        );
      },
    );
  }
}

class _HealthCategorySection extends StatelessWidget {
  const _HealthCategorySection({required this.category, required this.results});

  final String category;
  final List<DataHealthCheckResult> results;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final tone = _categoryColor(category);
    final errorCount = results
        .where((result) => result.severity == DataHealthSeverity.error)
        .length;
    final warningCount = results
        .where((result) => result.severity == DataHealthSeverity.warning)
        .length;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerLowest,
        border: Border.all(color: colorScheme.outlineVariant),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.fromLTRB(14, 11, 14, 11),
            decoration: BoxDecoration(
              color: tone.withValues(alpha: 0.075),
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(7),
              ),
            ),
            child: Row(
              children: [
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: tone.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: SizedBox(
                    width: 30,
                    height: 30,
                    child: Icon(_categoryIcon(category), size: 17, color: tone),
                  ),
                ),
                const SizedBox(width: 9),
                Expanded(
                  child: Text(
                    category,
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                if (errorCount > 0) ...[
                  _MiniStatusDot(count: errorCount, color: colorScheme.error),
                  const SizedBox(width: 6),
                ],
                if (warningCount > 0)
                  _MiniStatusDot(
                    count: warningCount,
                    color: const Color(0xFFA2630A),
                  ),
                const SizedBox(width: 7),
                Text(
                  '${results.length} 项',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 2, 14, 8),
            child: Column(
              children: [
                for (var index = 0; index < results.length; index++) ...[
                  _HealthResultTile(result: results[index]),
                  if (index < results.length - 1)
                    Divider(height: 1, color: colorScheme.outlineVariant),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _HealthResultTile extends StatelessWidget {
  const _HealthResultTile({required this.result});

  final DataHealthCheckResult result;

  @override
  Widget build(BuildContext context) {
    final color = _severityColor(context, result.severity);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final details = Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              DecoratedBox(
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: SizedBox(
                  width: 30,
                  height: 30,
                  child: Icon(
                    _severityIcon(result.severity),
                    color: color,
                    size: 17,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Text(
                            result.title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.titleSmall,
                          ),
                        ),
                        const SizedBox(width: 8),
                        _SeverityPill(result: result),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      result.message,
                      style: Theme.of(
                        context,
                      ).textTheme.bodyMedium?.copyWith(height: 1.45),
                    ),
                    if (result.actionHint != null) ...[
                      const SizedBox(height: 5),
                      Text(
                        result.actionHint!,
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: color,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          );
          if (result.actionRoute == null) return details;

          final action = OutlinedButton.icon(
            onPressed: () => context.go(result.actionRoute!),
            icon: const Icon(Icons.arrow_forward_rounded, size: 16),
            label: const Text('处理'),
          );
          if (constraints.maxWidth < 560) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                details,
                const SizedBox(height: 8),
                Align(alignment: Alignment.centerRight, child: action),
              ],
            );
          }
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: details),
              const SizedBox(width: 10),
              action,
            ],
          );
        },
      ),
    );
  }
}

class _MiniStatusDot extends StatelessWidget {
  const _MiniStatusDot({required this.count, required this.color});

  final int count;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(minWidth: 22, minHeight: 22),
      padding: const EdgeInsets.symmetric(horizontal: 6),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        '$count',
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
          color: color,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }
}

class _CountBadge extends StatelessWidget {
  const _CountBadge({required this.text, required this.color});

  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        text,
        maxLines: 1,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
          color: color,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

class _SeverityPill extends StatelessWidget {
  const _SeverityPill({required this.result});

  final DataHealthCheckResult result;

  @override
  Widget build(BuildContext context) {
    final color = _severityColor(context, result.severity);
    return Container(
      constraints: const BoxConstraints(minWidth: 64),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        border: Border.all(color: color.withValues(alpha: 0.28)),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        result.count > 0
            ? '${_severityLabel(result.severity)} ${result.count}'
            : _severityLabel(result.severity),
        maxLines: 1,
        textAlign: TextAlign.center,
        overflow: TextOverflow.ellipsis,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
          color: color,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

class _HealthLoadingView extends StatelessWidget {
  const _HealthLoadingView();

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerLowest,
        border: Border.all(color: Theme.of(context).colorScheme.outlineVariant),
        borderRadius: BorderRadius.circular(8),
      ),
      child: const Padding(
        padding: EdgeInsets.symmetric(vertical: 44),
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              CircularProgressIndicator(),
              SizedBox(height: 14),
              Text('正在检查数据包…'),
            ],
          ),
        ),
      ),
    );
  }
}

class _HealthErrorView extends StatelessWidget {
  const _HealthErrorView({required this.error});

  final Object error;

  @override
  Widget build(BuildContext context) {
    final errorColor = Theme.of(context).colorScheme.error;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: errorColor.withValues(alpha: 0.06),
        border: Border.all(color: errorColor.withValues(alpha: 0.25)),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(Icons.error_outline_rounded, color: errorColor),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '数据体检执行失败',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 5),
                  Text('$error'),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

Color _categoryColor(String category) {
  return switch (category) {
    '打开状态' => const Color(0xFF2476A6),
    '数据包文件' => const Color(0xFF26756B),
    '数据库结构' => const Color(0xFF53649A),
    '人员基础' || '人员数据' => const Color(0xFF38734D),
    '家庭关系' || '家庭数据' => const Color(0xFF9A6728),
    '年度记录' => const Color(0xFF287C86),
    '标签扩展' => const Color(0xFF78558B),
    '追溯审计' => const Color(0xFF8B554B),
    '同步状态' => const Color(0xFF3D6E90),
    _ => const Color(0xFF52665A),
  };
}

IconData _categoryIcon(String category) {
  return switch (category) {
    '打开状态' => Icons.lock_open_rounded,
    '数据包文件' => Icons.folder_copy_outlined,
    '数据库结构' => Icons.storage_rounded,
    '人员基础' || '人员数据' => Icons.people_outline_rounded,
    '家庭关系' || '家庭数据' => Icons.home_work_outlined,
    '年度记录' => Icons.event_repeat_rounded,
    '标签扩展' => Icons.sell_outlined,
    '追溯审计' => Icons.manage_history_rounded,
    '同步状态' => Icons.sync_rounded,
    _ => Icons.fact_check_outlined,
  };
}

Color _severityColor(BuildContext context, DataHealthSeverity severity) {
  return switch (severity) {
    DataHealthSeverity.error => Theme.of(context).colorScheme.error,
    DataHealthSeverity.warning => const Color(0xFFA2630A),
    DataHealthSeverity.info => const Color(0xFF2476A6),
    DataHealthSeverity.pass => const Color(0xFF267447),
  };
}

IconData _severityIcon(DataHealthSeverity severity) {
  return switch (severity) {
    DataHealthSeverity.error => Icons.error_outline_rounded,
    DataHealthSeverity.warning => Icons.warning_amber_rounded,
    DataHealthSeverity.info => Icons.info_outline_rounded,
    DataHealthSeverity.pass => Icons.check_circle_outline_rounded,
  };
}

String _severityLabel(DataHealthSeverity severity) {
  return switch (severity) {
    DataHealthSeverity.error => '错误',
    DataHealthSeverity.warning => '警告',
    DataHealthSeverity.info => '提示',
    DataHealthSeverity.pass => '通过',
  };
}

String _formatDateTime(DateTime value) {
  String twoDigits(int number) => number.toString().padLeft(2, '0');
  return '${value.year}-${twoDigits(value.month)}-${twoDigits(value.day)} '
      '${twoDigits(value.hour)}:${twoDigits(value.minute)}:${twoDigits(value.second)}';
}

String _healthModeLabel(DataHealthMode mode) {
  return switch (mode) {
    DataHealthMode.incremental => '增量体检',
    DataHealthMode.quick => '快速体检',
    DataHealthMode.deep => '深度体检',
  };
}
