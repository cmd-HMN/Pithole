import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../models/app_models.dart';
import '../state/app_providers.dart';

IconData notificationIcon(String type) {
  return switch (type) {
    'approved' => Icons.verified_rounded,
    'rejected' => Icons.cancel_outlined,
    'resolved' => Icons.check_circle_rounded,
    'assigned' => Icons.engineering_rounded,
    'strike' => Icons.gavel_rounded,
    'new_signup' => Icons.badge_outlined,
    'new_report' => Icons.warning_amber_rounded,
    _ => Icons.notifications_active_outlined,
  };
}

Color notificationColor(String type, ColorScheme cs) {
  return switch (type) {
    'approved' || 'resolved' => Colors.green.shade700,
    'rejected' || 'strike' => cs.error,
    'assigned' || 'new_report' => Colors.amber.shade800,
    _ => cs.primary,
  };
}

class NotificationBellButton extends ConsumerWidget {
  const NotificationBellButton({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(currentUserProvider);
    if (user == null) return const SizedBox.shrink();
    final items = ref.watch(appNotificationsProvider).where((n) => n.userId == user.uid).toList();
    final unread = items.where((n) => !n.isRead).length;

    return IconButton(
      tooltip: 'Notifications',
      onPressed: () => _showNotificationsSheet(context, ref, user.uid),
      icon: Badge(
        isLabelVisible: unread > 0,
        label: Text('$unread'),
        child: const Icon(Icons.notifications_outlined),
      ),
    );
  }

  void _showNotificationsSheet(BuildContext context, WidgetRef ref, String uid) {
    showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (_) => Consumer(
        builder: (ctx, sheetRef, __) {
          final cs = Theme.of(ctx).colorScheme;
          final items = sheetRef.watch(appNotificationsProvider).where((n) => n.userId == uid).toList();
          return SafeArea(
            child: ConstrainedBox(
              constraints: BoxConstraints(maxHeight: MediaQuery.of(ctx).size.height * 0.65),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 4, 12, 8),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text('Notifications', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (items.any((n) => !n.isRead))
                              TextButton(
                                onPressed: () => sheetRef.read(appNotificationsProvider.notifier).markAllRead(uid),
                                child: const Text('Mark all read'),
                              ),
                            if (items.isNotEmpty)
                              TextButton(
                                onPressed: () => sheetRef.read(appNotificationsProvider.notifier).clearAll(uid),
                                child: const Text('Clear all'),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const Divider(height: 1),
                  if (items.isEmpty)
                    const Padding(
                      padding: EdgeInsets.all(32),
                      child: Text('No notifications yet.'),
                    )
                  else
                    Flexible(
                      child: ListView.separated(
                        shrinkWrap: true,
                        itemCount: items.length,
                        separatorBuilder: (_, __) => const Divider(height: 1),
                        itemBuilder: (_, i) {
                          final n = items[i];
                          final color = notificationColor(n.type, cs);
                          return ListTile(
                            leading: CircleAvatar(
                              backgroundColor: color.withValues(alpha: 0.14),
                              child: Icon(notificationIcon(n.type), color: color, size: 20),
                            ),
                            title: Text(
                              n.title,
                              style: TextStyle(fontWeight: n.isRead ? FontWeight.w600 : FontWeight.w800),
                            ),
                            subtitle: Text(n.body),
                            trailing: n.isRead
                                ? null
                                : Container(
                                    width: 8,
                                    height: 8,
                                    decoration: BoxDecoration(color: cs.primary, shape: BoxShape.circle),
                                  ),
                            onTap: () {
                              sheetRef.read(appNotificationsProvider.notifier).markRead(n.id);
                              if (n.actionRoute != null) {
                                Navigator.pop(ctx);
                                context.push(n.actionRoute!);
                              }
                            },
                          );
                        },
                      ),
                    ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

class PopupNotificationHost extends ConsumerStatefulWidget {
  const PopupNotificationHost({super.key, required this.child});
  final Widget child;

  @override
  ConsumerState<PopupNotificationHost> createState() => _PopupNotificationHostState();
}

class _PopupNotificationHostState extends ConsumerState<PopupNotificationHost> {
  String? _showingId;

  @override
  Widget build(BuildContext context) {
    // React via ref.listen instead of mutating _showingId inside build().
    ref.listen<List<AppNotification>>(appNotificationsProvider, (_, next) {
      final user = ref.read(currentUserProvider);
      if (user == null || _showingId != null) return;
      final pending = next.where((n) => n.userId == user.uid && n.requiresPopup).toList();
      if (pending.isNotEmpty) {
        final item = pending.first;
        _showingId = item.id;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _showPopup(item);
        });
      }
    });
    return widget.child;
  }

  Future<void> _showPopup(AppNotification n) async {
    final cs = Theme.of(context).colorScheme;
    final color = notificationColor(n.type, cs);
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        icon: CircleAvatar(
          radius: 28,
          backgroundColor: color.withValues(alpha: 0.14),
          child: Icon(notificationIcon(n.type), color: color, size: 30),
        ),
        title: Text(n.title, textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.w800)),
        content: Text(n.body, textAlign: TextAlign.center),
        actionsAlignment: MainAxisAlignment.center,
        actions: [
          if (n.actionRoute != null && n.actionLabel != null)
            FilledButton(
              onPressed: () {
                Navigator.pop(ctx);
                context.push(n.actionRoute!);
              },
              child: Text(n.actionLabel!),
            ),
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Dismiss'),
          ),
        ],
      ),
    );
    if (mounted) {
      ref.read(appNotificationsProvider.notifier).dismissPopup(n.id);
      _showingId = null;
    }
  }
}
