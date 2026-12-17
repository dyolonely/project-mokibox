import 'dart:convert';
import 'dart:io';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:path_provider/path_provider.dart';

import '../models/dm_models.dart';

class DmPersistedState {
  const DmPersistedState({
    this.nextBatch,
    this.seenEventIds = const [],
    this.directRooms = const {},
    this.ignoredMxids = const {},
    this.conversations = const {},
    this.messages = const {},
    this.invites = const {},
  });

  factory DmPersistedState.fromJson(Map<String, dynamic> json) {
    final rawDirect = json['direct_rooms'] as Map<String, dynamic>? ?? const {};
    final rawConvs = json['conversations'] as Map<String, dynamic>? ?? const {};
    final rawMsgs = json['messages'] as Map<String, dynamic>? ?? const {};
    final rawInvites = json['invites'] as Map<String, dynamic>? ?? const {};

    return DmPersistedState(
      nextBatch: json['next_batch']?.toString(),
      seenEventIds: (json['seen_event_ids'] as List<dynamic>? ?? [])
          .map((e) => e.toString())
          .toList(),
      directRooms: {
        for (final entry in rawDirect.entries)
          entry.key: (entry.value as List<dynamic>? ?? [])
              .map((e) => e.toString())
              .toList(),
      },
      ignoredMxids: (json['ignored_mxids'] as List<dynamic>? ?? [])
          .map((e) => e.toString())
          .toSet(),
      conversations: {
        for (final entry in rawConvs.entries)
          if (entry.value is Map<String, dynamic>)
            entry.key: DmConversation.fromJson(
              entry.value as Map<String, dynamic>,
            ),
      },
      messages: {
        for (final entry in rawMsgs.entries)
          entry.key: (entry.value as List<dynamic>? ?? [])
              .whereType<Map<String, dynamic>>()
              .map(DmMessage.fromJson)
              .toList(),
      },
      invites: {
        for (final entry in rawInvites.entries)
          if (entry.value is Map<String, dynamic>)
            entry.key: DmInvite.fromJson(entry.value as Map<String, dynamic>),
      },
    );
  }

  Map<String, dynamic> toJson() => {
    if (nextBatch != null) 'next_batch': nextBatch,
    'seen_event_ids': seenEventIds,
    'direct_rooms': directRooms,
    'ignored_mxids': ignoredMxids.toList(),
    'conversations': {
      for (final e in conversations.entries) e.key: e.value.toJson(),
    },
    'messages': {
      for (final e in messages.entries)
        e.key: e.value.map((m) => m.toJson()).toList(),
    },
    'invites': {for (final e in invites.entries) e.key: e.value.toJson()},
  };

  DmPersistedState copyWith({
    String? nextBatch,
    bool clearNextBatch = false,
    List<String>? seenEventIds,
    Map<String, List<String>>? directRooms,
    Set<String>? ignoredMxids,
    Map<String, DmConversation>? conversations,
    Map<String, List<DmMessage>>? messages,
    Map<String, DmInvite>? invites,
  }) => DmPersistedState(
    nextBatch: clearNextBatch ? null : (nextBatch ?? this.nextBatch),
    seenEventIds: seenEventIds ?? this.seenEventIds,
    directRooms: directRooms ?? this.directRooms,
    ignoredMxids: ignoredMxids ?? this.ignoredMxids,
    conversations: conversations ?? this.conversations,
    messages: messages ?? this.messages,
    invites: invites ?? this.invites,
  );

  final String? nextBatch;
  final List<String> seenEventIds;
  final Map<String, List<String>> directRooms;
  final Set<String> ignoredMxids;
  final Map<String, DmConversation> conversations;
  final Map<String, List<DmMessage>> messages;
  final Map<String, DmInvite> invites;
}

abstract interface class DmLocalStore {
  Future<MatrixSession?> readMatrixSession(String userId);
  Future<void> saveMatrixSession(String userId, MatrixSession session);
  Future<void> clearMatrixSession(String userId);
  Future<DmPersistedState> loadState(String userId);
  Future<void> saveState(String userId, DmPersistedState state);
  Future<void> clearUser(String userId);
}

class SecureDmLocalStore implements DmLocalStore {
  SecureDmLocalStore({
    FlutterSecureStorage? secureStorage,
    Future<Directory> Function()? directoryProvider,
  }) : _storage = secureStorage ?? const FlutterSecureStorage(),
       _directoryProvider = directoryProvider ?? getApplicationSupportDirectory;

  final FlutterSecureStorage _storage;
  final Future<Directory> Function() _directoryProvider;

  String _sessionKeyName(String userId) => 'mokibox.matrix.$userId.session';

  String _safeUserSegment(String userId) =>
      userId.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');

  Future<File> _stateFile(String userId) async {
    final baseDir = await _directoryProvider();
    final dmDir = Directory(
      '${baseDir.path}${Platform.pathSeparator}matrix_dm${Platform.pathSeparator}${_safeUserSegment(userId)}',
    );
    if (!await dmDir.exists()) {
      await dmDir.create(recursive: true);
    }
    return File('${dmDir.path}${Platform.pathSeparator}state.json');
  }

  @override
  Future<MatrixSession?> readMatrixSession(String userId) async {
    final raw = await _storage.read(key: _sessionKeyName(userId));
    if (raw == null || raw.trim().isEmpty) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) return null;
      final session = MatrixSession.fromJson(decoded);
      return session.isValid ? session : null;
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> saveMatrixSession(String userId, MatrixSession session) {
    return _storage.write(
      key: _sessionKeyName(userId),
      value: jsonEncode(session.toJson()),
    );
  }

  @override
  Future<void> clearMatrixSession(String userId) {
    return _storage.delete(key: _sessionKeyName(userId));
  }

  @override
  Future<DmPersistedState> loadState(String userId) async {
    final file = await _stateFile(userId);
    if (!await file.exists()) return const DmPersistedState();
    try {
      final raw = await file.readAsString();
      if (raw.trim().isEmpty) return const DmPersistedState();
      final json = jsonDecode(raw);
      if (json is! Map<String, dynamic>) return const DmPersistedState();
      return DmPersistedState.fromJson(json);
    } catch (_) {
      return const DmPersistedState();
    }
  }

  @override
  Future<void> saveState(String userId, DmPersistedState state) async {
    final file = await _stateFile(userId);
    final tmpFile = File('${file.path}.tmp');
    final encoded = jsonEncode(state.toJson());
    await tmpFile.writeAsString(encoded, flush: true);
    if (await file.exists()) {
      await file.delete();
    }
    await tmpFile.rename(file.path);
  }

  @override
  Future<void> clearUser(String userId) async {
    await clearMatrixSession(userId);
    final file = await _stateFile(userId);
    if (await file.exists()) {
      await file.delete();
    }
  }
}

class InMemoryDmLocalStore implements DmLocalStore {
  final _sessions = <String, MatrixSession>{};
  final _states = <String, DmPersistedState>{};

  @override
  Future<MatrixSession?> readMatrixSession(String userId) async =>
      _sessions[userId];

  @override
  Future<void> saveMatrixSession(String userId, MatrixSession session) async {
    _sessions[userId] = session;
  }

  @override
  Future<void> clearMatrixSession(String userId) async {
    _sessions.remove(userId);
  }

  @override
  Future<DmPersistedState> loadState(String userId) async =>
      _states[userId] ?? const DmPersistedState();

  @override
  Future<void> saveState(String userId, DmPersistedState state) async {
    _states[userId] = state;
  }

  @override
  Future<void> clearUser(String userId) async {
    _sessions.remove(userId);
    _states.remove(userId);
  }
}
