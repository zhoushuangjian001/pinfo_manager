import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../session/package_session.dart';

class AppShell extends ConsumerWidget {
  const AppShell({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(packageSessionControllerProvider);
    final location = GoRouterState.of(context).uri.path;
    final destinations = _destinations;
    final selectedIndex = _selectedIndex(location);

    return Scaffold(
      body: Row(
        children: [
          _WorkbenchSidebar(
            session: session,
            destinations: destinations,
            selectedIndex: selectedIndex,
            onDestinationSelected: (index) =>
                context.go(destinations[index].route),
          ),
          Expanded(
            child: Column(
              children: [
                _ShellHeader(session: session, location: location),
                Expanded(
                  child: Material(
                    color: Theme.of(context).colorScheme.surface,
                    child: SizedBox.expand(child: child),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  int _selectedIndex(String location) {
    if (location.startsWith('/app/people')) return 1;
    if (location.startsWith('/app/households')) return 2;
    if (location.startsWith('/app/annual')) return 3;
    if (location.startsWith('/app/query')) return 4;
    if (location.startsWith('/app/batch')) return 5;
    if (location.startsWith('/app/reports')) return 6;
    if (location.startsWith('/app/attachments')) return 7;
    if (location.startsWith('/app/data')) return 8;
    if (location.startsWith('/app/audit')) return -1;
    if (location.startsWith('/app/settings')) return 9;
    return 0;
  }

  static const _destinations = [
    _ShellDestination(
      route: '/app/dashboard/town',
      icon: Icons.dashboard_outlined,
      selectedIcon: Icons.dashboard,
      label: '看板',
    ),
    _ShellDestination(
      route: '/app/people',
      icon: Icons.people_outline,
      selectedIcon: Icons.people,
      label: '人员',
    ),
    _ShellDestination(
      route: '/app/households',
      icon: Icons.home_work_outlined,
      selectedIcon: Icons.home_work,
      label: '家庭',
    ),
    _ShellDestination(
      route: '/app/annual',
      icon: Icons.event_repeat_outlined,
      selectedIcon: Icons.event_repeat,
      label: '年度',
    ),
    _ShellDestination(
      route: '/app/query',
      icon: Icons.manage_search_outlined,
      selectedIcon: Icons.manage_search,
      label: '查询',
    ),
    _ShellDestination(
      route: '/app/batch',
      icon: Icons.playlist_add_check_outlined,
      selectedIcon: Icons.playlist_add_check,
      label: '批量',
    ),
    _ShellDestination(
      route: '/app/reports',
      icon: Icons.description_outlined,
      selectedIcon: Icons.description,
      label: '报表',
    ),
    _ShellDestination(
      route: '/app/attachments',
      icon: Icons.attach_file_outlined,
      selectedIcon: Icons.attach_file,
      label: '附件',
    ),
    _ShellDestination(
      route: '/app/data',
      icon: Icons.folder_copy_outlined,
      selectedIcon: Icons.folder_copy,
      label: '数据',
    ),
    _ShellDestination(
      route: '/app/settings',
      icon: Icons.settings_outlined,
      selectedIcon: Icons.settings,
      label: '设置',
    ),
  ];
}

class _ShellDestination {
  const _ShellDestination({
    required this.route,
    required this.icon,
    required this.selectedIcon,
    required this.label,
  });

  final String route;
  final IconData icon;
  final IconData selectedIcon;
  final String label;
}

class _WorkbenchSidebar extends StatelessWidget {
  const _WorkbenchSidebar({
    required this.session,
    required this.destinations,
    required this.selectedIndex,
    required this.onDestinationSelected,
  });

  final PackageSessionState session;
  final List<_ShellDestination> destinations;
  final int selectedIndex;
  final ValueChanged<int> onDestinationSelected;

  static const _groups = [
    _SidebarGroup(label: '总览', indexes: [0]),
    _SidebarGroup(label: '基础台账', indexes: [1, 2, 3]),
    _SidebarGroup(label: '查询处理', indexes: [4, 5, 6]),
    _SidebarGroup(label: '资料与安全', indexes: [7, 8, 9]),
  ];

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return SizedBox(
      width: 232,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: colorScheme.surfaceContainerLowest,
          border: Border(right: BorderSide(color: colorScheme.outlineVariant)),
        ),
        child: SafeArea(
          bottom: false,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
                child: _SidebarPackageHeader(session: session),
              ),
              Divider(
                height: 1,
                indent: 14,
                endIndent: 14,
                color: colorScheme.outlineVariant,
              ),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(10, 12, 10, 14),
                  children: [
                    for (final group in _groups) ...[
                      _SidebarSectionLabel(label: group.label),
                      const SizedBox(height: 6),
                      for (final index in group.indexes)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 4),
                          child: _SidebarDestinationButton(
                            destination: destinations[index],
                            selected: index == selectedIndex,
                            onTap: () => onDestinationSelected(index),
                          ),
                        ),
                      const SizedBox(height: 12),
                    ],
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
                child: _SidebarReplicaStatus(replicaId: session.replicaId),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SidebarGroup {
  const _SidebarGroup({required this.label, required this.indexes});

  final String label;
  final List<int> indexes;
}

class _SidebarPackageHeader extends StatelessWidget {
  const _SidebarPackageHeader({required this.session});

  final PackageSessionState session;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Row(
      children: [
        DecoratedBox(
          decoration: BoxDecoration(
            color: colorScheme.primary,
            borderRadius: BorderRadius.circular(8),
          ),
          child: const SizedBox(
            width: 38,
            height: 38,
            child: Icon(Icons.storage_rounded, color: Colors.white, size: 20),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                session.townName ?? '乡镇人口库',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                session.packageName ?? '未打开数据包',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: const Color(0xFF667269),
                  fontSize: 12,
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

class _SidebarSectionLabel extends StatelessWidget {
  const _SidebarSectionLabel({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 0, 10, 0),
      child: Text(
        label,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
          color: const Color(0xFF7A867D),
          fontSize: 11,
          fontWeight: FontWeight.w700,
          letterSpacing: 0,
        ),
      ),
    );
  }
}

class _SidebarReplicaStatus extends StatelessWidget {
  const _SidebarReplicaStatus({required this.replicaId});

  final String? replicaId;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final text = replicaId == null
        ? '未载入副本'
        : '当前副本 ${_shortReplicaId(replicaId!)}';
    return DecoratedBox(
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerLow,
        border: Border.all(color: colorScheme.outlineVariant),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
        child: Row(
          children: [
            Icon(
              Icons.usb_rounded,
              size: 16,
              color: replicaId == null
                  ? const Color(0xFF7A867D)
                  : colorScheme.secondary,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                text,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: const Color(0xFF58665C),
                  fontFeatures: const [FontFeature.tabularFigures()],
                  letterSpacing: 0,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _shortReplicaId(String replicaId) {
    return replicaId.length <= 8 ? replicaId : replicaId.substring(0, 8);
  }
}

class _SidebarDestinationButton extends StatefulWidget {
  const _SidebarDestinationButton({
    required this.destination,
    required this.selected,
    required this.onTap,
  });

  final _ShellDestination destination;
  final bool selected;
  final VoidCallback onTap;

  @override
  State<_SidebarDestinationButton> createState() =>
      _SidebarDestinationButtonState();
}

class _SidebarDestinationButtonState extends State<_SidebarDestinationButton> {
  var _hovered = false;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final selected = widget.selected;
    final background = selected
        ? const Color(0xFFEAF2E8)
        : _hovered
        ? const Color(0xFFF3F6F1)
        : Colors.transparent;
    final foreground = selected ? colorScheme.primary : const Color(0xFF435047);

    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: Material(
        color: background,
        borderRadius: BorderRadius.circular(8),
        child: InkWell(
          borderRadius: BorderRadius.circular(8),
          onTap: widget.onTap,
          child: SizedBox(
            height: 42,
            child: Row(
              children: [
                AnimatedContainer(
                  duration: const Duration(milliseconds: 120),
                  width: 3,
                  height: selected ? 24 : 0,
                  decoration: BoxDecoration(
                    color: selected ? colorScheme.primary : Colors.transparent,
                    borderRadius: const BorderRadius.horizontal(
                      right: Radius.circular(3),
                    ),
                  ),
                ),
                const SizedBox(width: 9),
                Icon(
                  selected
                      ? widget.destination.selectedIcon
                      : widget.destination.icon,
                  size: 19,
                  color: foreground,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    widget.destination.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.labelMedium?.copyWith(
                      color: foreground,
                      fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                      letterSpacing: 0,
                    ),
                  ),
                ),
                if (selected) ...[
                  const SizedBox(width: 8),
                  Icon(
                    Icons.chevron_right_rounded,
                    size: 18,
                    color: colorScheme.primary,
                  ),
                  const SizedBox(width: 8),
                ] else
                  const SizedBox(width: 12),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ShellHeader extends ConsumerWidget {
  const _ShellHeader({required this.session, required this.location});

  final PackageSessionState session;
  final String location;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colorScheme = Theme.of(context).colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerLowest,
        border: Border(bottom: BorderSide(color: colorScheme.outlineVariant)),
      ),
      child: SizedBox(
        height: 50,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Row(
            children: [
              Icon(
                Icons.account_tree_outlined,
                size: 18,
                color: colorScheme.primary,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  _contextLabel(location),
                  style: Theme.of(context).textTheme.labelLarge?.copyWith(
                    color: const Color(0xFF435047),
                    letterSpacing: 0,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 12),
              _HeaderUtilityRail(
                userLabel: session.userDisplayName ?? '未登录',
                onClosePackage: () {
                  ref
                      .read(packageSessionControllerProvider.notifier)
                      .closePackage();
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _contextLabel(String path) {
    if (path.startsWith('/app/dashboard')) return '总览 / 看板';
    if (path.startsWith('/app/people')) return '基础台账 / 人员';
    if (path.startsWith('/app/households')) return '基础台账 / 家庭';
    if (path.startsWith('/app/annual')) return '基础台账 / 年度';
    if (path.startsWith('/app/query')) return '查询处理 / 高级查询';
    if (path.startsWith('/app/batch')) return '查询处理 / 批量处理';
    if (path.startsWith('/app/reports')) return '查询处理 / 报表';
    if (path.startsWith('/app/attachments')) return '资料与安全 / 附件';
    if (path.startsWith('/app/audit')) return '数据管理 / 审计日志';
    if (path.startsWith('/app/data')) return '资料与安全 / 数据';
    if (path.startsWith('/app/settings')) return '资料与安全 / 设置';
    return '人口信息工作台';
  }
}

class _HeaderUtilityRail extends StatelessWidget {
  const _HeaderUtilityRail({
    required this.userLabel,
    required this.onClosePackage,
  });

  final String userLabel;
  final VoidCallback onClosePackage;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return DecoratedBox(
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(8),
      ),
      child: DecoratedBox(
        position: DecorationPosition.foreground,
        decoration: BoxDecoration(
          border: Border.all(color: colorScheme.outlineVariant),
          borderRadius: BorderRadius.circular(8),
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: Material(
            color: Colors.transparent,
            child: SizedBox(
              height: 38,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _HeaderUtilityLabel(
                    icon: Icons.person_outline_rounded,
                    label: userLabel,
                    width: 104,
                  ),
                  const _HeaderUtilityDivider(),
                  const _HeaderDateTimeSegment(),
                  const _HeaderUtilityDivider(),
                  _HeaderClosePackageAction(onPressed: onClosePackage),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _HeaderUtilityLabel extends StatelessWidget {
  const _HeaderUtilityLabel({
    required this.icon,
    required this.label,
    required this.width,
  });

  final IconData icon;
  final String label;
  final double width;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return SizedBox(
      width: width,
      height: double.infinity,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10),
        child: Row(
          children: [
            Icon(icon, size: 16, color: colorScheme.primary),
            const SizedBox(width: 7),
            Expanded(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.labelMedium?.copyWith(
                  color: const Color(0xFF25352B),
                  fontWeight: FontWeight.w700,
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

class _HeaderUtilityDivider extends StatelessWidget {
  const _HeaderUtilityDivider();

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 1,
      height: 20,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.outlineVariant,
        ),
      ),
    );
  }
}

class _HeaderDateTimeSegment extends StatefulWidget {
  const _HeaderDateTimeSegment();

  @override
  State<_HeaderDateTimeSegment> createState() => _HeaderDateTimeSegmentState();
}

class _HeaderDateTimeSegmentState extends State<_HeaderDateTimeSegment> {
  Timer? _timer;
  late DateTime _now;

  @override
  void initState() {
    super.initState();
    _now = DateTime.now();
    _scheduleNextTick();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final dateTimeText = _dateTimeText(_now);
    final weekdayText = _weekdayText(_now.weekday);
    final textTheme = Theme.of(context).textTheme;

    return Semantics(
      label: '当前时间 $dateTimeText $weekdayText',
      child: SizedBox(
        width: 216,
        height: double.infinity,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10),
          child: Row(
            children: [
              Icon(
                Icons.calendar_month_outlined,
                size: 16,
                color: colorScheme.primary,
              ),
              const SizedBox(width: 7),
              Expanded(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    '$dateTimeText $weekdayText',
                    maxLines: 1,
                    style: textTheme.labelMedium?.copyWith(
                      color: const Color(0xFF25352B),
                      fontWeight: FontWeight.w800,
                      fontFeatures: const [FontFeature.tabularFigures()],
                      letterSpacing: 0,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _scheduleNextTick() {
    final delay = Duration(milliseconds: 1000 - _now.millisecond);
    _timer = Timer(delay, () {
      if (!mounted) return;
      setState(() => _now = DateTime.now());
      _scheduleNextTick();
    });
  }

  String _dateTimeText(DateTime value) {
    return '${value.year}年${_twoDigits(value.month)}月'
        '${_twoDigits(value.day)}日 ${_twoDigits(value.hour)}:'
        '${_twoDigits(value.minute)}:${_twoDigits(value.second)}';
  }

  String _weekdayText(int weekday) {
    return const {
      DateTime.monday: '星期一',
      DateTime.tuesday: '星期二',
      DateTime.wednesday: '星期三',
      DateTime.thursday: '星期四',
      DateTime.friday: '星期五',
      DateTime.saturday: '星期六',
      DateTime.sunday: '星期日',
    }[weekday]!;
  }

  String _twoDigits(int value) => value.toString().padLeft(2, '0');
}

class _HeaderClosePackageAction extends StatefulWidget {
  const _HeaderClosePackageAction({required this.onPressed});

  final VoidCallback onPressed;

  @override
  State<_HeaderClosePackageAction> createState() =>
      _HeaderClosePackageActionState();
}

class _HeaderClosePackageActionState extends State<_HeaderClosePackageAction> {
  var _hovered = false;

  @override
  Widget build(BuildContext context) {
    final errorColor = Theme.of(context).colorScheme.error;
    final foreground = _hovered ? errorColor : const Color(0xFF5F3C38);

    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: InkWell(
        onTap: widget.onPressed,
        hoverColor: const Color(0xFFFFF2F0),
        splashColor: const Color(0xFFFFE0DB),
        child: SizedBox(
          width: 112,
          height: double.infinity,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: Row(
              children: [
                Icon(Icons.eject_rounded, size: 16, color: foreground),
                const SizedBox(width: 7),
                Expanded(
                  child: Text(
                    '关闭数据包',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.labelMedium?.copyWith(
                      color: foreground,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0,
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
