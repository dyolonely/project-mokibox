import '../../../core/network/api_envelope.dart';

class UserSummary {
  const UserSummary({
    required this.id,
    required this.username,
    required this.isPrivate,
    this.displayName,
    this.avatarUrl,
  });

  factory UserSummary.fromJson(Map<String, dynamic> json) => UserSummary(
    id:
        json['id']?.toString() ??
        json['user_id']?.toString() ??
        json['userId']?.toString() ??
        '',
    username: json['username']?.toString() ?? '',
    displayName:
        json['display_name']?.toString() ??
        json['displayName']?.toString() ??
        json['name']?.toString(),
    avatarUrl:
        json['avatar_url']?.toString() ??
        json['avatarUrl']?.toString() ??
        json['picture']?.toString(),
    isPrivate: json['is_private'] == true || json['isPrivate'] == true,
  );

  final String id;
  final String username;
  final String? displayName;
  final String? avatarUrl;
  final bool isPrivate;
}

class Video {
  const Video({
    required this.id,
    required this.userId,
    required this.status,
    required this.retryCount,
    required this.likesCount,
    required this.viewsCount,
    required this.commentsCount,
    required this.createdAt,
    required this.likedByMe,
    required this.isOwner,
    this.title,
    this.description,
    this.durationSeconds,
    this.thumbnailUrl,
    this.hlsPlaylistUrl,
    this.user,
    this.hashtags = const [],
    this.canDownload = false,
    this.allowDownload,
    this.shareUrl,
  });

  factory Video.fromJson(Map<String, dynamic> json) {
    final stats = json['stats'] is Map<String, dynamic>
        ? json['stats'] as Map<String, dynamic>
        : null;
    final counts = json['counts'] is Map<String, dynamic>
        ? json['counts'] as Map<String, dynamic>
        : null;

    final likes =
        (json['likes_count'] as num?)?.toInt() ??
        (json['like_count'] as num?)?.toInt() ??
        (json['likesCount'] as num?)?.toInt() ??
        (json['likeCount'] as num?)?.toInt() ??
        (json['likes'] as num?)?.toInt() ??
        (stats?['likes_count'] as num?)?.toInt() ??
        (stats?['likes'] as num?)?.toInt() ??
        (counts?['likes_count'] as num?)?.toInt() ??
        (counts?['likes'] as num?)?.toInt() ??
        0;

    final comments =
        (json['comments_count'] as num?)?.toInt() ??
        (json['comment_count'] as num?)?.toInt() ??
        (json['commentsCount'] as num?)?.toInt() ??
        (json['commentCount'] as num?)?.toInt() ??
        (json['comments'] as num?)?.toInt() ??
        (stats?['comments_count'] as num?)?.toInt() ??
        (stats?['comments'] as num?)?.toInt() ??
        (counts?['comments_count'] as num?)?.toInt() ??
        (counts?['comments'] as num?)?.toInt() ??
        0;

    final views =
        (json['views_count'] as num?)?.toInt() ??
        (json['view_count'] as num?)?.toInt() ??
        (json['viewsCount'] as num?)?.toInt() ??
        (json['viewCount'] as num?)?.toInt() ??
        (json['views'] as num?)?.toInt() ??
        (stats?['views_count'] as num?)?.toInt() ??
        (stats?['views'] as num?)?.toInt() ??
        (counts?['views_count'] as num?)?.toInt() ??
        (counts?['views'] as num?)?.toInt() ??
        0;

    final liked =
        json['liked_by_me'] == true ||
        json['likedByMe'] == true ||
        json['is_liked'] == true ||
        json['isLiked'] == true ||
        json['liked'] == true;

    final owner =
        json['is_owner'] == true ||
        json['isOwner'] == true ||
        json['is_mine'] == true;

    final rawHashtags = json['hashtags'];
    final hashtags = rawHashtags is List
        ? rawHashtags
            .map((e) => e?.toString().trim() ?? '')
            .where((e) => e.isNotEmpty)
            .toList()
        : const <String>[];

    final canDownload =
        json['can_download'] == true || json['canDownload'] == true;
    final allowDownloadRaw =
        json['allow_download'] ?? json['allowDownload'];
    final allowDownload = allowDownloadRaw is bool ? allowDownloadRaw : null;
    final shareUrlRaw =
        json['share_url']?.toString() ?? json['shareUrl']?.toString();
    final shareUrl =
        (shareUrlRaw != null && shareUrlRaw.trim().isNotEmpty)
        ? shareUrlRaw.trim()
        : null;

    return Video(
      id: json['id']?.toString() ?? '',
      userId: json['user_id']?.toString() ?? json['userId']?.toString() ?? '',
      title: json['title']?.toString(),
      description: json['description']?.toString(),
      durationSeconds:
          (json['duration_seconds'] as num?)?.toInt() ??
          (json['durationSeconds'] as num?)?.toInt() ??
          (json['duration'] as num?)?.toInt(),
      status: json['status']?.toString() ?? 'UNKNOWN',
      retryCount: (json['retry_count'] as num?)?.toInt() ?? 0,
      likesCount: likes,
      viewsCount: views,
      commentsCount: comments,
      createdAt: DateTime.tryParse(
        json['created_at']?.toString() ?? json['createdAt']?.toString() ?? '',
      ),
      thumbnailUrl:
          json['thumbnail_url']?.toString() ??
          json['thumbnailUrl']?.toString() ??
          json['cover_url']?.toString() ??
          json['coverUrl']?.toString() ??
          json['poster_url']?.toString() ??
          json['posterUrl']?.toString() ??
          json['poster']?.toString() ??
          json['cover']?.toString() ??
          json['thumbnail']?.toString() ??
          json['preview_url']?.toString() ??
          json['previewUrl']?.toString(),
      hlsPlaylistUrl:
          json['hls_playlist_url']?.toString() ??
          json['hlsPlaylistUrl']?.toString() ??
          json['playlist_url']?.toString() ??
          json['playlistUrl']?.toString() ??
          json['playback_url']?.toString() ??
          json['playbackUrl']?.toString() ??
          json['stream_url']?.toString() ??
          json['streamUrl']?.toString() ??
          json['video_url']?.toString() ??
          json['videoUrl']?.toString() ??
          json['url']?.toString() ??
          json['source_url']?.toString() ??
          json['sourceUrl']?.toString(),
      likedByMe: liked,
      isOwner: owner,
      user: (json['user'] is Map<String, dynamic>)
          ? UserSummary.fromJson(json['user'] as Map<String, dynamic>)
          : null,
      hashtags: hashtags,
      canDownload: canDownload,
      allowDownload: allowDownload,
      shareUrl: shareUrl,
    );
  }

  final String id;
  final String userId;
  final String? title;
  final String? description;
  final int? durationSeconds;
  final String status;
  final int retryCount;
  final int likesCount;
  final int viewsCount;
  final int commentsCount;
  final DateTime? createdAt;
  final String? thumbnailUrl;
  final String? hlsPlaylistUrl;
  final bool likedByMe;
  final bool isOwner;
  final UserSummary? user;
  final List<String> hashtags;
  final bool canDownload;
  final bool? allowDownload;
  final String? shareUrl;

  Video copyWith({
    int? likesCount,
    int? commentsCount,
    int? viewsCount,
    bool? likedByMe,
    bool? canDownload,
    bool? allowDownload,
    String? shareUrl,
    List<String>? hashtags,
    UserSummary? user,
  }) {
    return Video(
      id: id,
      userId: userId,
      title: title,
      description: description,
      durationSeconds: durationSeconds,
      status: status,
      retryCount: retryCount,
      likesCount: likesCount ?? this.likesCount,
      viewsCount: viewsCount ?? this.viewsCount,
      commentsCount: commentsCount ?? this.commentsCount,
      createdAt: createdAt,
      thumbnailUrl: thumbnailUrl,
      hlsPlaylistUrl: hlsPlaylistUrl,
      likedByMe: likedByMe ?? this.likedByMe,
      isOwner: isOwner,
      user: user ?? this.user,
      hashtags: hashtags ?? this.hashtags,
      canDownload: canDownload ?? this.canDownload,
      allowDownload: allowDownload ?? this.allowDownload,
      shareUrl: shareUrl ?? this.shareUrl,
    );
  }
}

class VideoDownloadInfo {
  const VideoDownloadInfo({
    required this.videoId,
    required this.downloadUrl,
    required this.filename,
    required this.sizeBytes,
    required this.expiresInSeconds,
  });

  factory VideoDownloadInfo.fromJson(Map<String, dynamic> json) =>
      VideoDownloadInfo(
        videoId: json['video_id']?.toString() ?? '',
        downloadUrl: json['download_url']?.toString() ?? '',
        filename: json['filename']?.toString() ?? 'mokibox-video.mp4',
        sizeBytes: (json['size_bytes'] as num?)?.toInt() ?? 0,
        expiresInSeconds: (json['expires_in_seconds'] as num?)?.toInt() ?? 0,
      );

  final String videoId;
  final String downloadUrl;
  final String filename;
  final int sizeBytes;
  final int expiresInSeconds;
}

class DownloadPermissionResult {
  const DownloadPermissionResult({
    required this.videoId,
    required this.allowDownload,
  });

  factory DownloadPermissionResult.fromJson(Map<String, dynamic> json) =>
      DownloadPermissionResult(
        videoId: json['video_id']?.toString() ?? '',
        allowDownload: json['allow_download'] == true,
      );

  final String videoId;
  final bool allowDownload;
}

typedef VideoPage = PaginatedResponse<Video>;
