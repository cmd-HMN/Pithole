import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../features/admin/presentation/admin_dashboard_screen.dart';
import '../../features/admin/presentation/admin_report_detail_screen.dart';
import '../../features/admin/presentation/admin_support_screen.dart';
import '../../features/admin/presentation/admin_users_screen.dart';
import '../../features/analysis/presentation/analysis_result_screen.dart';
import '../../features/auth/presentation/login_screen.dart';
import '../../features/history/presentation/my_reports_screen.dart';
import '../../features/history/presentation/report_detail_screen.dart';
import '../../features/map/presentation/home_map_screen.dart';
import '../../features/onboarding/presentation/onboarding_screen.dart';
import '../../features/profile/presentation/profile_screen.dart';
import '../../features/report/presentation/new_report_screen.dart';
import '../state/app_providers.dart';
import '../widgets/glass_widgets.dart';
import '../widgets/notification_bell.dart';

CustomTransitionPage<void> _glassPage(GoRouterState state, Widget child) {
  return CustomTransitionPage<void>(
    key: state.pageKey,
    transitionDuration: const Duration(milliseconds: 260),
    reverseTransitionDuration: const Duration(milliseconds: 200),
    child: child,
    transitionsBuilder: (context, animation, secondaryAnimation, pageChild) {
      if (MediaQuery.maybeOf(context)?.disableAnimations ?? false) return pageChild;
      final curved = CurvedAnimation(parent: animation, curve: Curves.easeOutCubic);
      return FadeTransition(
        opacity: curved,
        child: SlideTransition(
          position: Tween<Offset>(begin: const Offset(0, 0.03), end: Offset.zero).animate(curved),
          child: pageChild,
        ),
      );
    },
  );
}

class _RouterRefreshNotifier extends ChangeNotifier {
  _RouterRefreshNotifier(this._ref) {
    _ref.listen(currentUserProvider, (_, next) {
      if (next != null && next.isBanned) {
        Future.microtask(() {
          _ref.read(apiClientProvider).logoutLive();
          clearPersistedSession();
          _ref.read(currentUserIdProvider.notifier).state = null;
        });
      }
      notifyListeners();
    });
    _ref.listen(onboardingDoneProvider, (_, __) => notifyListeners());
  }

  final Ref _ref;
}

final routerProvider = Provider<GoRouter>((ref) {
  final refresh = _RouterRefreshNotifier(ref);
  ref.onDispose(refresh.dispose);

  final router = GoRouter(
    initialLocation: ref.read(onboardingDoneProvider) ? '/login' : '/onboarding',
    refreshListenable: refresh,
    redirect: (context, state) {
      final user = ref.read(currentUserProvider);
      final loc = state.matchedLocation;
      if (user == null || user.isBanned) {
        if (loc == '/onboarding' && ref.read(onboardingDoneProvider)) return '/login';
        if (loc == '/onboarding' || loc == '/login') return null;
        return '/login';
      }
      if (loc == '/login' || loc == '/onboarding') {
        return user.isAdmin ? '/admin' : '/citizen/map';
      }
      if (!user.isAdmin && loc.startsWith('/admin')) {
        return '/citizen/map';
      }
      if (!user.isApproved && loc == '/report/new') {
        return '/citizen/map';
      }
      return null;
    },
    routes: [
      GoRoute(path: '/onboarding', builder: (_, __) => const OnboardingScreen()),
      GoRoute(path: '/login', builder: (_, __) => const LoginScreen()),
      ShellRoute(
        builder: (context, state, child) => _CitizenShell(location: state.matchedLocation, child: child),
        routes: [
          GoRoute(path: '/citizen/map', builder: (_, __) => const HomeMapScreen()),
          GoRoute(path: '/citizen/reports', builder: (_, __) => const MyReportsScreen()),
          GoRoute(path: '/citizen/profile', builder: (_, __) => const ProfileScreen()),
        ],
      ),
      ShellRoute(
        builder: (context, state, child) => _AdminShell(location: state.matchedLocation, child: child),
        routes: [
          GoRoute(path: '/admin', builder: (_, __) => const AdminDashboardScreen()),
          GoRoute(path: '/admin/users', builder: (_, __) => const AdminUsersScreen()),
          GoRoute(path: '/admin/support', builder: (_, __) => const AdminSupportScreen()),
          GoRoute(path: '/admin/profile', builder: (_, __) => const ProfileScreen()),
        ],
      ),
      GoRoute(path: '/report/new', pageBuilder: (_, state) => _glassPage(state, const NewReportScreen())),
      GoRoute(path: '/analysis/:id', pageBuilder: (_, state) => _glassPage(state, AnalysisResultScreen(reportId: state.pathParameters['id']!))),
      GoRoute(path: '/report/:id', pageBuilder: (_, state) => _glassPage(state, ReportDetailScreen(reportId: state.pathParameters['id']!))),
      GoRoute(path: '/admin/report/:id', pageBuilder: (_, state) => _glassPage(state, AdminReportDetailScreen(reportId: state.pathParameters['id']!))),
    ],
  );
  ref.onDispose(router.dispose);
  return router;
});

class _CitizenShell extends StatelessWidget {
  const _CitizenShell({required this.location, required this.child});
  final String location;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final idx = location.contains('/reports') ? 1 : (location.contains('/profile') ? 2 : 0);
    return PopupNotificationHost(
      child: GlassAmbientBackground(
        child: Scaffold(
          backgroundColor: Colors.transparent,
          extendBody: true,
          body: child,
          bottomNavigationBar: GlassBottomNavBar(
            currentIndex: idx,
            onTap: (i) => context.go(switch (i) {
              1 => '/citizen/reports',
              2 => '/citizen/profile',
              _ => '/citizen/map',
            }),
            items: const [
              GlassNavItem(icon: Icons.map_outlined, selectedIcon: Icons.map_rounded, label: 'Map'),
              GlassNavItem(icon: Icons.list_alt_outlined, selectedIcon: Icons.list_alt_rounded, label: 'Reports'),
              GlassNavItem(icon: Icons.person_outline_rounded, selectedIcon: Icons.person_rounded, label: 'Profile'),
            ],
          ),
        ),
      ),
    );
  }
}

class _AdminShell extends StatelessWidget {
  const _AdminShell({required this.location, required this.child});
  final String location;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final idx = location.contains('/users')
        ? 1
        : (location.contains('/support') ? 2 : (location.contains('/profile') ? 3 : 0));
    return PopupNotificationHost(
      child: GlassAmbientBackground(
        child: Scaffold(
          backgroundColor: Colors.transparent,
          extendBody: true,
          body: child,
          bottomNavigationBar: GlassBottomNavBar(
            currentIndex: idx,
            onTap: (i) => context.go(switch (i) {
              1 => '/admin/users',
              2 => '/admin/support',
              3 => '/admin/profile',
              _ => '/admin',
            }),
            items: const [
              GlassNavItem(icon: Icons.dashboard_outlined, selectedIcon: Icons.dashboard_rounded, label: 'Queue'),
              GlassNavItem(icon: Icons.people_outline_rounded, selectedIcon: Icons.people_rounded, label: 'Users'),
              GlassNavItem(icon: Icons.support_agent_outlined, selectedIcon: Icons.support_agent_rounded, label: 'Support'),
              GlassNavItem(icon: Icons.person_outline_rounded, selectedIcon: Icons.person_rounded, label: 'Profile'),
            ],
          ),
        ),
      ),
    );
  }
}
