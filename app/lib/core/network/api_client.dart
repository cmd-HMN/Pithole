import 'package:dio/dio.dart';

class ApiClient {
  ApiClient({String? baseUrl})
      : dio = Dio(
          BaseOptions(
            baseUrl: baseUrl ?? const String.fromEnvironment('API_BASE_URL', defaultValue: 'http://10.0.2.2:8000'),
            connectTimeout: const Duration(seconds: 10),
            receiveTimeout: const Duration(seconds: 60),
          ),
        );

  final Dio dio;

  Future<bool> checkHealth() async {
    try {
      final res = await dio.get<Map<String, dynamic>>('/health');
      return res.statusCode == 200;
    } catch (_) {
      return false;
    }
  }

  Future<Map<String, dynamic>> analyzeReport(String reportId, {String? bearerToken}) async {
    final res = await dio.post<Map<String, dynamic>>(
      '/analyze',
      data: {'reportId': reportId},
      options: Options(headers: bearerToken != null ? {'Authorization': 'Bearer $bearerToken'} : null),
    );
    return res.data ?? <String, dynamic>{};
  }

  Future<Map<String, dynamic>> prioritizeReport(String reportId, {String? bearerToken}) async {
    final res = await dio.post<Map<String, dynamic>>(
      '/prioritize',
      data: {'reportId': reportId},
      options: Options(headers: bearerToken != null ? {'Authorization': 'Bearer $bearerToken'} : null),
    );
    return res.data ?? <String, dynamic>{};
  }
}
