import 'package:dio/dio.dart';

import '../config/app_config.dart';
import 'api_error.dart';

const String kAndroidUserAgent =
    'Mozilla/5.0 (Linux; Android 13) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Mobile Safari/537.36';

class ApiClient {
  ApiClient(AppConfig config, {this.onUnauthorized})
    : _dio = Dio(
        BaseOptions(
          baseUrl: config.apiBaseUrl,
          connectTimeout: const Duration(seconds: 15),
          receiveTimeout: const Duration(seconds: 30),
          sendTimeout: const Duration(seconds: 30),
          headers: const {
            'User-Agent': kAndroidUserAgent,
            'Accept': '*/*',
          },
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

  Future<Response<dynamic>> patch(
    String path, {
    Object? data,
    String? accessToken,
  }) {
    return _request(
      (token) =>
          _dio.patch<dynamic>(path, data: data, options: _authOptions(token)),
      accessToken: accessToken,
    );
  }

  Future<Response<dynamic>> delete(
    String path, {
    Map<String, dynamic>? queryParameters,
    String? accessToken,
  }) {
    return _request(
      (token) => _dio.delete<dynamic>(
        path,
        queryParameters: queryParameters,
        options: _authOptions(token),
      ),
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
    final headers = <String, dynamic>{
      'User-Agent': kAndroidUserAgent,
      'Accept': '*/*',
    };
    if (accessToken != null && accessToken.isNotEmpty) {
      headers['Authorization'] = 'Bearer $accessToken';
    }
    return Options(headers: headers);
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
        // Hentikan retry loop jika terkena rate limit 429 (Too Many Requests)
        if (error.response?.statusCode == 429) {
          lastError = error;
          break;
        }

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
    final statusCode = error.response?.statusCode;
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

    if (statusCode == 429) {
      final retryAfterRaw = error.response?.headers.value('retry-after');
      final retrySeconds = int.tryParse(retryAfterRaw ?? '');
      final retryMessage = retrySeconds != null && retrySeconds > 0
          ? 'Terlalu banyak permintaan (Rate Limit 429). Silakan tunggu $retrySeconds detik sebelum mencoba lagi.'
          : 'Terlalu banyak permintaan (Rate Limit 429). Silakan tunggu beberapa saat lalu coba lagi.';
      return ApiError(
        statusCode: 429,
        code: errorMap?['code']?.toString() ?? 'TOO_MANY_REQUESTS',
        message: errorMap?['message']?.toString() ?? retryMessage,
        details: details,
        requestInfo: _requestInfo(error),
        retryAfter: retrySeconds,
      );
    }

    return ApiError(
      statusCode: statusCode,
      code: errorMap?['code']?.toString() ?? 'NETWORK_ERROR',
      message: errorMap?['message']?.toString() ?? _networkMessage(error),
      details: details,
      requestInfo: _requestInfo(error),
    );
  }

  String _requestInfo(DioException error) {
    final uri = error.requestOptions.uri;
    final apiUri = Uri.parse(_dio.options.baseUrl);
    final target = uri.host == apiUri.host
        ? Uri(
            scheme: uri.scheme,
            host: uri.host,
            port: uri.hasPort ? uri.port : null,
            path: uri.path,
          ).toString()
        : uri.host;
    final status = error.response?.statusCode;
    return '${error.requestOptions.method} $target${status == null ? '' : ' (HTTP $status)'}';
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
