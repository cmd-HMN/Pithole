import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/models/app_models.dart';
import '../../../core/network/api_client.dart';
import '../../../core/state/app_providers.dart';
import '../../../core/utils/safe_launcher.dart';
import '../../../core/widgets/soft_widgets.dart';
import '../../support/presentation/support_chat_screen.dart';

const String kSupportEmail = 'support@pithole.municipal.pk';

Future<void> showHelpCenterSheet(
  BuildContext context,
  WidgetRef ref, {
  String initialEmail = '',
}) {
  return showModalBottomSheet<void>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (ctx) => Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
      child: _HelpCenterSheet(initialEmail: initialEmail),
    ),
  );
}

class _HelpCenterSheet extends ConsumerStatefulWidget {
  const _HelpCenterSheet({required this.initialEmail});

  final String initialEmail;

  @override
  ConsumerState<_HelpCenterSheet> createState() => _HelpCenterSheetState();
}

class _HelpCenterSheetState extends ConsumerState<_HelpCenterSheet> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _emailCtrl;
  final _msgCtrl = TextEditingController();
  String _mode = 'new'; // 'new' | 'chats'
  String _category = 'strike_appeal';
  bool _submitting = false;
  bool _loadingChats = false;
  SupportTicket? _submittedTicket;
  List<SupportTicket> _myTickets = const [];
  String? _error;

  @override
  void initState() {
    super.initState();
    _emailCtrl = TextEditingController(text: widget.initialEmail);
    if (widget.initialEmail.contains('@')) {
      Future.microtask(_loadMyTickets);
    }
  }

  @override
  void dispose() {
    _emailCtrl.dispose();
    _msgCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadMyTickets() async {
    final email = _emailCtrl.text.trim();
    if (!email.contains('@')) {
      setState(() => _error = 'Enter your account email to load your live chats.');
      return;
    }
    setState(() {
      _loadingChats = true;
      _error = null;
    });
    try {
      final raw = await ref.read(apiClientProvider).fetchSupportTicketsByEmail(email);
      if (!mounted) return;
      setState(() {
        _myTickets = raw.map(SupportTicket.fromMap).toList();
        _loadingChats = false;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _loadingChats = false;
        _error = e.message;
      });
    }
  }

  Future<void> _submitTicket() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      final res = await ref.read(apiClientProvider).submitSupportTicket(
            email: _emailCtrl.text.trim(),
            category: _category,
            message: _msgCtrl.text.trim(),
          );
      if (!mounted) return;
      final created = SupportTicket.fromMap(res);
      setState(() {
        _submitting = false;
        _submittedTicket = created;
        _myTickets = [created, ..._myTickets];
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _error = e.message;
      });
    }
  }

  void _openChat(SupportTicket ticket) {
    Navigator.of(context).pop();
    Navigator.of(context, rootNavigator: true).push(
      MaterialPageRoute<void>(
        builder: (_) => SupportChatScreen(
          ticket: ticket,
          isAdminView: false,
          citizenEmail: _emailCtrl.text.trim(),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(Icons.support_agent_rounded, color: cs.primary, size: 26),
                const SizedBox(width: 10),
                const Expanded(
                  child: Text(
                    'Help Center & Live Support',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            SegmentedButton<String>(
              segments: const [
                ButtonSegment(value: 'new', icon: Icon(Icons.edit_note_rounded, size: 18), label: Text('New Appeal')),
                ButtonSegment(value: 'chats', icon: Icon(Icons.chat_rounded, size: 18), label: Text('Live Chat')),
              ],
              selected: {_mode},
              onSelectionChanged: (s) {
                setState(() {
                  _mode = s.first;
                  _error = null;
                });
                if (_mode == 'chats' && _emailCtrl.text.trim().contains('@')) {
                  _loadMyTickets();
                }
              },
            ),
            const SizedBox(height: 12),
            if (_mode == 'chats') ...[
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _emailCtrl,
                      keyboardType: TextInputType.emailAddress,
                      decoration: InputDecoration(
                        labelText: 'Account Email',
                        isDense: true,
                        prefixIcon: const Icon(Icons.email_outlined),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  FilledButton(
                    onPressed: _loadingChats ? null : _loadMyTickets,
                    child: const Text('Load'),
                  ),
                ],
              ),
              if (_error != null) ...[
                const SizedBox(height: 8),
                Text(_error!, style: TextStyle(color: cs.error, fontSize: 13)),
              ],
              const SizedBox(height: 12),
              if (_loadingChats)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 24),
                  child: Center(child: CircularProgressIndicator()),
                )
              else if (_myTickets.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 20),
                  child: Text(
                    'No support chats found for this email yet. Switch to "New Appeal" to start a conversation with Municipal Support.',
                    style: TextStyle(fontSize: 13, color: cs.onSurfaceVariant),
                  ),
                )
              else
                ..._myTickets.map(
                  (t) => Card(
                    margin: const EdgeInsets.only(bottom: 8),
                    child: ListTile(
                      leading: Icon(Icons.chat_bubble_rounded, color: cs.primary),
                      title: Text('${t.id} • ${t.category.replaceAll('_', ' ')}', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5)),
                      subtitle: Text(
                        t.messages.isNotEmpty ? t.messages.last.text : t.message,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: () => _openChat(t),
                    ),
                  ),
                ),
            ] else ...[
              ExpansionTile(
                tilePadding: EdgeInsets.zero,
                title: const Text('Strike Policy & Civic Points FAQ', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
                children: const [
                  Padding(
                    padding: EdgeInsets.only(bottom: 10),
                    child: Text(
                      '• 3-Strike Policy: Submitting fake or unrelated photos adds 1 strike (-20 pts). At 3 strikes the account is suspended and its reports are removed.\n'
                      '• Appeals & Live Chat: Submit an appeal below and chat directly with Municipal Support.\n'
                      '• Civic Points: +10 valid report, +25 verified, +40 resolved, +5 confirming another citizen’s report.',
                      style: TextStyle(fontSize: 12.5, height: 1.45),
                    ),
                  ),
                ],
              ),
              const Divider(height: 16),
              if (_submittedTicket != null) ...[
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: Colors.green.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: Colors.green.withValues(alpha: 0.4)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Ticket ${_submittedTicket!.id} Submitted', style: const TextStyle(fontWeight: FontWeight.w800, color: Colors.green)),
                      const SizedBox(height: 4),
                      const Text(
                        'Municipal moderators have been notified. You can open Live Chat now to follow up in real time.',
                        style: TextStyle(fontSize: 13),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                SoftButton(
                  label: 'Open Live Chat',
                  icon: Icons.chat_rounded,
                  onPressed: () => _openChat(_submittedTicket!),
                ),
              ] else ...[
                Form(
                  key: _formKey,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      TextFormField(
                        controller: _emailCtrl,
                        keyboardType: TextInputType.emailAddress,
                        decoration: InputDecoration(
                          labelText: 'Account Email',
                          prefixIcon: const Icon(Icons.email_outlined),
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                        ),
                        validator: (v) {
                          final email = (v ?? '').trim();
                          if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email)) {
                            return 'Enter a valid email address';
                          }
                          return null;
                        },
                      ),
                      const SizedBox(height: 12),
                      DropdownButtonFormField<String>(
                        initialValue: _category,
                        decoration: InputDecoration(
                          labelText: 'Issue Category',
                          prefixIcon: const Icon(Icons.category_outlined),
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                        ),
                        items: const [
                          DropdownMenuItem(value: 'strike_appeal', child: Text('Account Strike / Ban Appeal')),
                          DropdownMenuItem(value: 'cnic_issue', child: Text('CNIC Verification Issue')),
                          DropdownMenuItem(value: 'technical', child: Text('Technical / App Bug')),
                          DropdownMenuItem(value: 'other', child: Text('Other Inquiry')),
                        ],
                        onChanged: (v) {
                          if (v != null) setState(() => _category = v);
                        },
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: _msgCtrl,
                        maxLines: 3,
                        decoration: InputDecoration(
                          labelText: 'Describe your issue or appeal',
                          hintText: 'Include report ID or reason for appeal (min 10 chars)...',
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                        ),
                        validator: (v) => (v == null || v.trim().length < 10)
                            ? 'Please write at least 10 characters.'
                            : null,
                      ),
                      if (_error != null) ...[
                        const SizedBox(height: 10),
                        Text(_error!, style: TextStyle(color: cs.error, fontSize: 13, fontWeight: FontWeight.w600)),
                      ],
                      const SizedBox(height: 14),
                      SoftButton(
                        label: 'Submit & Start Live Chat',
                        icon: Icons.send_rounded,
                        isLoading: _submitting,
                        onPressed: _submitTicket,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () {
                          final mailto = Uri(
                            scheme: 'mailto',
                            path: kSupportEmail,
                            queryParameters: {
                              'subject': 'RoadGuard Account Appeal (${_emailCtrl.text.trim()})',
                              'body': _msgCtrl.text.trim(),
                            },
                          ).toString();
                          openExternalUrlSafely(context, mailto);
                        },
                        icon: const Icon(Icons.mail_outline_rounded, size: 18),
                        label: const Text('Email Support'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    IconButton(
                      tooltip: 'Copy support email',
                      icon: const Icon(Icons.copy_rounded, size: 18),
                      onPressed: () {
                        Clipboard.setData(const ClipboardData(text: kSupportEmail));
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(behavior: SnackBarBehavior.floating, content: Text('Copied $kSupportEmail')),
                        );
                      },
                    ),
                  ],
                ),
              ],
            ],
          ],
        ),
      ),
    );
  }
}
