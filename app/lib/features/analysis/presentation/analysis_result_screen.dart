import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/state/app_providers.dart';
import '../../../core/widgets/soft_widgets.dart';

class AnalysisResultScreen extends ConsumerStatefulWidget {
  const AnalysisResultScreen({super.key, required this.reportId});

  final String reportId;

  @override
  ConsumerState<AnalysisResultScreen> createState() => _AnalysisResultScreenState();
}

class _AnalysisResultScreenState extends ConsumerState<AnalysisResultScreen> {
  String _layer = 'Boxes + Mask';

  @override
  Widget build(BuildContext context) {
    final reports = ref.watch(reportsProvider);
    final match = reports.where((r) => r.id == widget.reportId);
    if (match.isEmpty) {
      return const Scaffold(
        body: StateView(kind: ViewStateKind.error, title: 'Analysis report not found'),
      );
    }
    final r = match.first;

    return Scaffold(
      appBar: AppBar(title: Text('Analysis • ${r.id}')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (r.severity.needsManualReview)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: SoftCard(
                child: Row(
                  children: [
                    const Icon(Icons.warning_amber_rounded, color: Colors.amber),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'Low confidence (${(r.severity.confidence * 100).toStringAsFixed(0)}%) — flagged for manual engineering review.',
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          SoftCard(
            child: Column(
              children: [
                SegmentedButton<String>(
                  segments: const [
                    ButtonSegment(value: 'Original', label: Text('Original')),
                    ButtonSegment(value: 'Boxes + Mask', label: Text('Mask')),
                    ButtonSegment(value: 'Depth Map', label: Text('Depth')),
                  ],
                  selected: {_layer},
                  onSelectionChanged: (s) => setState(() => _layer = s.first),
                ),
                const SizedBox(height: 14),
                Container(
                  height: 200,
                  width: double.infinity,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(12),
                    gradient: _layer == 'Depth Map'
                        ? const LinearGradient(colors: [Color(0xFF30123B), Color(0xFF1AE4B6), Color(0xFFFABA39), Color(0xFF7A0403)])
                        : LinearGradient(colors: [Colors.blueGrey.shade800, Colors.blueGrey.shade600]),
                  ),
                  child: Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          _layer == 'Depth Map' ? Icons.layers_rounded : Icons.center_focus_strong_rounded,
                          size: 44,
                          color: Colors.white,
                        ),
                        const SizedBox(height: 8),
                        Text(
                          '$_layer Overlay (${r.detections.map((d) => d.damageClass).join(", ")})',
                          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          SoftCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text('Severity Assessment', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                    SeverityBadge(label: r.severity.label),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    _MetricTile(label: 'Affected Area', value: '${r.areaPercent.toStringAsFixed(1)}%'),
                    _MetricTile(label: 'Depth Score', value: r.depthScore.toStringAsFixed(2)),
                    _MetricTile(label: 'Confidence', value: '${(r.severity.confidence * 100).toStringAsFixed(0)}%'),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          SoftCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Priority Score: ${r.priority.score.toStringAsFixed(1)} / 100', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                const SizedBox(height: 8),
                Text(r.priority.reasoning),
              ],
            ),
          ),
          const SizedBox(height: 18),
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
        Text(value, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
        const SizedBox(height: 4),
        Text(label, style: const TextStyle(fontSize: 12)),
      ],
    );
  }
}
