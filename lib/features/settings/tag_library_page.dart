import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/session/package_session.dart';
import '../../application/tags/tag_models.dart';
import '../../application/tags/tag_service.dart';
import '../shared/app_notifications.dart';
import '../shared/page_layout/workbench_page_scaffold.dart';

class TagLibraryPage extends ConsumerStatefulWidget {
  const TagLibraryPage({super.key});

  @override
  ConsumerState<TagLibraryPage> createState() => _TagLibraryPageState();
}

class _TagLibraryPageState extends ConsumerState<TagLibraryPage> {
  var _isSaving = false;

  @override
  Widget build(BuildContext context) {
    final tags = ref.watch(activeTagsProvider);
    final items = tags.valueOrNull;
    final categoryCount = items?.map((item) => item.category).toSet().length;

    return WorkbenchPageScaffold(
      title: '全局标签库',
      description: '统一维护可供全部人员档案关联使用的标签定义。',
      type: WorkbenchPageType.workflow,
      parentLabel: '系统设置',
      showBackButton: true,
      onBack: _isSaving ? null : () => context.go('/app/settings'),
      backTooltip: '返回系统设置',
      metadata: [
        WorkbenchPageMeta(
          label: '启用标签',
          value: items == null ? '读取中' : '${items.length} 项',
          icon: Icons.label_outline_rounded,
        ),
        WorkbenchPageMeta(
          label: '标签分类',
          value: categoryCount == null ? '读取中' : '$categoryCount 类',
          icon: Icons.category_outlined,
        ),
      ],
      secondaryActions: [
        WorkbenchPageAction.icon(
          onPressed: _isSaving
              ? null
              : () => ref.invalidate(activeTagsProvider),
          icon: Icons.refresh_rounded,
          tooltip: '刷新标签库',
        ),
      ],
      primaryAction: WorkbenchPageAction.primary(
        onPressed: _isSaving ? null : _createTag,
        icon: Icons.add_rounded,
        label: _isSaving ? '保存中' : '新建标签',
      ),
      children: [
        tags.when(
          data: (items) => _TagLibraryPanel(tags: items),
          loading: () => const _TagLibraryLoadingState(),
          error: (error, stackTrace) => _TagLibraryErrorState(
            message: '$error',
            onRetry: () => ref.invalidate(activeTagsProvider),
          ),
        ),
      ],
    );
  }

  Future<void> _createTag() async {
    final draft = await showDialog<_TagDraft>(
      context: context,
      barrierDismissible: false,
      builder: (context) => const _CreateTagDialog(),
    );
    if (draft == null || !mounted) return;
    final writeContext = ref.read(currentWriteContextProvider);
    if (writeContext == null) return;

    setState(() => _isSaving = true);
    try {
      await ref
          .read(tagServiceProvider)
          .createTag(
            writeContext,
            CreateTagInput(name: draft.name, category: draft.category),
          );
      ref.invalidate(activeTagsProvider);
      AppNotifications.success('全局标签已创建。');
    } catch (error) {
      AppNotifications.error('标签创建失败：$error');
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }
}

class _TagLibraryPanel extends StatelessWidget {
  const _TagLibraryPanel({required this.tags});

  final List<TagItem> tags;

  @override
  Widget build(BuildContext context) {
    if (tags.isEmpty) {
      return const _TagLibraryEmptyState();
    }
    final grouped = <String, List<TagItem>>{};
    for (final tag in tags) {
      grouped.putIfAbsent(tag.category, () => []).add(tag);
    }

    return DecoratedBox(
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerLowest,
        border: Border.all(color: Theme.of(context).colorScheme.outlineVariant),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var index = 0; index < grouped.entries.length; index++) ...[
            _TagLibraryCategorySection(entry: grouped.entries.elementAt(index)),
            if (index < grouped.entries.length - 1) const Divider(height: 1),
          ],
        ],
      ),
    );
  }
}

class _TagLibraryCategorySection extends StatelessWidget {
  const _TagLibraryCategorySection({required this.entry});

  final MapEntry<String, List<TagItem>> entry;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final color = _categoryColor(entry.key, colorScheme.primary);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DecoratedBox(
          decoration: BoxDecoration(color: color.withValues(alpha: 0.08)),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            child: Row(
              children: [
                Icon(Icons.category_outlined, size: 17, color: color),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    entry.key,
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(
                      color: color,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0,
                    ),
                  ),
                ),
                Text(
                  '${entry.value.length} 项',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                    letterSpacing: 0,
                  ),
                ),
              ],
            ),
          ),
        ),
        LayoutBuilder(
          builder: (context, constraints) {
            if (constraints.maxWidth < 620) {
              return Column(
                children: [
                  for (var index = 0; index < entry.value.length; index++) ...[
                    _TagLibraryCompactRow(
                      tag: entry.value[index],
                      color: color,
                    ),
                    if (index < entry.value.length - 1)
                      const Divider(height: 1),
                  ],
                ],
              );
            }
            return _TagLibraryTable(tags: entry.value, color: color);
          },
        ),
      ],
    );
  }
}

class _TagLibraryTable extends StatelessWidget {
  const _TagLibraryTable({required this.tags, required this.color});

  final List<TagItem> tags;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Table(
      border: TableBorder(
        horizontalInside: BorderSide(color: colorScheme.outlineVariant),
      ),
      columnWidths: const {
        0: FlexColumnWidth(2),
        1: FlexColumnWidth(1),
        2: FlexColumnWidth(1.3),
      },
      defaultVerticalAlignment: TableCellVerticalAlignment.middle,
      children: [
        TableRow(
          decoration: BoxDecoration(color: colorScheme.surfaceContainerLow),
          children: const [
            _TagLibraryCell(text: '标签名称', isHeader: true),
            _TagLibraryCell(text: '标签类型', isHeader: true),
            _TagLibraryCell(text: '更新时间', isHeader: true),
          ],
        ),
        for (final tag in tags)
          TableRow(
            children: [
              _TagLibraryCell(text: tag.name, color: color, isEmphasized: true),
              _TagLibraryCell(text: _tagTypeLabel(tag.tagType)),
              _TagLibraryCell(text: _dateLabel(tag.updatedAt)),
            ],
          ),
      ],
    );
  }
}

class _TagLibraryCell extends StatelessWidget {
  const _TagLibraryCell({
    required this.text,
    this.isHeader = false,
    this.isEmphasized = false,
    this.color,
  });

  final String text;
  final bool isHeader;
  final bool isEmphasized;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
      child: Text(
        text,
        style:
            (isHeader
                    ? Theme.of(context).textTheme.labelMedium
                    : Theme.of(context).textTheme.bodyMedium)
                ?.copyWith(
                  color: color ?? Theme.of(context).colorScheme.onSurface,
                  fontWeight: isHeader || isEmphasized
                      ? FontWeight.w700
                      : FontWeight.w500,
                  letterSpacing: 0,
                ),
      ),
    );
  }
}

class _TagLibraryCompactRow extends StatelessWidget {
  const _TagLibraryCompactRow({required this.tag, required this.color});

  final TagItem tag;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      leading: Icon(Icons.label_outline_rounded, color: color),
      title: Text(
        tag.name,
        style: const TextStyle(fontWeight: FontWeight.w700, letterSpacing: 0),
      ),
      subtitle: Text(
        '${_tagTypeLabel(tag.tagType)} · ${_dateLabel(tag.updatedAt)}',
      ),
    );
  }
}

class _CreateTagDialog extends StatefulWidget {
  const _CreateTagDialog();

  @override
  State<_CreateTagDialog> createState() => _CreateTagDialogState();
}

class _CreateTagDialogState extends State<_CreateTagDialog> {
  final _nameController = TextEditingController();
  var _category = TagOptions.defaultCategory;
  String? _error;

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('新建全局标签'),
      content: SizedBox(
        width: 440,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            DropdownButtonFormField<String>(
              initialValue: _category,
              decoration: const InputDecoration(labelText: '标签分类'),
              items: [
                for (final category in TagOptions.categories)
                  DropdownMenuItem(value: category, child: Text(category)),
              ],
              onChanged: (value) => setState(
                () => _category = value ?? TagOptions.defaultCategory,
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _nameController,
              autofocus: true,
              decoration: InputDecoration(labelText: '标签名称', errorText: _error),
              onChanged: (_) {
                if (_error != null) setState(() => _error = null);
              },
              onSubmitted: (_) => _submit(),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('取消'),
        ),
        FilledButton.icon(
          onPressed: _submit,
          icon: const Icon(Icons.add_rounded),
          label: const Text('创建标签'),
        ),
      ],
    );
  }

  void _submit() {
    final name = _nameController.text.trim();
    if (name.isEmpty) {
      setState(() => _error = '请输入标签名称');
      return;
    }
    Navigator.of(context).pop(_TagDraft(name: name, category: _category));
  }
}

class _TagDraft {
  const _TagDraft({required this.name, required this.category});

  final String name;
  final String category;
}

class _TagLibraryEmptyState extends StatelessWidget {
  const _TagLibraryEmptyState();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 56),
      child: Column(
        children: [
          Icon(
            Icons.label_off_outlined,
            size: 36,
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
          const SizedBox(height: 10),
          const Text('全局标签库为空'),
        ],
      ),
    );
  }
}

class _TagLibraryLoadingState extends StatelessWidget {
  const _TagLibraryLoadingState();

  @override
  Widget build(BuildContext context) {
    return const Padding(
      padding: EdgeInsets.symmetric(vertical: 56),
      child: Center(child: CircularProgressIndicator()),
    );
  }
}

class _TagLibraryErrorState extends StatelessWidget {
  const _TagLibraryErrorState({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      leading: Icon(
        Icons.error_outline_rounded,
        color: Theme.of(context).colorScheme.error,
      ),
      title: const Text('标签库读取失败'),
      subtitle: Text(message),
      trailing: IconButton(
        tooltip: '重新读取标签库',
        onPressed: onRetry,
        icon: const Icon(Icons.refresh_rounded),
      ),
    );
  }
}

String _tagTypeLabel(String value) =>
    value == TagOptions.manualType ? '手动标签' : value;

String _dateLabel(DateTime value) {
  final month = value.month.toString().padLeft(2, '0');
  final day = value.day.toString().padLeft(2, '0');
  return '${value.year}-$month-$day';
}

Color _categoryColor(String category, Color fallback) {
  return switch (category) {
    '重点人群' => const Color(0xFFA45143),
    '保障标签' => const Color(0xFFB17024),
    '就业标签' => const Color(0xFF356D8C),
    '服务标签' => const Color(0xFF2E7D73),
    '自定义' => const Color(0xFF6A5F9E),
    _ => fallback,
  };
}
