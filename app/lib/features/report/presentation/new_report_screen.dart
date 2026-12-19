import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:latlong2/latlong.dart';

import '../../../core/models/app_models.dart';
import '../../../core/state/app_providers.dart';
import '../../../core/utils/geohash.dart';
import '../../../core/widgets/fullscreen_image_viewer.dart';
import '../../../core/widgets/soft_widgets.dart';

class NewReportScreen extends ConsumerStatefulWidget {
  const NewReportScreen({super.key});

  @override
  ConsumerState<NewReportScreen> createState() => _NewReportScreenState();
}

class _NewReportScreenState extends ConsumerState<NewReportScreen> {
  final _picker = ImagePicker();
  String _roadType = 'main road';
  LatLng _pin = const LatLng(33.6844, 73.0479);
  String? _mediaName;
  Uint8List? _imageBytes;
  Uint8List? _videoBytes;
  bool _submitting = false;

  void _notify(String msg, {bool isError = false, VoidCallback? retry}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          backgroundColor: isError ? Theme.of(context).colorScheme.error : null,
          content: Text(msg),
          action: retry != null ? SnackBarAction(label: 'Retry', textColor: Colors.white, onPressed: retry) : null,
        ),
      );
  }

  Future<void> _pickMedia({required bool isVideo, required ImageSource source}) async {
    try {
      final file = isVideo
          ? await _picker.pickVideo(source: source, maxDuration: const Duration(seconds: 10))
          : await _picker.pickImage(source: source, maxWidth: 1280, imageQuality: 85);
      if (file != null && mounted) {
        final bytes = await file.readAsBytes();
        setState(() {
          _mediaName = file.name;
          if (isVideo) {
            _videoBytes = bytes;
            _imageBytes = null;
          } else {
            _imageBytes = bytes;
            _videoBytes = null;
          }
        });
        _notify('Attached ${file.name}');
      }
    } catch (_) {
      _notify(
        source == ImageSource.camera
            ? 'Camera is not available on this device. Please choose from Gallery instead.'
            : 'Could not open file picker. Please try again.',
        isError: true,
      );
    }
  }

  void _showMediaSheet(ImageSource source) {
    final isCam = source == ImageSource.camera;
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.photo_outlined),
              title: Text(isCam ? 'Take Photo' : 'Upload Photo'),
              onTap: () {
                Navigator.pop(ctx);
                _pickMedia(isVideo: false, source: source);
              },
            ),
            ListTile(
              leading: const Icon(Icons.videocam_outlined),
              title: Text(isCam ? 'Record Video (up to 10s)' : 'Upload Video'),
              onTap: () {
                Navigator.pop(ctx);
                _pickMedia(isVideo: true, source: source);
              },
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }

  void _removeImage() {
    setState(() {
      _imageBytes = null;
      _videoBytes = null;
      _mediaName = null;
    });
    _notify('Attachment removed');
  }

  Future<void> _submit() async {
    final user = ref.read(currentUserProvider);
    if (user != null && user.isBanned) {
      _notify('Your account is suspended and cannot submit reports.', isError: true);
      return;
    }
    if (user != null && !user.isApproved) {
      _notify('Your CNIC verification is pending admin approval.', isError: true);
      return;
    }
    if (_imageBytes == null && _videoBytes == null) {
      _notify('Please select or capture a road damage photo or video first.', isError: true);
      return;
    }

    setState(() => _submitting = true);
    final api = ref.read(apiClientProvider);

    try {
      final data = _videoBytes != null
          ? await api.analyzeUploadedVideo(
              bytes: _videoBytes!,
              filename: _mediaName ?? 'road.mp4',
              roadType: _roadType,
              latitude: _pin.latitude,
              longitude: _pin.longitude,
              userId: user?.uid ?? 'citizen-1',
            )
          : await api.analyzeUploadedPhoto(
              bytes: _imageBytes!,
              filename: _mediaName ?? 'road.jpg',
              roadType: _roadType,
              latitude: _pin.latitude,
              longitude: _pin.longitude,
              userId: user?.uid ?? 'citizen-1',
            );
      final sev = (data['severity'] as Map<String, dynamic>?) ?? const {};
      final pri = (data['priority'] as Map<String, dynamic>?) ?? const {};
      final detList = ((data['detections'] as List?) ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(DetectionBox.fromMap)
          .toList();

      final id = (data['reportId'] ?? 'ISB-${DateTime.now().millisecondsSinceEpoch % 10000}').toString();
      final report = DamageReport(
        id: id,
        userId: user?.uid ?? 'citizen-1',
        latitude: _pin.latitude,
        longitude: _pin.longitude,
        geohash: encodeGeohash(_pin.latitude, _pin.longitude),
        roadType: _roadType,
        status: 'Analyzed',
        createdAt: DateTime.now(),
        imageUrl: api.resolveUrl(data['imageUrl']?.toString()),
        annotatedImageUrl: api.resolveUrl(data['annotatedImageUrl']?.toString()),
        depthImageUrl: api.resolveUrl(data['depthImageUrl']?.toString()),
        reportPdfUrl: api.resolveUrl(data['reportPdfUrl']?.toString()),
        annotatedVideoUrl: api.resolveUrl(data['annotatedVideoUrl']?.toString()),
        localImageBytes: _imageBytes,
        detections: detList,
        areaPercent: ((data['areaPercent'] as num?) ?? 0).toDouble(),
        depthScore: ((data['depthScore'] as num?) ?? 0).toDouble(),
        severity: SeverityInfo(
          label: (sev['label'] ?? 'Low').toString(),
          score: ((sev['score'] as num?) ?? 0).toDouble(),
          confidence: ((sev['confidence'] as num?) ?? 0).toDouble(),
          needsManualReview: (sev['needsManualReview'] as bool?) ?? false,
        ),
        priority: PriorityInfo(
          score: ((pri['score'] as num?) ?? 0).toDouble(),
          reasoning: (pri['reasoning'] ?? '').toString(),
          suggestedAction: (pri['suggestedAction'] ?? '').toString(),
          nearbyCount: ((pri['nearbyCount'] as num?) ?? 0).toInt(),
        ),
      );
      ref.read(reportsProvider.notifier).addReport(report);
      if (user != null) {
        ref.read(appNotificationsProvider.notifier).push(
              userId: user.uid,
              title: 'Report $id Analyzed',
              body: '${report.severity.label} severity detected on $_roadType (Priority ${report.priority.score.toStringAsFixed(1)}/100).',
              type: 'report_analyzed',
              actionRoute: '/report/$id',
              actionLabel: 'View Report',
            );
      }
      final isHigh = report.severity.label.toLowerCase() == 'high';
      ref.read(appNotificationsProvider.notifier).push(
            userId: 'admin-default',
            title: isHigh ? 'Urgent High-Severity Hazard' : 'New Damage Report ($id)',
            body: '${report.severity.label} severity on $_roadType • Priority ${report.priority.score.toStringAsFixed(1)}/100.',
            type: 'new_report',
            requiresPopup: isHigh,
            actionRoute: '/admin/report/$id',
            actionLabel: 'Inspect Now',
          );
      if (!mounted) return;
      setState(() => _submitting = false);
      _notify('Analysis complete for $id');
      context.pushReplacement('/analysis/$id');
    } catch (_) {
      if (!mounted) return;
      setState(() => _submitting = false);
      _notify('Unable to reach the analysis service. Please try again.', isError: true, retry: _submit);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('New Damage Report')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: [
          // 1. Top Hero Photo Upload (open, airy — no nested heavy card)
          if (_imageBytes != null)
            Stack(
              children: [
                GestureDetector(
                  onTap: () => showFullscreenImage(context, title: _mediaName ?? 'Selected Photo', imageBytes: _imageBytes),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(16),
                    child: Image.memory(_imageBytes!, height: 220, width: double.infinity, fit: BoxFit.cover),
                  ),
                ),
                Positioned(
                  top: 10,
                  right: 10,
                  child: Material(
                    color: Colors.black87,
                    shape: const CircleBorder(),
                    child: IconButton(
                      tooltip: 'Remove photo',
                      icon: const Icon(Icons.close_rounded, color: Colors.white, size: 20),
                      onPressed: _removeImage,
                    ),
                  ),
                ),
                Positioned(
                  left: 10,
                  bottom: 10,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(color: Colors.black54, borderRadius: BorderRadius.circular(999)),
                    child: Text(
                      '$_mediaName • Tap to zoom',
                      style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w600),
                    ),
                  ),
                ),
              ],
            )
          else if (_videoBytes != null)
            Container(
              height: 150,
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: cs.surface,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: cs.primary, width: 1.5),
              ),
              child: Row(
                children: [
                  CircleAvatar(
                    radius: 26,
                    backgroundColor: cs.secondaryContainer,
                    child: Icon(Icons.videocam_rounded, color: cs.primary, size: 28),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _mediaName ?? 'road_video.mp4',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '${(_videoBytes!.length / (1024 * 1024)).toStringAsFixed(2)} MB • Per-frame D00–D40 + Depth analysis',
                          style: const TextStyle(fontSize: 12),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Remove video',
                    icon: const Icon(Icons.close_rounded),
                    onPressed: _removeImage,
                  ),
                ],
              ),
            )
          else
            Container(
              height: 150,
              decoration: BoxDecoration(
                color: cs.surface,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: cs.primary.withValues(alpha: 0.35), width: 1.5),
              ),
              child: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.add_photo_alternate_outlined, size: 38, color: cs.primary),
                    const SizedBox(height: 8),
                    const Text('Add road damage photo or video', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                    const SizedBox(height: 2),
                    const Text('Use Camera or Upload from Gallery', style: TextStyle(fontSize: 12)),
                  ],
                ),
              ),
            ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => _showMediaSheet(ImageSource.camera),
                  icon: const Icon(Icons.camera_alt_outlined, size: 18),
                  label: const Text('Camera'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => _showMediaSheet(ImageSource.gallery),
                  icon: const Icon(Icons.photo_library_outlined, size: 18),
                  label: const Text('Upload from Gallery'),
                ),
              ),
            ],
          ),

          const SizedBox(height: 20),

          // 2. Large Full-Width Interactive Map (no outer card squeezing it)
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text('Location (Tap map to move pin)', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
              Text(
                encodeGeohash(_pin.latitude, _pin.longitude),
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: cs.primary),
              ),
            ],
          ),
          const SizedBox(height: 8),
          SizedBox(
            height: 280,
            child: Stack(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(16),
                  child: FlutterMap(
                    options: MapOptions(
                      initialCenter: _pin,
                      initialZoom: 14.5,
                      onTap: (_, pt) => setState(() => _pin = pt),
                    ),
                    children: [
                      TileLayer(
                        urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                        userAgentPackageName: 'pk.edu.comsats.pithole',
                      ),
                      MarkerLayer(
                        markers: [
                          Marker(
                            point: _pin,
                            width: 40,
                            height: 40,
                            child: Icon(Icons.location_pin, color: cs.error, size: 40),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                Positioned(
                  left: 10,
                  bottom: 10,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(color: Colors.black.withValues(alpha: 0.72), borderRadius: BorderRadius.circular(999)),
                    child: Text(
                      '${_pin.latitude.toStringAsFixed(5)}, ${_pin.longitude.toStringAsFixed(5)}',
                      style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w600),
                    ),
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 20),

          // 3. Clean Open Road Type Chips
          const Text('Road Type', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
          const SizedBox(height: 10),
          Wrap(
            spacing: 10,
            children: ['main road', 'collector', 'street']
                .map(
                  (rt) => ChoiceChip(
                    label: Text(rt.toUpperCase()),
                    selected: _roadType == rt,
                    onSelected: (_) => setState(() => _roadType = rt),
                  ),
                )
                .toList(),
          ),

          const SizedBox(height: 24),
          SoftButton(
            label: 'Submit & Analyze',
            icon: Icons.cloud_upload_rounded,
            isLoading: _submitting,
            onPressed: _submit,
          ),
        ],
      ),
    );
  }
}
