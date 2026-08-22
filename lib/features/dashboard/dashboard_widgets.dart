import 'package:flutter/material.dart';

import '../../application/dashboard/dashboard_models.dart';

class DashboardPanel extends StatelessWidget {
  const DashboardPanel({
    super.key,
    required this.title,
    required this.child,
    this.subtitle,
    this.trailing,
    this.icon,
    this.accentColor,
    this.padding = const EdgeInsets.all(16),
  });

  final String title;
  final String? subtitle;
  final Widget? trailing;
  final IconData? icon;
  final Color? accentColor;
  final Widget child;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final resolvedAccent = accentColor ?? colorScheme.primary;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerLowest,
        border: Border.all(color: colorScheme.outlineVariant),
        borderRadius: BorderRadius.circular(8),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: DecoratedBox(
          decoration: BoxDecoration(
            border: Border(left: BorderSide(color: resolvedAccent, width: 3)),
          ),
          child: Padding(
            padding: padding,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (icon != null) ...[
                      DecoratedBox(
                        decoration: BoxDecoration(
                          color: resolvedAccent.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(7),
                        ),
                        child: SizedBox(
                          width: 30,
                          height: 30,
                          child: Icon(icon, size: 18, color: resolvedAccent),
                        ),
                      ),
                      const SizedBox(width: 10),
                    ],
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.titleMedium
                                ?.copyWith(
                                  color: const Color(0xFF1D2520),
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: 0,
                                ),
                          ),
                          if (subtitle != null) ...[
                            const SizedBox(height: 3),
                            Text(
                              subtitle!,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(
                                context,
                              ).textTheme.bodySmall?.copyWith(letterSpacing: 0),
                            ),
                          ],
                        ],
                      ),
                    ),
                    if (trailing != null) ...[
                      const SizedBox(width: 12),
                      trailing!,
                    ],
                  ],
                ),
                Divider(height: 22, color: colorScheme.outlineVariant),
                child,
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class DashboardSectionHeader extends StatelessWidget {
  const DashboardSectionHeader({
    super.key,
    required this.title,
    required this.subtitle,
    this.icon,
  });

  final String title;
  final String subtitle;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(2, 0, 2, 0),
      child: Row(
        children: [
          if (icon != null) ...[
            Icon(icon, size: 18, color: colorScheme.primary),
            const SizedBox(width: 8),
          ],
          Text(
            title,
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
              color: const Color(0xFF1D2520),
              fontWeight: FontWeight.w900,
              letterSpacing: 0,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              subtitle,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: const Color(0xFF6B766E),
                letterSpacing: 0,
              ),
            ),
          ),
          SizedBox(
            width: 72,
            child: Divider(color: colorScheme.outlineVariant),
          ),
        ],
      ),
    );
  }
}

class DashboardSummaryMetric {
  const DashboardSummaryMetric({
    required this.label,
    required this.value,
    this.detail,
    this.icon,
    this.emphasis = false,
    this.warning = false,
  });

  final String label;
  final String value;
  final String? detail;
  final IconData? icon;
  final bool emphasis;
  final bool warning;
}

class DashboardSummaryStrip extends StatelessWidget {
  const DashboardSummaryStrip({
    super.key,
    required this.title,
    required this.subtitle,
    required this.metrics,
  });

  final String title;
  final String subtitle;
  final List<DashboardSummaryMetric> metrics;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerLowest,
        border: Border.all(color: colorScheme.outlineVariant),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final titleBlock = _DashboardSummaryTitle(
              title: title,
              subtitle: subtitle,
            );
            final grid = _DashboardSummaryGrid(metrics: metrics);

            if (constraints.maxWidth < 1200) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  titleBlock,
                  Divider(height: 22, color: colorScheme.outlineVariant),
                  grid,
                ],
              );
            }

            final gridWidth = constraints.maxWidth - 248;
            final columns = _summaryColumnCount(gridWidth, metrics.length);
            final rowCount = metrics.isEmpty
                ? 0
                : (metrics.length / columns).ceil();
            final dividerHeight = rowCount == 0
                ? 0.0
                : rowCount * 94.0 + rowCount - 1;

            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(width: 220, child: titleBlock),
                SizedBox(
                  height: dividerHeight,
                  child: VerticalDivider(
                    width: 28,
                    color: colorScheme.outlineVariant,
                  ),
                ),
                Expanded(child: grid),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _DashboardSummaryTitle extends StatelessWidget {
  const _DashboardSummaryTitle({required this.title, required this.subtitle});

  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        DecoratedBox(
          decoration: BoxDecoration(
            color: colorScheme.primary,
            borderRadius: BorderRadius.circular(8),
          ),
          child: const SizedBox(
            width: 40,
            height: 40,
            child: Icon(Icons.view_agenda_outlined, color: Colors.white),
          ),
        ),
        const SizedBox(height: 12),
        Text(
          title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: Theme.of(context).textTheme.titleLarge?.copyWith(
            color: const Color(0xFF1D2520),
            fontWeight: FontWeight.w900,
            letterSpacing: 0,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          subtitle,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: Theme.of(
            context,
          ).textTheme.bodySmall?.copyWith(height: 1.35, letterSpacing: 0),
        ),
      ],
    );
  }
}

class _DashboardSummaryGrid extends StatelessWidget {
  const _DashboardSummaryGrid({required this.metrics});

  final List<DashboardSummaryMetric> metrics;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = _summaryColumnCount(
          constraints.maxWidth,
          metrics.length,
        );
        final rows = _summaryRows(metrics, columns);
        return Column(
          children: [
            for (var rowIndex = 0; rowIndex < rows.length; rowIndex++)
              Column(
                children: [
                  if (rowIndex > 0)
                    Divider(height: 1, color: colorScheme.outlineVariant),
                  SizedBox(
                    height: 94,
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (
                          var metricIndex = 0;
                          metricIndex < rows[rowIndex].length;
                          metricIndex++
                        ) ...[
                          if (metricIndex > 0)
                            VerticalDivider(
                              width: 1,
                              color: colorScheme.outlineVariant,
                            ),
                          Expanded(
                            child: _DashboardSummaryTile(
                              metric: rows[rowIndex][metricIndex],
                            ),
                          ),
                        ],
                        for (
                          var emptyIndex = rows[rowIndex].length;
                          emptyIndex < columns;
                          emptyIndex++
                        ) ...[
                          if (emptyIndex > 0)
                            VerticalDivider(
                              width: 1,
                              color: colorScheme.outlineVariant,
                            ),
                          const Expanded(child: SizedBox.shrink()),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
          ],
        );
      },
    );
  }
}

class _DashboardSummaryTile extends StatelessWidget {
  const _DashboardSummaryTile({required this.metric});

  final DashboardSummaryMetric metric;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final valueColor = metric.warning
        ? colorScheme.error
        : metric.emphasis
        ? colorScheme.primary
        : const Color(0xFF1D2520);
    return SizedBox(
      height: 94,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 9, 14, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                if (metric.icon != null) ...[
                  Icon(metric.icon, size: 16, color: valueColor),
                  const SizedBox(width: 6),
                ],
                Expanded(
                  child: Text(
                    metric.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 5),
            Align(
              alignment: Alignment.centerLeft,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  metric.value,
                  maxLines: 1,
                  style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                    color: valueColor,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
            ),
            const SizedBox(height: 2),
            SizedBox(
              height: 17,
              child: Text(
                metric.detail ?? '',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

int _summaryColumnCount(double width, int metricCount) {
  if (metricCount <= 0) return 1;
  final preferred = width >= 1160
      ? 6
      : width >= 1020 && metricCount <= 5
      ? 5
      : width >= 900
      ? 3
      : width >= 560
      ? 2
      : 1;
  return metricCount < preferred ? metricCount : preferred;
}

List<List<DashboardSummaryMetric>> _summaryRows(
  List<DashboardSummaryMetric> metrics,
  int columns,
) {
  final rows = <List<DashboardSummaryMetric>>[];
  for (var index = 0; index < metrics.length; index += columns) {
    final end = index + columns > metrics.length
        ? metrics.length
        : index + columns;
    rows.add(metrics.sublist(index, end));
  }
  return rows;
}

class DashboardSplitLayout extends StatelessWidget {
  const DashboardSplitLayout({
    super.key,
    required this.primary,
    required this.secondary,
    this.primaryFlex = 7,
    this.secondaryFlex = 3,
    this.breakpoint = 1080,
    this.itemHeight,
  });

  final Widget primary;
  final Widget secondary;
  final int primaryFlex;
  final int secondaryFlex;
  final double breakpoint;
  final double? itemHeight;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < breakpoint) {
          return Column(
            children: [primary, const SizedBox(height: 14), secondary],
          );
        }

        Widget sized(Widget child) {
          final height = itemHeight;
          return height == null
              ? child
              : SizedBox(height: height, child: child);
        }

        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(flex: primaryFlex, child: sized(primary)),
            const SizedBox(width: 14),
            Expanded(flex: secondaryFlex, child: sized(secondary)),
          ],
        );
      },
    );
  }
}

class DashboardDistributionGrid extends StatelessWidget {
  const DashboardDistributionGrid({
    super.key,
    required this.sections,
    this.minSectionWidth = 280,
    this.spacing = 12,
    this.itemHeight,
  });

  final List<Widget> sections;
  final double minSectionWidth;
  final double spacing;
  final double? itemHeight;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final columns = width >= minSectionWidth * 4 + spacing * 3
            ? 4
            : width >= minSectionWidth * 2 + spacing
            ? 2
            : 1;
        final sectionWidth = (width - spacing * (columns - 1)) / columns;
        final useFixedHeight = itemHeight != null && columns > 1;
        return Wrap(
          spacing: spacing,
          runSpacing: spacing,
          children: [
            for (final section in sections)
              SizedBox(
                width: sectionWidth,
                height: useFixedHeight ? itemHeight : null,
                child: section,
              ),
          ],
        );
      },
    );
  }
}

class DashboardFormulaHelpButton extends StatelessWidget {
  const DashboardFormulaHelpButton({
    super.key,
    required this.rule,
    this.tapSize = 24,
    this.badgeSize = 14,
  });

  final DashboardMetricRule rule;
  final double tapSize;
  final double badgeSize;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return SizedBox(
      width: tapSize,
      height: tapSize,
      child: IconButton(
        tooltip: rule.title,
        padding: EdgeInsets.zero,
        constraints: BoxConstraints.tightFor(width: tapSize, height: tapSize),
        visualDensity: VisualDensity.compact,
        onPressed: () => showDialog<void>(
          context: context,
          builder: (context) => AlertDialog(
            title: Text(rule.title),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(rule.body),
                const SizedBox(height: 12),
                Text(rule.basis, style: Theme.of(context).textTheme.bodySmall),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('知道了'),
              ),
            ],
          ),
        ),
        icon: DecoratedBox(
          decoration: BoxDecoration(
            color: colorScheme.primary.withValues(alpha: 0.06),
            shape: BoxShape.circle,
          ),
          child: SizedBox.square(
            dimension: badgeSize,
            child: Center(
              child: Text(
                '?',
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: colorScheme.primary,
                  fontSize: 10,
                  fontWeight: FontWeight.w900,
                  height: 1,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class DashboardHeaderIconAction extends StatelessWidget {
  const DashboardHeaderIconAction({
    super.key,
    required this.tooltip,
    required this.icon,
    required this.onPressed,
  });

  final String tooltip;
  final IconData icon;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Tooltip(
      message: tooltip,
      child: SizedBox.square(
        dimension: 36,
        child: IconButton(
          padding: EdgeInsets.zero,
          onPressed: onPressed,
          icon: Icon(icon, size: 19),
          style: IconButton.styleFrom(
            foregroundColor: colorScheme.primary,
            disabledForegroundColor: colorScheme.onSurfaceVariant.withValues(
              alpha: 0.38,
            ),
            backgroundColor: colorScheme.surfaceContainerLowest,
            disabledBackgroundColor: colorScheme.surfaceContainerLow,
            side: BorderSide(color: colorScheme.outlineVariant),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(8),
            ),
          ),
        ),
      ),
    );
  }
}

class DashboardFormulaMetricGrid extends StatelessWidget {
  const DashboardFormulaMetricGrid({
    super.key,
    required this.metrics,
    this.minTileWidth = 186,
  });

  final List<DashboardFormulaMetric> metrics;
  final double minTileWidth;

  @override
  Widget build(BuildContext context) {
    if (metrics.isEmpty) {
      return Text('暂无指标', style: Theme.of(context).textTheme.bodySmall);
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        const spacing = 8.0;
        final columns = constraints.maxWidth >= minTileWidth * 2 + spacing
            ? 2
            : 1;
        final width =
            (constraints.maxWidth - spacing * (columns - 1)) / columns;
        return Wrap(
          spacing: spacing,
          runSpacing: spacing,
          children: [
            for (final metric in metrics)
              SizedBox(
                width: width,
                child: _FormulaMetricTile(metric: metric),
              ),
          ],
        );
      },
    );
  }
}

class DashboardAgeProfile extends StatelessWidget {
  const DashboardAgeProfile({
    super.key,
    required this.structure,
    required this.total,
  });

  final DashboardAgeStructure structure;
  final int total;

  @override
  Widget build(BuildContext context) {
    final stageSegments = structure.segments
        .where((item) => _isAgeStageCode(item.code))
        .toList();
    final visibleSegments = stageSegments
        .where((item) => item.count > 0)
        .toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (visibleSegments.isNotEmpty) ...[
          _AgeCompositionBar(segments: visibleSegments, total: total),
          const SizedBox(height: 10),
        ],
        _AgeStageGrid(segments: stageSegments, total: total),
      ],
    );
  }
}

class _AgeCompositionBar extends StatelessWidget {
  const _AgeCompositionBar({required this.segments, required this.total});

  final List<DashboardStatusCount> segments;
  final int total;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return SizedBox(
      key: const ValueKey('dashboard_age_composition_bar'),
      height: 28,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(6),
        child: Row(
          children: [
            for (final segment in segments)
              Expanded(
                flex: segment.count < 1 ? 1 : segment.count,
                child: Tooltip(
                  message:
                      '${segment.label} · ${formatCount(segment.count)}人 · ${formatPercent(segment.count, total)}',
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: _statusColor(colorScheme, segment.code),
                    ),
                    child: const SizedBox.expand(),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _AgeStageGrid extends StatelessWidget {
  const _AgeStageGrid({required this.segments, required this.total});

  final List<DashboardStatusCount> segments;
  final int total;

  @override
  Widget build(BuildContext context) {
    if (segments.isEmpty) return const SizedBox.shrink();
    final colorScheme = Theme.of(context).colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerLowest,
        border: Border.all(color: colorScheme.outlineVariant),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        child: Column(
          children: [
            for (var index = 0; index < segments.length; index++)
              _AgeStageCell(
                segment: segments[index],
                total: total,
                color: _statusColor(colorScheme, segments[index].code),
                showDivider: index != segments.length - 1,
              ),
          ],
        ),
      ),
    );
  }
}

class _AgeStageCell extends StatelessWidget {
  const _AgeStageCell({
    required this.segment,
    required this.total,
    required this.color,
    required this.showDivider,
  });

  final DashboardStatusCount segment;
  final int total;
  final Color color;
  final bool showDivider;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final colorScheme = Theme.of(context).colorScheme;
    final countText = formatCount(segment.count);
    final percentText = formatPercent(segment.count, total);
    return Tooltip(
      message: '${segment.label} · $countText人 · $percentText',
      child: DecoratedBox(
        key: ValueKey('dashboard_age_stage_${segment.code}'),
        decoration: BoxDecoration(
          border: Border(
            bottom: showDivider
                ? BorderSide(color: colorScheme.outlineVariant)
                : BorderSide.none,
          ),
        ),
        child: SizedBox(
          height: 38,
          child: Row(
            children: [
              const SizedBox(width: 2),
              DecoratedBox(
                decoration: BoxDecoration(
                  color: color,
                  borderRadius: BorderRadius.circular(2),
                ),
                child: const SizedBox(width: 3, height: 18),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  segment.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: textTheme.bodyMedium?.copyWith(
                    color: const Color(0xFF1D2520),
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              SizedBox(
                width: 86,
                child: Text(
                  '$countText人',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.right,
                  style: textTheme.titleSmall?.copyWith(
                    color: const Color(0xFF1D2520),
                    fontWeight: FontWeight.w900,
                    fontFeatures: const [FontFeature.tabularFigures()],
                    letterSpacing: 0,
                  ),
                ),
              ),
              const SizedBox(width: 14),
              SizedBox(
                width: 58,
                child: Text(
                  percentText,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.right,
                  style: textTheme.bodySmall?.copyWith(
                    color: const Color(0xFF5C6961),
                    fontWeight: FontWeight.w800,
                    fontFeatures: const [FontFeature.tabularFigures()],
                    letterSpacing: 0,
                  ),
                ),
              ),
              const SizedBox(width: 2),
            ],
          ),
        ),
      ),
    );
  }
}

class DashboardAgeMetricGrid extends StatelessWidget {
  const DashboardAgeMetricGrid({super.key, required this.metrics});

  final List<DashboardFormulaMetric> metrics;

  @override
  Widget build(BuildContext context) {
    if (metrics.isEmpty) {
      return Text('暂无指标', style: Theme.of(context).textTheme.bodySmall);
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final colorScheme = Theme.of(context).colorScheme;
        final inline = constraints.maxWidth >= 760;
        return DecoratedBox(
          decoration: BoxDecoration(
            color: colorScheme.surfaceContainerLowest,
            border: Border.all(color: colorScheme.outlineVariant),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            child: inline
                ? Row(
                    children: [
                      for (var index = 0; index < metrics.length; index++) ...[
                        if (index > 0)
                          SizedBox(
                            width: 1,
                            height: 22,
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                color: colorScheme.outlineVariant,
                              ),
                            ),
                          ),
                        Expanded(
                          child: _AgeMetricLine(
                            metric: metrics[index],
                            color: _ageMetricColor(colorScheme, metrics[index]),
                          ),
                        ),
                      ],
                    ],
                  )
                : Column(
                    children: [
                      for (var index = 0; index < metrics.length; index++) ...[
                        if (index > 0)
                          Divider(
                            height: 1,
                            thickness: 1,
                            color: colorScheme.outlineVariant,
                          ),
                        _AgeMetricLine(
                          metric: metrics[index],
                          color: _ageMetricColor(colorScheme, metrics[index]),
                        ),
                      ],
                    ],
                  ),
          ),
        );
      },
    );
  }
}

class _AgeMetricLine extends StatelessWidget {
  const _AgeMetricLine({required this.metric, required this.color});

  final DashboardFormulaMetric metric;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final value = metric.perMille
        ? formatPerMille(metric.numerator, metric.denominator)
        : formatPercent(metric.numerator, metric.denominator);
    return SizedBox(
      key: ValueKey('dashboard_age_metric_${metric.code}'),
      height: 34,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10),
        child: Row(
          children: [
            Expanded(
              child: Row(
                children: [
                  Flexible(
                    child: Text(
                      metric.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: textTheme.labelLarge?.copyWith(
                        color: const Color(0xFF1D2520),
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0,
                      ),
                    ),
                  ),
                  const SizedBox(width: 2),
                  DashboardFormulaHelpButton(
                    key: ValueKey('dashboard_age_metric_help_${metric.code}'),
                    tapSize: 18,
                    badgeSize: 13,
                    rule: DashboardMetricRule(
                      title: metric.label,
                      body:
                          '${metric.formula}\n${formatCount(metric.numerator)} / ${formatCount(metric.denominator)}',
                      basis: metric.basis,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Text(
              value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.right,
              style: textTheme.titleSmall?.copyWith(
                color: color,
                fontWeight: FontWeight.w900,
                fontFeatures: const [FontFeature.tabularFigures()],
                letterSpacing: 0,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class DashboardCountList extends StatelessWidget {
  const DashboardCountList({
    super.key,
    required this.items,
    this.total,
    this.emptyText = '暂无数据',
    this.preferredColumns = 1,
  });

  final List<DashboardStatusCount> items;
  final int? total;
  final String emptyText;
  final int preferredColumns;

  @override
  Widget build(BuildContext context) {
    final visibleItems = items.where((item) => item.count > 0).toList();
    if (visibleItems.isEmpty) {
      return Text(emptyText, style: Theme.of(context).textTheme.bodySmall);
    }

    final colorScheme = Theme.of(context).colorScheme;
    return _ResponsiveCountRows(
      preferredColumns: preferredColumns,
      rows: [
        for (final item in visibleItems)
          _DashboardCountRow(
            color: _statusColor(colorScheme, item.code),
            label: item.label,
            count: item.count,
            denominator: total,
          ),
      ],
    );
  }
}

class DashboardKeyValueList extends StatelessWidget {
  const DashboardKeyValueList({
    super.key,
    required this.items,
    this.preferredColumns = 1,
  });

  final List<DashboardKeyValueItem> items;
  final int preferredColumns;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return _ResponsiveCountRows(
      preferredColumns: preferredColumns,
      rows: [
        for (final item in items)
          _DashboardCountRow(
            color: item.color ?? colorScheme.primary,
            label: item.label,
            count: item.count,
            detail: item.detail,
          ),
      ],
    );
  }
}

class _ResponsiveCountRows extends StatelessWidget {
  const _ResponsiveCountRows({
    required this.rows,
    required this.preferredColumns,
  });

  final List<Widget> rows;
  final int preferredColumns;

  @override
  Widget build(BuildContext context) {
    if (rows.isEmpty) return const SizedBox.shrink();
    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = constraints.maxWidth >= 780
            ? preferredColumns.clamp(1, 3).toInt()
            : constraints.maxWidth >= 360
            ? preferredColumns.clamp(1, 2).toInt()
            : 1;
        if (columns == 1) {
          return Column(children: rows);
        }
        final spacing = 10.0;
        final width =
            (constraints.maxWidth - spacing * (columns - 1)) / columns;
        return Wrap(
          spacing: spacing,
          runSpacing: 0,
          children: [
            for (final row in rows) SizedBox(width: width, child: row),
          ],
        );
      },
    );
  }
}

class DashboardKeyValueItem {
  const DashboardKeyValueItem({
    required this.label,
    required this.count,
    this.detail,
    this.color,
  });

  final String label;
  final int count;
  final String? detail;
  final Color? color;
}

class DashboardIssueList extends StatelessWidget {
  const DashboardIssueList({super.key, required this.issues});

  final List<DashboardIssueCount> issues;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final visibleIssues = issues.where((issue) => issue.count > 0).toList();
    if (visibleIssues.isEmpty) {
      return DecoratedBox(
        decoration: BoxDecoration(
          color: const Color(0xFFF0F6EF),
          borderRadius: BorderRadius.circular(8),
        ),
        child: const Padding(
          padding: EdgeInsets.all(14),
          child: Row(
            children: [
              Icon(Icons.verified_outlined),
              SizedBox(width: 10),
              Expanded(child: Text('暂无异常数据')),
            ],
          ),
        ),
      );
    }

    return Column(
      children: [
        for (var index = 0; index < visibleIssues.length; index++)
          Padding(
            padding: EdgeInsets.only(
              bottom: index == visibleIssues.length - 1 ? 0 : 8,
            ),
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: const Color(0xFFFFF7F4),
                border: Border.all(color: const Color(0xFFE6C7C0)),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.warning_amber_rounded,
                      size: 18,
                      color: colorScheme.error,
                    ),
                    const SizedBox(width: 9),
                    Expanded(
                      child: Text(
                        visibleIssues[index].label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    SizedBox(
                      width: 64,
                      child: Text(
                        formatCount(visibleIssues[index].count),
                        textAlign: TextAlign.right,
                        style: Theme.of(context).textTheme.titleSmall?.copyWith(
                          color: colorScheme.error,
                          fontWeight: FontWeight.w800,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class DashboardDistributionSection extends StatelessWidget {
  const DashboardDistributionSection({
    super.key,
    required this.title,
    required this.items,
    required this.total,
  });

  final String title;
  final List<DashboardStatusCount> items;
  final int total;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final visibleItems = items.where((item) => item.count > 0).toList();
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 2),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              DecoratedBox(
                decoration: BoxDecoration(
                  color: colorScheme.primary,
                  borderRadius: BorderRadius.circular(2),
                ),
                child: const SizedBox(width: 4, height: 16),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(
                    context,
                  ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w800),
                ),
              ),
            ],
          ),
          Divider(height: 20, color: colorScheme.outlineVariant),
          if (visibleItems.isEmpty)
            Text('暂无数据', style: Theme.of(context).textTheme.bodySmall)
          else
            for (final item in visibleItems)
              _DistributionRow(item: item, total: total),
        ],
      ),
    );
  }
}

class _DistributionRow extends StatelessWidget {
  const _DistributionRow({required this.item, required this.total});

  final DashboardStatusCount item;
  final int total;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final color = _statusColor(colorScheme, item.code);
    return SizedBox(
      height: 32,
      child: Row(
        children: [
          DecoratedBox(
            decoration: BoxDecoration(
              color: color,
              borderRadius: BorderRadius.circular(2),
            ),
            child: const SizedBox(width: 3, height: 18),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              item.label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          const SizedBox(width: 8),
          SizedBox(
            width: 72,
            child: Text(
              formatCount(item.count),
              textAlign: TextAlign.right,
              style: Theme.of(context).textTheme.labelLarge?.copyWith(
                fontWeight: FontWeight.w800,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
          const SizedBox(width: 10),
          SizedBox(
            width: 54,
            child: Text(
              formatPercent(item.count, total),
              textAlign: TextAlign.right,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _FormulaMetricTile extends StatelessWidget {
  const _FormulaMetricTile({required this.metric});

  final DashboardFormulaMetric metric;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final value = metric.perMille
        ? formatPerMille(metric.numerator, metric.denominator)
        : formatPercent(metric.numerator, metric.denominator);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerLow,
        border: Border(
          left: BorderSide(color: colorScheme.primary, width: 3),
          bottom: BorderSide(color: colorScheme.outlineVariant),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(10, 8, 4, 8),
        child: Row(
          children: [
            Expanded(
              child: Text(
                metric.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.labelMedium?.copyWith(
                  color: const Color(0xFF25352B),
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0,
                ),
              ),
            ),
            const SizedBox(width: 10),
            Text(
              value,
              textAlign: TextAlign.right,
              style: Theme.of(context).textTheme.titleSmall?.copyWith(
                color: colorScheme.primary,
                fontWeight: FontWeight.w900,
                fontFeatures: const [FontFeature.tabularFigures()],
                letterSpacing: 0,
              ),
            ),
            const SizedBox(width: 2),
            DashboardFormulaHelpButton(
              rule: DashboardMetricRule(
                title: metric.label,
                body:
                    '${metric.formula}\n${formatCount(metric.numerator)} / ${formatCount(metric.denominator)}',
                basis: metric.basis,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DashboardCountRow extends StatelessWidget {
  const _DashboardCountRow({
    required this.color,
    required this.label,
    required this.count,
    this.denominator,
    this.detail,
  });

  final Color color;
  final String label;
  final int count;
  final int? denominator;
  final String? detail;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 32,
      child: Row(
        children: [
          DecoratedBox(
            decoration: BoxDecoration(
              color: color,
              borderRadius: BorderRadius.circular(2),
            ),
            child: const SizedBox(width: 4, height: 16),
          ),
          const SizedBox(width: 9),
          Expanded(
            child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
          ),
          const SizedBox(width: 8),
          Text(
            formatCount(count),
            textAlign: TextAlign.right,
            style: Theme.of(context).textTheme.labelLarge?.copyWith(
              fontWeight: FontWeight.w900,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          if (denominator != null || detail != null) ...[
            const SizedBox(width: 10),
            SizedBox(
              width: 58,
              child: Text(
                detail ?? formatPercent(count, denominator ?? 0),
                textAlign: TextAlign.right,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

bool _isAgeStageCode(String code) {
  return switch (code) {
    'age_0_6' ||
    'age_7_14' ||
    'age_15_35' ||
    'age_36_59' ||
    'age_60_plus' => true,
    _ => false,
  };
}

Color _statusColor(ColorScheme colorScheme, String code) {
  return switch (code) {
    'age_0_6' => const Color(0xFF5A8C79),
    'age_7_14' => const Color(0xFF2F6F9F),
    'age_15_35' => const Color(0xFF7A6A43),
    'age_36_59' => const Color(0xFF3F735A),
    'age_60_plus' => const Color(0xFF8D5A35),
    'education_no_school' || 'dropout' || 'lost_school' => colorScheme.error,
    'education_primary' => const Color(0xFF8A7457),
    'education_junior_middle' => const Color(0xFF7A6A43),
    'education_high_secondary' => const Color(0xFF2F6F9F),
    'education_college_plus' => const Color(0xFF264D3B),
    'unmarried' => const Color(0xFF2F6F9F),
    'married' => const Color(0xFF264D3B),
    'divorced' || 'widowed' => const Color(0xFF8D5A35),
    'temporary_out' || 'long_term_out' => const Color(0xFF2F6F9F),
    'migrant_work' || 'local_work' || 'flexible' => const Color(0xFF3F735A),
    'elderly_alone' || 'elderly_only' || 'elderly_child' => colorScheme.error,
    'unpaid' => colorScheme.error,
    'pending' || 'not_recorded' => const Color(0xFF8A7457),
    'active' || 'paid' => colorScheme.primary,
    'remote_paid' ||
    'retired' ||
    'exempt' ||
    'not_required' => colorScheme.secondary,
    _ => colorScheme.primary,
  };
}

Color _ageMetricColor(ColorScheme colorScheme, DashboardFormulaMetric metric) {
  return switch (metric.code) {
    'working_age_15_59_ratio' => const Color(0xFF3F735A),
    'aging_ratio' => const Color(0xFF8D5A35),
    'elderly_65_plus_ratio' => const Color(0xFF7A6A43),
    'oldest_old_ratio' => const Color(0xFF6F4A73),
    _ => colorScheme.primary,
  };
}

String formatCount(int value) {
  return value.toString().replaceAllMapped(
    RegExp(r'(\d)(?=(\d{3})+(?!\d))'),
    (match) => '${match.group(1)},',
  );
}

String formatPercent(int part, int total) {
  if (total <= 0) return '0%';
  final value = part * 100 / total;
  if (value == value.roundToDouble()) return '${value.toStringAsFixed(0)}%';
  return '${value.toStringAsFixed(1)}%';
}

String formatPerMille(int part, int total) {
  if (total <= 0) return '0‰';
  final value = part * 1000 / total;
  if (value == value.roundToDouble()) return '${value.toStringAsFixed(0)}‰';
  return '${value.toStringAsFixed(1)}‰';
}
