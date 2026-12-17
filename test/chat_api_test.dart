import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mokibox/core/config/app_config.dart';
import 'package:mokibox/core/network/api_client.dart';
import 'package:mokibox/features/dm/data/chat_api_repository.dart';

const _config = AppConfig(
  apiBaseUrl: 'https://api.example.test',
  zitadelIssuerUrl: 'https://auth.example.test',
  zitadelNativeClientId: 'native-client',
  zitadelApplicationId: 'application',
  zitadelApiClientId: 'api-client',
  oidcApiProjectId: 'project',
  zitadelRedirectUri: 'io.mokibox:/oauthredirect',
);

typedef _Handler = void Function(
  RequestOptions options,
  RequestInterceptorHandler handler,
);

ChatApiRepository _repo(
  _Handler onRequest, {
  int retries = 2,
}) {
  final api = ApiClient(_config);
  api.dio.interceptors.add(InterceptorsWrapper(onRequest: onRequest));
  return ChatApiRepository(
    api,
    maxUnavailableRetries: retries,
    retryDelay: Duration.zero,
  );
}

void _ok(
  RequestOptions options,
  RequestInterceptorHandler handler,
  Object data, {
  int status = 200,
}) {
  handler.resolve(
    Response<dynamic>(requestOptions: options, statusCode: status, data: data),
  );
}

void _fail(
  RequestOptions options,
  RequestInterceptorHandler handler,
  int status, {
  String? code,
  Map<String, String>? headers,
}) {
  handler.reject(
    DioException(
      requestOptions: options,
      type: DioExceptionType.badResponse,
      response: Response<dynamic>(
        requestOptions: options,
        statusCode: status,
        headers: Headers.fromMap({
          for (final e in (headers ?? const <String, String>{}).entries)
            e.key: [e.value],
        }),
        data: code == null
            ? null
            : {
                'error': {'code': code, 'message': 'server says $code'},
              },
      ),
    ),
  );
}

Map<String, dynamic> _peerJson(String mxid) => {
  'user_id': 'uuid-$mxid',
  'matrix_user_id': mxid,
  'username': 'user_$mxid',
  'display_name': 'Nama $mxid',
  'avatar_url': 'https://cdn.example.test/$mxid.png',
};

Map<String, dynamic> _dmResponse({bool created = true}) => {
  'data': {
    'room_id': '!abc:chat.mokibox.my.id',
    'created': created,
    'peer': _peerJson('@123:chat.mokibox.my.id'),
  },
};

void main() {
  group('ChatApiRepository.startDm', () {
    test('mengirim hanya user_id, dan listing_id bila ada', () async {
      final bodies = <Map<String, dynamic>>[];
      final repo = _repo((options, handler) {
        expect(options.path, '/api/chat/dm');
        expect(options.method, 'POST');
        expect(options.headers['Authorization'], 'Bearer tok');
        bodies.add(Map<String, dynamic>.from(options.data as Map));
        _ok(options, handler, _dmResponse(), status: 201);
      });

      await repo.startDm(userId: 'u-1', accessToken: 'tok');
      await repo.startDm(userId: 'u-1', accessToken: 'tok', listingId: 'l-9');
      await repo.startDm(userId: 'u-1', accessToken: 'tok', listingId: '');

      expect(bodies[0], {'user_id': 'u-1'});
      expect(bodies[1], {'user_id': 'u-1', 'listing_id': 'l-9'});
      expect(bodies[2], {'user_id': 'u-1'});
    });

    test('membedakan room baru dan lama lewat `created`, bukan status code', () async {
      var created = true;
      final repo = _repo((options, handler) {
        // Status sengaja dibalik: yang dipakai harus field `created`.
        _ok(
          options,
          handler,
          _dmResponse(created: created),
          status: created ? 200 : 201,
        );
      });

      final first = await repo.startDm(userId: 'u', accessToken: 't');
      expect(first.created, isTrue);
      expect(first.roomId, '!abc:chat.mokibox.my.id');
      expect(first.peer.matrixUserId, '@123:chat.mokibox.my.id');
      expect(first.peer.displayName, 'Nama @123:chat.mokibox.my.id');

      created = false;
      final second = await repo.startDm(userId: 'u', accessToken: 't');
      expect(second.created, isFalse);
      expect(second.roomId, first.roomId);
    });

    test('respons tanpa room_id atau peer ditolak', () async {
      final repo = _repo((options, handler) {
        _ok(options, handler, {
          'data': {'created': true},
        });
      });
      await expectLater(
        repo.startDm(userId: 'u', accessToken: 't'),
        throwsA(
          isA<ChatDmException>().having(
            (e) => e.failure,
            'failure',
            ChatDmFailure.unknown,
          ),
        ),
      );
    });

    final cases =
        <(String, int, String?, ChatDmFailure, bool, Map<String, String>?)>[
          ('400 CHAT_SELF', 400, 'CHAT_SELF', ChatDmFailure.self, false, null),
          (
            '400 VALIDATION_ERROR',
            400,
            'VALIDATION_ERROR',
            ChatDmFailure.validation,
            false,
            null,
          ),
          ('404 NOT_FOUND', 404, 'NOT_FOUND', ChatDmFailure.notFound, false, null),
          (
            '429',
            429,
            'RATE_LIMITED',
            ChatDmFailure.rateLimited,
            true,
            {'retry-after': '12'},
          ),
          (
            '503 CHAT_UNAVAILABLE',
            503,
            'CHAT_UNAVAILABLE',
            ChatDmFailure.unavailable,
            true,
            null,
          ),
          ('500', 500, null, ChatDmFailure.unknown, true, null),
        ];
    for (final c in cases) {
      test('memetakan error ${c.$1}', () async {
        var calls = 0;
        final repo = _repo(retries: 0, (options, handler) {
          calls++;
          _fail(options, handler, c.$2, code: c.$3, headers: c.$6);
        });

        Object? error;
        try {
          await repo.startDm(userId: 'u', accessToken: 't');
        } catch (e) {
          error = e;
        }

        expect(error, isA<ChatDmException>());
        final e = error! as ChatDmException;
        expect(e.failure, c.$4);
        expect(e.retryable, c.$5);
        expect(e.statusCode, c.$2);
        expect(e.message, isNotEmpty);
        // Pesan untuk 404 tidak boleh membocorkan alasan.
        if (c.$4 == ChatDmFailure.notFound) {
          expect(e.message, 'Tidak bisa memulai chat dengan pengguna ini.');
        }
        if (c.$4 == ChatDmFailure.rateLimited) {
          expect(e.retryAfter, 12);
          expect(e.message, contains('12 detik'));
        }
        // 429 tidak boleh di-retry otomatis; error lain pun hanya sekali
        // karena retries = 0.
        expect(calls, 1);
      });
    }

    test('401 melempar unauthorized setelah refresh token gagal', () async {
      final repo = _repo((options, handler) {
        _fail(options, handler, 401);
      });
      await expectLater(
        repo.startDm(userId: 'u', accessToken: 't'),
        throwsA(
          isA<ChatDmException>().having(
            (e) => e.failure,
            'failure',
            ChatDmFailure.unauthorized,
          ),
        ),
      );
    });

    test('503 CHAT_UNAVAILABLE di-retry lalu berhasil', () async {
      var calls = 0;
      final repo = _repo((options, handler) {
        calls++;
        if (calls < 3) {
          _fail(options, handler, 503, code: 'CHAT_UNAVAILABLE');
        } else {
          _ok(options, handler, _dmResponse());
        }
      });
      final result = await repo.startDm(userId: 'u', accessToken: 't');
      expect(result.roomId, '!abc:chat.mokibox.my.id');
      expect(calls, 3);
    });

    test('503 terus-menerus berhenti setelah batas retry', () async {
      var calls = 0;
      final repo = _repo((options, handler) {
        calls++;
        _fail(options, handler, 503, code: 'CHAT_UNAVAILABLE');
      });
      await expectLater(
        repo.startDm(userId: 'u', accessToken: 't'),
        throwsA(
          isA<ChatDmException>().having(
            (e) => e.failure,
            'failure',
            ChatDmFailure.unavailable,
          ),
        ),
      );
      expect(calls, 3); // 1 percobaan + 2 retry
    });

    test('404 dan 429 tidak di-retry', () async {
      for (final status in [404, 429]) {
        var calls = 0;
        final repo = _repo((options, handler) {
          calls++;
          _fail(options, handler, status, code: 'X');
        });
        await expectLater(
          repo.startDm(userId: 'u', accessToken: 't'),
          throwsA(isA<ChatDmException>()),
        );
        expect(calls, 1, reason: 'status $status');
      }
    });
  });

  group('ChatApiRepository.resolve', () {
    List<String> idsOf(RequestOptions o) =>
        List<String>.from((o.data as Map)['matrix_user_ids'] as List);

    test('membagi menjadi batch maksimal 50 dan membuang duplikat', () async {
      final batches = <List<String>>[];
      final repo = _repo((options, handler) {
        expect(options.path, '/api/chat/resolve');
        batches.add(idsOf(options));
        _ok(options, handler, {
          'data': {
            'users': [for (final id in idsOf(options)) _peerJson(id)],
          },
        });
      });

      final ids = [for (var i = 0; i < 120; i++) '@u$i:chat.mokibox.my.id'];
      final result = await repo.resolve(
        [...ids, ...ids.take(10), '  ', ''],
        accessToken: 'tok',
      );

      expect(batches.map((b) => b.length), [50, 50, 20]);
      expect(batches.expand((b) => b).toSet(), hasLength(120));
      expect(result, hasLength(120));
      expect(result['@u7:chat.mokibox.my.id']?.userId, 'uuid-@u7:chat.mokibox.my.id');
    });

    test('tanpa input tidak mengirim request', () async {
      var calls = 0;
      final repo = _repo((options, handler) {
        calls++;
        _ok(options, handler, {
          'data': {'users': <dynamic>[]},
        });
      });
      expect(await repo.resolve(const [], accessToken: 't'), isEmpty);
      expect(await repo.resolve(['', ' '], accessToken: 't'), isEmpty);
      expect(calls, 0);
    });

    test('ID tidak dikenal dilewati dan kunci hasil huruf kecil', () async {
      final repo = _repo((options, handler) {
        _ok(options, handler, {
          'data': {
            'users': [_peerJson('@known:chat.mokibox.my.id')],
          },
        });
      });
      final result = await repo.resolve([
        '@Known:chat.mokibox.my.id',
        '@ghost:chat.mokibox.my.id',
      ], accessToken: 't');

      expect(result.keys, ['@known:chat.mokibox.my.id']);
      expect(result['@ghost:chat.mokibox.my.id'], isNull);
    });

    test('users kosong atau tidak ada tidak error', () async {
      final repo = _repo((options, handler) {
        _ok(options, handler, {
          'data': {'users': <dynamic>[]},
        });
      });
      expect(await repo.resolve(['@a:s'], accessToken: 't'), isEmpty);

      final repo2 = _repo((options, handler) {
        _ok(options, handler, {'data': <String, dynamic>{}});
      });
      expect(await repo2.resolve(['@a:s'], accessToken: 't'), isEmpty);
    });

    test('error server dipetakan ke ChatDmException', () async {
      final repo = _repo((options, handler) {
        _fail(
          options,
          handler,
          429,
          code: 'RATE_LIMITED',
          headers: {'retry-after': '5'},
        );
      });
      await expectLater(
        repo.resolve(['@a:s'], accessToken: 't'),
        throwsA(
          isA<ChatDmException>()
              .having((e) => e.failure, 'failure', ChatDmFailure.rateLimited)
              .having((e) => e.retryAfter, 'retryAfter', 5),
        ),
      );
    });
  });
}
