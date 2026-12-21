import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/models/app_models.dart';
import '../../../core/network/api_client.dart';
import '../../../core/state/app_providers.dart';

class SupportChatScreen extends ConsumerStatefulWidget {
  const SupportChatScreen({
    super.key,
    required this.ticket,
    required this.isAdminView,
    this.citizenEmail,
  });

  final SupportTicket ticket;
  final bool isAdminView;
  final String? citizenEmail;

  @override
  ConsumerState<SupportChatScreen> createState() => _SupportChatScreenState();
}

class _SupportChatScreenState extends ConsumerState<SupportChatScreen> {
  final _msgCtrl = TextEditingController();
  final _scrollCtrl = ScrollController();
  bool _sending = false;
  late SupportTicket _localTicket;

  @override
  void initState() {
    super.initState();
    _localTicket = widget.ticket;
    if (widget.isAdminView) {
      Future.microtask(() => ref.read(supportTicketsProvider.notifier).syncFromBackend());
    }
  }

  @override
  void dispose() {
    _msgCtrl.dispose();
    _scrollCtrl.dispose();
    super.dispose();
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollCtrl.hasClients) {
        _scrollCtrl.animateTo(
          _scrollCtrl.position.maxScrollExtent,
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOut,
        );
      }
    });
  }

  Future<void> _send() async {
    final text = _msgCtrl.text.trim();
    if (text.isEmpty || _sending) return;
    setState(() => _sending = true);
    try {
      final updated = await ref.read(supportTicketsProvider.notifier).sendMessage(
            _localTicket.id,
            text,
            email: widget.isAdminView ? null : (widget.citizenEmail ?? _localTicket.email),
          );
      if (!mounted) return;
      _msgCtrl.clear();
      setState(() {
        _localTicket = updated;
        _sending = false;
      });
      _scrollToBottom();
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _sending = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(behavior: SnackBarBehavior.floating, content: Text(e.message)),
      );
    }
  }

  String _fmtTime(DateTime dt) {
    final local = dt.toLocal();
    return '${local.hour.toString().padLeft(2, '0')}:${local.minute.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final liveTickets = ref.watch(supportTicketsProvider);
    final liveMatch = liveTickets.where((t) => t.id == _localTicket.id);
    final ticket = liveMatch.isNotEmpty ? liveMatch.first : _localTicket;
    final isOpen = ticket.status == 'open';

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('${ticket.id} • Live Support', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
            Text(
              '${ticket.email} (${ticket.status.toUpperCase()})',
              style: TextStyle(fontSize: 11.5, color: cs.onSurfaceVariant),
            ),
          ],
        ),
        actions: [
          if (widget.isAdminView && isOpen)
            PopupMenuButton<String>(
              onSelected: (action) async {
                if (action == 'unban') {
                  await ref.read(supportTicketsProvider.notifier).resolveTicket(
                        ticket.id,
                        status: 'resolved',
                        adminReply: 'Appeal approved — account unbanned.',
                        unbanAccount: true,
                      );
                  await ref.read(accountsProvider.notifier).syncFromBackend();
                  if (!context.mounted) return;
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(behavior: SnackBarBehavior.floating, content: Text('${ticket.email} unbanned & ticket resolved.')),
                  );
                } else if (action == 'resolve') {
                  await ref.read(supportTicketsProvider.notifier).resolveTicket(
                        ticket.id,
                        status: 'resolved',
                        adminReply: 'Resolved by Municipal Support.',
                      );
                  if (!context.mounted) return;
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(behavior: SnackBarBehavior.floating, content: Text('Ticket ${ticket.id} marked resolved.')),
                  );
                }
              },
              itemBuilder: (_) => [
                if (ticket.accountIsBanned && ticket.accountUid != null)
                  const PopupMenuItem(value: 'unban', child: Text('Unban User & Resolve')),
                const PopupMenuItem(value: 'resolve', child: Text('Mark Resolved')),
              ],
            ),
        ],
      ),
      body: Column(
        children: [
          if (widget.isAdminView && (ticket.accountIsBanned || ticket.accountStrikeCount > 0))
            Container(
              width: double.infinity,
              color: cs.errorContainer,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Row(
                children: [
                  Icon(Icons.gavel_rounded, size: 16, color: cs.onErrorContainer),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Strikes: ${ticket.accountStrikeCount}/3${ticket.accountIsBanned ? ' • ACCOUNT BANNED' : ''}',
                      style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: cs.onErrorContainer),
                    ),
                  ),
                  if (ticket.accountIsBanned && ticket.accountUid != null)
                    TextButton(
                      onPressed: () async {
                        await ref.read(supportTicketsProvider.notifier).resolveTicket(
                              ticket.id,
                              status: 'resolved',
                              adminReply: 'Appeal approved — account unbanned.',
                              unbanAccount: true,
                            );
                        await ref.read(accountsProvider.notifier).syncFromBackend();
                        if (!context.mounted) return;
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(behavior: SnackBarBehavior.floating, content: Text('${ticket.email} unbanned.')),
                        );
                      },
                      child: const Text('Unban'),
                    ),
                ],
              ),
            ),
          Expanded(
            child: ListView.builder(
              controller: _scrollCtrl,
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
              itemCount: ticket.messages.length,
              itemBuilder: (_, i) {
                final m = ticket.messages[i];
                final isMine = widget.isAdminView ? m.isAdmin : !m.isAdmin;
                return Align(
                  alignment: isMine ? Alignment.centerRight : Alignment.centerLeft,
                  child: Container(
                    constraints: const BoxConstraints(maxWidth: 300),
                    margin: const EdgeInsets.symmetric(vertical: 5),
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    decoration: BoxDecoration(
                      color: isMine ? cs.primary : cs.surfaceContainerHighest,
                      borderRadius: BorderRadius.only(
                        topLeft: const Radius.circular(16),
                        topRight: const Radius.circular(16),
                        bottomLeft: Radius.circular(isMine ? 16 : 4),
                        bottomRight: Radius.circular(isMine ? 4 : 16),
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${m.isAdmin ? 'Municipal Support' : m.senderName}  •  ${_fmtTime(m.sentAt)}',
                          style: TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w700,
                            color: isMine ? cs.onPrimary.withValues(alpha: 0.8) : cs.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          m.text,
                          style: TextStyle(
                            fontSize: 14,
                            color: isMine ? cs.onPrimary : cs.onSurface,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
          SafeArea(
            top: false,
            child: Container(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
              decoration: BoxDecoration(
                color: cs.surface,
                border: Border(top: BorderSide(color: cs.outlineVariant.withValues(alpha: 0.5))),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _msgCtrl,
                      minLines: 1,
                      maxLines: 3,
                      textInputAction: TextInputAction.send,
                      onSubmitted: (_) => _send(),
                      decoration: InputDecoration(
                        hintText: widget.isAdminView ? 'Reply to citizen...' : 'Write a message to support...',
                        isDense: true,
                        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(24)),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.filled(
                    onPressed: _sending ? null : _send,
                    icon: _sending
                        ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                        : const Icon(Icons.send_rounded, size: 20),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
