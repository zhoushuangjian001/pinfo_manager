import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/session/package_session.dart';
import '../../application/households/household_models.dart';
import '../../application/households/household_service.dart';
import '../../application/people/person_models.dart';
import '../../application/people/people_service.dart';
import '../shared/page_layout/workbench_page_scaffold.dart';
import 'household_ui.dart';

class HouseholdsPage extends ConsumerStatefulWidget {
  const HouseholdsPage({super.key});

  @override
  ConsumerState<HouseholdsPage> createState() => _HouseholdsPageState();
}

class _HouseholdsPageState extends ConsumerState<HouseholdsPage> {
  final _keywordController = TextEditingController();
  final _resultKey = GlobalKey();

  String? _villageId;
  bool? _hasHead;
  var _pageSize = 10;
  var _page = 1;
  var _pageCursors = <HouseholdListCursor?>[null];
  HouseholdListQuery _appliedFilters = const HouseholdListQuery();

  HouseholdListQuery get _query => HouseholdListQuery(
    keyword: _appliedFilters.keyword,
    villageId: _appliedFilters.villageId,
    hasHead: _appliedFilters.hasHead,
    cursor: _pageCursors[_page - 1],
    page: _page,
    pageSize: _pageSize,
  );

  @override
  void dispose() {
    _keywordController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final writeContext = ref.watch(currentWriteContextProvider);
    final villages = ref.watch(villageOptionsProvider);
    final query = _query;
    final households = ref.watch(householdSearchProvider(query));
    final result = households.valueOrNull;
    final resultItems = result?.items ?? const <HouseholdSummary>[];
    final withoutHead = result == null
        ? null
        : resultItems.where((household) => household.headName == null).length;
    final emptyHouseholds = result == null
        ? null
        : resultItems.where((household) => household.memberCount == 0).length;

    return WorkbenchPageScaffold(
      title: '家庭管理',
      description: '集中维护家庭档案、成员归属、户主身份与亲属关系。',
      icon: Icons.home_work_outlined,
      metadata: [
        WorkbenchPageMeta(
          label: '本页家庭',
          value: result == null ? '读取中' : '${resultItems.length} 户',
          icon: Icons.home_outlined,
        ),
        WorkbenchPageMeta(
          label: '未设户主',
          value: withoutHead == null ? '读取中' : '$withoutHead 户',
          icon: Icons.person_off_outlined,
        ),
        WorkbenchPageMeta(
          label: '暂无成员',
          value: emptyHouseholds == null ? '读取中' : '$emptyHouseholds 户',
          icon: Icons.group_off_outlined,
        ),
      ],
      primaryAction: WorkbenchPageAction.primary(
        onPressed: writeContext == null
            ? null
            : () => context.go('/app/households/new'),
        icon: Icons.add_home_work_rounded,
        label: '新建家庭',
      ),
      children: [
        if (writeContext == null)
          const HouseholdStatePanel(
            icon: Icons.lock_outline_rounded,
            title: '尚未进入数据包',
            message: '打开并登录数据包后，可查看和维护家庭档案。',
          )
        else ...[
          HouseholdSection(
            title: '家庭检索',
            subtitle: '组合户号、户主、地址、所属村和户主状态',
            icon: Icons.manage_search_rounded,
            child: _HouseholdFilters(
              keywordController: _keywordController,
              villageId: _villageId,
              hasHead: _hasHead,
              pageSize: _pageSize,
              villages: villages.valueOrNull ?? const <VillageOption>[],
              villagesLoading: villages.isLoading,
              searching: households.isLoading,
              onVillageChanged: (value) => setState(() => _villageId = value),
              onHeadChanged: (value) => setState(() => _hasHead = value),
              onPageSizeChanged: _changePageSize,
              onSearch: _applyFilters,
              onReset: _resetFilters,
            ),
          ),
          const SizedBox(height: 14),
          KeyedSubtree(
            key: _resultKey,
            child: households.when(
              data: (data) => _HouseholdResultPanel(
                result: data,
                page: _page,
                onOpen: (householdId) =>
                    context.go('/app/households/$householdId'),
                onPreviousPage: data.hasPreviousPage ? _goToPreviousPage : null,
                onNextPage: data.hasMore && data.nextCursor != null
                    ? () => _goToNextPage(data.nextCursor!)
                    : null,
                onReset: _resetFilters,
                onCreate: () => context.go('/app/households/new'),
              ),
              loading: () => const _HouseholdLoadingPanel(),
              error: (error, stackTrace) => HouseholdStatePanel(
                icon: Icons.error_outline_rounded,
                title: '家庭列表加载失败',
                message: '$error',
                isError: true,
              ),
            ),
          ),
        ],
      ],
    );
  }

  void _applyFilters() {
    setState(() {
      _appliedFilters = HouseholdListQuery(
        keyword: _keywordController.text,
        villageId: _villageId,
        hasHead: _hasHead,
      ).normalized();
      _resetPagination();
    });
    _revealResults();
  }

  void _resetFilters() {
    _keywordController.clear();
    setState(() {
      _villageId = null;
      _hasHead = null;
      _appliedFilters = const HouseholdListQuery();
      _resetPagination();
    });
  }

  void _changePageSize(int value) {
    setState(() {
      _pageSize = value;
      _resetPagination();
    });
  }

  void _goToPreviousPage() {
    if (_page <= 1) return;
    setState(() => _page -= 1);
    _revealResults();
  }

  void _goToNextPage(HouseholdListCursor cursor) {
    setState(() {
      if (_pageCursors.length > _page) {
        _pageCursors[_page] = cursor;
        _pageCursors = _pageCursors.take(_page + 1).toList();
      } else {
        _pageCursors.add(cursor);
      }
      _page += 1;
    });
    _revealResults();
  }

  void _resetPagination() {
    _page = 1;
    _pageCursors = <HouseholdListCursor?>[null];
  }

  void _revealResults() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final resultContext = _resultKey.currentContext;
      if (!mounted || resultContext == null) return;
      Scrollable.ensureVisible(
        resultContext,
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeOut,
        alignment: 0.06,
      );
    });
  }
}

class _HouseholdFilters extends StatelessWidget {
  const _HouseholdFilters({
    required this.keywordController,
    required this.villageId,
    required this.hasHead,
    required this.pageSize,
    required this.villages,
    required this.villagesLoading,
    required this.searching,
    required this.onVillageChanged,
    required this.onHeadChanged,
    required this.onPageSizeChanged,
    required this.onSearch,
    required this.onReset,
  });

  final TextEditingController keywordController;
  final String? villageId;
  final bool? hasHead;
  final int pageSize;
  final List<VillageOption> villages;
  final bool villagesLoading;
  final bool searching;
  final ValueChanged<String?> onVillageChanged;
  final ValueChanged<bool?> onHeadChanged;
  final ValueChanged<int> onPageSizeChanged;
  final VoidCallback onSearch;
  final VoidCallback onReset;

  @override
  Widget build(BuildContext context) {
    final keywordField = TextField(
      controller: keywordController,
      textInputAction: TextInputAction.search,
      onSubmitted: searching ? null : (_) => onSearch(),
      decoration: _compactFilterDecoration(
        label: '关键词',
        hint: '户号、户主姓名或地址',
        icon: Icons.search_rounded,
      ),
    );
    final villageField = DropdownButtonFormField<String?>(
      key: ValueKey('household-village-${villageId ?? 'all'}'),
      initialValue: villageId,
      isExpanded: true,
      decoration: _compactFilterDecoration(
        label: '所属村',
        icon: Icons.location_on_outlined,
      ),
      items: [
        DropdownMenuItem<String?>(
          value: null,
          child: Text(villagesLoading ? '村级数据读取中' : '全部村'),
        ),
        if (villageId != null &&
            !villages.any((village) => village.id == villageId))
          DropdownMenuItem<String?>(value: villageId, child: const Text('已选村')),
        for (final village in villages)
          DropdownMenuItem<String?>(
            value: village.id,
            child: Text(village.name, overflow: TextOverflow.ellipsis),
          ),
      ],
      onChanged: villagesLoading ? null : onVillageChanged,
    );
    final headField = DropdownButtonFormField<bool?>(
      key: ValueKey('household-head-${hasHead ?? 'all'}'),
      initialValue: hasHead,
      isExpanded: true,
      decoration: _compactFilterDecoration(
        label: '户主状态',
        icon: Icons.badge_outlined,
      ),
      items: const [
        DropdownMenuItem<bool?>(value: null, child: Text('全部状态')),
        DropdownMenuItem<bool?>(value: true, child: Text('已设置户主')),
        DropdownMenuItem<bool?>(value: false, child: Text('未设置户主')),
      ],
      onChanged: onHeadChanged,
    );
    final pageSizeField = DropdownButtonFormField<int>(
      key: ValueKey('household-page-size-$pageSize'),
      initialValue: pageSize,
      isExpanded: true,
      decoration: _compactFilterDecoration(
        label: '每页显示',
        icon: Icons.format_list_numbered_rounded,
      ),
      items: const [
        DropdownMenuItem(value: 5, child: Text('5 户')),
        DropdownMenuItem(value: 10, child: Text('10 户')),
        DropdownMenuItem(value: 15, child: Text('15 户')),
      ],
      onChanged: (value) {
        if (value != null) onPageSizeChanged(value);
      },
    );
    final actionBar = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          width: 60,
          height: 30,
          child: TextButton.icon(
            onPressed: searching ? null : onReset,
            style: TextButton.styleFrom(
              minimumSize: Size.zero,
              padding: const EdgeInsets.symmetric(horizontal: 4),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              textStyle: Theme.of(context).textTheme.labelMedium,
            ),
            icon: const Icon(Icons.restart_alt_rounded, size: 14),
            label: const Text('重置'),
          ),
        ),
        const SizedBox(width: 6),
        SizedBox(
          width: 72,
          height: 30,
          child: FilledButton.icon(
            onPressed: searching ? null : onSearch,
            style: FilledButton.styleFrom(
              minimumSize: Size.zero,
              padding: const EdgeInsets.symmetric(horizontal: 6),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              textStyle: Theme.of(context).textTheme.labelMedium,
            ),
            icon: searching
                ? SizedBox.square(
                    dimension: 12,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Theme.of(context).colorScheme.onPrimary,
                    ),
                  )
                : const Icon(Icons.search_rounded, size: 14),
            label: const Text('查询'),
          ),
        ),
      ],
    );

    Widget horizontalFields() {
      return Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(flex: 4, child: keywordField),
          const SizedBox(width: 10),
          Expanded(flex: 3, child: villageField),
          const SizedBox(width: 10),
          Expanded(flex: 2, child: headField),
          const SizedBox(width: 10),
          SizedBox(width: 124, child: pageSizeField),
        ],
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = constraints.maxWidth < 720;
        final wide = constraints.maxWidth >= 1120;

        if (wide) {
          return Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(child: horizontalFields()),
              const SizedBox(width: 16),
              actionBar,
            ],
          );
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (compact)
              Column(
                children: [
                  keywordField,
                  const SizedBox(height: 10),
                  villageField,
                  const SizedBox(height: 10),
                  headField,
                  const SizedBox(height: 10),
                  pageSizeField,
                ],
              )
            else
              horizontalFields(),
            const SizedBox(height: 12),
            Align(alignment: Alignment.centerRight, child: actionBar),
          ],
        );
      },
    );
  }
}

InputDecoration _compactFilterDecoration({
  required String label,
  String? hint,
  IconData? icon,
}) {
  return InputDecoration(
    labelText: label,
    hintText: hint,
    isDense: true,
    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
    prefixIcon: icon == null ? null : Icon(icon, size: 18),
    prefixIconConstraints: icon == null
        ? null
        : const BoxConstraints(minWidth: 40, minHeight: 40),
  );
}

class _HouseholdResultPanel extends StatelessWidget {
  const _HouseholdResultPanel({
    required this.result,
    required this.page,
    required this.onOpen,
    required this.onPreviousPage,
    required this.onNextPage,
    required this.onReset,
    required this.onCreate,
  });

  final HouseholdListResult result;
  final int page;
  final ValueChanged<String> onOpen;
  final VoidCallback? onPreviousPage;
  final VoidCallback? onNextPage;
  final VoidCallback onReset;
  final VoidCallback onCreate;

  @override
  Widget build(BuildContext context) {
    return HouseholdSection(
      title: '家庭目录',
      subtitle: '按最近更新时间排序',
      icon: Icons.format_list_bulleted_rounded,
      trailing: Text(
        '第 $page 页 · ${result.items.length} 户',
        style: Theme.of(context).textTheme.bodySmall?.copyWith(
          fontWeight: FontWeight.w700,
          letterSpacing: 0,
        ),
      ),
      padding: EdgeInsets.zero,
      child: result.items.isEmpty
          ? _EmptyHouseholdResult(
              filtered: result.query.hasFilters,
              onReset: onReset,
              onCreate: onCreate,
            )
          : Column(
              children: [
                _HouseholdDirectory(items: result.items, onOpen: onOpen),
                Divider(color: Theme.of(context).colorScheme.outlineVariant),
                _HouseholdPager(
                  page: page,
                  itemCount: result.items.length,
                  onPrevious: onPreviousPage,
                  onNext: onNextPage,
                ),
              ],
            ),
    );
  }
}

class _HouseholdDirectory extends StatelessWidget {
  const _HouseholdDirectory({required this.items, required this.onOpen});

  final List<HouseholdSummary> items;
  final ValueChanged<String> onOpen;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = constraints.maxWidth < 920;
        if (compact) {
          return Column(
            children: [
              for (var index = 0; index < items.length; index++) ...[
                _HouseholdCompactRow(
                  household: items[index],
                  onTap: () => onOpen(items[index].id),
                ),
                if (index < items.length - 1)
                  Divider(color: Theme.of(context).colorScheme.outlineVariant),
              ],
            ],
          );
        }

        return Column(
          children: [
            const _HouseholdTableHeader(),
            for (var index = 0; index < items.length; index++) ...[
              _HouseholdTableRow(
                household: items[index],
                onTap: () => onOpen(items[index].id),
              ),
              if (index < items.length - 1)
                Divider(
                  indent: 16,
                  endIndent: 16,
                  color: Theme.of(context).colorScheme.outlineVariant,
                ),
            ],
          ],
        );
      },
    );
  }
}

class _HouseholdTableHeader extends StatelessWidget {
  const _HouseholdTableHeader();

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.labelSmall?.copyWith(
      color: Theme.of(context).colorScheme.onSurfaceVariant,
      fontWeight: FontWeight.w700,
      letterSpacing: 0,
    );
    return Container(
      color: Theme.of(
        context,
      ).colorScheme.surfaceContainer.withValues(alpha: 0.6),
      child: Row(
        children: [
          const SizedBox(width: _HouseholdTableLayout.accentWidth),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              child: _HouseholdTableGrid(
                family: Text('家庭', style: style),
                head: Text('户主', style: style),
                member: Text('成员', style: style),
                address: Text('居住信息', style: style),
                action: Center(child: Text('操作', style: style)),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _HouseholdTableRow extends StatefulWidget {
  const _HouseholdTableRow({required this.household, required this.onTap});

  final HouseholdSummary household;
  final VoidCallback onTap;

  @override
  State<_HouseholdTableRow> createState() => _HouseholdTableRowState();
}

class _HouseholdTableRowState extends State<_HouseholdTableRow> {
  var _hovered = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final household = widget.household;
    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: Material(
        color: _hovered
            ? theme.colorScheme.primary.withValues(alpha: 0.045)
            : Colors.transparent,
        child: InkWell(
          onTap: widget.onTap,
          child: SizedBox(
            height: 64,
            child: Row(
              children: [
                AnimatedContainer(
                  duration: const Duration(milliseconds: 120),
                  width: _HouseholdTableLayout.accentWidth,
                  color: _hovered
                      ? theme.colorScheme.primary
                      : Colors.transparent,
                ),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    child: _HouseholdTableGrid(
                      family: Row(
                        children: [
                          HouseholdIdentityMark(
                            householdNo: household.householdNo,
                            size: 36,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  '户号 ${household.householdNo}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.bodyMedium?.copyWith(
                                    color: theme.colorScheme.primary,
                                    fontWeight: FontWeight.w700,
                                    letterSpacing: 0,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  household.villageName,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.bodySmall,
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      head: _HouseholdHeadIdentity(name: household.headName),
                      member: Align(
                        alignment: Alignment.centerLeft,
                        child: _HouseholdMemberCount(
                          count: household.memberCount,
                        ),
                      ),
                      address: Row(
                        children: [
                          Icon(
                            Icons.location_on_outlined,
                            size: 16,
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                          const SizedBox(width: 7),
                          Expanded(
                            child: Text(
                              _displayText(household.currentAddress),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodyMedium,
                            ),
                          ),
                        ],
                      ),
                      action: SizedBox(
                        height: 36,
                        child: IconButton(
                          tooltip: '查看家庭档案',
                          onPressed: widget.onTap,
                          padding: EdgeInsets.zero,
                          icon: const Icon(
                            Icons.chevron_right_rounded,
                            size: 20,
                          ),
                          style: IconButton.styleFrom(
                            foregroundColor: theme.colorScheme.primary,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(6),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _HouseholdCompactRow extends StatelessWidget {
  const _HouseholdCompactRow({required this.household, required this.onTap});

  final HouseholdSummary household;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final headName = household.headName;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            HouseholdIdentityMark(householdNo: household.householdNo, size: 40),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          '户号 ${household.householdNo}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleSmall?.copyWith(
                            color: theme.colorScheme.primary,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0,
                          ),
                        ),
                      ),
                      SizedBox.square(
                        dimension: 30,
                        child: IconButton(
                          tooltip: '查看家庭档案',
                          onPressed: onTap,
                          padding: EdgeInsets.zero,
                          icon: const Icon(
                            Icons.chevron_right_rounded,
                            size: 20,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    household.villageName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall,
                  ),
                  const SizedBox(height: 9),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      _HouseholdHeadIdentity(name: headName, showRole: true),
                      _HouseholdMemberCount(count: household.memberCount),
                    ],
                  ),
                  const SizedBox(height: 9),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        Icons.location_on_outlined,
                        size: 16,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                      const SizedBox(width: 7),
                      Expanded(
                        child: Text(
                          _displayText(household.currentAddress),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodyMedium,
                        ),
                      ),
                    ],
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

class _HouseholdHeadIdentity extends StatelessWidget {
  const _HouseholdHeadIdentity({required this.name, this.showRole = false});

  final String? name;
  final bool showRole;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final normalizedName = name?.trim();
    final missing = normalizedName == null || normalizedName.isEmpty;
    final color = missing
        ? const Color(0xFF9A6728)
        : theme.colorScheme.onSurface;
    final label = missing
        ? '待设置'
        : showRole
        ? '户主 $normalizedName'
        : normalizedName;

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(
          missing ? Icons.person_off_outlined : Icons.person_outline_rounded,
          size: 17,
          color: color,
        ),
        const SizedBox(width: 6),
        Flexible(
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: color,
              fontWeight: missing ? FontWeight.w700 : FontWeight.w600,
              letterSpacing: 0,
            ),
          ),
        ),
      ],
    );
  }
}

class _HouseholdMemberCount extends StatelessWidget {
  const _HouseholdMemberCount({required this.count});

  final int count;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final empty = count == 0;
    final color = empty
        ? const Color(0xFF9A6728)
        : theme.colorScheme.onSurfaceVariant;

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(
          empty ? Icons.group_off_outlined : Icons.group_outlined,
          size: 17,
          color: color,
        ),
        const SizedBox(width: 6),
        if (empty)
          Flexible(
            child: Text(
              '暂无成员',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: color,
                fontWeight: FontWeight.w700,
                letterSpacing: 0,
              ),
            ),
          )
        else
          Flexible(
            child: Text.rich(
              TextSpan(
                text: '$count',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurface,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0,
                ),
                children: [
                  TextSpan(
                    text: ' 人',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: color,
                      fontWeight: FontWeight.w500,
                      letterSpacing: 0,
                    ),
                  ),
                ],
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
      ],
    );
  }
}

class _HouseholdTableGrid extends StatelessWidget {
  const _HouseholdTableGrid({
    required this.family,
    required this.head,
    required this.member,
    required this.address,
    required this.action,
  });

  final Widget family;
  final Widget head;
  final Widget member;
  final Widget address;
  final Widget action;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        SizedBox(
          width: _HouseholdTableLayout.primaryColumnWidth,
          child: family,
        ),
        const SizedBox(width: _HouseholdTableLayout.columnGap),
        SizedBox(width: _HouseholdTableLayout.primaryColumnWidth, child: head),
        const SizedBox(width: _HouseholdTableLayout.columnGap),
        SizedBox(
          width: _HouseholdTableLayout.primaryColumnWidth,
          child: member,
        ),
        const SizedBox(width: _HouseholdTableLayout.columnGap),
        Expanded(child: address),
        const SizedBox(width: _HouseholdTableLayout.columnGap),
        SizedBox(width: _HouseholdTableLayout.actionWidth, child: action),
      ],
    );
  }
}

class _HouseholdTableLayout {
  const _HouseholdTableLayout._();

  static const accentWidth = 3.0;
  static const primaryColumnWidth = 180.0;
  static const actionWidth = 40.0;
  static const columnGap = 16.0;
}

class _HouseholdPager extends StatelessWidget {
  const _HouseholdPager({
    required this.page,
    required this.itemCount,
    required this.onPrevious,
    required this.onNext,
  });

  final int page;
  final int itemCount;
  final VoidCallback? onPrevious;
  final VoidCallback? onNext;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        children: [
          Expanded(
            child: Text(
              '第 $page 页 · 本页 $itemCount 户',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
          IconButton.outlined(
            tooltip: '上一页',
            onPressed: onPrevious,
            icon: const Icon(Icons.chevron_left_rounded, size: 20),
          ),
          const SizedBox(width: 8),
          IconButton.outlined(
            tooltip: '下一页',
            onPressed: onNext,
            icon: const Icon(Icons.chevron_right_rounded, size: 20),
          ),
        ],
      ),
    );
  }
}

class _EmptyHouseholdResult extends StatelessWidget {
  const _EmptyHouseholdResult({
    required this.filtered,
    required this.onReset,
    required this.onCreate,
  });

  final bool filtered;
  final VoidCallback onReset;
  final VoidCallback onCreate;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 38),
      child: Column(
        children: [
          Icon(
            filtered ? Icons.search_off_rounded : Icons.home_work_outlined,
            size: 30,
            color: Theme.of(context).colorScheme.primary,
          ),
          const SizedBox(height: 12),
          Text(
            filtered ? '没有符合条件的家庭' : '还没有家庭档案',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 6),
          Text(
            filtered ? '调整检索条件后重新查询。' : '建立首个家庭档案后即可维护家庭关系。',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 16),
          if (filtered)
            OutlinedButton.icon(
              onPressed: onReset,
              icon: const Icon(Icons.restart_alt_rounded, size: 18),
              label: const Text('重置条件'),
            )
          else
            FilledButton.icon(
              onPressed: onCreate,
              icon: const Icon(Icons.add_home_work_rounded, size: 18),
              label: const Text('新建家庭'),
            ),
        ],
      ),
    );
  }
}

class _HouseholdLoadingPanel extends StatelessWidget {
  const _HouseholdLoadingPanel();

  @override
  Widget build(BuildContext context) {
    return HouseholdSection(
      title: '家庭目录',
      subtitle: '正在读取家庭档案',
      icon: Icons.format_list_bulleted_rounded,
      child: SizedBox(
        height: 150,
        child: Center(
          child: CircularProgressIndicator(
            color: Theme.of(context).colorScheme.primary,
          ),
        ),
      ),
    );
  }
}

String _displayText(String? value, {String fallback = '-'}) {
  final normalized = value?.trim();
  return normalized == null || normalized.isEmpty ? fallback : normalized;
}
