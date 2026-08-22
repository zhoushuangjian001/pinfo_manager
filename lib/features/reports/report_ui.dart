import 'package:flutter/material.dart';

import '../../application/reports/report_models.dart';

enum ReportNoticeTone { info, success, error }

enum ReportTagTone { primary, info, neutral, warning, error }

class ReportMetric {
  const ReportMetric({
    required this.label,
    required this.value,
    required this.icon,
    this.tone = ReportTagTone.primary,
  });

  final String label;
  final String value;
  final IconData icon;
  final ReportTagTone tone;
}

class ReportMetricStrip extends StatelessWidget {
  const ReportMetricStrip({super.key, required this.metrics});

  final List<ReportMetric> metrics;

  @override
  Widget build(BuildContext context) {
    if (metrics.isEmpty) return const SizedBox.shrink();
    final colorScheme = Theme.of(context).colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerLow,
        border: Border.all(color: colorScheme.outlineVariant),
        borderRadius: BorderRadius.circular(8),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final columns = constraints.maxWidth >= 760
              ? metrics.length.clamp(1, 4)
              : constraints.maxWidth >= 420
              ? 2
              : 1;
          final itemWidth = constraints.maxWidth / columns;
          return Wrap(
            children: [
              for (var index = 0; index < metrics.length; index++)
                SizedBox(
                  width: itemWidth,
                  child: _ReportMetricItem(metric: metrics[index]),
                ),
            ],
          );
        },
      ),
    );
  }
}

class _ReportMetricItem extends StatelessWidget {
  const _ReportMetricItem({required this.metric});

  final ReportMetric metric;

  @override
  Widget build(BuildContext context) {
    final color = reportToneColor(context, metric.tone);
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 76),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(
          children: [
            DecoratedBox(
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(7),
              ),
              child: SizedBox(
                width: 34,
                height: 34,
                child: Icon(metric.icon, size: 18, color: color),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    metric.value,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      color: color,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    metric.label,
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

class ReportInlineNotice extends StatelessWidget {
  const ReportInlineNotice({
    super.key,
    required this.icon,
    required this.text,
    this.tone = ReportNoticeTone.info,
  });

  final IconData icon;
  final String text;
  final ReportNoticeTone tone;

  @override
  Widget build(BuildContext context) {
    final color = switch (tone) {
      ReportNoticeTone.info => Theme.of(context).colorScheme.secondary,
      ReportNoticeTone.success => Theme.of(context).colorScheme.primary,
      ReportNoticeTone.error => Theme.of(context).colorScheme.error,
    };
    return DecoratedBox(
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        border: Border.all(color: color.withValues(alpha: 0.24)),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 1),
              child: Icon(icon, color: color, size: 18),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                text,
                style: Theme.of(
                  context,
                ).textTheme.bodyMedium?.copyWith(color: color, height: 1.35),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class ReportTag extends StatelessWidget {
  const ReportTag({
    super.key,
    required this.label,
    this.tone = ReportTagTone.neutral,
    this.icon,
  });

  final String label;
  final ReportTagTone tone;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final color = reportToneColor(context, tone);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.09),
        border: Border.all(color: color.withValues(alpha: 0.22)),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(icon, size: 14, color: color),
              const SizedBox(width: 5),
            ],
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.labelMedium?.copyWith(
                color: color,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class ReportTemplateStatusTag extends StatelessWidget {
  const ReportTemplateStatusTag({super.key, required this.status});

  final String status;

  @override
  Widget build(BuildContext context) {
    final tone = switch (status) {
      ReportTemplateStatus.active => ReportTagTone.primary,
      ReportTemplateStatus.inactive => ReportTagTone.warning,
      ReportTemplateStatus.superseded => ReportTagTone.info,
      ReportTemplateStatus.deleted => ReportTagTone.error,
      _ => ReportTagTone.neutral,
    };
    final icon = switch (status) {
      ReportTemplateStatus.active => Icons.check_circle_outline_rounded,
      ReportTemplateStatus.inactive => Icons.pause_circle_outline_rounded,
      ReportTemplateStatus.superseded => Icons.history_rounded,
      ReportTemplateStatus.deleted => Icons.delete_outline_rounded,
      _ => Icons.circle_outlined,
    };
    return ReportTag(
      label: ReportTemplateStatus.label(status),
      tone: tone,
      icon: icon,
    );
  }
}

class ReportEmptyState extends StatelessWidget {
  const ReportEmptyState({
    super.key,
    required this.icon,
    required this.title,
    this.detail,
  });

  final IconData icon;
  final String title;
  final String? detail;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 22),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          DecoratedBox(
            decoration: BoxDecoration(
              color: colorScheme.surfaceContainer,
              borderRadius: BorderRadius.circular(8),
            ),
            child: SizedBox(
              width: 42,
              height: 42,
              child: Icon(icon, color: colorScheme.primary),
            ),
          ),
          const SizedBox(width: 12),
          Flexible(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: Theme.of(
                    context,
                  ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
                ),
                if (detail != null) ...[
                  const SizedBox(height: 3),
                  Text(detail!, style: Theme.of(context).textTheme.bodySmall),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class ReportSectionLabel extends StatelessWidget {
  const ReportSectionLabel({
    super.key,
    required this.title,
    required this.icon,
    this.detail,
  });

  final String title;
  final IconData icon;
  final String? detail;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Icon(icon, size: 18, color: colorScheme.primary),
        const SizedBox(width: 8),
        Text(
          title,
          style: Theme.of(
            context,
          ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w800),
        ),
        if (detail != null) ...[
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              detail!,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
        ],
      ],
    );
  }
}

Color reportToneColor(BuildContext context, ReportTagTone tone) {
  final colorScheme = Theme.of(context).colorScheme;
  return switch (tone) {
    ReportTagTone.primary => colorScheme.primary,
    ReportTagTone.info => colorScheme.secondary,
    ReportTagTone.neutral => colorScheme.onSurfaceVariant,
    ReportTagTone.warning => const Color(0xFF8A6534),
    ReportTagTone.error => colorScheme.error,
  };
}
