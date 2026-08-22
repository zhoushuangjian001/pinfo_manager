import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;

import '../../app/session/package_session.dart';
import '../../application/attachments/attachment_models.dart';
import '../../application/attachments/attachment_service.dart';
import '../../application/common/write_context.dart';
import '../shared/page_layout/workbench_page_scaffold.dart';

class AttachmentsPage extends ConsumerStatefulWidget {
  const AttachmentsPage({super.key});

  @override
  ConsumerState<AttachmentsPage> createState() => _AttachmentsPageState();
}

class _AttachmentsPageState extends ConsumerState<AttachmentsPage> {
  final _keywordController = TextEditingController();

  bool _isRunning = false;
  String? _noticeText;
  String? _errorText;

  @override
  void dispose() {
    _keywordController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final writeContext = ref.watch(currentWriteContextProvider);
    final session = ref.watch(packageSessionControllerProvider);
    final query = ref.watch(attachmentListQueryProvider);
    final overviewSnapshot = ref.watch(attachmentOverviewProvider);
    final listSnapshot = ref.watch(attachmentListProvider);
    final overview = overviewSnapshot.valueOrNull;
    final result = listSnapshot.valueOrNull;
    final initialLoadError = overviewSnapshot.hasError
        ? overviewSnapshot.error
        : listSnapshot.hasError
        ? listSnapshot.error
        : null;
    final isListUpdating = listSnapshot.isLoading && result != null;

    return WorkbenchPageScaffold(
      title: '附件中心',
      description: '管理人员与家庭档案材料，集中处理缺失证明、未关联文件和存储异常。',
      icon: Icons.folder_copy_outlined,
      secondaryActions: [
        WorkbenchPageAction.icon(
          tooltip: '刷新附件中心',
          onPressed: writeContext == null || _isRunning ? null : _refresh,
          icon: Icons.refresh_rounded,
        ),
      ],
      primaryAction: WorkbenchPageAction.primary(
        onPressed:
            writeContext == null || session.packagePath == null || _isRunning
            ? null
            : _uploadAttachment,
        icon: Icons.upload_file_rounded,
        label: '上传附件',
      ),
      children: [
        if (writeContext == null || session.packagePath == null)
          const ListTile(
            leading: Icon(Icons.lock_outline_rounded),
            title: Text('请先打开并登录数据包'),
          )
        else if (overview == null || result == null)
          if (initialLoadError == null)
            const LinearProgressIndicator()
          else
            ListTile(
              leading: const Icon(Icons.error_outline_rounded),
              title: const Text('附件中心加载失败'),
              subtitle: Text('$initialLoadError'),
            )
        else
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (_noticeText != null || _errorText != null) ...[
                _InlineNotice(
                  icon: _errorText == null
                      ? Icons.check_circle_outline_rounded
                      : Icons.error_outline_rounded,
                  text: _errorText ?? _noticeText!,
                  isError: _errorText != null,
                ),
                const SizedBox(height: 12),
              ],
              _AttachmentOverviewBar(stats: overview.stats),
              const SizedBox(height: 14),
              _AttachmentLibraryPanel(
                result: result,
                isRefreshing: isListUpdating,
                isRunning: _isRunning,
                keywordController: _keywordController,
                attachmentType: query.attachmentType,
                status: query.status,
                objectType: query.objectType,
                onlyLinked: query.onlyLinked,
                onlyUnlinked: query.onlyUnlinked,
                showReset: _hasNonDefaultFilters(query),
                onAttachmentTypeChanged: (value) => _updateQuery(
                  query.copyWith(
                    attachmentType: value,
                    clearAttachmentType: value == null,
                    page: 1,
                  ),
                ),
                onStatusChanged: (value) => _updateQuery(
                  query.copyWith(
                    status: value,
                    clearStatus: value == null,
                    page: 1,
                  ),
                ),
                onObjectTypeChanged: (value) => _updateQuery(
                  query.copyWith(
                    objectType: value,
                    clearObjectType: value == null,
                    page: 1,
                  ),
                ),
                onRelationChanged: (value) => _updateQuery(
                  query.copyWith(
                    onlyLinked: value == 'linked',
                    onlyUnlinked: value == 'unlinked',
                    page: 1,
                  ),
                ),
                onSearch: _applyKeyword,
                onClear: _clearFilters,
                onPreviousPage: !isListUpdating && result.hasPreviousPage
                    ? () => _updateQuery(
                        query.copyWith(page: result.query.safePage - 1),
                      )
                    : null,
                onNextPage: !isListUpdating && result.hasNextPage
                    ? () => _updateQuery(
                        query.copyWith(page: result.query.safePage + 1),
                      )
                    : null,
                onVerify: _verifyAttachment,
                onExport: _exportAttachment,
                onVoid: _voidAttachment,
                onRestore: _restoreAttachment,
                onDelete: _deleteAttachment,
              ),
            ],
          ),
      ],
    );
  }

  void _applyKeyword() {
    final keyword = _keywordController.text.trim();
    final query = ref.read(attachmentListQueryProvider);
    _updateQuery(
      query.copyWith(keyword: keyword, clearKeyword: keyword.isEmpty, page: 1),
    );
  }

  void _clearFilters() {
    _keywordController.clear();
    _updateQuery(
      const AttachmentListQuery(status: AttachmentStatus.active, pageSize: 30),
    );
  }

  bool _hasNonDefaultFilters(AttachmentListQuery query) =>
      query.keyword != null ||
      query.attachmentType != null ||
      query.status != AttachmentStatus.active ||
      query.objectType != null ||
      query.onlyLinked ||
      query.onlyUnlinked;

  void _updateQuery(AttachmentListQuery query) {
    ref.read(attachmentListQueryProvider.notifier).state = query;
  }

  void _refresh() {
    ref.invalidate(attachmentOverviewProvider);
    ref.invalidate(attachmentListProvider);
  }

  Future<void> _uploadAttachment() async {
    final writeContext = ref.read(currentWriteContextProvider);
    final packagePath = ref.read(packageSessionControllerProvider).packagePath;
    if (writeContext == null || packagePath == null || _isRunning) return;

    final input = await showDialog<UploadAttachmentInput>(
      context: context,
      builder: (context) => _AttachmentUploadDialog(writeContext: writeContext),
    );
    if (input == null || !mounted) return;

    await _runAction(() async {
      await ref
          .read(attachmentServiceProvider)
          .uploadAttachment(
            writeContext,
            packageDirectory: Directory(packagePath),
            input: input,
          );
      _setNotice('附件已上传。');
    });
  }

  Future<void> _verifyAttachment(AttachmentSummary attachment) async {
    final writeContext = ref.read(currentWriteContextProvider);
    final packagePath = ref.read(packageSessionControllerProvider).packagePath;
    if (writeContext == null || packagePath == null || _isRunning) return;

    await _runAction(() async {
      final result = await ref
          .read(attachmentServiceProvider)
          .verifyAttachment(
            writeContext,
            packageDirectory: Directory(packagePath),
            attachmentId: attachment.id,
          );
      if (result.isValid) {
        _setNotice(result.message);
      } else {
        _setError(result.message);
      }
    });
  }

  Future<void> _exportAttachment(AttachmentSummary attachment) async {
    final writeContext = ref.read(currentWriteContextProvider);
    final packagePath = ref.read(packageSessionControllerProvider).packagePath;
    if (writeContext == null || packagePath == null || _isRunning) return;

    final outputPath = await FilePicker.saveFile(
      dialogTitle: '导出附件副本',
      fileName: attachment.originalName,
    );
    if (outputPath == null || !mounted) return;

    await _runAction(() async {
      await ref
          .read(attachmentServiceProvider)
          .exportPlainCopy(
            writeContext,
            packageDirectory: Directory(packagePath),
            attachmentId: attachment.id,
            outputFile: File(outputPath),
          );
      _setNotice('附件副本已导出：${p.basename(outputPath)}');
    });
  }

  Future<void> _voidAttachment(AttachmentSummary attachment) async {
    final reason = await _askReason('作废附件', '请输入作废原因');
    if (reason == null || !mounted) return;
    await _changeStatus(
      attachment,
      AttachmentStatus.voided,
      reason: reason,
      successText: '附件已作废。',
    );
  }

  Future<void> _restoreAttachment(AttachmentSummary attachment) async {
    await _changeStatus(
      attachment,
      AttachmentStatus.active,
      successText: '附件已恢复。',
    );
  }

  Future<void> _deleteAttachment(AttachmentSummary attachment) async {
    final reason = await _askReason('删除附件', '请输入删除原因。文件会保留在加密库中，记录会进入已删除状态。');
    if (reason == null || !mounted) return;
    await _changeStatus(
      attachment,
      AttachmentStatus.deleted,
      reason: reason,
      successText: '附件已删除。',
    );
  }

  Future<void> _changeStatus(
    AttachmentSummary attachment,
    String status, {
    String? reason,
    required String successText,
  }) async {
    final writeContext = ref.read(currentWriteContextProvider);
    if (writeContext == null || _isRunning) return;
    await _runAction(() async {
      await ref
          .read(attachmentServiceProvider)
          .setAttachmentStatus(
            writeContext,
            attachmentId: attachment.id,
            status: status,
            reason: reason,
          );
      _setNotice(successText);
    });
  }

  Future<String?> _askReason(String title, String label) async {
    final controller = TextEditingController();
    try {
      return showDialog<String>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(title),
          content: TextField(
            controller: controller,
            minLines: 2,
            maxLines: 3,
            decoration: InputDecoration(
              labelText: label,
              border: const OutlineInputBorder(),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: () {
                final reason = controller.text.trim();
                if (reason.isEmpty) return;
                Navigator.of(context).pop(reason);
              },
              child: const Text('确认'),
            ),
          ],
        ),
      );
    } finally {
      controller.dispose();
    }
  }

  Future<void> _runAction(Future<void> Function() action) async {
    setState(() {
      _isRunning = true;
      _noticeText = null;
      _errorText = null;
    });
    try {
      await action();
      ref.invalidate(attachmentOverviewProvider);
      ref.invalidate(attachmentListProvider);
    } on Object catch (error) {
      _setError('$error');
    } finally {
      if (mounted) setState(() => _isRunning = false);
    }
  }

  void _setNotice(String text) {
    if (!mounted) return;
    setState(() {
      _noticeText = text;
      _errorText = null;
    });
  }

  void _setError(String text) {
    if (!mounted) return;
    setState(() {
      _noticeText = null;
      _errorText = text;
    });
  }
}

class _AttachmentSurface extends StatelessWidget {
  const _AttachmentSurface({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final radius = BorderRadius.circular(8);
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerLowest,
        borderRadius: radius,
      ),
      foregroundDecoration: BoxDecoration(
        border: Border.all(color: colorScheme.outlineVariant),
        borderRadius: radius,
      ),
      child: child,
    );
  }
}

class _AttachmentOverviewBar extends StatelessWidget {
  const _AttachmentOverviewBar({required this.stats});

  final AttachmentStats stats;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final primary = _OverviewPrimaryMetric(stats: stats);
    final metrics = Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        _OverviewMetric(
          label: '存储容量',
          value: _formatBytes(stats.totalSizeBytes),
          icon: Icons.storage_rounded,
        ),
        _OverviewMetric(
          label: '未关联',
          value: '${stats.unlinkedCount}',
          icon: Icons.link_off_rounded,
          warning: stats.unlinkedCount > 0,
        ),
        _OverviewMetric(
          label: '缺失证明',
          value: '${stats.missingProofCount}',
          icon: Icons.assignment_late_outlined,
          warning: stats.missingProofCount > 0,
        ),
        _OverviewMetric(
          label: '文件缺失',
          value: '${stats.missingFileCount}',
          icon: Icons.warning_amber_rounded,
          critical: stats.missingFileCount > 0,
        ),
      ],
    );

    return _AttachmentSurface(
      key: const ValueKey('attachment-overview-surface'),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: LayoutBuilder(
          builder: (context, constraints) {
            if (constraints.maxWidth < 760) {
              return Column(
                key: const ValueKey('attachment-overview-stacked'),
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [primary, const SizedBox(height: 10), metrics],
              );
            }
            return Row(
              key: const ValueKey('attachment-overview-inline'),
              children: [
                SizedBox(width: 220, child: primary),
                SizedBox(
                  height: 48,
                  child: VerticalDivider(
                    width: 24,
                    color: colorScheme.outlineVariant,
                  ),
                ),
                Expanded(child: metrics),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _OverviewPrimaryMetric extends StatelessWidget {
  const _OverviewPrimaryMetric({required this.stats});

  final AttachmentStats stats;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Row(
      children: [
        Container(
          width: 42,
          height: 42,
          decoration: BoxDecoration(
            color: colorScheme.primary,
            borderRadius: BorderRadius.circular(8),
          ),
          child: const Icon(
            Icons.inventory_2_outlined,
            color: Colors.white,
            size: 21,
          ),
        ),
        const SizedBox(width: 11),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${stats.activeCount}',
                style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                  color: colorScheme.primary,
                  fontWeight: FontWeight.w900,
                  fontFeatures: const [FontFeature.tabularFigures()],
                  letterSpacing: 0,
                ),
              ),
              Text(
                '有效附件  /  全部 ${stats.totalCount}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  fontWeight: FontWeight.w600,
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

class _OverviewMetric extends StatelessWidget {
  const _OverviewMetric({
    required this.label,
    required this.value,
    required this.icon,
    this.warning = false,
    this.critical = false,
  });

  final String label;
  final String value;
  final IconData icon;
  final bool warning;
  final bool critical;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final color = critical
        ? colorScheme.error
        : warning
        ? colorScheme.primary
        : colorScheme.onSurfaceVariant;
    return SizedBox(
      width: 132,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
        child: Row(
          children: [
            Icon(icon, size: 18, color: color),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    value,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      color: color,
                      fontWeight: FontWeight.w900,
                      fontFeatures: const [FontFeature.tabularFigures()],
                      letterSpacing: 0,
                    ),
                  ),
                  Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                      letterSpacing: 0,
                    ),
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

class _AttachmentLibraryPanel extends StatelessWidget {
  const _AttachmentLibraryPanel({
    required this.result,
    required this.isRefreshing,
    required this.isRunning,
    required this.keywordController,
    required this.attachmentType,
    required this.status,
    required this.objectType,
    required this.onlyLinked,
    required this.onlyUnlinked,
    required this.showReset,
    required this.onAttachmentTypeChanged,
    required this.onStatusChanged,
    required this.onObjectTypeChanged,
    required this.onRelationChanged,
    required this.onSearch,
    required this.onClear,
    required this.onPreviousPage,
    required this.onNextPage,
    required this.onVerify,
    required this.onExport,
    required this.onVoid,
    required this.onRestore,
    required this.onDelete,
  });

  final AttachmentListResult result;
  final bool isRefreshing;
  final bool isRunning;
  final TextEditingController keywordController;
  final String? attachmentType;
  final String? status;
  final String? objectType;
  final bool onlyLinked;
  final bool onlyUnlinked;
  final bool showReset;
  final ValueChanged<String?> onAttachmentTypeChanged;
  final ValueChanged<String?> onStatusChanged;
  final ValueChanged<String?> onObjectTypeChanged;
  final ValueChanged<String?> onRelationChanged;
  final VoidCallback onSearch;
  final VoidCallback onClear;
  final VoidCallback? onPreviousPage;
  final VoidCallback? onNextPage;
  final ValueChanged<AttachmentSummary> onVerify;
  final ValueChanged<AttachmentSummary> onExport;
  final ValueChanged<AttachmentSummary> onVoid;
  final ValueChanged<AttachmentSummary> onRestore;
  final ValueChanged<AttachmentSummary> onDelete;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return _AttachmentSurface(
      key: const ValueKey('attachment-library-surface'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 10, 12),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '附件资料库',
                        style: Theme.of(context).textTheme.titleMedium
                            ?.copyWith(
                              fontWeight: FontWeight.w900,
                              letterSpacing: 0,
                            ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '当前筛选 ${result.total} 个文件',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
                _AttachmentPager(
                  result: result,
                  onPreviousPage: onPreviousPage,
                  onNextPage: onNextPage,
                ),
              ],
            ),
          ),
          Divider(height: 1, color: colorScheme.outlineVariant),
          _AttachmentToolbar(
            keywordController: keywordController,
            attachmentType: attachmentType,
            status: status,
            objectType: objectType,
            onlyLinked: onlyLinked,
            onlyUnlinked: onlyUnlinked,
            showReset: showReset,
            onAttachmentTypeChanged: onAttachmentTypeChanged,
            onStatusChanged: onStatusChanged,
            onObjectTypeChanged: onObjectTypeChanged,
            onRelationChanged: onRelationChanged,
            onSearch: onSearch,
            onClear: onClear,
          ),
          SizedBox(
            key: const ValueKey('attachment-list-progress-slot'),
            height: 1,
            child: ColoredBox(
              color: colorScheme.outlineVariant,
              child: isRefreshing
                  ? const LinearProgressIndicator(
                      minHeight: 1,
                      backgroundColor: Colors.transparent,
                      borderRadius: BorderRadius.zero,
                      stopIndicatorColor: Colors.transparent,
                      trackGap: 0,
                    )
                  : const SizedBox.expand(),
            ),
          ),
          _AttachmentListBody(
            result: result,
            isRunning: isRunning,
            filtered: showReset,
            onVerify: onVerify,
            onExport: onExport,
            onVoid: onVoid,
            onRestore: onRestore,
            onDelete: onDelete,
          ),
        ],
      ),
    );
  }
}

const _attachmentToolbarControlHeight = 32.0;

const _attachmentToolbarFieldDecoration = InputDecoration(
  isDense: true,
  contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 8),
);

class _AttachmentToolbar extends StatelessWidget {
  const _AttachmentToolbar({
    required this.keywordController,
    required this.attachmentType,
    required this.status,
    required this.objectType,
    required this.onlyLinked,
    required this.onlyUnlinked,
    required this.showReset,
    required this.onAttachmentTypeChanged,
    required this.onStatusChanged,
    required this.onObjectTypeChanged,
    required this.onRelationChanged,
    required this.onSearch,
    required this.onClear,
  });

  final TextEditingController keywordController;
  final String? attachmentType;
  final String? status;
  final String? objectType;
  final bool onlyLinked;
  final bool onlyUnlinked;
  final bool showReset;
  final ValueChanged<String?> onAttachmentTypeChanged;
  final ValueChanged<String?> onStatusChanged;
  final ValueChanged<String?> onObjectTypeChanged;
  final ValueChanged<String?> onRelationChanged;
  final VoidCallback onSearch;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final searchField = _ToolbarFilterGroup(
      label: '关键词',
      child: SizedBox(
        key: const ValueKey('attachment-keyword-field'),
        height: _attachmentToolbarControlHeight,
        child: TextField(
          controller: keywordController,
          textInputAction: TextInputAction.search,
          maxLines: 1,
          textAlignVertical: TextAlignVertical.center,
          style: Theme.of(
            context,
          ).textTheme.bodyMedium?.copyWith(fontSize: 14, letterSpacing: 0),
          decoration: _attachmentToolbarFieldDecoration.copyWith(
            hintText: '文件名、摘要或对象',
            hintStyle: const TextStyle(fontSize: 14, letterSpacing: 0),
            suffixIcon: IconButton(
              tooltip: '搜索附件',
              onPressed: onSearch,
              style: IconButton.styleFrom(
                fixedSize: const Size.square(_attachmentToolbarControlHeight),
                minimumSize: const Size.square(_attachmentToolbarControlHeight),
                maximumSize: const Size.square(_attachmentToolbarControlHeight),
                padding: EdgeInsets.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              icon: const Icon(Icons.search_rounded, size: 19),
            ),
            suffixIconConstraints: const BoxConstraints(
              minWidth: _attachmentToolbarControlHeight,
              minHeight: _attachmentToolbarControlHeight,
            ),
          ),
          onSubmitted: (_) => onSearch(),
        ),
      ),
    );
    final statusControl = _ToolbarDropdown<String>(
      fieldKey: 'attachment-status',
      width: 108,
      value: status ?? '',
      items: const [
        DropdownMenuItem(value: '', child: Text('全部')),
        DropdownMenuItem(value: AttachmentStatus.active, child: Text('有效')),
        DropdownMenuItem(value: AttachmentStatus.voided, child: Text('已作废')),
        DropdownMenuItem(value: AttachmentStatus.deleted, child: Text('已删除')),
      ],
      onChanged: (value) => onStatusChanged(_emptyToNull(value)),
    );
    final relationControl = _ToolbarDropdown<String>(
      fieldKey: 'link-status',
      width: 108,
      value: onlyLinked
          ? 'linked'
          : onlyUnlinked
          ? 'unlinked'
          : '',
      items: const [
        DropdownMenuItem(value: '', child: Text('全部')),
        DropdownMenuItem(value: 'linked', child: Text('已关联')),
        DropdownMenuItem(value: 'unlinked', child: Text('未关联')),
      ],
      onChanged: onRelationChanged,
    );
    final filters = <Widget>[
      _ToolbarFilterGroup(
        key: const ValueKey('attachment-status-filter-group'),
        label: '附件状态',
        child: statusControl,
      ),
      _ToolbarFilterGroup(
        label: '材料类型',
        child: _ToolbarDropdown<String>(
          fieldKey: 'attachment-type',
          width: 128,
          value: attachmentType ?? '',
          items: [
            const DropdownMenuItem(value: '', child: Text('全部')),
            for (final type in AttachmentTypeCatalog.all)
              DropdownMenuItem(
                value: type,
                child: Text(AttachmentTypeCatalog.label(type)),
              ),
          ],
          onChanged: (value) => onAttachmentTypeChanged(_emptyToNull(value)),
        ),
      ),
      _ToolbarFilterGroup(
        label: '档案归属',
        child: _ToolbarDropdown<String>(
          fieldKey: 'object-type',
          width: 108,
          value: objectType ?? '',
          items: [
            const DropdownMenuItem(value: '', child: Text('全部')),
            for (final item in AttachmentObjectType.all)
              DropdownMenuItem(
                value: item,
                child: Text(AttachmentObjectType.label(item)),
              ),
          ],
          onChanged: (value) => onObjectTypeChanged(_emptyToNull(value)),
        ),
      ),
      _ToolbarFilterGroup(label: '关联情况', child: relationControl),
    ];
    final clearControl = _ToolbarClearControl(
      enabled: showReset,
      onPressed: onClear,
    );

    return ColoredBox(
      key: const ValueKey('attachment-filter-toolbar'),
      color: colorScheme.surfaceContainerLowest,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              spacing: 10,
              runSpacing: 10,
              crossAxisAlignment: WrapCrossAlignment.end,
              children: filters,
            ),
            Container(
              key: const ValueKey('attachment-keyword-section'),
              margin: const EdgeInsets.only(top: 12),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Flexible(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 224),
                      child: SizedBox(
                        width: double.infinity,
                        child: searchField,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  clearControl,
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ToolbarDropdown<T> extends StatelessWidget {
  const _ToolbarDropdown({
    required this.fieldKey,
    required this.width,
    required this.value,
    required this.items,
    required this.onChanged,
  });

  final String fieldKey;
  final double width;
  final T value;
  final List<DropdownMenuItem<T>> items;
  final ValueChanged<T?> onChanged;

  @override
  Widget build(BuildContext context) {
    return _ToolbarControlShell(
      key: ValueKey(fieldKey),
      width: width,
      child: DropdownButtonHideUnderline(
        child: DropdownButton<T>(
          value: value,
          isDense: true,
          isExpanded: true,
          style: Theme.of(
            context,
          ).textTheme.titleMedium?.copyWith(fontSize: 14, letterSpacing: 0),
          items: items,
          onChanged: onChanged,
        ),
      ),
    );
  }
}

class _ToolbarControlShell extends StatelessWidget {
  const _ToolbarControlShell({
    super.key,
    required this.width,
    required this.child,
  });

  final double width;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: width,
      height: _attachmentToolbarControlHeight,
      child: InputDecorator(
        isEmpty: false,
        decoration: _attachmentToolbarFieldDecoration,
        child: child,
      ),
    );
  }
}

class _ToolbarClearControl extends StatelessWidget {
  const _ToolbarClearControl({required this.enabled, required this.onPressed});

  final bool enabled;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return SizedBox(
      key: const ValueKey('attachment-clear-control'),
      width: _attachmentToolbarControlHeight,
      height: _attachmentToolbarControlHeight,
      child: IconButton(
        key: const ValueKey('attachment-clear-action'),
        tooltip: '清除筛选',
        onPressed: enabled ? onPressed : null,
        style: IconButton.styleFrom(
          fixedSize: const Size.square(_attachmentToolbarControlHeight),
          minimumSize: const Size.square(_attachmentToolbarControlHeight),
          maximumSize: const Size.square(_attachmentToolbarControlHeight),
          padding: EdgeInsets.zero,
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          foregroundColor: colorScheme.primary,
          backgroundColor: enabled
              ? colorScheme.primary.withValues(alpha: 0.08)
              : Colors.transparent,
          disabledBackgroundColor: Colors.transparent,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(7)),
        ),
        icon: const Icon(Icons.filter_alt_off_rounded, size: 19),
      ),
    );
  }
}

class _ToolbarFilterGroup extends StatelessWidget {
  const _ToolbarFilterGroup({
    super.key,
    required this.label,
    required this.child,
  });

  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          label,
          style: Theme.of(context).textTheme.labelSmall?.copyWith(
            color: colorScheme.onSurfaceVariant,
            fontWeight: FontWeight.w700,
            letterSpacing: 0,
          ),
        ),
        const SizedBox(height: 6),
        child,
      ],
    );
  }
}

class _AttachmentListBody extends StatelessWidget {
  const _AttachmentListBody({
    required this.result,
    required this.isRunning,
    required this.filtered,
    required this.onVerify,
    required this.onExport,
    required this.onVoid,
    required this.onRestore,
    required this.onDelete,
  });

  final AttachmentListResult result;
  final bool isRunning;
  final bool filtered;
  final ValueChanged<AttachmentSummary> onVerify;
  final ValueChanged<AttachmentSummary> onExport;
  final ValueChanged<AttachmentSummary> onVoid;
  final ValueChanged<AttachmentSummary> onRestore;
  final ValueChanged<AttachmentSummary> onDelete;

  @override
  Widget build(BuildContext context) {
    if (result.items.isEmpty) {
      return _AttachmentEmptyState(filtered: filtered);
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final desktop = constraints.maxWidth >= 800;
        return Column(
          key: ValueKey(
            desktop ? 'attachment-list-desktop' : 'attachment-list-compact',
          ),
          children: [
            if (desktop) const _AttachmentListHeader(),
            for (var index = 0; index < result.items.length; index++) ...[
              if (index > 0 || desktop) const Divider(height: 1),
              if (desktop)
                _AttachmentDesktopRow(
                  item: result.items[index],
                  isRunning: isRunning,
                  onVerify: onVerify,
                  onExport: onExport,
                  onVoid: onVoid,
                  onRestore: onRestore,
                  onDelete: onDelete,
                )
              else
                _AttachmentCompactRow(
                  item: result.items[index],
                  isRunning: isRunning,
                  onVerify: onVerify,
                  onExport: onExport,
                  onVoid: onVoid,
                  onRestore: onRestore,
                  onDelete: onDelete,
                ),
            ],
          ],
        );
      },
    );
  }
}

class _AttachmentEmptyState extends StatelessWidget {
  const _AttachmentEmptyState({required this.filtered});

  final bool filtered;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return ConstrainedBox(
      key: const ValueKey('attachment-empty-state'),
      constraints: const BoxConstraints(minHeight: 180),
      child: Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 30),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 52,
                height: 52,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: colorScheme.surfaceContainerLow,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(
                  filtered
                      ? Icons.search_off_rounded
                      : Icons.description_outlined,
                  size: 25,
                  color: colorScheme.primary,
                ),
              ),
              const SizedBox(width: 16),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 280),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      filtered ? '未找到匹配的附件' : '暂无有效附件',
                      key: const ValueKey('attachment-empty-title'),
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0,
                      ),
                    ),
                    const SizedBox(height: 5),
                    Text(
                      filtered ? '没有附件同时满足当前检索条件' : '当前资料库没有可显示的有效档案材料',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                        letterSpacing: 0,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AttachmentListHeader extends StatelessWidget {
  const _AttachmentListHeader();

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final style = Theme.of(context).textTheme.labelSmall?.copyWith(
      color: colorScheme.onSurfaceVariant,
      fontWeight: FontWeight.w800,
      letterSpacing: 0,
    );
    return ColoredBox(
      color: colorScheme.surfaceContainerLow,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
        child: Row(
          children: [
            const SizedBox(width: 42),
            const SizedBox(width: 10),
            Expanded(flex: 5, child: Text('文件信息', style: style)),
            Expanded(flex: 4, child: Text('档案归属', style: style)),
            SizedBox(width: 120, child: Text('状态', style: style)),
            SizedBox(width: 136, child: Text('操作', style: style)),
          ],
        ),
      ),
    );
  }
}

class _AttachmentDesktopRow extends StatelessWidget {
  const _AttachmentDesktopRow({
    required this.item,
    required this.isRunning,
    required this.onVerify,
    required this.onExport,
    required this.onVoid,
    required this.onRestore,
    required this.onDelete,
  });

  final AttachmentSummary item;
  final bool isRunning;
  final ValueChanged<AttachmentSummary> onVerify;
  final ValueChanged<AttachmentSummary> onExport;
  final ValueChanged<AttachmentSummary> onVoid;
  final ValueChanged<AttachmentSummary> onRestore;
  final ValueChanged<AttachmentSummary> onDelete;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      child: Row(
        children: [
          _AttachmentTypeIcon(item: item),
          const SizedBox(width: 10),
          Expanded(flex: 5, child: _AttachmentFileIdentity(item: item)),
          Expanded(
            flex: 4,
            child: Padding(
              padding: const EdgeInsets.only(right: 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _linkText(item),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: item.hasActiveLinks
                          ? colorScheme.onSurface
                          : colorScheme.primary,
                      fontWeight: item.hasActiveLinks
                          ? FontWeight.w600
                          : FontWeight.w800,
                      letterSpacing: 0,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '上传于 ${_formatDateTime(item.createdAt)}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                      fontFeatures: const [FontFeature.tabularFigures()],
                      letterSpacing: 0,
                    ),
                  ),
                ],
              ),
            ),
          ),
          SizedBox(
            width: 120,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _StatusBadge(status: item.status),
                const SizedBox(height: 6),
                _IntegrityIndicator(item: item),
              ],
            ),
          ),
          SizedBox(
            width: 136,
            child: _AttachmentActions(
              item: item,
              isRunning: isRunning,
              onVerify: onVerify,
              onExport: onExport,
              onVoid: onVoid,
              onRestore: onRestore,
              onDelete: onDelete,
            ),
          ),
        ],
      ),
    );
  }
}

class _AttachmentCompactRow extends StatelessWidget {
  const _AttachmentCompactRow({
    required this.item,
    required this.isRunning,
    required this.onVerify,
    required this.onExport,
    required this.onVoid,
    required this.onRestore,
    required this.onDelete,
  });

  final AttachmentSummary item;
  final bool isRunning;
  final ValueChanged<AttachmentSummary> onVerify;
  final ValueChanged<AttachmentSummary> onExport;
  final ValueChanged<AttachmentSummary> onVoid;
  final ValueChanged<AttachmentSummary> onRestore;
  final ValueChanged<AttachmentSummary> onDelete;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 12, 8, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _AttachmentTypeIcon(item: item),
              const SizedBox(width: 10),
              Expanded(child: _AttachmentFileIdentity(item: item)),
              const SizedBox(width: 8),
              _StatusBadge(status: item.status),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                Icons.account_tree_outlined,
                size: 17,
                color: colorScheme.primary,
              ),
              const SizedBox(width: 7),
              Expanded(
                child: Text(
                  _linkText(item),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: item.hasActiveLinks
                        ? colorScheme.onSurface
                        : colorScheme.primary,
                    fontWeight: item.hasActiveLinks
                        ? FontWeight.w500
                        : FontWeight.w700,
                    letterSpacing: 0,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              _IntegrityIndicator(item: item),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  _formatDateTime(item.createdAt),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                    fontFeatures: const [FontFeature.tabularFigures()],
                    letterSpacing: 0,
                  ),
                ),
              ),
              _AttachmentActions(
                item: item,
                isRunning: isRunning,
                onVerify: onVerify,
                onExport: onExport,
                onVoid: onVoid,
                onRestore: onRestore,
                onDelete: onDelete,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _AttachmentFileIdentity extends StatelessWidget {
  const _AttachmentFileIdentity({required this.item});

  final AttachmentSummary item;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          item.originalName,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
            fontWeight: FontWeight.w800,
            letterSpacing: 0,
          ),
        ),
        const SizedBox(height: 3),
        Text(
          '${AttachmentTypeCatalog.label(item.attachmentType)}  ·  ${_formatBytes(item.sizeBytes)}  ·  ${item.createdBy}',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: Theme.of(context).textTheme.labelSmall?.copyWith(
            color: colorScheme.onSurfaceVariant,
            letterSpacing: 0,
          ),
        ),
      ],
    );
  }
}

class _AttachmentTypeIcon extends StatelessWidget {
  const _AttachmentTypeIcon({required this.item});

  final AttachmentSummary item;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final color = item.fileExists ? colorScheme.primary : colorScheme.error;
    return Container(
      width: 42,
      height: 42,
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(7),
      ),
      child: Icon(_attachmentIcon(item.attachmentType), color: color, size: 21),
    );
  }
}

class _IntegrityIndicator extends StatelessWidget {
  const _IntegrityIndicator({required this.item});

  final AttachmentSummary item;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final color = item.fileExists ? colorScheme.primary : colorScheme.error;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(
          item.fileExists
              ? Icons.check_circle_outline_rounded
              : Icons.error_outline_rounded,
          size: 16,
          color: color,
        ),
        const SizedBox(width: 5),
        Flexible(
          child: Text(
            item.fileExists ? '已存储' : '缺失',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: color,
              fontWeight: FontWeight.w700,
              letterSpacing: 0,
            ),
          ),
        ),
      ],
    );
  }
}

class _AttachmentActions extends StatelessWidget {
  const _AttachmentActions({
    required this.item,
    required this.isRunning,
    required this.onVerify,
    required this.onExport,
    required this.onVoid,
    required this.onRestore,
    required this.onDelete,
  });

  final AttachmentSummary item;
  final bool isRunning;
  final ValueChanged<AttachmentSummary> onVerify;
  final ValueChanged<AttachmentSummary> onExport;
  final ValueChanged<AttachmentSummary> onVoid;
  final ValueChanged<AttachmentSummary> onRestore;
  final ValueChanged<AttachmentSummary> onDelete;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton(
          tooltip: '完整性校验',
          onPressed: isRunning ? null : () => onVerify(item),
          constraints: const BoxConstraints.tightFor(width: 36, height: 36),
          padding: EdgeInsets.zero,
          icon: const Icon(Icons.verified_outlined, size: 20),
        ),
        IconButton(
          tooltip: '导出副本',
          onPressed: isRunning || !item.isActive || !item.fileExists
              ? null
              : () => onExport(item),
          constraints: const BoxConstraints.tightFor(width: 36, height: 36),
          padding: EdgeInsets.zero,
          icon: const Icon(Icons.file_download_outlined, size: 20),
        ),
        SizedBox(
          width: 36,
          height: 36,
          child: PopupMenuButton<String>(
            tooltip: '更多操作',
            enabled: !isRunning,
            padding: EdgeInsets.zero,
            iconSize: 20,
            onSelected: (value) {
              switch (value) {
                case 'void':
                  onVoid(item);
                case 'restore':
                  onRestore(item);
                case 'delete':
                  onDelete(item);
              }
            },
            itemBuilder: (context) => [
              if (item.status == AttachmentStatus.active)
                const PopupMenuItem(
                  value: 'void',
                  child: _MenuLabel(icon: Icons.block_outlined, text: '作废'),
                ),
              if (item.status != AttachmentStatus.active)
                const PopupMenuItem(
                  value: 'restore',
                  child: _MenuLabel(icon: Icons.restore_rounded, text: '恢复有效'),
                ),
              if (item.status != AttachmentStatus.deleted)
                const PopupMenuItem(
                  value: 'delete',
                  child: _MenuLabel(
                    icon: Icons.delete_outline_rounded,
                    text: '删除记录',
                    destructive: true,
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _MenuLabel extends StatelessWidget {
  const _MenuLabel({
    required this.icon,
    required this.text,
    this.destructive = false,
  });

  final IconData icon;
  final String text;
  final bool destructive;

  @override
  Widget build(BuildContext context) {
    final color = destructive ? Theme.of(context).colorScheme.error : null;
    return Row(
      children: [
        Icon(icon, size: 18, color: color),
        const SizedBox(width: 10),
        Text(text, style: TextStyle(color: color)),
      ],
    );
  }
}

class _AttachmentPager extends StatelessWidget {
  const _AttachmentPager({
    required this.result,
    required this.onPreviousPage,
    required this.onNextPage,
  });

  final AttachmentListResult result;
  final VoidCallback? onPreviousPage;
  final VoidCallback? onNextPage;

  @override
  Widget build(BuildContext context) {
    if (result.total == 0 || result.totalPages <= 1) {
      return const SizedBox.shrink();
    }

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton(
          tooltip: '上一页',
          onPressed: onPreviousPage,
          icon: const Icon(Icons.chevron_left_rounded),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Text(
            '第 ${result.query.safePage} / ${result.totalPages} 页',
            style: Theme.of(context).textTheme.labelMedium?.copyWith(
              fontWeight: FontWeight.w700,
              fontFeatures: const [FontFeature.tabularFigures()],
              letterSpacing: 0,
            ),
          ),
        ),
        IconButton(
          tooltip: '下一页',
          onPressed: onNextPage,
          icon: const Icon(Icons.chevron_right_rounded),
        ),
      ],
    );
  }
}

class _AttachmentUploadDialog extends ConsumerStatefulWidget {
  const _AttachmentUploadDialog({required this.writeContext});

  final WriteContext writeContext;

  @override
  ConsumerState<_AttachmentUploadDialog> createState() =>
      _AttachmentUploadDialogState();
}

class _AttachmentUploadDialogState
    extends ConsumerState<_AttachmentUploadDialog> {
  String? _filePath;
  String _attachmentType = AttachmentTypeCatalog.idCard;
  String _targetType = '';
  String? _selectedTargetId;
  String? _targetSearchMessage;
  bool _isTargetSearching = false;
  final _targetKeywordController = TextEditingController();
  Future<List<AttachmentTargetOption>>? _targetsFuture;

  @override
  void dispose() {
    _targetKeywordController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final selectedTargetRequired = _targetType.isNotEmpty;
    final canSave =
        _filePath != null &&
        (!selectedTargetRequired || _selectedTargetId != null);
    final colorScheme = Theme.of(context).colorScheme;
    final dialogHeight = (MediaQuery.sizeOf(context).height - 48).clamp(
      0.0,
      660.0,
    );

    return Dialog(
      key: const ValueKey('attachment-upload-dialog'),
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      backgroundColor: colorScheme.surfaceContainerLowest,
      surfaceTintColor: Colors.transparent,
      elevation: 8,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        side: BorderSide(color: colorScheme.outlineVariant),
        borderRadius: BorderRadius.circular(8),
      ),
      child: SizedBox(
        key: const ValueKey('attachment-upload-surface'),
        width: 760,
        height: dialogHeight,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _AttachmentUploadHeader(onClose: () => Navigator.of(context).pop()),
            Expanded(
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _AttachmentUploadSection(
                      key: const ValueKey('attachment-upload-file-section'),
                      icon: Icons.description_outlined,
                      title: '文件资料',
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _SelectedFileBox(
                            filePath: _filePath,
                            onPickFile: _pickFile,
                          ),
                          const SizedBox(height: 16),
                          _ConstrainedUploadField(
                            maxWidth: 340,
                            child: _UploadField(
                              label: '材料类型',
                              child: _UploadDropdown<String>(
                                fieldKey: 'attachment-upload-material-type',
                                value: _attachmentType,
                                items: [
                                  for (final type in AttachmentTypeCatalog.all)
                                    DropdownMenuItem(
                                      value: type,
                                      child: Text(
                                        AttachmentTypeCatalog.label(type),
                                      ),
                                    ),
                                ],
                                onChanged: (value) {
                                  if (value == null) return;
                                  setState(() => _attachmentType = value);
                                },
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    Divider(height: 1, color: colorScheme.outlineVariant),
                    _AttachmentUploadSection(
                      key: const ValueKey('attachment-upload-link-section'),
                      icon: Icons.account_tree_outlined,
                      title: '归档关联',
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          LayoutBuilder(
                            builder: (context, constraints) {
                              final targetField = _UploadField(
                                label: '关联对象',
                                child: _UploadDropdown<String>(
                                  fieldKey: 'attachment-upload-target-type',
                                  value: _targetType,
                                  items: const [
                                    DropdownMenuItem(
                                      value: '',
                                      child: Text('暂不关联'),
                                    ),
                                    DropdownMenuItem(
                                      value: AttachmentObjectType.person,
                                      child: Text('人员档案'),
                                    ),
                                    DropdownMenuItem(
                                      value: AttachmentObjectType.household,
                                      child: Text('家庭档案'),
                                    ),
                                  ],
                                  onChanged: (value) {
                                    setState(() {
                                      _targetType = value ?? '';
                                      _selectedTargetId = null;
                                      _targetKeywordController.clear();
                                      _targetsFuture = null;
                                      _targetSearchMessage = null;
                                      _isTargetSearching = false;
                                    });
                                  },
                                ),
                              );
                              if (_targetType.isEmpty) {
                                return _ConstrainedUploadField(
                                  maxWidth: 340,
                                  child: targetField,
                                );
                              }

                              final searchField = _UploadField(
                                label:
                                    _targetType == AttachmentObjectType.person
                                    ? '查找人员档案'
                                    : '查找家庭档案',
                                child: _UploadTargetSearch(
                                  controller: _targetKeywordController,
                                  hintText:
                                      _targetType == AttachmentObjectType.person
                                      ? '姓名、身份证号或户号'
                                      : '户号、住址或户主',
                                  onSearch: _isTargetSearching
                                      ? null
                                      : _searchTargets,
                                ),
                              );
                              if (constraints.maxWidth < 560) {
                                return Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    targetField,
                                    const SizedBox(height: 12),
                                    searchField,
                                  ],
                                );
                              }

                              return Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  SizedBox(width: 220, child: targetField),
                                  const SizedBox(width: 12),
                                  Expanded(child: searchField),
                                ],
                              );
                            },
                          ),
                          if (_targetType.isNotEmpty) ...[
                            const SizedBox(height: 10),
                            _TargetResultList(
                              future: _targetsFuture,
                              message: _targetSearchMessage,
                              selectedTargetId: _selectedTargetId,
                              onSelected: (target) {
                                setState(
                                  () => _selectedTargetId = target.objectId,
                                );
                              },
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            _AttachmentUploadFooter(
              canSave: canSave,
              onCancel: () => Navigator.of(context).pop(),
              onSave: () {
                Navigator.of(context).pop(
                  UploadAttachmentInput(
                    sourcePath: _filePath!,
                    attachmentType: _attachmentType,
                    objectType: _targetType.isEmpty ? null : _targetType,
                    objectId: _selectedTargetId,
                    linkType: _targetType.isEmpty
                        ? null
                        : AttachmentLinkTypeCatalog.defaultForAttachmentType(
                            _attachmentType,
                          ),
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _pickFile() async {
    final result = await FilePicker.pickFiles(
      dialogTitle: '选择附件',
      allowMultiple: false,
      withData: false,
    );
    final path = result?.files.single.path;
    if (path == null || !mounted) return;
    setState(() => _filePath = path);
  }

  void _searchTargets() {
    if (_targetType.isEmpty) return;
    final keyword = AttachmentTargetSearchPolicy.normalize(
      _targetKeywordController.text,
    );
    final validationMessage = AttachmentTargetSearchPolicy.validationMessage(
      keyword,
      objectType: _targetType,
    );
    if (validationMessage != null) {
      setState(() {
        _selectedTargetId = null;
        _targetsFuture = null;
        _targetSearchMessage = validationMessage;
        _isTargetSearching = false;
      });
      return;
    }

    final future = ref
        .read(attachmentServiceProvider)
        .searchTargets(
          widget.writeContext,
          objectType: _targetType,
          keyword: keyword,
        );
    setState(() {
      _selectedTargetId = null;
      _targetsFuture = future;
      _targetSearchMessage = null;
      _isTargetSearching = true;
    });
    future.then<void>(
      (_) => _finishTargetSearch(future),
      onError: (Object _, StackTrace _) => _finishTargetSearch(future),
    );
  }

  void _finishTargetSearch(Future<List<AttachmentTargetOption>> future) {
    if (!mounted || !identical(_targetsFuture, future)) return;
    setState(() => _isTargetSearching = false);
  }
}

class _AttachmentUploadHeader extends StatelessWidget {
  const _AttachmentUploadHeader({required this.onClose});

  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Container(
      key: const ValueKey('attachment-upload-header'),
      padding: const EdgeInsets.fromLTRB(18, 14, 10, 14),
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerLowest,
        border: Border(bottom: BorderSide(color: colorScheme.outlineVariant)),
      ),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: colorScheme.primary.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(
              Icons.upload_file_rounded,
              size: 20,
              color: colorScheme.primary,
            ),
          ),
          const SizedBox(width: 11),
          Expanded(
            child: Text(
              '上传附件',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w800,
                letterSpacing: 0,
              ),
            ),
          ),
          IconButton(
            key: const ValueKey('attachment-upload-close'),
            tooltip: '关闭',
            onPressed: onClose,
            icon: const Icon(Icons.close_rounded, size: 20),
          ),
        ],
      ),
    );
  }
}

class _AttachmentUploadFooter extends StatelessWidget {
  const _AttachmentUploadFooter({
    required this.canSave,
    required this.onCancel,
    required this.onSave,
  });

  final bool canSave;
  final VoidCallback onCancel;
  final VoidCallback onSave;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Container(
      key: const ValueKey('attachment-upload-footer'),
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 13),
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerLow,
        border: Border(top: BorderSide(color: colorScheme.outlineVariant)),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          SizedBox(
            width: 88,
            height: 40,
            child: OutlinedButton(onPressed: onCancel, child: const Text('取消')),
          ),
          const SizedBox(width: 10),
          SizedBox(
            width: 128,
            height: 40,
            child: FilledButton.icon(
              key: const ValueKey('attachment-upload-submit'),
              onPressed: canSave ? onSave : null,
              icon: const Icon(Icons.lock_rounded, size: 18),
              label: const Text('加密上传'),
            ),
          ),
        ],
      ),
    );
  }
}

class _AttachmentUploadSection extends StatelessWidget {
  const _AttachmentUploadSection({
    super.key,
    required this.icon,
    required this.title,
    required this.child,
  });

  final IconData icon;
  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(icon, size: 18, color: colorScheme.primary),
              const SizedBox(width: 8),
              Text(
                title,
                style: Theme.of(context).textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0,
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          child,
        ],
      ),
    );
  }
}

const _attachmentUploadControlHeight = 40.0;

const _attachmentUploadFieldDecoration = InputDecoration(
  isDense: true,
  contentPadding: EdgeInsets.symmetric(horizontal: 12),
  constraints: BoxConstraints.tightFor(height: _attachmentUploadControlHeight),
);

TextStyle _attachmentUploadFieldTextStyle(BuildContext context) {
  return (Theme.of(context).textTheme.bodyMedium ?? const TextStyle()).copyWith(
    color: Theme.of(context).colorScheme.onSurfaceVariant,
    fontSize: 14,
    fontWeight: FontWeight.w400,
    letterSpacing: 0,
  );
}

class _SelectedFileBox extends StatelessWidget {
  const _SelectedFileBox({required this.filePath, required this.onPickFile});

  final String? filePath;
  final VoidCallback onPickFile;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final hasFile = filePath != null;
    return Container(
      key: const ValueKey('attachment-upload-file-control'),
      height: _attachmentUploadControlHeight,
      padding: const EdgeInsets.only(left: 12, right: 6),
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerLowest,
        border: Border.all(color: colorScheme.outlineVariant),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        children: [
          Icon(
            hasFile
                ? Icons.description_rounded
                : Icons.insert_drive_file_outlined,
            size: 20,
            color: hasFile ? colorScheme.primary : colorScheme.onSurfaceVariant,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              hasFile ? p.basename(filePath!) : '未选择文件',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: hasFile
                    ? colorScheme.onSurface
                    : colorScheme.onSurfaceVariant,
                fontWeight: hasFile ? FontWeight.w600 : FontWeight.w400,
                letterSpacing: 0,
              ),
            ),
          ),
          const SizedBox(width: 8),
          SizedBox(
            height: 36,
            child: TextButton.icon(
              key: const ValueKey('attachment-upload-file-picker'),
              onPressed: onPickFile,
              icon: const Icon(Icons.folder_open_rounded, size: 18),
              label: Text(hasFile ? '重新选择' : '选择文件'),
            ),
          ),
        ],
      ),
    );
  }
}

class _ConstrainedUploadField extends StatelessWidget {
  const _ConstrainedUploadField({required this.maxWidth, required this.child});

  final double maxWidth;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.centerLeft,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: SizedBox(width: double.infinity, child: child),
      ),
    );
  }
}

class _UploadField extends StatelessWidget {
  const _UploadField({required this.label, required this.child});

  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          label,
          style: Theme.of(context).textTheme.labelSmall?.copyWith(
            color: colorScheme.onSurfaceVariant,
            fontWeight: FontWeight.w700,
            letterSpacing: 0,
          ),
        ),
        const SizedBox(height: 6),
        child,
      ],
    );
  }
}

class _UploadDropdown<T> extends StatelessWidget {
  const _UploadDropdown({
    required this.fieldKey,
    required this.value,
    required this.items,
    required this.onChanged,
    this.enabled = true,
  });

  final String fieldKey;
  final T value;
  final List<DropdownMenuItem<T>> items;
  final ValueChanged<T?> onChanged;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final fieldTextStyle = _attachmentUploadFieldTextStyle(context);
    final fieldTheme = Theme.of(
      context,
    ).copyWith(focusColor: Colors.transparent, hoverColor: Colors.transparent);
    return SizedBox(
      key: ValueKey(fieldKey),
      height: _attachmentUploadControlHeight,
      child: InputDecorator(
        isEmpty: false,
        decoration: _attachmentUploadFieldDecoration.copyWith(enabled: enabled),
        child: DropdownButtonHideUnderline(
          child: Theme(
            data: fieldTheme,
            child: SizedBox.expand(
              child: DropdownButton<T>(
                value: value,
                isDense: true,
                isExpanded: true,
                focusColor: Colors.transparent,
                style: fieldTextStyle,
                items: items,
                onChanged: enabled ? onChanged : null,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _UploadTargetSearch extends StatelessWidget {
  const _UploadTargetSearch({
    required this.controller,
    required this.hintText,
    required this.onSearch,
  });

  final TextEditingController controller;
  final String hintText;
  final VoidCallback? onSearch;

  @override
  Widget build(BuildContext context) {
    final fieldTextStyle = _attachmentUploadFieldTextStyle(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        final searchField = SizedBox(
          key: const ValueKey('attachment-upload-target-search-field'),
          height: _attachmentUploadControlHeight,
          child: TextField(
            controller: controller,
            textInputAction: TextInputAction.search,
            style: fieldTextStyle,
            decoration: _attachmentUploadFieldDecoration.copyWith(
              hintText: hintText,
              hintStyle: fieldTextStyle,
              prefixIcon: const Icon(Icons.manage_search_rounded, size: 19),
              prefixIconConstraints: const BoxConstraints(
                minWidth: _attachmentUploadControlHeight,
                minHeight: _attachmentUploadControlHeight,
              ),
            ),
            onSubmitted: (_) => onSearch?.call(),
          ),
        );
        final searchButton = SizedBox(
          key: const ValueKey('attachment-upload-target-search-button'),
          width: constraints.maxWidth < 420 ? double.infinity : 96,
          height: _attachmentUploadControlHeight,
          child: OutlinedButton.icon(
            onPressed: onSearch,
            icon: const Icon(Icons.search_rounded, size: 18),
            label: const Text('查找'),
          ),
        );
        if (constraints.maxWidth < 420) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [searchField, const SizedBox(height: 8), searchButton],
          );
        }
        return Row(
          children: [
            Expanded(child: searchField),
            const SizedBox(width: 10),
            searchButton,
          ],
        );
      },
    );
  }
}

class _TargetResultList extends StatelessWidget {
  const _TargetResultList({
    required this.future,
    required this.message,
    required this.selectedTargetId,
    required this.onSelected,
  });

  final Future<List<AttachmentTargetOption>>? future;
  final String? message;
  final String? selectedTargetId;
  final ValueChanged<AttachmentTargetOption> onSelected;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final targetFuture = future;
    return Container(
      key: const ValueKey('attachment-upload-target-results'),
      height: 168,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerLowest,
        border: Border.all(color: colorScheme.outlineVariant),
        borderRadius: BorderRadius.circular(8),
      ),
      child: targetFuture == null
          ? _UploadTargetState(
              icon: message == null
                  ? Icons.manage_search_outlined
                  : Icons.info_outline_rounded,
              text: message ?? '输入关键词后查找档案',
            )
          : FutureBuilder<List<AttachmentTargetOption>>(
              future: targetFuture,
              builder: (context, snapshot) {
                if (snapshot.connectionState != ConnectionState.done) {
                  return const Center(
                    child: SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  );
                }
                if (snapshot.hasError) {
                  return _UploadTargetState(
                    icon: Icons.error_outline_rounded,
                    text: '查找失败：${snapshot.error}',
                    isError: true,
                  );
                }
                final items = snapshot.data ?? const <AttachmentTargetOption>[];
                if (items.isEmpty) {
                  return const _UploadTargetState(
                    icon: Icons.search_off_rounded,
                    text: '没有找到匹配档案',
                  );
                }
                final list = ListView.separated(
                  padding: EdgeInsets.zero,
                  itemCount: items.length,
                  separatorBuilder: (context, index) =>
                      Divider(height: 1, color: colorScheme.outlineVariant),
                  itemBuilder: (context, index) {
                    final item = items[index];
                    final selected = item.objectId == selectedTargetId;
                    return _AttachmentTargetResultItem(
                      item: item,
                      selected: selected,
                      onTap: () => onSelected(item),
                    );
                  },
                );
                if (items.length < AttachmentTargetSearchPolicy.resultLimit) {
                  return list;
                }
                return Column(
                  children: [
                    Expanded(child: list),
                    Container(
                      height: 28,
                      alignment: Alignment.centerLeft,
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      decoration: BoxDecoration(
                        color: colorScheme.surfaceContainerLow,
                        border: Border(
                          top: BorderSide(color: colorScheme.outlineVariant),
                        ),
                      ),
                      child: Text(
                        '仅显示前 10 条，请补充关键词',
                        style: Theme.of(context).textTheme.labelSmall?.copyWith(
                          color: colorScheme.onSurfaceVariant,
                          letterSpacing: 0,
                        ),
                      ),
                    ),
                  ],
                );
              },
            ),
    );
  }
}

class _AttachmentTargetResultItem extends StatelessWidget {
  const _AttachmentTargetResultItem({
    required this.item,
    required this.selected,
    required this.onTap,
  });

  final AttachmentTargetOption item;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        color: selected
            ? colorScheme.primary.withValues(alpha: 0.06)
            : Colors.transparent,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 14, 10),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 1),
                  child: Icon(
                    selected
                        ? Icons.radio_button_checked_rounded
                        : Icons.radio_button_unchecked_rounded,
                    size: 19,
                    color: selected
                        ? colorScheme.primary
                        : colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(width: 11),
                Expanded(
                  child: item.objectType == AttachmentObjectType.person
                      ? _PersonTargetResultContent(item: item)
                      : item.objectType == AttachmentObjectType.household
                      ? _HouseholdTargetResultContent(item: item)
                      : _GenericTargetResultContent(item: item),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _PersonTargetResultContent extends StatelessWidget {
  const _PersonTargetResultContent({required this.item});

  final AttachmentTargetOption item;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Flexible(
              child: Text(
                item.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0,
                ),
              ),
            ),
            const SizedBox(width: 7),
            Text(
              '· ${item.gender ?? '未登记'} · ${item.age == null ? '年龄未核实' : '${item.age} 岁'}',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: colorScheme.onSurfaceVariant,
                letterSpacing: 0,
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Wrap(
          spacing: 14,
          runSpacing: 6,
          children: [
            SizedBox(
              width: 230,
              child: _TargetMetadata(
                icon: Icons.badge_outlined,
                label: '身份证号',
                value: item.idCardDisplay ?? '未登记',
              ),
            ),
            SizedBox(
              width: 160,
              child: _TargetMetadata(
                icon: Icons.location_on_outlined,
                label: '所属村',
                value: item.villageName ?? '未登记',
              ),
            ),
            SizedBox(
              width: 130,
              child: _TargetMetadata(
                icon: Icons.home_outlined,
                label: '户号',
                value: item.householdNo ?? '未入户',
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _HouseholdTargetResultContent extends StatelessWidget {
  const _HouseholdTargetResultContent({required this.item});

  final AttachmentTargetOption item;

  @override
  Widget build(BuildContext context) {
    final householdNo = _HouseholdTargetField(
      icon: Icons.tag_rounded,
      label: '户号',
      value: item.householdNo ?? '未登记',
      primary: true,
      tabular: true,
    );
    final householdHead = _HouseholdTargetField(
      icon: Icons.person_outline_rounded,
      label: '户主',
      value: item.householdHeadName ?? '未设置',
      primary: true,
    );
    final village = _HouseholdTargetField(
      icon: Icons.location_on_outlined,
      label: '所属村',
      value: item.villageName ?? '未登记',
    );
    final town = _HouseholdTargetField(
      icon: Icons.account_balance_outlined,
      label: '所属乡镇',
      value: item.townName ?? '未登记',
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < 520) {
          return Column(
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: householdNo),
                  const SizedBox(width: 14),
                  Expanded(child: householdHead),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: village),
                  const SizedBox(width: 14),
                  Expanded(child: town),
                ],
              ),
            ],
          );
        }

        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(flex: 2, child: householdNo),
            const SizedBox(width: 18),
            Expanded(flex: 2, child: householdHead),
            const SizedBox(width: 18),
            Expanded(flex: 3, child: village),
            const SizedBox(width: 18),
            Expanded(flex: 3, child: town),
          ],
        );
      },
    );
  }
}

class _HouseholdTargetField extends StatelessWidget {
  const _HouseholdTargetField({
    required this.icon,
    required this.label,
    required this.value,
    this.primary = false,
    this.tabular = false,
  });

  final IconData icon;
  final String label;
  final String value;
  final bool primary;
  final bool tabular;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            Icon(icon, size: 14, color: colorScheme.onSurfaceVariant),
            const SizedBox(width: 5),
            Expanded(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 0,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 3),
        Text(
          value,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
            color: colorScheme.onSurface,
            fontWeight: primary ? FontWeight.w800 : FontWeight.w600,
            fontFeatures: tabular ? const [FontFeature.tabularFigures()] : null,
            letterSpacing: 0,
          ),
        ),
      ],
    );
  }
}

class _TargetMetadata extends StatelessWidget {
  const _TargetMetadata({
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Row(
      children: [
        Icon(icon, size: 15, color: colorScheme.onSurfaceVariant),
        const SizedBox(width: 5),
        Text(
          '$label ',
          style: Theme.of(context).textTheme.labelSmall?.copyWith(
            color: colorScheme.onSurfaceVariant,
            letterSpacing: 0,
          ),
        ),
        Expanded(
          child: Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.labelMedium?.copyWith(
              color: colorScheme.onSurface,
              fontWeight: FontWeight.w600,
              fontFeatures: const [FontFeature.tabularFigures()],
              letterSpacing: 0,
            ),
          ),
        ),
      ],
    );
  }
}

class _GenericTargetResultContent extends StatelessWidget {
  const _GenericTargetResultContent({required this.item});

  final AttachmentTargetOption item;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          item.label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
            fontWeight: FontWeight.w800,
            letterSpacing: 0,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          item.detail,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
            color: colorScheme.onSurfaceVariant,
            letterSpacing: 0,
          ),
        ),
      ],
    );
  }
}

class _UploadTargetState extends StatelessWidget {
  const _UploadTargetState({
    required this.icon,
    required this.text,
    this.isError = false,
  });

  final IconData icon;
  final String text;
  final bool isError;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final color = isError ? colorScheme.error : colorScheme.onSurfaceVariant;
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 25, color: color),
            const SizedBox(height: 8),
            Text(
              text,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: color, letterSpacing: 0),
            ),
          ],
        ),
      ),
    );
  }
}

class _InlineNotice extends StatelessWidget {
  const _InlineNotice({
    required this.icon,
    required this.text,
    required this.isError,
  });

  final IconData icon;
  final String text;
  final bool isError;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final color = isError ? colorScheme.error : colorScheme.primary;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        border: Border.all(color: color.withValues(alpha: 0.22)),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          children: [
            Icon(icon, color: color, size: 18),
            const SizedBox(width: 10),
            Expanded(child: Text(text)),
          ],
        ),
      ),
    );
  }
}

class _StatusBadge extends StatelessWidget {
  const _StatusBadge({required this.status});

  final String status;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final isActive = status == AttachmentStatus.active;
    final isDeleted = status == AttachmentStatus.deleted;
    final foreground = isDeleted
        ? colorScheme.error
        : isActive
        ? colorScheme.primary
        : colorScheme.onSurfaceVariant;
    final background = foreground.withValues(alpha: 0.08);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: background,
        border: Border.all(color: foreground.withValues(alpha: 0.22)),
        borderRadius: BorderRadius.circular(7),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
        child: Text(
          AttachmentStatus.label(status),
          style: Theme.of(context).textTheme.labelSmall?.copyWith(
            color: foreground,
            fontWeight: FontWeight.w800,
            letterSpacing: 0,
          ),
        ),
      ),
    );
  }
}

String _linkText(AttachmentSummary item) {
  final activeLinks = [
    for (final link in item.links)
      if (link.status == 'active')
        '${AttachmentObjectType.label(link.objectType)} · ${link.objectLabel}',
  ];
  if (activeLinks.isEmpty) return '未关联';
  return activeLinks.join('；');
}

IconData _attachmentIcon(String type) {
  return switch (type) {
    AttachmentTypeCatalog.idCard => Icons.badge_outlined,
    AttachmentTypeCatalog.householdRegister => Icons.menu_book_outlined,
    AttachmentTypeCatalog.dibaoProof => Icons.volunteer_activism_outlined,
    AttachmentTypeCatalog.disabilityProof => Icons.accessible_outlined,
    AttachmentTypeCatalog.medicalProof => Icons.medical_information_outlined,
    AttachmentTypeCatalog.socialProof => Icons.receipt_long_outlined,
    AttachmentTypeCatalog.deathProof => Icons.description_outlined,
    AttachmentTypeCatalog.employmentProof => Icons.work_outline_rounded,
    AttachmentTypeCatalog.militaryProof => Icons.military_tech_outlined,
    _ => Icons.insert_drive_file_outlined,
  };
}

String _formatBytes(int bytes) {
  if (bytes < 1024) return '$bytes B';
  final kb = bytes / 1024;
  if (kb < 1024) return '${kb.toStringAsFixed(kb >= 100 ? 0 : 1)} KB';
  final mb = kb / 1024;
  if (mb < 1024) return '${mb.toStringAsFixed(mb >= 100 ? 0 : 1)} MB';
  final gb = mb / 1024;
  return '${gb.toStringAsFixed(gb >= 100 ? 0 : 1)} GB';
}

String _formatDateTime(DateTime value) {
  final local = value.toLocal();
  String two(int number) => number.toString().padLeft(2, '0');
  return '${local.year}-${two(local.month)}-${two(local.day)} '
      '${two(local.hour)}:${two(local.minute)}';
}

String? _emptyToNull(String? value) {
  final trimmed = value?.trim();
  return trimmed == null || trimmed.isEmpty ? null : trimmed;
}
