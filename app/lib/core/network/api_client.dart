import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

String defaultApiBaseUrl() {
  const fromEnv = String.fromEnvironment('API_BASE_URL');
  if (fromEnv.isNotEmpty) return fromEnv;
  if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
    return 'http://10.0.2.2:8000';
  }
  return 'http://127.0.0.1:8000';
}

class ApiClient {
  ApiClient({String? baseUrl})
      : baseUrl = baseUrl ?? defaultApiBaseUrl(),
        dio = Dio(
          BaseOptions(
            baseUrl: baseUrl ?? defaultApiBaseUrl(),
            connectTimeout: const Duration(seconds: 8),
            receiveTimeout: const Duration(seconds: 90),
          ),
        );

  final String baseUrl;
  final Dio dio;

  String resolveUrl(String? pathOrUrl) {
    if (pathOrUrl == null || pathOrUrl.isEmpty) return '';
    if (pathOrUrl.startsWith('http://') || pathOrUrl.startsWith('https://')) return pathOrUrl;
    return '$baseUrl$pathOrUrl';
  }

  Future<bool> checkHealth() async {
    try {
      final res = await dio.get<Map<String, dynamic>>('/health');
      return res.statusCode == 200;
    } catch (_) {
      return false;
    }
  }

  Future<Map<String, dynamic>> analyzeUploadedPhoto({
    required Uint8List bytes,
    required String filename,
    required String roadType,
    required double latitude,
    required double longitude,
    String userId = 'citizen-1',
  }) async {
    final form = FormData.fromMap({
      'file': MultipartFile.fromBytes(bytes, filename: filename),
      'road_type': roadType,
      'latitude': latitude.toString(),
      'longitude': longitude.toString(),
      'user_id': userId,
    });
    final res = await dio.post<Map<String, dynamic>>('/analyze-upload', data: form);
    return res.data ?? <String, dynamic>{};
  }

  Future<Map<String, dynamic>> analyzeUploadedVideo({
    required Uint8List bytes,
    required String filename,
    required String roadType,
    required double latitude,
    required double longitude,
    String userId = 'citizen-1',
  }) async {
    final form = FormData.fromMap({
      'file': MultipartFile.fromBytes(bytes, filename: filename),
      'road_type': roadType,
      'latitude': latitude.toString(),
      'longitude': longitude.toString(),
      'user_id': userId,
    });
    final res = await dio.post<Map<String, dynamic>>(
      '/analyze-video',
      data: form,
      options: Options(receiveTimeout: const Duration(seconds: 180)),
    );
    return res.data ?? <String, dynamic>{};
  }

  Future<List<Map<String, dynamic>>> fetchLiveReports() async {
    try {
      final res = await dio.get<Map<String, dynamic>>('/live/reports');
      final list = (res.data?['reports'] as List?) ?? const [];
      return list.whereType<Map<String, dynamic>>().toList();
    } catch (_) {
      return const [];
    }
  }

  Future<void> updateLiveReport(
    String reportId, {
    String? status,
    String? adminRemarks,
    bool? isFlaggedFake,
  }) async {
    try {
      await dio.patch<Map<String, dynamic>>(
        '/live/reports/$reportId',
        data: {
          if (status != null) 'status': status,
          if (adminRemarks != null) 'adminRemarks': adminRemarks,
          if (isFlaggedFake != null) 'isFlaggedFake': isFlaggedFake,
        },
      );
    } catch (_) {}
  }

  Future<List<Map<String, dynamic>>> fetchLiveAccounts() async {
    try {
      final res = await dio.get<Map<String, dynamic>>('/live/accounts');
      final list = (res.data?['accounts'] as List?) ?? const [];
      return list.whereType<Map<String, dynamic>>().toList();
    } catch (_) {
      return const [];
    }
  }

  Future<void> upsertLiveAccount(Map<String, dynamic> data) async {
    try {
      await dio.post<Map<String, dynamic>>('/live/accounts', data: data);
    } catch (_) {}
  }

  Future<void> patchLiveAccount(String uid, Map<String, dynamic> data) async {
    try {
      await dio.patch<Map<String, dynamic>>('/live/accounts/$uid', data: data);
    } catch (_) {}
  }

  Future<List<Map<String, dynamic>>> fetchLiveNotifications() async {
    try {
      final res = await dio.get<Map<String, dynamic>>('/live/notifications');
      final list = (res.data?['notifications'] as List?) ?? const [];
      return list.whereType<Map<String, dynamic>>().toList();
    } catch (_) {
      return const [];
    }
  }

  Future<void> createLiveNotification(Map<String, dynamic> data) async {
    try {
      await dio.post<Map<String, dynamic>>('/live/notifications', data: data);
    } catch (_) {}
  }

  Future<void> patchLiveNotification(String id, Map<String, dynamic> data) async {
    try {
      await dio.patch<Map<String, dynamic>>('/live/notifications/$id', data: data);
    } catch (_) {}
  }

  Future<void> deleteLiveNotification(String id) async {
    try {
      await dio.delete<Map<String, dynamic>>('/live/notifications/$id');
    } catch (_) {}
  }

  Future<void> markAllLiveNotificationsRead(String userId) async {
    try {
      await dio.post<Map<String, dynamic>>('/live/notifications/user/$userId/read-all');
    } catch (_) {}
  }

  Future<void> clearLiveNotificationsForUser(String userId) async {
    try {
      await dio.delete<Map<String, dynamic>>('/live/notifications/user/$userId');
    } catch (_) {}
  }
}
