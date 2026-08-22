import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/session/package_session.dart';

class CreatePackagePage extends ConsumerStatefulWidget {
  const CreatePackagePage({super.key});

  @override
  ConsumerState<CreatePackagePage> createState() => _CreatePackagePageState();
}

class _CreatePackagePageState extends ConsumerState<CreatePackagePage> {
  final _packageNameController = TextEditingController(text: '塘河镇人口库');
  final _townNameController = TextEditingController(text: '塘河镇');
  final _adminUsernameController = TextEditingController(text: 'admin');
  final _adminDisplayNameController = TextEditingController(text: '管理员');
  final _passwordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();

  String? _parentDirectoryPath;
  String? _localError;

  @override
  void dispose() {
    _packageNameController.dispose();
    _townNameController.dispose();
    _adminUsernameController.dispose();
    _adminDisplayNameController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(packageSessionControllerProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('新建数据包')),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: Card(
            child: Padding(
              padding: const EdgeInsets.all(28),
              child: ListView(
                shrinkWrap: true,
                children: [
                  Text(
                    '初始化离线人口库',
                    style: Theme.of(context).textTheme.headlineSmall,
                  ),
                  const SizedBox(height: 12),
                  const Text('创建数据包目录、密钥 envelope、加密数据库、管理员账号、乡镇和默认村级资料。'),
                  const SizedBox(height: 24),
                  TextField(
                    controller: _packageNameController,
                    decoration: const InputDecoration(
                      labelText: '数据包名称',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _townNameController,
                    decoration: const InputDecoration(
                      labelText: '乡镇名称',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _adminUsernameController,
                          decoration: const InputDecoration(
                            labelText: '管理员账号',
                            border: OutlineInputBorder(),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: TextField(
                          controller: _adminDisplayNameController,
                          decoration: const InputDecoration(
                            labelText: '管理员名称',
                            border: OutlineInputBorder(),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _passwordController,
                    obscureText: true,
                    decoration: const InputDecoration(
                      labelText: '管理员密码',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _confirmPasswordController,
                    obscureText: true,
                    decoration: const InputDecoration(
                      labelText: '确认密码',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 16),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.folder_rounded),
                    title: Text(_parentDirectoryPath ?? '未选择保存目录'),
                    subtitle: const Text(
                      '请选择 U盘或本机测试目录，软件会创建 .populationpkg 数据包目录。',
                    ),
                    trailing: OutlinedButton(
                      onPressed: session.isBusy
                          ? null
                          : () async {
                              try {
                                final path = await FilePicker.getDirectoryPath(
                                  dialogTitle: '选择数据包保存目录',
                                );
                                if (path == null || !mounted) return;
                                setState(() {
                                  _parentDirectoryPath = path;
                                  _localError = null;
                                });
                              } catch (error) {
                                if (!mounted) return;
                                setState(() => _localError = '目录选择失败：$error');
                              }
                            },
                      child: const Text('选择目录'),
                    ),
                  ),
                  if (_localError != null || session.lastError != null) ...[
                    const SizedBox(height: 12),
                    Text(
                      _localError ?? session.lastError!,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  ],
                  const SizedBox(height: 24),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      TextButton(
                        onPressed: session.isBusy
                            ? null
                            : () => context.go('/package/select'),
                        child: const Text('返回'),
                      ),
                      const SizedBox(width: 8),
                      FilledButton.icon(
                        onPressed: session.isBusy ? null : _createPackage,
                        icon: const Icon(Icons.playlist_add_check_rounded),
                        label: Text(session.isBusy ? '创建中' : '创建数据包'),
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

  Future<void> _createPackage() async {
    final parentPath = _parentDirectoryPath;
    if (parentPath == null) {
      setState(() => _localError = '请先选择保存目录');
      return;
    }
    if (_passwordController.text != _confirmPasswordController.text) {
      setState(() => _localError = '两次输入的密码不一致');
      return;
    }

    setState(() => _localError = null);
    final created = await ref
        .read(packageSessionControllerProvider.notifier)
        .createPackage(
          parentDirectoryPath: parentPath,
          packageName: _packageNameController.text,
          townName: _townNameController.text,
          adminUsername: _adminUsernameController.text,
          adminDisplayName: _adminDisplayNameController.text,
          adminPassword: _passwordController.text,
        );
    if (!mounted) return;
    if (created) context.go('/login');
  }
}
