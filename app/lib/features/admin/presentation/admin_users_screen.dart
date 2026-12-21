import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/models/app_models.dart';
import '../../../core/network/api_client.dart';
import '../../../core/network/live_socket.dart';
import '../../../core/state/app_providers.dart';
import '../../../core/widgets/fullscreen_image_viewer.dart';
import '../../../core/widgets/glass_widgets.dart';
import '../../../core/widgets/notification_bell.dart';
import '../../../core/widgets/soft_widgets.dart';

class AdminUsersScreen extends ConsumerStatefulWidget {
  const AdminUsersScreen({super.key});

  @override
  ConsumerState<AdminUsersScreen> createState() => _AdminUsersScreenState();
}

class _AdminUsersScreenState extends ConsumerState<AdminUsersScreen> {
  String _tab = 'Pending'; // Pending | Approved | Rejected | Banned

  @override
  void initState() {
    super.initState();
    Future.microtask(() => ref.read(supportTicketsProvider.notifier).syncFromBackend());
  }

  void _openAppealsSheet() {
    ref.read(supportTicketsProvider.notifier).syncFromBackend();
    showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.72,
        minChildSize: 0.45,
        maxChildSize: 0.92,
        builder: (_, scrollCtrl) => Consumer(
          builder: (context, ref, _) {
            final tickets = ref.watch(supportTicketsProvider);
            final cs = Theme.of(context).colorScheme;
            return Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 12, 10),
                  child: Row(
                    children: [
                      Icon(Icons.support_agent_rounded, color: cs.primary),
                      const SizedBox(width: 8),
                      const Expanded(
                        child: Text('Support & Strike Appeals', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                      ),
                      IconButton(
                        tooltip: 'Refresh appeals',
                        icon: const Icon(Icons.refresh_rounded),
                        onPressed: () => ref.read(supportTicketsProvider.notifier).syncFromBackend(),
                      ),
                    ],
                  ),
                ),
                const Divider(height: 1),
                Expanded(
                  child: tickets.isEmpty
                      ? const StateView(
                          kind: ViewStateKind.empty,
                          title: 'No support appeals',
                          subtitle: 'Account strike appeals and Help Center tickets will appear here.',
                        )
                      : ListView.separated(
                          controller: scrollCtrl,
                          padding: const EdgeInsets.all(16),
                          itemCount: tickets.length,
                          separatorBuilder: (_, __) => const SizedBox(height: 10),
                          itemBuilder: (_, i) {
                            final t = tickets[i];
                            final isOpen = t.status == 'open';
                            return GlassListTileSurface(
                              padding: const EdgeInsets.all(14),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Text(t.id, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13)),
                                      const SizedBox(width: 8),
                                      Chip(
                                        label: Text(t.category.replaceAll('_', ' '), style: const TextStyle(fontSize: 11)),
                                        visualDensity: VisualDensity.compact,
                                      ),
                                      const Spacer(),
                                      Text(
                                        t.status.toUpperCase(),
                                        style: TextStyle(
                                          fontSize: 11,
                                          fontWeight: FontWeight.w800,
                                          color: isOpen ? cs.error : Colors.green,
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    '${t.email}${t.accountName.isNotEmpty ? ' (${t.accountName})' : ''}',
                                    style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
                                  ),
                                  if (t.accountStrikeCount > 0 || t.accountIsBanned)
                                    Text(
                                      'Strikes: ${t.accountStrikeCount}/3${t.accountIsBanned ? ' • BANNED' : ''}',
                                      style: TextStyle(fontSize: 12, color: cs.error, fontWeight: FontWeight.w600),
                                    ),
                                  const SizedBox(height: 6),
                                  Text(t.message, style: const TextStyle(fontSize: 13)),
                                  if (isOpen) ...[
                                    const SizedBox(height: 10),
                                    Wrap(
                                      spacing: 8,
                                      runSpacing: 6,
                                      children: [
                                        if (t.accountIsBanned && t.accountUid != null)
                                          FilledButton.icon(
                                            onPressed: () async {
                                              await ref.read(supportTicketsProvider.notifier).resolveTicket(
                                                    t.id,
                                                    status: 'resolved',
                                                    adminReply: 'Appeal approved — account unbanned.',
                                                    unbanAccount: true,
                                                  );
                                              await ref.read(accountsProvider.notifier).syncFromBackend();
                                              if (!context.mounted) return;
                                              ScaffoldMessenger.of(context).showSnackBar(
                                                SnackBar(behavior: SnackBarBehavior.floating, content: Text('${t.email} unbanned & appeal resolved.')),
                                              );
                                            },
                                            icon: const Icon(Icons.lock_open_rounded, size: 16),
                                            label: const Text('Unban & Resolve'),
                                          ),
                                        OutlinedButton.icon(
                                          onPressed: () async {
                                            await ref.read(supportTicketsProvider.notifier).resolveTicket(
                                                  t.id,
                                                  status: 'resolved',
                                                  adminReply: 'Reviewed by municipal support.',
                                                );
                                            if (!context.mounted) return;
                                            ScaffoldMessenger.of(context).showSnackBar(
                                              SnackBar(behavior: SnackBarBehavior.floating, content: Text('Ticket ${t.id} resolved.')),
                                            );
                                          },
                                          icon: const Icon(Icons.check_rounded, size: 16),
                                          label: const Text('Mark Resolved'),
                                        ),
                                      ],
                                    ),
                                  ],
                                ],
                              ),
                            );
                          },
                        ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  String _formatDob(DateTime? d) {
    if (d == null) return 'Not provided';
    return '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
  }

  Future<void> _viewCnic(UserProfile u) async {
    final bytes = u.cnicImageBytes ?? await ref.read(accountsProvider.notifier).fetchCnicBytes(u.uid);
    if (!mounted) return;
    if (bytes == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(behavior: SnackBarBehavior.floating, content: Text('No CNIC image available for this account.')),
      );
      return;
    }
    showFullscreenImage(context, title: '${u.name} • CNIC', imageBytes: bytes);
  }

  Future<void> _runAccountAction(Future<void> Function() action, String okMsg) async {
    try {
      await action();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(behavior: SnackBarBehavior.floating, content: Text(okMsg)),
      );
    } on ApiException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(behavior: SnackBarBehavior.floating, content: Text(e.message)),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final offline = ref.watch(connectionStatusProvider) == LiveConnectionState.offline;
    final citizens = ref.watch(accountsProvider).where((u) => !u.isAdmin).toList();
    final pending = citizens.where((u) => u.verificationStatus == 'pending' && !u.isBanned).toList();
    final approved = citizens.where((u) => u.verificationStatus == 'approved' && !u.isBanned).toList();
    final rejected = citizens.where((u) => u.verificationStatus == 'rejected' && !u.isBanned).toList();
    final banned = citizens.where((u) => u.isBanned).toList();
    final openAppeals = ref.watch(supportTicketsProvider).where((t) => t.status == 'open').length;

    final list = switch (_tab) {
      'Approved' => approved,
      'Rejected' => rejected,
      'Banned' => banned,
      _ => pending,
    };

    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(
        title: const Text('Citizen Accounts'),
        actions: [
          IconButton(
            tooltip: 'Support & Strike Appeals',
            onPressed: _openAppealsSheet,
            icon: Badge(
              isLabelVisible: openAppeals > 0,
              label: Text('$openAppeals'),
              child: const Icon(Icons.support_agent_rounded),
            ),
          ),
          IconButton(
            tooltip: 'Sync now',
            icon: const Icon(Icons.refresh_rounded),
            onPressed: () {
              ref.read(accountsProvider.notifier).syncFromBackend();
              ref.read(supportTicketsProvider.notifier).syncFromBackend();
            },
          ),
          const NotificationBellButton(),
        ],
      ),
      body: Column(
        children: [
          if (offline) const OfflineBanner(),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
            child: SegmentedButton<String>(
              segments: [
                ButtonSegment(value: 'Pending', label: Text('Pend (${pending.length})')),
                ButtonSegment(value: 'Approved', label: Text('OK (${approved.length})')),
                ButtonSegment(value: 'Rejected', label: Text('Rej (${rejected.length})')),
                ButtonSegment(value: 'Banned', label: Text('Ban (${banned.length})')),
              ],
              selected: {_tab},
              onSelectionChanged: (s) => setState(() => _tab = s.first),
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: list.isEmpty
                ? StateView(
                    kind: ViewStateKind.empty,
                    title: 'No $_tab accounts',
                    subtitle: _tab == 'Pending'
                        ? 'New citizen CNIC registrations awaiting approval will appear here.'
                        : 'Accounts in this category will appear here.',
                  )
                : ListView.builder(
                    padding: const EdgeInsets.only(top: 6, bottom: 96),
                    itemCount: list.length,
                    itemBuilder: (_, i) {
                      final u = list[i];
                      return GlassListTileSurface(
                        child: _UserRow(
                        user: u,
                        dobText: _formatDob(u.dateOfBirth),
                        accent: cs.primary,
                        onViewCnic: (!u.hasCnic && u.cnicImageBytes == null) ? null : () => _viewCnic(u),
                        onApprove: u.verificationStatus != 'approved' && !u.isBanned
                            ? () => _runAccountAction(() async {
                                  await ref.read(accountsProvider.notifier).setVerification(u.uid, 'approved');
                                  ref.read(appNotificationsProvider.notifier).push(
                                        userId: u.uid,
                                        title: 'Account Approved!',
                                        body: 'Your CNIC verification has been approved. You can now submit road damage reports.',
                                        type: 'approved',
                                        requiresPopup: true,
                                        actionRoute: '/report/new',
                                        actionLabel: 'Report Damage',
                                      );
                                }, '${u.name} approved.')
                            : null,
                        onReject: u.verificationStatus == 'pending'
                            ? () => _runAccountAction(() async {
                                  await ref.read(accountsProvider.notifier).setVerification(u.uid, 'rejected');
                                  ref.read(appNotificationsProvider.notifier).push(
                                        userId: u.uid,
                                        title: 'Verification Declined',
                                        body: 'Your CNIC verification could not be approved. Please contact municipal support.',
                                        type: 'rejected',
                                        requiresPopup: true,
                                      );
                                }, '${u.name} rejected.')
                            : null,
                        onToggleBan: () {
                          final nextBan = !u.isBanned;
                          _runAccountAction(
                            () async {
                              await ref.read(accountsProvider.notifier).setBanned(u.uid, nextBan);
                              if (nextBan) {
                                await ref.read(reportsProvider.notifier).syncFromBackend();
                              }
                            },
                            nextBan ? '${u.name} banned and all their reports removed.' : '${u.name} unbanned.',
                          );
                        },
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

class _UserRow extends StatelessWidget {
  const _UserRow({
    required this.user,
    required this.dobText,
    required this.accent,
    this.onViewCnic,
    this.onApprove,
    this.onReject,
    required this.onToggleBan,
  });

  final UserProfile user;
  final String dobText;
  final Color accent;
  final VoidCallback? onViewCnic;
  final VoidCallback? onApprove;
  final VoidCallback? onReject;
  final VoidCallback onToggleBan;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              CircleAvatar(
                radius: 22,
                backgroundColor: user.isBanned ? cs.error : accent,
                backgroundImage: user.avatarBytes != null ? MemoryImage(user.avatarBytes!) : null,
                child: user.avatarBytes == null
                    ? const Icon(Icons.person, color: Colors.white, size: 22)
                    : null,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(user.name, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                    Text(user.email, style: const TextStyle(fontSize: 13)),
                    const SizedBox(height: 2),
                    Text(
                      'DOB: $dobText  •  Strikes: ${user.strikeCount}/3',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: user.strikeCount >= 3 ? cs.error : null,
                      ),
                    ),
                  ],
                ),
              ),
              if (user.cnicImageBytes != null)
                GestureDetector(
                  onTap: onViewCnic,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: Image.memory(user.cnicImageBytes!, width: 64, height: 42, fit: BoxFit.cover, cacheWidth: 160),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (onViewCnic != null)
                OutlinedButton.icon(
                  onPressed: onViewCnic,
                  icon: const Icon(Icons.badge_outlined, size: 16),
                  label: const Text('View CNIC'),
                ),
              if (onApprove != null)
                FilledButton.icon(
                  onPressed: onApprove,
                  icon: const Icon(Icons.check, size: 16),
                  label: const Text('Approve'),
                ),
              if (onReject != null)
                OutlinedButton.icon(
                  onPressed: onReject,
                  icon: const Icon(Icons.close, size: 16),
                  label: const Text('Reject'),
                ),
              OutlinedButton.icon(
                onPressed: onToggleBan,
                style: OutlinedButton.styleFrom(
                  foregroundColor: user.isBanned ? Colors.green.shade700 : cs.error,
                ),
                icon: Icon(user.isBanned ? Icons.lock_open_rounded : Icons.block_rounded, size: 16),
                label: Text(user.isBanned ? 'Unban' : 'Ban Account'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
