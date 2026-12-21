import 'dart:typed_data';

class StrikeRecord {
  const StrikeRecord({
    required this.reportId,
    required this.reason,
    required this.issuedAt,
  });

  final String reportId;
  final String reason;
  final DateTime issuedAt;
}

class AppNotification {
  const AppNotification({
    required this.id,
    required this.userId,
    required this.title,
    required this.body,
    required this.type,
    required this.createdAt,
    this.isRead = false,
    this.requiresPopup = false,
    this.actionRoute,
    this.actionLabel,
  });

  final String id;
  final String userId;
  final String title;
  final String body;
  final String type; // approved | rejected | report_analyzed | assigned | resolved | strike | new_signup | new_report
  final DateTime createdAt;
  final bool isRead;
  final bool requiresPopup;
  final String? actionRoute;
  final String? actionLabel;

  AppNotification copyWith({bool? isRead, bool? requiresPopup}) {
    return AppNotification(
      id: id,
      userId: userId,
      title: title,
      body: body,
      type: type,
      createdAt: createdAt,
      isRead: isRead ?? this.isRead,
      requiresPopup: requiresPopup ?? this.requiresPopup,
      actionRoute: actionRoute,
      actionLabel: actionLabel,
    );
  }
}

class UserProfile {
  const UserProfile({
    required this.uid,
    required this.name,
    required this.email,
    required this.role,
    this.password = '',
    this.fcmToken,
    this.avatarBytes,
    this.dateOfBirth,
    this.cnicImageBytes,
    this.hasCnic = false,
    this.verificationStatus = 'approved',
    this.strikes = const [],
    this.isBanned = false,
    this.points = 0,
  });

  final String uid;
  final String name;
  final String email;
  final String role; // 'citizen' | 'admin'
  final String password;
  final String? fcmToken;
  final Uint8List? avatarBytes;
  final DateTime? dateOfBirth;
  final Uint8List? cnicImageBytes;
  final bool hasCnic;
  final String verificationStatus; // 'pending' | 'approved' | 'rejected'
  final List<StrikeRecord> strikes;
  final bool isBanned;
  final int points;

  bool get isAdmin => role == 'admin';
  bool get isApproved => isAdmin || verificationStatus == 'approved';
  int get strikeCount => strikes.length;

  String get civicRank {
    if (points >= 350) return 'City Hero';
    if (points >= 150) return 'Civic Champion';
    if (points >= 50) return 'Road Guardian';
    return 'Scout';
  }

  String get nextRankName {
    if (points >= 350) return 'Max Rank';
    if (points >= 150) return 'City Hero';
    if (points >= 50) return 'Civic Champion';
    return 'Road Guardian';
  }

  int get nextRankThreshold {
    if (points >= 350) return 350;
    if (points >= 150) return 350;
    if (points >= 50) return 150;
    return 50;
  }

  double get rankProgress {
    if (points >= 350) return 1.0;
    if (points >= 150) return (points - 150) / 200.0;
    if (points >= 50) return (points - 50) / 100.0;
    return points / 50.0;
  }

  UserProfile copyWith({
    String? name,
    String? email,
    String? password,
    String? fcmToken,
    Uint8List? avatarBytes,
    DateTime? dateOfBirth,
    Uint8List? cnicImageBytes,
    bool? hasCnic,
    String? verificationStatus,
    List<StrikeRecord>? strikes,
    bool? isBanned,
    int? points,
  }) {
    return UserProfile(
      uid: uid,
      name: name ?? this.name,
      email: email ?? this.email,
      role: role,
      password: password ?? this.password,
      fcmToken: fcmToken ?? this.fcmToken,
      avatarBytes: avatarBytes ?? this.avatarBytes,
      dateOfBirth: dateOfBirth ?? this.dateOfBirth,
      cnicImageBytes: cnicImageBytes ?? this.cnicImageBytes,
      hasCnic: hasCnic ?? this.hasCnic,
      verificationStatus: verificationStatus ?? this.verificationStatus,
      strikes: strikes ?? this.strikes,
      isBanned: isBanned ?? this.isBanned,
      points: points ?? this.points,
    );
  }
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
    this.duplicateOf,
    this.breakdown = const {},
  });

  final double score;
  final String reasoning;
  final String suggestedAction;
  final int nearbyCount;
  final bool isDuplicate;
  final String? duplicateOf;
  final Map<String, double> breakdown;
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
    this.annotatedVideoUrl,
    this.localImageBytes,
    this.detections = const [],
    this.areaPercent = 0.0,
    this.depthScore = 0.0,
    this.severity = const SeverityInfo(label: 'Low', score: 0.0, confidence: 0.0, needsManualReview: true),
    this.priority = const PriorityInfo(score: 0.0, reasoning: 'Pending prioritization', suggestedAction: 'Inspect'),
    this.adminRemarks = '',
    this.isFlaggedFake = false,
    this.confirmedBy = const [],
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
  final String? annotatedVideoUrl;
  final Uint8List? localImageBytes;
  final List<DetectionBox> detections;
  final double areaPercent;
  final double depthScore;
  final SeverityInfo severity;
  final PriorityInfo priority;
  final String adminRemarks;
  final bool isFlaggedFake;
  final List<String> confirmedBy;

  bool get isLegit => !isFlaggedFake && status != 'Rejected';
  int get confirmationCount => confirmedBy.length;

  DamageReport copyWith({
    String? status,
    String? adminRemarks,
    SeverityInfo? severity,
    PriorityInfo? priority,
    double? areaPercent,
    double? depthScore,
    List<DetectionBox>? detections,
    bool? isFlaggedFake,
    List<String>? confirmedBy,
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
      annotatedVideoUrl: annotatedVideoUrl,
      localImageBytes: localImageBytes,
      detections: detections ?? this.detections,
      areaPercent: areaPercent ?? this.areaPercent,
      depthScore: depthScore ?? this.depthScore,
      severity: severity ?? this.severity,
      priority: priority ?? this.priority,
      adminRemarks: adminRemarks ?? this.adminRemarks,
      isFlaggedFake: isFlaggedFake ?? this.isFlaggedFake,
      confirmedBy: confirmedBy ?? this.confirmedBy,
    );
  }
}

class LeaderboardEntry {
  const LeaderboardEntry({
    required this.uid,
    required this.name,
    required this.points,
    required this.rank,
    required this.reportsCount,
    required this.resolvedCount,
  });

  final String uid;
  final String name;
  final int points;
  final String rank;
  final int reportsCount;
  final int resolvedCount;

  factory LeaderboardEntry.fromMap(Map<String, dynamic> m) => LeaderboardEntry(
        uid: (m['uid'] ?? '').toString(),
        name: (m['name'] ?? 'Citizen').toString(),
        points: ((m['points'] as num?) ?? 0).toInt(),
        rank: (m['rank'] ?? 'Scout').toString(),
        reportsCount: ((m['reportsCount'] as num?) ?? 0).toInt(),
        resolvedCount: ((m['resolvedCount'] as num?) ?? 0).toInt(),
      );
}

class SupportMessage {
  const SupportMessage({
    required this.id,
    required this.sender,
    required this.senderName,
    required this.text,
    required this.sentAt,
  });

  final String id;
  final String sender; // 'citizen' | 'admin'
  final String senderName;
  final String text;
  final DateTime sentAt;

  bool get isAdmin => sender == 'admin';

  factory SupportMessage.fromMap(Map<String, dynamic> m) => SupportMessage(
        id: (m['id'] ?? '').toString(),
        sender: (m['sender'] ?? 'citizen').toString(),
        senderName: (m['senderName'] ?? '').toString(),
        text: (m['text'] ?? '').toString(),
        sentAt: DateTime.tryParse((m['sentAt'] ?? '').toString()) ?? DateTime.now(),
      );
}

class SupportTicket {
  const SupportTicket({
    required this.id,
    required this.email,
    required this.category,
    required this.message,
    required this.status,
    required this.createdAt,
    this.adminReply = '',
    this.accountUid,
    this.accountName = '',
    this.accountIsBanned = false,
    this.accountStrikeCount = 0,
    this.messages = const [],
  });

  final String id;
  final String email;
  final String category;
  final String message;
  final String status;
  final DateTime createdAt;
  final String adminReply;
  final String? accountUid;
  final String accountName;
  final bool accountIsBanned;
  final int accountStrikeCount;
  final List<SupportMessage> messages;

  factory SupportTicket.fromMap(Map<String, dynamic> m) {
    final rawMsgs = ((m['messages'] as List?) ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(SupportMessage.fromMap)
        .toList();
    final created = DateTime.tryParse((m['createdAt'] ?? '').toString()) ?? DateTime.now();
    final initialMsg = (m['message'] ?? '').toString();
    final msgs = rawMsgs.isNotEmpty
        ? rawMsgs
        : [
            SupportMessage(
              id: 'init-${m['id']}',
              sender: 'citizen',
              senderName: (m['accountName'] ?? m['email'] ?? 'Citizen').toString(),
              text: initialMsg,
              sentAt: created,
            ),
          ];
    return SupportTicket(
      id: (m['id'] ?? '').toString(),
      email: (m['email'] ?? '').toString(),
      category: (m['category'] ?? 'other').toString(),
      message: initialMsg,
      status: (m['status'] ?? 'open').toString(),
      createdAt: created,
      adminReply: (m['adminReply'] ?? '').toString(),
      accountUid: m['accountUid']?.toString(),
      accountName: (m['accountName'] ?? '').toString(),
      accountIsBanned: (m['accountIsBanned'] as bool?) ?? false,
      accountStrikeCount: ((m['accountStrikeCount'] as num?) ?? 0).toInt(),
      messages: msgs,
    );
  }

  SupportTicket copyWith({
    String? status,
    String? adminReply,
    bool? accountIsBanned,
    List<SupportMessage>? messages,
  }) =>
      SupportTicket(
        id: id,
        email: email,
        category: category,
        message: message,
        status: status ?? this.status,
        createdAt: createdAt,
        adminReply: adminReply ?? this.adminReply,
        accountUid: accountUid,
        accountName: accountName,
        accountIsBanned: accountIsBanned ?? this.accountIsBanned,
        accountStrikeCount: accountStrikeCount,
        messages: messages ?? this.messages,
      );
}
