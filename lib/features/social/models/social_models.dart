import '../../../core/network/api_envelope.dart';
import '../../feed/models/video.dart';

class LikeResult {
  const LikeResult({
    required this.videoId,
    required this.liked,
    required this.likesCount,
  });

  factory LikeResult.fromJson(Map<String, dynamic> json) => LikeResult(
    videoId: json['video_id']?.toString() ?? json['videoId']?.toString() ?? '',
    liked: json['liked'] == true || json['is_liked'] == true || json['isLiked'] == true,
    likesCount: (json['likes_count'] as num?)?.toInt() ??
        (json['like_count'] as num?)?.toInt() ??
        (json['likesCount'] as num?)?.toInt() ??
        (json['likeCount'] as num?)?.toInt() ??
        (json['likes'] as num?)?.toInt() ??
        0,
  );

  final String videoId;
  final bool liked;
  final int likesCount;
}

class FollowResult {
  const FollowResult({
    required this.followerId,
    required this.followeeId,
    required this.isFollowing,
  });

  factory FollowResult.fromJson(Map<String, dynamic> json) => FollowResult(
    followerId: json['follower_id']?.toString() ?? json['followerId']?.toString() ?? '',
    followeeId: json['followee_id']?.toString() ?? json['followeeId']?.toString() ?? '',
    isFollowing: json['is_following'] == true || json['isFollowing'] == true,
  );

  final String followerId;
  final String followeeId;
  final bool isFollowing;
}

class FollowListItem {
  const FollowListItem({required this.user, this.createdAt});

  factory FollowListItem.fromJson(Map<String, dynamic> json) => FollowListItem(
    user: json['user'] is Map<String, dynamic>
        ? UserSummary.fromJson(json['user'] as Map<String, dynamic>)
        : UserSummary.fromJson(json),
    createdAt: DateTime.tryParse(json['created_at']?.toString() ?? json['createdAt']?.toString() ?? ''),
  );

  final UserSummary user;
  final DateTime? createdAt;
}

class Comment {
  const Comment({
    required this.id,
    required this.videoId,
    required this.userId,
    required this.content,
    required this.createdAt,
    this.parentId,
    this.user,
  });

  factory Comment.fromJson(Map<String, dynamic> json) {
    final rawUser = json['user'] ?? json['author'] ?? json['creator'];
    return Comment(
      id: json['id']?.toString() ?? json['comment_id']?.toString() ?? json['commentId']?.toString() ?? '',
      videoId: json['video_id']?.toString() ?? json['videoId']?.toString() ?? '',
      userId: json['user_id']?.toString() ??
          json['userId']?.toString() ??
          json['author_id']?.toString() ??
          '',
      parentId: json['parent_id']?.toString() ?? json['parentId']?.toString(),
      content: json['content']?.toString() ??
          json['text']?.toString() ??
          json['body']?.toString() ??
          json['message']?.toString() ??
          '',
      createdAt: DateTime.tryParse(
        json['created_at']?.toString() ?? json['createdAt']?.toString() ?? '',
      ),
      user: rawUser is Map<String, dynamic>
          ? UserSummary.fromJson(rawUser)
          : null,
    );
  }

  final String id;
  final String videoId;
  final String userId;
  final String? parentId;
  final String content;
  final DateTime? createdAt;
  final UserSummary? user;
}

typedef CommentPage = PaginatedResponse<Comment>;
