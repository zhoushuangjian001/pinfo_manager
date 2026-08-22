import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../shared/page_layout/workbench_page_scaffold.dart';

class DataManagementPage extends StatelessWidget {
  const DataManagementPage({super.key});

  static const _sections = [
    _FunctionSectionData(
      title: '日常维护',
      functions: [
        _DataFunction(
          title: '数据体检',
          description: '检查数据包完整性和数据异常',
          icon: Icons.health_and_safety_outlined,
          route: '/app/data/health',
        ),
        _DataFunction(
          title: '数据备份',
          description: '创建并校验本地恢复点',
          icon: Icons.backup_outlined,
          route: '/app/data/backup',
        ),
        _DataFunction(
          title: '双 U盘同步',
          description: '合并其他副本的数据变更',
          icon: Icons.sync_rounded,
          route: '/app/data/sync',
        ),
      ],
    ),
    _FunctionSectionData(
      title: '恢复与迁移',
      functions: [
        _DataFunction(
          title: '数据恢复',
          description: '从已有备份恢复数据包',
          icon: Icons.restore_rounded,
          route: '/app/data/restore',
        ),
        _DataFunction(
          title: '数据迁移',
          description: '迁移数据包并保留副本链路',
          icon: Icons.drive_file_move_outlined,
          route: '/app/data/migrate',
        ),
      ],
    ),
    _FunctionSectionData(
      title: '记录与配置',
      functions: [
        _DataFunction(
          title: '审计日志',
          description: '查看数据操作和变更记录',
          icon: Icons.fact_check_outlined,
          route: '/app/audit',
        ),
        _DataFunction(
          title: '系统设置',
          description: '管理数据包和安全配置',
          icon: Icons.settings_outlined,
          route: '/app/settings',
        ),
      ],
    ),
  ];

  @override
  Widget build(BuildContext context) {
    return WorkbenchPageScaffold(
      title: '数据管理',
      description: '执行数据体检、备份同步、恢复迁移和安全管理。',
      icon: Icons.folder_copy_outlined,
      type: WorkbenchPageType.dashboard,
      children: [
        for (var index = 0; index < _sections.length; index++) ...[
          _FunctionSection(section: _sections[index]),
          if (index < _sections.length - 1) const SizedBox(height: 24),
        ],
      ],
    );
  }
}

class _FunctionSectionData {
  const _FunctionSectionData({required this.title, required this.functions});

  final String title;
  final List<_DataFunction> functions;
}

class _DataFunction {
  const _DataFunction({
    required this.title,
    required this.description,
    required this.icon,
    required this.route,
  });

  final String title;
  final String description;
  final IconData icon;
  final String route;
}

class _FunctionSection extends StatelessWidget {
  const _FunctionSection({required this.section});

  final _FunctionSectionData section;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(
              width: 3,
              height: 16,
              decoration: BoxDecoration(
                color: colorScheme.primary,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(width: 9),
            Text(
              section.title,
              style: Theme.of(
                context,
              ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
            ),
          ],
        ),
        const SizedBox(height: 10),
        LayoutBuilder(
          builder: (context, constraints) {
            final columns = constraints.maxWidth >= 840
                ? 3
                : constraints.maxWidth >= 520
                ? 2
                : 1;
            const spacing = 12.0;
            final width =
                (constraints.maxWidth - spacing * (columns - 1)) / columns;
            return Wrap(
              key: ValueKey('data-function-grid-$columns-columns'),
              spacing: spacing,
              runSpacing: spacing,
              children: [
                for (final function in section.functions)
                  SizedBox(
                    width: width,
                    height: 94,
                    child: _FunctionCard(function: function),
                  ),
              ],
            );
          },
        ),
      ],
    );
  }
}

class _FunctionCard extends StatelessWidget {
  const _FunctionCard({required this.function});

  final _DataFunction function;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Material(
      key: ValueKey('data-function-${function.route}'),
      color: colorScheme.surfaceContainerLowest,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(8),
        side: BorderSide(color: colorScheme.outlineVariant),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => context.go(function.route),
        hoverColor: colorScheme.primary.withValues(alpha: 0.045),
        focusColor: colorScheme.primary.withValues(alpha: 0.065),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 14),
          child: Row(
            children: [
              DecoratedBox(
                decoration: BoxDecoration(
                  color: colorScheme.surfaceContainer,
                  borderRadius: BorderRadius.circular(7),
                ),
                child: SizedBox(
                  width: 40,
                  height: 40,
                  child: Icon(
                    function.icon,
                    size: 21,
                    color: colorScheme.primary,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      function.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      function.description,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Icon(
                Icons.chevron_right_rounded,
                size: 20,
                color: colorScheme.outline,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
