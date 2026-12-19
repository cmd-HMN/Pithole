import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/models/app_models.dart';
import '../../../core/state/app_providers.dart';
import '../../../core/utils/safe_launcher.dart';
import '../../../core/widgets/fullscreen_image_viewer.dart';
import '../../../core/widgets/soft_widgets.dart';

class AnalysisResultScreen extends ConsumerStatefulWidget {
  const AnalysisResultScreen({super.key, required this.reportId});

  final String reportId;

  @override
  ConsumerState<AnalysisResultScreen> createState() => _AnalysisResultScreenState();
}

class _AnalysisResultScreenState extends ConsumerState<AnalysisResultScreen> {
  String _layer = 'Mask';

  Widget _buildClickableImage(DamageReport r, String mode) {
    final url = switch (mode) {
      'Original' => r.imageUrl,
      'Mask' => r.annotatedImageUrl,
      'Depth' => r.depthImageUrl,
      _ => r.annotatedImageUrl,
    };
    final bytes = mode == 'Original' ? r.localImageBytes : null;

    Widget imgWidget;
    if (bytes != null) {
      imgWidget = Image.memory(bytes, height: 260, width: double.infinity, fit: BoxFit.contain);
    } else if (url != null && url.isNotEmpty) {
      imgWidget = Image.network(
        url,
        height: 260,
        width: double.infinity,
        fit: BoxFit.contain,
        loadingBuilder: (_, child, progress) => progress == null
            ? child
            : const SizedBox(height: 260, child: Center(child: CircularProgressIndicator())),
        errorBuilder: (_, __, ___) => _placeholder(mode, r),
      );
    } else {
      imgWidget = _placeholder(mode, r);
    }

    return GestureDetector(
      onTap: () => showFullscreenImage(
        context,
        title: '${r.id} • $mode',
        imageUrl: url,
        imageBytes: bytes,
      ),
      child: Stack(
        children: [
          Container(
            color: Colors.black12,
            width: double.infinity,
            child: imgWidget,
          ),
          Positioned(
            right: 8,
            bottom: 8,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(color: Colors.black54, borderRadius: BorderRadius.circular(999)),
              child: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.fullscreen_rounded, color: Colors.white, size: 15),
                  SizedBox(width: 4),
                  Text('Tap to zoom & save', style: TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w600)),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _placeholder(String mode, DamageReport r) {
    return Container(
      height: 220,
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        gradient: mode == 'Depth'
            ? const LinearGradient(colors: [Color(0xFF30123B), Color(0xFF1AE4B6), Color(0xFFFABA39), Color(0xFF7A0403)])
            : LinearGradient(colors: [Colors.blueGrey.shade800, Colors.blueGrey.shade600]),
      ),
      child: Center(
        child: Text(
          'No live $mode image for ${r.id} yet.\nUpload a photo with FastAPI running to view.',
          textAlign: TextAlign.center,
          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final reports = ref.watch(reportsProvider);
    final match = reports.where((r) => r.id == widget.reportId);
    if (match.isEmpty) {
      return const Scaffold(body: StateView(kind: ViewStateKind.error, title: 'Analysis report not found'));
    }
    final r = match.first;
    final api = ref.read(apiClientProvider);

    return Scaffold(
      appBar: AppBar(title: Text('Analysis • ${r.id}')),
      body: ListView(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
        children: [
          if (r.severity.needsManualReview) ...[
            Row(
              children: [
                const Icon(Icons.warning_amber_rounded, color: Colors.amber),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Low confidence (${(r.severity.confidence * 100).toStringAsFixed(0)}%) — flagged for manual review.',
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            ),
            const Divider(height: 24),
          ],
          Center(
            child: SegmentedButton<String>(
              segments: const [
                ButtonSegment(value: 'Original', label: Text('Original')),
                ButtonSegment(value: 'Mask', label: Text('Mask')),
                ButtonSegment(value: 'Depth', label: Text('Depth')),
                ButtonSegment(value: 'Compare', label: Text('Compare')),
              ],
              selected: {_layer},
              onSelectionChanged: (s) => setState(() => _layer = s.first),
            ),
          ),
          const SizedBox(height: 14),
          ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: _layer == 'Compare'
                ? Row(
                    children: [
                      Expanded(child: _buildClickableImage(r, 'Original')),
                      const SizedBox(width: 8),
                      Expanded(child: _buildClickableImage(r, 'Depth')),
                    ],
                  )
                : _buildClickableImage(r, _layer),
          ),
          const Divider(height: 32),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text('Severity Assessment', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
              SeverityBadge(label: r.severity.label),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: [
              _MetricTile(label: 'Affected Area', value: '${r.areaPercent.toStringAsFixed(1)}%'),
              _MetricTile(label: 'Depth Score', value: r.depthScore.toStringAsFixed(2)),
              _MetricTile(label: 'Confidence', value: '${(r.severity.confidence * 100).toStringAsFixed(0)}%'),
            ],
          ),
          const Divider(height: 32),
          Text('Priority Score: ${r.priority.score.toStringAsFixed(1)} / 100', style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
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
            label: 'Open Generated PDF Report',
            secondary: true,
            icon: Icons.picture_as_pdf_rounded,
            onPressed: () {
              final pdfUrl = (r.reportPdfUrl != null && r.reportPdfUrl!.isNotEmpty)
                  ? api.resolveUrl(r.reportPdfUrl)
                  : '${api.baseUrl}/artifacts/${r.id}/pdf?road_type=${Uri.encodeComponent(r.roadType)}&severity=${r.severity.label}&priority_score=${r.priority.score}&area_pct=${r.areaPercent}&depth_score=${r.depthScore}&lat=${r.latitude}&lon=${r.longitude}';
              openExternalUrlSafely(context, pdfUrl);
            },
          ),
          const SizedBox(height: 12),
          SoftButton(
            label: 'Track in My Reports',
            onPressed: () => context.go('/citizen/reports'),
          ),
        ],
      ),
    );
  }
}

class _MetricTile extends StatelessWidget {
  const _MetricTile({required this.label, required this.value});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Text(value, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
        const SizedBox(height: 4),
        Text(label, style: const TextStyle(fontSize: 12)),
      ],
    );
  }
}
