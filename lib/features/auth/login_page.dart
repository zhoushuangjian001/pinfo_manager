import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:path/path.dart' as p;

import '../../app/session/package_session.dart';

class LoginPage extends ConsumerStatefulWidget {
  const LoginPage({super.key, this.notice});

  final String? notice;

  @override
  ConsumerState<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends ConsumerState<LoginPage> {
  static const _pageBackground = Color(0xFFF1F4EF);
  static const _softGreen = Color(0xFFE7EFE8);
  static const _identityBackground = Color(0xFFF7F9F6);
  static const _mutedInk = Color(0xFF59665D);

  final _usernameController = TextEditingController(text: 'admin');
  final _passwordController = TextEditingController();
  bool _obscurePassword = true;

  @override
  void dispose() {
    _usernameController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(packageSessionControllerProvider);
    final isCompact = MediaQuery.sizeOf(context).width < 760;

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
                        const _LoginBrandHeader(),
                        const SizedBox(height: 22),
                        if (widget.notice != null) ...[
                          _LoginNoticeBanner(message: widget.notice!),
                          const SizedBox(height: 12),
                        ],
                        _LoginWorkspace(
                          session: session,
                          isCompact: isCompact,
                          usernameController: _usernameController,
                          passwordController: _passwordController,
                          obscurePassword: _obscurePassword,
                          onTogglePasswordVisibility: () => setState(
                            () => _obscurePassword = !_obscurePassword,
                          ),
                          onChangePackage: session.isBusy
                              ? null
                              : () => context.go('/package/select'),
                          onLogin: session.isBusy ? null : _login,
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

  Future<void> _login() async {
    final ok = await ref
        .read(packageSessionControllerProvider.notifier)
        .login(
          username: _usernameController.text,
          password: _passwordController.text,
        );
    if (!mounted) return;
    if (ok) context.go('/app/dashboard/town');
  }
}

class _LoginBrandHeader extends StatelessWidget {
  const _LoginBrandHeader();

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
                        color: _LoginPageState._softGreen,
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

class _LoginWorkspace extends StatelessWidget {
  const _LoginWorkspace({
    required this.session,
    required this.isCompact,
    required this.usernameController,
    required this.passwordController,
    required this.obscurePassword,
    required this.onTogglePasswordVisibility,
    required this.onChangePackage,
    required this.onLogin,
  });

  final PackageSessionState session;
  final bool isCompact;
  final TextEditingController usernameController;
  final TextEditingController passwordController;
  final bool obscurePassword;
  final VoidCallback onTogglePasswordVisibility;
  final VoidCallback? onChangePackage;
  final VoidCallback? onLogin;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Container(
      key: const ValueKey('login-workspace'),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(8),
      ),
      foregroundDecoration: BoxDecoration(
        border: Border.all(color: colorScheme.outlineVariant),
        borderRadius: BorderRadius.circular(8),
      ),
      clipBehavior: Clip.antiAlias,
      child: isCompact
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _PackageIdentity(
                  session: session,
                  isCompact: true,
                  onChangePackage: onChangePackage,
                ),
                Divider(color: colorScheme.outlineVariant),
                _LoginForm(
                  session: session,
                  usernameController: usernameController,
                  passwordController: passwordController,
                  obscurePassword: obscurePassword,
                  onTogglePasswordVisibility: onTogglePasswordVisibility,
                  onLogin: onLogin,
                ),
              ],
            )
          : IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SizedBox(
                    width: 286,
                    child: _PackageIdentity(
                      session: session,
                      isCompact: false,
                      onChangePackage: onChangePackage,
                    ),
                  ),
                  VerticalDivider(color: colorScheme.outlineVariant),
                  Expanded(
                    child: _LoginForm(
                      session: session,
                      usernameController: usernameController,
                      passwordController: passwordController,
                      obscurePassword: obscurePassword,
                      onTogglePasswordVisibility: onTogglePasswordVisibility,
                      onLogin: onLogin,
                    ),
                  ),
                ],
              ),
            ),
    );
  }
}

class _PackageIdentity extends StatelessWidget {
  const _PackageIdentity({
    required this.session,
    required this.isCompact,
    required this.onChangePackage,
  });

  final PackageSessionState session;
  final bool isCompact;
  final VoidCallback? onChangePackage;

  @override
  Widget build(BuildContext context) {
    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: Theme.of(context).colorScheme.outlineVariant,
                ),
              ),
              child: Icon(
                Icons.storage_rounded,
                color: Theme.of(context).colorScheme.primary,
                size: 22,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '当前数据包',
                    style: Theme.of(context).textTheme.labelMedium?.copyWith(
                      color: _LoginPageState._mutedInk,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    session.packageName ?? '未选择数据包',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 20),
        _metadataLayout(),
        const SizedBox(height: 8),
        SizedBox(
          width: isCompact ? null : double.infinity,
          child: OutlinedButton.icon(
            onPressed: onChangePackage,
            icon: const Icon(Icons.swap_horiz_rounded, size: 18),
            label: const Text('更换数据包'),
          ),
        ),
      ],
    );

    return ColoredBox(
      color: _LoginPageState._identityBackground,
      child: Padding(
        padding: EdgeInsets.all(isCompact ? 20 : 24),
        child: content,
      ),
    );
  }

  Widget _metadataLayout() {
    if (!isCompact) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final item in _metadata(fillWidth: true)) ...[
            item,
            const SizedBox(height: 12),
          ],
        ],
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final items = _metadata(fillWidth: true);
        if (constraints.maxWidth < 460) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final item in items) ...[item, const SizedBox(height: 10)],
            ],
          );
        }

        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (var index = 0; index < items.length; index++) ...[
              Expanded(child: items[index]),
              if (index < items.length - 1)
                Container(
                  width: 1,
                  height: 48,
                  margin: const EdgeInsets.symmetric(horizontal: 10),
                  color: const Color(0xFFD5DDD4),
                ),
            ],
          ],
        );
      },
    );
  }

  List<Widget> _metadata({required bool fillWidth}) {
    return [
      _IdentityMetadata(
        icon: Icons.location_city_outlined,
        label: '所属乡镇',
        value: session.townName ?? '-',
        fillWidth: fillWidth,
      ),
      _IdentityMetadata(
        icon: Icons.fingerprint_rounded,
        label: '副本标识',
        value: _shortId(session.replicaId),
        fillWidth: fillWidth,
      ),
      Tooltip(
        message: session.packagePath ?? '',
        child: _IdentityMetadata(
          icon: Icons.usb_rounded,
          label: '介质位置',
          value: _packageFolderName(session.packagePath),
          fillWidth: fillWidth,
          maxValueLines: 2,
          valueKey: const ValueKey('package-media-location-value'),
        ),
      ),
    ];
  }

  String _shortId(String? value) {
    if (value == null || value.isEmpty) return '-';
    return value.length <= 8 ? value : value.substring(0, 8);
  }

  String _packageFolderName(String? path) {
    if (path == null || path.isEmpty) return '-';
    return p.basename(path);
  }
}

class _IntegrityBadge extends StatelessWidget {
  const _IntegrityBadge();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
      decoration: BoxDecoration(
        color: const Color(0xFFDDEADF),
        borderRadius: BorderRadius.circular(5),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.verified_user_outlined,
            size: 15,
            color: Theme.of(context).colorScheme.primary,
          ),
          const SizedBox(width: 5),
          Text(
            '数据包可安全登录',
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: Theme.of(context).colorScheme.primary,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

class _IdentityMetadata extends StatelessWidget {
  const _IdentityMetadata({
    required this.icon,
    required this.label,
    required this.value,
    required this.fillWidth,
    this.maxValueLines = 1,
    this.valueKey,
  });

  final IconData icon;
  final String label;
  final String value;
  final bool fillWidth;
  final int maxValueLines;
  final Key? valueKey;

  @override
  Widget build(BuildContext context) {
    final text = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: Theme.of(context).textTheme.labelSmall),
        const SizedBox(height: 1),
        Text(
          key: valueKey,
          value,
          maxLines: maxValueLines,
          overflow: TextOverflow.ellipsis,
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
            color: Theme.of(context).colorScheme.onSurface,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );

    return Row(
      mainAxisSize: fillWidth ? MainAxisSize.max : MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 2),
          child: Icon(icon, size: 17, color: _LoginPageState._mutedInk),
        ),
        const SizedBox(width: 7),
        if (fillWidth) Expanded(child: text) else text,
      ],
    );
  }
}

class _LoginForm extends StatelessWidget {
  const _LoginForm({
    required this.session,
    required this.usernameController,
    required this.passwordController,
    required this.obscurePassword,
    required this.onTogglePasswordVisibility,
    required this.onLogin,
  });

  final PackageSessionState session;
  final TextEditingController usernameController;
  final TextEditingController passwordController;
  final bool obscurePassword;
  final VoidCallback onTogglePasswordVisibility;
  final VoidCallback? onLogin;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 300),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '登录数据包',
                      style: Theme.of(context).textTheme.headlineSmall,
                    ),
                    const SizedBox(height: 6),
                    Text(
                      '验证操作账号后进入人口档案工作台。',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
              const _IntegrityBadge(),
            ],
          ),
          const SizedBox(height: 24),
          TextField(
            key: const ValueKey('login-username-field'),
            controller: usernameController,
            autofillHints: const [AutofillHints.username],
            textInputAction: TextInputAction.next,
            decoration: const InputDecoration(
              labelText: '账号',
              prefixIcon: Icon(Icons.person_outline_rounded),
            ),
          ),
          const SizedBox(height: 14),
          TextField(
            key: const ValueKey('login-password-field'),
            controller: passwordController,
            obscureText: obscurePassword,
            enableSuggestions: false,
            autocorrect: false,
            autofillHints: const [AutofillHints.password],
            textInputAction: TextInputAction.done,
            decoration: InputDecoration(
              labelText: '密码',
              prefixIcon: const Icon(Icons.lock_outline_rounded),
              suffixIconConstraints: const BoxConstraints(
                minWidth: 44,
                minHeight: 44,
              ),
              suffixIcon: Padding(
                padding: const EdgeInsets.only(right: 8),
                child: Align(
                  alignment: Alignment.centerRight,
                  widthFactor: 1,
                  heightFactor: 1,
                  child: Tooltip(
                    message: obscurePassword ? '显示密码' : '隐藏密码',
                    child: SizedBox.square(
                      dimension: 32,
                      child: IconButton(
                        key: const ValueKey('password-visibility-button'),
                        onPressed: onTogglePasswordVisibility,
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints.tightFor(
                          width: 32,
                          height: 32,
                        ),
                        icon: Icon(
                          obscurePassword
                              ? Icons.visibility_outlined
                              : Icons.visibility_off_outlined,
                          size: 18,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            onSubmitted: (_) => onLogin?.call(),
          ),
          if (session.lastError != null) ...[
            const SizedBox(height: 14),
            _LoginErrorBanner(message: session.lastError!),
          ],
          const SizedBox(height: 20),
          SizedBox(
            height: 44,
            child: FilledButton.icon(
              onPressed: onLogin,
              icon: session.isBusy
                  ? const SizedBox(
                      width: 17,
                      height: 17,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Icon(Icons.login_rounded),
              label: Text(session.isBusy ? '正在验证' : '登录'),
            ),
          ),
          const SizedBox(height: 14),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                Icons.lock_outline_rounded,
                size: 15,
                color: Theme.of(context).colorScheme.primary,
              ),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  '账号验证在本机完成，不连接互联网',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _LoginErrorBanner extends StatelessWidget {
  const _LoginErrorBanner({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: const Color(0xFFF9E5E2),
        border: Border.all(color: const Color(0xFFE6BEB8)),
        borderRadius: BorderRadius.circular(7),
      ),
      child: Row(
        children: [
          Icon(
            Icons.error_outline_rounded,
            size: 18,
            color: Theme.of(context).colorScheme.error,
          ),
          const SizedBox(width: 8),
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

class _LoginNoticeBanner extends StatelessWidget {
  const _LoginNoticeBanner({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    const color = Color(0xFF267447);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        border: Border.all(color: color.withValues(alpha: 0.25)),
        borderRadius: BorderRadius.circular(7),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.check_circle_outline_rounded,
            size: 18,
            color: color,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(message, style: const TextStyle(color: color)),
          ),
        ],
      ),
    );
  }
}
