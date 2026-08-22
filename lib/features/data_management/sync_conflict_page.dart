import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../shared/page_layout/workbench_page_scaffold.dart';

class SyncConflictPage extends StatelessWidget {
  const SyncConflictPage({super.key, required this.sessionId});

  final String sessionId;

  @override
  Widget build(BuildContext context) {
    return WorkbenchPageScaffold(
      title: '同步冲突处理',
      description:
          '同步会话：$sessionId。该功能二期实现，MVP 先保证 change_events 和 sync_states 从第一版开始写入。',
      type: WorkbenchPageType.workflow,
      parentLabel: '双 U盘同步',
      onBack: () => context.go('/app/data/sync'),
      backTooltip: '返回同步入口',
      metadata: [WorkbenchPageMeta(label: '会话', value: sessionId)],
    );
  }
}
