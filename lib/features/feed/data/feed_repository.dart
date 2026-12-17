import 'package:dio/dio.dart';

import '../../../core/network/api_client.dart';
import '../../../core/network/api_envelope.dart';
import '../models/hashtag.dart';
import '../models/video.dart';

String normalizeSearchQuery(String query) {
  final normalized = query.trim();
  return normalized.startsWith('@')
      ? normalized.substring(1).trim()
      : normalized;
}

String normalizeHashtagName(String raw) {
  var tag = raw.trim().toLowerCase();
  while (tag.startsWith('#')) {
    tag = tag.substring(1);
  }
  return tag.trim();
}

class FeedRepository {
  const FeedRepository(this._apiClient);

  final ApiClient _apiClient;

  Future<bool> isServerReachable() => _apiClient.isServerReachable();

  Future<VideoPage> getHome({
    required String accessToken,
    String? cursor,
    int limit = 20,
  }) async {
    final queryParameters = <String, dynamic>{'limit': limit};
    if (cursor != null) queryParameters['cursor'] = cursor;
    final response = await _apiClient.get(
      '/api/feed/home',
      accessToken: accessToken,
      queryParameters: queryParameters,
    );
    return PaginatedResponse.fromJson(
      response.data as Map<String, dynamic>,
      (value) => Video.fromJson(value as Map<String, dynamic>),
    );
  }

  Future<Video> getVideoDetail({
    required String videoId,
    String? accessToken,
  }) async {
    final response = await _apiClient.get(
      '/api/videos/$videoId',
      accessToken: accessToken,
    );
    return Video.fromJson(unwrapDataMap(response.data));
  }

  Future<VideoDownloadInfo> getDownloadInfo({
    required String videoId,
    required String accessToken,
  }) async {
    final response = await _apiClient.get(
      '/api/videos/$videoId/download',
      accessToken: accessToken,
    );
    return VideoDownloadInfo.fromJson(unwrapDataMap(response.data));
  }

  Future<void> downloadVideoFile({
    required String downloadUrl,
    required String savePath,
    CancelToken? cancelToken,
    ProgressCallback? onProgress,
  }) async {
    await _apiClient.dio.download(
      downloadUrl,
      savePath,
      cancelToken: cancelToken,
      onReceiveProgress: onProgress,
      options: Options(headers: const {'Accept': '*/*'}),
    );
  }

  Future<DownloadPermissionResult> updateDownloadPermission({
    required String videoId,
    required String accessToken,
    required bool allowDownload,
  }) async {
    final response = await _apiClient.patch(
      '/api/videos/$videoId/download-permission',
      accessToken: accessToken,
      data: {'allow_download': allowDownload},
    );
    return DownloadPermissionResult.fromJson(unwrapDataMap(response.data));
  }

  Future<List<HashtagSummary>> getTrendingHashtags({
    String? accessToken,
    int limit = 20,
  }) async {
    final response = await _apiClient.get(
      '/api/hashtags/trending',
      accessToken: accessToken,
      queryParameters: {'limit': limit},
    );
    return PaginatedResponse.fromJson(
      response.data as Map<String, dynamic>,
      (value) => HashtagSummary.fromJson(value as Map<String, dynamic>),
    ).data;
  }

  Future<List<HashtagSummary>> searchHashtags({
    required String query,
    String? accessToken,
    int limit = 10,
  }) async {
    final cleaned = normalizeHashtagName(query);
    if (cleaned.isEmpty) return const [];
    final response = await _apiClient.get(
      '/api/hashtags/search',
      accessToken: accessToken,
      queryParameters: {'q': cleaned, 'limit': limit},
    );
    return PaginatedResponse.fromJson(
      response.data as Map<String, dynamic>,
      (value) => HashtagSummary.fromJson(value as Map<String, dynamic>),
    ).data;
  }

  Future<HashtagSummary> getHashtag({
    required String name,
    String? accessToken,
  }) async {
    final cleaned = Uri.encodeComponent(normalizeHashtagName(name));
    final response = await _apiClient.get(
      '/api/hashtags/$cleaned',
      accessToken: accessToken,
    );
    return HashtagSummary.fromJson(unwrapDataMap(response.data));
  }

  Future<VideoPage> getHashtagVideos({
    required String name,
    String? accessToken,
    String? cursor,
    int limit = 20,
  }) async {
    final cleaned = Uri.encodeComponent(normalizeHashtagName(name));
    final queryParameters = <String, dynamic>{'limit': limit};
    if (cursor != null) queryParameters['cursor'] = cursor;
    final response = await _apiClient.get(
      '/api/hashtags/$cleaned/videos',
      accessToken: accessToken,
      queryParameters: queryParameters,
    );
    return PaginatedResponse.fromJson(
      response.data as Map<String, dynamic>,
      (value) => Video.fromJson(value as Map<String, dynamic>),
    );
  }

  Future<SearchResultsPage> search({
    required String accessToken,
    required String query,
    String? cursor,
    int limit = 20,
  }) async {
    final queryParameters = <String, dynamic>{
      'q': query,
      'type': 'all',
      'limit': limit,
    };
    if (cursor != null) queryParameters['cursor'] = cursor;
    final response = await _apiClient.get(
      '/api/search',
      accessToken: accessToken,
      queryParameters: queryParameters,
    );
    return SearchResultsPage.fromJson(response.data as Map<String, dynamic>);
  }

  Future<void> trackView({
    required String videoId,
    required String accessToken,
  }) async {
    await _apiClient.post(
      '/api/videos/$videoId/view',
      accessToken: accessToken,
    );
  }
}

class SearchResultsPage {
  const SearchResultsPage({
    required this.users,
    required this.videos,
    required this.nextCursor,
  });

  factory SearchResultsPage.fromJson(Map<String, dynamic> json) {
    final data = json['data'] as Map<String, dynamic>;
    final pagination = json['pagination'] as Map<String, dynamic>;
    final users = data['users'] as List<dynamic>;
    final videos = data['videos'] as List<dynamic>;

    return SearchResultsPage(
      users: users
          .map((value) => UserSummary.fromJson(value as Map<String, dynamic>))
          .toList(),
      videos: videos
          .map((value) => Video.fromJson(value as Map<String, dynamic>))
          .toList(),
      nextCursor:
          pagination['videos_next_cursor']?.toString() ??
          pagination['users_next_cursor']?.toString(),
    );
  }

  final List<UserSummary> users;
  final List<Video> videos;
  final String? nextCursor;
}
