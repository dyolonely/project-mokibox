import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mokibox/app/providers.dart';
import 'package:mokibox/core/config/app_config.dart';
import 'package:mokibox/core/network/api_client.dart';
import 'package:mokibox/core/storage/session_manager.dart';
import 'package:mokibox/features/auth/providers/auth_controller.dart';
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

      expect(repo.mxidForUsername('@Budi'), '@budi:chat.mokibox.my.id');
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
      'meminta hubungkan SSO jika belum ada sesi Matrix, lalu connectMatrix + kirim + terima + blokir',
      () async {
        final calls = <(String method, String path)>[];
        var syncCounter = 0;
        var createdRoom = false;

        final api = _makeTestApiClient((options, handler) {
          if (options.path == '/api/users/me') {
            handler.resolve(
              Response<dynamic>(
                requestOptions: options,
                data: {
                  'data': {
                    'id': 'me-uuid',
                    'username': 'budi',
                    'display_name': 'Budi',
                    'is_private': false,
                    'is_active': true,
                  },
                },
              ),
            );
            return;
          }
          if (options.path == '/api/search') {
            handler.resolve(
              Response<dynamic>(
                requestOptions: options,
                data: {
                  'data': {
                    'users': [
                      {
                        'id': 'sari-uuid',
                        'username': 'sari',
                        'display_name': 'Sari Moki',
                        'is_private': false,
                      },
                    ],
                    'videos': <dynamic>[],
                  },
                },
              ),
            );
            return;
          }
        });

        final matrixRepo = _makeTestMatrixRepository((options, handler) {
          calls.add((options.method, options.path));

          if (options.path == '/_matrix/client/v3/login' &&
              options.method == 'GET') {
            handler.resolve(
              Response<Map<String, dynamic>>(
                requestOptions: options,
                data: {
                  'flows': [
                    {
                      'type': 'm.login.sso',
                      'identity_providers': [
                        {'id': '401542301094051843', 'name': 'zitadel'},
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
            handler.resolve(
              Response<Map<String, dynamic>>(
                requestOptions: options,
                data: {
                  'user_id': '@budi:chat.mokibox.my.id',
                  'access_token': 'mx_tok_budi',
                  'device_id': 'MXDEV1',
                },
              ),
            );
            return;
          }
          if (options.path == '/_matrix/client/v3/sync') {
            syncCounter++;
            if (syncCounter == 1) {
              handler.resolve(
                Response<Map<String, dynamic>>(
                  requestOptions: options,
                  data: {
                    'next_batch': 'batch_1',
                    'account_data': {'events': <dynamic>[]},
                    'rooms': {'join': <String, dynamic>{}, 'invite': <String, dynamic>{}},
                  },
                ),
              );
              return;
            }
            handler.resolve(
              Response<Map<String, dynamic>>(
                requestOptions: options,
                data: {
                  'next_batch': 'batch_2',
                  'rooms': {
                    'invite': {
                      '!dm-sari:chat.mokibox.my.id': {
                        'invite_state': {
                          'events': [
                            {
                              'type': 'm.room.member',
                              'sender': '@sari:chat.mokibox.my.id',
                              'state_key': '@budi:chat.mokibox.my.id',
                              'origin_server_ts': 1700000005000,
                              'content': {'membership': 'invite', 'is_direct': true},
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
          if (options.path.contains('/account_data/m.direct') &&
              options.method == 'GET') {
            handler.resolve(
              Response<Map<String, dynamic>>(
                requestOptions: options,
                data: <String, dynamic>{},
              ),
            );
            return;
          }
          if (options.path.contains('/account_data/m.direct') &&
              options.method == 'PUT') {
            handler.resolve(
              Response<Map<String, dynamic>>(
                requestOptions: options,
                data: <String, dynamic>{},
              ),
            );
            return;
          }
          if (options.path == '/_matrix/client/v3/createRoom') {
            createdRoom = true;
            expect(options.data['invite'], ['@sari:chat.mokibox.my.id']);
            expect(options.data['is_direct'], isTrue);
            handler.resolve(
              Response<Map<String, dynamic>>(
                requestOptions: options,
                data: {'room_id': '!dm-sari:chat.mokibox.my.id'},
              ),
            );
            return;
          }
          if (options.path.contains('/send/m.room.message/')) {
            expect(options.data['msgtype'], 'm.text');
            expect(options.data['body'], 'Halo Sari!');
            expect(options.data['moki.listing_id'], 'lst-1');
            expect(options.data['moki.listing_title'], 'Sepeda');
            handler.resolve(
              Response<Map<String, dynamic>>(
                requestOptions: options,
                data: {'event_id': r'$sent_ev_1'},
              ),
            );
            return;
          }
          if (options.path.contains('/join/')) {
            handler.resolve(
              Response<Map<String, dynamic>>(
                requestOptions: options,
                data: {'room_id': '!dm-sari:chat.mokibox.my.id'},
              ),
            );
            return;
          }
          if (options.path.contains('/messages')) {
            handler.resolve(
              Response<Map<String, dynamic>>(
                requestOptions: options,
                data: {
                  'chunk': [
                    {
                      'event_id': r'$in_ev_1',
                      'type': 'm.room.message',
                      'sender': '@sari:chat.mokibox.my.id',
                      'origin_server_ts':
                          DateTime.now().millisecondsSinceEpoch + 10000,
                      'content': {
                        'msgtype': 'm.text',
                        'body': 'Halo juga Budi!',
                      },
                    },
                  ],
                },
              ),
            );
            return;
          }
          if (options.path.contains('/account_data/m.ignored_user_list')) {
            handler.resolve(
              Response<Map<String, dynamic>>(
                requestOptions: options,
                data: <String, dynamic>{},
              ),
            );
            return;
          }
        });

        final fakeAuth = _FakeMatrixAuthService();
        final store = InMemoryDmLocalStore();
        final container = ProviderContainer(
          overrides: [
            appConfigProvider.overrideWithValue(_testConfig),
            authControllerProvider.overrideWith(
              () => _FakeAuthController(
                const SessionTokens(accessToken: 'zitadel-tok'),
              ),
            ),
            apiClientProvider.overrideWithValue(api),
            dmRepositoryProvider.overrideWithValue(matrixRepo),
            matrixAuthServiceProvider.overrideWithValue(fakeAuth),
            dmLocalStoreProvider.overrideWithValue(store),
          ],
        );
        addTearDown(container.dispose);

        await container.read(authControllerProvider.future);
        await container.read(dmControllerProvider.notifier).ensureReady();
        var state = container.read(dmControllerProvider);
        expect(state.isReady, isFalse);
        expect(state.needsMatrixLogin, isTrue);

        final connected = await container
            .read(dmControllerProvider.notifier)
            .connectMatrix();
        expect(connected, isTrue);
        expect(fakeAuth.lastCallbackScheme, 'io.mokibox.matrix');

        state = container.read(dmControllerProvider);
        expect(state.isReady, isTrue);
        expect(state.needsMatrixLogin, isFalse);
        expect(state.myMxid, '@budi:chat.mokibox.my.id');

        await container
            .read(dmControllerProvider.notifier)
            .sendMessage(
              recipientUserId: 'sari-uuid',
              text: 'Halo Sari!',
              recipientHint: const UserSummary(
                id: 'sari-uuid',
                username: 'sari',
                displayName: 'Sari Moki',
                isPrivate: false,
              ),
              listingId: 'lst-1',
              listingTitle: 'Sepeda',
            );

        expect(createdRoom, isTrue);
        var msgs = container
            .read(dmControllerProvider)
            .messagesFor('sari-uuid');
        expect(msgs, hasLength(1));
        expect(msgs.single.id, r'$sent_ev_1');
        expect(msgs.single.status, DmMessageStatus.sent);

        await container.read(dmControllerProvider.notifier).pollInbox();
        msgs = container.read(dmControllerProvider).messagesFor('sari-uuid');
        expect(msgs, hasLength(2));
        expect(msgs.last.text, 'Halo juga Budi!');
        expect(msgs.last.isOutgoing, isFalse);

        await container
            .read(dmControllerProvider.notifier)
            .setBlocked('sari-uuid', blocked: true);
        expect(
          container
              .read(dmControllerProvider)
              .conversationFor('sari-uuid')
              ?.isBlockedByMe,
          isTrue,
        );
      },
    );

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
}
