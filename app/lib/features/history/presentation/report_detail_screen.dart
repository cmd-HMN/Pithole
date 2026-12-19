import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/state/app_providers.dart';
import '../../../core/widgets/fullscreen_image_viewer.dart';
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
    final api = ref.read(apiClientProvider);

    return Scaffold(
      appBar: AppBar(title: Text('Report ${r.id}')),
      body: ListView(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
        children: [
          if (r.annotatedImageUrl != null && r.annotatedImageUrl!.isNotEmpty) ...[
            Row(
              children: [
                Expanded(
                  child: GestureDetector(
                    onTap: () => showFullscreenImage(context, title: '${r.id} • Mask', imageUrl: r.annotatedImageUrl),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(10),
                      child: Image.network(r.annotatedImageUrl!, height: 170, fit: BoxFit.cover),
                    ),
                  ),
                ),
                if (r.depthImageUrl != null && r.depthImageUrl!.isNotEmpty) ...[
                  const SizedBox(width: 10),
                  Expanded(
                    child: GestureDetector(
                      onTap: () => showFullscreenImage(context, title: '${r.id} • Depth', imageUrl: r.depthImageUrl),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(10),
                        child: Image.network(r.depthImageUrl!, height: 170, fit: BoxFit.cover),
                      ),
                    ),
                  ),
                ],
              ],
            ),
            const Divider(height: 32),
          ],
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(r.roadType.toUpperCase(), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
              SeverityBadge(label: r.severity.label),
            ],
          ),
          const SizedBox(height: 14),
          StatusTimeline(currentStatus: r.status),
          const SizedBox(height: 16),
          Text('GPS: ${r.latitude.toStringAsFixed(5)}, ${r.longitude.toStringAsFixed(5)} (${r.geohash})'),
          const SizedBox(height: 6),
          Text('Affected Area: ${r.areaPercent.toStringAsFixed(1)}%  •  Depth Score: ${r.depthScore.toStringAsFixed(2)}  •  Confidence: ${(r.severity.confidence * 100).toStringAsFixed(0)}%'),
          const Divider(height: 32),
          Text('Priority: ${r.priority.score.toStringAsFixed(1)} / 100', style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
          const SizedBox(height: 8),
          Text(r.priority.reasoning),
          const SizedBox(height: 8),
          Text('Suggested Action: ${r.priority.suggestedAction}', style: const TextStyle(fontWeight: FontWeight.w600)),
          const SizedBox(height: 16),
          if (r.annotatedVideoUrl != null && r.annotatedVideoUrl!.isNotEmpty) ...[
            SoftButton(
              label: 'Watch Analyzed Video (RGB + Depth)',
              secondary: true,
              icon: Icons.play_circle_outline_rounded,
              onPressed: () {
                launchUrl(Uri.parse(api.resolveUrl(r.annotatedVideoUrl)), mode: LaunchMode.externalApplication);
              },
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
                  : '${api.baseUrl}/artifacts/${r.id}/pdf?road_type=${Uri.encodeComponent(r.roadType)}&severity=${r.severity.label}&priority_score=${r.priority.score}&area_pct=${r.areaPercent}&depth_score=${r.depthScore}&lat=${r.latitude}&lon=${r.longitude}';
              launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
            },
          ),
          if (r.adminRemarks.isNotEmpty) ...[
            const Divider(height: 32),
            const Text('Department Remarks', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
            const SizedBox(height: 6),
            Text(r.adminRemarks),
          ],
        ],
      ),
    );
  }
}
