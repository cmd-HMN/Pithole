import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/models/app_models.dart';
import '../../../core/network/api_client.dart';
import '../../../core/network/live_socket.dart';
import '../../../core/state/app_providers.dart';
import '../../../core/utils/safe_launcher.dart';
import '../../../core/widgets/fullscreen_image_viewer.dart';
import '../../../core/widgets/soft_widgets.dart';

class AdminReportDetailScreen extends ConsumerStatefulWidget {
  const AdminReportDetailScreen({super.key, required this.reportId});

  final String reportId;

  @override
  ConsumerState<AdminReportDetailScreen> createState() => _AdminReportDetailScreenState();
}

class _AdminReportDetailScreenState extends ConsumerState<AdminReportDetailScreen> {
  final _remarksCtrl = TextEditingController();
  String? _selectedStatus;
  bool _initialized = false;
  bool _saving = false;

  static const _statusOptions = ['Submitted', 'Analyzed', 'Assigned', 'Resolved', 'Rejected'];

  @override
  void initState() {
    super.initState();
    final match = ref.read(reportsProvider).where((r) => r.id == widget.reportId);
    if (match.isNotEmpty) {
      _selectedStatus = _statusOptions.contains(match.first.status) ? match.first.status : 'Analyzed';
      _remarksCtrl.text = match.first.adminRemarks;
      _initialized = true;
    }
  }

  @override
  void dispose() {
    _remarksCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reports = ref.watch(reportsProvider);
    final conn = ref.watch(connectionStatusProvider);
    final match = reports.where((r) => r.id == widget.reportId);
    if (match.isEmpty) {
      return const Scaffold(body: StateView(kind: ViewStateKind.error, title: 'Report not found'));
    }
    final r = match.first;
    final api = ref.read(apiClientProvider);
    if (!_initialized) {
      _selectedStatus = _statusOptions.contains(r.status) ? r.status : 'Analyzed';
      _remarksCtrl.text = r.adminRemarks;
      _initialized = true;
    }
    final dropdownVal = _statusOptions.contains(_selectedStatus) ? _selectedStatus : 'Analyzed';

    return Scaffold(
      appBar: AppBar(title: Text('Admin • ${r.id}')),
      body: ListView(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
        children: [
          if (conn == LiveConnectionState.offline) ...[
            const OfflineBanner(),
            const SizedBox(height: 12),
          ],
          if (r.annotatedImageUrl != null && r.annotatedImageUrl!.isNotEmpty) ...[
            GestureDetector(
              onTap: () => showFullscreenImage(context, title: '${r.id} • Detection & Mask', imageUrl: r.annotatedImageUrl),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: Image.network(
                  r.annotatedImageUrl!,
                  height: 220,
                  width: double.infinity,
                  fit: BoxFit.contain,
                  loadingBuilder: (_, child, progress) =>
                      progress == null ? child : const SizedBox(height: 220, child: Center(child: CircularProgressIndicator())),
                  errorBuilder: (_, __, ___) => const SizedBox(
                    height: 120,
                    child: Center(child: Text('Preview image unavailable')),
                  ),
                ),
              ),
            ),
            const Divider(height: 32),
          ],
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('Priority ${r.priority.score.toStringAsFixed(1)} / 100', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
              SeverityBadge(label: r.severity.label),
            ],
          ),
          const SizedBox(height: 8),
          Text(r.priority.reasoning),
          if (r.detections.isNotEmpty) ...[
            const SizedBox(height: 10),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: r.detections
                  .map(
                    (d) => Chip(
                      visualDensity: VisualDensity.compact,
                      label: Text('${d.damageClass} ${(d.confidence * 100).toStringAsFixed(0)}%'),
                    ),
                  )
                  .toList(),
            ),
          ],
          if (r.priority.breakdown.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              'Breakdown: S=${(r.priority.breakdown['S'] ?? 0).toStringAsFixed(2)}  •  '
              'R=${(r.priority.breakdown['R'] ?? 0).toStringAsFixed(2)}  •  '
              'N=${(r.priority.breakdown['N'] ?? 0).toStringAsFixed(2)}  •  '
              'A=${(r.priority.breakdown['A'] ?? 0).toStringAsFixed(2)}  •  '
              'L=${(r.priority.breakdown['L'] ?? 0).toStringAsFixed(0)}',
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
            ),
          ],
          const SizedBox(height: 16),
          if (r.annotatedVideoUrl != null && r.annotatedVideoUrl!.isNotEmpty) ...[
            SoftButton(
              label: 'Watch Analyzed Video (RGB + Depth)',
              secondary: true,
              icon: Icons.play_circle_outline_rounded,
              onPressed: () => openExternalUrlSafely(context, api.resolveUrl(r.annotatedVideoUrl)),
            ),
            const SizedBox(height: 12),
          ],
          SoftButton(
            label: 'Open Repair Report PDF',
            secondary: true,
            icon: Icons.picture_as_pdf_rounded,
            onPressed: () {
              final url = (r.reportPdfUrl != null && r.reportPdfUrl!.isNotEmpty)
                  ? api.resolveUrl(r.reportPdfUrl)
                  : '${api.baseUrl}/artifacts/${r.id}/pdf';
              openExternalUrlSafely(context, url);
            },
          ),
          const Divider(height: 32),
          const Text('Update Maintenance Status', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            initialValue: dropdownVal,
            decoration: const InputDecoration(labelText: 'Status', border: OutlineInputBorder()),
            items: _statusOptions.map((s) => DropdownMenuItem(value: s, child: Text(s))).toList(),
            onChanged: (v) => setState(() => _selectedStatus = v),
          ),
          const SizedBox(height: 12),
          SoftTextField(controller: _remarksCtrl, label: 'Engineering Remarks', maxLines: 3),
          const SizedBox(height: 16),
          SoftButton(
            label: 'Save Status & Notify Citizen',
            isLoading: _saving,
            icon: Icons.check_circle_outline_rounded,
            onPressed: () async {
              setState(() => _saving = true);
              final nextStatus = dropdownVal ?? r.status;
              try {
                await ref.read(reportsProvider.notifier).updateStatus(r.id, nextStatus, _remarksCtrl.text.trim());
                if (!context.mounted) return;
                _pushStatusNotification(r, nextStatus);
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    behavior: SnackBarBehavior.floating,
                    content: Text(
                      nextStatus == 'Resolved'
                          ? '${r.id} resolved and moved to Resolved tab.'
                          : 'Updated ${r.id} to $nextStatus',
                    ),
                  ),
                );
                if (nextStatus == 'Resolved' && context.canPop()) {
                  context.pop();
                }
              } on ApiException catch (e) {
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(behavior: SnackBarBehavior.floating, content: Text(e.message)),
                  );
                }
              } finally {
                if (mounted) setState(() => _saving = false);
              }
            },
          ),
          const SizedBox(height: 12),
          SizedBox(
            height: 48,
            width: double.infinity,
            child: OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                foregroundColor: Theme.of(context).colorScheme.error,
                side: BorderSide(color: Theme.of(context).colorScheme.error, width: 1.4),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
              icon: const Icon(Icons.flag_outlined, size: 18),
              label: const Text('Flag Fake Image (+1 Strike)', style: TextStyle(fontWeight: FontWeight.w600)),
              onPressed: _saving ? null : () => _handleFlagFake(context, r),
            ),
          ),
        ],
      ),
    );
  }

  void _pushStatusNotification(DamageReport r, String nextStatus) {
    final statusTitle = switch (nextStatus) {
      'Assigned' => 'Maintenance Crew Dispatched',
      'Resolved' => 'Road Damage Repaired!',
      _ => 'Report ${r.id} Updated',
    };
    final statusBody = switch (nextStatus) {
      'Assigned' => 'Your report ${r.id} has been assigned to a repair crew.${_remarksCtrl.text.trim().isNotEmpty ? ' Note: ${_remarksCtrl.text.trim()}' : ''}',
      'Resolved' => 'Your report ${r.id} is marked Resolved. Thank you for helping improve local roads!',
      _ => 'Report ${r.id} status changed to $nextStatus.',
    };
    ref.read(appNotificationsProvider.notifier).push(
          userId: r.userId,
          title: statusTitle,
          body: statusBody,
          type: nextStatus == 'Resolved' ? 'resolved' : (nextStatus == 'Assigned' ? 'assigned' : 'report_analyzed'),
          requiresPopup: nextStatus == 'Assigned' || nextStatus == 'Resolved',
          actionRoute: '/report/${r.id}',
          actionLabel: 'View Report',
        );
  }

  Future<void> _handleFlagFake(BuildContext context, DamageReport r) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Flag Fake Image'),
        content: const Text(
          'This will reject the report, remove it from the map, and add 1 strike to the reporter. At 3 strikes the account is automatically banned.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Theme.of(ctx).colorScheme.error),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Flag & Strike'),
          ),
        ],
      ),
    );
    if (confirm != true || !context.mounted) return;
    setState(() => _saving = true);
    try {
      final reason = _remarksCtrl.text.trim().isEmpty
          ? 'Flagged as fake or unrelated road image'
          : _remarksCtrl.text.trim();
      await ref.read(reportsProvider.notifier).flagFake(r.id, reason);
      final updatedUser = await ref.read(accountsProvider.notifier).issueStrike(r.userId, r.id, reason);
      final strikes = updatedUser?.strikeCount ?? 1;
      final banned = updatedUser?.isBanned ?? false;
      ref.read(appNotificationsProvider.notifier).push(
            userId: r.userId,
            title: 'Report Rejected',
            body: 'Report ${r.id} did not pass verification. Review Account > Strikes for details.',
            type: 'strike',
            requiresPopup: !banned,
          );
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            behavior: SnackBarBehavior.floating,
            content: Text(
              banned
                  ? 'Report rejected. Strike $strikes/3 issued — account banned.'
                  : 'Report rejected. Strike $strikes/3 issued to reporter.',
            ),
          ),
        );
        if (context.canPop()) context.pop();
      }
    } on ApiException catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(behavior: SnackBarBehavior.floating, content: Text(e.message)),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }
}
