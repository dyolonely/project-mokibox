import '../../../core/network/api_client.dart';
import '../../../core/network/api_error.dart';

/// Profil MokiBox milik satu akun Matrix, dari `POST /api/chat/dm` (`peer`)
/// dan `POST /api/chat/resolve` (`users[]`).
class ChatPeer {
  const ChatPeer({
    required this.userId,
    required this.matrixUserId,
    required this.username,
    this.displayName,
    this.avatarUrl,
  });

  factory ChatPeer.fromJson(Map<String, dynamic> json) => ChatPeer(
    userId: json['user_id']?.toString() ?? '',
    matrixUserId: json['matrix_user_id']?.toString() ?? '',
    username: json['username']?.toString() ?? '',
    displayName: _nonEmpty(json['display_name']),
    avatarUrl: _nonEmpty(json['avatar_url']),
  );

  final String userId;
  final String matrixUserId;
  final String username;
  final String? displayName;
  final String? avatarUrl;

  static String? _nonEmpty(Object? value) {
    final text = value?.toString().trim();
    return (text == null || text.isEmpty) ? null : text;
  }
}

class ChatDmResult {
  const ChatDmResult({
    required this.roomId,
    required this.created,
    required this.peer,
  });

  final String roomId;

  /// `true` bila room baru dibuat. Dibedakan lewat field ini, bukan status
  /// code (201 vs 200).
  final bool created;
  final ChatPeer peer;
}

enum ChatDmFailure {
  /// 400 CHAT_SELF
  self,

  /// 400 VALIDATION_ERROR (bug klien)
  validation,

  /// 401 setelah refresh token gagal
  unauthorized,

  /// 404: user tidak ada / diblokir / grant listing tidak ada. Sengaja tidak
  /// dibedakan oleh backend, jadi UI tidak boleh menebak alasannya.
  notFound,

  /// 429
  rateLimited,

  /// 503 CHAT_UNAVAILABLE
  unavailable,

  unknown,
}

class ChatDmException implements Exception {
  const ChatDmException(
    this.failure,
    this.message, {
    this.statusCode,
    this.retryAfter,
  });

  final ChatDmFailure failure;

  /// Pesan siap tampil ke pengguna (Bahasa Indonesia).
  final String message;
  final int? statusCode;
  final int? retryAfter;

  /// Apakah masuk akal menawarkan tombol "Coba lagi".
  bool get retryable => switch (failure) {
    ChatDmFailure.rateLimited ||
    ChatDmFailure.unavailable ||
    ChatDmFailure.unknown => true,
    _ => false,
  };

  factory ChatDmException.fromApiError(ApiError error) {
    final status = error.statusCode;
    final code = error.code.toUpperCase();
    if (status == 429) {
      final wait = error.retryAfter;
      return ChatDmException(
        ChatDmFailure.rateLimited,
        wait != null && wait > 0
            ? 'Terlalu banyak permintaan. Coba lagi dalam $wait detik.'
            : 'Terlalu banyak permintaan. Coba lagi beberapa saat lagi.',
        statusCode: status,
        retryAfter: wait,
      );
    }
    if (status == 400 && code == 'CHAT_SELF') {
      return ChatDmException(
        ChatDmFailure.self,
        'Tidak dapat memulai chat dengan diri sendiri.',
        statusCode: status,
      );
    }
    if (status == 400) {
      return ChatDmException(
        ChatDmFailure.validation,
        'Permintaan chat tidak valid.',
        statusCode: status,
      );
    }
    if (status == 401) {
      return ChatDmException(
        ChatDmFailure.unauthorized,
        'Sesi login berakhir. Silakan masuk kembali.',
        statusCode: status,
      );
    }
    if (status == 404) {
      return ChatDmException(
        ChatDmFailure.notFound,
        'Tidak bisa memulai chat dengan pengguna ini.',
        statusCode: status,
      );
    }
    if (status == 503 || code == 'CHAT_UNAVAILABLE') {
      return ChatDmException(
        ChatDmFailure.unavailable,
        'Chat sedang tidak tersedia. Coba lagi nanti.',
        statusCode: status,
      );
    }
    return ChatDmException(
      ChatDmFailure.unknown,
      status == null
          ? 'Koneksi ke server gagal. Periksa jaringan lalu coba lagi.'
          : 'Chat gagal dimuat. Coba lagi nanti.',
      statusCode: status,
    );
  }

  @override
  String toString() => message;
}

/// Klien untuk endpoint chat di gateway MokiBox. Login dan pengiriman pesan
/// tetap langsung ke homeserver Matrix (lihat `MatrixRepository`).
class ChatApiRepository {
  ChatApiRepository(
    this._api, {
    this.maxUnavailableRetries = 2,
    this.retryDelay = const Duration(seconds: 1),
  });

  /// Batas item per request `POST /api/chat/resolve`.
  static const int resolveBatchSize = 50;

  final ApiClient _api;
  final int maxUnavailableRetries;
  final Duration retryDelay;

  /// `POST /api/chat/dm`. Idempoten: aman dipanggil setiap tombol "Chat"
  /// ditekan. 503 CHAT_UNAVAILABLE di-retry dengan backoff.
  Future<ChatDmResult> startDm({
    required String userId,
    required String accessToken,
    String? listingId,
  }) async {
    final body = <String, dynamic>{
      'user_id': userId,
      if (listingId != null && listingId.isNotEmpty) 'listing_id': listingId,
    };
    for (var attempt = 0; ; attempt++) {
      try {
        final response = await _api.post(
          '/api/chat/dm',
          data: body,
          accessToken: accessToken,
        );
        return _parseDm(response.data);
      } on ApiError catch (error) {
        final mapped = ChatDmException.fromApiError(error);
        if (mapped.failure == ChatDmFailure.unavailable &&
            attempt < maxUnavailableRetries) {
          await Future<void>.delayed(retryDelay * (attempt + 1));
          continue;
        }
        throw mapped;
      }
    }
  }

  /// `POST /api/chat/resolve`: Matrix ID -> profil MokiBox. ID yang tidak
  /// dikenal dilewati server, jadi hasilnya bisa lebih sedikit dari input.
  /// Kunci hasil adalah Matrix ID huruf kecil.
  Future<Map<String, ChatPeer>> resolve(
    Iterable<String> matrixUserIds, {
    required String accessToken,
  }) async {
    final unique = <String>[];
    final seen = <String>{};
    for (final raw in matrixUserIds) {
      final id = raw.trim();
      if (id.isEmpty || !seen.add(id.toLowerCase())) continue;
      unique.add(id);
    }

    final result = <String, ChatPeer>{};
    for (var i = 0; i < unique.length; i += resolveBatchSize) {
      final batch = unique.sublist(
        i,
        i + resolveBatchSize > unique.length
            ? unique.length
            : i + resolveBatchSize,
      );
      try {
        final response = await _api.post(
          '/api/chat/resolve',
          data: {'matrix_user_ids': batch},
          accessToken: accessToken,
        );
        for (final peer in _parseResolve(response.data)) {
          if (peer.matrixUserId.isEmpty) continue;
          result[peer.matrixUserId.toLowerCase()] = peer;
        }
      } on ApiError catch (error) {
        throw ChatDmException.fromApiError(error);
      }
    }
    return result;
  }

  ChatDmResult _parseDm(Object? raw) {
    final data = raw is Map<String, dynamic> ? raw['data'] : null;
    final peerJson = data is Map<String, dynamic> ? data['peer'] : null;
    final roomId = data is Map<String, dynamic>
        ? data['room_id']?.toString() ?? ''
        : '';
    if (data is! Map<String, dynamic> ||
        peerJson is! Map<String, dynamic> ||
        roomId.isEmpty) {
      throw const ChatDmException(
        ChatDmFailure.unknown,
        'Respons chat dari server tidak lengkap.',
      );
    }
    return ChatDmResult(
      roomId: roomId,
      created: data['created'] == true,
      peer: ChatPeer.fromJson(peerJson),
    );
  }

  List<ChatPeer> _parseResolve(Object? raw) {
    final data = raw is Map<String, dynamic> ? raw['data'] : null;
    final users = data is Map<String, dynamic> ? data['users'] : null;
    if (users is! List) return const [];
    return users.whereType<Map<String, dynamic>>().map(ChatPeer.fromJson).toList();
  }
}
