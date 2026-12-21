import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_client.dart';
import '../../../core/state/app_providers.dart';
import '../../../core/utils/safe_launcher.dart';
import '../../../core/widgets/soft_widgets.dart';

const String kSupportEmail = 'support@pithole.municipal.pk';

Future<void> showHelpCenterSheet(
  BuildContext context,
  WidgetRef ref, {
  String initialEmail = '',
}) {
  return showModalBottomSheet<void>(
    context: context,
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
  String _category = 'strike_appeal';
  bool _submitting = false;
  String? _submittedId;
  String? _error;

  @override
  void initState() {
    super.initState();
    _emailCtrl = TextEditingController(text: widget.initialEmail);
  }

  @override
  void dispose() {
    _emailCtrl.dispose();
    _msgCtrl.dispose();
    super.dispose();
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
      setState(() {
        _submitting = false;
        _submittedId = (res['id'] ?? 'TKT-OK').toString();
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _error = e.message;
      });
    }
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
                    'Help Center & Account Appeals',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              'Suspended account, strike appeal, or CNIC verification issue? Send a ticket directly to municipal moderators or email us.',
              style: TextStyle(fontSize: 13, color: cs.onSurfaceVariant),
            ),
            const SizedBox(height: 14),
            ExpansionTile(
              tilePadding: EdgeInsets.zero,
              title: const Text('Strike Policy & Civic Points FAQ', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
              children: const [
                Padding(
                  padding: EdgeInsets.only(bottom: 10),
                  child: Text(
                    '• 3-Strike Policy: Submitting fake or unrelated photos results in 1 strike (-20 pts). Reaching 3 strikes suspends the account.\n'
                    '• Appeals: If a valid road damage report was flagged in error, submit an appeal below with your account email.\n'
                    '• Civic Points: +10 valid report, +25 admin verified, +40 resolved, +5 confirming another citizen’s report.',
                    style: TextStyle(fontSize: 12.5, height: 1.45),
                  ),
                ),
              ],
            ),
            const Divider(height: 20),
            if (_submittedId != null) ...[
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
                    Text('Ticket $_submittedId Submitted', style: const TextStyle(fontWeight: FontWeight.w800, color: Colors.green)),
                    const SizedBox(height: 4),
                    const Text(
                      'Municipal moderators have been notified and will review your account shortly.',
                      style: TextStyle(fontSize: 13),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              SoftButton(
                label: 'Done',
                onPressed: () => Navigator.of(context).pop(),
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
                      label: 'Submit Appeal / Support Ticket',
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
        ),
      ),
    );
  }
}
