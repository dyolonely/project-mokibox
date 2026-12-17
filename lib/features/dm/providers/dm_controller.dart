import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../../app/providers.dart';
import '../../../core/network/api_error.dart';
import '../../auth/providers/auth_controller.dart';
import '../../feed/models/video.dart';
import '../data/dm_local_store.dart';
import '../data/dm_repository.dart';
import '../data/matrix_auth_service.dart';
import '../models/dm_models.dart';

final dmRepositoryProvider = Provider<MatrixRepository>(
  (ref) => MatrixRepository(ref.watch(appConfigProvider)),
);

final matrixAuthServiceProvider = Provider<MatrixAuthService>(
  (ref) => const FlutterWebAuthMatrixAuthService(),
);

final dmLocalStoreProvider = Provider<DmLocalStore>(
  (ref) => SecureDmLocalStore(),
);

final dmControllerProvider = NotifierProvider<DmController, DmState>(
  DmController.new,
);

class DmState {
  const DmState({
    this.isAuthenticated = false,
    this.isInitializing = false,
    this.isReady = false,
    this.needsMatrixLogin = false,
    this.isPolling = false,
    this.myUserId,
    this.myMxid,
    this.myDeviceId,
    this.homeserverUrl,
    this.activeConversationUserId,
    this.conversations = const [],
    this.messagesByUser = const {},
    this.errorMessage,
  });

  const DmState.unauthenticated() : this();

  int get totalUnreadCount =>
      conversations.fold(0, (sum, conv) => sum + conv.unreadCount);

  DmConversation? conversationFor(String peerIdentifier) {
    for (final conv in conversations) {
      if (conv.matchesPeer(peerIdentifier)) return conv;
    }
    return null;
  }

  List<DmMessage> messagesFor(String peerIdentifier) {
    final conv = conversationFor(peerIdentifier);
    if (conv != null) {
      final key = conv.peerMxid ?? conv.peerUserId;
      return messagesByUser[key] ??
          messagesByUser[conv.peerUserId] ??
          messagesByUser[peerIdentifier] ??
          const [];
    }
    return messagesByUser[peerIdentifier] ?? const [];
  }

  DmState copyWith({
    bool? isAuthenticated,
    bool? isInitializing,
    bool? isReady,
    bool? needsMatrixLogin,
    bool? isPolling,
    String? myUserId,
    String? myMxid,
    String? myDeviceId,
    String? homeserverUrl,
    String? activeConversationUserId,
    bool clearActiveConversation = false,
    List<DmConversation>? conversations,
    Map<String, List<DmMessage>>? messagesByUser,
    String? errorMessage,
    bool clearError = false,
  }) => DmState(
    isAuthenticated: isAuthenticated ?? this.isAuthenticated,
    isInitializing: isInitializing ?? this.isInitializing,
    isReady: isReady ?? this.isReady,
    needsMatrixLogin: needsMatrixLogin ?? this.needsMatrixLogin,
    isPolling: isPolling ?? this.isPolling,
    myUserId: myUserId ?? this.myUserId,
    myMxid: myMxid ?? this.myMxid,
    myDeviceId: myDeviceId ?? this.myDeviceId,
    homeserverUrl: homeserverUrl ?? this.homeserverUrl,
    activeConversationUserId: clearActiveConversation
        ? null
        : (activeConversationUserId ?? this.activeConversationUserId),
    conversations: conversations ?? this.conversations,
    messagesByUser: messagesByUser ?? this.messagesByUser,
    errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
  );

  final bool isAuthenticated;
  final bool isInitializing;
  final bool isReady;
  final bool needsMatrixLogin;
  final bool isPolling;
  final String? myUserId;
  final String? myMxid;
  final String? myDeviceId;
  final String? homeserverUrl;
  final String? activeConversationUserId;
  final List<DmConversation> conversations;
  final Map<String, List<DmMessage>> messagesByUser;
  final String? errorMessage;
}

class DmController extends Notifier<DmState> {
  static const _maxSeenIds = 1000;
  static const _uuid = Uuid();

  MatrixRepository get _repo => ref.read(dmRepositoryProvider);
  MatrixAuthService get _matrixAuth => ref.read(matrixAuthServiceProvider);
  DmLocalStore get _store => ref.read(dmLocalStoreProvider);

  Future<void> _queue = Future<void>.value();
  Timer? _pollTimer;
  String? _myUserId;
  MatrixSession? _session;
  DmPersistedState _persisted = const DmPersistedState();
  final Set<String> _enrichedMxids = {};
  bool _disposed = false;
  bool _scheduledInit = false;

  @override
  DmState build() {
    _disposed = false;
    ref.onDispose(_disposeResources);

    ref.listen(authControllerProvider, (prev, next) {
      final prevToken = prev?.asData?.value?.accessToken;
      final nextToken = next.asData?.value?.accessToken;
      if (nextToken == null || nextToken.isEmpty) {
        _resetSession();
        state = const DmState.unauthenticated();
      } else if (prevToken == null || prevToken.isEmpty) {
        _scheduleEnsureReady();
      }
    });

    final session = ref.read(authControllerProvider).asData?.value;
    if (session == null || session.accessToken.isEmpty) {
      return const DmState.unauthenticated();
    }
    _scheduleEnsureReady();
    return const DmState(isAuthenticated: true, isInitializing: true);
  }

  void _disposeResources() {
    _disposed = true;
    _pollTimer?.cancel();
    _pollTimer = null;
  }

  void _resetSession() {
    _pollTimer?.cancel();
    _pollTimer = null;
    _myUserId = null;
    _session = null;
    _persisted = const DmPersistedState();
    _enrichedMxids.clear();
    _scheduledInit = false;
  }

  void _scheduleEnsureReady() {
    if (_scheduledInit) return;
    _scheduledInit = true;
    Future.microtask(() async {
      _scheduledInit = false;
      if (!_disposed) {
        await ensureReady();
      }
    });
  }

  Future<T> _synchronized<T>(Future<T> Function() action) {
    final completer = Completer<T>();
    _queue = _queue.then((_) async {
      try {
        completer.complete(await action());
      } catch (e, st) {
        completer.completeError(e, st);
      }
    });
    return completer.future;
  }

  String? _currentAccessToken() =>
      ref.read(authControllerProvider).asData?.value?.accessToken;

  void _restartPollingTimer() {
    _pollTimer?.cancel();
    if (_disposed || !state.isAuthenticated || !state.isReady) {
      return;
    }
    final interval = state.activeConversationUserId != null
        ? const Duration(seconds: 3)
        : const Duration(seconds: 10);
    _pollTimer = Timer.periodic(interval, (_) {
      if (!_disposed && state.isReady && !state.isPolling) {
        pollInbox(silent: true);
      }
    });
  }

  Future<void> ensureReady({bool forcePoll = true}) async {
    final token = _currentAccessToken();
    if (token == null || token.isEmpty) return;

    await _synchronized(() async {
      if (_disposed || !ref.mounted) return;
      await _ensureReadyLocked(token);
      if (!_disposed && ref.mounted && state.isReady && forcePoll) {
        await _pollInboxLocked(token, silent: true);
      }
    });
    if (!_disposed && ref.mounted) {
      _restartPollingTimer();
    }
  }

  Future<void> _ensureReadyLocked(String token) async {
    if (_disposed) return;
    if (state.isReady && _session != null && _myUserId != null) {
      return;
    }

    state = state.copyWith(
      isAuthenticated: true,
      isInitializing: true,
      clearError: true,
    );

    try {
      if (_myUserId == null || _myUserId!.isEmpty) {
        final me = await ref.read(userRepositoryProvider).getMe(token);
        if (_disposed) return;
        _myUserId = me.id;
      }
      final userId = _myUserId!;

      _persisted = await _store.loadState(userId);
      _session ??= await _store.readMatrixSession(userId);

      if (_session == null || !_session!.isValid) {
        _syncStateFromPersisted(
          isInitializing: false,
          isReady: false,
          needsMatrixLogin: true,
        );
        return;
      }

      try {
        final who = await _repo.whoAmI(_session!.accessToken);
        if (_disposed) return;
        if (who.userId.isNotEmpty && who.userId != _session!.userId) {
          _session = MatrixSession(
            homeserverUrl: _session!.homeserverUrl,
            userId: who.userId,
            accessToken: _session!.accessToken,
            deviceId: who.deviceId.isNotEmpty
                ? who.deviceId
                : _session!.deviceId,
          );
          await _store.saveMatrixSession(userId, _session!);
        }
      } on MatrixApiError catch (e) {
        if (e.isUnauthorized) {
          await _store.clearMatrixSession(userId);
          _session = null;
          _syncStateFromPersisted(
            isInitializing: false,
            isReady: false,
            needsMatrixLogin: true,
            errorMessage:
                'Sesi chat Matrix kedaluwarsa. Hubungkan ulang via Zitadel.',
          );
          return;
        }
        rethrow;
      }

      _syncStateFromPersisted(
        isInitializing: false,
        isReady: true,
        needsMatrixLogin: false,
      );
    } catch (error) {
      if (_disposed) return;
      _syncStateFromPersisted(
        isInitializing: false,
        isReady: false,
        needsMatrixLogin: _session == null,
        errorMessage: _friendlyError(error),
      );
    }
  }

  Future<bool> connectMatrix() async {
    final token = _currentAccessToken();
    if (token == null || token.isEmpty) return false;

    final connected = await _synchronized(() async {
      if (_disposed) return false;
      state = state.copyWith(
        isAuthenticated: true,
        isInitializing: true,
        clearError: true,
      );

      try {
        if (_myUserId == null || _myUserId!.isEmpty) {
          final me = await ref.read(userRepositoryProvider).getMe(token);
          if (_disposed) return false;
          _myUserId = me.id;
        }
        final userId = _myUserId!;
        _persisted = await _store.loadState(userId);

        final config = ref.read(appConfigProvider);
        final idpId = await _repo.discoverZitadelIdpId();
        final ssoUrl = _repo.buildSsoUrl(
          idpId: idpId,
          redirectUrl: config.matrixSsoRedirectUri,
        );
        final scheme = Uri.parse(config.matrixSsoRedirectUri).scheme;

        final loginToken = await _matrixAuth.authenticateSso(
          ssoUrl: ssoUrl,
          callbackUrlScheme: scheme,
        );
        final matrixSession = await _repo.loginWithToken(
          loginToken: loginToken,
        );
        if (_disposed) return false;

        final previousSession = await _store.readMatrixSession(userId);
        if (previousSession != null &&
            previousSession.userId != matrixSession.userId) {
          _persisted = const DmPersistedState();
        } else if (previousSession == null) {
          _persisted = _persisted.copyWith(clearNextBatch: true);
        }

        _session = matrixSession;
        await _store.saveMatrixSession(userId, matrixSession);
        await _store.saveState(userId, _persisted);

        _syncStateFromPersisted(
          isInitializing: false,
          isReady: true,
          needsMatrixLogin: false,
        );
        await _pollInboxLocked(token, silent: true);
        return true;
      } catch (e) {
        if (_disposed) return false;
        _syncStateFromPersisted(
          isInitializing: false,
          isReady: false,
          needsMatrixLogin: true,
          errorMessage: _friendlyError(e),
        );
        return false;
      }
    });

    _restartPollingTimer();
    return connected;
  }

  Future<void> disconnectMatrix() async {
    await _synchronized(() async {
      final userId = _myUserId;
      final session = _session;
      if (session != null && session.accessToken.isNotEmpty) {
        await _repo.logout(session.accessToken);
      }
      if (userId != null) {
        await _store.clearMatrixSession(userId);
      }
      _session = null;
      _persisted = _persisted.copyWith(clearNextBatch: true);
      if (userId != null) {
        await _store.saveState(userId, _persisted);
      }
      _syncStateFromPersisted(
        isInitializing: false,
        isReady: false,
        needsMatrixLogin: true,
      );
    });
    _restartPollingTimer();
  }

  Future<void> pollInbox({bool silent = false}) async {
    final token = _currentAccessToken();
    if (token == null || token.isEmpty) return;
    await _synchronized(() async {
      if (!state.isReady) {
        await _ensureReadyLocked(token);
      }
      if (!state.isReady) return;
      await _pollInboxLocked(token, silent: silent);
    });
  }

  Future<void> _pollInboxLocked(String token, {required bool silent}) async {
    if (_disposed || _session == null || _myUserId == null) return;
    final userId = _myUserId!;
    final session = _session!;

    state = state.copyWith(isPolling: true, clearError: silent ? false : true);

    try {
      final isInitialSync =
          _persisted.nextBatch == null || _persisted.nextBatch!.isEmpty;
      final sync = await _repo.sync(
        accessToken: session.accessToken,
        since: _persisted.nextBatch,
        timeoutMs: 0,
      );
      if (_disposed) return;

      var directRooms = Map<String, List<String>>.from(_persisted.directRooms);
      if (sync.directRoomsByPeer != null) {
        directRooms = Map<String, List<String>>.from(sync.directRoomsByPeer!);
      } else if (isInitialSync) {
        try {
          final fetched = await _repo.getDirectRoomsAccountData(
            accessToken: session.accessToken,
            myMxid: session.userId,
          );
          if (fetched.isNotEmpty) {
            directRooms = Map<String, List<String>>.from(fetched);
          }
        } catch (_) {}
      }

      var ignoredMxids = Set<String>.from(_persisted.ignoredMxids);
      if (sync.ignoredUsers != null) {
        ignoredMxids = Set<String>.from(sync.ignoredUsers!);
      }

      var directDirty = false;

      // Auto-join invited rooms (DM invites).
      for (final invite in sync.invitedRooms.values) {
        try {
          await _repo.joinRoom(
            accessToken: session.accessToken,
            roomId: invite.roomId,
          );
          final list = List<String>.from(
            directRooms[invite.inviterMxid] ?? const <String>[],
          );
          if (!list.contains(invite.roomId)) {
            list.insert(0, invite.roomId);
            directRooms[invite.inviterMxid] = list;
            directDirty = true;
          }
        } catch (_) {
          // Best-effort join; will retry on next sync if still invited.
        }
      }

      if (directDirty) {
        try {
          await _repo.setDirectRoomsAccountData(
            accessToken: session.accessToken,
            myMxid: session.userId,
            directMap: directRooms,
          );
        } catch (_) {}
      }

      final convMap = Map<String, DmConversation>.from(_persisted.conversations);
      final messagesMap = Map<String, List<DmMessage>>.from(
        _persisted.messages,
      );
      final seen = List<String>.from(_persisted.seenEventIds);

      // Index room -> peerMxid from m.direct.
      final roomToPeer = <String, String>{};
      for (final entry in directRooms.entries) {
        for (final rId in entry.value) {
          roomToPeer.putIfAbsent(rId, () => entry.key);
        }
      }

      final joinedRoomUpdates = Map<String, MatrixJoinedRoom>.from(
        sync.joinedRooms,
      );
      // If we just joined an invite that wasn't in the same sync response, fetch its recent messages.
      for (final invite in sync.invitedRooms.values) {
        if (joinedRoomUpdates.containsKey(invite.roomId)) continue;
        try {
          final history = await _repo.getRoomMessages(
            accessToken: session.accessToken,
            roomId: invite.roomId,
          );
          joinedRoomUpdates[invite.roomId] = MatrixJoinedRoom(
            roomId: invite.roomId,
            members: {
              invite.inviterMxid: MatrixMemberProfile(
                mxid: invite.inviterMxid,
                membership: 'join',
                displayName: invite.inviterDisplayName,
              ),
            },
            timeline: history.reversed.toList(),
          );
        } catch (_) {}
      }

      for (final room in joinedRoomUpdates.values) {
        final peerMxid = _resolvePeerMxidForRoom(
          room: room,
          myMxid: session.userId,
          roomToPeer: roomToPeer,
        );
        if (peerMxid == null || peerMxid.isEmpty) continue;

        // Ensure m.direct records this 1:1 DM room if not recorded yet.
        final directList = List<String>.from(
          directRooms[peerMxid] ?? const <String>[],
        );
        if (!directList.contains(room.roomId)) {
          directList.insert(0, room.roomId);
          directRooms[peerMxid] = directList;
        }

        final peerProfile = room.members[peerMxid];
        final peerUsername = MatrixRepository.localpartFromMxid(peerMxid);

        // Migrate any pre-existing conversation keyed by UUID/username onto peerMxid.
        var existingConv = convMap[peerMxid];
        if (existingConv == null) {
          String? oldKey;
          for (final entry in convMap.entries) {
            if (entry.value.matchesPeer(peerMxid) ||
                entry.value.matchesPeer(peerUsername)) {
              oldKey = entry.key;
              existingConv = entry.value;
              break;
            }
          }
          if (oldKey != null && oldKey != peerMxid) {
            convMap.remove(oldKey);
            final oldMsgs = messagesMap.remove(oldKey);
            if (oldMsgs != null) {
              messagesMap[peerMxid] = oldMsgs;
            }
          }
        }

        final existingMsgs = List<DmMessage>.from(
          messagesMap[peerMxid] ?? const <DmMessage>[],
        );

        var newIncomingCount = 0;
        String? latestIncomingEventId;
        var lastMessageText = existingConv?.lastMessageText ?? '';
        var lastMessageAt =
            existingConv?.lastMessageAt ??
            DateTime.fromMillisecondsSinceEpoch(0);
        String? lastListingId = existingConv?.listingId;
        String? lastListingTitle = existingConv?.listingTitle;

        for (final ev in room.timeline) {
          if (ev.eventId.isEmpty || seen.contains(ev.eventId)) continue;

          String? text;
          String? listingId;
          String? listingTitle;
          var isUndecryptable = false;

          if (ev.type == 'm.room.message') {
            final msgtype = ev.content['msgtype']?.toString() ?? '';
            final body = ev.content['body']?.toString() ?? '';
            if (body.isEmpty && msgtype.isEmpty) continue;
            text = body.isNotEmpty ? body : '[$msgtype]';
            listingId = ev.content['moki.listing_id']?.toString();
            listingTitle = ev.content['moki.listing_title']?.toString();
          } else if (ev.type == 'm.room.encrypted') {
            text = 'Pesan terenkripsi dari klien Matrix lain (tidak didukung).';
            isUndecryptable = true;
          } else {
            continue;
          }

          seen.add(ev.eventId);
          final isOutgoing = ev.sender == session.userId;

          if (!existingMsgs.any((m) => m.id == ev.eventId)) {
            existingMsgs.add(
              DmMessage(
                id: ev.eventId,
                clientMessageId: ev.eventId,
                conversationUserId: peerMxid,
                senderUserId: ev.sender,
                roomId: room.roomId,
                text: text,
                sentAt: ev.originServerTs,
                isOutgoing: isOutgoing,
                status: isOutgoing
                    ? DmMessageStatus.sent
                    : DmMessageStatus.received,
                listingId: listingId,
                listingTitle: listingTitle,
                isUndecryptable: isUndecryptable,
              ),
            );
          }

          if (!isOutgoing) {
            newIncomingCount++;
            latestIncomingEventId = ev.eventId;
          }

          if (!ev.originServerTs.isBefore(lastMessageAt)) {
            lastMessageText = text;
            lastMessageAt = ev.originServerTs;
          }
          if (listingId != null && listingId.isNotEmpty) {
            lastListingId = listingId;
          }
          if (listingTitle != null && listingTitle.isNotEmpty) {
            lastListingTitle = listingTitle;
          }
        }

        if (existingMsgs.isEmpty && isInitialSync && room.limited && room.prevBatch != null) {
          // Best-effort backfill if limited initial sync had non-message tail events.
          try {
            final older = await _repo.getRoomMessages(
              accessToken: session.accessToken,
              roomId: room.roomId,
              from: room.prevBatch,
              limit: 30,
            );
            for (final ev in older.reversed) {
              if (ev.type != 'm.room.message' ||
                  ev.eventId.isEmpty ||
                  seen.contains(ev.eventId)) {
                continue;
              }
              final body = ev.content['body']?.toString() ?? '';
              if (body.isEmpty) continue;
              seen.add(ev.eventId);
              final isOutgoing = ev.sender == session.userId;
              existingMsgs.add(
                DmMessage(
                  id: ev.eventId,
                  clientMessageId: ev.eventId,
                  conversationUserId: peerMxid,
                  senderUserId: ev.sender,
                  roomId: room.roomId,
                  text: body,
                  sentAt: ev.originServerTs,
                  isOutgoing: isOutgoing,
                  status: isOutgoing
                      ? DmMessageStatus.sent
                      : DmMessageStatus.received,
                  listingId: ev.content['moki.listing_id']?.toString(),
                  listingTitle: ev.content['moki.listing_title']?.toString(),
                ),
              );
              if (!ev.originServerTs.isBefore(lastMessageAt)) {
                lastMessageText = body;
                lastMessageAt = ev.originServerTs;
              }
            }
          } catch (_) {}
        }

        existingMsgs.sort((a, b) => a.sentAt.compareTo(b.sentAt));
        messagesMap[peerMxid] = existingMsgs;

        final activeId = state.activeConversationUserId;
        final isActive =
            activeId != null &&
            ((existingConv?.matchesPeer(activeId) ?? false) ||
                activeId == peerMxid ||
                activeId == peerUsername);

        if (isActive && latestIncomingEventId != null) {
          unawaited(
            _repo.sendReadReceipt(
              accessToken: session.accessToken,
              roomId: room.roomId,
              eventId: latestIncomingEventId,
            ),
          );
        }

        final unread = isActive
            ? 0
            : (isInitialSync && room.unreadCount > newIncomingCount
                  ? room.unreadCount
                  : (existingConv?.unreadCount ?? 0) + newIncomingCount);

        final resolvedAvatar =
            existingConv?.peerAvatarUrl ??
            _repo.mxcToHttpUrl(peerProfile?.avatarMxcUrl);

        convMap[peerMxid] = DmConversation(
          peerUserId: existingConv?.peerUserId.isNotEmpty == true
              ? existingConv!.peerUserId
              : peerMxid,
          peerMxid: peerMxid,
          roomId: room.roomId,
          peerUsername: (existingConv?.peerUsername.isNotEmpty ?? false)
              ? existingConv!.peerUsername
              : peerUsername,
          peerDisplayName:
              existingConv?.peerDisplayName ?? peerProfile?.displayName,
          peerAvatarUrl: resolvedAvatar,
          lastMessageText: lastMessageText,
          lastMessageAt: lastMessageAt.millisecondsSinceEpoch == 0
              ? DateTime.now()
              : lastMessageAt,
          unreadCount: unread,
          isBlockedByMe: ignoredMxids.contains(peerMxid),
          listingId: lastListingId,
          listingTitle: lastListingTitle,
        );
      }

      if (seen.length > _maxSeenIds) {
        seen.removeRange(0, seen.length - _maxSeenIds);
      }

      // Sync blocked status across all conversations when ignored list updates.
      for (final entry in convMap.entries.toList()) {
        final mxid = entry.value.peerMxid ?? entry.key;
        final blocked = ignoredMxids.contains(mxid);
        if (entry.value.isBlockedByMe != blocked) {
          convMap[entry.key] = entry.value.copyWith(isBlockedByMe: blocked);
        }
      }

      _persisted = _persisted.copyWith(
        nextBatch: sync.nextBatch.isNotEmpty
            ? sync.nextBatch
            : _persisted.nextBatch,
        seenEventIds: seen,
        directRooms: directRooms,
        ignoredMxids: ignoredMxids,
        conversations: convMap,
        messages: messagesMap,
      );
      await _store.saveState(userId, _persisted);
      _syncStateFromPersisted(isPolling: false);

      // Best-effort profile enrichment for conversations discovered via Matrix sync.
      for (final conv in convMap.values) {
        final mxid = conv.peerMxid;
        if (mxid != null &&
            conv.peerUserId == mxid &&
            conv.peerUsername.isNotEmpty &&
            !_enrichedMxids.contains(mxid)) {
          _enrichedMxids.add(mxid);
          unawaited(_enrichPeerFromMokiBox(token, mxid, conv.peerUsername));
        }
      }
    } on MatrixApiError catch (e) {
      if (e.isUnauthorized) {
        await _store.clearMatrixSession(userId);
        _session = null;
        _syncStateFromPersisted(
          isPolling: false,
          isReady: false,
          needsMatrixLogin: true,
          errorMessage:
              'Sesi chat Matrix kedaluwarsa. Hubungkan ulang via Zitadel.',
        );
        return;
      }
      _syncStateFromPersisted(
        isPolling: false,
        errorMessage: silent ? null : _friendlyError(e),
      );
    } catch (e) {
      _syncStateFromPersisted(
        isPolling: false,
        errorMessage: silent ? null : _friendlyError(e),
      );
    }
  }

  String? _resolvePeerMxidForRoom({
    required MatrixJoinedRoom room,
    required String myMxid,
    required Map<String, String> roomToPeer,
  }) {
    final mapped = roomToPeer[room.roomId];
    if (mapped != null && mapped.isNotEmpty && mapped != myMxid) {
      return mapped;
    }

    final others = room.members.values
        .where((m) => m.mxid != myMxid && m.membership != 'leave')
        .toList();
    if (others.length == 1) {
      return others.first.mxid;
    }

    // Fallback: if the peer left or hasn't joined yet, check any other member in state.
    final anyOther = room.members.keys.where((m) => m != myMxid).toList();
    if (anyOther.length == 1) {
      return anyOther.first;
    }
    return null;
  }

  Future<void> _enrichPeerFromMokiBox(
    String token,
    String peerMxid,
    String username,
  ) async {
    try {
      final res = await ref
          .read(feedRepositoryProvider)
          .search(accessToken: token, query: username);
      UserSummary? match;
      for (final u in res.users) {
        if (u.username.toLowerCase() == username.toLowerCase()) {
          match = u;
          break;
        }
      }
      if (match == null || _disposed) return;

      await _synchronized(() async {
        final userId = _myUserId;
        final existing = _persisted.conversations[peerMxid];
        if (userId == null || existing == null) return;
        final updated = existing.copyWith(
          peerUserId: match!.id,
          peerUsername: match.username,
          peerDisplayName: match.displayName ?? existing.peerDisplayName,
          peerAvatarUrl: match.avatarUrl ?? existing.peerAvatarUrl,
        );
        final convMap = Map<String, DmConversation>.from(
          _persisted.conversations,
        );
        convMap[peerMxid] = updated;
        _persisted = _persisted.copyWith(conversations: convMap);
        await _store.saveState(userId, _persisted);
        _syncStateFromPersisted();
      });
    } catch (_) {
      // Optional enrichment only.
    }
  }

  Future<void> openOrCreateConversation({
    required UserSummary peer,
    String? listingId,
    String? listingTitle,
  }) async {
    final token = _currentAccessToken();
    if (token == null || token.isEmpty) return;

    await _synchronized(() async {
      if (!state.isReady) {
        await _ensureReadyLocked(token);
      }
      final userId = _myUserId;
      if (userId == null) return;

      final peerMxid = peer.username.isNotEmpty
          ? _repo.mxidForUsername(peer.username)
          : (peer.id.startsWith('@') ? peer.id : null);
      final convKey = peerMxid ?? peer.id;

      var existing = _persisted.conversations[convKey];
      if (existing == null && peerMxid != null) {
        existing = _persisted.conversations[peer.id];
      }

      final convMap = Map<String, DmConversation>.from(_persisted.conversations);
      final messagesMap = Map<String, List<DmMessage>>.from(
        _persisted.messages,
      );
      if (peerMxid != null && convMap.containsKey(peer.id)) {
        convMap.remove(peer.id);
        final oldMsgs = messagesMap.remove(peer.id);
        if (oldMsgs != null) {
          messagesMap[peerMxid] = oldMsgs;
        }
      }

      final knownRooms = peerMxid != null
          ? _persisted.directRooms[peerMxid]
          : null;
      final updated = (existing ??
              DmConversation(
                peerUserId: peer.id,
                peerMxid: peerMxid,
                roomId: (knownRooms != null && knownRooms.isNotEmpty)
                    ? knownRooms.first
                    : null,
                peerUsername: peer.username,
                peerDisplayName: peer.displayName,
                peerAvatarUrl: peer.avatarUrl,
                lastMessageAt: DateTime.now(),
              ))
          .copyWith(
            peerUserId: peer.id,
            peerMxid: peerMxid,
            roomId: existing?.roomId ??
                ((knownRooms != null && knownRooms.isNotEmpty)
                    ? knownRooms.first
                    : null),
            peerUsername: peer.username.isNotEmpty ? peer.username : null,
            peerDisplayName: peer.displayName,
            peerAvatarUrl: peer.avatarUrl,
            unreadCount: 0,
            listingId: listingId,
            listingTitle: listingTitle,
          );

      convMap[convKey] = updated;
      _persisted = _persisted.copyWith(
        conversations: convMap,
        messages: messagesMap,
      );
      await _store.saveState(userId, _persisted);
      _syncStateFromPersisted();
    });
  }

  void setActiveConversation(String? peerIdentifier) {
    if (_disposed) return;
    if (peerIdentifier == null) {
      state = state.copyWith(clearActiveConversation: true);
      _restartPollingTimer();
      return;
    }
    state = state.copyWith(activeConversationUserId: peerIdentifier);
    markConversationRead(peerIdentifier);
    _restartPollingTimer();
  }

  Future<void> markConversationRead(String peerIdentifier) async {
    await _synchronized(() async {
      final userId = _myUserId;
      if (userId == null) return;
      String? targetKey;
      DmConversation? existing;
      for (final entry in _persisted.conversations.entries) {
        if (entry.value.matchesPeer(peerIdentifier)) {
          targetKey = entry.key;
          existing = entry.value;
          break;
        }
      }
      if (targetKey == null || existing == null || existing.unreadCount == 0) {
        return;
      }
      final convMap = Map<String, DmConversation>.from(_persisted.conversations);
      convMap[targetKey] = existing.copyWith(unreadCount: 0);
      _persisted = _persisted.copyWith(conversations: convMap);
      await _store.saveState(userId, _persisted);
      _syncStateFromPersisted();

      final session = _session;
      final roomId = existing.roomId;
      final msgs = _persisted.messages[targetKey];
      if (session != null &&
          roomId != null &&
          msgs != null &&
          msgs.isNotEmpty) {
        final lastIncoming = msgs.lastWhere(
          (m) => !m.isOutgoing && m.id.startsWith(r'$'),
          orElse: () => msgs.last,
        );
        if (lastIncoming.id.startsWith(r'$')) {
          unawaited(
            _repo.sendReadReceipt(
              accessToken: session.accessToken,
              roomId: roomId,
              eventId: lastIncoming.id,
            ),
          );
        }
      }
    });
  }

  Future<void> sendMessage({
    required String recipientUserId,
    required String text,
    UserSummary? recipientHint,
    String? listingId,
    String? listingTitle,
    String? retryClientMessageId,
  }) async {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return;
    final token = _currentAccessToken();
    if (token == null || token.isEmpty) return;

    await _synchronized(() async {
      if (!state.isReady) {
        await _ensureReadyLocked(token);
      }
      if (!state.isReady || _myUserId == null || _session == null) {
        throw StateError(
          state.needsMatrixLogin
              ? 'Akun Matrix belum terhubung. Silakan hubungkan lewat Zitadel terlebih dahulu.'
              : (state.errorMessage ?? 'Chat Matrix belum siap. Coba lagi.'),
        );
      }

      final userId = _myUserId!;
      final session = _session!;
      if (recipientUserId == userId || recipientUserId == session.userId) {
        throw StateError('Tidak dapat mengirim pesan ke diri sendiri.');
      }

      // Resolve peer MXID & profile details.
      var existingConvEntry = _findConversationEntry(recipientUserId);
      var peerUsername =
          recipientHint?.username ??
          existingConvEntry?.value.peerUsername ??
          '';
      var peerDisplayName =
          recipientHint?.displayName ?? existingConvEntry?.value.peerDisplayName;
      var peerAvatarUrl =
          recipientHint?.avatarUrl ?? existingConvEntry?.value.peerAvatarUrl;
      var peerMxid = existingConvEntry?.value.peerMxid;

      if (peerMxid == null || peerMxid.isEmpty) {
        if (peerUsername.isNotEmpty) {
          peerMxid = _repo.mxidForUsername(peerUsername);
        } else if (recipientUserId.startsWith('@') &&
            recipientUserId.contains(':')) {
          peerMxid = recipientUserId;
          peerUsername = MatrixRepository.localpartFromMxid(peerMxid);
        } else {
          final profile = await ref
              .read(userRepositoryProvider)
              .getProfile(userId: recipientUserId, accessToken: token);
          peerUsername = profile.username;
          peerDisplayName ??= profile.displayName;
          peerAvatarUrl ??= profile.avatarUrl;
          peerMxid = _repo.mxidForUsername(profile.username);
        }
      }

      if (peerMxid == session.userId) {
        throw StateError('Tidak dapat mengirim pesan ke diri sendiri.');
      }

      final convKey = peerMxid;
      final clientMessageId = retryClientMessageId ?? _uuid.v4();
      final now = DateTime.now();

      final list = List<DmMessage>.from(
        _persisted.messages[convKey] ?? const <DmMessage>[],
      );
      final existingIdx = list.indexWhere(
        (m) => m.clientMessageId == clientMessageId,
      );
      final optimistic = DmMessage(
        id: clientMessageId,
        clientMessageId: clientMessageId,
        conversationUserId: convKey,
        senderUserId: session.userId,
        roomId: existingConvEntry?.value.roomId,
        text: trimmed,
        sentAt: existingIdx >= 0 ? list[existingIdx].sentAt : now,
        isOutgoing: true,
        status: DmMessageStatus.sending,
        listingId: listingId,
        listingTitle: listingTitle,
      );
      if (existingIdx >= 0) {
        list[existingIdx] = optimistic;
      } else {
        list.add(optimistic);
      }

      final messagesMap = Map<String, List<DmMessage>>.from(
        _persisted.messages,
      );
      messagesMap[convKey] = list;

      final convMap = Map<String, DmConversation>.from(_persisted.conversations);
      if (existingConvEntry != null && existingConvEntry.key != convKey) {
        convMap.remove(existingConvEntry.key);
      }
      final existingConv = existingConvEntry?.value ?? convMap[convKey];
      convMap[convKey] = (existingConv ??
              DmConversation(
                peerUserId: recipientUserId,
                peerMxid: peerMxid,
                peerUsername: peerUsername,
                peerDisplayName: peerDisplayName,
                peerAvatarUrl: peerAvatarUrl,
                lastMessageAt: now,
              ))
          .copyWith(
            peerUserId: recipientUserId,
            peerMxid: peerMxid,
            peerUsername: peerUsername.isNotEmpty ? peerUsername : null,
            peerDisplayName: peerDisplayName,
            peerAvatarUrl: peerAvatarUrl,
            lastMessageText: trimmed,
            lastMessageAt: now,
            unreadCount: 0,
            listingId: listingId ?? existingConv?.listingId,
            listingTitle: listingTitle ?? existingConv?.listingTitle,
          );

      _persisted = _persisted.copyWith(
        messages: messagesMap,
        conversations: convMap,
      );
      await _store.saveState(userId, _persisted);
      _syncStateFromPersisted();

      try {
        var roomId =
            convMap[convKey]?.roomId ??
            (_persisted.directRooms[peerMxid]?.isNotEmpty == true
                ? _persisted.directRooms[peerMxid]!.first
                : null);

        var directRooms = Map<String, List<String>>.from(
          _persisted.directRooms,
        );
        if (roomId == null || roomId.isEmpty) {
          roomId = await _repo.createDirectRoom(
            accessToken: session.accessToken,
            peerMxid: peerMxid,
          );
          final list = List<String>.from(
            directRooms[peerMxid] ?? const <String>[],
          );
          if (!list.contains(roomId)) {
            list.insert(0, roomId);
          }
          directRooms[peerMxid] = list;
          try {
            await _repo.setDirectRoomsAccountData(
              accessToken: session.accessToken,
              myMxid: session.userId,
              directMap: directRooms,
            );
          } catch (_) {}
        }

        final eventId = await _repo.sendTextMessage(
          accessToken: session.accessToken,
          roomId: roomId,
          txnId: clientMessageId,
          text: trimmed,
          listingId: listingId,
          listingTitle: listingTitle,
        );

        final latestList = List<DmMessage>.from(
          _persisted.messages[convKey] ?? const <DmMessage>[],
        );
        final idx = latestList.indexWhere(
          (m) => m.clientMessageId == clientMessageId,
        );
        if (idx >= 0) {
          latestList[idx] = latestList[idx].copyWith(
            id: eventId,
            roomId: roomId,
            status: DmMessageStatus.sent,
            clearError: true,
          );
        }
        final updatedMessages = Map<String, List<DmMessage>>.from(
          _persisted.messages,
        );
        updatedMessages[convKey] = latestList;

        final latestConvs = Map<String, DmConversation>.from(
          _persisted.conversations,
        );
        if (latestConvs[convKey] != null) {
          latestConvs[convKey] = latestConvs[convKey]!.copyWith(roomId: roomId);
        }

        final seen = List<String>.from(_persisted.seenEventIds);
        if (!seen.contains(eventId)) {
          seen.add(eventId);
          if (seen.length > _maxSeenIds) {
            seen.removeRange(0, seen.length - _maxSeenIds);
          }
        }

        _persisted = _persisted.copyWith(
          seenEventIds: seen,
          directRooms: directRooms,
          messages: updatedMessages,
          conversations: latestConvs,
        );
        await _store.saveState(userId, _persisted);
        _syncStateFromPersisted();
      } catch (e) {
        if (e is MatrixApiError && e.isUnauthorized) {
          await _store.clearMatrixSession(userId);
          _session = null;
        }
        final latestList = List<DmMessage>.from(
          _persisted.messages[convKey] ?? const <DmMessage>[],
        );
        final idx = latestList.indexWhere(
          (m) => m.clientMessageId == clientMessageId,
        );
        if (idx >= 0) {
          latestList[idx] = latestList[idx].copyWith(
            status: DmMessageStatus.failed,
            errorMessage: _friendlyError(e, peerUsername: peerUsername),
          );
        }
        final updatedMessages = Map<String, List<DmMessage>>.from(
          _persisted.messages,
        );
        updatedMessages[convKey] = latestList;
        _persisted = _persisted.copyWith(messages: updatedMessages);
        await _store.saveState(userId, _persisted);
        _syncStateFromPersisted(
          isReady: _session != null,
          needsMatrixLogin: _session == null,
        );
      }
    });
  }

  Future<void> setBlocked(String peerIdentifier, {required bool blocked}) async {
    final token = _currentAccessToken();
    if (token == null || token.isEmpty) return;

    await _synchronized(() async {
      if (!state.isReady) {
        await _ensureReadyLocked(token);
      }
      final userId = _myUserId;
      final session = _session;
      if (userId == null || session == null) {
        throw StateError('Akun Matrix belum terhubung.');
      }

      final entry = _findConversationEntry(peerIdentifier);
      final peerMxid =
          entry?.value.peerMxid ??
          (peerIdentifier.startsWith('@')
              ? peerIdentifier
              : _repo.mxidForUsername(
                  entry?.value.peerUsername ?? peerIdentifier,
                ));

      final ignored = Set<String>.from(_persisted.ignoredMxids);
      if (blocked) {
        ignored.add(peerMxid);
      } else {
        ignored.remove(peerMxid);
      }

      await _repo.setIgnoredUsers(
        accessToken: session.accessToken,
        myMxid: session.userId,
        ignoredMxids: ignored,
      );

      final convMap = Map<String, DmConversation>.from(_persisted.conversations);
      if (entry != null) {
        convMap[entry.key] = entry.value.copyWith(isBlockedByMe: blocked);
      }
      _persisted = _persisted.copyWith(
        ignoredMxids: ignored,
        conversations: convMap,
      );
      await _store.saveState(userId, _persisted);
      _syncStateFromPersisted();
    });
  }

  MapEntry<String, DmConversation>? _findConversationEntry(
    String peerIdentifier,
  ) {
    final direct = _persisted.conversations[peerIdentifier];
    if (direct != null) return MapEntry(peerIdentifier, direct);
    for (final entry in _persisted.conversations.entries) {
      if (entry.value.matchesPeer(peerIdentifier)) return entry;
    }
    return null;
  }

  void _syncStateFromPersisted({
    bool? isInitializing,
    bool? isReady,
    bool? needsMatrixLogin,
    bool? isPolling,
    String? errorMessage,
  }) {
    if (_disposed || !ref.mounted) return;
    final convs = _persisted.conversations.values.toList()
      ..sort((a, b) => b.lastMessageAt.compareTo(a.lastMessageAt));

    state = state.copyWith(
      isAuthenticated: true,
      isInitializing: isInitializing ?? state.isInitializing,
      isReady: isReady ?? state.isReady,
      needsMatrixLogin: needsMatrixLogin ?? state.needsMatrixLogin,
      isPolling: isPolling ?? state.isPolling,
      myUserId: _myUserId,
      myMxid: _session?.userId,
      myDeviceId: _session?.deviceId,
      homeserverUrl: _session?.homeserverUrl ?? _repo.homeserverUrl,
      conversations: convs,
      messagesByUser: Map<String, List<DmMessage>>.unmodifiable(
        _persisted.messages,
      ),
      errorMessage: errorMessage,
      clearError: errorMessage == null,
    );
  }

  String _friendlyError(Object error, {String? peerUsername}) {
    if (error is MatrixApiError) {
      if (error.isUnauthorized) {
        return 'Sesi chat Matrix kedaluwarsa. Hubungkan ulang via Zitadel.';
      }
      if (error.errcode == 'M_NOT_FOUND' || error.statusCode == 404) {
        final handle = (peerUsername != null && peerUsername.isNotEmpty)
            ? '@$peerUsername'
            : 'Pengguna ini';
        return '$handle belum mengaktifkan chat Matrix (belum pernah login ke server chat).';
      }
      if (error.errcode == 'M_FORBIDDEN' || error.statusCode == 403) {
        return 'Tidak memiliki izin untuk mengirim pesan di room Matrix ini.';
      }
      return error.message;
    }
    if (error is ApiError) {
      return error.message;
    }
    if (error is StateError) {
      return error.message;
    }
    return '$error';
  }
}
