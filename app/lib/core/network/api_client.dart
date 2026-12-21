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

class ApiException implements Exception {
  ApiException(this.message, {this.statusCode});
  final String message;
  final int? statusCode;

  @override
  String toString() => message;
}

class ApiClient {
  ApiClient({String? baseUrl})
      : baseUrl = baseUrl ?? defaultApiBaseUrl(),
        dio = Dio(
          BaseOptions(
            baseUrl: baseUrl ?? defaultApiBaseUrl(),
            connectTimeout: const Duration(seconds: 8),
            sendTimeout: const Duration(seconds: 30),
            receiveTimeout: const Duration(seconds: 90),
          ),
        ) {
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          final tok = sessionToken;
          if (tok != null && tok.isNotEmpty) {
            options.headers['X-Session-Token'] = tok;
          }
          handler.next(options);
        },
      ),
    );
  }

  final String baseUrl;
  final Dio dio;
  String? sessionToken;

  String resolveUrl(String? pathOrUrl) {
    if (pathOrUrl == null || pathOrUrl.isEmpty) return '';
    if (pathOrUrl.startsWith('http://') || pathOrUrl.startsWith('https://')) return pathOrUrl;
    return '$baseUrl$pathOrUrl';
  }

  ApiException _mapDioError(DioException e, String fallback) {
    final data = e.response?.data;
    if (data is Map<String, dynamic> && data['detail'] != null) {
      return ApiException(data['detail'].toString(), statusCode: e.response?.statusCode);
    }
    if (e.type == DioExceptionType.connectionTimeout ||
        e.type == DioExceptionType.receiveTimeout ||
        e.type == DioExceptionType.sendTimeout) {
      return ApiException('Request timed out. Please try again.');
    }
    if (e.type == DioExceptionType.connectionError) {
      return ApiException('Unable to reach the server. Check your connection.');
    }
    return ApiException(fallback, statusCode: e.response?.statusCode);
  }

  Future<bool> checkHealth() async {
    try {
      final res = await dio.get<Map<String, dynamic>>('/health');
      return res.statusCode == 200;
    } catch (_) {
      return false;
    }
  }

  // --- Server-Side Live Auth ---
  Future<Map<String, dynamic>> loginLive({required String email, required String password}) async {
    try {
      final res = await dio.post<Map<String, dynamic>>(
        '/live/auth/login',
        data: {'email': email.trim(), 'password': password},
      );
      return res.data ?? <String, dynamic>{};
    } on DioException catch (e) {
      throw _mapDioError(e, 'Sign in failed.');
    }
  }

  Future<Map<String, dynamic>> registerLive({
    required String name,
    required String email,
    required String password,
    required DateTime dateOfBirth,
    required String cnicBase64,
  }) async {
    try {
      final res = await dio.post<Map<String, dynamic>>(
        '/live/auth/register',
        data: {
          'name': name.trim(),
          'email': email.trim(),
          'password': password,
          'dateOfBirth': dateOfBirth.toIso8601String(),
          'cnicBase64': cnicBase64,
        },
      );
      return res.data ?? <String, dynamic>{};
    } on DioException catch (e) {
      throw _mapDioError(e, 'Account registration failed.');
    }
  }

  Future<void> logoutLive() async {
    try {
      await dio.post<Map<String, dynamic>>('/live/auth/logout');
    } catch (e) {
      debugPrint('logoutLive error: $e');
    } finally {
      sessionToken = null;
    }
  }

  // --- CV Inference ---
  Future<Map<String, dynamic>> analyzeUploadedPhoto({
    required Uint8List bytes,
    required String filename,
    required String roadType,
    required double latitude,
    required double longitude,
    String userId = 'citizen-1',
  }) async {
    try {
      final form = FormData.fromMap({
        'file': MultipartFile.fromBytes(bytes, filename: filename),
        'road_type': roadType,
        'latitude': latitude.toString(),
        'longitude': longitude.toString(),
        'user_id': userId,
      });
      final res = await dio.post<Map<String, dynamic>>('/analyze-upload', data: form);
      return res.data ?? <String, dynamic>{};
    } on DioException catch (e) {
      throw _mapDioError(e, 'Photo analysis failed.');
    }
  }

  Future<Map<String, dynamic>> analyzeUploadedVideo({
    required Uint8List bytes,
    required String filename,
    required String roadType,
    required double latitude,
    required double longitude,
    String userId = 'citizen-1',
  }) async {
    try {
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
    } on DioException catch (e) {
      throw _mapDioError(e, 'Video analysis failed.');
    }
  }

  // --- Live Reads (return null on network error so callers never wipe local state) ---
  Future<List<Map<String, dynamic>>?> fetchLiveReports() async {
    try {
      final res = await dio.get<Map<String, dynamic>>('/live/reports');
      final list = (res.data?['reports'] as List?) ?? const [];
      return list.whereType<Map<String, dynamic>>().toList();
    } catch (e) {
      debugPrint('fetchLiveReports failed: $e');
      return null;
    }
  }

  Future<List<Map<String, dynamic>>?> fetchLiveAccounts() async {
    try {
      final res = await dio.get<Map<String, dynamic>>('/live/accounts');
      final list = (res.data?['accounts'] as List?) ?? const [];
      return list.whereType<Map<String, dynamic>>().toList();
    } catch (e) {
      debugPrint('fetchLiveAccounts failed: $e');
      return null;
    }
  }

  Future<String?> fetchAccountCnicBase64(String uid) async {
    try {
      final res = await dio.get<Map<String, dynamic>>('/live/accounts/$uid/cnic');
      return res.data?['cnicBase64']?.toString();
    } on DioException catch (e) {
      throw _mapDioError(e, 'Could not load CNIC image.');
    }
  }

  Future<List<Map<String, dynamic>>?> fetchLiveNotifications() async {
    try {
      final res = await dio.get<Map<String, dynamic>>('/live/notifications');
      final list = (res.data?['notifications'] as List?) ?? const [];
      return list.whereType<Map<String, dynamic>>().toList();
    } catch (e) {
      debugPrint('fetchLiveNotifications failed: $e');
      return null;
    }
  }

  // --- Live Writes (log & rethrow on error instead of silently dropping) ---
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
    } on DioException catch (e) {
      throw _mapDioError(e, 'Could not update report status.');
    }
  }

  Future<void> patchLiveAccount(String uid, Map<String, dynamic> data) async {
    try {
      await dio.patch<Map<String, dynamic>>('/live/accounts/$uid', data: data);
    } on DioException catch (e) {
      throw _mapDioError(e, 'Could not update account.');
    }
  }

  Future<void> createLiveNotification(Map<String, dynamic> data) async {
    try {
      await dio.post<Map<String, dynamic>>('/live/notifications', data: data);
    } catch (e) {
      debugPrint('createLiveNotification failed: $e');
    }
  }

  Future<void> patchLiveNotification(String id, Map<String, dynamic> data) async {
    try {
      await dio.patch<Map<String, dynamic>>('/live/notifications/$id', data: data);
    } catch (e) {
      debugPrint('patchLiveNotification failed: $e');
    }
  }

  Future<void> deleteLiveNotification(String id) async {
    try {
      await dio.delete<Map<String, dynamic>>('/live/notifications/$id');
    } catch (e) {
      debugPrint('deleteLiveNotification failed: $e');
    }
  }

  Future<void> markAllLiveNotificationsRead(String userId) async {
    try {
      await dio.post<Map<String, dynamic>>('/live/notifications/user/$userId/read-all');
    } catch (e) {
      debugPrint('markAllLiveNotificationsRead failed: $e');
    }
  }

  Future<void> clearLiveNotificationsForUser(String userId) async {
    try {
      await dio.delete<Map<String, dynamic>>('/live/notifications/user/$userId');
    } catch (e) {
      debugPrint('clearLiveNotificationsForUser failed: $e');
    }
  }

  // --- Civic Points, Confirmations & Leaderboard ---
  Future<Map<String, dynamic>> confirmLiveReport(String reportId) async {
    try {
      final res = await dio.post<Map<String, dynamic>>('/live/reports/$reportId/confirm');
      return res.data ?? <String, dynamic>{};
    } on DioException catch (e) {
      throw _mapDioError(e, 'Could not confirm damage.');
    }
  }

  Future<List<Map<String, dynamic>>> fetchLeaderboard() async {
    try {
      final res = await dio.get<Map<String, dynamic>>('/live/leaderboard');
      final list = (res.data?['leaderboard'] as List?) ?? const [];
      return list.whereType<Map<String, dynamic>>().toList();
    } catch (e) {
      debugPrint('fetchLeaderboard failed: $e');
      return const [];
    }
  }

  // --- Help Center & Strike Appeals ---
  Future<Map<String, dynamic>> submitSupportTicket({
    required String email,
    required String category,
    required String message,
  }) async {
    try {
      final res = await dio.post<Map<String, dynamic>>(
        '/live/support/tickets',
        data: {'email': email.trim(), 'category': category, 'message': message.trim()},
      );
      return res.data ?? <String, dynamic>{};
    } on DioException catch (e) {
      throw _mapDioError(e, 'Could not submit your support request.');
    }
  }

  Future<List<Map<String, dynamic>>?> fetchSupportTickets() async {
    try {
      final res = await dio.get<Map<String, dynamic>>('/live/support/tickets');
      final list = (res.data?['tickets'] as List?) ?? const [];
      return list.whereType<Map<String, dynamic>>().toList();
    } catch (e) {
      debugPrint('fetchSupportTickets failed: $e');
      return null;
    }
  }

  Future<List<Map<String, dynamic>>> fetchSupportTicketsByEmail(String email) async {
    try {
      final res = await dio.get<Map<String, dynamic>>(
        '/live/support/tickets/by-email',
        queryParameters: {'email': email.trim()},
      );
      final list = (res.data?['tickets'] as List?) ?? const [];
      return list.whereType<Map<String, dynamic>>().toList();
    } on DioException catch (e) {
      throw _mapDioError(e, 'Could not load support chats.');
    }
  }

  Future<Map<String, dynamic>> sendSupportMessage(
    String ticketId,
    String text, {
    String? email,
  }) async {
    try {
      final res = await dio.post<Map<String, dynamic>>(
        '/live/support/tickets/$ticketId/messages',
        data: {
          'text': text.trim(),
          if (email != null && email.isNotEmpty) 'email': email.trim(),
        },
      );
      return res.data ?? <String, dynamic>{};
    } on DioException catch (e) {
      throw _mapDioError(e, 'Could not send message.');
    }
  }

  Future<void> patchSupportTicket(
    String ticketId, {
    String? status,
    String? adminReply,
    bool unbanAccount = false,
  }) async {
    try {
      await dio.patch<Map<String, dynamic>>(
        '/live/support/tickets/$ticketId',
        data: {
          if (status != null) 'status': status,
          if (adminReply != null) 'adminReply': adminReply,
          if (unbanAccount) 'unbanAccount': true,
        },
      );
    } on DioException catch (e) {
      throw _mapDioError(e, 'Could not update support ticket.');
    }
  }
}
