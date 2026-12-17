import '../../../core/network/api_client.dart';
import '../../../core/network/api_envelope.dart';
import '../models/notification.dart';

class NotificationRepository {
  const NotificationRepository(this._apiClient);

  final ApiClient _apiClient;

  Future<NotificationPage> list({
    required String accessToken,
    String? cursor,
  }) async {
    final query = <String, dynamic>{'limit': 20};
    if (cursor != null) query['cursor'] = cursor;
    final response = await _apiClient.get(
      '/api/notifications',
      accessToken: accessToken,
      queryParameters: query,
    );
    return PaginatedResponse.fromJson(
      response.data as Map<String, dynamic>,
      (value) => NotificationItem.fromJson(value as Map<String, dynamic>),
    );
  }

  Future<int> markAllRead(String accessToken) async {
    final response = await _apiClient.put(
      '/api/notifications/read-all',
      accessToken: accessToken,
    );
    return ApiEnvelope.fromJson(
      response.data as Map<String, dynamic>,
      (value) => (value as Map<String, dynamic>)['updated_count'] as int? ?? 0,
    ).data;
  }
}
