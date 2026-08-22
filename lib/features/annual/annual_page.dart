import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/session/package_session.dart';
import '../../application/annual/annual_models.dart';
import '../../application/annual/annual_service.dart';
import '../../application/people/person_models.dart';
import '../../application/people/person_options.dart';
import '../../application/people/people_service.dart';
import '../shared/page_layout/workbench_page_scaffold.dart';
import 'annual_edit_dialog.dart';

const _annualControlHeight = 44.0;
const _annualActionHeight = 40.0;

TextStyle _annualControlTextStyle(BuildContext context) {
  final theme = Theme.of(context);
  return (theme.textTheme.bodyMedium ?? const TextStyle()).copyWith(
    color: theme.colorScheme.onSurface,
    fontSize: 14,
    fontWeight: FontWeight.w600,
    letterSpacing: 0,
  );
}

TextStyle _annualControlHintStyle(BuildContext context) {
  final theme = Theme.of(context);
  return (theme.textTheme.bodyMedium ?? const TextStyle()).copyWith(
    color: theme.colorScheme.onSurfaceVariant,
    fontSize: 14,
    fontWeight: FontWeight.w400,
    letterSpacing: 0,
  );
}

InputDecoration _annualControlDecoration({
  required BuildContext context,
  required String labelText,
  required IconData prefixIcon,
  String? hintText,
  Widget? suffixIcon,
}) {
  return InputDecoration(
    labelText: labelText,
    hintText: hintText,
    hintStyle: hintText == null ? null : _annualControlHintStyle(context),
    isDense: true,
    contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
    prefixIcon: Icon(prefixIcon, size: 20),
    prefixIconConstraints: const BoxConstraints(minWidth: 40, minHeight: 40),
    suffixIcon: suffixIcon,
    suffixIconConstraints: const BoxConstraints(minWidth: 40, minHeight: 40),
  );
}

class AnnualPage extends ConsumerStatefulWidget {
  const AnnualPage({super.key});

  @override
  ConsumerState<AnnualPage> createState() => _AnnualPageState();
}

class _AnnualPageState extends ConsumerState<AnnualPage> {
  late int _year;
  final _keywordController = TextEditingController();
  String? _villageId;
  String? _keyword;
  String? _medicalStatus;
  String? _socialStatus;
  String _securityType = AnnualRecordOptions.defaultSecurityType;
  _AnnualBusinessView _businessView = _AnnualBusinessView.combined;

  @override
  void initState() {
    super.initState();
    _year = DateTime.now().year;
  }

  @override
  void dispose() {
    _keywordController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final writeContext = ref.watch(currentWriteContextProvider);
    final villages = ref.watch(villageOptionsProvider);
    final effectiveMedicalStatus = _businessView == _AnnualBusinessView.social
        ? null
        : _medicalStatus;
    final effectiveSocialStatus = _businessView == _AnnualBusinessView.medical
        ? null
        : _socialStatus;
    final filter = AnnualRecordFilter(
      year: _year,
      villageId: _villageId,
      keyword: _keyword,
      medicalStatus: effectiveMedicalStatus,
      socialStatus: effectiveSocialStatus,
      securityType: _securityType,
    );
    final scopeFilter = AnnualRecordFilter(
      year: _year,
      villageId: _villageId,
      securityType: _securityType,
    );
    final records = ref.watch(annualRecordsProvider(filter));
    final scopeRecords = ref.watch(annualRecordsProvider(scopeFilter));
    final villageScopeLabel = _villageScopeLabel(villages, _villageId);
    final hasActiveFilters =
        _villageId != null ||
        _keyword != null ||
        _medicalStatus != null ||
        _socialStatus != null ||
        _securityType != AnnualRecordOptions.defaultSecurityType ||
        _businessView != _AnnualBusinessView.combined;

    return WorkbenchPageScaffold(
      title: '年度业务',
      description: '集中维护年度医保与社保台账，优先处理缺失和异常记录。',
      icon: Icons.event_repeat_outlined,
      metadata: [
        WorkbenchPageMeta(
          label: '工作年度',
          value: '$_year 年',
          icon: Icons.calendar_month_outlined,
        ),
      ],
      secondaryActions: [
        WorkbenchPageAction.icon(
          onPressed: writeContext == null
              ? null
              : () {
                  ref.invalidate(annualRecordsProvider(filter));
                  if (scopeFilter != filter) {
                    ref.invalidate(annualRecordsProvider(scopeFilter));
                  }
                },
          icon: Icons.refresh_rounded,
          tooltip: '刷新年度记录',
        ),
      ],
      children: [
        if (writeContext == null)
          const _LockedState()
        else ...[
          scopeRecords.when(
            data: (items) => _AnnualProgressPanel(
              year: _year,
              villageScopeLabel: villageScopeLabel,
              securityType: _securityType,
              businessView: _businessView,
              summary: _AnnualSummary.fromRecords(items),
            ),
            loading: () => const _SummaryLoadingState(),
            error: (error, stackTrace) => _InlineError(
              title: '年度进度加载失败',
              error: error,
              onRetry: () => ref.invalidate(annualRecordsProvider(scopeFilter)),
            ),
          ),
          const SizedBox(height: 14),
          _AnnualControlPanel(
            hasActiveFilters: hasActiveFilters,
            onClear: _clearFilters,
            scope: _AnnualScopeBar(
              year: _year,
              villages: villages,
              villageId: _villageId,
              businessView: _businessView,
              onYearChanged: (value) => setState(() => _year = value),
              onVillageChanged: (value) => setState(() => _villageId = value),
              onBusinessViewChanged: _changeBusinessView,
            ),
            filters: _AnnualFilterPanel(
              keywordController: _keywordController,
              medicalStatus: effectiveMedicalStatus,
              socialStatus: effectiveSocialStatus,
              securityType: _securityType,
              businessView: _businessView,
              summary: scopeRecords.valueOrNull == null
                  ? null
                  : _AnnualSummary.fromRecords(scopeRecords.valueOrNull!),
              onSearch: _applyKeyword,
              onMedicalStatusChanged: (value) =>
                  setState(() => _medicalStatus = value),
              onSocialStatusChanged: (value) =>
                  setState(() => _socialStatus = value),
              onSecurityTypeChanged: (value) =>
                  setState(() => _securityType = value),
            ),
          ),
          const SizedBox(height: 18),
          records.when(
            data: (items) => _AnnualRecordList(
              key: ValueKey((filter, _businessView)),
              records: items,
              businessView: _businessView,
              scopeCount: scopeRecords.valueOrNull?.length,
              onEdit: (record) => _openEditDialog(context, record, filter),
            ),
            loading: () => const _RecordsLoadingState(),
            error: (error, stackTrace) => _InlineError(
              title: '年度记录加载失败',
              error: error,
              onRetry: () => ref.invalidate(annualRecordsProvider(filter)),
            ),
          ),
        ],
      ],
    );
  }

  void _applyKeyword() {
    setState(() {
      final keyword = _keywordController.text.trim();
      _keyword = keyword.isEmpty ? null : keyword;
    });
  }

  void _clearFilters() {
    setState(() {
      _villageId = null;
      _keyword = null;
      _medicalStatus = null;
      _socialStatus = null;
      _securityType = AnnualRecordOptions.defaultSecurityType;
      _businessView = _AnnualBusinessView.combined;
      _keywordController.clear();
    });
  }

  void _changeBusinessView(_AnnualBusinessView view) {
    setState(() {
      _businessView = view;
      if (view == _AnnualBusinessView.medical) {
        _socialStatus = null;
        _securityType = AnnualRecordOptions.defaultSecurityType;
      } else if (view == _AnnualBusinessView.social) {
        _medicalStatus = null;
      }
    });
  }

  Future<void> _openEditDialog(
    BuildContext context,
    AnnualPersonRecord record,
    AnnualRecordFilter filter,
  ) async {
    await showDialog<void>(
      context: context,
      builder: (context) => AnnualEditDialog(record: record, filter: filter),
    );
    if (!mounted) return;
    ref.invalidate(
      annualRecordsProvider(
        AnnualRecordFilter(
          year: filter.year,
          villageId: filter.villageId,
          securityType: filter.securityType,
        ),
      ),
    );
  }
}

class _LockedState extends StatelessWidget {
  const _LockedState();

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        border: Border.all(color: colors.outlineVariant),
        borderRadius: BorderRadius.circular(8),
      ),
      child: const Padding(
        padding: EdgeInsets.all(24),
        child: Row(
          children: [
            Icon(Icons.lock_outline_rounded),
            SizedBox(width: 12),
            Expanded(child: Text('请先打开并登录数据包，再维护年度业务。')),
          ],
        ),
      ),
    );
  }
}

class _AnnualControlPanel extends StatelessWidget {
  const _AnnualControlPanel({
    required this.hasActiveFilters,
    required this.onClear,
    required this.scope,
    required this.filters,
  });

  final bool hasActiveFilters;
  final VoidCallback onClear;
  final Widget scope;
  final Widget filters;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.surfaceContainerLowest,
        border: Border.all(color: colors.outlineVariant),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.tune_rounded, size: 21, color: colors.primary),
                const SizedBox(width: 8),
                Text('台账筛选', style: theme.textTheme.titleMedium),
                const Spacer(),
                if (hasActiveFilters)
                  TextButton.icon(
                    onPressed: onClear,
                    icon: const Icon(Icons.filter_alt_off_rounded, size: 18),
                    label: const Text('清除筛选'),
                  ),
              ],
            ),
            const SizedBox(height: 16),
            scope,
            const Divider(height: 28),
            filters,
          ],
        ),
      ),
    );
  }
}

class _AnnualScopeBar extends StatelessWidget {
  const _AnnualScopeBar({
    required this.year,
    required this.villages,
    required this.villageId,
    required this.businessView,
    required this.onYearChanged,
    required this.onVillageChanged,
    required this.onBusinessViewChanged,
  });

  final int year;
  final AsyncValue<List<VillageOption>> villages;
  final String? villageId;
  final _AnnualBusinessView businessView;
  final ValueChanged<int> onYearChanged;
  final ValueChanged<String?> onVillageChanged;
  final ValueChanged<_AnnualBusinessView> onBusinessViewChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final currentYear = DateTime.now().year;
    final years = <int>{
      currentYear + 1,
      currentYear,
      currentYear - 1,
      currentYear - 2,
      currentYear - 3,
      currentYear - 4,
      currentYear - 5,
      year,
    }.toList()..sort((a, b) => b.compareTo(a));

    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = constraints.maxWidth < 760;
        final label = Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.calendar_view_month_outlined,
              size: 19,
              color: colors.primary,
            ),
            const SizedBox(width: 8),
            Text('统计范围', style: theme.textTheme.titleSmall),
          ],
        );
        final businessControl = SizedBox(
          width: compact ? constraints.maxWidth : 220,
          height: _annualControlHeight,
          child: DropdownButtonFormField<_AnnualBusinessView>(
            key: ValueKey('annual-business-${businessView.name}'),
            initialValue: businessView,
            style: _annualControlTextStyle(context),
            icon: const Icon(Icons.arrow_drop_down_rounded, size: 20),
            decoration: _annualControlDecoration(
              context: context,
              labelText: '业务范围',
              prefixIcon: Icons.fact_check_outlined,
            ),
            items: const [
              DropdownMenuItem(
                value: _AnnualBusinessView.combined,
                child: Text('全部'),
              ),
              DropdownMenuItem(
                value: _AnnualBusinessView.medical,
                child: Text('医保'),
              ),
              DropdownMenuItem(
                value: _AnnualBusinessView.social,
                child: Text('社保'),
              ),
            ],
            onChanged: (value) {
              if (value != null) onBusinessViewChanged(value);
            },
          ),
        );
        final yearControl = SizedBox(
          width: compact ? constraints.maxWidth : 220,
          height: _annualControlHeight,
          child: DropdownButtonFormField<int>(
            key: ValueKey('annual-year-$year'),
            initialValue: year,
            style: _annualControlTextStyle(context),
            icon: const Icon(Icons.arrow_drop_down_rounded, size: 20),
            decoration: _annualControlDecoration(
              context: context,
              labelText: '工作年度',
              prefixIcon: Icons.calendar_month_outlined,
            ),
            items: [
              for (final item in years)
                DropdownMenuItem(value: item, child: Text('$item 年')),
            ],
            onChanged: (value) {
              if (value != null) onYearChanged(value);
            },
          ),
        );
        final controls = Wrap(
          spacing: 12,
          runSpacing: 12,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            businessControl,
            yearControl,
            SizedBox(
              width: compact ? constraints.maxWidth : 220,
              height: _annualControlHeight,
              child: villages.when(
                data: (items) => DropdownButtonFormField<String>(
                  key: ValueKey('annual-village-${villageId ?? 'all'}'),
                  initialValue: villageId ?? '',
                  style: _annualControlTextStyle(context),
                  icon: const Icon(Icons.arrow_drop_down_rounded, size: 20),
                  decoration: _annualControlDecoration(
                    context: context,
                    labelText: '行政村范围',
                    prefixIcon: Icons.location_city_outlined,
                  ),
                  items: [
                    const DropdownMenuItem(value: '', child: Text('全镇全部村')),
                    for (final village in items)
                      DropdownMenuItem(
                        value: village.id,
                        child: Text(
                          village.name,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                  ],
                  onChanged: (value) => onVillageChanged(
                    value == null || value.isEmpty ? null : value,
                  ),
                ),
                loading: () => TextField(
                  enabled: false,
                  style: _annualControlTextStyle(context),
                  decoration: _annualControlDecoration(
                    context: context,
                    labelText: '行政村加载中',
                    prefixIcon: Icons.location_city_outlined,
                  ),
                ),
                error: (error, stackTrace) => TextField(
                  enabled: false,
                  style: _annualControlTextStyle(context),
                  decoration: _annualControlDecoration(
                    context: context,
                    labelText: '行政村加载失败',
                    prefixIcon: Icons.error_outline_rounded,
                  ),
                ),
              ),
            ),
          ],
        );

        if (compact) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [label, const SizedBox(height: 10), controls],
          );
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            SizedBox(width: 108, child: label),
            const SizedBox(width: 18),
            Expanded(child: controls),
          ],
        );
      },
    );
  }
}

enum _AnnualBusinessView { combined, medical, social }

class _AnnualSummary {
  const _AnnualSummary({
    required this.total,
    required this.medicalRecorded,
    required this.socialRecorded,
    required this.medicalMissing,
    required this.socialMissing,
    required this.medicalUnpaid,
    required this.socialUnpaid,
    required this.medicalNeedsAttention,
    required this.socialNeedsAttention,
    required this.needsAttention,
  });

  factory _AnnualSummary.fromRecords(List<AnnualPersonRecord> records) {
    var medicalRecorded = 0;
    var socialRecorded = 0;
    var medicalUnpaid = 0;
    var socialUnpaid = 0;
    var medicalNeedsAttention = 0;
    var socialNeedsAttention = 0;
    var needsAttention = 0;
    for (final record in records) {
      final medical = record.medicalRecord;
      final social = record.socialSecurityRecord;
      if (medical != null) medicalRecorded++;
      if (social != null) socialRecorded++;
      if (medical?.status == 'unpaid') medicalUnpaid++;
      if (social?.status == 'unpaid') socialUnpaid++;
      final medicalNeedsReview = _statusNeedsAttention(medical?.status);
      final socialNeedsReview = _statusNeedsAttention(social?.status);
      if (medicalNeedsReview) medicalNeedsAttention++;
      if (socialNeedsReview) socialNeedsAttention++;
      if (medicalNeedsReview || socialNeedsReview) {
        needsAttention++;
      }
    }
    return _AnnualSummary(
      total: records.length,
      medicalRecorded: medicalRecorded,
      socialRecorded: socialRecorded,
      medicalMissing: records.length - medicalRecorded,
      socialMissing: records.length - socialRecorded,
      medicalUnpaid: medicalUnpaid,
      socialUnpaid: socialUnpaid,
      medicalNeedsAttention: medicalNeedsAttention,
      socialNeedsAttention: socialNeedsAttention,
      needsAttention: needsAttention,
    );
  }

  final int total;
  final int medicalRecorded;
  final int socialRecorded;
  final int medicalMissing;
  final int socialMissing;
  final int medicalUnpaid;
  final int socialUnpaid;
  final int medicalNeedsAttention;
  final int socialNeedsAttention;
  final int needsAttention;

  double completionFor(_AnnualBusinessView view) {
    if (total == 0) return 0;
    return switch (view) {
      _AnnualBusinessView.combined =>
        (medicalRecorded + socialRecorded) / (total * 2),
      _AnnualBusinessView.medical => medicalRecorded / total,
      _AnnualBusinessView.social => socialRecorded / total,
    };
  }

  int needsAttentionFor(_AnnualBusinessView view) {
    return switch (view) {
      _AnnualBusinessView.combined => needsAttention,
      _AnnualBusinessView.medical => medicalNeedsAttention,
      _AnnualBusinessView.social => socialNeedsAttention,
    };
  }
}

class _AnnualProgressPanel extends StatelessWidget {
  const _AnnualProgressPanel({
    required this.year,
    required this.villageScopeLabel,
    required this.securityType,
    required this.businessView,
    required this.summary,
  });

  final int year;
  final String villageScopeLabel;
  final String securityType;
  final _AnnualBusinessView businessView;
  final _AnnualSummary summary;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final completion = summary.completionFor(businessView);
    final percentage = (completion * 100).round();

    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.primary,
        borderRadius: BorderRadius.circular(8),
        boxShadow: const [
          BoxShadow(
            color: Color(0x1A14271E),
            blurRadius: 14,
            offset: Offset(0, 5),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final compact = constraints.maxWidth < 760;
            final progress = _CompletionOverview(
              year: year,
              villageScopeLabel: villageScopeLabel,
              securityType: securityType,
              businessView: businessView,
              percentage: percentage,
              completion: completion,
            );
            final metrics = _SummaryMetrics(
              summary: summary,
              businessView: businessView,
            );
            if (compact) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  progress,
                  const SizedBox(height: 20),
                  const Divider(color: Color(0x4DFFFFFF)),
                  const SizedBox(height: 18),
                  metrics,
                ],
              );
            }
            return Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                SizedBox(width: 270, child: progress),
                const SizedBox(width: 28),
                Container(width: 1, height: 86, color: const Color(0x4DFFFFFF)),
                const SizedBox(width: 28),
                Expanded(child: metrics),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _CompletionOverview extends StatelessWidget {
  const _CompletionOverview({
    required this.year,
    required this.villageScopeLabel,
    required this.securityType,
    required this.businessView,
    required this.percentage,
    required this.completion,
  });

  final int year;
  final String villageScopeLabel;
  final String securityType;
  final _AnnualBusinessView businessView;
  final int percentage;
  final double completion;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final title = switch (businessView) {
      _AnnualBusinessView.combined => '$year 年医保与社保录入进度',
      _AnnualBusinessView.medical => '$year 年医保录入进度',
      _AnnualBusinessView.social => '$year 年社保录入进度',
    };
    final scopeText = switch (businessView) {
      _AnnualBusinessView.combined =>
        '范围：$villageScopeLabel · 社保：$securityType',
      _AnnualBusinessView.medical => '范围：$villageScopeLabel',
      _AnnualBusinessView.social => '范围：$villageScopeLabel · 险种：$securityType',
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: textTheme.labelLarge?.copyWith(color: const Color(0xFFD7E8DE)),
        ),
        const SizedBox(height: 5),
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Text(
              '$percentage',
              style: textTheme.headlineLarge?.copyWith(
                color: Colors.white,
                fontWeight: FontWeight.w800,
              ),
            ),
            Padding(
              padding: const EdgeInsets.only(bottom: 4, left: 3),
              child: Text(
                '% 已录入',
                style: textTheme.bodyMedium?.copyWith(color: Colors.white),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        ClipRRect(
          borderRadius: BorderRadius.circular(3),
          child: LinearProgressIndicator(
            value: completion,
            minHeight: 7,
            backgroundColor: const Color(0x4DFFFFFF),
            valueColor: const AlwaysStoppedAnimation(Color(0xFF9ED6B5)),
          ),
        ),
        const SizedBox(height: 9),
        Text(
          scopeText,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: textTheme.bodySmall?.copyWith(color: const Color(0xFFD7E8DE)),
        ),
      ],
    );
  }
}

class _SummaryMetrics extends StatelessWidget {
  const _SummaryMetrics({required this.summary, required this.businessView});

  final _AnnualSummary summary;
  final _AnnualBusinessView businessView;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final itemWidth = constraints.maxWidth < 520
            ? (constraints.maxWidth - 12) / 2
            : (constraints.maxWidth - 36) / 4;
        final metrics = switch (businessView) {
          _AnnualBusinessView.combined => [
            _SummaryMetricData('${summary.total}', '范围人口'),
            _SummaryMetricData('${summary.medicalRecorded}', '医保已录入'),
            _SummaryMetricData('${summary.socialRecorded}', '当前社保已录入'),
            _SummaryMetricData(
              '${summary.needsAttention}',
              '需要优先核对',
              emphasized: summary.needsAttention > 0,
            ),
          ],
          _AnnualBusinessView.medical => [
            _SummaryMetricData('${summary.total}', '范围人口'),
            _SummaryMetricData('${summary.medicalRecorded}', '医保已录入'),
            _SummaryMetricData('${summary.medicalMissing}', '医保待补录'),
            _SummaryMetricData(
              '${summary.medicalNeedsAttention}',
              '医保需要核对',
              emphasized: summary.medicalNeedsAttention > 0,
            ),
          ],
          _AnnualBusinessView.social => [
            _SummaryMetricData('${summary.total}', '范围人口'),
            _SummaryMetricData('${summary.socialRecorded}', '社保已录入'),
            _SummaryMetricData('${summary.socialMissing}', '社保待补录'),
            _SummaryMetricData(
              '${summary.socialNeedsAttention}',
              '社保需要核对',
              emphasized: summary.socialNeedsAttention > 0,
            ),
          ],
        };
        return Wrap(
          spacing: 12,
          runSpacing: 16,
          children: [
            for (final metric in metrics)
              _SummaryMetric(
                width: itemWidth,
                value: metric.value,
                label: metric.label,
                emphasized: metric.emphasized,
              ),
          ],
        );
      },
    );
  }
}

class _SummaryMetricData {
  const _SummaryMetricData(this.value, this.label, {this.emphasized = false});

  final String value;
  final String label;
  final bool emphasized;
}

class _SummaryMetric extends StatelessWidget {
  const _SummaryMetric({
    required this.width,
    required this.value,
    required this.label,
    this.emphasized = false,
  });

  final double width;
  final String value;
  final String label;
  final bool emphasized;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return SizedBox(
      width: width,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            value,
            style: textTheme.headlineSmall?.copyWith(
              color: emphasized ? const Color(0xFFFFD48A) : Colors.white,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: textTheme.bodySmall?.copyWith(
              color: const Color(0xFFD7E8DE),
            ),
          ),
        ],
      ),
    );
  }
}

class _AnnualFilterPanel extends StatelessWidget {
  const _AnnualFilterPanel({
    required this.keywordController,
    required this.medicalStatus,
    required this.socialStatus,
    required this.securityType,
    required this.businessView,
    required this.summary,
    required this.onSearch,
    required this.onMedicalStatusChanged,
    required this.onSocialStatusChanged,
    required this.onSecurityTypeChanged,
  });

  final TextEditingController keywordController;
  final String? medicalStatus;
  final String? socialStatus;
  final String securityType;
  final _AnnualBusinessView businessView;
  final _AnnualSummary? summary;
  final VoidCallback onSearch;
  final ValueChanged<String?> onMedicalStatusChanged;
  final ValueChanged<String?> onSocialStatusChanged;
  final ValueChanged<String> onSecurityTypeChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final showMedical = businessView != _AnnualBusinessView.social;
    final showSocial = businessView != _AnnualBusinessView.medical;

    final medicalFilters = _AnnualBusinessFilterRow(
      title: '医保快捷',
      icon: Icons.health_and_safety_outlined,
      accent: colors.primary,
      children: [
        _QuickFilterChip(
          label: '全部',
          selected: medicalStatus == null,
          onSelected: () => onMedicalStatusChanged(null),
        ),
        _QuickFilterChip(
          label: '待补录',
          count: summary?.medicalMissing,
          selected: medicalStatus == 'not_recorded',
          attention: (summary?.medicalMissing ?? 0) > 0,
          onSelected: () => onMedicalStatusChanged('not_recorded'),
        ),
        _QuickFilterChip(
          label: '未缴',
          count: summary?.medicalUnpaid,
          selected: medicalStatus == 'unpaid',
          attention: (summary?.medicalUnpaid ?? 0) > 0,
          onSelected: () => onMedicalStatusChanged('unpaid'),
        ),
      ],
    );

    final socialFilters = _AnnualBusinessFilterRow(
      title: '社保快捷',
      icon: Icons.account_balance_outlined,
      accent: colors.secondary,
      children: [
        _QuickFilterChip(
          label: '全部',
          selected: socialStatus == null,
          onSelected: () => onSocialStatusChanged(null),
        ),
        _QuickFilterChip(
          label: '待补录',
          count: summary?.socialMissing,
          selected: socialStatus == 'not_recorded',
          attention: (summary?.socialMissing ?? 0) > 0,
          onSelected: () => onSocialStatusChanged('not_recorded'),
        ),
        _QuickFilterChip(
          label: '未缴',
          count: summary?.socialUnpaid,
          selected: socialStatus == 'unpaid',
          attention: (summary?.socialUnpaid ?? 0) > 0,
          onSelected: () => onSocialStatusChanged('unpaid'),
        ),
      ],
    );

    final preciseFilters = _AnnualBusinessFilterRow(
      title: '精确筛选',
      icon: Icons.manage_search_outlined,
      accent: colors.primary,
      children: [
        if (showMedical)
          SizedBox(
            width: 260,
            height: _annualControlHeight,
            child: DropdownButtonFormField<String>(
              key: ValueKey('annual-medical-${medicalStatus ?? 'all'}'),
              initialValue: medicalStatus ?? '',
              style: _annualControlTextStyle(context),
              icon: const Icon(Icons.arrow_drop_down_rounded, size: 20),
              decoration: _annualControlDecoration(
                context: context,
                labelText: '医保状态',
                prefixIcon: Icons.shield_outlined,
              ),
              items: _statusFilterItems(AnnualRecordOptions.medicalStatuses),
              onChanged: (value) => onMedicalStatusChanged(
                value == null || value.isEmpty ? null : value,
              ),
            ),
          ),
        if (showSocial)
          SizedBox(
            width: 270,
            height: _annualControlHeight,
            child: DropdownButtonFormField<String>(
              key: ValueKey('annual-security-type-$securityType'),
              initialValue: securityType,
              style: _annualControlTextStyle(context),
              icon: const Icon(Icons.arrow_drop_down_rounded, size: 20),
              decoration: _annualControlDecoration(
                context: context,
                labelText: '社保险种',
                prefixIcon: Icons.account_balance_outlined,
              ),
              items: [
                for (final item in AnnualRecordOptions.securityTypes)
                  DropdownMenuItem(
                    value: item,
                    child: Text(item, overflow: TextOverflow.ellipsis),
                  ),
              ],
              onChanged: (value) {
                if (value != null) onSecurityTypeChanged(value);
              },
            ),
          ),
        if (showSocial)
          SizedBox(
            width: 260,
            height: _annualControlHeight,
            child: DropdownButtonFormField<String>(
              key: ValueKey('annual-social-${socialStatus ?? 'all'}'),
              initialValue: socialStatus ?? '',
              style: _annualControlTextStyle(context),
              icon: const Icon(Icons.arrow_drop_down_rounded, size: 20),
              decoration: _annualControlDecoration(
                context: context,
                labelText: '社保状态',
                prefixIcon: Icons.account_balance_wallet_outlined,
              ),
              items: _statusFilterItems(AnnualRecordOptions.socialStatuses),
              onChanged: (value) => onSocialStatusChanged(
                value == null || value.isEmpty ? null : value,
              ),
            ),
          ),
      ],
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AnimatedSize(
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOutCubic,
          alignment: Alignment.topLeft,
          child: Column(
            children: [
              if (showMedical) medicalFilters,
              if (showMedical && showSocial) const SizedBox(height: 14),
              if (showSocial) socialFilters,
            ],
          ),
        ),
        const Divider(height: 28),
        preciseFilters,
        const SizedBox(height: 16),
        LayoutBuilder(
          builder: (context, constraints) {
            final compact = constraints.maxWidth < 780;
            final label = Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.person_search_outlined,
                  size: 19,
                  color: colors.primary,
                ),
                const SizedBox(width: 8),
                Text('人员查询', style: theme.textTheme.titleSmall),
              ],
            );
            final search = SizedBox(
              width: compact ? constraints.maxWidth : 360,
              height: _annualControlHeight,
              child: TextField(
                controller: keywordController,
                style: _annualControlTextStyle(context),
                decoration: _annualControlDecoration(
                  context: context,
                  labelText: '查找人员',
                  hintText: '输入姓名或身份证号',
                  prefixIcon: Icons.search_rounded,
                  suffixIcon: keywordController.text.isEmpty
                      ? null
                      : IconButton(
                          tooltip: '清空关键词',
                          style: IconButton.styleFrom(
                            minimumSize: const Size.square(40),
                            maximumSize: const Size.square(40),
                            padding: EdgeInsets.zero,
                          ),
                          onPressed: () {
                            keywordController.clear();
                            onSearch();
                          },
                          icon: const Icon(Icons.close_rounded, size: 18),
                        ),
                ),
                textInputAction: TextInputAction.search,
                onSubmitted: (_) => onSearch(),
              ),
            );
            final actions = Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                SizedBox(
                  width: 104,
                  height: _annualActionHeight,
                  child: FilledButton.icon(
                    onPressed: onSearch,
                    style: FilledButton.styleFrom(
                      fixedSize: const Size(104, _annualActionHeight),
                      minimumSize: const Size(104, _annualActionHeight),
                      maximumSize: const Size(104, _annualActionHeight),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                      textStyle: _annualControlTextStyle(context),
                    ),
                    icon: const Icon(Icons.search_rounded, size: 18),
                    label: const Text('查询'),
                  ),
                ),
              ],
            );
            if (compact) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  label,
                  const SizedBox(height: 10),
                  search,
                  const SizedBox(height: 10),
                  actions,
                ],
              );
            }
            return Row(
              children: [
                SizedBox(width: 108, child: label),
                const SizedBox(width: 18),
                search,
                const SizedBox(width: 10),
                actions,
              ],
            );
          },
        ),
      ],
    );
  }
}

class _AnnualBusinessFilterRow extends StatelessWidget {
  const _AnnualBusinessFilterRow({
    required this.title,
    required this.icon,
    required this.accent,
    required this.children,
  });

  final String title;
  final IconData icon;
  final Color accent;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final label = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 19, color: accent),
        const SizedBox(width: 8),
        Text(title, style: theme.textTheme.titleSmall?.copyWith(color: accent)),
      ],
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = constraints.maxWidth < 760;
        final controls = LayoutBuilder(
          builder: (context, controlConstraints) => Wrap(
            spacing: 8,
            runSpacing: 10,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              for (final child in children)
                ConstrainedBox(
                  constraints: BoxConstraints(
                    maxWidth: controlConstraints.maxWidth,
                  ),
                  child: child,
                ),
            ],
          ),
        );
        if (compact) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [label, const SizedBox(height: 10), controls],
          );
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(width: 108, child: label),
            const SizedBox(width: 18),
            Expanded(child: controls),
          ],
        );
      },
    );
  }
}

class _QuickFilterChip extends StatelessWidget {
  const _QuickFilterChip({
    required this.label,
    required this.selected,
    required this.onSelected,
    this.count,
    this.attention = false,
  });

  final String label;
  final int? count;
  final bool selected;
  final bool attention;
  final VoidCallback onSelected;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return FilterChip(
      selected: selected,
      showCheckmark: selected,
      labelStyle: _annualControlTextStyle(context),
      avatar: !selected && attention
          ? Icon(Icons.circle, size: 7, color: colors.error)
          : null,
      label: Text(count == null ? label : '$label  $count'),
      onSelected: (_) => onSelected(),
    );
  }
}

List<DropdownMenuItem<String>> _statusFilterItems(List<String> statuses) {
  return [
    const DropdownMenuItem(value: '', child: Text('全部状态')),
    const DropdownMenuItem(value: 'not_recorded', child: Text('未录入')),
    for (final status in statuses)
      DropdownMenuItem(
        value: status,
        child: Text(AnnualRecordOptions.statusLabel(status)),
      ),
  ];
}

class _AnnualRecordList extends StatefulWidget {
  const _AnnualRecordList({
    super.key,
    required this.records,
    required this.businessView,
    required this.scopeCount,
    required this.onEdit,
  });

  final List<AnnualPersonRecord> records;
  final _AnnualBusinessView businessView;
  final int? scopeCount;
  final ValueChanged<AnnualPersonRecord> onEdit;

  @override
  State<_AnnualRecordList> createState() => _AnnualRecordListState();
}

class _AnnualRecordListState extends State<_AnnualRecordList> {
  static const _pageSize = 20;
  int _page = 0;

  int get _pageCount =>
      widget.records.isEmpty ? 1 : (widget.records.length / _pageSize).ceil();

  List<AnnualPersonRecord> get _visibleRecords {
    final start = _page * _pageSize;
    if (start >= widget.records.length) return const [];
    final end = (start + _pageSize).clamp(0, widget.records.length);
    return widget.records.sublist(start, end);
  }

  @override
  void didUpdateWidget(covariant _AnnualRecordList oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.records.length != widget.records.length &&
        _page >= _pageCount) {
      _page = _pageCount - 1;
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final scopeCount = widget.scopeCount;
    final ledgerTitle = switch (widget.businessView) {
      _AnnualBusinessView.combined => '人员年度台账',
      _AnnualBusinessView.medical => '医保年度台账',
      _AnnualBusinessView.social => '社保年度台账',
    };
    final needsAttention = widget.records
        .where((record) => _recordNeedsAttention(record, widget.businessView))
        .length;
    final completed = widget.records.length - needsAttention;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(ledgerTitle, style: theme.textTheme.titleMedium),
                  const SizedBox(height: 3),
                  Text(
                    scopeCount == null || scopeCount == widget.records.length
                        ? '共 ${widget.records.length} 人'
                        : '筛选到 ${widget.records.length} 人 · 范围内 $scopeCount 人',
                    style: theme.textTheme.bodySmall,
                  ),
                ],
              ),
            ),
            Wrap(
              spacing: 16,
              runSpacing: 6,
              children: [
                _LedgerMetric(
                  icon: Icons.task_alt_rounded,
                  color: colors.primary,
                  label: '已完善',
                  value: completed,
                ),
                _LedgerMetric(
                  icon: Icons.error_outline_rounded,
                  color: needsAttention > 0
                      ? colors.error
                      : colors.onSurfaceVariant,
                  label: '待处理',
                  value: needsAttention,
                ),
              ],
            ),
          ],
        ),
        const SizedBox(height: 10),
        if (widget.records.isEmpty)
          const _EmptyRecordsState()
        else
          DecoratedBox(
            decoration: BoxDecoration(
              color: colors.surfaceContainerLowest,
              border: Border.all(color: colors.outlineVariant),
              borderRadius: BorderRadius.circular(8),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(7),
              child: LayoutBuilder(
                builder: (context, constraints) {
                  if (constraints.maxWidth < 760) {
                    return _MobileRecordList(
                      records: _visibleRecords,
                      businessView: widget.businessView,
                      onEdit: widget.onEdit,
                    );
                  }
                  return _DesktopRecordTable(
                    records: _visibleRecords,
                    businessView: widget.businessView,
                    onEdit: widget.onEdit,
                  );
                },
              ),
            ),
          ),
        if (widget.records.isNotEmpty) ...[
          const SizedBox(height: 10),
          _PaginationBar(
            page: _page,
            pageCount: _pageCount,
            total: widget.records.length,
            pageSize: _pageSize,
            onPrevious: _page == 0 ? null : () => setState(() => _page--),
            onNext: _page >= _pageCount - 1
                ? null
                : () => setState(() => _page++),
          ),
        ],
      ],
    );
  }
}

class _LedgerMetric extends StatelessWidget {
  const _LedgerMetric({
    required this.icon,
    required this.color,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final Color color;
  final String label;
  final int value;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 16, color: color),
        const SizedBox(width: 6),
        Text(
          '$label $value',
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
            color: color,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }
}

class _DesktopRecordTable extends StatelessWidget {
  const _DesktopRecordTable({
    required this.records,
    required this.businessView,
    required this.onEdit,
  });

  final List<AnnualPersonRecord> records;
  final _AnnualBusinessView businessView;
  final ValueChanged<AnnualPersonRecord> onEdit;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return LayoutBuilder(
      builder: (context, constraints) {
        const horizontalMargin = 18.0;
        const columnSpacing = 20.0;
        final widths = _recordTableWidths(
          availableWidth: constraints.maxWidth,
          businessView: businessView,
          horizontalMargin: horizontalMargin,
          columnSpacing: columnSpacing,
        );
        return SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: SizedBox(
            width: widths.table,
            child: DataTable(
              horizontalMargin: horizontalMargin,
              columnSpacing: columnSpacing,
              headingRowHeight: 44,
              dataRowMinHeight: 64,
              dataRowMaxHeight: 72,
              columns: [
                DataColumn(
                  label: SizedBox(
                    width: widths.person,
                    child: const Text('人员信息'),
                  ),
                ),
                DataColumn(
                  label: SizedBox(
                    width: widths.scope,
                    child: const Text('归属 / 当前状态'),
                  ),
                ),
                if (businessView != _AnnualBusinessView.social)
                  DataColumn(
                    label: SizedBox(
                      width: widths.medical,
                      child: const Text('医保情况'),
                    ),
                  ),
                if (businessView != _AnnualBusinessView.medical)
                  DataColumn(
                    label: SizedBox(
                      width: widths.social,
                      child: const Text('社保情况'),
                    ),
                  ),
                DataColumn(
                  label: SizedBox(
                    width: widths.update,
                    child: const Text('更新情况'),
                  ),
                ),
                DataColumn(
                  label: SizedBox(
                    width: widths.action,
                    child: const Center(child: Text('操作')),
                  ),
                ),
              ],
              rows: [
                for (final record in records)
                  DataRow(
                    cells: [
                      DataCell(_PersonIdentity(record: record)),
                      DataCell(_PersonScopeCell(record: record)),
                      if (businessView != _AnnualBusinessView.social)
                        DataCell(
                          _RecordStatus(
                            status: record.medicalRecord?.status,
                            detail: _medicalDetail(record.medicalRecord),
                          ),
                        ),
                      if (businessView != _AnnualBusinessView.medical)
                        DataCell(
                          _RecordStatus(
                            status: record.socialSecurityRecord?.status,
                            detail: _socialDetail(record.socialSecurityRecord),
                          ),
                        ),
                      DataCell(
                        _RecentUpdateCell(
                          record: record,
                          businessView: businessView,
                        ),
                      ),
                      DataCell(
                        SizedBox(
                          width: widths.action,
                          child: Center(
                            child: IconButton(
                              tooltip: '维护年度业务',
                              onPressed: () => onEdit(record),
                              style: IconButton.styleFrom(
                                foregroundColor: colors.primary,
                                minimumSize: const Size.square(36),
                                maximumSize: const Size.square(36),
                              ),
                              icon: const Icon(Icons.edit_outlined, size: 19),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}

({
  double table,
  double person,
  double scope,
  double medical,
  double social,
  double update,
  double action,
})
_recordTableWidths({
  required double availableWidth,
  required _AnnualBusinessView businessView,
  required double horizontalMargin,
  required double columnSpacing,
}) {
  const person = 190.0;
  const scope = 130.0;
  const medical = 145.0;
  const social = 145.0;
  const update = 150.0;
  const action = 48.0;
  final medicalVisible = businessView != _AnnualBusinessView.social;
  final socialVisible = businessView != _AnnualBusinessView.medical;
  final columnCount = 4 + (medicalVisible ? 1 : 0) + (socialVisible ? 1 : 0);
  final baseContentWidth =
      person +
      scope +
      (medicalVisible ? medical : 0) +
      (socialVisible ? social : 0) +
      update +
      action;
  final tableChromeWidth =
      horizontalMargin * 2 + columnSpacing * (columnCount - 1);
  final minimumTableWidth = baseContentWidth + tableChromeWidth;
  final extraWidth = availableWidth > minimumTableWidth
      ? availableWidth - minimumTableWidth
      : 0.0;
  final flexibleWeight =
      1.35 + 0.9 + (medicalVisible ? 1.0 : 0) + (socialVisible ? 1.0 : 0) + 1.0;

  double expanded(double base, double weight) {
    return base + extraWidth * weight / flexibleWeight;
  }

  return (
    table: availableWidth > minimumTableWidth
        ? availableWidth
        : minimumTableWidth,
    person: expanded(person, 1.35),
    scope: expanded(scope, 0.9),
    medical: medicalVisible ? expanded(medical, 1.0) : 0,
    social: socialVisible ? expanded(social, 1.0) : 0,
    update: expanded(update, 1.0),
    action: action,
  );
}

class _MobileRecordList extends StatelessWidget {
  const _MobileRecordList({
    required this.records,
    required this.businessView,
    required this.onEdit,
  });

  final List<AnnualPersonRecord> records;
  final _AnnualBusinessView businessView;
  final ValueChanged<AnnualPersonRecord> onEdit;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Column(
      children: [
        for (var index = 0; index < records.length; index++) ...[
          _MobileRecordTile(
            record: records[index],
            businessView: businessView,
            onEdit: onEdit,
          ),
          if (index < records.length - 1) Divider(color: colors.outlineVariant),
        ],
      ],
    );
  }
}

class _MobileRecordTile extends StatelessWidget {
  const _MobileRecordTile({
    required this.record,
    required this.businessView,
    required this.onEdit,
  });

  final AnnualPersonRecord record;
  final _AnnualBusinessView businessView;
  final ValueChanged<AnnualPersonRecord> onEdit;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 14, 10, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: _PersonIdentity(record: record)),
              IconButton(
                tooltip: '维护年度业务',
                onPressed: () => onEdit(record),
                style: IconButton.styleFrom(
                  foregroundColor: colors.primary,
                  minimumSize: const Size.square(36),
                  maximumSize: const Size.square(36),
                ),
                icon: const Icon(Icons.edit_outlined, size: 19),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            '${record.villageName} · 当前状态：${PersonOptions.populationStatusLabel(record.populationStatus)}',
            style: theme.textTheme.bodySmall,
          ),
          const SizedBox(height: 12),
          if (businessView == _AnnualBusinessView.combined)
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: _MobileStatusBlock(
                    label: '医保',
                    status: record.medicalRecord?.status,
                    detail: _medicalDetail(record.medicalRecord),
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: _MobileStatusBlock(
                    label: '社保',
                    status: record.socialSecurityRecord?.status,
                    detail: _socialDetail(record.socialSecurityRecord),
                  ),
                ),
              ],
            )
          else if (businessView == _AnnualBusinessView.medical)
            _MobileStatusBlock(
              label: '医保',
              status: record.medicalRecord?.status,
              detail: _medicalDetail(record.medicalRecord),
            )
          else
            _MobileStatusBlock(
              label: '社保',
              status: record.socialSecurityRecord?.status,
              detail: _socialDetail(record.socialSecurityRecord),
            ),
          const SizedBox(height: 10),
          _RecentUpdateCell(record: record, businessView: businessView),
        ],
      ),
    );
  }
}

class _MobileStatusBlock extends StatelessWidget {
  const _MobileStatusBlock({
    required this.label,
    required this.status,
    required this.detail,
  });

  final String label;
  final String? status;
  final String? detail;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: Theme.of(context).textTheme.bodySmall),
        const SizedBox(height: 4),
        _RecordStatus(status: status, detail: detail),
      ],
    );
  }
}

class _PersonIdentity extends StatelessWidget {
  const _PersonIdentity({required this.record});

  final AnnualPersonRecord record;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Row(
      children: [
        CircleAvatar(
          radius: 17,
          backgroundColor: colors.primaryContainer,
          foregroundColor: colors.onPrimaryContainer,
          child: Text(
            record.personName.isEmpty
                ? '?'
                : record.personName.characters.first,
            style: theme.textTheme.labelLarge,
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                record.personName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                '${record.gender} · ${_maskedIdCard(record.idCardNo)}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall,
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _PersonScopeCell extends StatelessWidget {
  const _PersonScopeCell({required this.record});

  final AnnualPersonRecord record;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final status = PersonOptions.populationStatusLabel(record.populationStatus);
    final color = _populationStatusColor(
      theme.colorScheme,
      record.populationStatus,
    );
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          record.villageName,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: theme.textTheme.bodyMedium?.copyWith(
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          status,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: theme.textTheme.bodySmall?.copyWith(color: color),
        ),
      ],
    );
  }
}

class _RecentUpdateCell extends StatelessWidget {
  const _RecentUpdateCell({required this.record, required this.businessView});

  final AnnualPersonRecord record;
  final _AnnualBusinessView businessView;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final info = _latestUpdateInfo(record, businessView);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          info.label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: theme.textTheme.bodyMedium?.copyWith(
            color: info.hasUpdate
                ? theme.colorScheme.onSurface
                : theme.colorScheme.onSurfaceVariant,
            fontWeight: info.hasUpdate ? FontWeight.w600 : FontWeight.w400,
          ),
        ),
        if (info.detail != null) ...[
          const SizedBox(height: 3),
          Text(
            info.detail!,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.bodySmall,
          ),
        ],
      ],
    );
  }
}

class _RecordStatus extends StatelessWidget {
  const _RecordStatus({required this.status, this.detail});

  final String? status;
  final String? detail;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = _statusColor(theme.colorScheme, status);
    final attentionIcon = _statusAttentionIcon(status);
    final suppliedDetail = detail?.trim();
    final displayDetail = suppliedDetail?.isNotEmpty ?? false
        ? suppliedDetail
        : switch (status) {
            null || 'not_recorded' => '本年度尚未维护',
            'unpaid' => '需跟进处理',
            'pending' => '待核对确认',
            _ => null,
          };
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (attentionIcon != null) ...[
              Icon(attentionIcon, size: 17, color: color),
              const SizedBox(width: 6),
            ],
            Flexible(
              child: Text(
                AnnualRecordOptions.statusLabel(status),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: color,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
        if (displayDetail != null) ...[
          const SizedBox(height: 3),
          Text(
            displayDetail,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.bodySmall,
          ),
        ],
      ],
    );
  }
}

class _PaginationBar extends StatelessWidget {
  const _PaginationBar({
    required this.page,
    required this.pageCount,
    required this.total,
    required this.pageSize,
    required this.onPrevious,
    required this.onNext,
  });

  final int page;
  final int pageCount;
  final int total;
  final int pageSize;
  final VoidCallback? onPrevious;
  final VoidCallback? onNext;

  @override
  Widget build(BuildContext context) {
    final start = page * pageSize + 1;
    final end = ((page + 1) * pageSize).clamp(0, total);
    return Row(
      mainAxisAlignment: MainAxisAlignment.end,
      children: [
        Flexible(
          child: Text(
            '$start-$end / $total  ·  第 ${page + 1} / $pageCount 页',
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ),
        const SizedBox(width: 8),
        IconButton.outlined(
          tooltip: '上一页',
          onPressed: onPrevious,
          icon: const Icon(Icons.chevron_left_rounded),
        ),
        const SizedBox(width: 6),
        IconButton.outlined(
          tooltip: '下一页',
          onPressed: onNext,
          icon: const Icon(Icons.chevron_right_rounded),
        ),
      ],
    );
  }
}

class _EmptyRecordsState extends StatelessWidget {
  const _EmptyRecordsState();

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.surfaceContainerLowest,
        border: Border.all(color: colors.outlineVariant),
        borderRadius: BorderRadius.circular(8),
      ),
      child: const Padding(
        padding: EdgeInsets.symmetric(horizontal: 20, vertical: 30),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.person_search_outlined),
            SizedBox(width: 10),
            Flexible(child: Text('没有符合当前条件的人员记录')),
          ],
        ),
      ),
    );
  }
}

class _SummaryLoadingState extends StatelessWidget {
  const _SummaryLoadingState();

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      height: 148,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: colors.primary,
        borderRadius: BorderRadius.circular(8),
      ),
      child: const SizedBox.square(
        dimension: 26,
        child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white),
      ),
    );
  }
}

class _RecordsLoadingState extends StatelessWidget {
  const _RecordsLoadingState();

  @override
  Widget build(BuildContext context) {
    return const Padding(
      padding: EdgeInsets.symmetric(vertical: 44),
      child: Center(child: CircularProgressIndicator()),
    );
  }
}

class _InlineError extends StatelessWidget {
  const _InlineError({
    required this.title,
    required this.error,
    required this.onRetry,
  });

  final String title;
  final Object error;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.errorContainer,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            Icon(Icons.error_outline_rounded, color: colors.error),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: Theme.of(context).textTheme.titleSmall),
                  const SizedBox(height: 2),
                  Text('$error', maxLines: 2, overflow: TextOverflow.ellipsis),
                ],
              ),
            ),
            IconButton(
              tooltip: '重试',
              onPressed: onRetry,
              icon: const Icon(Icons.refresh_rounded),
            ),
          ],
        ),
      ),
    );
  }
}

String _villageScopeLabel(
  AsyncValue<List<VillageOption>> villages,
  String? villageId,
) {
  if (villageId == null) return '全镇全部村';
  final items = villages.valueOrNull;
  if (items != null) {
    for (final village in items) {
      if (village.id == villageId) return village.name;
    }
  }
  return '所选行政村';
}

Color _statusColor(ColorScheme colors, String? status) {
  return switch (status) {
    'paid' || 'active' => colors.primary,
    'unpaid' => colors.error,
    'pending' || null || 'not_recorded' => const Color(0xFF9A6515),
    'exempt' || 'remote_paid' || 'retired' => colors.secondary,
    'not_required' => colors.onSurfaceVariant,
    _ => colors.onSurfaceVariant,
  };
}

IconData? _statusAttentionIcon(String? status) {
  return switch (status) {
    'unpaid' => Icons.error_outline_rounded,
    'pending' => Icons.schedule_rounded,
    null || 'not_recorded' => Icons.warning_amber_rounded,
    _ => null,
  };
}

bool _statusNeedsAttention(String? status) {
  return status == null ||
      status == 'not_recorded' ||
      status == 'pending' ||
      status == 'unpaid';
}

bool _recordNeedsAttention(
  AnnualPersonRecord record,
  _AnnualBusinessView businessView,
) {
  final medicalNeedsAttention = _statusNeedsAttention(
    record.medicalRecord?.status,
  );
  final socialNeedsAttention = _statusNeedsAttention(
    record.socialSecurityRecord?.status,
  );
  return switch (businessView) {
    _AnnualBusinessView.combined =>
      medicalNeedsAttention || socialNeedsAttention,
    _AnnualBusinessView.medical => medicalNeedsAttention,
    _AnnualBusinessView.social => socialNeedsAttention,
  };
}

Color _populationStatusColor(ColorScheme colors, String status) {
  return switch (PersonOptions.normalizePopulationStatus(status)) {
    'normal' => colors.primary,
    '迁入' || '暂住' => colors.secondary,
    '迁出' || '失联' => const Color(0xFF9A6515),
    '死亡' || '注销' => colors.onSurfaceVariant,
    _ => colors.error,
  };
}

String? _medicalDetail(MedicalRecord? record) {
  if (record == null) return null;
  if (record.amountCents != null) return '¥${_formatCents(record.amountCents)}';
  if (record.paymentPlace?.trim().isNotEmpty ?? false) {
    return record.paymentPlace!.trim();
  }
  return null;
}

String? _socialDetail(SocialSecurityRecord? record) {
  if (record == null) return null;
  if (record.paymentPlace?.trim().isNotEmpty ?? false) {
    return record.paymentPlace!.trim();
  }
  if (record.paymentSource?.trim().isNotEmpty ?? false) {
    return record.paymentSource!.trim();
  }
  return null;
}

String _maskedIdCard(String? value) {
  if (value == null || value.trim().isEmpty) return '未登记证件';
  final text = value.trim();
  if (text.length <= 8) return text;
  return '${text.substring(0, 3)}****${text.substring(text.length - 4)}';
}

({String label, String? detail, bool hasUpdate}) _latestUpdateInfo(
  AnnualPersonRecord record,
  _AnnualBusinessView businessView,
) {
  final updates = <({DateTime updatedAt, String source})>[
    if (businessView != _AnnualBusinessView.social &&
        record.medicalRecord != null)
      (updatedAt: record.medicalRecord!.updatedAt, source: '医保更新'),
    if (businessView != _AnnualBusinessView.medical &&
        record.socialSecurityRecord != null)
      (updatedAt: record.socialSecurityRecord!.updatedAt, source: '社保更新'),
  ];
  if (updates.isEmpty) {
    return (label: '暂无更新', detail: '本年度尚未维护', hasUpdate: false);
  }
  updates.sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
  final latest = updates.first;
  final value = latest.updatedAt.toLocal();
  final month = value.month.toString().padLeft(2, '0');
  final day = value.day.toString().padLeft(2, '0');
  final hour = value.hour.toString().padLeft(2, '0');
  final minute = value.minute.toString().padLeft(2, '0');
  return (
    label: '${value.year}-$month-$day $hour:$minute',
    detail: businessView == _AnnualBusinessView.combined
        ? latest.source
        : '业务记录',
    hasUpdate: true,
  );
}

String _formatCents(int? cents) {
  if (cents == null) return '-';
  final yuan = cents ~/ 100;
  final fen = (cents % 100).toString().padLeft(2, '0');
  return fen == '00' ? '$yuan' : '$yuan.$fen';
}
