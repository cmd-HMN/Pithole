import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:latlong2/latlong.dart';

import '../../../core/models/app_models.dart';
import '../../../core/state/app_providers.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/soft_widgets.dart';

class HomeMapScreen extends ConsumerStatefulWidget {
  const HomeMapScreen({super.key});

  @override
  ConsumerState<HomeMapScreen> createState() => _HomeMapScreenState();
}

class _HomeMapScreenState extends ConsumerState<HomeMapScreen> {
  String _severityFilter = 'All';

  @override
  Widget build(BuildContext context) {
    final offline = ref.watch(offlineModeProvider);
    final allReports = ref.watch(reportsProvider);
    final filtered = _severityFilter == 'All'
        ? allReports
        : allReports.where((r) => r.severity.label.toLowerCase() == _severityFilter.toLowerCase()).toList();
    final brightness = Theme.of(context).brightness;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Road Damage Map'),
        actions: [
          IconButton(
            tooltip: 'Toggle Offline Simulation',
            icon: Icon(offline ? Icons.wifi_off_rounded : Icons.wifi_rounded),
            onPressed: () => ref.read(offlineModeProvider.notifier).state = !offline,
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => context.push('/report/new'),
        icon: const Icon(Icons.add_a_photo_rounded),
        label: const Text('Report Damage'),
      ),
      body: Column(
        children: [
          if (offline)
            Container(
              width: double.infinity,
              color: Colors.amber.shade800,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: const Text('Offline mode — map tiles paused; cached reports shown.', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w600)),
            ),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Row(
              children: ['All', 'High', 'Medium', 'Low']
                  .map(
                    (f) => Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ChoiceChip(
                        label: Text(f),
                        selected: _severityFilter == f,
                        onSelected: (_) => setState(() => _severityFilter = f),
                      ),
                    ),
                  )
                  .toList(),
            ),
          ),
          Expanded(
            child: filtered.isEmpty
                ? const StateView(
                    kind: ViewStateKind.empty,
                    title: 'No reports match this severity filter',
                    subtitle: 'Try selecting All or submit a new road damage report.',
                  )
                : FlutterMap(
                    options: const MapOptions(
                      initialCenter: LatLng(33.6844, 73.0479),
                      initialZoom: 11.5,
                    ),
                    children: [
                      TileLayer(
                        urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                        userAgentPackageName: 'pk.edu.comsats.pithole',
                      ),
                      MarkerLayer(
                        markers: filtered.map((r) {
                          final color = AppColors.severityColor(r.severity.label, brightness);
                          return Marker(
                            point: LatLng(r.latitude, r.longitude),
                            width: 44,
                            height: 44,
                            child: GestureDetector(
                              onTap: () => _showPreviewSheet(context, r),
                              child: Container(
                                decoration: BoxDecoration(
                                  color: color,
                                  shape: BoxShape.circle,
                                  border: Border.all(color: Colors.white, width: 2.5),
                                ),
                                child: const Icon(Icons.location_on_rounded, color: Colors.white, size: 22),
                              ),
                            ),
                          );
                        }).toList(),
                      ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }

  void _showPreviewSheet(BuildContext context, DamageReport r) {
    showModalBottomSheet<void>(
      context: context,
      builder: (_) => Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(r.id, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                SeverityBadge(label: r.severity.label),
              ],
            ),
            const SizedBox(height: 8),
            Text('Road: ${r.roadType}  •  Status: ${r.status}  •  Priority: ${r.priority.score.toStringAsFixed(1)}/100'),
            const SizedBox(height: 16),
            SoftButton(
              label: 'Open Report Detail',
              onPressed: () {
                Navigator.pop(context);
                context.push('/report/${r.id}');
              },
            ),
          ],
        ),
      ),
    );
  }
}
