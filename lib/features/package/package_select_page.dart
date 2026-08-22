import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/session/package_session.dart';
import '../../application/package/package_discovery_service.dart';
import '../../data/package/data_package_store.dart';
import '../shared/app_notifications.dart';

class PackageSelectPage extends ConsumerWidget {
  const PackageSelectPage({super.key});

  static const _pageBackground = Color(0xFFF1F4EF);
  static const _softGreen = Color(0xFFE7EFE8);
  static const _mutedInk = Color(0xFF59665D);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(packageSessionControllerProvider);
    final discovery = ref.watch(packageDiscoveryProvider);
    final isCompact = MediaQuery.sizeOf(context).width < 900;

    return Scaffold(
      backgroundColor: _pageBackground,
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final horizontalPadding = isCompact ? 20.0 : 32.0;
            final verticalPadding = isCompact ? 24.0 : 30.0;
            final centeredHeight =
                constraints.maxHeight - (verticalPadding * 2);

            return SingleChildScrollView(
              padding: EdgeInsets.symmetric(
                horizontal: horizontalPadding,
                vertical: verticalPadding,
              ),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  minHeight: centeredHeight > 0 ? centeredHeight : 0,
                ),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 800),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const _ApplicationHeader(),
                        const SizedBox(height: 22),
                        _DiscoveryPanel(
                          discovery: discovery,
                          session: session,
                          errorMessage: session.lastError,
                          isCompact: isCompact,
                          onRefresh: () =>
                              ref.invalidate(packageDiscoveryProvider),
                          onOpen: (path) => _openPackage(context, ref, path),
                          onChooseDirectory: () =>
                              _chooseDirectory(context, ref),
                          onCreatePackage: () => context.go('/package/create'),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  Future<void> _chooseDirectory(BuildContext context, WidgetRef ref) async {
    try {
      final path = await FilePicker.getDirectoryPath(
        dialogTitle: '选择 .populationpkg 数据包目录',
      );
      if (path == null || !context.mounted) return;
      await _openPackage(context, ref, path);
    } catch (error) {
      if (!context.mounted) return;
      AppNotifications.error('目录选择失败：$error');
    }
  }

  Future<void> _openPackage(
    BuildContext context,
    WidgetRef ref,
    String path,
  ) async {
    final canLogin = await ref
        .read(packageSessionControllerProvider.notifier)
        .selectPackageDirectory(path);
    final selectedSession = ref.read(packageSessionControllerProvider);
    if (!context.mounted || !selectedSession.hasPackage) return;
    context.go(canLogin ? '/login' : '/package/repair');
  }
}

class _ApplicationHeader extends StatelessWidget {
  const _ApplicationHeader();

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return SizedBox(
      height: 66,
      child: Row(
        children: [
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              color: colorScheme.primary,
              borderRadius: BorderRadius.circular(8),
            ),
            child: const Icon(
              Icons.account_balance_rounded,
              size: 25,
              color: Colors.white,
            ),
          ),
          const SizedBox(width: 15),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '乡镇人口信息管理平台',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                    fontSize: 27,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0,
                  ),
                ),
                const SizedBox(height: 4),
                Wrap(
                  spacing: 10,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      '离线人口档案工作台',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: PackageSelectPage._softGreen,
                        borderRadius: BorderRadius.circular(5),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.shield_outlined,
                            size: 14,
                            color: colorScheme.primary,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            '离线安全模式',
                            style: Theme.of(context).textTheme.labelSmall
                                ?.copyWith(
                                  color: colorScheme.primary,
                                  fontWeight: FontWeight.w700,
                                ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _DiscoveryPanel extends StatelessWidget {
  const _DiscoveryPanel({
    required this.discovery,
    required this.session,
    required this.errorMessage,
    required this.isCompact,
    required this.onRefresh,
    required this.onOpen,
    required this.onChooseDirectory,
    required this.onCreatePackage,
  });

  final AsyncValue<PackageDiscoveryResult> discovery;
  final PackageSessionState session;
  final String? errorMessage;
  final bool isCompact;
  final VoidCallback onRefresh;
  final ValueChanged<String> onOpen;
  final VoidCallback onChooseDirectory;
  final VoidCallback onCreatePackage;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border.all(color: colorScheme.outlineVariant),
        borderRadius: BorderRadius.circular(8),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: EdgeInsets.fromLTRB(
              isCompact ? 18 : 22,
              16,
              isCompact ? 12 : 16,
              16,
            ),
            child: isCompact
                ? _compactToolbar(context)
                : _desktopToolbar(context),
          ),
          if (errorMessage != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 0, 18, 14),
              child: _ErrorBanner(message: errorMessage!),
            ),
          Divider(color: colorScheme.outlineVariant),
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 180),
            child: discovery.when(
              loading: () => const _ScanningState(),
              error: (error, stackTrace) =>
                  _ScanErrorState(message: '扫描未完成：$error', onRetry: onRefresh),
              data: (result) => result.packages.isEmpty
                  ? _EmptyDiscoveryState(
                      scannedVolumeCount: result.scannedVolumes.length,
                    )
                  : _PackageList(
                      packages: result.packages,
                      session: session,
                      onOpen: onOpen,
                    ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _desktopToolbar(BuildContext context) {
    return Row(
      children: [
        Expanded(child: _toolbarTitle(context)),
        _commandButton(
          context,
          onPressed: discovery.isLoading ? null : onRefresh,
          icon: Icons.refresh_rounded,
          label: '重新扫描',
        ),
        const SizedBox(width: 6),
        _commandButton(
          context,
          onPressed: session.isBusy ? null : onChooseDirectory,
          icon: Icons.folder_open_outlined,
          label: '选择数据包目录',
        ),
        const SizedBox(width: 6),
        _commandButton(
          context,
          onPressed: session.isBusy ? null : onCreatePackage,
          icon: Icons.create_new_folder_outlined,
          label: '新建数据包',
        ),
      ],
    );
  }

  Widget _compactToolbar(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _toolbarTitle(context),
        const SizedBox(height: 10),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            _commandButton(
              context,
              onPressed: discovery.isLoading ? null : onRefresh,
              icon: Icons.refresh_rounded,
              label: '重新扫描',
            ),
            _commandButton(
              context,
              onPressed: session.isBusy ? null : onChooseDirectory,
              icon: Icons.folder_open_outlined,
              label: '选择数据包目录',
            ),
            _commandButton(
              context,
              onPressed: session.isBusy ? null : onCreatePackage,
              icon: Icons.create_new_folder_outlined,
              label: '新建数据包',
            ),
          ],
        ),
      ],
    );
  }

  Widget _commandButton(
    BuildContext context, {
    required VoidCallback? onPressed,
    required IconData icon,
    required String label,
  }) {
    return OutlinedButton.icon(
      onPressed: onPressed,
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(0, 38),
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 9),
        side: BorderSide(color: Theme.of(context).colorScheme.outlineVariant),
      ),
      icon: Icon(icon, size: 17),
      label: Text(label),
    );
  }

  Widget _toolbarTitle(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '可用数据包',
          style: Theme.of(
            context,
          ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 3),
        Text(
          _discoverySummary(),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: Theme.of(context).textTheme.bodySmall,
        ),
      ],
    );
  }

  String _discoverySummary() {
    return discovery.when(
      loading: () => '正在检查已连接的存储设备',
      error: (error, stackTrace) => '自动扫描暂不可用',
      data: (result) {
        final volumeCount = result.scannedVolumes.length;
        final packageCount = result.packages.length;
        return '已扫描 $volumeCount 个外接介质 · 发现 $packageCount 个数据包';
      },
    );
  }
}

class _ScanningState extends StatelessWidget {
  const _ScanningState();

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      key: const ValueKey('package-discovery-loading'),
      height: 170,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          SizedBox(
            width: 34,
            height: 34,
            child: CircularProgressIndicator(
              strokeWidth: 2.5,
              color: Theme.of(context).colorScheme.primary,
            ),
          ),
          const SizedBox(height: 18),
          Text(
            '正在扫描 U盘数据包',
            style: Theme.of(
              context,
            ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 6),
          Text('读取过程不会修改介质内容', style: Theme.of(context).textTheme.bodySmall),
        ],
      ),
    );
  }
}

class _EmptyDiscoveryState extends StatelessWidget {
  const _EmptyDiscoveryState({required this.scannedVolumeCount});

  final int scannedVolumeCount;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      key: const ValueKey('package-discovery-empty'),
      height: 170,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            width: 52,
            height: 52,
            decoration: BoxDecoration(
              color: const Color(0xFFF0F3EF),
              borderRadius: BorderRadius.circular(8),
            ),
            child: const Icon(
              Icons.usb_off_outlined,
              color: PackageSelectPage._mutedInk,
            ),
          ),
          const SizedBox(height: 16),
          Text(
            '未发现可用数据包',
            style: Theme.of(
              context,
            ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 7),
          Text(
            scannedVolumeCount == 0 ? '当前未检测到外接存储设备' : '已检查外接介质，可稍后重新扫描',
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
      ),
    );
  }
}

class _ScanErrorState extends StatelessWidget {
  const _ScanErrorState({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      key: const ValueKey('package-discovery-error'),
      height: 170,
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.warning_amber_rounded,
              size: 32,
              color: Theme.of(context).colorScheme.error,
            ),
            const SizedBox(height: 12),
            Text(
              message,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 14),
            OutlinedButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh_rounded),
              label: const Text('重新扫描'),
            ),
          ],
        ),
      ),
    );
  }
}

class _PackageList extends StatelessWidget {
  const _PackageList({
    required this.packages,
    required this.session,
    required this.onOpen,
  });

  final List<DiscoveredDataPackage> packages;
  final PackageSessionState session;
  final ValueChanged<String> onOpen;

  @override
  Widget build(BuildContext context) {
    return ListView.separated(
      key: const ValueKey('package-discovery-results'),
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: packages.length,
      separatorBuilder: (context, index) =>
          Divider(color: Theme.of(context).colorScheme.outlineVariant),
      itemBuilder: (context, index) {
        final package = packages[index];
        return _PackageRow(
          package: package,
          isBusy: session.isBusy,
          isSelected:
              session.packagePath == package.metadata.packageDirectory.path,
          onOpen: () => onOpen(package.metadata.packageDirectory.path),
        );
      },
    );
  }
}

class _PackageRow extends StatelessWidget {
  const _PackageRow({
    required this.package,
    required this.isBusy,
    required this.isSelected,
    required this.onOpen,
  });

  final DiscoveredDataPackage package;
  final bool isBusy;
  final bool isSelected;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final metadata = package.metadata;
    final manifest = metadata.manifest;

    return LayoutBuilder(
      builder: (context, constraints) {
        final isNarrow = constraints.maxWidth < 580;
        final details = Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  manifest.packageName,
                  style: Theme.of(
                    context,
                  ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
                ),
                _PackageStatus(metadata: metadata),
              ],
            ),
            const SizedBox(height: 7),
            Text(
              '${manifest.townName} · schema ${manifest.schemaVersion} · 副本 ${_shortId(manifest.localReplicaId)}',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 5),
            Row(
              children: [
                const Icon(
                  Icons.usb_rounded,
                  size: 15,
                  color: PackageSelectPage._mutedInk,
                ),
                const SizedBox(width: 5),
                Expanded(
                  child: Text(
                    '${package.volume.label} · ${metadata.packageDirectory.path}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ),
              ],
            ),
          ],
        );
        final action = FilledButton.icon(
          onPressed: isBusy ? null : onOpen,
          icon: isSelected && isBusy
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                )
              : Icon(
                  _metadataNeedsRepair(metadata)
                      ? Icons.build_outlined
                      : Icons.login_rounded,
                ),
          label: Text(_metadataNeedsRepair(metadata) ? '处理' : '打开'),
        );

        return Padding(
          padding: const EdgeInsets.all(18),
          child: isNarrow
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _PackageIcon(metadata: metadata),
                        const SizedBox(width: 14),
                        Expanded(child: details),
                      ],
                    ),
                    const SizedBox(height: 16),
                    action,
                  ],
                )
              : Row(
                  children: [
                    _PackageIcon(metadata: metadata),
                    const SizedBox(width: 14),
                    Expanded(child: details),
                    const SizedBox(width: 18),
                    action,
                  ],
                ),
        );
      },
    );
  }

  static String _shortId(String value) {
    return value.length <= 8 ? value : value.substring(0, 8);
  }
}

class _PackageIcon extends StatelessWidget {
  const _PackageIcon({required this.metadata});

  final DataPackageMetadata metadata;

  @override
  Widget build(BuildContext context) {
    final needsRepair = _metadataNeedsRepair(metadata);
    return Container(
      width: 46,
      height: 46,
      decoration: BoxDecoration(
        color: needsRepair
            ? const Color(0xFFF9EDE8)
            : PackageSelectPage._softGreen,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Icon(
        needsRepair ? Icons.folder_off_outlined : Icons.folder_copy_outlined,
        color: needsRepair
            ? Theme.of(context).colorScheme.error
            : Theme.of(context).colorScheme.primary,
      ),
    );
  }
}

class _PackageStatus extends StatelessWidget {
  const _PackageStatus({required this.metadata});

  final DataPackageMetadata metadata;

  @override
  Widget build(BuildContext context) {
    final (label, foreground, background) = switch (metadata) {
      DataPackageMetadata(isLocked: true) => (
        '使用中',
        const Color(0xFF8A5513),
        const Color(0xFFFFF0D6),
      ),
      DataPackageMetadata(hasPendingCommit: true) => (
        '待恢复',
        const Color(0xFF8A5513),
        const Color(0xFFFFF0D6),
      ),
      DataPackageMetadata(integrityStatus: DataPackageIntegrityStatus.failed) =>
        ('校验异常', Theme.of(context).colorScheme.error, const Color(0xFFF9E5E2)),
      _ => ('可打开', const Color(0xFF276044), PackageSelectPage._softGreen),
    };

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(5),
      ),
      child: Text(
        label,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
          color: foreground,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

bool _metadataNeedsRepair(DataPackageMetadata metadata) {
  return metadata.integrityStatus == DataPackageIntegrityStatus.failed ||
      metadata.isLocked ||
      metadata.hasPendingCommit;
}

class _ErrorBanner extends StatelessWidget {
  const _ErrorBanner({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: const Color(0xFFF9E5E2),
        border: Border.all(color: const Color(0xFFE6BEB8)),
        borderRadius: BorderRadius.circular(7),
      ),
      child: Row(
        children: [
          Icon(
            Icons.error_outline_rounded,
            size: 19,
            color: Theme.of(context).colorScheme.error,
          ),
          const SizedBox(width: 9),
          Expanded(
            child: Text(
              message,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ),
        ],
      ),
    );
  }
}
