import '../../../core/network/api_client.dart';
import '../../../core/network/api_envelope.dart';
import '../models/video.dart';

String normalizeSearchQuery(String query) {
  final normalized = query.trim();
  return normalized.startsWith('@')
      ? normalized.substring(1).trim()
      : normalized;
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
