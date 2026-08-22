import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../shared/page_layout/workbench_page_scaffold.dart';

class DataOperationPage extends StatelessWidget {
  const DataOperationPage({
    super.key,
    required this.title,
    required this.description,
    required this.icon,
  });

  final String title;
  final String description;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return WorkbenchPageScaffold(
      title: title,
      description: description,
      type: WorkbenchPageType.workflow,
      parentLabel: '数据管理',
      onBack: () => context.go('/app/data'),
      backTooltip: '返回数据管理',
      children: [
        ListTile(
          leading: Icon(icon),
          title: const Text('流程入口已注册'),
          subtitle: const Text('正式实现将按“预检、预览、确认、事务提交、审计、回滚点”的闭环执行。'),
        ),
      ],
    );
  }
}
