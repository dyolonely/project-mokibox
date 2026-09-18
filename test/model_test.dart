import 'package:flutter_test/flutter_test.dart';

import 'package:mokibox/core/network/api_envelope.dart';
import 'package:mokibox/features/feed/models/video.dart';
import 'package:mokibox/features/profile/models/user_profile.dart';
import 'package:mokibox/features/social/models/social_models.dart';
import 'package:mokibox/features/upload/data/upload_service.dart';
import 'package:mokibox/features/notifications/models/notification.dart';

void main() {
  test('UserProfile membaca response snake_case dan field nullable', () {
    final profile = UserProfile.fromJson({
      'id': 'user-1',
      'username': 'suna',
      'display_name': 'Suna',
      'bio': null,
      'avatar_url': null,
      'is_private': false,
      'is_active': true,
      'created_at': '2026-09-17T10:00:00Z',
      'is_following': true,
      'follower_count': 4,
      'following_count': 7,
    });

    expect(profile.username, 'suna');
    expect(profile.bio, isNull);
    expect(profile.isFollowing, isTrue);
    expect(profile.followerCount, 4);
  });

  test('Video membaca nested user dan media nullable', () {
    final video = Video.fromJson({
      'id': 'video-1',
      'user_id': 'user-1',
      'title': 'Tes',
      'description': null,
      'duration_seconds': null,
      'status': 'PROCESSING',
      'retry_count': 0,
      'likes_count': 2,
      'views_count': 8,
      'comments_count': 0,
      'created_at': '2026-09-17T10:00:00Z',
      'thumbnail_url': null,
      'hls_playlist_url': null,
      'liked_by_me': false,
      'is_owner': true,
      'user': {
        'id': 'user-1',
        'username': 'suna',
        'display_name': 'Suna',
        'avatar_url': null,
        'is_private': false,
      },
    });

    expect(video.status, 'PROCESSING');
    expect(video.durationSeconds, isNull);
    expect(video.hlsPlaylistUrl, isNull);
    expect(video.user?.username, 'suna');
  });

  test('PaginatedResponse mempertahankan next_cursor opaque', () {
    final page = PaginatedResponse.fromJson({
      'data': [
        {'id': 'video-1'},
      ],
      'pagination': {'next_cursor': 'opaque-cursor'},
    }, (value) => (value as Map<String, dynamic>)['id'] as String);

    expect(page.data, ['video-1']);
    expect(page.nextCursor, 'opaque-cursor');
  });

  test('social models membaca hasil like, follow, dan reply', () {
    final like = LikeResult.fromJson({
      'video_id': 'video-1',
      'liked': true,
      'likes_count': 3,
    });
    final follow = FollowResult.fromJson({
      'follower_id': 'user-1',
      'followee_id': 'user-2',
      'is_following': true,
    });
    final comment = Comment.fromJson({
      'id': 'comment-1',
      'video_id': 'video-1',
      'user_id': 'user-2',
      'parent_id': 'comment-0',
      'content': 'Balasan',
      'created_at': '2026-09-17T10:00:00Z',
    });

    expect(like.likesCount, 3);
    expect(follow.isFollowing, isTrue);
    expect(comment.parentId, 'comment-0');
  });

  test('upload models membaca intent dan status processing', () {
    final intent = UploadIntent.fromJson({
      'video_id': 'video-1',
      'r2_key': 'uploads/user-1/video-1/source.mp4',
      'http_method': 'PUT',
      'upload_url': 'https://storage.example/upload',
      'upload_headers': {'Content-Type': 'application/octet-stream'},
      'min_size_bytes': 1024,
      'max_size_bytes': 200000000,
      'expires_at': '2026-09-17T10:00:00Z',
    });
    final confirmation = UploadConfirmation.fromJson({
      'video_id': 'video-1',
      'status': 'PROCESSING',
      'retry_count': 0,
    });
    final status = VideoStatus.fromJson({
      'id': 'video-1',
      'status': 'READY',
      'retry_count': 0,
      'duration_seconds': 12,
    });

    expect(intent.uploadHeaders['Content-Type'], 'application/octet-stream');
    expect(intent.maxSizeBytes, 200000000);
    expect(confirmation.status, 'PROCESSING');
    expect(status.durationSeconds, 12);
  });

  test('notification mempertahankan payload opaque dan unread state', () {
    final notification = NotificationItem.fromJson({
      'id': 'notification-1',
      'user_id': 'user-1',
      'actor_id': 'user-2',
      'type': 'comment',
      'payload': {'video_id': 'video-1', 'comment_id': 'comment-1'},
      'is_read': false,
      'created_at': '2026-09-17T10:00:00Z',
    });

    expect(notification.type, 'comment');
    expect(notification.payload['video_id'], 'video-1');
    expect(notification.isRead, isFalse);
  });
}
