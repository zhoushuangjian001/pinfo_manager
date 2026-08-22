import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/session/package_session.dart';

class PackageRepairPage extends ConsumerWidget {
  const PackageRepairPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(packageSessionControllerProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('数据包修复')),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 680),
          child: Card(
            child: Padding(
              padding: const EdgeInsets.all(28),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '检测到数据包异常',
                    style: Theme.of(context).textTheme.headlineSmall,
                  ),
                  const SizedBox(height: 12),
                  Text(
                    session.readonlyReason ??
                        session.lockReason ??
                        '这里会处理完整性失败、异常锁、pending commit、升级失败回退和备份恢复。',
                  ),
                  if (session.lastError != null) ...[
                    const SizedBox(height: 12),
                    Text(
                      session.lastError!,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  ],
                  const SizedBox(height: 24),
                  Wrap(
                    spacing: 12,
                    runSpacing: 12,
                    children: [
                      FilledButton.icon(
                        onPressed: session.isBusy
                            ? null
                            : () async {
                                final ok = await ref
                                    .read(
                                      packageSessionControllerProvider.notifier,
                                    )
                                    .repairSelectedPackage();
                                if (!context.mounted) return;
                                if (ok) context.go('/login');
                              },
                        icon: const Icon(Icons.health_and_safety_rounded),
                        label: Text(session.isBusy ? '处理中' : '清除异常标记'),
                      ),
                      OutlinedButton(
                        onPressed: session.isBusy
                            ? null
                            : () {
                                ref
                                    .read(
                                      packageSessionControllerProvider.notifier,
                                    )
                                    .closePackage();
                              },
                        child: const Text('关闭数据包'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
