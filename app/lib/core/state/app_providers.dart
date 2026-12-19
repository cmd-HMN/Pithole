import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/app_models.dart';
import '../network/api_client.dart';
import '../network/live_socket.dart';

const String _defaultAdminEmail = String.fromEnvironment(
  'DEFAULT_ADMIN_EMAIL',
  defaultValue: 'admin@gmail.com',
);
const String _defaultAdminPassword = String.fromEnvironment(
  'DEFAULT_ADMIN_PASSWORD',
  defaultValue: '12345678900900',
);

const UserProfile _defaultAdminUser = UserProfile(
  uid: 'admin-default',
  name: 'Municipal Admin',
  email: _defaultAdminEmail,
  role: 'admin',
  password: _defaultAdminPassword,
  verificationStatus: 'approved',
);

final themeModeProvider = StateProvider<ThemeMode>((ref) => ThemeMode.light);
final apiClientProvider = Provider<ApiClient>((ref) => ApiClient());
final onboardingDoneProvider = StateProvider<bool>((ref) => false);

class AccountsNotifier extends StateNotifier<List<UserProfile>> {
  AccountsNotifier([this._api]) : super(const [_defaultAdminUser]);

  final ApiClient? _api;

  Map<String, dynamic> _toJson(UserProfile u) => {
        'uid': u.uid,
        'name': u.name,
        'email': u.email,
        'role': u.role,
        'password': u.password,
        'dateOfBirth': u.dateOfBirth?.toIso8601String(),
        'cnicBase64': u.cnicImageBytes != null ? base64Encode(u.cnicImageBytes!) : null,
        'avatarBase64': u.avatarBytes != null ? base64Encode(u.avatarBytes!) : null,
        'verificationStatus': u.verificationStatus,
        'isBanned': u.isBanned,
        'strikes': u.strikes
            .map((s) => {'reportId': s.reportId, 'reason': s.reason, 'issuedAt': s.issuedAt.toIso8601String()})
            .toList(),
      };

  UserProfile _fromJson(Map<String, dynamic> m) {
    final cnicB64 = m['cnicBase64'] as String?;
    final avatarB64 = m['avatarBase64'] as String?;
    final strikesRaw = (m['strikes'] as List?) ?? const [];
    final strikes = strikesRaw.whereType<Map<String, dynamic>>().map((s) {
      return StrikeRecord(
        reportId: (s['reportId'] ?? '').toString(),
        reason: (s['reason'] ?? '').toString(),
        issuedAt: DateTime.tryParse((s['issuedAt'] ?? '').toString()) ?? DateTime.now(),
      );
    }).toList();
    return UserProfile(
      uid: (m['uid'] ?? '').toString(),
      name: (m['name'] ?? 'User').toString(),
      email: (m['email'] ?? '').toString(),
      role: (m['role'] ?? 'citizen').toString(),
      password: (m['password'] ?? '').toString(),
      dateOfBirth: DateTime.tryParse((m['dateOfBirth'] ?? '').toString()),
      cnicImageBytes: (cnicB64 != null && cnicB64.isNotEmpty) ? base64Decode(cnicB64) : null,
      avatarBytes: (avatarB64 != null && avatarB64.isNotEmpty) ? base64Decode(avatarB64) : null,
      verificationStatus: (m['verificationStatus'] ?? 'pending').toString(),
      strikes: strikes,
      isBanned: (m['isBanned'] as bool?) ?? false,
    );
  }

  void applyRemote(List<Map<String, dynamic>> raw) {
    if (!mounted || raw.isEmpty) return;
    final remote = raw.map(_fromJson).where((u) => u.uid.isNotEmpty).toList();
    final remoteIds = remote.map((u) => u.uid).toSet();
    final hasAdmin = remoteIds.contains(_defaultAdminUser.uid);
    final localOnly = state.where((u) => !remoteIds.contains(u.uid) && u.uid != _defaultAdminUser.uid).toList();
    state = [
      if (!hasAdmin) _defaultAdminUser,
      ...remote,
      ...localOnly,
    ];
  }

  Future<void> syncFromBackend() async {
    final api = _api;
    if (api == null) return;
    applyRemote(await api.fetchLiveAccounts());
  }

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
    _api?.upsertLiveAccount(_toJson(user));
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
    _api?.patchLiveAccount(uid, {
      if (name != null) 'name': name,
      if (email != null) 'email': email,
      if (avatarBytes != null) 'avatarBase64': base64Encode(avatarBytes),
    });
  }

  void setVerification(String uid, String status) {
    state = [
      for (final u in state)
        if (u.uid == uid) u.copyWith(verificationStatus: status) else u,
    ];
    _api?.patchLiveAccount(uid, {'verificationStatus': status});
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
    if (updated != null) {
      _api?.patchLiveAccount(uid, {
        'isBanned': updated!.isBanned,
        'strikes': updated!.strikes
            .map((s) => {'reportId': s.reportId, 'reason': s.reason, 'issuedAt': s.issuedAt.toIso8601String()})
            .toList(),
      });
    }
    return updated;
  }

  void setBanned(String uid, bool banned) {
    state = [
      for (final u in state)
        if (u.uid == uid) u.copyWith(isBanned: banned) else u,
    ];
    _api?.patchLiveAccount(uid, {'isBanned': banned});
  }
}

final accountsProvider = StateNotifierProvider<AccountsNotifier, List<UserProfile>>(
  (ref) => AccountsNotifier(ref.watch(apiClientProvider)),
);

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
  ReportsNotifier(this._api) : super(const []);

  final ApiClient _api;

  void applyRemote(List<Map<String, dynamic>> raw) {
    if (!mounted) return;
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
        annotatedVideoUrl: _api.resolveUrl(m['annotatedVideoUrl']?.toString()),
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

  Future<void> syncFromBackend() async {
    applyRemote(await _api.fetchLiveReports());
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
  NotificationsNotifier([this._api]) : super(const []);

  final ApiClient? _api;

  void applyRemote(List<Map<String, dynamic>> raw) {
    if (!mounted) return;
    final remote = raw.map((m) {
      return AppNotification(
        id: (m['id'] ?? '').toString(),
        userId: (m['userId'] ?? '').toString(),
        title: (m['title'] ?? '').toString(),
        body: (m['body'] ?? '').toString(),
        type: (m['type'] ?? 'report_analyzed').toString(),
        createdAt: DateTime.tryParse((m['createdAt'] ?? '').toString()) ?? DateTime.now(),
        isRead: (m['isRead'] as bool?) ?? false,
        requiresPopup: (m['requiresPopup'] as bool?) ?? false,
        actionRoute: m['actionRoute']?.toString(),
        actionLabel: m['actionLabel']?.toString(),
      );
    }).where((n) => n.id.isNotEmpty).toList();
    state = remote;
  }

  Future<void> syncFromBackend() async {
    final api = _api;
    if (api == null) return;
    applyRemote(await api.fetchLiveNotifications());
  }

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
    _api?.createLiveNotification({
      'id': item.id,
      'userId': item.userId,
      'title': item.title,
      'body': item.body,
      'type': item.type,
      'createdAt': item.createdAt.toIso8601String(),
      'isRead': item.isRead,
      'requiresPopup': item.requiresPopup,
      'actionRoute': item.actionRoute,
      'actionLabel': item.actionLabel,
    });
  }

  void markRead(String id) {
    state = [
      for (final n in state)
        if (n.id == id) n.copyWith(isRead: true, requiresPopup: false) else n,
    ];
    _api?.patchLiveNotification(id, {'isRead': true, 'requiresPopup': false});
  }

  void dismissPopup(String id) {
    state = [
      for (final n in state)
        if (n.id == id) n.copyWith(requiresPopup: false, isRead: true) else n,
    ];
    _api?.patchLiveNotification(id, {'isRead': true, 'requiresPopup': false});
  }

  void markAllRead(String userId) {
    state = [
      for (final n in state)
        if (n.userId == userId) n.copyWith(isRead: true, requiresPopup: false) else n,
    ];
    _api?.markAllLiveNotificationsRead(userId);
  }

  void remove(String id) {
    state = state.where((n) => n.id != id).toList();
    _api?.deleteLiveNotification(id);
  }

  void clearAll(String userId) {
    state = state.where((n) => n.userId != userId).toList();
    _api?.clearLiveNotificationsForUser(userId);
  }
}

final appNotificationsProvider = StateNotifierProvider<NotificationsNotifier, List<AppNotification>>(
  (ref) => NotificationsNotifier(ref.watch(apiClientProvider)),
);

final liveSocketProvider = Provider<LiveSocketClient>((ref) {
  final api = ref.watch(apiClientProvider);
  final client = LiveSocketClient(
    baseUrl: api.baseUrl,
    onMessage: (msg) {
      final type = (msg['type'] ?? '').toString();
      if (type == 'snapshot' || type == 'reports') {
        final list = (msg['reports'] as List?)?.whereType<Map<String, dynamic>>().toList();
        if (list != null) ref.read(reportsProvider.notifier).applyRemote(list);
      }
      if (type == 'snapshot' || type == 'accounts') {
        final list = (msg['accounts'] as List?)?.whereType<Map<String, dynamic>>().toList();
        if (list != null) ref.read(accountsProvider.notifier).applyRemote(list);
      }
      if (type == 'snapshot' || type == 'notifications') {
        final list = (msg['notifications'] as List?)?.whereType<Map<String, dynamic>>().toList();
        if (list != null) ref.read(appNotificationsProvider.notifier).applyRemote(list);
      }
    },
  );
  client.start();
  ref.onDispose(client.dispose);
  return client;
});
