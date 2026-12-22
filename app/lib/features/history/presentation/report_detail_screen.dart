import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/state/app_providers.dart';
import '../../../core/utils/safe_launcher.dart';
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
    final user = ref.watch(currentUserProvider);
    final alreadyConfirmed = user != null && r.confirmedBy.contains(user.uid);
    final canConfirm = user != null && !user.isAdmin && r.userId != user.uid && r.isLegit && !alreadyConfirmed;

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
                      child: Image.network(
                        r.annotatedImageUrl!,
                        height: 170,
                        fit: BoxFit.cover,
                        loadingBuilder: (_, child, p) => p == null
                            ? child
                            : const SizedBox(height: 170, child: Center(child: CircularProgressIndicator())),
                        errorBuilder: (_, __, ___) => const SizedBox(
                          height: 170,
                          child: Center(child: Icon(Icons.broken_image_outlined)),
                        ),
                      ),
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
                        child: Image.network(
                          r.depthImageUrl!,
                          height: 170,
                          fit: BoxFit.cover,
                          loadingBuilder: (_, child, p) => p == null
                              ? child
                              : const SizedBox(height: 170, child: Center(child: CircularProgressIndicator())),
                          errorBuilder: (_, __, ___) => const SizedBox(
                            height: 170,
                            child: Center(child: Icon(Icons.broken_image_outlined)),
                          ),
                        ),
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
          if (r.priority.breakdown.isNotEmpty) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: r.priority.breakdown.entries
                  .map(
                    (e) => Chip(
                      label: Text('${e.key}: ${e.value.toStringAsFixed(1)}', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                      visualDensity: VisualDensity.compact,
                    ),
                  )
                  .toList(),
            ),
          ],
          if (r.detections.isNotEmpty) ...[
            const SizedBox(height: 12),
            const Text('Detected Damage Classes', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: r.detections
                  .map(
                    (d) => Chip(
                      label: Text('${d.damageClass} ${(d.confidence * 100).toStringAsFixed(0)}%', style: const TextStyle(fontSize: 12)),
                      visualDensity: VisualDensity.compact,
                    ),
                  )
                  .toList(),
            ),
          ],
          const SizedBox(height: 8),
          Text(r.priority.reasoning),
          const SizedBox(height: 8),
          Text('Suggested Action: ${r.priority.suggestedAction}', style: const TextStyle(fontWeight: FontWeight.w600)),
          const SizedBox(height: 14),
          Wrap(
            spacing: 10,
            runSpacing: 8,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.verified_outlined, size: 18),
                  const SizedBox(width: 6),
                  Text(
                    '${r.confirmationCount} confirmation${r.confirmationCount == 1 ? '' : 's'}',
                    style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
                  ),
                ],
              ),
              if (alreadyConfirmed)
                const Chip(
                  avatar: Icon(Icons.check_circle_rounded, size: 16, color: Colors.green),
                  label: Text('Confirmed', style: TextStyle(fontSize: 12)),
                  visualDensity: VisualDensity.compact,
                )
              else if (canConfirm)
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  ),
                  onPressed: () async {
                    try {
                      final pts = await ref.read(reportsProvider.notifier).confirmDamage(r.id, user.uid);
                      await ref.read(accountsProvider.notifier).syncFromBackend();
                      if (!context.mounted) return;
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          behavior: SnackBarBehavior.floating,
                          content: Text(pts > 0 ? 'Damage confirmed! +$pts civic pts earned.' : 'Damage confirmed.'),
                        ),
                      );
                    } catch (e) {
                      if (!context.mounted) return;
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(behavior: SnackBarBehavior.floating, content: Text(e.toString())),
                      );
                    }
                  },
                  icon: const Icon(Icons.thumb_up_alt_outlined, size: 16),
                  label: const Text('Confirm (+5 pts)'),
                ),
            ],
          ),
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
                  : '${api.baseUrl}/artifacts/${r.id}/pdf?road_type=${Uri.encodeComponent(r.roadType)}&severity=${r.severity.label}&priority_score=${r.priority.score}&area_pct=${r.areaPercent}&depth_score=${r.depthScore}&lat=${r.latitude}&lon=${r.longitude}';
              openExternalUrlSafely(context, url);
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
