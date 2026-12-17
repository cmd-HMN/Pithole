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
  bool _submitting = false;
  String? _uploadError;

  Future<void> _pickMedia({required bool isVideo, required ImageSource source}) async {
    try {
      final file = isVideo
          ? await _picker.pickVideo(source: source, maxDuration: const Duration(seconds: 10))
          : await _picker.pickImage(source: source, maxWidth: 1280, imageQuality: 85);
      if (file != null && mounted) {
        final bytes = isVideo ? null : await file.readAsBytes();
        setState(() {
          _mediaName = file.name;
          _imageBytes = bytes;
          _uploadError = null;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => _uploadError = 'Could not open picker: $e');
      }
    }
  }

  Future<void> _submit() async {
    if (ref.read(offlineModeProvider)) {
      setState(() => _uploadError = 'No internet connection. Reconnect and tap Retry.');
      return;
    }
    if (_imageBytes == null) {
      setState(() => _uploadError = 'Please select or capture a road damage photo first.');
      return;
    }

    setState(() {
      _submitting = true;
      _uploadError = null;
    });

    final api = ref.read(apiClientProvider);
    final user = ref.read(currentUserProvider);

    try {
      final data = await api.analyzeUploadedPhoto(
        bytes: _imageBytes!,
        filename: _mediaName ?? 'road.jpg',
        roadType: _roadType,
        latitude: _pin.latitude,
        longitude: _pin.longitude,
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
      if (!mounted) return;
      setState(() => _submitting = false);
      context.pushReplacement('/analysis/$id');
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _uploadError = 'Backend unreachable at ${api.baseUrl}. Start FastAPI (`uvicorn backend.app.main:app`) and tap Retry.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('New Damage Report')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          SoftCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('1. Capture Photo or Short Video', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () => _pickMedia(isVideo: false, source: ImageSource.camera),
                        icon: const Icon(Icons.camera_alt_outlined),
                        label: const Text('Camera'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () => _pickMedia(isVideo: false, source: ImageSource.gallery),
                        icon: const Icon(Icons.photo_library_outlined),
                        label: const Text('Gallery'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () => _pickMedia(isVideo: true, source: ImageSource.camera),
                        icon: const Icon(Icons.videocam_outlined),
                        label: const Text('Video'),
                      ),
                    ),
                  ],
                ),
                if (_imageBytes != null) ...[
                  const SizedBox(height: 12),
                  GestureDetector(
                    onTap: () => showFullscreenImage(context, title: _mediaName ?? 'Selected Photo', imageBytes: _imageBytes),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: Image.memory(_imageBytes!, height: 190, width: double.infinity, fit: BoxFit.cover),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text('Selected: $_mediaName (tap photo to zoom & save)', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                ],
              ],
            ),
          ),
          const SizedBox(height: 14),
          SoftCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('2. GPS Location (Tap map to adjust pin)', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                const SizedBox(height: 8),
                Text('Lat: ${_pin.latitude.toStringAsFixed(5)}, Lon: ${_pin.longitude.toStringAsFixed(5)}  •  Geohash: ${encodeGeohash(_pin.latitude, _pin.longitude)}'),
                const SizedBox(height: 10),
                SizedBox(
                  height: 170,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: FlutterMap(
                      options: MapOptions(
                        initialCenter: _pin,
                        initialZoom: 14,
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
                              width: 36,
                              height: 36,
                              child: Icon(Icons.location_pin, color: Theme.of(context).colorScheme.error, size: 36),
                            ),
                          ],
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
                const Text('3. Road Type', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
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
              ],
            ),
          ),
          if (_uploadError != null) ...[
            const SizedBox(height: 12),
            SoftCard(
              child: Row(
                children: [
                  Icon(Icons.error_outline, color: Theme.of(context).colorScheme.error),
                  const SizedBox(width: 8),
                  Expanded(child: Text(_uploadError!)),
                ],
              ),
            ),
          ],
          const SizedBox(height: 18),
          SoftButton(
            label: _uploadError != null ? 'Retry Submit & Analyze' : 'Submit & Analyze',
            icon: Icons.cloud_upload_rounded,
            isLoading: _submitting,
            onPressed: _submit,
          ),
        ],
      ),
    );
  }
}
