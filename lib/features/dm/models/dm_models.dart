enum DmMessageStatus { sending, sent, failed, received }

class MatrixSession {
  const MatrixSession({
    required this.homeserverUrl,
    required this.userId,
    required this.accessToken,
    required this.deviceId,
  });

  factory MatrixSession.fromJson(Map<String, dynamic> json) => MatrixSession(
    homeserverUrl: json['homeserver_url']?.toString() ?? '',
    userId: json['user_id']?.toString() ?? '',
    accessToken: json['access_token']?.toString() ?? '',
    deviceId: json['device_id']?.toString() ?? '',
  );

  Map<String, dynamic> toJson() => {
    'homeserver_url': homeserverUrl,
    'user_id': userId,
    'access_token': accessToken,
    'device_id': deviceId,
  };

  bool get isValid =>
      homeserverUrl.isNotEmpty && userId.isNotEmpty && accessToken.isNotEmpty;

  final String homeserverUrl;
  final String userId;
  final String accessToken;
  final String deviceId;
}

class MatrixApiError implements Exception {
  const MatrixApiError({
    required this.statusCode,
    required this.errcode,
    required this.message,
  });

  final int statusCode;
  final String errcode;
  final String message;

  bool get isUnauthorized =>
      statusCode == 401 ||
      errcode == 'M_UNKNOWN_TOKEN' ||
      errcode == 'M_MISSING_TOKEN';

  @override
  String toString() =>
      errcode.isEmpty ? message : 'Matrix error ($errcode): $message';
}

class MatrixMemberProfile {
  const MatrixMemberProfile({
    required this.mxid,
    required this.membership,
    this.displayName,
    this.avatarMxcUrl,
  });

  final String mxid;
  final String membership;
  final String? displayName;
  final String? avatarMxcUrl;
}

class MatrixTimelineEvent {
  const MatrixTimelineEvent({
    required this.eventId,
    required this.type,
    required this.sender,
    required this.originServerTs,
    required this.content,
    this.stateKey,
  });

  factory MatrixTimelineEvent.fromJson(Map<String, dynamic> json) =>
      MatrixTimelineEvent(
        eventId: json['event_id']?.toString() ?? '',
        type: json['type']?.toString() ?? '',
        sender: json['sender']?.toString() ?? '',
        originServerTs: DateTime.fromMillisecondsSinceEpoch(
          (json['origin_server_ts'] as num?)?.toInt() ?? 0,
        ),
        content: json['content'] is Map<String, dynamic>
            ? json['content'] as Map<String, dynamic>
            : const {},
        stateKey: json['state_key']?.toString(),
      );

  final String eventId;
  final String type;
  final String sender;
  final DateTime originServerTs;
  final Map<String, dynamic> content;
  final String? stateKey;
}

class MatrixJoinedRoom {
  const MatrixJoinedRoom({
    required this.roomId,
    required this.members,
    required this.timeline,
    this.prevBatch,
    this.limited = false,
    this.unreadCount = 0,
  });

  final String roomId;
  final Map<String, MatrixMemberProfile> members;
  final List<MatrixTimelineEvent> timeline;
  final String? prevBatch;
  final bool limited;
  final int unreadCount;
}

class MatrixInvitedRoom {
  const MatrixInvitedRoom({
    required this.roomId,
    required this.inviterMxid,
    this.inviterDisplayName,
    this.isDirect = false,
  });

  final String roomId;
  final String inviterMxid;
  final String? inviterDisplayName;
  final bool isDirect;
}

class MatrixSyncResult {
  const MatrixSyncResult({
    required this.nextBatch,
    this.joinedRooms = const {},
    this.invitedRooms = const {},
    this.leftRoomIds = const {},
    this.directRoomsByPeer,
    this.ignoredUsers,
  });

  final String nextBatch;
  final Map<String, MatrixJoinedRoom> joinedRooms;
  final Map<String, MatrixInvitedRoom> invitedRooms;
  final Set<String> leftRoomIds;
  final Map<String, List<String>>? directRoomsByPeer;
  final Set<String>? ignoredUsers;
}

class DmMessage {
  const DmMessage({
    required this.id,
    required this.clientMessageId,
    required this.conversationUserId,
    required this.senderUserId,
    required this.text,
    required this.sentAt,
    required this.isOutgoing,
    required this.status,
    this.roomId,
    this.listingId,
    this.listingTitle,
    this.errorMessage,
    this.isUndecryptable = false,
  });

  factory DmMessage.fromJson(Map<String, dynamic> json) => DmMessage(
    id: json['id']?.toString() ?? '',
    clientMessageId: json['client_message_id']?.toString() ?? '',
    conversationUserId: json['conversation_user_id']?.toString() ?? '',
    senderUserId: json['sender_user_id']?.toString() ?? '',
    roomId: json['room_id']?.toString(),
    text: json['text']?.toString() ?? '',
    sentAt:
        DateTime.tryParse(json['sent_at']?.toString() ?? '') ??
        DateTime.fromMillisecondsSinceEpoch(0),
    isOutgoing: json['is_outgoing'] == true,
    status: DmMessageStatus.values.firstWhere(
      (s) => s.name == json['status']?.toString(),
      orElse: () => DmMessageStatus.sent,
    ),
    listingId: json['listing_id']?.toString(),
    listingTitle: json['listing_title']?.toString(),
    errorMessage: json['error_message']?.toString(),
    isUndecryptable: json['is_undecryptable'] == true,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'client_message_id': clientMessageId,
    'conversation_user_id': conversationUserId,
    'sender_user_id': senderUserId,
    if (roomId != null) 'room_id': roomId,
    'text': text,
    'sent_at': sentAt.toIso8601String(),
    'is_outgoing': isOutgoing,
    'status': status.name,
    if (listingId != null) 'listing_id': listingId,
    if (listingTitle != null) 'listing_title': listingTitle,
    if (errorMessage != null) 'error_message': errorMessage,
    'is_undecryptable': isUndecryptable,
  };

  DmMessage copyWith({
    String? id,
    String? roomId,
    DmMessageStatus? status,
    String? errorMessage,
    bool clearError = false,
  }) => DmMessage(
    id: id ?? this.id,
    clientMessageId: clientMessageId,
    conversationUserId: conversationUserId,
    senderUserId: senderUserId,
    roomId: roomId ?? this.roomId,
    text: text,
    sentAt: sentAt,
    isOutgoing: isOutgoing,
    status: status ?? this.status,
    listingId: listingId,
    listingTitle: listingTitle,
    errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    isUndecryptable: isUndecryptable,
  );

  final String id;
  final String clientMessageId;
  final String conversationUserId;
  final String senderUserId;
  final String? roomId;
  final String text;
  final DateTime sentAt;
  final bool isOutgoing;
  final DmMessageStatus status;
  final String? listingId;
  final String? listingTitle;
  final String? errorMessage;
  final bool isUndecryptable;
}

class DmConversation {
  const DmConversation({
    required this.peerUserId,
    required this.peerUsername,
    required this.lastMessageAt,
    this.peerMxid,
    this.roomId,
    this.peerDisplayName,
    this.peerAvatarUrl,
    this.lastMessageText = '',
    this.unreadCount = 0,
    this.isBlockedByMe = false,
    this.listingId,
    this.listingTitle,
  });

  factory DmConversation.fromJson(Map<String, dynamic> json) => DmConversation(
    peerUserId: json['peer_user_id']?.toString() ?? '',
    peerMxid: json['peer_mxid']?.toString(),
    roomId: json['room_id']?.toString(),
    peerUsername: json['peer_username']?.toString() ?? '',
    peerDisplayName: json['peer_display_name']?.toString(),
    peerAvatarUrl: json['peer_avatar_url']?.toString(),
    lastMessageText: json['last_message_text']?.toString() ?? '',
    lastMessageAt:
        DateTime.tryParse(json['last_message_at']?.toString() ?? '') ??
        DateTime.fromMillisecondsSinceEpoch(0),
    unreadCount: (json['unread_count'] as num?)?.toInt() ?? 0,
    isBlockedByMe: json['is_blocked_by_me'] == true,
    listingId: json['listing_id']?.toString(),
    listingTitle: json['listing_title']?.toString(),
  );

  Map<String, dynamic> toJson() => {
    'peer_user_id': peerUserId,
    if (peerMxid != null) 'peer_mxid': peerMxid,
    if (roomId != null) 'room_id': roomId,
    'peer_username': peerUsername,
    if (peerDisplayName != null) 'peer_display_name': peerDisplayName,
    if (peerAvatarUrl != null) 'peer_avatar_url': peerAvatarUrl,
    'last_message_text': lastMessageText,
    'last_message_at': lastMessageAt.toIso8601String(),
    'unread_count': unreadCount,
    'is_blocked_by_me': isBlockedByMe,
    if (listingId != null) 'listing_id': listingId,
    if (listingTitle != null) 'listing_title': listingTitle,
  };

  String get displayLabel {
    final name = peerDisplayName?.trim();
    if (name != null && name.isNotEmpty) return name;
    if (peerUsername.trim().isNotEmpty) return '@$peerUsername';
    // Matrix ID memakai sub Zitadel (angka), tidak berguna untuk ditampilkan.
    return 'Pengguna tidak dikenal';
  }

  bool matchesPeer(String identifier) {
    if (identifier.isEmpty) return false;
    if (peerUserId == identifier || peerMxid == identifier) return true;
    final clean = identifier.startsWith('@') ? identifier.substring(1) : identifier;
    return peerUsername.isNotEmpty &&
        peerUsername.toLowerCase() == clean.toLowerCase();
  }

  DmConversation copyWith({
    String? peerUserId,
    String? peerMxid,
    String? roomId,
    String? peerUsername,
    String? peerDisplayName,
    String? peerAvatarUrl,
    String? lastMessageText,
    DateTime? lastMessageAt,
    int? unreadCount,
    bool? isBlockedByMe,
    String? listingId,
    String? listingTitle,
  }) => DmConversation(
    peerUserId: peerUserId ?? this.peerUserId,
    peerMxid: peerMxid ?? this.peerMxid,
    roomId: roomId ?? this.roomId,
    peerUsername: peerUsername ?? this.peerUsername,
    peerDisplayName: peerDisplayName ?? this.peerDisplayName,
    peerAvatarUrl: peerAvatarUrl ?? this.peerAvatarUrl,
    lastMessageText: lastMessageText ?? this.lastMessageText,
    lastMessageAt: lastMessageAt ?? this.lastMessageAt,
    unreadCount: unreadCount ?? this.unreadCount,
    isBlockedByMe: isBlockedByMe ?? this.isBlockedByMe,
    listingId: listingId ?? this.listingId,
    listingTitle: listingTitle ?? this.listingTitle,
  );

  final String peerUserId;
  final String? peerMxid;
  final String? roomId;
  final String peerUsername;
  final String? peerDisplayName;
  final String? peerAvatarUrl;
  final String lastMessageText;
  final DateTime lastMessageAt;
  final int unreadCount;
  final bool isBlockedByMe;
  final String? listingId;
  final String? listingTitle;
}

/// Undangan DM masuk yang belum diterima/ditolak. Disimpan lokal karena sync
/// inkremental Matrix tidak mengirim ulang undangan yang sama.
class DmInvite {
  const DmInvite({
    required this.roomId,
    required this.inviterMxid,
    required this.receivedAt,
    this.inviterDisplayName,
    this.peerUserId,
    this.peerUsername = '',
    this.peerAvatarUrl,
  });

  factory DmInvite.fromJson(Map<String, dynamic> json) => DmInvite(
    roomId: json['room_id']?.toString() ?? '',
    inviterMxid: json['inviter_mxid']?.toString() ?? '',
    receivedAt:
        DateTime.tryParse(json['received_at']?.toString() ?? '') ??
        DateTime.fromMillisecondsSinceEpoch(0),
    inviterDisplayName: json['inviter_display_name']?.toString(),
    peerUserId: json['peer_user_id']?.toString(),
    peerUsername: json['peer_username']?.toString() ?? '',
    peerAvatarUrl: json['peer_avatar_url']?.toString(),
  );

  Map<String, dynamic> toJson() => {
    'room_id': roomId,
    'inviter_mxid': inviterMxid,
    'received_at': receivedAt.toIso8601String(),
    if (inviterDisplayName != null) 'inviter_display_name': inviterDisplayName,
    if (peerUserId != null) 'peer_user_id': peerUserId,
    'peer_username': peerUsername,
    if (peerAvatarUrl != null) 'peer_avatar_url': peerAvatarUrl,
  };

  DmInvite copyWith({
    String? inviterDisplayName,
    String? peerUserId,
    String? peerUsername,
    String? peerAvatarUrl,
  }) => DmInvite(
    roomId: roomId,
    inviterMxid: inviterMxid,
    receivedAt: receivedAt,
    inviterDisplayName: inviterDisplayName ?? this.inviterDisplayName,
    peerUserId: peerUserId ?? this.peerUserId,
    peerUsername: peerUsername ?? this.peerUsername,
    peerAvatarUrl: peerAvatarUrl ?? this.peerAvatarUrl,
  );

  String get displayLabel {
    final name = inviterDisplayName?.trim();
    if (name != null && name.isNotEmpty) return name;
    if (peerUsername.trim().isNotEmpty) return '@$peerUsername';
    return 'Pengguna tidak dikenal';
  }

  final String roomId;
  final String inviterMxid;
  final DateTime receivedAt;
  final String? inviterDisplayName;
  final String? peerUserId;
  final String peerUsername;
  final String? peerAvatarUrl;
}
