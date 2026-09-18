import '../../../core/network/api_client.dart';
import '../../../core/network/api_envelope.dart';
import '../../feed/models/video.dart';
import '../../social/models/social_models.dart';
import '../models/user_profile.dart';

class UserRepository {
  const UserRepository(this._apiClient);

  final ApiClient _apiClient;

  Future<UserProfile> getMe(String accessToken) async {
    final response = await _apiClient.get(
      '/api/users/me',
      accessToken: accessToken,
    );
    final json = response.data as Map<String, dynamic>;
    return ApiEnvelope.fromJson(json, (value) {
      return UserProfile.fromJson(value as Map<String, dynamic>);
    }).data;
  }

  Future<void> deleteVideo({
    required String videoId,
    required String accessToken,
  }) {
    return _apiClient.delete('/api/videos/$videoId', accessToken: accessToken);
  }

  Future<void> deleteAccount(String accessToken) {
    return _apiClient.delete('/api/users/me', accessToken: accessToken);
  }

  Future<UserProfile> getProfile({
    required String userId,
    required String accessToken,
  }) async {
    final response = await _apiClient.get(
      '/api/users/$userId',
      accessToken: accessToken,
    );
    return ApiEnvelope.fromJson(
      response.data as Map<String, dynamic>,
      (value) => UserProfile.fromJson(value as Map<String, dynamic>),
    ).data;
  }

  Future<UserProfile> updateMe({
    required String accessToken,
    String? displayName,
    String? bio,
    String? avatarUrl,
    bool? isPrivate,
  }) async {
    final data = <String, dynamic>{};
    if (displayName != null) data['display_name'] = displayName;
    if (bio != null) data['bio'] = bio;
    if (avatarUrl != null) data['avatar_url'] = avatarUrl;
    if (isPrivate != null) data['is_private'] = isPrivate;
    final response = await _apiClient.put(
      '/api/users/me',
      accessToken: accessToken,
      data: data,
    );
    return ApiEnvelope.fromJson(
      response.data as Map<String, dynamic>,
      (value) => UserProfile.fromJson(value as Map<String, dynamic>),
    ).data;
  }

  Future<PaginatedResponse<Video>> getVideos({
    required String userId,
    required String accessToken,
    String? cursor,
  }) async {
    final query = <String, dynamic>{'limit': 20};
    if (cursor != null) query['cursor'] = cursor;
    final response = await _apiClient.get(
      '/api/users/$userId/videos',
      accessToken: accessToken,
      queryParameters: query,
    );
    return PaginatedResponse.fromJson(
      response.data as Map<String, dynamic>,
      (value) => Video.fromJson(value as Map<String, dynamic>),
    );
  }

  Future<PaginatedResponse<FollowListItem>> listConnections({
    required String userId,
    required String accessToken,
    required bool followers,
    String? cursor,
  }) async {
    final query = <String, dynamic>{'limit': 20};
    if (cursor != null) query['cursor'] = cursor;
    final response = await _apiClient.get(
      '/api/users/$userId/${followers ? 'followers' : 'following'}',
      accessToken: accessToken,
      queryParameters: query,
    );
    return PaginatedResponse.fromJson(
      response.data as Map<String, dynamic>,
      (value) => FollowListItem.fromJson(value as Map<String, dynamic>),
    );
  }
}
