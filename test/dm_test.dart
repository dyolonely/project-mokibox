import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mokibox/app/providers.dart';
import 'package:mokibox/core/config/app_config.dart';
import 'package:mokibox/core/network/api_client.dart';
import 'package:mokibox/core/storage/session_manager.dart';
import 'package:mokibox/features/auth/providers/auth_controller.dart';
import 'package:mokibox/features/dm/data/chat_api_repository.dart';
import 'package:mokibox/features/dm/data/dm_local_store.dart';
import 'package:mokibox/features/dm/data/dm_repository.dart';
import 'package:mokibox/features/dm/data/matrix_auth_service.dart';
import 'package:mokibox/features/dm/models/dm_models.dart';
import 'package:mokibox/features/dm/presentation/dm_chat_page.dart';
import 'package:mokibox/features/dm/presentation/dm_inbox_page.dart';
import 'package:mokibox/features/dm/providers/dm_controller.dart';
import 'package:mokibox/features/feed/models/video.dart';

const _testConfig = AppConfig(
  apiBaseUrl: 'https://api.example.test',
  zitadelIssuerUrl: 'https://auth.example.test',
  zitadelNativeClientId: 'native-client',
  zitadelApplicationId: 'application',
  zitadelApiClientId: 'api-client',
  oidcApiProjectId: 'project',
  zitadelRedirectUri: 'io.mokibox:/oauthredirect',
  matrixHomeserverUrl: 'https://chat.mokibox.my.id',
  matrixServerName: 'chat.mokibox.my.id',
  matrixSsoRedirectUri: 'io.mokibox.matrix://callback',
  matrixSsoIdpId: '401542301094051843',
);

ApiClient _makeTestApiClient(
  void Function(RequestOptions options, RequestInterceptorHandler handler)
  onRequest,
) {
  final client = ApiClient(_testConfig);
  client.dio.interceptors.add(InterceptorsWrapper(onRequest: onRequest));
  return client;
}

MatrixRepository _makeTestMatrixRepository(
  void Function(RequestOptions options, RequestInterceptorHandler handler)
  onRequest,
) {
  final dio = Dio(BaseOptions(baseUrl: _testConfig.matrixHomeserverUrl));
  dio.interceptors.add(InterceptorsWrapper(onRequest: onRequest));
  return MatrixRepository(_testConfig, dio: dio);
}

class _FakeAuthController extends AuthController {
  _FakeAuthController(this._session);

  final SessionTokens? _session;

  @override
  Future<SessionTokens?> build() async => _session;
}

class _FakeMatrixAuthService implements MatrixAuthService {
  _FakeMatrixAuthService();

  final String tokenToReturn = 'matrix_login_tok_123';
  String? lastSsoUrl;
  String? lastCallbackScheme;

  @override
  Future<String> authenticateSso({
    required String ssoUrl,
    required String callbackUrlScheme,
  }) async {
    lastSsoUrl = ssoUrl;
    lastCallbackScheme = callbackUrlScheme;
    return tokenToReturn;
  }
}

class _Peer {
  const _Peer(this.userId, this.mxid, this.username, this.displayName);
  final String userId;
  final String mxid;
  final String username;
  final String displayName;

  UserSummary get summary => UserSummary(
    id: userId,
    username: username,
    displayName: displayName,
    isPrivate: false,
  );

  Map<String, dynamic> get json => {
    'user_id': userId,
    'matrix_user_id': mxid,
    'username': username,
    'display_name': displayName,
    'avatar_url': null,
  };
}

// Matrix ID memakai sub Zitadel (angka), bukan username.
const _sari = _Peer(
  'sari-uuid',
  '@111:chat.mokibox.my.id',
  'sari_acak',
  'Sari Moki',
);
const _andi = _Peer(
  'andi-uuid',
  '@222:chat.mokibox.my.id',
  'andi_acak',
  'Andi Moki',
);

Map<String, dynamic> _syncWithMessage({
  required String roomId,
  required String sender,
  required String body,
  String eventId = r'$in_ev_1',
}) => {
  'next_batch': 'b_$eventId',
  'rooms': {
    'join': {
      roomId: {
        'state': {
          'events': [
            {
              'type': 'm.room.member',
              'sender': sender,
              'state_key': sender,
              'origin_server_ts': 1700000000000,
              'content': {'membership': 'join'},
            },
          ],
        },
        'timeline': {
          'events': [
            {
              'event_id': eventId,
              'type': 'm.room.message',
              'sender': sender,
              'origin_server_ts': DateTime.now().millisecondsSinceEpoch + 10000,
              'content': {'msgtype': 'm.text', 'body': body},
            },
          ],
        },
      },
    },
  },
};

Map<String, dynamic> _syncWithInvites(List<(String roomId, String sender)> invites) => {
  'next_batch': 'b_inv_${invites.length}',
  'rooms': {
    'invite': {
      for (final (roomId, sender) in invites)
        roomId: {
          'invite_state': {
            'events': [
              {
                'type': 'm.room.member',
                'sender': sender,
                'state_key': '@budi:chat.mokibox.my.id',
                'origin_server_ts': 1700000005000,
                'content': {'membership': 'invite', 'is_direct': true},
              },
            ],
          },
        },
    },
  },
};

/// Backend + homeserver palsu untuk menguji DmController end-to-end.
class _Harness {
  _Harness() {
    final api = _makeTestApiClient((options, handler) {
      Response<dynamic> ok(Object data, {int status = 200}) => Response<dynamic>(
        requestOptions: options,
        statusCode: status,
        data: data,
      );
      switch (options.path) {
        case '/api/users/me':
          handler.resolve(ok({
            'data': {
              'id': 'me-uuid',
              'username': 'budi',
              'display_name': 'Budi',
              'is_private': false,
              'is_active': true,
            },
          }));
        case '/api/chat/dm':
          final body = Map<String, dynamic>.from(options.data as Map);
          dmBodies.add(body);
          final err = dmError;
          if (err != null) {
            handler.reject(DioException(
              requestOptions: options,
              type: DioExceptionType.badResponse,
              response: Response<dynamic>(
                requestOptions: options,
                statusCode: err.$1,
                data: {
                  'error': {'code': err.$2, 'message': 'x'},
                },
              ),
            ));
            return;
          }
          final peer = _peersByUserId[body['user_id']];
          if (peer == null) {
            handler.reject(DioException(
              requestOptions: options,
              type: DioExceptionType.badResponse,
              response: Response<dynamic>(
                requestOptions: options,
                statusCode: 404,
                data: {
                  'error': {'code': 'NOT_FOUND', 'message': 'x'},
                },
              ),
            ));
            return;
          }
          handler.resolve(ok({
            'data': {
              'room_id': '!dm-${peer.username.split('_').first}:chat.mokibox.my.id',
              'created': dmBodies.length == 1,
              'peer': peer.json,
            },
          }, status: dmBodies.length == 1 ? 201 : 200));
        case '/api/chat/resolve':
          final ids = List<String>.from(
            (options.data as Map)['matrix_user_ids'] as List,
          );
          resolveBatches.add(ids);
          handler.resolve(ok({
            'data': {
              'users': [
                for (final id in ids)
                  if (_peersByMxid[id.toLowerCase()] != null)
                    _peersByMxid[id.toLowerCase()]!.json,
              ],
            },
          }));
        default:
          handler.reject(DioException(
            requestOptions: options,
            type: DioExceptionType.badResponse,
            response: Response<dynamic>(
              requestOptions: options,
              statusCode: 404,
              data: {
                'error': {'code': 'NOT_FOUND', 'message': options.path},
              },
            ),
          ));
      }
    });

    final matrixRepo = _makeTestMatrixRepository((options, handler) {
      matrixCalls.add((options.method, options.path));
      Response<Map<String, dynamic>> ok(Map<String, dynamic> data) =>
          Response<Map<String, dynamic>>(requestOptions: options, data: data);
      final path = options.path;
      if (path == '/_matrix/client/v3/login' && options.method == 'GET') {
        handler.resolve(ok({
          'flows': [
            {
              'type': 'm.login.sso',
              'identity_providers': [
                {'id': '401542301094051843', 'name': 'zitadel'},
              ],
            },
          ],
        }));
      } else if (path == '/_matrix/client/v3/login' &&
          options.method == 'POST') {
        handler.resolve(ok({
          'user_id': '@budi:chat.mokibox.my.id',
          'access_token': 'mx_tok_budi',
          'device_id': 'MXDEV1',
        }));
      } else if (path == '/_matrix/client/v3/sync') {
        _syncCounter++;
        handler.resolve(ok(
          syncQueue.isNotEmpty
              ? syncQueue.removeAt(0)
              : {
                  'next_batch': 'batch_$_syncCounter',
                  'account_data': {'events': <dynamic>[]},
                  'rooms': {
                    'join': <String, dynamic>{},
                    'invite': <String, dynamic>{},
                  },
                },
        ));
      } else if (path.contains('/send/m.room.message/')) {
        handler.resolve(ok({'event_id': r'$sent_ev_1'}));
      } else if (path.contains('/join/')) {
        handler.resolve(ok({'room_id': '!joined'}));
      } else if (path.endsWith('/leave')) {
        handler.resolve(ok(<String, dynamic>{}));
      } else if (path.contains('/messages')) {
        handler.resolve(ok({'chunk': historyChunk}));
      } else if (path.contains('/account_data/m.ignored_user_list')) {
        ignoredPayloads.add(
          Map<String, dynamic>.from(
            (options.data as Map)['ignored_users'] as Map,
          ),
        );
        handler.resolve(ok(<String, dynamic>{}));
      } else {
        // m.direct (GET), receipt, dll.
        handler.resolve(ok(<String, dynamic>{}));
      }
    });

    container = ProviderContainer(
      overrides: [
        appConfigProvider.overrideWithValue(_testConfig),
        authControllerProvider.overrideWith(
          () => _FakeAuthController(
            const SessionTokens(accessToken: 'zitadel-tok'),
          ),
        ),
        apiClientProvider.overrideWithValue(api),
        chatApiRepositoryProvider.overrideWith(
          (ref) => ChatApiRepository(
            ref.watch(apiClientProvider),
            retryDelay: Duration.zero,
          ),
        ),
        dmRepositoryProvider.overrideWithValue(matrixRepo),
        matrixAuthServiceProvider.overrideWithValue(fakeAuth),
        dmLocalStoreProvider.overrideWithValue(store),
      ],
    );
  }

  static final Map<String, _Peer> _peersByUserId = {
    for (final p in [_sari, _andi]) p.userId: p,
  };
  static final Map<String, _Peer> _peersByMxid = {
    for (final p in [_sari, _andi]) p.mxid: p,
  };

  final fakeAuth = _FakeMatrixAuthService();
  final store = InMemoryDmLocalStore();
  late final ProviderContainer container;

  final dmBodies = <Map<String, dynamic>>[];
  final resolveBatches = <List<String>>[];
  final matrixCalls = <(String method, String path)>[];
  final ignoredPayloads = <Map<String, dynamic>>[];
  final syncQueue = <Map<String, dynamic>>[];
  (int, String)? dmError;
  List<Map<String, dynamic>> historyChunk = [];
  int _syncCounter = 0;

  DmController get dm => container.read(dmControllerProvider.notifier);
  DmState get state => container.read(dmControllerProvider);

  /// Beri kesempatan resolve di latar belakang selesai.
  Future<void> settle() async {
    for (var i = 0; i < 5; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
  }

  void dispose() => container.dispose();
}

void main() {
  group('MatrixRepository', () {
    test('membangun MXID, SSO URL, dan parsing sync response', () async {
      final repo = _makeTestMatrixRepository((options, handler) {
        if (options.path == '/_matrix/client/v3/login' &&
            options.method == 'GET') {
          handler.resolve(
            Response<Map<String, dynamic>>(
              requestOptions: options,
              data: {
                'flows': [
                  {'type': 'm.login.password'},
                  {
                    'type': 'm.login.sso',
                    'identity_providers': [
                      {'id': 'zitadel-idp-99', 'name': 'zitadel', 'brand': 'zitadel'},
                    ],
                  },
                ],
              },
            ),
          );
          return;
        }
        if (options.path == '/_matrix/client/v3/login' &&
            options.method == 'POST') {
          expect(options.data['type'], 'm.login.token');
          expect(options.data['token'], 'sso-tok');
          handler.resolve(
            Response<Map<String, dynamic>>(
              requestOptions: options,
              data: {
                'user_id': '@budi:chat.mokibox.my.id',
                'access_token': 'syt_budi_token',
                'device_id': 'DEV123',
              },
            ),
          );
          return;
        }
        if (options.path == '/_matrix/client/v3/sync') {
          handler.resolve(
            Response<Map<String, dynamic>>(
              requestOptions: options,
              data: {
                'next_batch': 's_100',
                'account_data': {
                  'events': [
                    {
                      'type': 'm.direct',
                      'content': {
                        '@sari:chat.mokibox.my.id': ['!room1:chat.mokibox.my.id'],
                      },
                    },
                  ],
                },
                'rooms': {
                  'join': {
                    '!room1:chat.mokibox.my.id': {
                      'state': {
                        'events': [
                          {
                            'type': 'm.room.member',
                            'sender': '@sari:chat.mokibox.my.id',
                            'state_key': '@sari:chat.mokibox.my.id',
                            'origin_server_ts': 1700000000000,
                            'content': {
                              'membership': 'join',
                              'displayname': 'Sari Moki',
                            },
                          },
                        ],
                      },
                      'timeline': {
                        'events': [
                          {
                            'event_id': r'$ev1',
                            'type': 'm.room.message',
                            'sender': '@sari:chat.mokibox.my.id',
                            'origin_server_ts': 1700000001000,
                            'content': {
                              'msgtype': 'm.text',
                              'body': 'Halo dari Matrix!',
                            },
                          },
                        ],
                      },
                      'unread_notifications': {'notification_count': 1},
                    },
                  },
                  'invite': {
                    '!room2:chat.mokibox.my.id': {
                      'invite_state': {
                        'events': [
                          {
                            'type': 'm.room.member',
                            'sender': '@andi:chat.mokibox.my.id',
                            'state_key': '@budi:chat.mokibox.my.id',
                            'origin_server_ts': 1700000002000,
                            'content': {
                              'membership': 'invite',
                              'is_direct': true,
                            },
                          },
                        ],
                      },
                    },
                  },
                },
              },
            ),
          );
          return;
        }
      });

      expect(
        MatrixRepository.localpartFromMxid('@sari:chat.mokibox.my.id'),
        'sari',
      );

      final idpId = await repo.discoverZitadelIdpId();
      expect(idpId, 'zitadel-idp-99');

      final ssoUrl = repo.buildSsoUrl(
        idpId: idpId,
        redirectUrl: 'io.mokibox.matrix://callback',
      );
      expect(
        ssoUrl,
        'https://chat.mokibox.my.id/_matrix/client/v3/login/sso/redirect/zitadel-idp-99?redirectUrl=io.mokibox.matrix%3A%2F%2Fcallback',
      );

      final session = await repo.loginWithToken(loginToken: 'sso-tok');
      expect(session.userId, '@budi:chat.mokibox.my.id');
      expect(session.accessToken, 'syt_budi_token');

      final sync = await repo.sync(accessToken: session.accessToken);
      expect(sync.nextBatch, 's_100');
      expect(sync.directRoomsByPeer?['@sari:chat.mokibox.my.id'], [
        '!room1:chat.mokibox.my.id',
      ]);
      expect(
        sync.joinedRooms['!room1:chat.mokibox.my.id']?.timeline.single.content['body'],
        'Halo dari Matrix!',
      );
      expect(
        sync.invitedRooms['!room2:chat.mokibox.my.id']?.inviterMxid,
        '@andi:chat.mokibox.my.id',
      );
      expect(sync.invitedRooms['!room2:chat.mokibox.my.id']?.isDirect, isTrue);
    });
  });

  group('DmController (Matrix)', () {
    test(
      'login Matrix, mulai chat via /api/chat/dm (tanpa createRoom), kirim, terima, blokir',
      () async {
        final h = _Harness();
        addTearDown(h.dispose);

        await h.container.read(authControllerProvider.future);
        await h.dm.ensureReady();
        var state = h.state;
        expect(state.isReady, isFalse);
        expect(state.needsMatrixLogin, isTrue);

        expect(await h.dm.connectMatrix(), isTrue);
        expect(h.fakeAuth.lastCallbackScheme, 'io.mokibox.matrix');
        state = h.state;
        expect(state.isReady, isTrue);
        expect(state.myMxid, '@budi:chat.mokibox.my.id');

        // Tombol "Chat": server yang membuat room. Klien tidak boleh
        // createRoom atau menulis m.direct sendiri.
        final result = await h.dm.openOrCreateConversation(
          peer: _sari.summary,
          listingId: 'lst-1',
          listingTitle: 'Sepeda',
        );
        expect(result.roomId, '!dm-sari:chat.mokibox.my.id');
        expect(h.dmBodies.single, {
          'user_id': 'sari-uuid',
          'listing_id': 'lst-1',
        });
        var conv = h.state.conversationFor('sari-uuid');
        expect(conv?.peerMxid, _sari.mxid);
        expect(conv?.roomId, '!dm-sari:chat.mokibox.my.id');
        expect(conv?.displayLabel, 'Sari Moki');

        // Idempoten: tekan lagi -> request lagi, tetap satu percakapan.
        await h.dm.openOrCreateConversation(peer: _sari.summary);
        expect(h.dmBodies, hasLength(2));
        expect(h.dmBodies.last, {'user_id': 'sari-uuid'});
        expect(h.state.conversations, hasLength(1));

        await h.dm.sendMessage(
          recipientUserId: 'sari-uuid',
          text: 'Halo Sari!',
          recipientHint: _sari.summary,
          listingId: 'lst-1',
          listingTitle: 'Sepeda',
        );
        // Room sudah ada: tidak perlu memanggil /api/chat/dm lagi.
        expect(h.dmBodies, hasLength(2));
        expect(
          h.matrixCalls.any((c) => c.$2.endsWith('/createRoom')),
          isFalse,
        );
        expect(
          h.matrixCalls.any(
            (c) => c.$1 == 'PUT' && c.$2.contains('/account_data/m.direct'),
          ),
          isFalse,
        );
        expect(
          h.matrixCalls.any(
            (c) => Uri.decodeComponent(c.$2).contains(
              '/rooms/!dm-sari:chat.mokibox.my.id/send/',
            ),
          ),
          isTrue,
        );
        var msgs = h.state.messagesFor('sari-uuid');
        expect(msgs, hasLength(1));
        expect(msgs.single.id, r'$sent_ev_1');
        expect(msgs.single.status, DmMessageStatus.sent);

        // Balasan masuk lewat sync (room sudah join).
        h.syncQueue.add(_syncWithMessage(
          roomId: '!dm-sari:chat.mokibox.my.id',
          sender: _sari.mxid,
          body: 'Halo juga Budi!',
        ));
        await h.dm.pollInbox();
        msgs = h.state.messagesFor('sari-uuid');
        expect(msgs, hasLength(2));
        expect(msgs.last.text, 'Halo juga Budi!');
        expect(msgs.last.isOutgoing, isFalse);

        await h.dm.setBlocked('sari-uuid', blocked: true);
        expect(h.state.conversationFor('sari-uuid')?.isBlockedByMe, isTrue);
        expect(h.ignoredPayloads.last, containsPair(_sari.mxid, anything));
      },
    );

    test('sendMessage tanpa room memanggil /api/chat/dm, bukan createRoom', () async {
      final h = _Harness();
      addTearDown(h.dispose);
      await h.container.read(authControllerProvider.future);
      await h.dm.connectMatrix();

      await h.dm.sendMessage(
        recipientUserId: 'sari-uuid',
        text: 'Halo!',
        recipientHint: _sari.summary,
      );

      expect(h.dmBodies.single, {'user_id': 'sari-uuid'});
      expect(h.matrixCalls.any((c) => c.$2.endsWith('/createRoom')), isFalse);
      expect(h.state.messagesFor('sari-uuid').single.status, DmMessageStatus.sent);
    });

    test('openOrCreateConversation memetakan error server', () async {
      final h = _Harness();
      addTearDown(h.dispose);
      await h.container.read(authControllerProvider.future);
      await h.dm.connectMatrix();

      // Diri sendiri: ditolak di klien tanpa request.
      await expectLater(
        h.dm.openOrCreateConversation(
          peer: const UserSummary(
            id: 'me-uuid',
            username: 'budi',
            isPrivate: false,
          ),
        ),
        throwsA(
          isA<ChatDmException>().having(
            (e) => e.failure,
            'failure',
            ChatDmFailure.self,
          ),
        ),
      );
      expect(h.dmBodies, isEmpty);

      // 404: pesan generik, tidak ada percakapan yang dibuat.
      h.dmError = (404, 'NOT_FOUND');
      await expectLater(
        h.dm.openOrCreateConversation(peer: _sari.summary),
        throwsA(
          isA<ChatDmException>()
              .having((e) => e.failure, 'failure', ChatDmFailure.notFound)
              .having(
                (e) => e.message,
                'message',
                'Tidak bisa memulai chat dengan pengguna ini.',
              ),
        ),
      );
      expect(h.state.conversations, isEmpty);
    });

    test('undangan DM tidak di-join otomatis; terima dan tolak', () async {
      final h = _Harness();
      addTearDown(h.dispose);
      await h.container.read(authControllerProvider.future);
      await h.dm.connectMatrix();

      h.syncQueue.add(_syncWithInvites([
        ('!inv-andi:chat.mokibox.my.id', _andi.mxid),
        ('!inv-x:chat.mokibox.my.id', '@999:chat.mokibox.my.id'),
      ]));
      await h.dm.pollInbox();

      // Tidak ada join otomatis, undangan muncul sebagai permintaan.
      expect(h.matrixCalls.where((c) => c.$2.contains('/join/')), isEmpty);
      expect(h.state.invites, hasLength(2));
      expect(h.state.badgeCount, 2);
      expect(h.state.conversations, isEmpty);

      // Nama dari /api/chat/resolve (satu batch), ID asing -> fallback.
      await Future<void>.delayed(Duration.zero);
      await h.settle();
      expect(h.resolveBatches, hasLength(1));
      expect(h.resolveBatches.single, containsAll([_andi.mxid, '@999:chat.mokibox.my.id']));
      final andi = h.state.invites.firstWhere(
        (i) => i.roomId == '!inv-andi:chat.mokibox.my.id',
      );
      expect(andi.displayLabel, 'Andi Moki');
      final stranger = h.state.invites.firstWhere(
        (i) => i.roomId == '!inv-x:chat.mokibox.my.id',
      );
      expect(stranger.displayLabel, 'Pengguna tidak dikenal');

      // Undangan tersimpan: bertahan setelah restart (sync inkremental tidak
      // mengirim ulang).
      final saved = await h.store.loadState('me-uuid');
      expect(saved.invites.keys, contains('!inv-andi:chat.mokibox.my.id'));

      // Terima.
      await h.dm.acceptInvite('!inv-andi:chat.mokibox.my.id');
      expect(
        h.matrixCalls.where((c) => c.$2.contains('/join/')).length,
        1,
      );
      expect(h.state.invites.map((i) => i.roomId), ['!inv-x:chat.mokibox.my.id']);

      // Tolak.
      await h.dm.declineInvite('!inv-x:chat.mokibox.my.id');
      expect(
        h.matrixCalls.where((c) => c.$2.endsWith('/leave')).length,
        1,
      );
      expect(h.state.invites, isEmpty);
      expect(h.state.badgeCount, 0);
      // m.direct tidak ditulis klien.
      expect(
        h.matrixCalls.any(
          (c) => c.$1 == 'PUT' && c.$2.contains('/account_data/m.direct'),
        ),
        isFalse,
      );
    });

    for (final path in ['tombol terima', 'tombol Chat di profil pengirim']) {
      test('pesan yang dikirim sebelum undangan diterima tetap tampil ($path)', () async {
        final h = _Harness();
        addTearDown(h.dispose);
        await h.container.read(authControllerProvider.future);
        await h.dm.connectMatrix();

        const room = '!dm-andi:chat.mokibox.my.id';
        h.syncQueue.add(_syncWithInvites([(room, _andi.mxid)]));
        await h.dm.pollInbox();
        await h.settle();

        // Pesan dikirim saat penerima masih berstatus invite (/messages:
        // terbaru dulu).
        h.historyChunk = [
          for (final (id, ts, body) in [
            (r'$pre2', 1700000007000, 'kedua'),
            (r'$pre1', 1700000006000, 'pertama'),
          ])
            {
              'event_id': id,
              'type': 'm.room.message',
              'sender': _andi.mxid,
              'origin_server_ts': ts,
              'content': {'msgtype': 'm.text', 'body': body},
            },
        ];
        // Sync setelah join memuat room, tapi tanpa pesan lama.
        h.syncQueue.add({
          'next_batch': 'b_joined',
          'rooms': {
            'join': {
              room: {
                'timeline': {'events': <dynamic>[]},
              },
            },
          },
        });

        if (path == 'tombol terima') {
          await h.dm.acceptInvite(room);
        } else {
          await h.dm.openOrCreateConversation(peer: _andi.summary);
        }

        expect(h.matrixCalls.where((c) => c.$2.contains('/join/')), hasLength(1));
        expect(h.state.invites, isEmpty);
        expect(
          h.state.messagesFor(_andi.userId).map((m) => m.text),
          ['pertama', 'kedua'],
        );
      });
    }

    test('undangan yang ditarik server hilang dari daftar', () async {
      final h = _Harness();
      addTearDown(h.dispose);
      await h.container.read(authControllerProvider.future);
      await h.dm.connectMatrix();

      h.syncQueue.add(_syncWithInvites([('!r:chat.mokibox.my.id', _andi.mxid)]));
      await h.dm.pollInbox();
      expect(h.state.invites, hasLength(1));

      h.syncQueue.add({
        'next_batch': 'b_leave',
        'rooms': {
          'leave': {'!r:chat.mokibox.my.id': <String, dynamic>{}},
        },
      });
      await h.dm.pollInbox();
      expect(h.state.invites, isEmpty);
    });

    test('resolve dikumpulkan per batch, tidak per percakapan atau pesan', () async {
      final h = _Harness();
      addTearDown(h.dispose);
      await h.container.read(authControllerProvider.future);
      await h.dm.connectMatrix();

      for (var i = 0; i < 3; i++) {
        h.syncQueue.add(_syncWithMessage(
          roomId: '!room$i:chat.mokibox.my.id',
          sender: i == 0 ? _sari.mxid : (i == 1 ? _andi.mxid : '@333:chat.mokibox.my.id'),
          body: 'pesan $i',
          eventId: '\$e$i',
        ));
      }
      await h.dm.pollInbox();
      await h.settle();
      await h.dm.pollInbox();
      await h.settle();
      await h.dm.pollInbox();
      await h.settle();

      // Semua ID baru ditanyakan sekali; yang sudah di cache (termasuk yang
      // tidak dikenal) tidak ditanyakan ulang.
      final asked = h.resolveBatches.expand((b) => b).toList();
      expect(asked.toSet().length, asked.length, reason: 'tidak ada ID diminta dua kali');
      expect(asked, containsAll([_sari.mxid, _andi.mxid, '@333:chat.mokibox.my.id']));

      expect(h.state.conversationFor(_sari.mxid)?.displayLabel, 'Sari Moki');
      expect(h.state.conversationFor(_andi.mxid)?.peerUserId, 'andi-uuid');
      expect(
        h.state.conversationFor('@333:chat.mokibox.my.id')?.displayLabel,
        'Pengguna tidak dikenal',
      );
    });

    test('membersihkan sesi Matrix saat token tidak valid (401)', () async {
      final store = InMemoryDmLocalStore();
      await store.saveMatrixSession(
        'me-uuid',
        const MatrixSession(
          homeserverUrl: 'https://chat.mokibox.my.id',
          userId: '@budi:chat.mokibox.my.id',
          accessToken: 'expired-tok',
          deviceId: 'DEV1',
        ),
      );

      final api = _makeTestApiClient((options, handler) {
        if (options.path == '/api/users/me') {
          handler.resolve(
            Response<dynamic>(
              requestOptions: options,
              data: {
                'data': {
                  'id': 'me-uuid',
                  'username': 'budi',
                  'is_private': false,
                  'is_active': true,
                },
              },
            ),
          );
        }
      });

      final matrixRepo = _makeTestMatrixRepository((options, handler) {
        if (options.path == '/_matrix/client/v3/account/whoami') {
          handler.reject(
            DioException(
              requestOptions: options,
              response: Response<Map<String, dynamic>>(
                requestOptions: options,
                statusCode: 401,
                data: {
                  'errcode': 'M_UNKNOWN_TOKEN',
                  'error': 'Invalid access token',
                },
              ),
              type: DioExceptionType.badResponse,
            ),
          );
        }
      });

      final container = ProviderContainer(
        overrides: [
          appConfigProvider.overrideWithValue(_testConfig),
          authControllerProvider.overrideWith(
            () => _FakeAuthController(const SessionTokens(accessToken: 'tok')),
          ),
          apiClientProvider.overrideWithValue(api),
          dmRepositoryProvider.overrideWithValue(matrixRepo),
          matrixAuthServiceProvider.overrideWithValue(_FakeMatrixAuthService()),
          dmLocalStoreProvider.overrideWithValue(store),
        ],
      );
      addTearDown(container.dispose);

      await container.read(authControllerProvider.future);
      await container.read(dmControllerProvider.notifier).ensureReady();
      final state = container.read(dmControllerProvider);
      expect(state.isReady, isFalse);
      expect(state.needsMatrixLogin, isTrue);
      expect(await store.readMatrixSession('me-uuid'), isNull);
    });
  });

  testWidgets('DmInboxPage dan DmChatPage merender UI Matrix dengan baik', (
    tester,
  ) async {
    final store = InMemoryDmLocalStore();
    await store.saveMatrixSession(
      'me-1',
      const MatrixSession(
        homeserverUrl: 'https://chat.mokibox.my.id',
        userId: '@me_user:chat.mokibox.my.id',
        accessToken: 'mx_tok',
        deviceId: 'DEV_TEST',
      ),
    );

    final api = _makeTestApiClient((options, handler) {
      if (options.path == '/api/users/me') {
        handler.resolve(
          Response<dynamic>(
            requestOptions: options,
            data: {
              'data': {
                'id': 'me-1',
                'username': 'me_user',
                'is_private': false,
                'is_active': true,
              },
            },
          ),
        );
      }
    });

    final matrixRepo = _makeTestMatrixRepository((options, handler) {
      if (options.path == '/_matrix/client/v3/account/whoami') {
        handler.resolve(
          Response<Map<String, dynamic>>(
            requestOptions: options,
            data: {
              'user_id': '@me_user:chat.mokibox.my.id',
              'device_id': 'DEV_TEST',
            },
          ),
        );
        return;
      }
      if (options.path == '/_matrix/client/v3/sync') {
        handler.resolve(
          Response<Map<String, dynamic>>(
            requestOptions: options,
            data: {
              'next_batch': 's_1',
              'account_data': {'events': <dynamic>[]},
              'rooms': {'join': <String, dynamic>{}, 'invite': <String, dynamic>{}},
            },
          ),
        );
        return;
      }
      if (options.path.contains('/account_data/m.direct')) {
        handler.resolve(
          Response<Map<String, dynamic>>(
            requestOptions: options,
            data: <String, dynamic>{},
          ),
        );
      }
    });

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appConfigProvider.overrideWithValue(_testConfig),
          authControllerProvider.overrideWith(
            () => _FakeAuthController(const SessionTokens(accessToken: 'tok')),
          ),
          apiClientProvider.overrideWithValue(api),
          dmRepositoryProvider.overrideWithValue(matrixRepo),
          matrixAuthServiceProvider.overrideWithValue(_FakeMatrixAuthService()),
          dmLocalStoreProvider.overrideWithValue(store),
        ],
        child: const MaterialApp(home: DmInboxPage()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Pesan Langsung'), findsOneWidget);
    expect(find.text('Mulai Chat Baru'), findsOneWidget);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appConfigProvider.overrideWithValue(_testConfig),
          authControllerProvider.overrideWith(
            () => _FakeAuthController(const SessionTokens(accessToken: 'tok')),
          ),
          apiClientProvider.overrideWithValue(api),
          dmRepositoryProvider.overrideWithValue(matrixRepo),
          matrixAuthServiceProvider.overrideWithValue(_FakeMatrixAuthService()),
          dmLocalStoreProvider.overrideWithValue(store),
        ],
        child: const MaterialApp(
          home: DmChatPage(
            peerUserId: 'peer-2',
            peerHint: UserSummary(
              id: 'peer-2',
              username: 'sari',
              displayName: 'Sari Moki',
              isPrivate: false,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Sari Moki'), findsOneWidget);
    expect(find.text('Obrolan Matrix'), findsOneWidget);
  });

  group('UI chat via /api/chat/dm', () {
    Widget app(_Harness h, Widget home) => UncontrolledProviderScope(
      container: h.container,
      child: MaterialApp(home: home),
    );

    testWidgets('404: pesan generik, tanpa tombol coba lagi, composer terkunci', (
      tester,
    ) async {
      final h = _Harness()..dmError = (404, 'NOT_FOUND');
      addTearDown(h.dispose);

      await tester.pumpWidget(
        app(
          h,
          DmChatPage(
            peerUserId: _sari.userId,
            peerHint: _sari.summary,
            startChat: true,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.text('Tidak bisa memulai chat dengan pengguna ini.'),
        findsOneWidget,
      );
      expect(find.text('Coba lagi'), findsNothing);
      expect(tester.widget<TextField>(find.byType(TextField)).enabled, isFalse);
      // Alasan tidak ditebak: tidak ada teks "diblokir" dsb.
      expect(find.textContaining('blokir'), findsNothing);
    });

    testWidgets('503: ada tombol coba lagi dan berhasil setelah server pulih', (
      tester,
    ) async {
      final h = _Harness()..dmError = (503, 'CHAT_UNAVAILABLE');
      addTearDown(h.dispose);

      await tester.pumpWidget(
        app(
          h,
          DmChatPage(
            peerUserId: _sari.userId,
            peerHint: _sari.summary,
            startChat: true,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Chat sedang tidak tersedia. Coba lagi nanti.'), findsOneWidget);
      expect(find.text('Coba lagi'), findsOneWidget);
      // 1 percobaan + 2 retry otomatis.
      expect(h.dmBodies, hasLength(3));

      h.dmError = null;
      await tester.tap(find.text('Coba lagi'));
      await tester.pumpAndSettle();

      expect(find.text('Coba lagi'), findsNothing);
      expect(h.state.conversationFor(_sari.userId)?.roomId, isNotNull);
      expect(tester.widget<TextField>(find.byType(TextField)).enabled, isTrue);
    });

    testWidgets('membuka percakapan yang sudah ada tidak memanggil /api/chat/dm', (
      tester,
    ) async {
      final h = _Harness();
      addTearDown(h.dispose);

      await tester.pumpWidget(
        app(
          h,
          DmChatPage(peerUserId: _sari.userId, peerHint: _sari.summary),
        ),
      );
      await tester.pumpAndSettle();

      expect(h.dmBodies, isEmpty);
    });

    testWidgets('inbox menampilkan permintaan chat dengan tombol terima/tolak', (
      tester,
    ) async {
      final h = _Harness();
      addTearDown(h.dispose);

      await tester.runAsync(() async {
        await h.container.read(authControllerProvider.future);
        await h.dm.connectMatrix();
        h.syncQueue.add(
          _syncWithInvites([('!inv:chat.mokibox.my.id', _andi.mxid)]),
        );
        await h.dm.pollInbox();
        await h.settle();
      });

      await tester.pumpWidget(app(h, const DmInboxPage()));
      await tester.pumpAndSettle();

      expect(find.text('Permintaan chat (1)'), findsOneWidget);
      expect(find.text('Andi Moki'), findsOneWidget);
      expect(find.byTooltip('Terima'), findsOneWidget);
      expect(find.byTooltip('Tolak'), findsOneWidget);

      await tester.tap(find.byTooltip('Terima'));
      await tester.runAsync(h.settle);
      await tester.pumpAndSettle();

      expect(h.matrixCalls.where((c) => c.$2.contains('/join/')), hasLength(1));
      expect(find.text('Permintaan chat (1)'), findsNothing);
    });
  });
}
