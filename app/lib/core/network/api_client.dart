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
  }) async {
    final form = FormData.fromMap({
      'file': MultipartFile.fromBytes(bytes, filename: filename),
      'road_type': roadType,
      'latitude': latitude.toString(),
      'longitude': longitude.toString(),
    });
    final res = await dio.post<Map<String, dynamic>>('/analyze-upload', data: form);
    return res.data ?? <String, dynamic>{};
  }
}
