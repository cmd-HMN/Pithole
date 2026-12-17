import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/state/app_providers.dart';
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
    _selectedStatus ??= r.status;
    if (_remarksCtrl.text.isEmpty && r.adminRemarks.isNotEmpty) {
      _remarksCtrl.text = r.adminRemarks;
    }

    return Scaffold(
      appBar: AppBar(title: Text('Admin • ${r.id}')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          SoftCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text('Priority ${r.priority.score.toStringAsFixed(1)} / 100', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                    SeverityBadge(label: r.severity.label),
                  ],
                ),
                const SizedBox(height: 8),
                Text(r.priority.reasoning),
                const SizedBox(height: 12),
                SoftButton(
                  label: 'Open Repair Report PDF',
                  secondary: true,
                  icon: Icons.picture_as_pdf_rounded,
                  onPressed: () async {
                    final api = ref.read(apiClientProvider);
                    final url = (r.reportPdfUrl != null && r.reportPdfUrl!.isNotEmpty)
                        ? api.resolveUrl(r.reportPdfUrl)
                        : '${api.baseUrl}/report/${r.id}';
                    await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
                  },
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          SoftCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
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
                const SizedBox(height: 14),
                SoftButton(
                  label: 'Save Status & Notify Citizen',
                  icon: Icons.check_circle_outline_rounded,
                  onPressed: () {
                    final nextStatus = _selectedStatus ?? r.status;
                    ref.read(reportsProvider.notifier).updateStatus(r.id, nextStatus, _remarksCtrl.text.trim());
                    ref.read(notificationsProvider.notifier).state = [
                      'Report ${r.id} updated to $nextStatus',
                      ...ref.read(notificationsProvider),
                    ];
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text('Updated ${r.id} to $nextStatus')),
                    );
                  },
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
