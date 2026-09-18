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
  });

  factory NotificationItem.fromJson(Map<String, dynamic> json) {
    final rawPayload = json['payload'];
    return NotificationItem(
      id: json['id']?.toString() ?? '',
      userId: json['user_id']?.toString() ?? '',
      actorId: json['actor_id']?.toString() ?? '',
      type: json['type']?.toString() ?? 'unknown',
      payload: rawPayload is Map<String, dynamic> ? rawPayload : const {},
      isRead: json['is_read'] == true,
      createdAt: DateTime.tryParse(json['created_at']?.toString() ?? ''),
    );
  }

  final String id;
  final String userId;
  final String actorId;
  final String type;
  final Map<String, dynamic> payload;
  final bool isRead;
  final DateTime? createdAt;
}

typedef NotificationPage = PaginatedResponse<NotificationItem>;
