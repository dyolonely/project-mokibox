import 'dart:convert';

import 'package:dio/dio.dart';

import '../../../core/config/app_config.dart';
import '../models/dm_models.dart';

class MatrixRepository {
  MatrixRepository(AppConfig config, {Dio? dio})
    : _homeserverUrl = config.matrixHomeserverUrl.replaceAll(RegExp(r'/+$'), ''),
      _serverName = config.matrixServerName,
      _defaultIdpId = config.matrixSsoIdpId,
      dio =
          dio ??
          Dio(
            BaseOptions(
              baseUrl: config.matrixHomeserverUrl.replaceAll(RegExp(r'/+$'), ''),
              connectTimeout: const Duration(seconds: 15),
              receiveTimeout: const Duration(seconds: 30),
              sendTimeout: const Duration(seconds: 15),
              headers: const {
                'Accept': 'application/json',
                'Content-Type': 'application/json',
              },
            ),
          );

  final String _homeserverUrl;
  final String _serverName;
  final String _defaultIdpId;
  final Dio dio;

  String get homeserverUrl => _homeserverUrl;
  String get serverName => _serverName;

  String mxidForUsername(String username) {
    final clean = username.trim().replaceFirst(RegExp(r'^@+'), '').toLowerCase();
    if (clean.contains(':')) return '@$clean';
    return '@$clean:$_serverName';
  }

  static String localpartFromMxid(String mxid) {
    final trimmed = mxid.trim();
    if (!trimmed.startsWith('@')) return trimmed;
    final colon = trimmed.indexOf(':');
    if (colon <= 1) return trimmed.substring(1);
    return trimmed.substring(1, colon);
  }

  String? mxcToHttpUrl(String? mxcUrl) {
    if (mxcUrl == null || !mxcUrl.startsWith('mxc://')) return null;
    final rest = mxcUrl.substring('mxc://'.length);
    final slash = rest.indexOf('/');
    if (slash <= 0 || slash >= rest.length - 1) return null;
    final server = Uri.encodeComponent(rest.substring(0, slash));
    final mediaId = Uri.encodeComponent(rest.substring(slash + 1));
    return '$_homeserverUrl/_matrix/media/v3/download/$server/$mediaId';
  }

  Options _authOptions(String accessToken) => Options(
    headers: {
      'Authorization': 'Bearer $accessToken',
      'Accept': 'application/json',
      'Content-Type': 'application/json',
    },
  );

  Future<String> discoverZitadelIdpId() async {
    try {
      final res = await dio.get<Map<String, dynamic>>(
        '/_matrix/client/v3/login',
      );
      final flows = res.data?['flows'] as List<dynamic>? ?? const [];
      for (final flow in flows.whereType<Map<String, dynamic>>()) {
        if (flow['type']?.toString() == 'm.login.sso') {
          final idps = flow['identity_providers'] as List<dynamic>? ?? const [];
          for (final idp in idps.whereType<Map<String, dynamic>>()) {
            final name = idp['name']?.toString().toLowerCase() ?? '';
            final brand = idp['brand']?.toString().toLowerCase() ?? '';
            final id = idp['id']?.toString() ?? '';
            if (id.isNotEmpty &&
                (name.contains('zitadel') || brand.contains('zitadel'))) {
              return id;
            }
          }
          if (idps.isNotEmpty && idps.first is Map<String, dynamic>) {
            final id = (idps.first as Map<String, dynamic>)['id']?.toString();
            if (id != null && id.isNotEmpty) return id;
          }
        }
      }
    } catch (_) {
      // Fall back to configured default IDP ID.
    }
    return _defaultIdpId;
  }

  String buildSsoUrl({required String idpId, required String redirectUrl}) {
    final path = idpId.isNotEmpty
        ? '/_matrix/client/v3/login/sso/redirect/${Uri.encodeComponent(idpId)}'
        : '/_matrix/client/v3/login/sso/redirect';
    return Uri.parse(
      _homeserverUrl,
    ).replace(path: path, queryParameters: {'redirectUrl': redirectUrl}).toString();
  }

  Future<MatrixSession> loginWithToken({
    required String loginToken,
    String deviceDisplayName = 'MokiBox Android',
  }) async {
    try {
      final res = await dio.post<Map<String, dynamic>>(
        '/_matrix/client/v3/login',
        data: {
          'type': 'm.login.token',
          'token': loginToken,
          'initial_device_display_name': deviceDisplayName,
        },
      );
      final data = res.data ?? const {};
      final session = MatrixSession(
        homeserverUrl: _homeserverUrl,
        userId: data['user_id']?.toString() ?? '',
        accessToken: data['access_token']?.toString() ?? '',
        deviceId: data['device_id']?.toString() ?? '',
      );
      if (!session.isValid) {
        throw const MatrixApiError(
          statusCode: 500,
          errcode: 'M_INVALID_RESPONSE',
          message: 'Respons login Matrix tidak lengkap.',
        );
      }
      return session;
    } on DioException catch (e) {
      throw _mapDioError(e);
    }
  }

  Future<({String userId, String deviceId})> whoAmI(String accessToken) async {
    try {
      final res = await dio.get<Map<String, dynamic>>(
        '/_matrix/client/v3/account/whoami',
        options: _authOptions(accessToken),
      );
      final data = res.data ?? const {};
      return (
        userId: data['user_id']?.toString() ?? '',
        deviceId: data['device_id']?.toString() ?? '',
      );
    } on DioException catch (e) {
      throw _mapDioError(e);
    }
  }

  Future<void> logout(String accessToken) async {
    try {
      await dio.post<void>(
        '/_matrix/client/v3/logout',
        options: _authOptions(accessToken),
      );
    } catch (_) {
      // Best-effort server logout.
    }
  }

  Future<MatrixSyncResult> sync({
    required String accessToken,
    String? since,
    int timeoutMs = 0,
  }) async {
    try {
      final filter = jsonEncode({
        'presence': {'not_types': ['*']},
        'room': {
          'ephemeral': {'not_types': ['m.typing']},
          'timeline': {'limit': 50},
        },
      });
      final res = await dio.get<Map<String, dynamic>>(
        '/_matrix/client/v3/sync',
        queryParameters: {
          if (since != null && since.isNotEmpty) 'since': since,
          'timeout': timeoutMs,
          'filter': filter,
        },
        options: _authOptions(accessToken),
      );
      final data = res.data ?? const {};
      return _parseSyncResponse(data);
    } on DioException catch (e) {
      throw _mapDioError(e);
    }
  }

  Future<Map<String, List<String>>> getDirectRoomsAccountData({
    required String accessToken,
    required String myMxid,
  }) async {
    try {
      final res = await dio.get<Map<String, dynamic>>(
        '/_matrix/client/v3/user/${Uri.encodeComponent(myMxid)}/account_data/m.direct',
        options: _authOptions(accessToken),
      );
      return _parseDirectMap(res.data);
    } on DioException catch (e) {
      final err = _mapDioError(e);
      if (err.statusCode == 404 || err.errcode == 'M_NOT_FOUND') {
        return const {};
      }
      throw err;
    }
  }

  Future<void> setDirectRoomsAccountData({
    required String accessToken,
    required String myMxid,
    required Map<String, List<String>> directMap,
  }) async {
    try {
      await dio.put<void>(
        '/_matrix/client/v3/user/${Uri.encodeComponent(myMxid)}/account_data/m.direct',
        data: directMap,
        options: _authOptions(accessToken),
      );
    } on DioException catch (e) {
      throw _mapDioError(e);
    }
  }

  Future<void> setIgnoredUsers({
    required String accessToken,
    required String myMxid,
    required Set<String> ignoredMxids,
  }) async {
    try {
      await dio.put<void>(
        '/_matrix/client/v3/user/${Uri.encodeComponent(myMxid)}/account_data/m.ignored_user_list',
        data: {
          'ignored_users': {
            for (final mxid in ignoredMxids) mxid: const <String, dynamic>{},
          },
        },
        options: _authOptions(accessToken),
      );
    } on DioException catch (e) {
      throw _mapDioError(e);
    }
  }

  Future<String> createDirectRoom({
    required String accessToken,
    required String peerMxid,
  }) async {
    try {
      final res = await dio.post<Map<String, dynamic>>(
        '/_matrix/client/v3/createRoom',
        data: {
          'is_direct': true,
          'preset': 'trusted_private_chat',
          'invite': [peerMxid],
        },
        options: _authOptions(accessToken),
      );
      final roomId = res.data?['room_id']?.toString() ?? '';
      if (roomId.isEmpty) {
        throw const MatrixApiError(
          statusCode: 500,
          errcode: 'M_INVALID_RESPONSE',
          message: 'Server Matrix tidak mengembalikan room_id.',
        );
      }
      return roomId;
    } on DioException catch (e) {
      throw _mapDioError(e);
    }
  }

  Future<void> joinRoom({
    required String accessToken,
    required String roomId,
  }) async {
    try {
      await dio.post<Map<String, dynamic>>(
        '/_matrix/client/v3/join/${Uri.encodeComponent(roomId)}',
        data: const <String, dynamic>{},
        options: _authOptions(accessToken),
      );
    } on DioException catch (e) {
      throw _mapDioError(e);
    }
  }

  Future<List<MatrixTimelineEvent>> getRoomMessages({
    required String accessToken,
    required String roomId,
    String? from,
    int limit = 50,
  }) async {
    try {
      final res = await dio.get<Map<String, dynamic>>(
        '/_matrix/client/v3/rooms/${Uri.encodeComponent(roomId)}/messages',
        queryParameters: {
          'dir': 'b',
          'limit': limit,
          if (from != null && from.isNotEmpty) 'from': from,
        },
        options: _authOptions(accessToken),
      );
      final chunk = res.data?['chunk'] as List<dynamic>? ?? const [];
      return chunk
          .whereType<Map<String, dynamic>>()
          .map(MatrixTimelineEvent.fromJson)
          .toList();
    } on DioException catch (e) {
      throw _mapDioError(e);
    }
  }

  Future<String> sendTextMessage({
    required String accessToken,
    required String roomId,
    required String txnId,
    required String text,
    String? listingId,
    String? listingTitle,
  }) async {
    try {
      final res = await dio.put<Map<String, dynamic>>(
        '/_matrix/client/v3/rooms/${Uri.encodeComponent(roomId)}/send/m.room.message/${Uri.encodeComponent(txnId)}',
        data: {
          'msgtype': 'm.text',
          'body': text,
          if (listingId != null && listingId.isNotEmpty)
            'moki.listing_id': listingId,
          if (listingTitle != null && listingTitle.isNotEmpty)
            'moki.listing_title': listingTitle,
        },
        options: _authOptions(accessToken),
      );
      return res.data?['event_id']?.toString() ?? txnId;
    } on DioException catch (e) {
      throw _mapDioError(e);
    }
  }

  Future<void> sendReadReceipt({
    required String accessToken,
    required String roomId,
    required String eventId,
  }) async {
    try {
      await dio.post<void>(
        '/_matrix/client/v3/rooms/${Uri.encodeComponent(roomId)}/receipt/m.read/${Uri.encodeComponent(eventId)}',
        data: const <String, dynamic>{},
        options: _authOptions(accessToken),
      );
    } catch (_) {
      // Best-effort read receipt.
    }
  }

  MatrixSyncResult _parseSyncResponse(Map<String, dynamic> data) {
    final nextBatch = data['next_batch']?.toString() ?? '';

    Map<String, List<String>>? directRoomsByPeer;
    Set<String>? ignoredUsers;
    final accountEvents =
        (data['account_data'] as Map<String, dynamic>?)?['events']
            as List<dynamic>? ??
        const [];
    for (final ev in accountEvents.whereType<Map<String, dynamic>>()) {
      final type = ev['type']?.toString();
      final content = ev['content'];
      if (type == 'm.direct' && content is Map<String, dynamic>) {
        directRoomsByPeer = _parseDirectMap(content);
      } else if (type == 'm.ignored_user_list' &&
          content is Map<String, dynamic>) {
        final rawIgnored = content['ignored_users'];
        if (rawIgnored is Map<String, dynamic>) {
          ignoredUsers = rawIgnored.keys.toSet();
        }
      }
    }

    final rooms = data['rooms'] as Map<String, dynamic>? ?? const {};

    final joinedRooms = <String, MatrixJoinedRoom>{};
    final rawJoin = rooms['join'] as Map<String, dynamic>? ?? const {};
    for (final entry in rawJoin.entries) {
      final roomId = entry.key;
      final roomData = entry.value;
      if (roomData is! Map<String, dynamic>) continue;

      final members = <String, MatrixMemberProfile>{};
      final stateEvents =
          (roomData['state'] as Map<String, dynamic>?)?['events']
              as List<dynamic>? ??
          const [];
      for (final rawEv in stateEvents.whereType<Map<String, dynamic>>()) {
        _collectMemberProfile(MatrixTimelineEvent.fromJson(rawEv), members);
      }

      final timelineObj =
          roomData['timeline'] as Map<String, dynamic>? ?? const {};
      final rawTimeline = timelineObj['events'] as List<dynamic>? ?? const [];
      final timeline = <MatrixTimelineEvent>[];
      for (final rawEv in rawTimeline.whereType<Map<String, dynamic>>()) {
        final ev = MatrixTimelineEvent.fromJson(rawEv);
        _collectMemberProfile(ev, members);
        timeline.add(ev);
      }

      final unreadNotifs =
          roomData['unread_notifications'] as Map<String, dynamic>? ?? const {};
      final unreadCount =
          (unreadNotifs['notification_count'] as num?)?.toInt() ?? 0;

      joinedRooms[roomId] = MatrixJoinedRoom(
        roomId: roomId,
        members: members,
        timeline: timeline,
        prevBatch: timelineObj['prev_batch']?.toString(),
        limited: timelineObj['limited'] == true,
        unreadCount: unreadCount,
      );
    }

    final invitedRooms = <String, MatrixInvitedRoom>{};
    final rawInvite = rooms['invite'] as Map<String, dynamic>? ?? const {};
    for (final entry in rawInvite.entries) {
      final roomId = entry.key;
      final roomData = entry.value;
      if (roomData is! Map<String, dynamic>) continue;

      final inviteStateEvents =
          (roomData['invite_state'] as Map<String, dynamic>?)?['events']
              as List<dynamic>? ??
          const [];
      var inviterMxid = '';
      String? inviterDisplayName;
      var isDirect = false;
      for (final rawEv in inviteStateEvents.whereType<Map<String, dynamic>>()) {
        final ev = MatrixTimelineEvent.fromJson(rawEv);
        if (ev.type == 'm.room.member') {
          if (ev.content['is_direct'] == true) {
            isDirect = true;
          }
          if (ev.sender.isNotEmpty && ev.stateKey != ev.sender) {
            // Invite event sent by inviter for us.
            inviterMxid = ev.sender;
          } else if (ev.stateKey == ev.sender &&
              ev.content['membership']?.toString() == 'join') {
            inviterMxid = ev.sender;
            inviterDisplayName = ev.content['displayname']?.toString();
          }
        }
      }
      if (inviterMxid.isNotEmpty) {
        invitedRooms[roomId] = MatrixInvitedRoom(
          roomId: roomId,
          inviterMxid: inviterMxid,
          inviterDisplayName: inviterDisplayName,
          isDirect: isDirect,
        );
      }
    }

    final rawLeave = rooms['leave'] as Map<String, dynamic>? ?? const {};
    final leftRoomIds = rawLeave.keys.toSet();

    return MatrixSyncResult(
      nextBatch: nextBatch,
      joinedRooms: joinedRooms,
      invitedRooms: invitedRooms,
      leftRoomIds: leftRoomIds,
      directRoomsByPeer: directRoomsByPeer,
      ignoredUsers: ignoredUsers,
    );
  }

  void _collectMemberProfile(
    MatrixTimelineEvent ev,
    Map<String, MatrixMemberProfile> members,
  ) {
    if (ev.type != 'm.room.member') return;
    final target = ev.stateKey;
    if (target == null || target.isEmpty) return;
    members[target] = MatrixMemberProfile(
      mxid: target,
      membership: ev.content['membership']?.toString() ?? 'leave',
      displayName: ev.content['displayname']?.toString(),
      avatarMxcUrl: ev.content['avatar_url']?.toString(),
    );
  }

  Map<String, List<String>> _parseDirectMap(Map<String, dynamic>? raw) {
    if (raw == null) return const {};
    final out = <String, List<String>>{};
    for (final entry in raw.entries) {
      if (entry.value is List) {
        final rooms = (entry.value as List)
            .map((e) => e.toString())
            .where((e) => e.isNotEmpty)
            .toList();
        if (rooms.isNotEmpty) {
          out[entry.key] = rooms;
        }
      }
    }
    return out;
  }

  MatrixApiError _mapDioError(DioException error) {
    final status = error.response?.statusCode ?? 0;
    final data = error.response?.data;
    if (data is Map<String, dynamic>) {
      final errcode = data['errcode']?.toString() ?? '';
      final msg =
          data['error']?.toString() ?? error.message ?? 'Kesalahan server Matrix.';
      return MatrixApiError(statusCode: status, errcode: errcode, message: msg);
    }
    return MatrixApiError(
      statusCode: status,
      errcode: '',
      message: error.message ?? 'Gagal terhubung ke server chat Matrix.',
    );
  }
}
