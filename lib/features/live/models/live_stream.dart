class LiveStream {
  const LiveStream({
    required this.id,
    required this.hostUserId,
    required this.path,
    required this.title,
    required this.status,
    required this.createdAt,
    required this.isLive,
    this.endedAt,
    this.username,
    this.displayName,
    this.hlsUrl,
    this.webrtcUrl,
    this.replayUrl,
  });

  factory LiveStream.fromJson(Map<String, dynamic> json) => LiveStream(
    id: json['id']?.toString() ?? '',
    hostUserId: json['host_user_id']?.toString() ?? '',
    path: json['path']?.toString() ?? '',
    title: json['title']?.toString() ?? '',
    status: json['status']?.toString() ?? 'created',
    createdAt: DateTime.tryParse(json['created_at']?.toString() ?? '') ?? DateTime.fromMillisecondsSinceEpoch(0),
    isLive: json['is_live'] == true,
    endedAt: DateTime.tryParse(json['ended_at']?.toString() ?? ''),
    username: json['username']?.toString(),
    displayName: json['display_name']?.toString(),
    hlsUrl: json['hls_url']?.toString(),
    webrtcUrl: json['webrtc_url']?.toString(),
    replayUrl: json['replay_url']?.toString(),
  );

  final String id;
  final String hostUserId;
  final String path;
  final String title;
  final String status;
  final DateTime createdAt;
  final DateTime? endedAt;
  final String? username;
  final String? displayName;
  final bool isLive;
  final String? hlsUrl;
  final String? webrtcUrl;
  final String? replayUrl;
}

/// URL publish RTMP untuk library di Android (RootEncoder). `?` sengaja ditulis
/// `%3F`: kalau ditulis biasa, library memecah URL di `?` dan server menerima
/// query `/token=…`, menolak publish, lalu muncul "broken pipe".
String buildPublishUrl(String rtmpUrl, String publishToken) =>
    '${rtmpUrl.replaceFirst(RegExp(r'/+$'), '')}%3Ftoken=${Uri.encodeQueryComponent(publishToken)}';

class LiveCreateData {
  const LiveCreateData({required this.stream, required this.rtmpUrl, required this.publishToken, required this.tokenExpiresAt});
  factory LiveCreateData.fromJson(Map<String, dynamic> json) => LiveCreateData(
    stream: LiveStream.fromJson(json['stream'] as Map<String, dynamic>),
    rtmpUrl: json['rtmp_url']?.toString() ?? '',
    publishToken: json['publish_token']?.toString() ?? '',
    tokenExpiresAt: DateTime.parse(json['token_expires_at'].toString()),
  );
  final LiveStream stream;
  final String rtmpUrl;
  final String publishToken;
  final DateTime tokenExpiresAt;
}

class LiveStopData {
  const LiveStopData({required this.id, required this.status, required this.endedAt});
  factory LiveStopData.fromJson(Map<String, dynamic> json) => LiveStopData(
    id: json['id']?.toString() ?? '',
    status: json['status']?.toString() ?? 'ended',
    endedAt: DateTime.tryParse(json['ended_at']?.toString() ?? '') ?? DateTime.fromMillisecondsSinceEpoch(0),
  );
  final String id;
  final String status;
  final DateTime endedAt;
}
