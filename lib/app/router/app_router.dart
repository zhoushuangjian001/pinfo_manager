import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../application/query/query_models.dart';
import '../../features/annual/annual_page.dart';
import '../../features/attachments/attachments_page.dart';
import '../../features/audit/audit_page.dart';
import '../../features/auth/login_page.dart';
import '../../features/batch/batch_page.dart';
import '../../features/dashboard/town_dashboard_page.dart';
import '../../features/dashboard/village_dashboard_page.dart';
import '../../features/data_management/data_backup_page.dart';
import '../../features/data_management/data_health_page.dart';
import '../../features/data_management/data_management_page.dart';
import '../../features/data_management/data_operation_page.dart';
import '../../features/data_management/data_restore_page.dart';
import '../../features/data_management/package_repair_page.dart';
import '../../features/data_management/sync_conflict_page.dart';
import '../../features/data_management/sync_start_page.dart';
import '../../features/households/household_detail_page.dart';
import '../../features/households/households_page.dart';
import '../../features/package/create_package_page.dart';
import '../../features/package/package_select_page.dart';
import '../../features/people/person_detail_page.dart';
import '../../features/people/people_page.dart';
import '../../features/query/query_page.dart';
import '../../features/reports/report_templates_page.dart';
import '../../features/reports/reports_page.dart';
import '../../features/settings/settings_page.dart';
import '../../features/settings/account_management_page.dart';
import '../../features/settings/tag_library_page.dart';
import '../session/package_session.dart';
import '../shell/app_shell.dart';

final appRouterProvider = Provider<GoRouter>((ref) {
  final refreshNotifier = RouterRefreshNotifier(ref);
  ref.onDispose(refreshNotifier.dispose);

  return GoRouter(
    initialLocation: '/package/select',
    refreshListenable: refreshNotifier,
    errorBuilder: (context, state) => SystemNoticePage(
      title: '页面不存在',
      message: '当前功能入口不存在或已被移除。',
      icon: Icons.error_outline_rounded,
      actionLabel: '返回乡镇看板',
      onAction: () => context.go('/app/dashboard/town'),
    ),
    redirect: (context, state) {
      final session = ref.read(packageSessionControllerProvider);
      final path = state.uri.path;
      final isPackageRoute = path.startsWith('/package');
      final isLoginRoute = path == '/login';
      final isRepairRoute = path == '/package/repair';
      final isAccountManagementRoute = path.startsWith(
        '/app/settings/accounts',
      );

      if (!session.hasPackage && !isPackageRoute) {
        return '/package/select';
      }

      if (session.hasPackage && session.requiresRepair && !isRepairRoute) {
        return '/package/repair';
      }

      if (session.hasPackage &&
          !session.isAuthenticated &&
          !isPackageRoute &&
          !isLoginRoute) {
        return '/login';
      }

      if (session.isAuthenticated &&
          isAccountManagementRoute &&
          session.userType != 'admin') {
        return '/app/dashboard/town';
      }

      if (session.hasPackage &&
          session.isAuthenticated &&
          session.isInMaintenance &&
          !path.startsWith('/app/data')) {
        return '/app/data';
      }

      if (session.hasPackage &&
          session.isAuthenticated &&
          (isLoginRoute || (isPackageRoute && !isRepairRoute))) {
        return '/app/dashboard/town';
      }

      return null;
    },
    routes: [
      GoRoute(
        path: '/package/select',
        builder: (context, state) => const PackageSelectPage(),
      ),
      GoRoute(
        path: '/package/create',
        builder: (context, state) => const CreatePackagePage(),
      ),
      GoRoute(
        path: '/package/repair',
        builder: (context, state) => const PackageRepairPage(),
      ),
      GoRoute(
        path: '/login',
        builder: (context, state) =>
            LoginPage(notice: state.uri.queryParameters['notice']),
      ),
      ShellRoute(
        builder: (context, state, child) => AppShell(child: child),
        routes: [
          GoRoute(
            path: '/app/dashboard/town',
            pageBuilder: (context, state) => _workbenchTransitionPage(
              context,
              state,
              const TownDashboardPage(),
            ),
          ),
          GoRoute(
            path: '/app/dashboard/village/:villageId',
            pageBuilder: (context, state) => _workbenchTransitionPage(
              context,
              state,
              VillageDashboardPage(
                villageId: state.pathParameters['villageId'] ?? '',
              ),
            ),
          ),
          GoRoute(
            path: '/app/people',
            pageBuilder: (context, state) =>
                _workbenchTransitionPage(context, state, const PeoplePage()),
            routes: [
              GoRoute(
                path: 'new',
                pageBuilder: (context, state) => _workbenchTransitionPage(
                  context,
                  state,
                  const PersonDetailPage(isNew: true),
                ),
              ),
              GoRoute(
                path: ':personId',
                pageBuilder: (context, state) => _workbenchTransitionPage(
                  context,
                  state,
                  PersonDetailPage(personId: state.pathParameters['personId']),
                ),
                routes: [
                  GoRoute(
                    path: 'edit',
                    pageBuilder: (context, state) => _workbenchTransitionPage(
                      context,
                      state,
                      PersonDetailPage(
                        personId: state.pathParameters['personId'],
                        isEditing: true,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
          GoRoute(
            path: '/app/households',
            pageBuilder: (context, state) => _workbenchTransitionPage(
              context,
              state,
              const HouseholdsPage(),
            ),
            routes: [
              GoRoute(
                path: 'new',
                pageBuilder: (context, state) => _workbenchTransitionPage(
                  context,
                  state,
                  const HouseholdDetailPage(isNew: true),
                ),
              ),
              GoRoute(
                path: ':householdId',
                pageBuilder: (context, state) => _workbenchTransitionPage(
                  context,
                  state,
                  HouseholdDetailPage(
                    householdId: state.pathParameters['householdId'],
                  ),
                ),
              ),
            ],
          ),
          GoRoute(
            path: '/app/annual',
            pageBuilder: (context, state) =>
                _workbenchTransitionPage(context, state, const AnnualPage()),
            routes: [
              GoRoute(
                path: 'rollover',
                pageBuilder: (context, state) => _workbenchTransitionPage(
                  context,
                  state,
                  const AnnualPage(),
                ),
              ),
            ],
          ),
          GoRoute(
            path: '/app/query',
            pageBuilder: (context, state) =>
                _workbenchTransitionPage(context, state, const QueryPage()),
          ),
          GoRoute(
            path: '/app/batch',
            pageBuilder: (context, state) => _workbenchTransitionPage(
              context,
              state,
              BatchPage(
                initialCriteria: state.extra is AdvancedQueryCriteria
                    ? state.extra as AdvancedQueryCriteria
                    : null,
              ),
            ),
          ),
          GoRoute(
            path: '/app/reports',
            pageBuilder: (context, state) =>
                _workbenchTransitionPage(context, state, const ReportsPage()),
            routes: [
              GoRoute(
                path: 'templates',
                pageBuilder: (context, state) => _workbenchTransitionPage(
                  context,
                  state,
                  const ReportTemplatesPage(),
                ),
              ),
            ],
          ),
          GoRoute(
            path: '/app/attachments',
            pageBuilder: (context, state) => _workbenchTransitionPage(
              context,
              state,
              const AttachmentsPage(),
            ),
          ),
          GoRoute(
            path: '/app/data',
            pageBuilder: (context, state) => _workbenchTransitionPage(
              context,
              state,
              const DataManagementPage(),
            ),
            routes: [
              GoRoute(
                path: 'sync',
                pageBuilder: (context, state) => _workbenchTransitionPage(
                  context,
                  state,
                  const SyncStartPage(),
                ),
              ),
              GoRoute(
                path: 'sync/:sessionId/conflicts',
                pageBuilder: (context, state) => _workbenchTransitionPage(
                  context,
                  state,
                  SyncConflictPage(
                    sessionId: state.pathParameters['sessionId'] ?? '',
                  ),
                ),
              ),
              GoRoute(
                path: 'backup',
                pageBuilder: (context, state) => _workbenchTransitionPage(
                  context,
                  state,
                  const DataBackupPage(),
                ),
              ),
              GoRoute(
                path: 'restore',
                pageBuilder: (context, state) => _workbenchTransitionPage(
                  context,
                  state,
                  const DataRestorePage(),
                ),
              ),
              GoRoute(
                path: 'migrate',
                pageBuilder: (context, state) => _workbenchTransitionPage(
                  context,
                  state,
                  const DataOperationPage(
                    title: '数据迁移',
                    description: '只能在软件内迁移数据包，生成新 replica 并保留来源链路。',
                    icon: Icons.drive_file_move_rounded,
                  ),
                ),
              ),
              GoRoute(
                path: 'health',
                pageBuilder: (context, state) => _workbenchTransitionPage(
                  context,
                  state,
                  const DataHealthPage(),
                ),
              ),
            ],
          ),
          GoRoute(
            path: '/app/audit',
            pageBuilder: (context, state) =>
                _workbenchTransitionPage(context, state, const AuditPage()),
          ),
          GoRoute(
            path: '/app/settings',
            pageBuilder: (context, state) =>
                _workbenchTransitionPage(context, state, const SettingsPage()),
            routes: [
              GoRoute(
                path: 'accounts',
                pageBuilder: (context, state) => _workbenchTransitionPage(
                  context,
                  state,
                  const AccountManagementPage(),
                ),
              ),
              GoRoute(
                path: 'tags',
                pageBuilder: (context, state) => _workbenchTransitionPage(
                  context,
                  state,
                  const TagLibraryPage(),
                ),
              ),
            ],
          ),
        ],
      ),
    ],
  );
});

Page<void> _workbenchTransitionPage(
  BuildContext context,
  GoRouterState state,
  Widget child,
) {
  final surfaceColor = Theme.of(context).colorScheme.surface;
  return CustomTransitionPage<void>(
    key: state.pageKey,
    opaque: true,
    transitionDuration: const Duration(milliseconds: 160),
    reverseTransitionDuration: const Duration(milliseconds: 120),
    child: child,
    transitionsBuilder: (context, animation, secondaryAnimation, child) {
      final curvedAnimation = CurvedAnimation(
        parent: animation,
        curve: Curves.easeOutCubic,
        reverseCurve: Curves.easeInCubic,
      );

      return ColoredBox(
        color: surfaceColor,
        child: FadeTransition(
          opacity: Tween<double>(begin: 0.96, end: 1).animate(curvedAnimation),
          child: SlideTransition(
            position: Tween<Offset>(
              begin: const Offset(0.015, 0),
              end: Offset.zero,
            ).animate(curvedAnimation),
            child: child,
          ),
        ),
      );
    },
  );
}

class RouterRefreshNotifier extends ChangeNotifier {
  RouterRefreshNotifier(Ref ref) {
    _subscription = ref.listen<PackageSessionState>(
      packageSessionControllerProvider,
      (previous, next) => notifyListeners(),
    );
  }

  late final ProviderSubscription<PackageSessionState> _subscription;

  @override
  void dispose() {
    _subscription.close();
    super.dispose();
  }
}

class SystemNoticePage extends StatelessWidget {
  const SystemNoticePage({
    super.key,
    required this.title,
    required this.message,
    required this.icon,
    required this.actionLabel,
    required this.onAction,
  });

  final String title;
  final String message;
  final IconData icon;
  final String actionLabel;
  final VoidCallback onAction;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: Card(
            child: Padding(
              padding: const EdgeInsets.all(28),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(icon, size: 44),
                  const SizedBox(height: 16),
                  Text(title, style: Theme.of(context).textTheme.headlineSmall),
                  const SizedBox(height: 8),
                  Text(message, textAlign: TextAlign.center),
                  const SizedBox(height: 20),
                  FilledButton(onPressed: onAction, child: Text(actionLabel)),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
