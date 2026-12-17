import '../../../core/network/api_envelope.dart';

class NotificationItem {
  const NotificationItem({
    required this.id,
    required this.userId,
    required this.actorId,
    required this.type,
    required this.payload,
    required this.isRead,
    required this.createdAt,
    this.actorUsername,
    this.actorDisplayName,
    this.actorAvatarUrl,
    this.commentContent,
    this.videoTitle,
  });

  factory NotificationItem.fromJson(Map<String, dynamic> json) {
    final rawPayload = json['payload'];
    final payloadMap = rawPayload is Map<String, dynamic>
        ? rawPayload
        : const <String, dynamic>{};

    final rawActor = json['actor'] ??
        json['user'] ??
        payloadMap['actor'] ??
        payloadMap['user'];
    final actorMap = rawActor is Map<String, dynamic> ? rawActor : null;

    final rawType = json['type']?.toString().toLowerCase().trim() ?? 'unknown';
    final normalizedType = () {
      if (rawType.contains('like')) return 'like';
      if (rawType.contains('comment') ||
          rawType.contains('reply') ||
          rawType.contains('bisikan')) {
        return 'comment';
      }
      if (rawType.contains('follow') || rawType.contains('rekan')) {
        return 'follow';
      }
      return rawType;
    }();

    final username = actorMap?['username']?.toString() ??
        payloadMap['username']?.toString() ??
        payloadMap['actor_username']?.toString() ??
        payloadMap['actor_name']?.toString() ??
        json['actor_username']?.toString() ??
        json['username']?.toString();

    final displayName = actorMap?['display_name']?.toString() ??
        actorMap?['displayName']?.toString() ??
        actorMap?['name']?.toString() ??
        payloadMap['display_name']?.toString() ??
        payloadMap['displayName']?.toString() ??
        payloadMap['name']?.toString() ??
        json['display_name']?.toString();

    final avatar = actorMap?['avatar_url']?.toString() ??
        actorMap?['avatarUrl']?.toString() ??
        payloadMap['avatar_url']?.toString() ??
        payloadMap['avatarUrl']?.toString() ??
        json['avatar_url']?.toString();

    final comment = payloadMap['content']?.toString() ??
        payloadMap['comment']?.toString() ??
        payloadMap['text']?.toString() ??
        payloadMap['message']?.toString();

    final title = payloadMap['video_title']?.toString() ??
        payloadMap['title']?.toString();

    return NotificationItem(
      id: json['id']?.toString() ?? '',
      userId: json['user_id']?.toString() ?? '',
      actorId: json['actor_id']?.toString() ?? '',
      type: normalizedType,
      payload: payloadMap,
      isRead: json['is_read'] == true || json['isRead'] == true,
      createdAt: DateTime.tryParse(
        json['created_at']?.toString() ?? json['createdAt']?.toString() ?? '',
      ),
      actorUsername: username,
      actorDisplayName: displayName,
      actorAvatarUrl: avatar,
      commentContent: comment,
      videoTitle: title,
    );
  }

  final String id;
  final String userId;
  final String actorId;
  final String type;
  final Map<String, dynamic> payload;
  final bool isRead;
  final DateTime? createdAt;
  final String? actorUsername;
  final String? actorDisplayName;
  final String? actorAvatarUrl;
  final String? commentContent;
  final String? videoTitle;
}

typedef NotificationPage = PaginatedResponse<NotificationItem>;
