import 'package:dio/dio.dart';

import '../config/app_config.dart';
import 'api_error.dart';

class ApiClient {
  ApiClient(AppConfig config, {this.onUnauthorized})
    : _dio = Dio(
        BaseOptions(
          baseUrl: config.apiBaseUrl,
          connectTimeout: const Duration(seconds: 15),
          receiveTimeout: const Duration(seconds: 30),
          sendTimeout: const Duration(seconds: 30),
          headers: const {'Accept': 'application/json'},
        ),
      );

  final Dio _dio;
  final Future<String?> Function()? onUnauthorized;

  Dio get dio => _dio;

  Future<bool> isServerReachable() async {
    try {
      final response = await _dio.get<dynamic>(
        '/healthz',
        options: Options(validateStatus: (status) => status != null),
      );
      return response.statusCode != null && response.statusCode! < 500;
    } on DioException {
      return false;
    }
  }

  Future<Response<dynamic>> get(
    String path, {
    Map<String, dynamic>? queryParameters,
    String? accessToken,
  }) {
    return _request(
      (token) => _dio.get<dynamic>(
        path,
        queryParameters: queryParameters,
        options: _authOptions(token),
      ),
      accessToken: accessToken,
    );
  }

  Future<Response<dynamic>> post(
    String path, {
    Object? data,
    String? accessToken,
  }) {
    return _request(
      (token) =>
          _dio.post<dynamic>(path, data: data, options: _authOptions(token)),
      accessToken: accessToken,
    );
  }

  Future<Response<dynamic>> put(
    String path, {
    Object? data,
    String? accessToken,
  }) {
    return _request(
      (token) =>
          _dio.put<dynamic>(path, data: data, options: _authOptions(token)),
      accessToken: accessToken,
    );
  }

  Future<Response<dynamic>> delete(String path, {String? accessToken}) {
    return _request(
      (token) => _dio.delete<dynamic>(path, options: _authOptions(token)),
      accessToken: accessToken,
    );
  }

  Future<Response<dynamic>> putExternalFile({
    required String url,
    required Stream<List<int>> stream,
    required int length,
    required Map<String, String> headers,
    CancelToken? cancelToken,
    ProgressCallback? onSendProgress,
  }) {
    return _request(
      (_) => _dio.put<dynamic>(
        url,
        data: stream,
        cancelToken: cancelToken,
        onSendProgress: onSendProgress,
        options: Options(
          headers: {...headers, 'Content-Length': '$length'},
          responseType: ResponseType.plain,
        ),
      ),
      retryTransient: false,
    );
  }

  Options _authOptions(String? accessToken) {
    if (accessToken == null || accessToken.isEmpty) return Options();
    return Options(headers: {'Authorization': 'Bearer $accessToken'});
  }

  Future<Response<dynamic>> _request(
    Future<Response<dynamic>> Function(String? accessToken) request, {
    String? accessToken,
    bool retryTransient = true,
  }) async {
    var token = accessToken;
    var refreshed = false;
    DioException? lastError;
    for (var attempt = 0; attempt < (retryTransient ? 3 : 1); attempt++) {
      try {
        return await request(token);
      } on DioException catch (error) {
        if (!refreshed &&
            token != null &&
            token.isNotEmpty &&
            error.response?.statusCode == 401 &&
            onUnauthorized != null) {
          final refreshedToken = await onUnauthorized!();
          if (refreshedToken != null && refreshedToken.isNotEmpty) {
            token = refreshedToken;
            refreshed = true;
            continue;
          }
        }
        lastError = error;
        if (!_isTransient(error) || attempt == 2) break;
        await Future<void>.delayed(Duration(milliseconds: 500 * (attempt + 1)));
      }
    }
    throw _toApiError(lastError!);
  }

  bool _isTransient(DioException error) => switch (error.type) {
    DioExceptionType.connectionError ||
    DioExceptionType.connectionTimeout ||
    DioExceptionType.receiveTimeout ||
    DioExceptionType.sendTimeout => true,
    _ => false,
  };

  ApiError _toApiError(DioException error) {
    final responseData = error.response?.data;
    final rawError = responseData is Map<String, dynamic>
        ? responseData['error']
        : null;
    final errorMap = rawError is Map<String, dynamic> ? rawError : null;
    final details = <ApiErrorDetail>[];
    final rawDetails = errorMap?['details'];
    if (rawDetails is List) {
      for (final detail in rawDetails) {
        if (detail is Map<String, dynamic>) {
          details.add(
            ApiErrorDetail(
              field: detail['field']?.toString() ?? '',
              message: detail['message']?.toString() ?? 'Invalid value',
            ),
          );
        }
      }
    }
    return ApiError(
      statusCode: error.response?.statusCode,
      code: errorMap?['code']?.toString() ?? 'NETWORK_ERROR',
      message: errorMap?['message']?.toString() ?? _networkMessage(error),
      details: details,
    );
  }

  String _networkMessage(DioException error) {
    final status = error.response?.statusCode;
    if (status != null && status >= 500) {
      return 'Server backend MokiBox sedang dalam gangguan atau perbaikan ($status Bad Gateway). Silakan coba lagi beberapa saat. 🐒';
    }
    final requestUri = error.requestOptions.uri;
    final detail = error.message?.trim();
    final reason = switch (error.type) {
      DioExceptionType.connectionTimeout => 'waktu koneksi habis',
      DioExceptionType.receiveTimeout => 'waktu menerima respons habis',
      DioExceptionType.sendTimeout => 'waktu mengirim request habis',
      DioExceptionType.connectionError => 'jaringan atau DNS tidak tersedia',
      DioExceptionType.badCertificate => 'sertifikat HTTPS ditolak perangkat',
      _ => detail == null || detail.isEmpty ? 'kesalahan jaringan' : detail,
    };
    return 'Koneksi ke server gagal ($requestUri): $reason';
  }
}
