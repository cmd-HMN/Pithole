import 'dart:typed_data';

class UserProfile {
  const UserProfile({
    required this.uid,
    required this.name,
    required this.email,
    required this.role,
    this.fcmToken,
    this.avatarBytes,
  });

  final String uid;
  final String name;
  final String email;
  final String role; // 'citizen' | 'admin'
  final String? fcmToken;
  final Uint8List? avatarBytes;

  bool get isAdmin => role == 'admin';
}

class DetectionBox {
  const DetectionBox({
    required this.damageClass,
    required this.bbox,
    required this.confidence,
  });

  final String damageClass;
  final List<double> bbox;
  final double confidence;

  factory DetectionBox.fromMap(Map<String, dynamic> m) => DetectionBox(
        damageClass: (m['class'] ?? 'D40').toString(),
        bbox: ((m['bbox'] as List?) ?? const []).map((e) => (e as num).toDouble()).toList(),
        confidence: ((m['confidence'] as num?) ?? 0).toDouble(),
      );
}

class SeverityInfo {
  const SeverityInfo({
    required this.label,
    required this.score,
    required this.confidence,
    required this.needsManualReview,
  });

  final String label;
  final double score;
  final double confidence;
  final bool needsManualReview;
}

class PriorityInfo {
  const PriorityInfo({
    required this.score,
    required this.reasoning,
    required this.suggestedAction,
    this.nearbyCount = 0,
    this.isDuplicate = false,
  });

  final double score;
  final String reasoning;
  final String suggestedAction;
  final int nearbyCount;
  final bool isDuplicate;
}

class DamageReport {
  const DamageReport({
    required this.id,
    required this.userId,
    required this.latitude,
    required this.longitude,
    required this.geohash,
    required this.roadType,
    required this.status,
    required this.createdAt,
    this.imageUrl,
    this.annotatedImageUrl,
    this.depthImageUrl,
    this.reportPdfUrl,
    this.localImageBytes,
    this.detections = const [],
    this.areaPercent = 0.0,
    this.depthScore = 0.0,
    this.severity = const SeverityInfo(label: 'Low', score: 0.0, confidence: 0.0, needsManualReview: true),
    this.priority = const PriorityInfo(score: 0.0, reasoning: 'Pending prioritization', suggestedAction: 'Inspect'),
    this.adminRemarks = '',
  });

  final String id;
  final String userId;
  final double latitude;
  final double longitude;
  final String geohash;
  final String roadType;
  final String status;
  final DateTime createdAt;
  final String? imageUrl;
  final String? annotatedImageUrl;
  final String? depthImageUrl;
  final String? reportPdfUrl;
  final Uint8List? localImageBytes;
  final List<DetectionBox> detections;
  final double areaPercent;
  final double depthScore;
  final SeverityInfo severity;
  final PriorityInfo priority;
  final String adminRemarks;

  DamageReport copyWith({
    String? status,
    String? adminRemarks,
    SeverityInfo? severity,
    PriorityInfo? priority,
    double? areaPercent,
    double? depthScore,
    List<DetectionBox>? detections,
  }) {
    return DamageReport(
      id: id,
      userId: userId,
      latitude: latitude,
      longitude: longitude,
      geohash: geohash,
      roadType: roadType,
      status: status ?? this.status,
      createdAt: createdAt,
      imageUrl: imageUrl,
      annotatedImageUrl: annotatedImageUrl,
      depthImageUrl: depthImageUrl,
      reportPdfUrl: reportPdfUrl,
      detections: detections ?? this.detections,
      areaPercent: areaPercent ?? this.areaPercent,
      depthScore: depthScore ?? this.depthScore,
      severity: severity ?? this.severity,
      priority: priority ?? this.priority,
      adminRemarks: adminRemarks ?? this.adminRemarks,
    );
  }
}
