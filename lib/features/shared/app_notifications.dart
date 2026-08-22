import 'dart:async';

import 'package:flutter/material.dart';

enum AppNotificationKind { success, info, warning, error }

class AppNotifications {
  AppNotifications._();

  static final ValueNotifier<List<_AppNotificationEntry>> _entries =
      ValueNotifier(const []);
  static var _nextId = 0;

  static void success(
    String message, {
    String? actionLabel,
    VoidCallback? onAction,
  }) {
    _show(
      message,
      kind: AppNotificationKind.success,
      duration: const Duration(milliseconds: 2500),
      actionLabel: actionLabel,
      onAction: onAction,
    );
  }

  static void info(
    String message, {
    String? actionLabel,
    VoidCallback? onAction,
  }) {
    _show(
      message,
      kind: AppNotificationKind.info,
      duration: const Duration(seconds: 4),
      actionLabel: actionLabel,
      onAction: onAction,
    );
  }

  static void warning(
    String message, {
    String? actionLabel,
    VoidCallback? onAction,
  }) {
    _show(
      message,
      kind: AppNotificationKind.warning,
      duration: const Duration(seconds: 5),
      actionLabel: actionLabel,
      onAction: onAction,
    );
  }

  static void error(
    String message, {
    String? actionLabel,
    VoidCallback? onAction,
    bool persistent = false,
  }) {
    _show(
      message,
      kind: AppNotificationKind.error,
      duration: persistent ? null : const Duration(seconds: 6),
      actionLabel: actionLabel,
      onAction: onAction,
    );
  }

  static void _show(
    String message, {
    required AppNotificationKind kind,
    required Duration? duration,
    String? actionLabel,
    VoidCallback? onAction,
  }) {
    final normalized = message.trim();
    if (normalized.isEmpty) return;

    final entry = _AppNotificationEntry(
      id: _nextId++,
      message: normalized,
      kind: kind,
      duration: duration,
      actionLabel: actionLabel,
      onAction: onAction,
    );
    final remaining = _entries.value
        .where((item) => item.message != normalized)
        .take(2);
    _entries.value = [entry, ...remaining];
  }

  static void dismiss(int id) {
    _entries.value = [
      for (final entry in _entries.value)
        if (entry.id != id) entry,
    ];
  }
}

class AppNotificationHost extends StatelessWidget {
  const AppNotificationHost({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final viewport = MediaQuery.sizeOf(context);
    final compact = viewport.width < 480;
    final stackedHeader = viewport.width < 820;
    final topInset =
        MediaQuery.paddingOf(context).top + (stackedHeader ? 178 : 142);

    return Stack(
      fit: StackFit.expand,
      children: [
        child,
        Positioned(
          top: topInset,
          left: compact ? 16 : null,
          right: 16,
          child: ValueListenableBuilder<List<_AppNotificationEntry>>(
            valueListenable: AppNotifications._entries,
            builder: (context, entries, child) {
              if (entries.isEmpty) return const SizedBox.shrink();
              final notifications = Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (var index = 0; index < entries.length; index++) ...[
                    if (index > 0) const SizedBox(height: 8),
                    _AppNotificationTile(
                      key: ValueKey(entries[index].id),
                      entry: entries[index],
                    ),
                  ],
                ],
              );
              return SizedBox(
                width: compact ? null : 400,
                child: AnimatedSize(
                  duration: const Duration(milliseconds: 180),
                  curve: Curves.easeOutCubic,
                  alignment: Alignment.topCenter,
                  child: notifications,
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

class _AppNotificationEntry {
  const _AppNotificationEntry({
    required this.id,
    required this.message,
    required this.kind,
    required this.duration,
    required this.actionLabel,
    required this.onAction,
  });

  final int id;
  final String message;
  final AppNotificationKind kind;
  final Duration? duration;
  final String? actionLabel;
  final VoidCallback? onAction;
}

class _AppNotificationTile extends StatefulWidget {
  const _AppNotificationTile({super.key, required this.entry});

  final _AppNotificationEntry entry;

  @override
  State<_AppNotificationTile> createState() => _AppNotificationTileState();
}

class _AppNotificationTileState extends State<_AppNotificationTile> {
  Timer? _timer;
  DateTime? _timerStartedAt;
  late Duration _remaining;

  @override
  void initState() {
    super.initState();
    _remaining = widget.entry.duration ?? Duration.zero;
    _resumeTimer();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _pauseTimer() {
    if (_timer == null || _timerStartedAt == null) return;
    final elapsed = DateTime.now().difference(_timerStartedAt!);
    _remaining = elapsed >= _remaining ? Duration.zero : _remaining - elapsed;
    _timer?.cancel();
    _timer = null;
    _timerStartedAt = null;
  }

  void _resumeTimer() {
    if (widget.entry.duration == null ||
        _timer != null ||
        _remaining <= Duration.zero) {
      return;
    }
    _timerStartedAt = DateTime.now();
    _timer = Timer(_remaining, () => AppNotifications.dismiss(widget.entry.id));
  }

  void _runAction() {
    widget.entry.onAction?.call();
    AppNotifications.dismiss(widget.entry.id);
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final visual = _notificationVisual(widget.entry.kind, colorScheme);
    final actionLabel = widget.entry.actionLabel;

    return TweenAnimationBuilder<double>(
      duration: const Duration(milliseconds: 180),
      curve: Curves.easeOutCubic,
      tween: Tween(begin: 0, end: 1),
      builder: (context, value, child) => Transform.translate(
        offset: Offset(12 * (1 - value), 0),
        child: Opacity(opacity: value, child: child),
      ),
      child: MouseRegion(
        onEnter: (_) => _pauseTimer(),
        onExit: (_) => _resumeTimer(),
        child: Semantics(
          container: true,
          liveRegion: true,
          label: '${visual.semanticLabel}：${widget.entry.message}',
          child: Material(
            color: colorScheme.surfaceContainerLowest,
            elevation: 8,
            shadowColor: Colors.black.withValues(alpha: 0.16),
            clipBehavior: Clip.antiAlias,
            borderRadius: BorderRadius.circular(8),
            child: DecoratedBox(
              decoration: BoxDecoration(
                border: Border(
                  left: BorderSide(color: visual.accent, width: 4),
                  top: BorderSide(color: colorScheme.outlineVariant),
                  right: BorderSide(color: colorScheme.outlineVariant),
                  bottom: BorderSide(color: colorScheme.outlineVariant),
                ),
              ),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 11, 8, 11),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 30,
                      height: 30,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: visual.container,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Icon(visual.icon, size: 18, color: visual.accent),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.only(top: 5),
                        child: Text(
                          widget.entry.message,
                          maxLines: 3,
                          overflow: TextOverflow.ellipsis,
                          style: textTheme.bodyMedium?.copyWith(
                            color: colorScheme.onSurface,
                            fontWeight: FontWeight.w600,
                            height: 1.35,
                            letterSpacing: 0,
                          ),
                        ),
                      ),
                    ),
                    if (actionLabel != null &&
                        widget.entry.onAction != null) ...[
                      const SizedBox(width: 8),
                      TextButton(
                        onPressed: _runAction,
                        style: TextButton.styleFrom(
                          minimumSize: const Size(0, 30),
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                        child: Text(actionLabel),
                      ),
                    ],
                    Semantics(
                      button: true,
                      label: '关闭通知',
                      child: ExcludeSemantics(
                        child: IconButton(
                          onPressed: () =>
                              AppNotifications.dismiss(widget.entry.id),
                          icon: const Icon(Icons.close_rounded, size: 17),
                          style: IconButton.styleFrom(
                            fixedSize: const Size.square(30),
                            minimumSize: const Size.square(30),
                            padding: EdgeInsets.zero,
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            foregroundColor: colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

({Color accent, Color container, IconData icon, String semanticLabel})
_notificationVisual(AppNotificationKind kind, ColorScheme colors) {
  return switch (kind) {
    AppNotificationKind.success => (
      accent: const Color(0xFF2F6B4F),
      container: const Color(0xFFE7F3EB),
      icon: Icons.check_circle_outline_rounded,
      semanticLabel: '操作成功',
    ),
    AppNotificationKind.info => (
      accent: colors.secondary,
      container: colors.secondary.withValues(alpha: 0.1),
      icon: Icons.info_outline_rounded,
      semanticLabel: '提示',
    ),
    AppNotificationKind.warning => (
      accent: const Color(0xFF8A5B20),
      container: const Color(0xFFF7EEDA),
      icon: Icons.warning_amber_rounded,
      semanticLabel: '注意',
    ),
    AppNotificationKind.error => (
      accent: colors.error,
      container: colors.errorContainer,
      icon: Icons.error_outline_rounded,
      semanticLabel: '操作失败',
    ),
  };
}
