import 'package:dio/dio.dart';

import '../../../core/network/api_client.dart';
import '../../../core/network/api_error.dart';
import '../models/live_stream.dart';

class LiveRepository {
  const LiveRepository(this._api);
  final ApiClient _api;

  Future<List<LiveStream>> list({int limit = 50, bool includeEnded = false}) async {
    final response = await _api.get('/api/live/streams', queryParameters: {
      'limit': limit,
      'include_ended': includeEnded,
    });
    final data = (response.data as Map<String, dynamic>)['data'] as Map<String, dynamic>;
    return (data['streams'] as List<dynamic>? ?? [])
        .map((item) => LiveStream.fromJson(item as Map<String, dynamic>)).toList();
  }

  Future<LiveStream> detail(String id) async {
    final response = await _api.get('/api/live/streams/$id');
    final data = (response.data as Map<String, dynamic>)['data'] as Map<String, dynamic>;
    return LiveStream.fromJson(data['stream'] as Map<String, dynamic>);
  }

  Future<LiveCreateData> create({required String title, required String accessToken}) async {
    final response = await _api.post('/api/live/streams', data: {'title': title}, accessToken: accessToken);
    final data = (response.data as Map<String, dynamic>)['data'] as Map<String, dynamic>;
    return LiveCreateData.fromJson(data);
  }

  Future<LiveStopData> stop(String id, String accessToken) async {
    for (var attempt = 0; ; attempt++) {
      try {
        final response = await _api.post('/api/live/streams/$id/stop', accessToken: accessToken);
        final data = (response.data as Map<String, dynamic>)['data'] as Map<String, dynamic>;
        return LiveStopData.fromJson(data);
      } on ApiError catch (error) {
        if (error.statusCode != 503 || error.code != 'LIVE_STOP_INCOMPLETE' || attempt >= 2) rethrow;
        await Future<void>.delayed(Duration(seconds: attempt + 1));
      } on DioException catch (error) {
        if (error.response?.statusCode != 503 || attempt >= 2) rethrow;
        final body = error.response?.data;
        final errorBody = body is Map ? body['error'] : null;
        final code = errorBody is Map ? errorBody['code'] : null;
        if (code != 'LIVE_STOP_INCOMPLETE') rethrow;
        await Future<void>.delayed(Duration(seconds: attempt + 1));
      }
    }
  }
}
