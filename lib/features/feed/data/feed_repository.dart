import '../../../core/network/api_client.dart';
import '../../../core/network/api_envelope.dart';
import '../models/video.dart';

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
