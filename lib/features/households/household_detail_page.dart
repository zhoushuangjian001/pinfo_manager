import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/session/package_session.dart';
import '../../application/households/household_models.dart';
import '../../application/households/household_service.dart';
import '../../application/people/person_models.dart';
import '../../application/people/people_service.dart';
import '../shared/app_notifications.dart';
import '../shared/page_layout/workbench_page_scaffold.dart';
import 'household_ui.dart';

class HouseholdDetailPage extends ConsumerWidget {
  const HouseholdDetailPage({super.key, this.householdId, this.isNew = false});

  final String? householdId;
  final bool isNew;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final writeContext = ref.watch(currentWriteContextProvider);
    if (writeContext == null) {
      return const _HouseholdPage(
        title: '家庭档案',
        description: '查看家庭成员、户主信息与亲属关系。',
        child: HouseholdStatePanel(
          icon: Icons.lock_outline_rounded,
          title: '尚未进入数据包',
          message: '打开并登录数据包后，可查看和维护家庭档案。',
        ),
      );
    }

    if (isNew) {
      return const _HouseholdPage(
        title: '新建家庭',
        description: '建立家庭档案，并按需指定初始户主。',
        child: _HouseholdForm(),
      );
    }

    final id = householdId;
    if (id == null || id.isEmpty) {
      return const _HouseholdPage(
        title: '家庭档案',
        description: '查看家庭成员、户主信息与亲属关系。',
        child: HouseholdStatePanel(
          icon: Icons.link_off_rounded,
          title: '未指定家庭',
          message: '当前链接缺少有效的家庭标识。',
        ),
      );
    }

    final detail = ref.watch(householdDetailProvider(id));
    return detail.when(
      data: (household) {
        if (household == null) {
          return const _HouseholdPage(
            title: '家庭档案',
            description: '查看家庭成员、户主信息与亲属关系。',
            child: HouseholdStatePanel(
              icon: Icons.home_work_outlined,
              title: '家庭档案不存在',
              message: '该家庭可能已被删除，或当前数据包中没有对应记录。',
            ),
          );
        }
        final head = household.members.where(
          (member) => member.isHouseholdHead,
        );
        return _HouseholdPage(
          title: '家庭档案 · ${household.householdNo}',
          description: '查看并维护家庭身份、成员关系与居住信息。',
          metadata: [
            WorkbenchPageMeta(
              label: '所属村',
              value: household.villageName,
              icon: Icons.location_on_outlined,
            ),
            WorkbenchPageMeta(
              label: '成员',
              value: '${household.members.length} 人',
              icon: Icons.people_outline_rounded,
            ),
            WorkbenchPageMeta(
              label: '户主',
              value: head.isEmpty ? '未设置' : head.first.personName,
              icon: Icons.workspace_premium_outlined,
            ),
          ],
          child: _HouseholdDetailContent(
            household: household,
            onSetHead: (member) => _setHead(context, ref, household, member),
            onUpdateRelation: (member) =>
                _updateRelation(context, ref, household, member),
            onEndMember: (member) =>
                _endMember(context, ref, household, member),
          ),
        );
      },
      loading: () => const _HouseholdPage(
        title: '家庭档案',
        description: '正在读取家庭成员与关系信息。',
        child: HouseholdSection(
          title: '档案内容',
          icon: Icons.home_work_outlined,
          child: SizedBox(
            height: 180,
            child: Center(child: CircularProgressIndicator()),
          ),
        ),
      ),
      error: (error, stackTrace) => _HouseholdPage(
        title: '家庭档案',
        description: '查看家庭成员、户主信息与亲属关系。',
        child: HouseholdStatePanel(
          icon: Icons.error_outline_rounded,
          title: '家庭档案加载失败',
          message: '$error',
          isError: true,
        ),
      ),
    );
  }

  Future<void> _setHead(
    BuildContext context,
    WidgetRef ref,
    HouseholdDetail household,
    HouseholdMember member,
  ) async {
    final draft = await showDialog<_SetHouseholdHeadDraft>(
      context: context,
      builder: (dialogContext) =>
          _SetHouseholdHeadDialog(household: household, newHead: member),
    );
    if (draft == null || !context.mounted) return;
    final writeContext = ref.read(currentWriteContextProvider);
    if (writeContext == null) return;
    try {
      await ref
          .read(householdServiceProvider)
          .setHouseholdHead(
            writeContext,
            SetHouseholdHeadInput(
              householdId: household.id,
              personId: member.personId,
              relationsToNewHead: draft.relationsToNewHead,
              changeReason: draft.changeReason,
            ),
          );
      _invalidateHouseholdReferences(ref, household.id);
      AppNotifications.success('${member.personName} 已设为户主。');
    } catch (error) {
      AppNotifications.error('户主变更失败：$error');
    }
  }

  Future<void> _updateRelation(
    BuildContext context,
    WidgetRef ref,
    HouseholdDetail household,
    HouseholdMember member,
  ) async {
    final draft = await showDialog<_UpdateMemberRelationDraft>(
      context: context,
      builder: (dialogContext) => _UpdateMemberRelationDialog(member: member),
    );
    if (draft == null || !context.mounted) return;
    final writeContext = ref.read(currentWriteContextProvider);
    if (writeContext == null) return;
    try {
      await ref
          .read(householdServiceProvider)
          .updateMemberRelation(
            writeContext,
            UpdateHouseholdMemberRelationInput(
              householdId: household.id,
              membershipId: member.membershipId,
              relationToHead: draft.relationToHead,
              changeReason: draft.changeReason,
            ),
          );
      _invalidateHouseholdReferences(ref, household.id);
      AppNotifications.success('${member.personName} 的户内关系已更新。');
    } catch (error) {
      AppNotifications.error('关系修改失败：$error');
    }
  }

  Future<void> _endMember(
    BuildContext context,
    WidgetRef ref,
    HouseholdDetail household,
    HouseholdMember member,
  ) async {
    final isOnlyMember = household.members.length == 1;
    final canLeaveInactiveHouseholdEmpty =
        isOnlyMember && household.householdStatus != 'active';
    if (member.isHouseholdHead && !canLeaveInactiveHouseholdEmpty) {
      await showDialog<void>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          icon: const Icon(Icons.swap_horiz_rounded),
          title: const Text('请先变更户主'),
          content: Text(
            isOnlyMember
                ? '${member.personName} 是当前家庭唯一成员。正常家庭不能形成空户，请先调整家庭状态后再处理。'
                : '${member.personName} 是当前户主。为避免家庭进入无户主状态，请先将其他成员设为户主，再执行移出。',
          ),
          actions: [
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('知道了'),
            ),
          ],
        ),
      );
      return;
    }
    if (isOnlyMember && household.householdStatus == 'active') {
      await showDialog<void>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          icon: const Icon(Icons.home_work_outlined),
          title: const Text('不能移出最后一名成员'),
          content: const Text('正常家庭必须保留至少一名当前成员。如需形成空户，请先调整家庭状态。'),
          actions: [
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('知道了'),
            ),
          ],
        ),
      );
      return;
    }
    final reason = await showDialog<String>(
      context: context,
      builder: (dialogContext) => _EndHouseholdMemberDialog(member: member),
    );
    if (reason == null || !context.mounted) return;
    final writeContext = ref.read(currentWriteContextProvider);
    if (writeContext == null) return;
    try {
      await ref
          .read(householdServiceProvider)
          .endMember(
            writeContext,
            EndHouseholdMemberInput(
              householdId: household.id,
              membershipId: member.membershipId,
              changeReason: reason,
            ),
          );
      _invalidateHouseholdReferences(ref, household.id);
      ref.invalidate(householdPersonCandidateProvider);
      AppNotifications.success('${member.personName} 已移出当前家庭。');
    } catch (error) {
      AppNotifications.error('成员移出失败：$error');
    }
  }

  void _invalidateHouseholdReferences(WidgetRef ref, String householdId) {
    ref.invalidate(householdDetailProvider(householdId));
    ref.invalidate(householdSearchProvider);
    ref.invalidate(peopleListProvider);
    ref.invalidate(personDetailProvider);
  }
}

class _HouseholdDetailContent extends StatelessWidget {
  const _HouseholdDetailContent({
    required this.household,
    required this.onSetHead,
    required this.onUpdateRelation,
    required this.onEndMember,
  });

  final HouseholdDetail household;
  final ValueChanged<HouseholdMember> onSetHead;
  final ValueChanged<HouseholdMember> onUpdateRelation;
  final ValueChanged<HouseholdMember> onEndMember;

  @override
  Widget build(BuildContext context) {
    final members = _PaginatedCurrentHouseholdMembersSection(
      household: household,
      onSetHead: onSetHead,
      onUpdateRelation: onUpdateRelation,
      onEndMember: onEndMember,
      onAddMember: () => _showAddHouseholdMemberDialog(context, household),
    );
    final history = _RecentHouseholdMembershipHistory(household: household);

    return Column(
      children: [
        _HouseholdOverview(household: household),
        const SizedBox(height: 16),
        members,
        const SizedBox(height: 16),
        history,
      ],
    );
  }
}

Future<void> _showAddHouseholdMemberDialog(
  BuildContext context,
  HouseholdDetail household,
) {
  return showDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierColor: Colors.black.withValues(alpha: 0.28),
    builder: (dialogContext) {
      final size = MediaQuery.sizeOf(dialogContext);
      final compact = size.width < 700;
      final dialog = _AdaptiveAddHouseholdMemberDialog(household: household);
      if (compact) {
        return Dialog.fullscreen(child: dialog);
      }
      return Dialog(
        insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
        backgroundColor: Colors.transparent,
        elevation: 0,
        child: SizedBox(width: 520, child: dialog),
      );
    },
  );
}

class _HouseholdOverview extends StatelessWidget {
  const _HouseholdOverview({required this.household});

  final HouseholdDetail household;

  @override
  Widget build(BuildContext context) {
    final heads = household.members.where((member) => member.isHouseholdHead);
    final head = heads.isEmpty ? null : heads.first;
    return HouseholdSection(
      title: '档案摘要',
      subtitle: '${household.villageName} · 户号 ${household.householdNo}',
      icon: Icons.home_work_outlined,
      padding: EdgeInsets.zero,
      child: LayoutBuilder(
        builder: (context, constraints) => _HouseholdSummaryGrid(
          household: household,
          head: head,
          width: constraints.maxWidth,
        ),
      ),
    );
  }
}

class _HouseholdSummaryGrid extends StatelessWidget {
  const _HouseholdSummaryGrid({
    required this.household,
    required this.head,
    required this.width,
  });

  final HouseholdDetail household;
  final HouseholdMember? head;
  final double width;

  @override
  Widget build(BuildContext context) {
    final compact = width < 600;
    final medium = width < 980;
    final keyFields = <_HouseholdSummaryCell>[
      _HouseholdSummaryCell(
        icon: head == null
            ? Icons.person_off_outlined
            : Icons.workspace_premium_outlined,
        label: '当前户主',
        value: head?.personName ?? '待设置',
        emphasized: true,
        missing: head == null,
      ),
      _HouseholdSummaryCell(
        icon: Icons.group_outlined,
        label: '当前成员',
        value: '${household.members.length} 人',
      ),
      _HouseholdSummaryCell(
        icon: Icons.location_on_outlined,
        label: '所属村',
        value: household.villageName,
      ),
      _HouseholdSummaryCell(
        icon: _householdStatusIcon(household.householdStatus),
        label: '家庭状态',
        value: _householdStatusLabel(household.householdStatus),
        emphasized: household.householdStatus != 'active',
      ),
    ];
    final addressFields = <_HouseholdSummaryCell>[
      _HouseholdSummaryCell(
        icon: Icons.location_city_outlined,
        label: '户籍地址',
        value: _displayText(household.registeredAddress),
        subdued: _isBlank(household.registeredAddress),
        maxLines: 2,
      ),
      _HouseholdSummaryCell(
        icon: Icons.home_outlined,
        label: '现住址',
        value: _displayText(household.currentAddress),
        subdued: _isBlank(household.currentAddress),
        maxLines: 2,
      ),
    ];
    return Column(
      children: [
        _HouseholdSummaryGroup(
          cells: keyFields,
          columns: compact
              ? 1
              : medium
              ? 2
              : 4,
          rowHeight: compact ? 60 : 66,
        ),
        Divider(height: 1, color: Theme.of(context).colorScheme.outlineVariant),
        _HouseholdSummaryGroup(
          cells: addressFields,
          columns: compact ? 1 : 2,
          rowHeight: compact ? 68 : 72,
        ),
        Divider(height: 1, color: Theme.of(context).colorScheme.outlineVariant),
        _HouseholdAuditMetadata(
          createdAt: household.createdAt,
          updatedAt: household.updatedAt,
          objectVersion: household.objectVersion,
        ),
      ],
    );
  }
}

class _HouseholdSummaryGroup extends StatelessWidget {
  const _HouseholdSummaryGroup({
    required this.cells,
    required this.columns,
    required this.rowHeight,
  }) : assert(columns > 0),
       assert(cells.length % columns == 0);

  final List<_HouseholdSummaryCell> cells;
  final int columns;
  final double rowHeight;

  @override
  Widget build(BuildContext context) {
    final rowCount = (cells.length / columns).ceil();
    return Column(
      children: [
        for (var row = 0; row < rowCount; row++) ...[
          SizedBox(
            height: rowHeight,
            child: Row(
              children: [
                for (var column = 0; column < columns; column++) ...[
                  Expanded(child: cells[row * columns + column]),
                  if (column < columns - 1)
                    VerticalDivider(
                      width: 1,
                      color: Theme.of(context).colorScheme.outlineVariant,
                    ),
                ],
              ],
            ),
          ),
          if (row < rowCount - 1)
            Divider(
              height: 1,
              color: Theme.of(context).colorScheme.outlineVariant,
            ),
        ],
      ],
    );
  }
}

class _HouseholdSummaryCell extends StatelessWidget {
  const _HouseholdSummaryCell({
    required this.icon,
    required this.label,
    required this.value,
    this.emphasized = false,
    this.missing = false,
    this.subdued = false,
    this.maxLines = 1,
  });

  final IconData icon;
  final String label;
  final String value;
  final bool emphasized;
  final bool missing;
  final bool subdued;
  final int maxLines;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    const warningColor = Color(0xFF875C20);
    final iconColor = emphasized ? warningColor : colors.onSurfaceVariant;
    final valueColor = missing
        ? warningColor
        : subdued
        ? colors.onSurfaceVariant
        : colors.onSurface;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        const SizedBox(width: 14),
        Container(
          width: 30,
          height: 30,
          decoration: BoxDecoration(
            color: emphasized
                ? const Color(0xFFF7EEDC)
                : colors.surfaceContainer,
            borderRadius: BorderRadius.circular(6),
          ),
          child: Icon(icon, size: 16, color: iconColor),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: colors.onSurfaceVariant,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 0,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                value,
                maxLines: maxLines,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: valueColor,
                  height: 1.35,
                  fontWeight: missing || emphasized
                      ? FontWeight.w700
                      : subdued
                      ? FontWeight.w500
                      : FontWeight.w600,
                  letterSpacing: 0,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 12),
      ],
    );
  }
}

class _HouseholdAuditMetadata extends StatelessWidget {
  const _HouseholdAuditMetadata({
    required this.createdAt,
    required this.updatedAt,
    required this.objectVersion,
  });

  final DateTime createdAt;
  final DateTime updatedAt;
  final int objectVersion;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final labelStyle = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
      letterSpacing: 0,
    );
    final valueStyle = labelStyle?.copyWith(
      color: theme.colorScheme.onSurface,
      fontWeight: FontWeight.w600,
    );
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      color: theme.colorScheme.surfaceContainer.withValues(alpha: 0.36),
      child: Wrap(
        spacing: 10,
        runSpacing: 4,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          _HouseholdAuditText(
            label: '建档时间',
            value: _formatDate(createdAt),
            labelStyle: labelStyle,
            valueStyle: valueStyle,
          ),
          _HouseholdAuditText(
            label: '· 最近更新',
            value: _formatDate(updatedAt),
            labelStyle: labelStyle,
            valueStyle: valueStyle,
          ),
          _HouseholdAuditText(
            label: '· 档案版本',
            value: '第 $objectVersion 版',
            labelStyle: labelStyle,
            valueStyle: valueStyle,
          ),
        ],
      ),
    );
  }
}

class _HouseholdAuditText extends StatelessWidget {
  const _HouseholdAuditText({
    required this.label,
    required this.value,
    required this.labelStyle,
    required this.valueStyle,
  });

  final String label;
  final String value;
  final TextStyle? labelStyle;
  final TextStyle? valueStyle;

  @override
  Widget build(BuildContext context) {
    return Text.rich(
      TextSpan(
        children: [
          TextSpan(text: '$label：', style: labelStyle),
          TextSpan(text: value, style: valueStyle),
        ],
      ),
    );
  }
}

class _PaginatedCurrentHouseholdMembersSection extends StatefulWidget {
  const _PaginatedCurrentHouseholdMembersSection({
    required this.household,
    required this.onSetHead,
    required this.onUpdateRelation,
    required this.onEndMember,
    required this.onAddMember,
  });

  final HouseholdDetail household;
  final ValueChanged<HouseholdMember> onSetHead;
  final ValueChanged<HouseholdMember> onUpdateRelation;
  final ValueChanged<HouseholdMember> onEndMember;
  final VoidCallback onAddMember;

  @override
  State<_PaginatedCurrentHouseholdMembersSection> createState() =>
      _PaginatedCurrentHouseholdMembersSectionState();
}

class _PaginatedCurrentHouseholdMembersSectionState
    extends State<_PaginatedCurrentHouseholdMembersSection> {
  static const _pageSize = 8;

  var _page = 1;

  @override
  void didUpdateWidget(
    covariant _PaginatedCurrentHouseholdMembersSection oldWidget,
  ) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.household.id != widget.household.id) {
      _page = 1;
      return;
    }
    final pageCount = _pageCount(widget.household.members.length);
    if (_page > pageCount) _page = pageCount;
  }

  @override
  Widget build(BuildContext context) {
    final household = widget.household;
    final hasHead = household.members.any((member) => member.isHouseholdHead);
    final pageCount = _pageCount(household.members.length);
    final page = _page > pageCount ? pageCount : _page;
    final start = (page - 1) * _pageSize;
    final end = (start + _pageSize).clamp(0, household.members.length);
    final visibleMembers = household.members.sublist(start, end);
    return HouseholdSection(
      title: '家庭成员',
      subtitle: '当前有效成员及其户内关系',
      icon: Icons.people_outline_rounded,
      trailing: _HouseholdMemberSectionActions(
        memberCount: household.members.length,
        onAddMember: widget.onAddMember,
      ),
      padding: EdgeInsets.zero,
      child: household.members.isEmpty
          ? const _EmptyHouseholdMembers()
          : Column(
              children: [
                _HouseholdMemberDirectory(
                  members: visibleMembers,
                  hasHead: hasHead,
                  onOpenMember: (member) =>
                      context.push('/app/people/${member.personId}'),
                  onSetHead: widget.onSetHead,
                  onUpdateRelation: widget.onUpdateRelation,
                  onEndMember: widget.onEndMember,
                ),
                if (household.members.length > _pageSize) ...[
                  Divider(
                    height: 1,
                    color: Theme.of(context).colorScheme.outlineVariant,
                  ),
                  _HouseholdDirectoryPager(
                    page: page,
                    pageCount: pageCount,
                    totalCount: household.members.length,
                    unit: '人',
                    onPrevious: page > 1
                        ? () => setState(() => _page = page - 1)
                        : null,
                    onNext: page < pageCount
                        ? () => setState(() => _page = page + 1)
                        : null,
                  ),
                ],
              ],
            ),
    );
  }

  int _pageCount(int memberCount) {
    return memberCount == 0 ? 1 : (memberCount + _pageSize - 1) ~/ _pageSize;
  }
}

class _HouseholdMemberSectionActions extends StatelessWidget {
  const _HouseholdMemberSectionActions({
    required this.memberCount,
    required this.onAddMember,
  });

  final int memberCount;
  final VoidCallback onAddMember;

  @override
  Widget build(BuildContext context) {
    final compact = MediaQuery.sizeOf(context).width < 600;
    final colors = Theme.of(context).colorScheme;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        HouseholdTag(
          label: compact ? '$memberCount' : '$memberCount 人',
          icon: compact ? null : Icons.group_outlined,
        ),
        const SizedBox(width: 8),
        if (compact)
          IconButton(
            onPressed: onAddMember,
            tooltip: '添加成员',
            icon: const Icon(Icons.person_add_alt_1_rounded, size: 18),
            style: IconButton.styleFrom(
              fixedSize: const Size.square(34),
              minimumSize: const Size.square(34),
              maximumSize: const Size.square(34),
              padding: EdgeInsets.zero,
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              foregroundColor: colors.onPrimary,
              backgroundColor: colors.primary,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(6),
              ),
            ),
          )
        else
          FilledButton.icon(
            onPressed: onAddMember,
            icon: const Icon(Icons.person_add_alt_1_rounded, size: 17),
            label: const Text('添加成员'),
            style: FilledButton.styleFrom(
              minimumSize: const Size(0, 34),
              padding: const EdgeInsets.symmetric(horizontal: 12),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              visualDensity: VisualDensity.compact,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(6),
              ),
            ),
          ),
      ],
    );
  }
}

class _RecentHouseholdMembershipHistory extends StatelessWidget {
  const _RecentHouseholdMembershipHistory({required this.household});

  final HouseholdDetail household;

  static const _maxVisibleRecords = 10;

  @override
  Widget build(BuildContext context) {
    final history = household.membershipHistory;
    final visibleHistory = history
        .take(_maxVisibleRecords)
        .toList(growable: false);

    return HouseholdSection(
      title: '成员关系历史',
      subtitle: '已结束的成员关系，按结束时间由近到远排列',
      icon: Icons.history_rounded,
      trailing: HouseholdTag(
        label: history.length > _maxVisibleRecords
            ? '最近 $_maxVisibleRecords 条'
            : '${history.length} 条',
        icon: Icons.history_toggle_off_rounded,
      ),
      padding: EdgeInsets.zero,
      child: history.isEmpty
          ? const _EmptyMembershipHistory()
          : _HouseholdMemberHistoryDirectory(members: visibleHistory),
    );
  }
}

class _HouseholdDirectoryPager extends StatelessWidget {
  const _HouseholdDirectoryPager({
    required this.page,
    required this.pageCount,
    required this.totalCount,
    required this.onPrevious,
    required this.onNext,
    this.unit = '条',
  });

  final int page;
  final int pageCount;
  final int totalCount;
  final VoidCallback? onPrevious;
  final VoidCallback? onNext;
  final String unit;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final buttonStyle = IconButton.styleFrom(
      fixedSize: const Size.square(30),
      minimumSize: const Size.square(30),
      maximumSize: const Size.square(30),
      padding: EdgeInsets.zero,
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      foregroundColor: colors.onSurfaceVariant,
      disabledForegroundColor: colors.outlineVariant,
      side: BorderSide(color: colors.outlineVariant),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
    );
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
      color: colors.surfaceContainer.withValues(alpha: 0.32),
      child: Row(
        children: [
          Expanded(
            child: Text(
              '第 $page / $pageCount 页 · 共 $totalCount $unit',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: colors.onSurfaceVariant,
                letterSpacing: 0,
              ),
            ),
          ),
          IconButton(
            tooltip: '上一页',
            onPressed: onPrevious,
            icon: const Icon(Icons.chevron_left_rounded, size: 18),
            style: buttonStyle,
          ),
          const SizedBox(width: 6),
          IconButton(
            tooltip: '下一页',
            onPressed: onNext,
            icon: const Icon(Icons.chevron_right_rounded, size: 18),
            style: buttonStyle,
          ),
        ],
      ),
    );
  }
}

class _EmptyHouseholdMembers extends StatelessWidget {
  const _EmptyHouseholdMembers();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 34),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            Icons.group_off_outlined,
            size: 20,
            color: theme.colorScheme.onSurfaceVariant,
          ),
          const SizedBox(width: 9),
          Flexible(
            child: Text(
              '该家庭暂无当前有效成员',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
                letterSpacing: 0,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _EmptyMembershipHistory extends StatelessWidget {
  const _EmptyMembershipHistory();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 28),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            Icons.history_toggle_off_rounded,
            size: 20,
            color: theme.colorScheme.onSurfaceVariant,
          ),
          const SizedBox(width: 9),
          Text(
            '暂无成员关系变更记录',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
              letterSpacing: 0,
            ),
          ),
        ],
      ),
    );
  }
}

class _HouseholdMemberDirectory extends StatelessWidget {
  const _HouseholdMemberDirectory({
    required this.members,
    required this.hasHead,
    required this.onOpenMember,
    required this.onSetHead,
    required this.onUpdateRelation,
    required this.onEndMember,
  });

  final List<HouseholdMember> members;
  final bool hasHead;
  final ValueChanged<HouseholdMember> onOpenMember;
  final ValueChanged<HouseholdMember> onSetHead;
  final ValueChanged<HouseholdMember> onUpdateRelation;
  final ValueChanged<HouseholdMember> onEndMember;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = constraints.maxWidth < 720;
        return Column(
          children: [
            if (!hasHead) const _MissingHouseholdHeadNotice(),
            if (!compact) const _HouseholdMemberTableHeader(),
            for (var index = 0; index < members.length; index++) ...[
              _HouseholdMemberRow(
                member: members[index],
                compact: compact,
                onOpen: () => onOpenMember(members[index]),
                onSetHead: members[index].isHouseholdHead
                    ? null
                    : () => onSetHead(members[index]),
                onUpdateRelation: members[index].isHouseholdHead
                    ? null
                    : () => onUpdateRelation(members[index]),
                onEndMember: members[index].isHouseholdHead
                    ? null
                    : () => onEndMember(members[index]),
              ),
              if (index < members.length - 1)
                Divider(
                  indent: compact ? 14 : 18,
                  endIndent: compact ? 14 : 18,
                  color: Theme.of(context).colorScheme.outlineVariant,
                ),
            ],
          ],
        );
      },
    );
  }
}

class _HouseholdMemberHistoryDirectory extends StatelessWidget {
  const _HouseholdMemberHistoryDirectory({required this.members});

  final List<HouseholdMember> members;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = constraints.maxWidth < 760;
        return Column(
          children: [
            if (!compact) const _HouseholdMemberHistoryHeader(),
            for (var index = 0; index < members.length; index++) ...[
              if (compact)
                _HouseholdMemberHistoryCompactRow(member: members[index])
              else
                _HouseholdMemberHistoryRow(member: members[index]),
              if (index < members.length - 1)
                Divider(
                  indent: compact ? 14 : 18,
                  endIndent: compact ? 14 : 18,
                  color: Theme.of(context).colorScheme.outlineVariant,
                ),
            ],
          ],
        );
      },
    );
  }
}

class _HouseholdMemberHistoryHeader extends StatelessWidget {
  const _HouseholdMemberHistoryHeader();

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
      ).colorScheme.surfaceContainer.withValues(alpha: 0.56),
      padding: const EdgeInsets.fromLTRB(18, 8, 12, 8),
      child: _HouseholdMemberHistoryGrid(
        identity: Text('成员', style: style),
        relation: Text('原关系', style: style),
        period: Text('有效期间', style: style),
        reason: Text('结束原因', style: style),
      ),
    );
  }
}

class _HouseholdMemberHistoryRow extends StatelessWidget {
  const _HouseholdMemberHistoryRow({required this.member});

  final HouseholdMember member;

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.bodySmall;
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 7, 12, 7),
      child: _HouseholdMemberHistoryGrid(
        identity: _HouseholdMemberIdentity(member: member),
        relation: Text(
          member.relationToHead,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: style,
        ),
        period: Text(
          '${_formatDate(member.effectiveFrom)} - ${_formatMembershipEnd(member.effectiveTo)}',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: style,
        ),
        reason: Text(
          _membershipChangeReasonLabel(member.changeReason),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: style,
        ),
      ),
    );
  }
}

class _HouseholdMemberHistoryGrid extends StatelessWidget {
  const _HouseholdMemberHistoryGrid({
    required this.identity,
    required this.relation,
    required this.period,
    required this.reason,
  });

  final Widget identity;
  final Widget relation;
  final Widget period;
  final Widget reason;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(flex: 4, child: identity),
        const SizedBox(width: 12),
        Expanded(flex: 2, child: relation),
        const SizedBox(width: 12),
        Expanded(flex: 4, child: period),
        const SizedBox(width: 12),
        Expanded(flex: 3, child: reason),
      ],
    );
  }
}

class _HouseholdMemberHistoryCompactRow extends StatelessWidget {
  const _HouseholdMemberHistoryCompactRow({required this.member});

  final HouseholdMember member;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
      child: Row(
        children: [
          HouseholdMemberMark(name: member.personName, isHead: false, size: 32),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${member.personName} · ${member.relationToHead}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurface,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 0,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  '${_formatDate(member.effectiveFrom)} - ${_formatMembershipEnd(member.effectiveTo)} · ${_membershipChangeReasonLabel(member.changeReason)}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                    letterSpacing: 0,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _MissingHouseholdHeadNotice extends StatelessWidget {
  const _MissingHouseholdHeadNotice();

  @override
  Widget build(BuildContext context) {
    const color = Color(0xFF875C20);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
      color: const Color(0xFFF9F1E3),
      child: Row(
        children: [
          const Icon(Icons.person_off_outlined, size: 18, color: color),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              '当前家庭没有有效户主',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: color,
                fontWeight: FontWeight.w700,
                letterSpacing: 0,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _HouseholdMemberTableHeader extends StatelessWidget {
  const _HouseholdMemberTableHeader();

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
      ).colorScheme.surfaceContainer.withValues(alpha: 0.56),
      padding: const EdgeInsets.fromLTRB(18, 8, 12, 8),
      child: _HouseholdMemberGrid(
        identity: Text('成员', style: style),
        relation: Text('与户主关系', style: style),
        effectiveFrom: Text('关系生效', style: style),
        actions: Center(child: Text('操作', style: style)),
      ),
    );
  }
}

class _HouseholdMemberRow extends StatelessWidget {
  const _HouseholdMemberRow({
    required this.member,
    required this.compact,
    required this.onOpen,
    required this.onEndMember,
    this.onSetHead,
    this.onUpdateRelation,
  });

  final HouseholdMember member;
  final bool compact;
  final VoidCallback onOpen;
  final VoidCallback? onEndMember;
  final VoidCallback? onSetHead;
  final VoidCallback? onUpdateRelation;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return compact
        ? _HouseholdMemberCompactRow(
            member: member,
            onOpen: onOpen,
            onSetHead: onSetHead,
            onUpdateRelation: onUpdateRelation,
            onEndMember: onEndMember,
          )
        : _HouseholdMemberRowSurface(
            onOpen: onOpen,
            builder: (context, highlighted) => Padding(
              padding: const EdgeInsets.fromLTRB(18, 7, 12, 7),
              child: _HouseholdMemberGrid(
                identity: _HouseholdMemberIdentity(
                  member: member,
                  highlighted: highlighted,
                ),
                relation: _HouseholdMemberRelation(member: member),
                effectiveFrom: Text(
                  _formatDate(member.effectiveFrom),
                  style: theme.textTheme.bodyMedium,
                ),
                actions: _HouseholdMemberActions(
                  onSetHead: onSetHead,
                  onUpdateRelation: onUpdateRelation,
                  onEndMember: onEndMember,
                ),
              ),
            ),
          );
  }
}

class _HouseholdMemberGrid extends StatelessWidget {
  const _HouseholdMemberGrid({
    required this.identity,
    required this.relation,
    required this.effectiveFrom,
    required this.actions,
  });

  final Widget identity;
  final Widget relation;
  final Widget effectiveFrom;
  final Widget actions;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(child: identity),
        const SizedBox(width: 14),
        Expanded(child: relation),
        const SizedBox(width: 14),
        Expanded(child: effectiveFrom),
        const SizedBox(width: 8),
        SizedBox(width: 36, child: actions),
      ],
    );
  }
}

class _HouseholdMemberIdentity extends StatelessWidget {
  const _HouseholdMemberIdentity({
    required this.member,
    this.highlighted = false,
  });

  final HouseholdMember member;
  final bool highlighted;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Row(
      children: [
        HouseholdMemberMark(name: member.personName, isHead: false, size: 32),
        const SizedBox(width: 10),
        Flexible(
          child: Text(
            member.personName,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              color: highlighted ? colors.primary : colors.onSurface,
              fontWeight: FontWeight.w600,
              letterSpacing: 0,
            ),
          ),
        ),
      ],
    );
  }
}

class _HouseholdMemberRowSurface extends StatefulWidget {
  const _HouseholdMemberRowSurface({
    required this.onOpen,
    required this.builder,
  });

  final VoidCallback onOpen;
  final Widget Function(BuildContext context, bool highlighted) builder;

  @override
  State<_HouseholdMemberRowSurface> createState() =>
      _HouseholdMemberRowSurfaceState();
}

class _HouseholdMemberRowSurfaceState
    extends State<_HouseholdMemberRowSurface> {
  var _hovered = false;
  var _focused = false;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final highlighted = _hovered || _focused;
    return Semantics(
      button: true,
      label: '查看个人档案',
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 120),
          decoration: BoxDecoration(
            color: highlighted
                ? colors.primaryContainer.withValues(alpha: 0.22)
                : Colors.transparent,
            border: Border.all(
              color: _focused
                  ? colors.primary.withValues(alpha: 0.45)
                  : Colors.transparent,
            ),
          ),
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: widget.onOpen,
              onHover: (value) => setState(() => _hovered = value),
              onFocusChange: (value) => setState(() => _focused = value),
              child: widget.builder(context, highlighted),
            ),
          ),
        ),
      ),
    );
  }
}

class _HouseholdMemberRelation extends StatelessWidget {
  const _HouseholdMemberRelation({required this.member});

  final HouseholdMember member;

  @override
  Widget build(BuildContext context) {
    final inconsistent =
        !member.isHouseholdHead &&
        member.relationToHead == HouseholdRelationOptions.head;
    final emphasized = member.isHouseholdHead || inconsistent;
    final color = emphasized
        ? const Color(0xFF92611F)
        : Theme.of(context).colorScheme.onSurface;
    return Row(
      children: [
        if (inconsistent) ...[
          const Icon(
            Icons.warning_amber_rounded,
            size: 16,
            color: Color(0xFF92611F),
          ),
          const SizedBox(width: 6),
        ],
        Flexible(
          child: Text(
            member.isHouseholdHead
                ? HouseholdRelationOptions.head
                : inconsistent
                ? '关系待核实'
                : member.relationToHead,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              color: color,
              fontWeight: emphasized ? FontWeight.w700 : FontWeight.w500,
              letterSpacing: 0,
            ),
          ),
        ),
      ],
    );
  }
}

enum _HouseholdMemberAction { updateRelation, setHead, endMembership }

class _HouseholdMemberActions extends StatelessWidget {
  const _HouseholdMemberActions({
    required this.onEndMember,
    this.onSetHead,
    this.onUpdateRelation,
  });

  final VoidCallback? onEndMember;
  final VoidCallback? onSetHead;
  final VoidCallback? onUpdateRelation;

  @override
  Widget build(BuildContext context) {
    final hasMoreActions =
        onUpdateRelation != null || onSetHead != null || onEndMember != null;
    return Center(
      child: hasMoreActions
          ? SizedBox.square(
              dimension: 30,
              child: PopupMenuButton<_HouseholdMemberAction>(
                tooltip: '更多成员操作',
                padding: EdgeInsets.zero,
                icon: const Icon(Icons.more_horiz_rounded, size: 18),
                style: _memberActionButtonStyle(context),
                constraints: const BoxConstraints(minWidth: 188, maxWidth: 220),
                onSelected: (action) {
                  switch (action) {
                    case _HouseholdMemberAction.updateRelation:
                      onUpdateRelation?.call();
                    case _HouseholdMemberAction.setHead:
                      onSetHead?.call();
                    case _HouseholdMemberAction.endMembership:
                      onEndMember?.call();
                  }
                },
                itemBuilder: (context) => [
                  if (onUpdateRelation != null)
                    const PopupMenuItem(
                      value: _HouseholdMemberAction.updateRelation,
                      height: 40,
                      child: _HouseholdMemberMenuLabel(
                        icon: Icons.account_tree_outlined,
                        label: '修改户内关系',
                      ),
                    ),
                  if (onSetHead != null)
                    const PopupMenuItem(
                      value: _HouseholdMemberAction.setHead,
                      height: 40,
                      child: _HouseholdMemberMenuLabel(
                        icon: Icons.workspace_premium_outlined,
                        label: '设为户主',
                      ),
                    ),
                  if (onUpdateRelation != null || onSetHead != null)
                    const PopupMenuDivider(height: 8),
                  if (onEndMember != null)
                    const PopupMenuItem(
                      value: _HouseholdMemberAction.endMembership,
                      height: 40,
                      child: _HouseholdMemberMenuLabel(
                        icon: Icons.person_remove_outlined,
                        label: '移出当前家庭',
                        destructive: true,
                      ),
                    ),
                ],
              ),
            )
          : const SizedBox.square(dimension: 30),
    );
  }
}

ButtonStyle _memberActionButtonStyle(BuildContext context) {
  final colors = Theme.of(context).colorScheme;
  return ButtonStyle(
    minimumSize: const WidgetStatePropertyAll(Size.zero),
    maximumSize: const WidgetStatePropertyAll(Size.infinite),
    padding: const WidgetStatePropertyAll(EdgeInsets.zero),
    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
    shape: WidgetStatePropertyAll(
      RoundedRectangleBorder(borderRadius: BorderRadius.circular(5)),
    ),
    foregroundColor: WidgetStateProperty.resolveWith((states) {
      if (states.contains(WidgetState.disabled)) {
        return colors.outline;
      }
      if (states.contains(WidgetState.hovered) ||
          states.contains(WidgetState.focused)) {
        return colors.primary;
      }
      return colors.onSurfaceVariant;
    }),
    backgroundColor: WidgetStateProperty.resolveWith((states) {
      if (states.contains(WidgetState.hovered) ||
          states.contains(WidgetState.focused)) {
        return colors.surfaceContainerHighest.withValues(alpha: 0.72);
      }
      return Colors.transparent;
    }),
  );
}

class _HouseholdMemberMenuLabel extends StatelessWidget {
  const _HouseholdMemberMenuLabel({
    required this.icon,
    required this.label,
    this.destructive = false,
  });

  final IconData icon;
  final String label;
  final bool destructive;

  @override
  Widget build(BuildContext context) {
    final color = destructive
        ? Theme.of(context).colorScheme.error
        : Theme.of(context).colorScheme.onSurface;
    return Row(
      children: [
        Icon(icon, size: 18, color: color),
        const SizedBox(width: 10),
        Text(label, style: TextStyle(color: color)),
      ],
    );
  }
}

class _HouseholdMemberCompactRow extends StatelessWidget {
  const _HouseholdMemberCompactRow({
    required this.member,
    required this.onOpen,
    required this.onEndMember,
    this.onSetHead,
    this.onUpdateRelation,
  });

  final HouseholdMember member;
  final VoidCallback onOpen;
  final VoidCallback? onEndMember;
  final VoidCallback? onSetHead;
  final VoidCallback? onUpdateRelation;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return _HouseholdMemberRowSurface(
      onOpen: onOpen,
      builder: (context, highlighted) => Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
        child: Row(
          children: [
            HouseholdMemberMark(
              name: member.personName,
              isHead: false,
              size: 34,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    member.personName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: highlighted
                          ? theme.colorScheme.primary
                          : theme.colorScheme.onSurface,
                      fontWeight: FontWeight.w600,
                      letterSpacing: 0,
                    ),
                  ),
                  const SizedBox(height: 5),
                  Row(
                    children: [
                      Flexible(child: _HouseholdMemberRelation(member: member)),
                      const SizedBox(width: 8),
                      Text(
                        '自 ${_formatDate(member.effectiveFrom)}',
                        style: theme.textTheme.bodySmall,
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(width: 6),
            _HouseholdMemberActions(
              onSetHead: onSetHead,
              onUpdateRelation: onUpdateRelation,
              onEndMember: onEndMember,
            ),
          ],
        ),
      ),
    );
  }
}

class _HouseholdForm extends ConsumerStatefulWidget {
  const _HouseholdForm();

  @override
  ConsumerState<_HouseholdForm> createState() => _HouseholdFormState();
}

class _HouseholdFormState extends ConsumerState<_HouseholdForm> {
  final _householdNoController = TextEditingController();
  final _registeredAddressController = TextEditingController();
  final _currentAddressController = TextEditingController();

  String? _villageId;
  HouseholdPersonCandidate? _headCandidate;
  String? _error;
  var _isSaving = false;

  @override
  void dispose() {
    _householdNoController.dispose();
    _registeredAddressController.dispose();
    _currentAddressController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final villages = ref.watch(villageOptionsProvider);

    return villages.when(
      data: (villageItems) {
        if (villageItems.isEmpty) {
          return const HouseholdStatePanel(
            icon: Icons.location_off_outlined,
            title: '暂无可用行政村',
            message: '请先完成行政村基础数据配置，再新建家庭档案。',
          );
        }
        _villageId ??= villageItems.first.id;
        return _buildForm(context, villageItems);
      },
      loading: () => const HouseholdSection(
        title: '基础档案',
        icon: Icons.assignment_outlined,
        child: SizedBox(
          height: 180,
          child: Center(child: CircularProgressIndicator()),
        ),
      ),
      error: (error, stackTrace) => HouseholdStatePanel(
        icon: Icons.error_outline_rounded,
        title: '村级数据加载失败',
        message: '$error',
        isError: true,
      ),
    );
  }

  Widget _buildForm(BuildContext context, List<VillageOption> villages) {
    return Column(
      children: [
        HouseholdSection(
          title: '基础档案',
          subtitle: '户号和所属村用于唯一识别家庭',
          icon: Icons.assignment_outlined,
          child: LayoutBuilder(
            builder: (context, constraints) {
              final compact = constraints.maxWidth < 700;
              final householdNo = TextField(
                controller: _householdNoController,
                enabled: !_isSaving,
                decoration: const InputDecoration(
                  labelText: '户号',
                  hintText: '请输入家庭户号',
                  prefixIcon: Icon(Icons.numbers_rounded, size: 20),
                ),
              );
              final village = DropdownButtonFormField<String>(
                initialValue: _villageId,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: '所属村',
                  prefixIcon: Icon(Icons.location_on_outlined, size: 20),
                ),
                items: [
                  for (final village in villages)
                    DropdownMenuItem(
                      value: village.id,
                      child: Text(village.name),
                    ),
                ],
                onChanged: _isSaving
                    ? null
                    : (value) => setState(() {
                        _villageId = value;
                        _headCandidate = null;
                      }),
              );
              final registeredAddress = TextField(
                controller: _registeredAddressController,
                enabled: !_isSaving,
                decoration: const InputDecoration(
                  labelText: '户籍地址',
                  hintText: '选填',
                  prefixIcon: Icon(Icons.location_city_outlined, size: 20),
                ),
              );
              final currentAddress = TextField(
                controller: _currentAddressController,
                enabled: !_isSaving,
                decoration: const InputDecoration(
                  labelText: '现住址',
                  hintText: '选填',
                  prefixIcon: Icon(Icons.home_outlined, size: 20),
                ),
              );

              if (compact) {
                return Column(
                  children: [
                    householdNo,
                    const SizedBox(height: 12),
                    village,
                    const SizedBox(height: 12),
                    registeredAddress,
                    const SizedBox(height: 12),
                    currentAddress,
                  ],
                );
              }
              return Column(
                children: [
                  Row(
                    children: [
                      Expanded(child: householdNo),
                      const SizedBox(width: 12),
                      Expanded(child: village),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(child: registeredAddress),
                      const SizedBox(width: 12),
                      Expanded(child: currentAddress),
                    ],
                  ),
                ],
              );
            },
          ),
        ),
        const SizedBox(height: 14),
        HouseholdSection(
          title: '初始户主',
          subtitle: '仅显示所选村内尚未加入其他家庭的人员',
          icon: Icons.workspace_premium_outlined,
          child: _HouseholdPersonPicker(
            key: ValueKey('household-head-${_villageId ?? 'none'}'),
            villageId: _villageId,
            selected: _headCandidate,
            enabled: !_isSaving,
            label: '户主（可选）',
            selectedRoleLabel: '初始户主',
            selectedIsHead: true,
            onSelected: (candidate) =>
                setState(() => _headCandidate = candidate),
          ),
        ),
        if (_error != null) ...[
          const SizedBox(height: 14),
          HouseholdInlineError(_error!),
        ],
        const SizedBox(height: 18),
        Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            TextButton(
              onPressed: _isSaving ? null : () => context.go('/app/households'),
              child: const Text('取消'),
            ),
            const SizedBox(width: 8),
            FilledButton.icon(
              onPressed: _isSaving || _villageId == null ? null : _save,
              icon: _isSaving
                  ? const SizedBox.square(
                      dimension: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Icon(Icons.save_rounded),
              label: Text(_isSaving ? '保存中' : '保存家庭'),
            ),
          ],
        ),
      ],
    );
  }

  Future<void> _save() async {
    final writeContext = ref.read(currentWriteContextProvider);
    final villageId = _villageId;
    if (writeContext == null || villageId == null) return;

    setState(() {
      _isSaving = true;
      _error = null;
    });
    try {
      final householdId = await ref
          .read(householdServiceProvider)
          .createHousehold(
            writeContext,
            CreateHouseholdInput(
              householdNo: _householdNoController.text,
              villageId: villageId,
              registeredAddress: _registeredAddressController.text,
              currentAddress: _currentAddressController.text,
              headPersonId: _headCandidate?.id,
            ),
          );
      ref.invalidate(householdSearchProvider);
      ref.invalidate(peopleListProvider);
      if (mounted) context.go('/app/households/$householdId');
    } catch (error) {
      if (mounted) {
        setState(() {
          _isSaving = false;
          _error = '$error';
        });
      }
    }
  }
}

enum _AddMemberDialogContentMode { empty, selected, searching }

class _AdaptiveAddHouseholdMemberDialog extends StatefulWidget {
  const _AdaptiveAddHouseholdMemberDialog({required this.household});

  final HouseholdDetail household;

  @override
  State<_AdaptiveAddHouseholdMemberDialog> createState() =>
      _AdaptiveAddHouseholdMemberDialogState();
}

class _AdaptiveAddHouseholdMemberDialogState
    extends State<_AdaptiveAddHouseholdMemberDialog> {
  late double _preferredHeight;

  bool get _initiallyHasHead =>
      widget.household.members.any((member) => member.isHouseholdHead);

  @override
  void initState() {
    super.initState();
    _preferredHeight = _initiallyHasHead ? 300 : 350;
  }

  void _handleContentModeChanged(_AddMemberDialogContentMode mode) {
    final extraForMissingHead = _initiallyHasHead ? 0.0 : 50.0;
    final nextHeight = switch (mode) {
      _AddMemberDialogContentMode.empty => 300 + extraForMissingHead,
      _AddMemberDialogContentMode.selected => 370 + extraForMissingHead,
      _AddMemberDialogContentMode.searching => 560 + extraForMissingHead,
    };
    if (nextHeight == _preferredHeight) return;
    setState(() => _preferredHeight = nextHeight);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final compact = MediaQuery.sizeOf(context).width < 700;
    final availableHeight = MediaQuery.sizeOf(context).height - 48;
    final dialogHeight = _preferredHeight < availableHeight
        ? _preferredHeight
        : availableHeight;
    final content = Material(
      color: colors.surfaceContainerLowest,
      elevation: compact ? 0 : 16,
      shape: RoundedRectangleBorder(
        side: BorderSide(color: colors.outlineVariant),
        borderRadius: BorderRadius.circular(compact ? 0 : 8),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 15, 12, 14),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '添加家庭成员',
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        '${widget.household.villageName} · 同村未入户人员',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colors.onSurfaceVariant,
                          letterSpacing: 0,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                IconButton(
                  onPressed: () => Navigator.of(context).pop(),
                  tooltip: '关闭',
                  icon: const Icon(Icons.close_rounded, size: 20),
                ),
              ],
            ),
          ),
          Divider(color: colors.outlineVariant),
          Expanded(
            child: _AddHouseholdMemberForm(
              household: widget.household,
              onClose: () => Navigator.of(context).pop(),
              onContentModeChanged: _handleContentModeChanged,
            ),
          ),
        ],
      ),
    );
    if (compact) return content;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 180),
      curve: Curves.easeOutCubic,
      height: dialogHeight,
      child: content,
    );
  }
}

class _AddHouseholdMemberForm extends ConsumerStatefulWidget {
  const _AddHouseholdMemberForm({
    required this.household,
    required this.onClose,
    required this.onContentModeChanged,
  });

  final HouseholdDetail household;
  final VoidCallback onClose;
  final ValueChanged<_AddMemberDialogContentMode> onContentModeChanged;

  @override
  ConsumerState<_AddHouseholdMemberForm> createState() =>
      _AddHouseholdMemberFormState();
}

class _HouseholdPersonPicker extends ConsumerStatefulWidget {
  const _HouseholdPersonPicker({
    super.key,
    required this.villageId,
    required this.selected,
    required this.onSelected,
    required this.label,
    required this.selectedRoleLabel,
    this.onSearchActivityChanged,
    this.enabled = true,
    this.selectedIsHead = false,
  });

  final String? villageId;
  final HouseholdPersonCandidate? selected;
  final ValueChanged<HouseholdPersonCandidate?> onSelected;
  final ValueChanged<bool>? onSearchActivityChanged;
  final String label;
  final String selectedRoleLabel;
  final bool enabled;
  final bool selectedIsHead;

  @override
  ConsumerState<_HouseholdPersonPicker> createState() =>
      _HouseholdPersonPickerState();
}

class _HouseholdPersonPickerState
    extends ConsumerState<_HouseholdPersonPicker> {
  final _searchController = TextEditingController();
  final _searchFocusNode = FocusNode();
  Timer? _debounceTimer;
  String _keyword = '';

  @override
  void dispose() {
    _debounceTimer?.cancel();
    _searchController.dispose();
    _searchFocusNode.dispose();
    super.dispose();
  }

  void _onSearchChanged(String value) {
    _debounceTimer?.cancel();
    widget.onSearchActivityChanged?.call(value.trim().isNotEmpty);
    setState(() => _keyword = '');
    if (value.trim().isEmpty) {
      return;
    }
    _debounceTimer = Timer(const Duration(milliseconds: 300), () {
      if (mounted) setState(() => _keyword = value.trim());
    });
  }

  void _clearSearch({bool keepFocus = true}) {
    _debounceTimer?.cancel();
    _searchController.clear();
    widget.onSearchActivityChanged?.call(false);
    setState(() => _keyword = '');
    if (keepFocus) {
      _searchFocusNode.requestFocus();
    } else {
      _searchFocusNode.unfocus();
    }
  }

  @override
  Widget build(BuildContext context) {
    final villageId = widget.villageId?.trim() ?? '';
    final issue = _candidateSearchIssue(_keyword);
    AsyncValue<HouseholdPersonCandidateResult>? result;
    if (villageId.isNotEmpty && _keyword.isNotEmpty && issue == null) {
      result = ref.watch(
        householdPersonCandidateProvider(
          HouseholdPersonCandidateQuery(
            villageId: villageId,
            keyword: _keyword,
          ),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (widget.selected case final HouseholdPersonCandidate selected) ...[
          _SelectedHouseholdPerson(
            candidate: selected,
            roleLabel: widget.selectedRoleLabel,
            isHead: widget.selectedIsHead,
            enabled: widget.enabled,
            onClear: () => widget.onSelected(null),
          ),
          const SizedBox(height: 12),
        ],
        TextField(
          controller: _searchController,
          focusNode: _searchFocusNode,
          enabled: widget.enabled && villageId.isNotEmpty,
          onChanged: _onSearchChanged,
          decoration: InputDecoration(
            labelText: widget.label,
            hintText: '姓名、手机号或身份证号',
            isDense: true,
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 12,
              vertical: 8,
            ),
            prefixIconConstraints: const BoxConstraints(
              minWidth: 44,
              minHeight: 42,
            ),
            suffixIconConstraints: const BoxConstraints(
              minWidth: 44,
              minHeight: 42,
            ),
            prefixIcon: const Icon(Icons.person_search_outlined, size: 20),
            suffixIcon: _searchController.text.isEmpty
                ? null
                : IconButton(
                    onPressed: widget.enabled ? _clearSearch : null,
                    tooltip: '清空搜索',
                    constraints: const BoxConstraints.tightFor(
                      width: 40,
                      height: 40,
                    ),
                    padding: EdgeInsets.zero,
                    icon: const Icon(Icons.close_rounded, size: 19),
                  ),
          ),
        ),
        if (issue != null) ...[
          const SizedBox(height: 8),
          _PersonSearchMessage(
            icon: Icons.info_outline_rounded,
            message: issue,
          ),
        ] else if (result != null) ...[
          const SizedBox(height: 8),
          result.when(
            data: (value) => _HouseholdPersonResults(
              result: value,
              onSelected: (candidate) {
                widget.onSelected(candidate);
                _clearSearch(keepFocus: false);
              },
            ),
            loading: () => const LinearProgressIndicator(minHeight: 2),
            error: (error, stackTrace) => _PersonSearchMessage(
              icon: Icons.error_outline_rounded,
              message: '人员搜索失败：$error',
              isError: true,
            ),
          ),
        ],
      ],
    );
  }
}

class _SelectedHouseholdPerson extends StatelessWidget {
  const _SelectedHouseholdPerson({
    required this.candidate,
    required this.roleLabel,
    required this.isHead,
    required this.enabled,
    required this.onClear,
  });

  final HouseholdPersonCandidate candidate;
  final String roleLabel;
  final bool isHead;
  final bool enabled;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
      decoration: BoxDecoration(
        color: colors.primary.withValues(alpha: 0.06),
        border: Border.all(color: colors.primary.withValues(alpha: 0.24)),
        borderRadius: BorderRadius.circular(7),
      ),
      child: Row(
        children: [
          HouseholdMemberMark(name: candidate.name, isHead: isHead, size: 36),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        candidate.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0,
                        ),
                      ),
                    ),
                    const SizedBox(width: 7),
                    HouseholdTag(
                      label: roleLabel,
                      icon: Icons.check_rounded,
                      emphasized: isHead,
                    ),
                  ],
                ),
                const SizedBox(height: 3),
                Text(
                  candidate.detailLabel,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall,
                ),
              ],
            ),
          ),
          const SizedBox(width: 6),
          IconButton(
            onPressed: enabled ? onClear : null,
            tooltip: '移除已选人员',
            icon: const Icon(Icons.close_rounded, size: 19),
          ),
        ],
      ),
    );
  }
}

class _HouseholdPersonResults extends StatelessWidget {
  const _HouseholdPersonResults({
    required this.result,
    required this.onSelected,
  });

  final HouseholdPersonCandidateResult result;
  final ValueChanged<HouseholdPersonCandidate> onSelected;

  @override
  Widget build(BuildContext context) {
    if (result.items.isEmpty) {
      return const _PersonSearchMessage(
        icon: Icons.person_off_outlined,
        message: '没有匹配的同村未入户人员',
      );
    }
    final colors = Theme.of(context).colorScheme;
    return Container(
      constraints: const BoxConstraints(maxHeight: 286),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLowest,
        border: Border.all(color: colors.outlineVariant),
        borderRadius: BorderRadius.circular(7),
      ),
      clipBehavior: Clip.antiAlias,
      child: ListView.separated(
        shrinkWrap: true,
        itemCount: result.items.length + (result.hasMore ? 1 : 0),
        separatorBuilder: (context, index) =>
            Divider(height: 1, color: colors.outlineVariant),
        itemBuilder: (context, index) {
          if (index == result.items.length) {
            return const _PersonSearchMessage(
              icon: Icons.manage_search_rounded,
              message: '结果较多，请继续完善关键词',
              padding: EdgeInsets.symmetric(horizontal: 13, vertical: 11),
            );
          }
          final candidate = result.items[index];
          return ListTile(
            dense: true,
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 12,
              vertical: 2,
            ),
            leading: HouseholdMemberMark(
              name: candidate.name,
              isHead: false,
              size: 34,
            ),
            title: Text(
              candidate.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            subtitle: Text(
              candidate.detailLabel,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            trailing: const Icon(Icons.add_rounded, size: 19),
            onTap: () => onSelected(candidate),
          );
        },
      ),
    );
  }
}

class _PersonSearchMessage extends StatelessWidget {
  const _PersonSearchMessage({
    required this.icon,
    required this.message,
    this.isError = false,
    this.padding = const EdgeInsets.symmetric(horizontal: 2, vertical: 4),
  });

  final IconData icon;
  final String message;
  final bool isError;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = isError
        ? theme.colorScheme.error
        : theme.colorScheme.onSurfaceVariant;
    return Padding(
      padding: padding,
      child: Row(
        children: [
          Icon(icon, size: 16, color: color),
          const SizedBox(width: 7),
          Expanded(
            child: Text(
              message,
              style: theme.textTheme.bodySmall?.copyWith(
                color: color,
                letterSpacing: 0,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

String? _candidateSearchIssue(String keyword) {
  if (keyword.isEmpty) return null;
  final compact = keyword.replaceAll(RegExp(r'[\s-]'), '').toUpperCase();
  if (RegExp(r'^\d+$').hasMatch(compact)) {
    if (compact.length < 7) return '手机号至少输入 7 位';
    if (compact.length > 11 && compact.length != 15 && compact.length != 18) {
      return '请输入完整的 15 位或 18 位身份证号';
    }
  } else if (RegExp(r'^\d+X$').hasMatch(compact) && compact.length != 18) {
    return '请输入完整的 18 位身份证号';
  }
  return null;
}

class _AddHouseholdMemberFormState
    extends ConsumerState<_AddHouseholdMemberForm> {
  HouseholdPersonCandidate? _selectedCandidate;
  String _relationToHead = HouseholdRelationOptions.defaultRelation;
  String? _error;
  var _isSaving = false;
  var _isSearching = false;

  void _handleCandidateSelected(HouseholdPersonCandidate? candidate) {
    setState(() => _selectedCandidate = candidate);
    _notifyContentMode();
  }

  void _handleSearchActivityChanged(bool isSearching) {
    _isSearching = isSearching;
    _notifyContentMode();
  }

  void _notifyContentMode() {
    widget.onContentModeChanged(
      _isSearching
          ? _AddMemberDialogContentMode.searching
          : _selectedCandidate == null
          ? _AddMemberDialogContentMode.empty
          : _AddMemberDialogContentMode.selected,
    );
  }

  @override
  Widget build(BuildContext context) {
    final currentHousehold =
        ref.watch(householdDetailProvider(widget.household.id)).valueOrNull ??
        widget.household;
    final householdHasHead = currentHousehold.members.any(
      (member) => member.isHouseholdHead,
    );
    final relationOptions = HouseholdRelationOptions.selectable(
      allowHead: !householdHasHead,
    );
    if (!relationOptions.contains(_relationToHead)) {
      _relationToHead = HouseholdRelationOptions.defaultRelation;
    }

    return Column(
      children: [
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (!householdHasHead) ...[
                  const _HouseholdMaintenanceNotice(),
                  const SizedBox(height: 14),
                ],
                _HouseholdPersonPicker(
                  villageId: currentHousehold.villageId,
                  selected: _selectedCandidate,
                  enabled: !_isSaving,
                  label: '选择人员',
                  selectedRoleLabel: '待添加成员',
                  onSelected: _handleCandidateSelected,
                  onSearchActivityChanged: _handleSearchActivityChanged,
                ),
                const SizedBox(height: 14),
                DropdownButtonFormField<String>(
                  key: ValueKey('member-relation-$_relationToHead'),
                  initialValue: _relationToHead,
                  isExpanded: true,
                  decoration: InputDecoration(
                    labelText: householdHasHead ? '与户主关系' : '家庭角色',
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    prefixIconConstraints: const BoxConstraints(
                      minWidth: 44,
                      minHeight: 42,
                    ),
                    prefixIcon: const Icon(
                      Icons.account_tree_outlined,
                      size: 20,
                    ),
                  ),
                  items: [
                    for (final relation in relationOptions)
                      DropdownMenuItem(value: relation, child: Text(relation)),
                  ],
                  onChanged: _isSaving
                      ? null
                      : (value) => setState(
                          () => _relationToHead =
                              value ?? HouseholdRelationOptions.defaultRelation,
                        ),
                ),
                if (_error != null) ...[
                  const SizedBox(height: 12),
                  HouseholdInlineError(_error!),
                ],
              ],
            ),
          ),
        ),
        Divider(color: Theme.of(context).colorScheme.outlineVariant),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              TextButton(
                onPressed: _isSaving ? null : widget.onClose,
                child: const Text('取消'),
              ),
              const SizedBox(width: 8),
              FilledButton.icon(
                onPressed: _isSaving || _selectedCandidate == null
                    ? null
                    : _addMember,
                icon: _isSaving
                    ? const SizedBox.square(
                        dimension: 16,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(Icons.person_add_alt_1_rounded, size: 18),
                label: Text(_isSaving ? '添加中' : '添加成员'),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Future<void> _addMember() async {
    final writeContext = ref.read(currentWriteContextProvider);
    final candidate = _selectedCandidate;
    if (writeContext == null || candidate == null) return;
    final personId = candidate.id;
    final addingAsHead = _relationToHead == HouseholdRelationOptions.head;
    setState(() {
      _isSaving = true;
      _error = null;
    });

    try {
      await ref
          .read(householdServiceProvider)
          .addMember(
            writeContext,
            AddHouseholdMemberInput(
              householdId: widget.household.id,
              personId: personId,
              relationToHead: _relationToHead,
              isHouseholdHead: _relationToHead == HouseholdRelationOptions.head,
            ),
          );
      ref.invalidate(householdDetailProvider(widget.household.id));
      ref.invalidate(householdSearchProvider);
      ref.invalidate(householdPersonCandidateProvider);
      ref.invalidate(peopleListProvider);
      ref.invalidate(personDetailProvider(personId));
      if (mounted) {
        setState(() {
          _isSaving = false;
          _selectedCandidate = null;
          _relationToHead = HouseholdRelationOptions.defaultRelation;
        });
        _notifyContentMode();
      }
      AppNotifications.success(
        addingAsHead
            ? '${candidate.name} 已添加并设为户主。'
            : '${candidate.name} 已添加为家庭成员。',
      );
    } catch (error) {
      if (mounted) {
        setState(() {
          _isSaving = false;
          _error = '$error';
        });
      }
    }
  }
}

class _HouseholdMaintenanceNotice extends StatelessWidget {
  const _HouseholdMaintenanceNotice();

  @override
  Widget build(BuildContext context) {
    const color = Color(0xFF875C20);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 10),
      decoration: BoxDecoration(
        color: const Color(0xFFF9F1E3),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Row(
        children: [
          const Icon(Icons.workspace_premium_outlined, size: 17, color: color),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              '户主身份待确认',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: color,
                fontWeight: FontWeight.w700,
                letterSpacing: 0,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _UpdateMemberRelationDraft {
  const _UpdateMemberRelationDraft({
    required this.relationToHead,
    required this.changeReason,
  });

  final String relationToHead;
  final String changeReason;
}

class _UpdateMemberRelationDialog extends StatefulWidget {
  const _UpdateMemberRelationDialog({required this.member});

  final HouseholdMember member;

  @override
  State<_UpdateMemberRelationDialog> createState() =>
      _UpdateMemberRelationDialogState();
}

class _UpdateMemberRelationDialogState
    extends State<_UpdateMemberRelationDialog> {
  late String _relationToHead;
  String _changeReason = '';

  @override
  void initState() {
    super.initState();
    _relationToHead = widget.member.relationToHead;
  }

  @override
  Widget build(BuildContext context) {
    final canSubmit =
        _relationToHead != widget.member.relationToHead &&
        _changeReason.trim().isNotEmpty;
    return AlertDialog(
      icon: const Icon(Icons.account_tree_outlined),
      title: Text('修改 ${widget.member.personName} 的户内关系'),
      content: SizedBox(
        width: 430,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '当前关系：${widget.member.relationToHead}',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
                letterSpacing: 0,
              ),
            ),
            const SizedBox(height: 14),
            DropdownButtonFormField<String>(
              initialValue: _relationToHead,
              isExpanded: true,
              decoration: const InputDecoration(
                labelText: '与户主关系',
                prefixIcon: Icon(Icons.people_alt_outlined, size: 20),
              ),
              items: [
                for (final relation in HouseholdRelationOptions.selectable(
                  allowHead: false,
                ))
                  DropdownMenuItem(value: relation, child: Text(relation)),
              ],
              onChanged: (value) => setState(
                () => _relationToHead =
                    value ?? HouseholdRelationOptions.defaultRelation,
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              maxLength: 120,
              maxLines: 2,
              decoration: const InputDecoration(
                labelText: '变更原因',
                hintText: '例如：家庭关系信息核实更正',
                alignLabelWithHint: true,
              ),
              onChanged: (value) => setState(() => _changeReason = value),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('取消'),
        ),
        FilledButton(
          onPressed: canSubmit
              ? () => Navigator.of(context).pop(
                  _UpdateMemberRelationDraft(
                    relationToHead: _relationToHead,
                    changeReason: _changeReason.trim(),
                  ),
                )
              : null,
          child: const Text('保存变更'),
        ),
      ],
    );
  }
}

class _SetHouseholdHeadDraft {
  const _SetHouseholdHeadDraft({
    required this.relationsToNewHead,
    required this.changeReason,
  });

  final Map<String, String> relationsToNewHead;
  final String changeReason;
}

class _SetHouseholdHeadDialog extends StatefulWidget {
  const _SetHouseholdHeadDialog({
    required this.household,
    required this.newHead,
  });

  final HouseholdDetail household;
  final HouseholdMember newHead;

  @override
  State<_SetHouseholdHeadDialog> createState() =>
      _SetHouseholdHeadDialogState();
}

class _SetHouseholdHeadDialogState extends State<_SetHouseholdHeadDialog> {
  late final Map<String, String?> _relationsToNewHead;
  String _changeReason = '';

  @override
  void initState() {
    super.initState();
    _relationsToNewHead = {
      for (final member in widget.household.members)
        if (member.personId != widget.newHead.personId) member.personId: null,
    };
  }

  @override
  Widget build(BuildContext context) {
    final relatedMembers = [
      for (final member in widget.household.members)
        if (member.personId != widget.newHead.personId) member,
    ];
    final canSubmit =
        _changeReason.trim().isNotEmpty &&
        _relationsToNewHead.values.every(
          (relation) =>
              relation != null &&
              relation.trim().isNotEmpty &&
              relation != HouseholdRelationOptions.head,
        );
    return AlertDialog(
      icon: const Icon(Icons.workspace_premium_outlined),
      title: Text('将 ${widget.newHead.personName} 设为户主'),
      content: SizedBox(
        width: 560,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 480),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
                color: Theme.of(
                  context,
                ).colorScheme.surfaceContainer.withValues(alpha: 0.6),
                child: Text(
                  '户主变更后，成员关系将以新户主为基准重新生效，原关系会保留在历史记录中。',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                    letterSpacing: 0,
                  ),
                ),
              ),
              if (relatedMembers.isNotEmpty) ...[
                const SizedBox(height: 12),
                Text(
                  '确认其他成员与新户主的关系',
                  style: Theme.of(context).textTheme.labelLarge?.copyWith(
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0,
                  ),
                ),
                const SizedBox(height: 8),
                Flexible(
                  child: ListView.separated(
                    shrinkWrap: true,
                    itemCount: relatedMembers.length,
                    separatorBuilder: (context, index) =>
                        const SizedBox(height: 8),
                    itemBuilder: (context, index) {
                      final member = relatedMembers[index];
                      return Row(
                        children: [
                          SizedBox(
                            width: 150,
                            child: Text(
                              member.personName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: DropdownButtonFormField<String>(
                              key: ValueKey(
                                'head-relation-${member.personId}-${_relationsToNewHead[member.personId]}',
                              ),
                              initialValue:
                                  _relationsToNewHead[member.personId],
                              isExpanded: true,
                              decoration: const InputDecoration(
                                labelText: '与新户主关系',
                                hintText: '请选择',
                                isDense: true,
                              ),
                              items: [
                                for (final relation
                                    in HouseholdRelationOptions.selectable(
                                      allowHead: false,
                                    ))
                                  DropdownMenuItem(
                                    value: relation,
                                    child: Text(relation),
                                  ),
                              ],
                              onChanged: (value) => setState(
                                () => _relationsToNewHead[member.personId] =
                                    value ??
                                    HouseholdRelationOptions.defaultRelation,
                              ),
                            ),
                          ),
                        ],
                      );
                    },
                  ),
                ),
              ],
              const SizedBox(height: 12),
              TextField(
                maxLength: 120,
                maxLines: 2,
                decoration: const InputDecoration(
                  labelText: '变更原因',
                  hintText: '例如：原户主迁出，家庭成员确认变更',
                  alignLabelWithHint: true,
                ),
                onChanged: (value) => setState(() => _changeReason = value),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('取消'),
        ),
        FilledButton.icon(
          onPressed: canSubmit
              ? () => Navigator.of(context).pop(
                  _SetHouseholdHeadDraft(
                    relationsToNewHead: Map.unmodifiable({
                      for (final entry in _relationsToNewHead.entries)
                        entry.key: entry.value!,
                    }),
                    changeReason: _changeReason.trim(),
                  ),
                )
              : null,
          icon: const Icon(Icons.workspace_premium_outlined),
          label: const Text('确认变更'),
        ),
      ],
    );
  }
}

class _EndHouseholdMemberDialog extends StatefulWidget {
  const _EndHouseholdMemberDialog({required this.member});

  final HouseholdMember member;

  @override
  State<_EndHouseholdMemberDialog> createState() =>
      _EndHouseholdMemberDialogState();
}

class _EndHouseholdMemberDialogState extends State<_EndHouseholdMemberDialog> {
  String _changeReason = '';

  @override
  Widget build(BuildContext context) {
    final canSubmit = _changeReason.trim().isNotEmpty;
    return AlertDialog(
      icon: Icon(
        Icons.person_remove_outlined,
        color: Theme.of(context).colorScheme.error,
      ),
      title: Text('将 ${widget.member.personName} 移出当前家庭？'),
      content: SizedBox(
        width: 430,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('个人档案不会被删除，本次成员关系将结束并保留在历史记录中。'),
            const SizedBox(height: 14),
            TextField(
              autofocus: true,
              maxLength: 120,
              maxLines: 2,
              decoration: const InputDecoration(
                labelText: '移出原因',
                hintText: '例如：迁出、分户或关系登记错误',
                alignLabelWithHint: true,
              ),
              onChanged: (value) => setState(() => _changeReason = value),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('取消'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: Theme.of(context).colorScheme.error,
            foregroundColor: Theme.of(context).colorScheme.onError,
          ),
          onPressed: canSubmit
              ? () => Navigator.of(context).pop(_changeReason.trim())
              : null,
          child: const Text('确认移出'),
        ),
      ],
    );
  }
}

class _HouseholdPage extends StatelessWidget {
  const _HouseholdPage({
    required this.title,
    required this.description,
    required this.child,
    this.metadata = const [],
  });

  final String title;
  final String description;
  final List<WorkbenchPageMeta> metadata;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return WorkbenchPageScaffold(
      title: title,
      description: description,
      type: WorkbenchPageType.detail,
      parentLabel: '家庭管理',
      onBack: () => context.go('/app/households'),
      backTooltip: '返回家庭管理',
      metadata: metadata,
      children: [child],
    );
  }
}

String _displayText(String? value) {
  final normalized = value?.trim();
  return normalized == null || normalized.isEmpty ? '未登记' : normalized;
}

bool _isBlank(String? value) => value == null || value.trim().isEmpty;

String _formatDate(DateTime value) {
  final local = value.toLocal();
  final month = local.month.toString().padLeft(2, '0');
  final day = local.day.toString().padLeft(2, '0');
  return '${local.year}-$month-$day';
}

String _membershipChangeReasonLabel(String reason) {
  final normalized = reason.trim();
  return normalized == 'manual' ? '手工维护' : normalized;
}

String _formatMembershipEnd(DateTime? value) {
  return value == null ? '结束时间待核实' : _formatDate(value);
}

String _householdStatusLabel(String status) {
  return switch (status) {
    'active' => '正常',
    'merged' => '已合户',
    'split' => '已分户',
    'moved_out' => '已迁出',
    'disabled' => '已停用',
    _ => '状态待确认',
  };
}

IconData _householdStatusIcon(String status) {
  return switch (status) {
    'active' => Icons.check_circle_outline_rounded,
    'merged' => Icons.call_merge_rounded,
    'split' => Icons.call_split_rounded,
    'moved_out' => Icons.move_up_outlined,
    'disabled' => Icons.block_outlined,
    _ => Icons.info_outline_rounded,
  };
}
