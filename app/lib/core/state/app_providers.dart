import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/app_models.dart';
import '../network/api_client.dart';
import '../utils/geohash.dart';

final themeModeProvider = StateProvider<ThemeMode>((ref) => ThemeMode.light);
final offlineModeProvider = StateProvider<bool>((ref) => false);
final apiClientProvider = Provider<ApiClient>((ref) => ApiClient());
final currentUserProvider = StateProvider<UserProfile?>((ref) => null);
final onboardingDoneProvider = StateProvider<bool>((ref) => false);

final _seedReports = <DamageReport>[
  DamageReport(
    id: 'ISB-1042',
    userId: 'citizen-1',
    latitude: 33.6844,
    longitude: 73.0479,
    geohash: encodeGeohash(33.6844, 73.0479),
    roadType: 'main road',
    status: 'Analyzed',
    createdAt: DateTime(2026, 12, 16, 10, 30),
    detections: const [DetectionBox(damageClass: 'D40', bbox: [40, 60, 220, 200], confidence: 0.91)],
    areaPercent: 14.2,
    depthScore: 0.86,
    severity: const SeverityInfo(label: 'High', score: 0.93, confidence: 0.91, needsManualReview: false),
    priority: const PriorityInfo(
      score: 85.4,
      reasoning: 'Priority score is 85.40/100 based on High pothole severity on a main road near a hospital (L=1).',
      suggestedAction: 'Dispatch emergency asphalt patching crew within 24–48 hours.',
      nearbyCount: 3,
    ),
  ),
  DamageReport(
    id: 'RWP-1039',
    userId: 'citizen-1',
    latitude: 33.6007,
    longitude: 73.0679,
    geohash: encodeGeohash(33.6007, 73.0679),
    roadType: 'collector',
    status: 'Assigned',
    createdAt: DateTime(2026, 12, 15, 14, 15),
    detections: const [DetectionBox(damageClass: 'D20', bbox: [30, 80, 260, 240], confidence: 0.78)],
    areaPercent: 9.8,
    depthScore: 0.44,
    severity: const SeverityInfo(label: 'Medium', score: 0.63, confidence: 0.78, needsManualReview: false),
    priority: const PriorityInfo(
      score: 54.8,
      reasoning: 'Priority score is 54.80/100 for Medium alligator cracking on a collector road.',
      suggestedAction: 'Schedule surface milling and resurfacing in the weekly cycle.',
      nearbyCount: 1,
    ),
    adminRemarks: 'Assigned to Rawalpindi Zone-2 crew.',
  ),
  DamageReport(
    id: 'ISB-1031',
    userId: 'citizen-2',
    latitude: 33.7077,
    longitude: 73.0501,
    geohash: encodeGeohash(33.7077, 73.0501),
    roadType: 'street',
    status: 'Resolved',
    createdAt: DateTime(2026, 12, 12, 9, 0),
    detections: const [DetectionBox(damageClass: 'D00', bbox: [20, 40, 120, 200], confidence: 0.44)],
    areaPercent: 2.1,
    depthScore: 0.12,
    severity: const SeverityInfo(label: 'Low', score: 0.21, confidence: 0.44, needsManualReview: true),
    priority: const PriorityInfo(
      score: 26.2,
      reasoning: 'Priority score is 26.20/100 for Low longitudinal crack; flagged for manual review (conf < 0.50).',
      suggestedAction: 'Seal crack during routine preventive street maintenance.',
    ),
    adminRemarks: 'Crack sealed and verified on site.',
  ),
];

class ReportsNotifier extends StateNotifier<List<DamageReport>> {
  ReportsNotifier() : super(_seedReports);

  void addReport(DamageReport report) {
    state = [report, ...state];
  }

  void updateStatus(String reportId, String newStatus, String remarks) {
    state = [
      for (final r in state)
        if (r.id == reportId) r.copyWith(status: newStatus, adminRemarks: remarks) else r,
    ];
  }
}

final reportsProvider = StateNotifierProvider<ReportsNotifier, List<DamageReport>>((ref) => ReportsNotifier());

final notificationsProvider = StateProvider<List<String>>(
  (ref) => const [
    'Report ISB-1042 analyzed — High severity (Priority 85.4/100)',
    'Report RWP-1039 assigned to Zone-2 maintenance crew',
    'Report ISB-1031 marked Resolved by Municipal Admin',
  ],
);
