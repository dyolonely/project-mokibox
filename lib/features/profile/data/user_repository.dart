import 'package:cross_file/cross_file.dart';

import '../../../core/network/api_client.dart';
import '../../../core/network/api_envelope.dart';
import '../../../core/network/api_error.dart';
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
    bool? defaultAllowDownload,
  }) async {
    final data = <String, dynamic>{};
    if (displayName != null && displayName.trim().isNotEmpty) {
      data['display_name'] = displayName.trim();
    }
    if (bio != null && bio.trim().isNotEmpty) {
      data['bio'] = bio.trim();
    }
    if (avatarUrl != null && avatarUrl.trim().isNotEmpty) {
      data['avatar_url'] = avatarUrl.trim();
    }
    if (isPrivate != null) {
      data['is_private'] = isPrivate;
    }
    if (defaultAllowDownload != null) {
      data['default_allow_download'] = defaultAllowDownload;
    }

    try {
      final response = await _apiClient.put(
        '/api/users/me',
        accessToken: accessToken,
        data: data,
      );
      return UserProfile.fromJson(unwrapDataMap(response.data));
    } on ApiError catch (e) {
      // Fallback jika backend mengharapkan field 'name'
      if ((e.statusCode == 400 || e.statusCode == 422) &&
          displayName != null &&
          displayName.trim().isNotEmpty) {
        try {
          final fallbackData = Map<String, dynamic>.from(data);
          fallbackData.remove('display_name');
          fallbackData['name'] = displayName.trim();
          final res = await _apiClient.put(
            '/api/users/me',
            accessToken: accessToken,
            data: fallbackData,
          );
          return UserProfile.fromJson(unwrapDataMap(res.data));
        } catch (_) {
          // Lanjut rethrow error asli jika fallback gagal
        }
      }
      rethrow;
    }
  }

  Future<UserProfile> updateMyUsername({
    required String accessToken,
    required String username,
  }) async {
    final response = await _apiClient.put(
      '/api/users/me/username',
      accessToken: accessToken,
      data: {'username': username.trim().toLowerCase()},
    );
    return UserProfile.fromJson(unwrapDataMap(response.data));
  }

  /// Upload foto profil via alur R2: upload-intent -> PUT file -> confirm.
  /// Mengembalikan avatar_url aktif; melempar exception jika gagal.
  Future<String?> uploadAvatar({
    required XFile file,
    required String accessToken,
  }) async {
    final bytes = await file.readAsBytes();
    final name = file.name.toLowerCase();
    final contentType = (file.mimeType != null && file.mimeType!.startsWith('image/'))
        ? file.mimeType!
        : name.endsWith('.png')
            ? 'image/png'
            : name.endsWith('.webp')
                ? 'image/webp'
                : 'image/jpeg';

    Map<String, dynamic> unwrap(dynamic body) {
      final map = Map<String, dynamic>.from(body as Map);
      return map['data'] is Map ? Map<String, dynamic>.from(map['data'] as Map) : map;
    }

    final intentResponse = await _apiClient.post(
      '/api/users/me/avatar/upload-intent',
      accessToken: accessToken,
      data: {'content_type': contentType},
    );
    final intent = unwrap(intentResponse.data);
    final uploadUrl = intent['upload_url']?.toString() ?? '';
    final avatarKey = intent['avatar_key']?.toString() ?? '';
    if (uploadUrl.isEmpty || avatarKey.isEmpty) {
      throw Exception('Respons upload-intent avatar tidak valid.');
    }
    final headers = <String, String>{
      for (final e in ((intent['upload_headers'] as Map?) ?? {}).entries)
        e.key.toString(): e.value.toString(),
    };
    if (!headers.keys.any((k) => k.toLowerCase() == 'content-type')) {
      headers['Content-Type'] = contentType;
    }

    final putResponse = await _apiClient.putExternalFile(
      url: uploadUrl,
      stream: Stream.value(bytes),
      length: bytes.length,
      headers: headers,
    );
    final status = putResponse.statusCode ?? 0;
    if (status < 200 || status >= 300) {
      throw Exception('Upload foto ke storage gagal ($status).');
    }

    final confirmResponse = await _apiClient.post(
      '/api/users/me/avatar/confirm',
      accessToken: accessToken,
      data: {'avatar_key': avatarKey},
    );
    return unwrap(confirmResponse.data)['avatar_url']?.toString();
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
