class UserProfile {
  const UserProfile({
    required this.id,
    required this.username,
    required this.isPrivate,
    required this.isActive,
    required this.createdAt,
    this.displayName,
    this.bio,
    this.avatarUrl,
    this.isFollowing,
    this.followerCount,
    this.followingCount,
    this.usernameChangedAt,
    this.defaultAllowDownload = true,
  });

  factory UserProfile.fromJson(Map<String, dynamic> json) {
    final stats = json['stats'] is Map<String, dynamic>
        ? json['stats'] as Map<String, dynamic>
        : null;
    final counts = json['counts'] is Map<String, dynamic>
        ? json['counts'] as Map<String, dynamic>
        : null;

    final follower = (json['follower_count'] as num?)?.toInt() ??
        (json['followers_count'] as num?)?.toInt() ??
        (json['followerCount'] as num?)?.toInt() ??
        (json['followersCount'] as num?)?.toInt() ??
        (json['followers'] as num?)?.toInt() ??
        (stats?['follower_count'] as num?)?.toInt() ??
        (stats?['followers_count'] as num?)?.toInt() ??
        (stats?['followers'] as num?)?.toInt() ??
        (counts?['follower_count'] as num?)?.toInt() ??
        (counts?['followers_count'] as num?)?.toInt() ??
        (counts?['followers'] as num?)?.toInt();

    final following = (json['following_count'] as num?)?.toInt() ??
        (json['followings_count'] as num?)?.toInt() ??
        (json['followingCount'] as num?)?.toInt() ??
        (json['followingsCount'] as num?)?.toInt() ??
        (json['following'] as num?)?.toInt() ??
        (json['followings'] as num?)?.toInt() ??
        (stats?['following_count'] as num?)?.toInt() ??
        (stats?['followings_count'] as num?)?.toInt() ??
        (stats?['following'] as num?)?.toInt() ??
        (counts?['following_count'] as num?)?.toInt() ??
        (counts?['followings_count'] as num?)?.toInt() ??
        (counts?['following'] as num?)?.toInt();

    final defaultAllowRaw =
        json['default_allow_download'] ?? json['defaultAllowDownload'];

    return UserProfile(
      id: json['id']?.toString() ?? '',
      username: json['username']?.toString() ?? '',
      displayName: () {
        final val = json['display_name']?.toString() ??
            json['displayName']?.toString() ??
            json['name']?.toString();
        return (val != null && val.trim().isNotEmpty) ? val.trim() : null;
      }(),
      bio: json['bio']?.toString(),
      avatarUrl: json['avatar_url']?.toString() ??
          json['avatarUrl']?.toString() ??
          json['picture']?.toString(),
      isPrivate: json['is_private'] == true || json['isPrivate'] == true,
      isActive: json['is_active'] != false && json['isActive'] != false,
      createdAt: DateTime.tryParse(json['created_at']?.toString() ?? json['createdAt']?.toString() ?? ''),
      isFollowing: json['is_following'] as bool? ?? json['isFollowing'] as bool?,
      followerCount: follower ?? 0,
      followingCount: following ?? 0,
      usernameChangedAt: DateTime.tryParse(
        json['username_changed_at']?.toString() ??
            json['usernameChangedAt']?.toString() ??
            '',
      ),
      defaultAllowDownload: defaultAllowRaw is bool ? defaultAllowRaw : true,
    );
  }

  final String id;
  final String username;
  final String? displayName;
  final String? bio;
  final String? avatarUrl;
  final bool isPrivate;
  final bool isActive;
  final DateTime? createdAt;
  final bool? isFollowing;
  final int? followerCount;
  final int? followingCount;
  final DateTime? usernameChangedAt;
  final bool defaultAllowDownload;

  DateTime? get nextUsernameChangeAt =>
      usernameChangedAt?.add(const Duration(days: 7));

  UserProfile copyWith({
    String? username,
    String? displayName,
    String? bio,
    String? avatarUrl,
    bool? isPrivate,
    bool? isActive,
    bool? isFollowing,
    int? followerCount,
    int? followingCount,
    DateTime? usernameChangedAt,
    bool? defaultAllowDownload,
  }) {
    return UserProfile(
      id: id,
      username: username ?? this.username,
      displayName: displayName ?? this.displayName,
      bio: bio ?? this.bio,
      avatarUrl: avatarUrl ?? this.avatarUrl,
      isPrivate: isPrivate ?? this.isPrivate,
      isActive: isActive ?? this.isActive,
      createdAt: createdAt,
      isFollowing: isFollowing ?? this.isFollowing,
      followerCount: followerCount ?? this.followerCount,
      followingCount: followingCount ?? this.followingCount,
      usernameChangedAt: usernameChangedAt ?? this.usernameChangedAt,
      defaultAllowDownload: defaultAllowDownload ?? this.defaultAllowDownload,
    );
  }
}
