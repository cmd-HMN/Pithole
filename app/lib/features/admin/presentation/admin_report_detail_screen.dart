import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/state/app_providers.dart';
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

  @override
  void dispose() {
    _remarksCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reports = ref.watch(reportsProvider);
    final match = reports.where((r) => r.id == widget.reportId);
    if (match.isEmpty) {
      return const Scaffold(body: StateView(kind: ViewStateKind.error, title: 'Report not found'));
    }
    final r = match.first;
    final api = ref.read(apiClientProvider);
    _selectedStatus ??= r.status;
    if (_remarksCtrl.text.isEmpty && r.adminRemarks.isNotEmpty) {
      _remarksCtrl.text = r.adminRemarks;
    }

    return Scaffold(
      appBar: AppBar(title: Text('Admin • ${r.id}')),
      body: ListView(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
        children: [
          if (r.annotatedImageUrl != null && r.annotatedImageUrl!.isNotEmpty) ...[
            GestureDetector(
              onTap: () => showFullscreenImage(context, title: '${r.id} • Detection & Mask', imageUrl: r.annotatedImageUrl),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: Image.network(r.annotatedImageUrl!, height: 220, width: double.infinity, fit: BoxFit.contain),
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
          const SizedBox(height: 16),
          if (r.annotatedVideoUrl != null && r.annotatedVideoUrl!.isNotEmpty) ...[
            SoftButton(
              label: 'Watch Analyzed Video (RGB + Depth)',
              secondary: true,
              icon: Icons.play_circle_outline_rounded,
              onPressed: () async {
                await launchUrl(Uri.parse(api.resolveUrl(r.annotatedVideoUrl)), mode: LaunchMode.externalApplication);
              },
            ),
            const SizedBox(height: 12),
          ],
          SoftButton(
            label: 'Open Repair Report PDF',
            secondary: true,
            icon: Icons.picture_as_pdf_rounded,
            onPressed: () async {
              final url = (r.reportPdfUrl != null && r.reportPdfUrl!.isNotEmpty)
                  ? api.resolveUrl(r.reportPdfUrl)
                  : '${api.baseUrl}/artifacts/${r.id}/pdf?road_type=${Uri.encodeComponent(r.roadType)}&severity=${r.severity.label}&priority_score=${r.priority.score}&area_pct=${r.areaPercent}&depth_score=${r.depthScore}&lat=${r.latitude}&lon=${r.longitude}';
              await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
            },
          ),
          const Divider(height: 32),
          const Text('Update Maintenance Status', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            initialValue: _selectedStatus,
            decoration: const InputDecoration(labelText: 'Status', border: OutlineInputBorder()),
            items: ['Submitted', 'Analyzed', 'Assigned', 'Resolved']
                .map((s) => DropdownMenuItem(value: s, child: Text(s)))
                .toList(),
            onChanged: (v) => setState(() => _selectedStatus = v),
          ),
          const SizedBox(height: 12),
          SoftTextField(controller: _remarksCtrl, label: 'Engineering Remarks', maxLines: 3),
          const SizedBox(height: 16),
          SoftButton(
            label: 'Save Status & Notify Citizen',
            icon: Icons.check_circle_outline_rounded,
            onPressed: () {
                    final nextStatus = _selectedStatus ?? r.status;
                    ref.read(reportsProvider.notifier).updateStatus(r.id, nextStatus, _remarksCtrl.text.trim());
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
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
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
                    onPressed: () async {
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
                      final reason = _remarksCtrl.text.trim().isEmpty
                          ? 'Flagged as fake or unrelated road image'
                          : _remarksCtrl.text.trim();
                      ref.read(reportsProvider.notifier).flagFake(r.id, reason);
                      final updatedUser = ref.read(accountsProvider.notifier).issueStrike(r.userId, r.id, reason);
                      final strikes = updatedUser?.strikeCount ?? 1;
                      final banned = updatedUser?.isBanned ?? false;
                      ref.read(appNotificationsProvider.notifier).push(
                            userId: r.userId,
                            title: 'Report Rejected',
                            body: 'Report ${r.id} did not pass verification. Review Account > Strikes for details.',
                            type: 'strike',
                            requiresPopup: !banned,
                          );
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
                    },
                  ),
                ),
        ],
      ),
    );
  }
}
