import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/state/app_providers.dart';
import '../../../core/widgets/soft_widgets.dart';

class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(currentUserProvider);
    final mode = ref.watch(themeModeProvider);
    final alerts = ref.watch(notificationsProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Notifications & Profile')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          SoftCard(
            child: Row(
              children: [
                CircleAvatar(
                  radius: 26,
                  backgroundColor: Theme.of(context).colorScheme.primary,
                  child: Icon(user?.isAdmin == true ? Icons.admin_panel_settings : Icons.person, color: Colors.white),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(user?.name ?? 'Guest', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                      Text(user?.email ?? ''),
                      Text('Role: ${(user?.role ?? 'citizen').toUpperCase()}', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          SoftCard(
            child: SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Dark Theme (Soft UI)', style: TextStyle(fontWeight: FontWeight.w600)),
              subtitle: const Text('WCAG AA verified Light & Dark palettes'),
              value: mode == ThemeMode.dark,
              onChanged: (v) => ref.read(themeModeProvider.notifier).state = v ? ThemeMode.dark : ThemeMode.light,
            ),
          ),
          const SizedBox(height: 14),
          const Text('Recent Status Alerts (FCM)', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
          const SizedBox(height: 8),
          if (alerts.isEmpty)
            const StateView(kind: ViewStateKind.empty, title: 'No alerts yet')
          else
            ...alerts.map(
              (msg) => Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: SoftCard(
                  padding: const EdgeInsets.all(12),
                  child: Row(
                    children: [
                      Icon(Icons.notifications_active_outlined, color: Theme.of(context).colorScheme.primary, size: 20),
                      const SizedBox(width: 10),
                      Expanded(child: Text(msg)),
                    ],
                  ),
                ),
              ),
            ),
          const SizedBox(height: 16),
          SoftButton(
            label: 'Sign Out',
            secondary: true,
            icon: Icons.logout_rounded,
            onPressed: () {
              ref.read(currentUserProvider.notifier).state = null;
              context.go('/login');
            },
          ),
        ],
      ),
    );
  }
}
