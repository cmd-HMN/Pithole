import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../features/admin/presentation/admin_dashboard_screen.dart';
import '../../features/admin/presentation/admin_report_detail_screen.dart';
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
import '../widgets/notification_bell.dart';

final routerProvider = Provider<GoRouter>((ref) {
  final authTuple = ref.watch(
    currentUserProvider.select((u) => (uid: u?.uid, isAdmin: u?.isAdmin ?? false, isBanned: u?.isBanned ?? false)),
  );
  final onboarded = ref.watch(onboardingDoneProvider);

  return GoRouter(
    initialLocation: onboarded ? '/login' : '/onboarding',
    redirect: (context, state) {
      final loc = state.matchedLocation;
      if (authTuple.uid == null || authTuple.isBanned) {
        if (loc == '/onboarding' || loc == '/login') return null;
        return '/login';
      }
      if (loc == '/login' || loc == '/onboarding') {
        return authTuple.isAdmin ? '/admin' : '/citizen/map';
      }
      if (!authTuple.isAdmin && loc.startsWith('/admin')) {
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
          GoRoute(path: '/admin/profile', builder: (_, __) => const ProfileScreen()),
        ],
      ),
      GoRoute(path: '/report/new', builder: (_, __) => const NewReportScreen()),
      GoRoute(path: '/analysis/:id', builder: (_, state) => AnalysisResultScreen(reportId: state.pathParameters['id']!)),
      GoRoute(path: '/report/:id', builder: (_, state) => ReportDetailScreen(reportId: state.pathParameters['id']!)),
      GoRoute(path: '/admin/report/:id', builder: (_, state) => AdminReportDetailScreen(reportId: state.pathParameters['id']!)),
    ],
  );
});

class _CitizenShell extends StatelessWidget {
  const _CitizenShell({required this.location, required this.child});
  final String location;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final idx = location.contains('/reports') ? 1 : (location.contains('/profile') ? 2 : 0);
    return PopupNotificationHost(
      child: Scaffold(
        body: child,
        bottomNavigationBar: NavigationBar(
          selectedIndex: idx,
          onDestinationSelected: (i) => context.go(switch (i) {
            1 => '/citizen/reports',
            2 => '/citizen/profile',
            _ => '/citizen/map',
          }),
          destinations: const [
            NavigationDestination(icon: Icon(Icons.map_outlined), selectedIcon: Icon(Icons.map), label: 'Map'),
            NavigationDestination(icon: Icon(Icons.list_alt_outlined), selectedIcon: Icon(Icons.list_alt), label: 'My Reports'),
            NavigationDestination(icon: Icon(Icons.person_outline), selectedIcon: Icon(Icons.person), label: 'Profile'),
          ],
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
    final idx = location.contains('/users') ? 1 : (location.contains('/profile') ? 2 : 0);
    return PopupNotificationHost(
      child: Scaffold(
        body: child,
        bottomNavigationBar: NavigationBar(
          selectedIndex: idx,
          onDestinationSelected: (i) => context.go(switch (i) {
            1 => '/admin/users',
            2 => '/admin/profile',
            _ => '/admin',
          }),
          destinations: const [
            NavigationDestination(icon: Icon(Icons.dashboard_outlined), selectedIcon: Icon(Icons.dashboard), label: 'Queue'),
            NavigationDestination(icon: Icon(Icons.people_outline), selectedIcon: Icon(Icons.people), label: 'Users'),
            NavigationDestination(icon: Icon(Icons.person_outline), selectedIcon: Icon(Icons.person), label: 'Profile'),
          ],
        ),
      ),
    );
  }
}
