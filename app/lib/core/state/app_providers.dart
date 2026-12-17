import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/app_models.dart';
import '../network/api_client.dart';

const String _defaultAdminEmail = String.fromEnvironment(
  'DEFAULT_ADMIN_EMAIL',
  defaultValue: 'admin@gmail.com',
);
const String _defaultAdminPassword = String.fromEnvironment(
  'DEFAULT_ADMIN_PASSWORD',
  defaultValue: '12345678900900',
);

final themeModeProvider = StateProvider<ThemeMode>((ref) => ThemeMode.light);
final apiClientProvider = Provider<ApiClient>((ref) => ApiClient());
final onboardingDoneProvider = StateProvider<bool>((ref) => false);

class AccountsNotifier extends StateNotifier<List<UserProfile>> {
  AccountsNotifier()
      : super(const [
          UserProfile(
            uid: 'admin-default',
            name: 'Municipal Admin',
            email: _defaultAdminEmail,
            role: 'admin',
            password: _defaultAdminPassword,
            verificationStatus: 'approved',
          ),
        ]);

  (UserProfile?, String?) authenticate(String email, String password) {
    final normalized = email.trim().toLowerCase();
    final matches = state.where((u) => u.email.toLowerCase() == normalized);
    if (matches.isEmpty) {
      return (null, 'No account found for this email.');
    }
    final user = matches.first;
    if (user.password != password) {
      return (null, 'Incorrect email or password.');
    }
    if (user.isBanned) {
      return (null, 'Your account has been suspended due to repeated fake reports.');
    }
    return (user, null);
  }

  (UserProfile?, String?) registerCitizen({
    required String name,
    required String email,
    required String password,
    required DateTime dateOfBirth,
    required Uint8List cnicImageBytes,
  }) {
    final normalized = email.trim().toLowerCase();
    if (state.any((u) => u.email.toLowerCase() == normalized)) {
      return (null, 'An account with this email already exists.');
    }
    final user = UserProfile(
      uid: 'citizen-${DateTime.now().millisecondsSinceEpoch}',
      name: name.trim(),
      email: normalized,
      role: 'citizen',
      password: password,
      dateOfBirth: dateOfBirth,
      cnicImageBytes: cnicImageBytes,
      verificationStatus: 'pending',
    );
    state = [user, ...state];
    return (user, null);
  }

  void updateProfile(
    String uid, {
    String? name,
    String? email,
    Uint8List? avatarBytes,
  }) {
    state = [
      for (final u in state)
        if (u.uid == uid)
          u.copyWith(name: name, email: email, avatarBytes: avatarBytes)
        else
          u,
    ];
  }

  void setVerification(String uid, String status) {
    state = [
      for (final u in state)
        if (u.uid == uid) u.copyWith(verificationStatus: status) else u,
    ];
  }

  UserProfile? issueStrike(String uid, String reportId, String reason) {
    UserProfile? updated;
    state = [
      for (final u in state)
        if (u.uid == uid)
          () {
            final nextStrikes = [
              StrikeRecord(reportId: reportId, reason: reason, issuedAt: DateTime.now()),
              ...u.strikes,
            ];
            final banned = u.isBanned || nextStrikes.length >= 3;
            updated = u.copyWith(strikes: nextStrikes, isBanned: banned);
            return updated!;
          }()
        else
          u,
    ];
    return updated;
  }

  void setBanned(String uid, bool banned) {
    state = [
      for (final u in state)
        if (u.uid == uid) u.copyWith(isBanned: banned) else u,
    ];
  }
}

final accountsProvider = StateNotifierProvider<AccountsNotifier, List<UserProfile>>((ref) => AccountsNotifier());

final currentUserIdProvider = StateProvider<String?>((ref) => null);

final currentUserProvider = Provider<UserProfile?>((ref) {
  final uid = ref.watch(currentUserIdProvider);
  if (uid == null) return null;
  final accounts = ref.watch(accountsProvider);
  for (final u in accounts) {
    if (u.uid == uid) return u;
  }
  return null;
});

class ReportsNotifier extends StateNotifier<List<DamageReport>> {
  ReportsNotifier(this._api) : super(const []) {
    syncFromBackend();
    _pollTimer = Timer.periodic(const Duration(seconds: 3), (_) => syncFromBackend());
  }

  final ApiClient _api;
  Timer? _pollTimer;

  @override
  void dispose() {
    _pollTimer?.cancel();
    super.dispose();
  }

  Future<void> syncFromBackend() async {
    final raw = await _api.fetchLiveReports();
    if (raw.isEmpty || !mounted) return;
    final localBytesById = {
      for (final r in state)
        if (r.localImageBytes != null) r.id: r.localImageBytes,
    };
    final remoteReports = raw.map((m) {
      final sev = (m['severity'] as Map<String, dynamic>?) ?? const {};
      final pri = (m['priority'] as Map<String, dynamic>?) ?? const {};
      final dets = ((m['detections'] as List?) ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(DetectionBox.fromMap)
          .toList();
      final id = (m['id'] ?? '').toString();
      return DamageReport(
        id: id,
        userId: (m['userId'] ?? 'citizen-1').toString(),
        latitude: ((m['latitude'] as num?) ?? 33.6844).toDouble(),
        longitude: ((m['longitude'] as num?) ?? 73.0479).toDouble(),
        geohash: (m['geohash'] ?? '').toString(),
        roadType: (m['roadType'] ?? 'main road').toString(),
        status: (m['status'] ?? 'Analyzed').toString(),
        createdAt: DateTime.tryParse((m['createdAt'] ?? '').toString()) ?? DateTime.now(),
        imageUrl: _api.resolveUrl(m['imageUrl']?.toString()),
        annotatedImageUrl: _api.resolveUrl(m['annotatedImageUrl']?.toString()),
        depthImageUrl: _api.resolveUrl(m['depthImageUrl']?.toString()),
        reportPdfUrl: _api.resolveUrl(m['reportPdfUrl']?.toString()),
        localImageBytes: localBytesById[id],
        detections: dets,
        areaPercent: ((m['areaPercent'] as num?) ?? 0).toDouble(),
        depthScore: ((m['depthScore'] as num?) ?? 0).toDouble(),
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
        adminRemarks: (m['adminRemarks'] ?? '').toString(),
        isFlaggedFake: (m['isFlaggedFake'] as bool?) ?? false,
      );
    }).toList();

    final remoteIds = remoteReports.map((r) => r.id).toSet();
    final localOnly = state.where((r) => !remoteIds.contains(r.id)).toList();
    state = [...remoteReports, ...localOnly];
  }

  void addReport(DamageReport report) {
    state = [report, ...state.where((r) => r.id != report.id)];
  }

  void updateStatus(String reportId, String newStatus, String remarks) {
    state = [
      for (final r in state)
        if (r.id == reportId) r.copyWith(status: newStatus, adminRemarks: remarks) else r,
    ];
    _api.updateLiveReport(reportId, status: newStatus, adminRemarks: remarks);
  }

  void flagFake(String reportId, String reason) {
    state = [
      for (final r in state)
        if (r.id == reportId)
          r.copyWith(status: 'Rejected', adminRemarks: reason, isFlaggedFake: true)
        else
          r,
    ];
    _api.updateLiveReport(reportId, status: 'Rejected', adminRemarks: reason, isFlaggedFake: true);
  }
}

final reportsProvider = StateNotifierProvider<ReportsNotifier, List<DamageReport>>(
  (ref) => ReportsNotifier(ref.watch(apiClientProvider)),
);

class NotificationsNotifier extends StateNotifier<List<AppNotification>> {
  NotificationsNotifier() : super(const []);

  void push({
    required String userId,
    required String title,
    required String body,
    required String type,
    bool requiresPopup = false,
    String? actionRoute,
    String? actionLabel,
  }) {
    final item = AppNotification(
      id: 'ntf-${DateTime.now().microsecondsSinceEpoch}',
      userId: userId,
      title: title,
      body: body,
      type: type,
      createdAt: DateTime.now(),
      requiresPopup: requiresPopup,
      actionRoute: actionRoute,
      actionLabel: actionLabel,
    );
    state = [item, ...state];
  }

  void markRead(String id) {
    state = [
      for (final n in state)
        if (n.id == id) n.copyWith(isRead: true, requiresPopup: false) else n,
    ];
  }

  void dismissPopup(String id) {
    state = [
      for (final n in state)
        if (n.id == id) n.copyWith(requiresPopup: false, isRead: true) else n,
    ];
  }

  void markAllRead(String userId) {
    state = [
      for (final n in state)
        if (n.userId == userId) n.copyWith(isRead: true, requiresPopup: false) else n,
    ];
  }

  void remove(String id) {
    state = state.where((n) => n.id != id).toList();
  }

  void clearAll(String userId) {
    state = state.where((n) => n.userId != userId).toList();
  }
}

final appNotificationsProvider =
    StateNotifierProvider<NotificationsNotifier, List<AppNotification>>((ref) => NotificationsNotifier());
