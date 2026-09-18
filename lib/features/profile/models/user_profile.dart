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
  });

  factory UserProfile.fromJson(Map<String, dynamic> json) {
    return UserProfile(
      id: json['id']?.toString() ?? '',
      username: json['username']?.toString() ?? '',
      displayName: json['display_name']?.toString(),
      bio: json['bio']?.toString(),
      avatarUrl: json['avatar_url']?.toString(),
      isPrivate: json['is_private'] == true,
      isActive: json['is_active'] != false,
      createdAt: DateTime.tryParse(json['created_at']?.toString() ?? ''),
      isFollowing: json['is_following'] as bool?,
      followerCount: (json['follower_count'] as num?)?.toInt(),
      followingCount: (json['following_count'] as num?)?.toInt(),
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
}
