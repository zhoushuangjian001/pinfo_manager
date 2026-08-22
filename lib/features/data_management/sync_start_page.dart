import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../shared/page_layout/workbench_page_scaffold.dart';

class SyncStartPage extends StatelessWidget {
  const SyncStartPage({super.key});

  @override
  Widget build(BuildContext context) {
    return WorkbenchPageScaffold(
      title: '双 U盘同步',
      description: '选择另一个数据包，扫描版本向量，自动合并无冲突变更，再进入冲突处理。',
      type: WorkbenchPageType.workflow,
      parentLabel: '数据管理',
      onBack: () => context.go('/app/data'),
      backTooltip: '返回数据管理',
      children: [
        ListTile(
          leading: const Icon(Icons.folder_open_rounded),
          title: const Text('选择待同步数据包'),
          subtitle: const Text('只允许选择软件识别的数据包目录，禁止直接复制数据库文件合并。'),
          trailing: FilledButton.icon(
            onPressed: () => context.go('/app/data/sync/demo-sync/conflicts'),
            icon: const Icon(Icons.compare_arrows_rounded),
            label: const Text('进入冲突示例'),
          ),
        ),
      ],
    );
  }
}
