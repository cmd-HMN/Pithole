import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/live_socket.dart';
import '../../../core/state/app_providers.dart';
import '../../../core/widgets/glass_widgets.dart';
import '../../../core/widgets/notification_bell.dart';
import '../../../core/widgets/soft_widgets.dart';
import '../../support/presentation/support_chat_screen.dart';

class AdminSupportScreen extends ConsumerStatefulWidget {
  const AdminSupportScreen({super.key});

  @override
  ConsumerState<AdminSupportScreen> createState() => _AdminSupportScreenState();
}

class _AdminSupportScreenState extends ConsumerState<AdminSupportScreen> {
  String _filter = 'open'; // open | resolved | all

  @override
  void initState() {
    super.initState();
    Future.microtask(() => ref.read(supportTicketsProvider.notifier).syncFromBackend());
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final offline = ref.watch(connectionStatusProvider) == LiveConnectionState.offline;
    final all = ref.watch(supportTicketsProvider);
    final openList = all.where((t) => t.status == 'open').toList();
    final resolvedList = all.where((t) => t.status != 'open').toList();
    final shown = switch (_filter) {
      'resolved' => resolvedList,
      'all' => all,
      _ => openList,
    };

    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(
        title: const Text('Support & Appeals'),
        actions: [
          IconButton(
            tooltip: 'Refresh tickets',
            icon: const Icon(Icons.refresh_rounded),
            onPressed: () => ref.read(supportTicketsProvider.notifier).syncFromBackend(),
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
                ButtonSegment(value: 'open', label: Text('Open (${openList.length})')),
                ButtonSegment(value: 'resolved', label: Text('Resolved (${resolvedList.length})')),
                ButtonSegment(value: 'all', label: Text('All (${all.length})')),
              ],
              selected: {_filter},
              onSelectionChanged: (s) => setState(() => _filter = s.first),
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: shown.isEmpty
                ? StateView(
                    kind: ViewStateKind.empty,
                    title: _filter == 'open' ? 'No open support tickets' : 'No tickets found',
                    subtitle: 'Citizen strike appeals and live support chats will appear here.',
                  )
                : ListView.builder(
                    padding: const EdgeInsets.fromLTRB(12, 8, 12, 100),
                    itemCount: shown.length,
                    itemBuilder: (_, i) {
                      final t = shown[i];
                      final lastMsg = t.messages.isNotEmpty ? t.messages.last : null;
                      final isOpen = t.status == 'open';
                      return GlassListTileSurface(
                        margin: const EdgeInsets.symmetric(vertical: 5),
                        padding: const EdgeInsets.all(14),
                        onTap: () {
                          Navigator.of(context, rootNavigator: true).push(
                            MaterialPageRoute<void>(
                              builder: (_) => SupportChatScreen(ticket: t, isAdminView: true),
                            ),
                          );
                        },
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Text(t.id, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5)),
                                const SizedBox(width: 8),
                                Chip(
                                  label: Text(t.category.replaceAll('_', ' '), style: const TextStyle(fontSize: 11)),
                                  visualDensity: VisualDensity.compact,
                                ),
                                const Spacer(),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                  decoration: BoxDecoration(
                                    color: (isOpen ? cs.error : Colors.green).withValues(alpha: 0.14),
                                    borderRadius: BorderRadius.circular(999),
                                  ),
                                  child: Text(
                                    t.status.toUpperCase(),
                                    style: TextStyle(
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.w800,
                                      color: isOpen ? cs.error : Colors.green,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            Text(
                              '${t.accountName.isNotEmpty ? '${t.accountName} • ' : ''}${t.email}',
                              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
                            ),
                            if (t.accountIsBanned || t.accountStrikeCount > 0)
                              Padding(
                                padding: const EdgeInsets.only(top: 2),
                                child: Text(
                                  'Strikes: ${t.accountStrikeCount}/3${t.accountIsBanned ? ' • BANNED' : ''}',
                                  style: TextStyle(fontSize: 12, color: cs.error, fontWeight: FontWeight.w600),
                                ),
                              ),
                            const SizedBox(height: 6),
                            Text(
                              lastMsg != null ? '${lastMsg.isAdmin ? 'You: ' : ''}${lastMsg.text}' : t.message,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontSize: 13, color: cs.onSurfaceVariant),
                            ),
                            const SizedBox(height: 8),
                            Row(
                              children: [
                                Icon(Icons.chat_bubble_outline_rounded, size: 14, color: cs.primary),
                                const SizedBox(width: 5),
                                Text(
                                  '${t.messages.length} message${t.messages.length == 1 ? '' : 's'} • Tap to open live chat',
                                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: cs.primary),
                                ),
                              ],
                            ),
                          ],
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
