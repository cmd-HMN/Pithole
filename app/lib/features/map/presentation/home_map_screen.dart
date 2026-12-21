import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:latlong2/latlong.dart';

import '../../../core/models/app_models.dart';
import '../../../core/network/live_socket.dart';
import '../../../core/state/app_providers.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/glass_widgets.dart';
import '../../../core/widgets/notification_bell.dart';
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
    final user = ref.watch(currentUserProvider);
    final offline = ref.watch(connectionStatusProvider) == LiveConnectionState.offline;
    final bannedIds = ref.watch(accountsProvider).where((u) => u.isBanned).map((u) => u.uid).toSet();
    final legitReports = ref
        .watch(reportsProvider)
        .where((r) => r.isLegit && r.status.toLowerCase() != 'resolved' && !bannedIds.contains(r.userId))
        .toList();
    final filtered = _severityFilter == 'All'
        ? legitReports
        : legitReports.where((r) => r.severity.label.toLowerCase() == _severityFilter.toLowerCase()).toList();
    final brightness = Theme.of(context).brightness;

    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(
        title: const Text('Road Damage Map'),
        actions: const [NotificationBellButton()],
      ),
      floatingActionButton: Padding(
        padding: const EdgeInsets.only(bottom: 72),
        child: FloatingActionButton.extended(
          onPressed: () {
            if (user != null && !user.isApproved) {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  behavior: SnackBarBehavior.floating,
                  content: Text('Your CNIC verification is pending admin approval.'),
                ),
              );
              return;
            }
            context.push('/report/new');
          },
          icon: const Icon(Icons.add_a_photo_rounded),
          label: const Text('Report Damage'),
        ),
      ),
      body: Column(
        children: [
          if (offline) const OfflineBanner(),
          if (user != null && !user.isApproved)
            Container(
              width: double.infinity,
              color: const Color(0xFF92400E),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Text(
                user.verificationStatus == 'rejected'
                    ? 'CNIC verification rejected. Contact municipal support.'
                    : 'CNIC verification pending admin approval — reporting unlocks once approved.',
                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600, fontSize: 13),
              ),
            ),
          Expanded(
            child: Stack(
              children: [
                FlutterMap(
                  options: const MapOptions(
                    initialCenter: LatLng(33.6844, 73.0479),
                    initialZoom: 11.5,
                  ),
                  children: [
                    TileLayer(
                      urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                      fallbackUrl: 'https://basemaps.cartocdn.com/rastertiles/voyager/{z}/{x}/{y}.png',
                      userAgentPackageName: 'pk.edu.comsats.pithole',
                      errorTileCallback: (_, __, ___) {},
                    ),
                    MarkerLayer(
                      markers: filtered.map((r) {
                        final color = AppColors.severityColor(r.severity.label, brightness);
                        return Marker(
                          point: LatLng(r.latitude, r.longitude),
                          width: 48,
                          height: 48,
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
                Positioned(
                  top: 10,
                  left: 12,
                  right: 12,
                  child: GlassSurface(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    borderRadius: 999,
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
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
                  ),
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
      useRootNavigator: true,
      showDragHandle: true,
      builder: (sheetCtx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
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
                  Navigator.of(sheetCtx).pop();
                  context.push('/report/${r.id}');
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}
