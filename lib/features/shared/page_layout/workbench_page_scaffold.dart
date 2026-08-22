import 'package:flutter/material.dart';

enum WorkbenchPageType { collection, dashboard, workflow, detail }

class WorkbenchPageMeta {
  const WorkbenchPageMeta({
    required this.label,
    required this.value,
    this.icon,
  });

  final String label;
  final String value;
  final IconData? icon;
}

class WorkbenchPageScaffold extends StatelessWidget {
  const WorkbenchPageScaffold({
    super.key,
    required this.title,
    required this.description,
    this.icon,
    this.type = WorkbenchPageType.collection,
    this.parentLabel,
    this.onBack,
    this.showBackButton = false,
    this.backTooltip = '返回',
    this.backButtonKey,
    this.metadata = const [],
    this.primaryAction,
    this.secondaryActions = const [],
    this.children = const [],
  });

  final String title;
  final String description;
  final IconData? icon;
  final WorkbenchPageType type;
  final String? parentLabel;
  final VoidCallback? onBack;
  final bool showBackButton;
  final String backTooltip;
  final Key? backButtonKey;
  final List<WorkbenchPageMeta> metadata;
  final Widget? primaryAction;
  final List<Widget> secondaryActions;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = constraints.maxWidth < 600;
        final horizontalPadding = compact ? 16.0 : 28.0;
        final topPadding = compact ? 18.0 : 24.0;
        return ListView(
          padding: EdgeInsets.fromLTRB(
            horizontalPadding,
            topPadding,
            horizontalPadding,
            32,
          ),
          children: [
            WorkbenchPageHeader(
              title: title,
              description: description,
              icon: icon,
              type: type,
              parentLabel: parentLabel,
              onBack: onBack,
              showBackButton: showBackButton,
              backTooltip: backTooltip,
              backButtonKey: backButtonKey,
              metadata: metadata,
              primaryAction: primaryAction,
              secondaryActions: secondaryActions,
            ),
            const SizedBox(height: 24),
            if (children.isEmpty)
              const _EmptyImplementationNotice()
            else
              ...children,
          ],
        );
      },
    );
  }
}

class WorkbenchPageHeader extends StatelessWidget {
  const WorkbenchPageHeader({
    super.key,
    required this.title,
    required this.description,
    this.icon,
    this.type = WorkbenchPageType.collection,
    this.parentLabel,
    this.onBack,
    this.showBackButton = false,
    this.backTooltip = '返回',
    this.backButtonKey,
    this.metadata = const [],
    this.primaryAction,
    this.secondaryActions = const [],
  });

  final String title;
  final String description;
  final IconData? icon;
  final WorkbenchPageType type;
  final String? parentLabel;
  final VoidCallback? onBack;
  final bool showBackButton;
  final String backTooltip;
  final Key? backButtonKey;
  final List<WorkbenchPageMeta> metadata;
  final Widget? primaryAction;
  final List<Widget> secondaryActions;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final accent = _accentColor(theme.colorScheme);
    final allActions = <Widget>[...secondaryActions, ?primaryAction];

    return LayoutBuilder(
      builder: (context, constraints) {
        final stacked = constraints.maxWidth < 820;
        final identity = _HeaderIdentity(
          title: title,
          description: description,
          icon: icon,
          accent: accent,
          parentLabel: parentLabel,
          onBack: onBack,
          showBackButton: showBackButton,
          backTooltip: backTooltip,
          backButtonKey: backButtonKey,
          metadata: metadata,
        );
        final actionBar = Wrap(
          spacing: 8,
          runSpacing: 8,
          alignment: WrapAlignment.end,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: allActions,
        );

        if (stacked) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              identity,
              if (allActions.isNotEmpty) ...[
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  child: Align(
                    alignment: Alignment.centerRight,
                    child: actionBar,
                  ),
                ),
              ],
            ],
          );
        }

        return Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Expanded(child: identity),
            if (allActions.isNotEmpty) ...[
              const SizedBox(width: 24),
              ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: constraints.maxWidth * 0.48,
                ),
                child: actionBar,
              ),
            ],
          ],
        );
      },
    );
  }

  Color _accentColor(ColorScheme colors) {
    return switch (type) {
      WorkbenchPageType.collection => colors.primary,
      WorkbenchPageType.dashboard => colors.secondary,
      WorkbenchPageType.workflow => const Color(0xFF8A5B20),
      WorkbenchPageType.detail => const Color(0xFF455D72),
    };
  }
}

class _HeaderIdentity extends StatelessWidget {
  const _HeaderIdentity({
    required this.title,
    required this.description,
    required this.icon,
    required this.accent,
    required this.parentLabel,
    required this.onBack,
    required this.showBackButton,
    required this.backTooltip,
    required this.backButtonKey,
    required this.metadata,
  });

  final String title;
  final String description;
  final IconData? icon;
  final Color accent;
  final String? parentLabel;
  final VoidCallback? onBack;
  final bool showBackButton;
  final String backTooltip;
  final Key? backButtonKey;
  final List<WorkbenchPageMeta> metadata;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final showBack = showBackButton || onBack != null;
    final showIconTile = !showBack && icon != null;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (showBack) ...[
          SizedBox.square(
            dimension: 40,
            child: IconButton.outlined(
              key: backButtonKey,
              tooltip: backTooltip,
              onPressed: onBack,
              icon: const Icon(Icons.arrow_back_rounded, size: 19),
              style: IconButton.styleFrom(
                foregroundColor: theme.colorScheme.primary,
                side: BorderSide(color: theme.colorScheme.outlineVariant),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
            ),
          ),
          const SizedBox(width: 14),
        ] else if (showIconTile) ...[
          DecoratedBox(
            decoration: BoxDecoration(
              color: accent.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(6),
            ),
            child: SizedBox.square(
              dimension: 40,
              child: Icon(icon, color: accent, size: 21),
            ),
          ),
          const SizedBox(width: 14),
        ],
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (parentLabel != null) ...[
                Text(
                  parentLabel!,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: accent,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0,
                  ),
                ),
                const SizedBox(height: 3),
              ],
              Semantics(
                header: true,
                child: Text(
                  title,
                  style: theme.textTheme.headlineSmall?.copyWith(
                    height: 1.15,
                    letterSpacing: 0,
                  ),
                ),
              ),
              if (description.isNotEmpty) ...[
                const SizedBox(height: 7),
                Text(
                  description,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: const Color(0xFF667269),
                    height: 1.4,
                    letterSpacing: 0,
                  ),
                ),
              ],
              if (metadata.isNotEmpty) ...[
                const SizedBox(height: 9),
                _HeaderMetadata(items: metadata, accent: accent),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _HeaderMetadata extends StatelessWidget {
  const _HeaderMetadata({required this.items, required this.accent});

  final List<WorkbenchPageMeta> items;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.bodySmall?.copyWith(
      color: const Color(0xFF58665C),
      letterSpacing: 0,
    );
    return Wrap(
      spacing: 10,
      runSpacing: 6,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        for (var index = 0; index < items.length; index++) ...[
          if (index > 0)
            const Text('·', style: TextStyle(color: Color(0xFF96A294))),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (items[index].icon != null) ...[
                Icon(items[index].icon, size: 14, color: accent),
                const SizedBox(width: 5),
              ],
              Text('${items[index].label} ', style: style),
              Text(
                items[index].value,
                style: style?.copyWith(
                  color: const Color(0xFF25352B),
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }
}

enum _WorkbenchActionKind { primary, secondary, icon }

class WorkbenchPageAction extends StatelessWidget {
  const WorkbenchPageAction.primary({
    super.key,
    required this.icon,
    required this.label,
    required this.onPressed,
    this.tooltip,
  }) : _kind = _WorkbenchActionKind.primary;

  const WorkbenchPageAction.secondary({
    super.key,
    required this.icon,
    required this.label,
    required this.onPressed,
    this.tooltip,
  }) : _kind = _WorkbenchActionKind.secondary;

  const WorkbenchPageAction.icon({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onPressed,
  }) : label = null,
       _kind = _WorkbenchActionKind.icon;

  final IconData icon;
  final String? label;
  final String? tooltip;
  final VoidCallback? onPressed;
  final _WorkbenchActionKind _kind;

  @override
  Widget build(BuildContext context) {
    return switch (_kind) {
      _WorkbenchActionKind.primary => SizedBox(
        height: 40,
        child: FilledButton.icon(
          onPressed: onPressed,
          icon: Icon(icon, size: 18),
          label: Text(label!),
        ),
      ),
      _WorkbenchActionKind.secondary => SizedBox(
        height: 40,
        child: OutlinedButton.icon(
          onPressed: onPressed,
          icon: Icon(icon, size: 18),
          label: Text(label!),
        ),
      ),
      _WorkbenchActionKind.icon => SizedBox.square(
        dimension: 40,
        child: IconButton.outlined(
          tooltip: tooltip,
          onPressed: onPressed,
          icon: Icon(icon, size: 18),
          style: IconButton.styleFrom(
            side: BorderSide(
              color: Theme.of(context).colorScheme.outlineVariant,
            ),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(8),
            ),
          ),
        ),
      ),
    };
  }
}

class _EmptyImplementationNotice extends StatelessWidget {
  const _EmptyImplementationNotice();

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerLowest,
        border: Border.all(color: Theme.of(context).colorScheme.outlineVariant),
        borderRadius: BorderRadius.circular(8),
      ),
      child: const Padding(
        padding: EdgeInsets.all(18),
        child: Row(
          children: [
            Icon(Icons.pending_actions_outlined),
            SizedBox(width: 12),
            Expanded(child: Text('页面骨架已接入路由和权限流程，业务表单将在对应模块实现。')),
          ],
        ),
      ),
    );
  }
}
