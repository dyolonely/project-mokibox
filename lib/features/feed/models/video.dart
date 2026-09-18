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
    id: json['id']?.toString() ?? '',
    username: json['username']?.toString() ?? '',
    displayName: json['display_name']?.toString(),
    avatarUrl: json['avatar_url']?.toString(),
    isPrivate: json['is_private'] == true,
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
  });

  factory Video.fromJson(Map<String, dynamic> json) => Video(
    id: json['id']?.toString() ?? '',
    userId: json['user_id']?.toString() ?? '',
    title: json['title']?.toString(),
    description: json['description']?.toString(),
    durationSeconds: (json['duration_seconds'] as num?)?.toInt(),
    status: json['status']?.toString() ?? 'UNKNOWN',
    retryCount: (json['retry_count'] as num?)?.toInt() ?? 0,
    likesCount: (json['likes_count'] as num?)?.toInt() ?? 0,
    viewsCount: (json['views_count'] as num?)?.toInt() ?? 0,
    commentsCount: (json['comments_count'] as num?)?.toInt() ?? 0,
    createdAt: DateTime.tryParse(json['created_at']?.toString() ?? ''),
    thumbnailUrl: json['thumbnail_url']?.toString(),
    hlsPlaylistUrl: json['hls_playlist_url']?.toString(),
    likedByMe: json['liked_by_me'] == true,
    isOwner: json['is_owner'] == true,
    user: (json['user'] is Map<String, dynamic>)
        ? UserSummary.fromJson(json['user'] as Map<String, dynamic>)
        : null,
  );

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

  Video copyWith({int? likesCount, int? commentsCount, bool? likedByMe}) {
    return Video(
      id: id,
      userId: userId,
      title: title,
      description: description,
      durationSeconds: durationSeconds,
      status: status,
      retryCount: retryCount,
      likesCount: likesCount ?? this.likesCount,
      viewsCount: viewsCount,
      commentsCount: commentsCount ?? this.commentsCount,
      createdAt: createdAt,
      thumbnailUrl: thumbnailUrl,
      hlsPlaylistUrl: hlsPlaylistUrl,
      likedByMe: likedByMe ?? this.likedByMe,
      isOwner: isOwner,
      user: user,
    );
  }
}

typedef VideoPage = PaginatedResponse<Video>;
