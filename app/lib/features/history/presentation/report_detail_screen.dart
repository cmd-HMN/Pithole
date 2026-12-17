import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/state/app_providers.dart';
import '../../../core/widgets/soft_widgets.dart';

class ReportDetailScreen extends ConsumerWidget {
  const ReportDetailScreen({super.key, required this.reportId});

  final String reportId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final reports = ref.watch(reportsProvider);
    final match = reports.where((r) => r.id == reportId);
    if (match.isEmpty) {
      return const Scaffold(body: StateView(kind: ViewStateKind.error, title: 'Report not found'));
    }
    final r = match.first;

    return Scaffold(
      appBar: AppBar(title: Text('Report ${r.id}')),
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
                    Text(r.roadType.toUpperCase(), style: const TextStyle(fontWeight: FontWeight.w800)),
                    SeverityBadge(label: r.severity.label),
                  ],
                ),
                const SizedBox(height: 12),
                StatusTimeline(currentStatus: r.status),
                const SizedBox(height: 14),
                Text('GPS: ${r.latitude.toStringAsFixed(5)}, ${r.longitude.toStringAsFixed(5)} (${r.geohash})'),
                const SizedBox(height: 6),
                Text('Affected Area: ${r.areaPercent.toStringAsFixed(1)}%  •  Depth Score: ${r.depthScore.toStringAsFixed(2)}  •  Confidence: ${(r.severity.confidence * 100).toStringAsFixed(0)}%'),
              ],
            ),
          ),
          const SizedBox(height: 14),
          SoftCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Priority: ${r.priority.score.toStringAsFixed(1)} / 100', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                const SizedBox(height: 8),
                Text(r.priority.reasoning),
                const SizedBox(height: 8),
                Text('Suggested Action: ${r.priority.suggestedAction}', style: const TextStyle(fontWeight: FontWeight.w600)),
              ],
            ),
          ),
          if (r.adminRemarks.isNotEmpty) ...[
            const SizedBox(height: 14),
            SoftCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Department Remarks', style: TextStyle(fontWeight: FontWeight.w700)),
                  const SizedBox(height: 6),
                  Text(r.adminRemarks),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}
