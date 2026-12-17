import '../../../core/network/api_client.dart';
import '../../../core/network/api_envelope.dart';
import '../models/social_models.dart';

class SocialRepository {
  const SocialRepository(this._apiClient);

  final ApiClient _apiClient;

  Future<LikeResult> setLike({
    required String videoId,
    required String accessToken,
    required bool liked,
  }) async {
    final response = liked
        ? await _apiClient.post(
            '/api/videos/$videoId/like',
            accessToken: accessToken,
          )
        : await _apiClient.delete(
            '/api/videos/$videoId/like',
            accessToken: accessToken,
          );
    return ApiEnvelope.fromJson(
      response.data as Map<String, dynamic>,
      (value) => LikeResult.fromJson(value as Map<String, dynamic>),
    ).data;
  }

  Future<FollowResult> setFollow({
    required String userId,
    required String accessToken,
    required bool following,
  }) async {
    final response = following
        ? await _apiClient.post(
            '/api/users/$userId/follow',
            accessToken: accessToken,
          )
        : await _apiClient.delete(
            '/api/users/$userId/follow',
            accessToken: accessToken,
          );
    return ApiEnvelope.fromJson(
      response.data as Map<String, dynamic>,
      (value) => FollowResult.fromJson(value as Map<String, dynamic>),
    ).data;
  }

  Future<CommentPage> listComments({
    required String videoId,
    required String accessToken,
    String? cursor,
  }) async {
    final query = <String, dynamic>{'limit': 20};
    if (cursor != null) query['cursor'] = cursor;
    final response = await _apiClient.get(
      '/api/videos/$videoId/comments',
      queryParameters: query,
      accessToken: accessToken,
    );
    return PaginatedResponse.fromJson(
      response.data as Map<String, dynamic>,
      (value) => Comment.fromJson(value as Map<String, dynamic>),
    );
  }

  Future<Comment> createComment({
    required String videoId,
    required String content,
    required String accessToken,
  }) {
    return _createComment(
      '/api/videos/$videoId/comments',
      content,
      accessToken,
    );
  }

  Future<Comment> reply({
    required String commentId,
    required String content,
    required String accessToken,
  }) {
    return _createComment(
      '/api/comments/$commentId/reply',
      content,
      accessToken,
    );
  }

  Future<Comment> _createComment(
    String path,
    String content,
    String accessToken,
  ) async {
    final response = await _apiClient.post(
      path,
      data: {'content': content},
      accessToken: accessToken,
    );
    return ApiEnvelope.fromJson(
      response.data as Map<String, dynamic>,
      (value) => Comment.fromJson(value as Map<String, dynamic>),
    ).data;
  }

  Future<void> deleteComment({
    required String commentId,
    required String accessToken,
  }) {
    return _apiClient.delete(
      '/api/comments/$commentId',
      accessToken: accessToken,
    );
  }
}
