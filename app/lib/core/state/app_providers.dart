import 'dart:convert';
import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/app_models.dart';
import '../network/api_client.dart';
import '../network/live_socket.dart';

const String _prefDarkMode = 'pithole_dark_mode';
const String _prefOnboardingDone = 'pithole_onboarding_done';
const String _prefReduceTransparency = 'pithole_reduce_transparency';
const String _prefApiBaseUrl = 'pithole_api_base_url';
const String _prefSessionToken = 'pithole_session_token';
const String _prefSessionUid = 'pithole_session_uid';
const String _prefSessionUserJson = 'pithole_session_user_json';

final preloadedPrefsProvider = Provider<SharedPreferences?>((ref) => null);

Future<void> savePersistedSession({
  required String token,
  required String uid,
  required Map<String, dynamic> userMap,
}) async {
  try {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_prefSessionToken, token);
    await prefs.setString(_prefSessionUid, uid);
    // Store lightweight user snapshot (without bulky base64 images) for instant startup restore.
    final slim = Map<String, dynamic>.from(userMap)
      ..remove('cnicBase64')
      ..remove('avatarBase64');
    await prefs.setString(_prefSessionUserJson, jsonEncode(slim));
  } catch (_) {}
}

Future<void> clearPersistedSession() async {
  try {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_prefSessionToken);
    await prefs.remove(_prefSessionUid);
    await prefs.remove(_prefSessionUserJson);
  } catch (_) {}
}

class ApiBaseUrlNotifier extends StateNotifier<String> {
  ApiBaseUrlNotifier() : super(defaultApiBaseUrl()) {
    _load();
  }

  Future<void> _load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (!mounted) return;
      final saved = prefs.getString(_prefApiBaseUrl)?.trim();
      if (saved != null && saved.isNotEmpty) state = saved;
    } catch (_) {}
    await syncFromFirebase();
  }

  /// Auto-discover live backend URL published by Colab/server to Firestore `app_config/server`.
  Future<String?> syncFromFirebase() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return null;
    try {
      if (Firebase.apps.isEmpty) return null;
      final snap = await FirebaseFirestore.instance
          .collection('app_config')
          .doc('server')
          .get()
          .timeout(const Duration(seconds: 4));
      final url = (snap.data()?['apiBaseUrl'] ?? '').toString().trim().replaceAll(RegExp(r'/+$'), '');
      if (url.startsWith('http://') || url.startsWith('https://')) {
        if (!mounted) return url;
        state = url;
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString(_prefApiBaseUrl, url);
        return url;
      }
    } catch (e) {
      debugPrint('Firebase server discovery skipped: $e');
    }
    return null;
  }

  Future<void> setUrl(String rawUrl) async {
    final cleaned = rawUrl.trim().replaceAll(RegExp(r'/+$'), '');
    if (cleaned.isEmpty) return;
    state = cleaned;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_prefApiBaseUrl, cleaned);
    } catch (_) {}
  }

  Future<void> reset() async {
    state = defaultApiBaseUrl();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_prefApiBaseUrl);
    } catch (_) {}
  }
}

class PersistedBoolNotifier extends StateNotifier<bool> {
  PersistedBoolNotifier(this._key, {bool initial = false}) : super(initial) {
    _load();
  }

  final String _key;

  Future<void> _load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (!mounted) return;
      final saved = prefs.getBool(_key);
      if (saved != null) state = saved;
    } catch (_) {}
  }

  Future<void> set(bool value) async {
    state = value;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_key, value);
    } catch (_) {}
  }
}

class ThemeModeNotifier extends StateNotifier<ThemeMode> {
  ThemeModeNotifier() : super(ThemeMode.light) {
    _load();
  }

  Future<void> _load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (!mounted) return;
      final dark = prefs.getBool(_prefDarkMode);
      if (dark != null) state = dark ? ThemeMode.dark : ThemeMode.light;
    } catch (_) {}
  }

  Future<void> setDark(bool dark) async {
    state = dark ? ThemeMode.dark : ThemeMode.light;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_prefDarkMode, dark);
    } catch (_) {}
  }
}

final themeModeProvider = StateNotifierProvider<ThemeModeNotifier, ThemeMode>((ref) => ThemeModeNotifier());
final onboardingDoneProvider = StateNotifierProvider<PersistedBoolNotifier, bool>((ref) {
  final prefs = ref.watch(preloadedPrefsProvider);
  return PersistedBoolNotifier(_prefOnboardingDone, initial: prefs?.getBool(_prefOnboardingDone) ?? false);
});
final reduceTransparencyProvider = StateNotifierProvider<PersistedBoolNotifier, bool>((ref) {
  final prefs = ref.watch(preloadedPrefsProvider);
  return PersistedBoolNotifier(_prefReduceTransparency, initial: prefs?.getBool(_prefReduceTransparency) ?? false);
});

final apiBaseUrlProvider = StateNotifierProvider<ApiBaseUrlNotifier, String>((ref) => ApiBaseUrlNotifier());
final apiClientProvider = Provider<ApiClient>((ref) {
  final prefs = ref.watch(preloadedPrefsProvider);
  final client = ApiClient(baseUrl: ref.watch(apiBaseUrlProvider));
  final savedToken = prefs?.getString(_prefSessionToken);
  if (savedToken != null && savedToken.isNotEmpty) {
    client.sessionToken = savedToken;
  }
  return client;
});
final connectionStatusProvider = StateProvider<LiveConnectionState>((ref) => LiveConnectionState.connecting);
final sessionRevokedNoticeProvider = StateProvider<String?>((ref) => null);

Uint8List? _safeBase64Decode(String? b64) {
  if (b64 == null || b64.isEmpty) return null;
  try {
    return base64Decode(b64);
  } catch (e) {
    debugPrint('Corrupt base64 image ignored: $e');
    return null;
  }
}

class AccountsNotifier extends StateNotifier<List<UserProfile>> {
  AccountsNotifier([this._api, List<UserProfile>? seed]) : super(seed ?? const []);

  final ApiClient? _api;

  UserProfile _fromJson(Map<String, dynamic> m) {
    final strikesRaw = (m['strikes'] as List?) ?? const [];
    final strikes = strikesRaw.whereType<Map<String, dynamic>>().map((s) {
      return StrikeRecord(
        reportId: (s['reportId'] ?? '').toString(),
        reason: (s['reason'] ?? '').toString(),
        issuedAt: DateTime.tryParse((s['issuedAt'] ?? '').toString()) ?? DateTime.now(),
      );
    }).toList();
    final cnicBytes = _safeBase64Decode(m['cnicBase64'] as String?);
    return UserProfile(
      uid: (m['uid'] ?? '').toString(),
      name: (m['name'] ?? 'User').toString(),
      email: (m['email'] ?? '').toString(),
      role: (m['role'] ?? 'citizen').toString(),
      dateOfBirth: DateTime.tryParse((m['dateOfBirth'] ?? '').toString()),
      cnicImageBytes: cnicBytes,
      hasCnic: (m['hasCnic'] as bool?) ?? (cnicBytes != null),
      avatarBytes: _safeBase64Decode(m['avatarBase64'] as String?),
      verificationStatus: (m['verificationStatus'] ?? 'pending').toString(),
      strikes: strikes,
      isBanned: (m['isBanned'] as bool?) ?? false,
      points: ((m['points'] as num?) ?? 0).toInt(),
    );
  }

  void applyRemote(List<Map<String, dynamic>> raw) {
    if (!mounted) return;
    final cnicById = {
      for (final u in state)
        if (u.cnicImageBytes != null) u.uid: u.cnicImageBytes,
    };
    final remote = raw.map(_fromJson).where((u) => u.uid.isNotEmpty).map((u) {
      final cachedCnic = cnicById[u.uid];
      return cachedCnic != null && u.cnicImageBytes == null ? u.copyWith(cnicImageBytes: cachedCnic) : u;
    }).toList();
    final remoteIds = remote.map((u) => u.uid).toSet();
    final localOnly = state.where((u) => !remoteIds.contains(u.uid)).toList();
    state = [...remote, ...localOnly];
  }

  Future<void> syncFromBackend() async {
    final api = _api;
    if (api == null) return;
    final raw = await api.fetchLiveAccounts();
    if (raw != null) applyRemote(raw);
  }

  /// Server-verified login (no plaintext passwords stored or shipped in the client).
  Future<(UserProfile?, String?)> loginWithServer(String email, String password) async {
    final api = _api;
    if (api == null) {
      return authenticate(email, password);
    }
    try {
      final data = await api.loginLive(email: email, password: password);
      final token = data['token']?.toString();
      final userMap = data['user'] as Map<String, dynamic>?;
      if (token == null || userMap == null) {
        return (null, 'Invalid server login response.');
      }
      api.sessionToken = token;
      final user = _fromJson(userMap);
      state = [user, ...state.where((u) => u.uid != user.uid)];
      await savePersistedSession(token: token, uid: user.uid, userMap: userMap);
      return (user, null);
    } on ApiException catch (e) {
      return (null, e.message);
    }
  }

  /// Server-backed citizen registration with CNIC + DOB.
  Future<(UserProfile?, String?)> registerWithServer({
    required String name,
    required String email,
    required String password,
    required DateTime dateOfBirth,
    required Uint8List cnicImageBytes,
  }) async {
    final api = _api;
    if (api == null) {
      return registerCitizen(
        name: name,
        email: email,
        password: password,
        dateOfBirth: dateOfBirth,
        cnicImageBytes: cnicImageBytes,
      );
    }
    try {
      final data = await api.registerLive(
        name: name,
        email: email,
        password: password,
        dateOfBirth: dateOfBirth,
        cnicBase64: base64Encode(cnicImageBytes),
      );
      final token = data['token']?.toString();
      final userMap = data['user'] as Map<String, dynamic>?;
      if (token == null || userMap == null) {
        return (null, 'Invalid server registration response.');
      }
      api.sessionToken = token;
      final user = _fromJson(userMap).copyWith(cnicImageBytes: cnicImageBytes, hasCnic: true);
      state = [user, ...state.where((u) => u.uid != user.uid)];
      await savePersistedSession(token: token, uid: user.uid, userMap: userMap);
      return (user, null);
    } on ApiException catch (e) {
      return (null, e.message);
    }
  }

  Future<Uint8List?> fetchCnicBytes(String uid) async {
    final existing = state.where((u) => u.uid == uid).firstOrNull?.cnicImageBytes;
    if (existing != null) return existing;
    final api = _api;
    if (api == null) return null;
    final b64 = await api.fetchAccountCnicBase64(uid);
    final bytes = _safeBase64Decode(b64);
    if (bytes != null) {
      state = [
        for (final u in state)
          if (u.uid == uid) u.copyWith(cnicImageBytes: bytes, hasCnic: true) else u,
      ];
    }
    return bytes;
  }

  /// Local-only methods retained for isolated unit tests (no hardcoded admin credentials).
  (UserProfile?, String?) authenticate(String email, String password) {
    final normalized = email.trim().toLowerCase();
    final matches = state.where((u) => u.email.toLowerCase() == normalized);
    if (matches.isEmpty) return (null, 'No account found for this email.');
    final user = matches.first;
    if (user.password != password) return (null, 'Incorrect email or password.');
    if (user.isBanned) return (null, 'Your account has been suspended due to repeated fake reports.');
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
      hasCnic: true,
      verificationStatus: 'pending',
    );
    state = [user, ...state];
    return (user, null);
  }

  Future<void> updateProfile(
    String uid, {
    String? name,
    String? email,
    Uint8List? avatarBytes,
  }) async {
    final api = _api;
    if (api != null) {
      await api.patchLiveAccount(uid, {
        if (name != null) 'name': name,
        if (email != null) 'email': email,
        if (avatarBytes != null) 'avatarBase64': base64Encode(avatarBytes),
      });
    }
    state = [
      for (final u in state)
        if (u.uid == uid) u.copyWith(name: name, email: email, avatarBytes: avatarBytes) else u,
    ];
  }

  Future<void> setVerification(String uid, String status) async {
    final api = _api;
    if (api != null) {
      await api.patchLiveAccount(uid, {'verificationStatus': status});
    }
    state = [
      for (final u in state)
        if (u.uid == uid) u.copyWith(verificationStatus: status) else u,
    ];
  }

  Future<UserProfile?> issueStrike(String uid, String reportId, String reason) async {
    final existing = state.where((u) => u.uid == uid).firstOrNull;
    if (existing == null) return null;
    final nextStrikes = [
      StrikeRecord(reportId: reportId, reason: reason, issuedAt: DateTime.now()),
      ...existing.strikes,
    ];
    final banned = existing.isBanned || nextStrikes.length >= 3;
    final updated = existing.copyWith(strikes: nextStrikes, isBanned: banned);

    final api = _api;
    if (api != null) {
      await api.patchLiveAccount(uid, {
        'isBanned': banned,
        'strikes': nextStrikes
            .map((s) => {'reportId': s.reportId, 'reason': s.reason, 'issuedAt': s.issuedAt.toIso8601String()})
            .toList(),
      });
    }
    state = [
      for (final u in state)
        if (u.uid == uid) updated else u,
    ];
    return updated;
  }

  Future<void> setBanned(String uid, bool banned) async {
    final api = _api;
    if (api != null) {
      await api.patchLiveAccount(uid, {'isBanned': banned});
    }
    state = [
      for (final u in state)
        if (u.uid == uid) u.copyWith(isBanned: banned) else u,
    ];
  }
}

final accountsProvider = StateNotifierProvider<AccountsNotifier, List<UserProfile>>((ref) {
  final api = ref.watch(apiClientProvider);
  final prefs = ref.watch(preloadedPrefsProvider);
  List<UserProfile>? seed;
  final rawUser = prefs?.getString(_prefSessionUserJson);
  if (rawUser != null && rawUser.isNotEmpty) {
    try {
      final decoded = jsonDecode(rawUser);
      if (decoded is Map<String, dynamic>) {
        final tmp = AccountsNotifier();
        seed = [tmp._fromJson(decoded)];
      }
    } catch (_) {}
  }
  return AccountsNotifier(api, seed);
});

final currentUserIdProvider = StateProvider<String?>((ref) {
  final prefs = ref.watch(preloadedPrefsProvider);
  final uid = prefs?.getString(_prefSessionUid);
  return (uid != null && uid.isNotEmpty) ? uid : null;
});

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
      final bdRaw = (pri['breakdown'] as Map<String, dynamic>?) ?? const {};
      final breakdown = <String, double>{
        for (final entry in bdRaw.entries)
          if (entry.value is num) entry.key: (entry.value as num).toDouble(),
      };
      final dets = ((m['detections'] as List?) ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(DetectionBox.fromMap)
          .toList();
      final id = (m['id'] ?? '').toString();
      final imageUrl = _api.resolveUrl(m['imageUrl']?.toString());
      return DamageReport(
        id: id,
        userId: (m['userId'] ?? 'citizen-1').toString(),
        latitude: ((m['latitude'] as num?) ?? 33.6844).toDouble(),
        longitude: ((m['longitude'] as num?) ?? 73.0479).toDouble(),
        geohash: (m['geohash'] ?? '').toString(),
        roadType: (m['roadType'] ?? 'main road').toString(),
        status: (m['status'] ?? 'Analyzed').toString(),
        createdAt: DateTime.tryParse((m['createdAt'] ?? '').toString()) ?? DateTime.now(),
        imageUrl: imageUrl,
        annotatedImageUrl: _api.resolveUrl(m['annotatedImageUrl']?.toString()),
        depthImageUrl: _api.resolveUrl(m['depthImageUrl']?.toString()),
        reportPdfUrl: _api.resolveUrl(m['reportPdfUrl']?.toString()),
        annotatedVideoUrl: _api.resolveUrl(m['annotatedVideoUrl']?.toString()),
        // Release raw local bytes once server URL is available to avoid RAM bloat.
        localImageBytes: imageUrl.isNotEmpty ? null : localBytesById[id],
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
          isDuplicate: (pri['isDuplicate'] as bool?) ?? false,
          duplicateOf: pri['duplicateOf']?.toString(),
          breakdown: breakdown,
        ),
        adminRemarks: (m['adminRemarks'] ?? '').toString(),
        isFlaggedFake: (m['isFlaggedFake'] as bool?) ?? false,
        confirmedBy: ((m['confirmedBy'] as List?) ?? const []).map((e) => e.toString()).toList(),
      );
    }).toList();

    final remoteIds = remoteReports.map((r) => r.id).toSet();
    final localOnly = state.where((r) => !remoteIds.contains(r.id)).toList();
    state = [...remoteReports, ...localOnly];
  }

  Future<void> syncFromBackend() async {
    final raw = await _api.fetchLiveReports();
    if (raw != null) applyRemote(raw);
  }

  void addReport(DamageReport report) {
    state = [report, ...state.where((r) => r.id != report.id)];
  }

  Future<void> updateStatus(String reportId, String newStatus, String remarks) async {
    await _api.updateLiveReport(reportId, status: newStatus, adminRemarks: remarks);
    state = [
      for (final r in state)
        if (r.id == reportId) r.copyWith(status: newStatus, adminRemarks: remarks) else r,
    ];
  }

  Future<void> flagFake(String reportId, String reason) async {
    await _api.updateLiveReport(reportId, status: 'Rejected', adminRemarks: reason, isFlaggedFake: true);
    state = [
      for (final r in state)
        if (r.id == reportId) r.copyWith(status: 'Rejected', adminRemarks: reason, isFlaggedFake: true) else r,
    ];
  }

  Future<int> confirmDamage(String reportId, String uid) async {
    final res = await _api.confirmLiveReport(reportId);
    final added = (res['added'] as bool?) ?? false;
    final pts = ((res['pointsAwarded'] as num?) ?? 0).toInt();
    if (added) {
      state = [
        for (final r in state)
          if (r.id == reportId && !r.confirmedBy.contains(uid))
            r.copyWith(confirmedBy: [...r.confirmedBy, uid])
          else
            r,
      ];
    }
    return pts;
  }
}

class SupportTicketsNotifier extends StateNotifier<List<SupportTicket>> {
  SupportTicketsNotifier(this._api) : super(const []);

  final ApiClient _api;

  void applyRemote(List<Map<String, dynamic>> raw) {
    if (!mounted) return;
    state = raw.map(SupportTicket.fromMap).where((t) => t.id.isNotEmpty).toList();
  }

  Future<void> syncFromBackend() async {
    final raw = await _api.fetchSupportTickets();
    if (raw != null && mounted) {
      applyRemote(raw);
    }
  }

  Future<SupportTicket> sendMessage(String ticketId, String text, {String? email}) async {
    final raw = await _api.sendSupportMessage(ticketId, text, email: email);
    final updated = SupportTicket.fromMap(raw);
    state = [
      for (final t in state)
        if (t.id == ticketId) updated else t,
      if (!state.any((t) => t.id == ticketId)) updated,
    ];
    return updated;
  }

  Future<void> resolveTicket(
    String ticketId, {
    required String status,
    String adminReply = '',
    bool unbanAccount = false,
  }) async {
    await _api.patchSupportTicket(
      ticketId,
      status: status,
      adminReply: adminReply,
      unbanAccount: unbanAccount,
    );
    state = [
      for (final t in state)
        if (t.id == ticketId)
          t.copyWith(
            status: status,
            adminReply: adminReply.isNotEmpty ? adminReply : t.adminReply,
            accountIsBanned: unbanAccount ? false : t.accountIsBanned,
          )
        else
          t,
    ];
  }
}

final supportTicketsProvider = StateNotifierProvider<SupportTicketsNotifier, List<SupportTicket>>(
  (ref) => SupportTicketsNotifier(ref.watch(apiClientProvider)),
);

final leaderboardProvider = FutureProvider<List<LeaderboardEntry>>((ref) async {
  // Re-fetch when accounts or reports update
  ref.watch(accountsProvider);
  final raw = await ref.read(apiClientProvider).fetchLeaderboard();
  return raw.map(LeaderboardEntry.fromMap).toList();
});

final reportsProvider = StateNotifierProvider<ReportsNotifier, List<DamageReport>>(
  (ref) => ReportsNotifier(ref.watch(apiClientProvider)),
);

class NotificationsNotifier extends StateNotifier<List<AppNotification>> {
  NotificationsNotifier([this._api]) : super(const []);

  final ApiClient? _api;
  int _seq = 0;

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
    final raw = await api.fetchLiveNotifications();
    // Only overwrite local state on successful fetch; never wipe on network failure.
    if (raw != null) applyRemote(raw);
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
    _seq++;
    final item = AppNotification(
      id: 'ntf-${DateTime.now().microsecondsSinceEpoch}-$_seq',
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
    onStatusChanged: (s) => ref.read(connectionStatusProvider.notifier).state = s,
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
      if (type == 'snapshot' || type == 'tickets') {
        final list = (msg['tickets'] as List?)?.whereType<Map<String, dynamic>>().toList();
        if (list != null) ref.read(supportTicketsProvider.notifier).applyRemote(list);
      }
      if (type == 'session_revoked') {
        final revokedUid = (msg['uid'] ?? '').toString();
        final activeToken = (msg['activeToken'] ?? '').toString();
        final currentUid = ref.read(currentUserIdProvider);
        if (currentUid != null && currentUid == revokedUid && api.sessionToken != activeToken) {
          api.sessionToken = null;
          clearPersistedSession();
          ref.read(sessionRevokedNoticeProvider.notifier).state = activeToken.isNotEmpty
              ? 'You were signed out because your account was logged in on another device.'
              : 'Your session ended because you signed out on another device.';
          ref.read(currentUserIdProvider.notifier).state = null;
        }
      }
    },
  );
  client.start();
  ref.onDispose(client.dispose);
  return client;
});
