import 'package:cross_file/cross_file.dart';
import 'package:dio/dio.dart';

import '../../../core/network/api_client.dart';
import '../../../core/network/api_envelope.dart';

class UploadService {
  const UploadService(this._apiClient);

  final ApiClient _apiClient;

  Future<UploadIntent> createIntent({
    required String title,
    String? description,
    required String accessToken,
  }) async {
    final response = await _apiClient.post(
      '/api/videos/upload-intent',
      accessToken: accessToken,
      data: {
        'title': title,
        if (description != null && description.isNotEmpty)
          'description': description,
      },
    );
    return ApiEnvelope.fromJson(
      response.data as Map<String, dynamic>,
      (value) => UploadIntent.fromJson(value as Map<String, dynamic>),
    ).data;
  }

  Future<void> uploadToStorage({
    required UploadIntent intent,
    required XFile file,
    required CancelToken cancelToken,
    required void Function(int sent, int total) onProgress,
  }) async {
    final length = await file.length();
    final response = await _apiClient.putExternalFile(
      url: intent.uploadUrl,
      stream: file.openRead(),
      length: length,
      headers: intent.uploadHeaders,
      cancelToken: cancelToken,
      onSendProgress: onProgress,
    );
    if (response.statusCode == null ||
        response.statusCode! < 200 ||
        response.statusCode! >= 300) {
      throw const UploadException('Upload ke storage gagal.');
    }
  }

  Future<UploadConfirmation> confirm({
    required String videoId,
    required String r2Key,
    required String accessToken,
  }) async {
    final response = await _apiClient.post(
      '/api/videos/confirm',
      accessToken: accessToken,
      data: {'video_id': videoId, 'r2_key': r2Key},
    );
    return ApiEnvelope.fromJson(
      response.data as Map<String, dynamic>,
      (value) => UploadConfirmation.fromJson(value as Map<String, dynamic>),
    ).data;
  }

  Future<VideoStatus> status({
    required String videoId,
    required String accessToken,
  }) async {
    final response = await _apiClient.get(
      '/api/videos/$videoId/status',
      accessToken: accessToken,
    );
    return ApiEnvelope.fromJson(
      response.data as Map<String, dynamic>,
      (value) => VideoStatus.fromJson(value as Map<String, dynamic>),
    ).data;
  }
}

class UploadIntent {
  const UploadIntent({
    required this.videoId,
    required this.r2Key,
    required this.httpMethod,
    required this.uploadUrl,
    required this.uploadHeaders,
    required this.minSizeBytes,
    required this.maxSizeBytes,
    required this.expiresAt,
  });

  factory UploadIntent.fromJson(Map<String, dynamic> json) => UploadIntent(
    videoId: json['video_id']?.toString() ?? '',
    r2Key: json['r2_key']?.toString() ?? '',
    httpMethod: json['http_method']?.toString() ?? 'PUT',
    uploadUrl: json['upload_url']?.toString() ?? '',
    uploadHeaders: (json['upload_headers'] as Map<String, dynamic>? ?? {}).map(
      (key, value) => MapEntry(key, value.toString()),
    ),
    minSizeBytes: (json['min_size_bytes'] as num?)?.toInt() ?? 1024,
    maxSizeBytes:
        (json['max_size_bytes'] as num?)?.toInt() ?? 200 * 1024 * 1024,
    expiresAt: DateTime.tryParse(json['expires_at']?.toString() ?? ''),
  );

  final String videoId;
  final String r2Key;
  final String httpMethod;
  final String uploadUrl;
  final Map<String, String> uploadHeaders;
  final int minSizeBytes;
  final int maxSizeBytes;
  final DateTime? expiresAt;
}

class UploadConfirmation {
  const UploadConfirmation({
    required this.videoId,
    required this.status,
    required this.retryCount,
  });

  factory UploadConfirmation.fromJson(Map<String, dynamic> json) =>
      UploadConfirmation(
        videoId: json['video_id']?.toString() ?? '',
        status: json['status']?.toString() ?? 'PROCESSING',
        retryCount: (json['retry_count'] as num?)?.toInt() ?? 0,
      );

  final String videoId;
  final String status;
  final int retryCount;
}

class VideoStatus {
  const VideoStatus({
    required this.id,
    required this.status,
    required this.retryCount,
    this.durationSeconds,
  });

  factory VideoStatus.fromJson(Map<String, dynamic> json) => VideoStatus(
    id: json['id']?.toString() ?? '',
    status: json['status']?.toString() ?? 'UNKNOWN',
    retryCount: (json['retry_count'] as num?)?.toInt() ?? 0,
    durationSeconds: (json['duration_seconds'] as num?)?.toInt(),
  );

  final String id;
  final String status;
  final int retryCount;
  final int? durationSeconds;
}

class UploadException implements Exception {
  const UploadException(this.message);

  final String message;
}
