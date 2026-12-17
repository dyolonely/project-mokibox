import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mokibox/core/config/app_config.dart';
import 'package:mokibox/core/network/api_client.dart';
import 'package:mokibox/core/network/api_error.dart';
import 'package:mokibox/features/dm/providers/dm_controller.dart';
import 'package:mokibox/features/feed/data/feed_repository.dart';
import 'package:mokibox/features/feed/models/video.dart';
import 'package:mokibox/features/feed/presentation/hashtag_page.dart';
import 'package:mokibox/features/feed/presentation/video_detail_page.dart';
import 'package:mokibox/features/feed/presentation/video_share_sheet.dart';
import 'package:mokibox/features/marketplace/data/marketplace_repository.dart';
import 'package:mokibox/features/marketplace/models/listing.dart';
import 'package:mokibox/features/marketplace/presentation/edit_listing_page.dart';
import 'package:mokibox/features/marketplace/presentation/listing_detail_page.dart';
import 'package:mokibox/features/marketplace/presentation/moderation_reports_page.dart';
import 'package:mokibox/features/marketplace/presentation/seller_listings_page.dart';
import 'package:mokibox/features/notifications/data/notification_repository.dart';
import 'package:mokibox/features/notifications/presentation/notifications_page.dart';
import 'package:mokibox/features/profile/data/user_repository.dart';
import 'package:mokibox/features/profile/presentation/profile_page.dart';
import 'package:mokibox/features/social/data/social_repository.dart';
import 'package:mokibox/features/upload/data/upload_service.dart';
import 'package:mokibox/features/upload/presentation/upload_page.dart';

class _StubDmController extends DmController {
  @override
  DmState build() => const DmState.unauthenticated();
}

ApiClient _makeClient(
  void Function(RequestOptions options, RequestInterceptorHandler handler)
  onRequest,
) {
  final client = ApiClient(
    const AppConfig(
      apiBaseUrl: 'https://api.example.test',
      zitadelIssuerUrl: 'https://auth.example.test',
      zitadelNativeClientId: 'native-client',
      zitadelApplicationId: 'application',
      zitadelApiClientId: 'api-client',
      oidcApiProjectId: 'project',
      zitadelRedirectUri: 'mokibox:/callback',
    ),
  );
  client.dio.interceptors.add(InterceptorsWrapper(onRequest: onRequest));
  return client;
}

Map<String, dynamic> _sampleVideoJson({
  String id = 'video-1',
  bool isOwner = true,
  bool canDownload = true,
  bool? allowDownload = true,
  String? shareUrl = 'https://mokibox.my.id/v/video-1',
  List<String> hashtags = const ['mokibox', 'lucu'],
}) => {
  'id': id,
  'user_id': 'user-1',
  'title': 'Video Keren',
  'description': 'Deskripsi #mokibox #lucu',
  'duration_seconds': 15,
  'status': 'READY',
  'retry_count': 0,
  'likes_count': 12,
  'views_count': 100,
  'comments_count': 3,
  'created_at': '2026-12-17T00:00:00Z',
  'thumbnail_url': null,
  'hls_playlist_url': null,
  'liked_by_me': false,
  'is_owner': isOwner,
  'hashtags': hashtags,
  'can_download': canDownload,
  'allow_download': ?allowDownload,
  'share_url': shareUrl,
  'user': {
    'id': 'user-1',
    'username': 'suna',
    'display_name': 'Suna',
    'avatar_url': null,
    'is_private': false,
  },
};

Map<String, dynamic> _sampleListingJson({
  String id = 'listing-1',
  String sellerId = 'seller-1',
}) => {
  'id': id,
  'seller': {
    'user_id': sellerId,
    'username': 'penjual',
    'display_name': 'Toko Moki',
  },
  'category': {'slug': 'electronics', 'name': 'Elektronik'},
  'title': 'Kamera Bekas Mulus',
  'description': 'Kondisi bagus lengkap dus',
  'price_idr': 1500000,
  'city': 'Jakarta',
  'condition': 'like_new',
  'status': 'active',
  'images': [
    {
      'id': 'img-1',
      'url': 'https://cdn.example.test/1.jpg',
      'sort_order': 0,
      'is_cover': true,
    },
    {
      'id': 'img-2',
      'url': 'https://cdn.example.test/2.jpg',
      'sort_order': 1,
      'is_cover': false,
    },
  ],
  'is_favorite': false,
  'created_at': '2026-12-17T00:00:00Z',
  'updated_at': '2026-12-17T00:00:00Z',
  'expires_at': '2027-01-17T00:00:00Z',
};

void main() {
  group('Video repository & models', () {
    test('Video.fromJson memparsing hashtags, download flags, dan share_url', () {
      final v = Video.fromJson(_sampleVideoJson());
      expect(v.hashtags, ['mokibox', 'lucu']);
      expect(v.canDownload, isTrue);
      expect(v.allowDownload, isTrue);
      expect(v.shareUrl, 'https://mokibox.my.id/v/video-1');
    });

    test('FeedRepository memanggil detail, download, dan download-permission', () async {
      final requests = <String>[];
      final client = _makeClient((options, handler) {
        requests.add('${options.method} ${options.path}');
        if (options.path == '/api/videos/video-1' && options.method == 'GET') {
          handler.resolve(
            Response(
              requestOptions: options,
              data: {'data': _sampleVideoJson()},
            ),
          );
          return;
        }
        if (options.path == '/api/videos/video-1/download') {
          handler.resolve(
            Response(
              requestOptions: options,
              data: {
                'data': {
                  'video_id': 'video-1',
                  'download_url': 'https://r2.example.test/video-1.mp4',
                  'filename': 'video-keren.mp4',
                  'size_bytes': 1024000,
                  'expires_in_seconds': 300,
                },
              },
            ),
          );
          return;
        }
        if (options.path == '/api/videos/video-1/download-permission') {
          expect(options.data, {'allow_download': false});
          handler.resolve(
            Response(
              requestOptions: options,
              data: {
                'data': {'video_id': 'video-1', 'allow_download': false},
              },
            ),
          );
          return;
        }
        handler.reject(DioException(requestOptions: options));
      });

      final repo = FeedRepository(client);
      final detail = await repo.getVideoDetail(
        videoId: 'video-1',
        accessToken: 'tok',
      );
      expect(detail.id, 'video-1');

      final dl = await repo.getDownloadInfo(
        videoId: 'video-1',
        accessToken: 'tok',
      );
      expect(dl.filename, 'video-keren.mp4');

      final perm = await repo.updateDownloadPermission(
        videoId: 'video-1',
        accessToken: 'tok',
        allowDownload: false,
      );
      expect(perm.allowDownload, isFalse);
      expect(requests, [
        'GET /api/videos/video-1',
        'GET /api/videos/video-1/download',
        'PATCH /api/videos/video-1/download-permission',
      ]);
    });
  });

  group('Hashtag repository & UI', () {
    test('FeedRepository memanggil trending, search, detail, dan videos', () async {
      final paths = <String>[];
      final client = _makeClient((options, handler) {
        paths.add(options.path);
        if (options.path == '/api/hashtags/trending' ||
            options.path == '/api/hashtags/search') {
          handler.resolve(
            Response(
              requestOptions: options,
              data: {
                'data': [
                  {'name': 'mokibox', 'videos_count': 7},
                ],
                'pagination': {'next_cursor': null},
              },
            ),
          );
          return;
        }
        if (options.path == '/api/hashtags/mokibox') {
          handler.resolve(
            Response(
              requestOptions: options,
              data: {
                'data': {'name': 'mokibox', 'videos_count': 7},
              },
            ),
          );
          return;
        }
        if (options.path == '/api/hashtags/mokibox/videos') {
          handler.resolve(
            Response(
              requestOptions: options,
              data: {
                'data': [_sampleVideoJson()],
                'pagination': {'next_cursor': null},
              },
            ),
          );
          return;
        }
        handler.reject(DioException(requestOptions: options));
      });

      final repo = FeedRepository(client);
      final trending = await repo.getTrendingHashtags(accessToken: 'tok');
      expect(trending.single.name, 'mokibox');

      final searched = await repo.searchHashtags(
        query: '#moki',
        accessToken: 'tok',
      );
      expect(searched.single.videosCount, 7);

      final info = await repo.getHashtag(name: '#MokiBox');
      expect(info.name, 'mokibox');

      final vids = await repo.getHashtagVideos(name: 'mokibox');
      expect(vids.data.single.id, 'video-1');
      expect(paths, [
        '/api/hashtags/trending',
        '/api/hashtags/search',
        '/api/hashtags/mokibox',
        '/api/hashtags/mokibox/videos',
      ]);
    });

    testWidgets('HashtagPage menampilkan header dan grid video', (tester) async {
      final client = _makeClient((options, handler) {
        if (options.path == '/api/hashtags/mokibox') {
          handler.resolve(
            Response(
              requestOptions: options,
              data: {
                'data': {'name': 'mokibox', 'videos_count': 3},
              },
            ),
          );
          return;
        }
        handler.resolve(
          Response(
            requestOptions: options,
            data: {
              'data': [_sampleVideoJson()],
              'pagination': {'next_cursor': null},
            },
          ),
        );
      });
      final feedRepo = FeedRepository(client);

      await tester.pumpWidget(
        MaterialApp(
          home: HashtagPage(
            tagName: 'mokibox',
            repository: feedRepo,
            socialRepository: SocialRepository(client),
            accessToken: 'tok',
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('#mokibox'), findsAtLeastNWidgets(1));
      expect(find.text('3 video'), findsOneWidget);
      expect(find.text('100'), findsOneWidget);
    });

    testWidgets('UploadPage menampilkan autocomplete hashtag dan menyisipkan tag', (
      tester,
    ) async {
      final client = _makeClient((options, handler) {
        handler.resolve(
          Response(
            requestOptions: options,
            data: {
              'data': [
                {'name': 'mokibox', 'videos_count': 12},
              ],
              'pagination': {'next_cursor': null},
            },
          ),
        );
      });

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: UploadPage(
              service: UploadService(client),
              feedRepository: FeedRepository(client),
              accessToken: 'tok',
            ),
          ),
        ),
      );

      final descField = find.widgetWithText(
        TextField,
        'Deskripsi Video (opsional)',
      );
      await tester.tap(descField);
      await tester.enterText(descField, 'Seru banget #moki');
      await tester.pump(const Duration(milliseconds: 350));
      await tester.pumpAndSettle();

      expect(find.text('#mokibox (12)'), findsOneWidget);
      await tester.tap(find.text('#mokibox (12)'));
      await tester.pumpAndSettle();

      final controller = tester.widget<TextField>(descField).controller!;
      expect(controller.text, 'Seru banget #mokibox ');
    });
  });

  group('Video share & notification detail', () {
    testWidgets('VideoShareSheet menampilkan share link dan switch izin unduh pemilik', (
      tester,
    ) async {
      bool? patchedAllow;
      final client = _makeClient((options, handler) {
        if (options.path == '/api/videos/video-1/download-permission') {
          patchedAllow = (options.data as Map)['allow_download'] as bool;
          handler.resolve(
            Response(
              requestOptions: options,
              data: {
                'data': {'video_id': 'video-1', 'allow_download': patchedAllow},
              },
            ),
          );
          return;
        }
        handler.reject(DioException(requestOptions: options));
      });
      Video? updatedVideo;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: VideoShareSheet(
              video: Video.fromJson(_sampleVideoJson()),
              repository: FeedRepository(client),
              accessToken: 'tok',
              onVideoUpdated: (v) => updatedVideo = v,
            ),
          ),
        ),
      );

      expect(find.text('https://mokibox.my.id/v/video-1'), findsOneWidget);
      expect(find.text('Salin tautan video'), findsOneWidget);
      expect(find.text('Unduh Video (MP4)'), findsOneWidget);
      expect(find.text('Izinkan video diunduh'), findsOneWidget);

      await tester.tap(find.byType(Switch));
      await tester.pumpAndSettle();

      expect(patchedAllow, isFalse);
      expect(updatedVideo?.allowDownload, isFalse);
    });

    testWidgets('NotificationsPage membuka VideoDetailPage saat notifikasi diklik', (
      tester,
    ) async {
      final client = _makeClient((options, handler) {
        if (options.path == '/api/notifications') {
          handler.resolve(
            Response(
              requestOptions: options,
              data: {
                'data': [
                  {
                    'id': 'notif-1',
                    'user_id': 'user-1',
                    'actor_id': 'user-2',
                    'type': 'like',
                    'payload': {
                      'video_id': 'video-1',
                      'video_title': 'Video Keren',
                    },
                    'is_read': false,
                    'created_at': '2026-12-17T00:00:00Z',
                  },
                ],
                'pagination': {'next_cursor': null},
              },
            ),
          );
          return;
        }
        if (options.path == '/api/videos/video-1') {
          handler.resolve(
            Response(
              requestOptions: options,
              data: {'data': _sampleVideoJson()},
            ),
          );
          return;
        }
        handler.resolve(Response(requestOptions: options, data: {}));
      });

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            dmControllerProvider.overrideWith(_StubDmController.new),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: NotificationsPage(
                repository: NotificationRepository(client),
                feedRepository: FeedRepository(client),
                socialRepository: SocialRepository(client),
                userRepository: UserRepository(client),
                accessToken: 'tok',
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byType(ListTile).first);
      await tester.pumpAndSettle();

      expect(find.byType(VideoDetailPage), findsOneWidget);
      expect(find.text('Video Keren'), findsOneWidget);
    });
  });

  group('Profil username & privasi', () {
    test('UserRepository.updateMyUsername memanggil PUT /api/users/me/username dan memetakan 409/429', () async {
      final client = _makeClient((options, handler) {
        if (options.path == '/api/users/me/username') {
          final body = options.data as Map;
          if (body['username'] == 'taken') {
            handler.reject(
              DioException(
                requestOptions: options,
                response: Response(
                  requestOptions: options,
                  statusCode: 409,
                  data: {
                    'error': {
                      'code': 'USERNAME_TAKEN',
                      'message': 'already used',
                    },
                  },
                ),
              ),
            );
            return;
          }
          handler.resolve(
            Response(
              requestOptions: options,
              data: {
                'data': {
                  'id': 'user-1',
                  'username': body['username'],
                  'display_name': 'Suna',
                  'bio': null,
                  'avatar_url': null,
                  'is_private': true,
                  'is_active': true,
                  'created_at': '2026-12-17T00:00:00Z',
                  'username_changed_at': '2026-12-17T05:00:00Z',
                  'default_allow_download': false,
                },
              },
            ),
          );
          return;
        }
        handler.reject(DioException(requestOptions: options));
      });

      final repo = UserRepository(client);
      final updated = await repo.updateMyUsername(
        accessToken: 'tok',
        username: 'Suna_Baru',
      );
      expect(updated.username, 'suna_baru');
      expect(updated.isPrivate, isTrue);
      expect(updated.defaultAllowDownload, isFalse);
      expect(updated.usernameChangedAt, isNotNull);

      await expectLater(
        repo.updateMyUsername(accessToken: 'tok', username: 'taken'),
        throwsA(
          isA<ApiError>().having((e) => e.code, 'code', 'USERNAME_TAKEN'),
        ),
      );
    });

    testWidgets('ProfilePage menampilkan chip privasi dan dialog ganti username', (
      tester,
    ) async {
      final putCalls = <Map<String, dynamic>>[];
      final client = _makeClient((options, handler) {
        if (options.path == '/api/users/me' && options.method == 'GET') {
          handler.resolve(
            Response(
              requestOptions: options,
              data: {
                'data': {
                  'id': 'user-1',
                  'username': 'suna',
                  'display_name': 'Suna',
                  'bio': 'Halo',
                  'avatar_url': null,
                  'is_private': false,
                  'is_active': true,
                  'created_at': '2026-12-17T00:00:00Z',
                  'default_allow_download': true,
                },
              },
            ),
          );
          return;
        }
        if (options.path == '/api/users/user-1' && options.method == 'GET') {
          handler.resolve(
            Response(
              requestOptions: options,
              data: {
                'data': {
                  'id': 'user-1',
                  'username': 'suna',
                  'display_name': 'Suna',
                  'bio': 'Halo',
                  'avatar_url': null,
                  'is_private': false,
                  'is_active': true,
                  'created_at': '2026-12-17T00:00:00Z',
                  'is_following': false,
                  'follower_count': 5,
                  'following_count': 2,
                },
              },
            ),
          );
          return;
        }
        if (options.path == '/api/users/user-1/videos') {
          handler.resolve(
            Response(
              requestOptions: options,
              data: {'data': <dynamic>[], 'pagination': {'next_cursor': null}},
            ),
          );
          return;
        }
        if (options.path == '/api/users/me' && options.method == 'PUT') {
          final body = Map<String, dynamic>.from(options.data as Map);
          putCalls.add(body);
          handler.resolve(
            Response(
              requestOptions: options,
              data: {
                'data': {
                  'id': 'user-1',
                  'username': 'suna',
                  'display_name': 'Suna',
                  'bio': 'Halo',
                  'avatar_url': null,
                  'is_private': body['is_private'] ?? false,
                  'is_active': true,
                  'created_at': '2026-12-17T00:00:00Z',
                  'default_allow_download': true,
                },
              },
            ),
          );
          return;
        }
        if (options.path == '/api/users/me/username') {
          handler.resolve(
            Response(
              requestOptions: options,
              data: {
                'data': {
                  'id': 'user-1',
                  'username': (options.data as Map)['username'],
                  'display_name': 'Suna',
                  'bio': 'Halo',
                  'avatar_url': null,
                  'is_private': true,
                  'is_active': true,
                  'created_at': '2026-12-17T00:00:00Z',
                  'username_changed_at': '2026-12-17T05:00:00Z',
                  'default_allow_download': true,
                },
              },
            ),
          );
          return;
        }
        handler.reject(DioException(requestOptions: options));
      });

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            dmControllerProvider.overrideWith(_StubDmController.new),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: ProfilePage(
                repository: UserRepository(client),
                socialRepository: SocialRepository(client),
                feedRepository: FeedRepository(client),
                accessToken: 'tok',
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Akun Publik'), findsOneWidget);
      await tester.tap(find.text('Akun Publik'));
      await tester.pumpAndSettle();

      expect(putCalls.single['is_private'], isTrue);
      expect(find.text('Akun Privat'), findsOneWidget);

      await tester.tap(find.byTooltip('Ganti username'));
      await tester.pumpAndSettle();

      expect(find.text('Ganti Username'), findsOneWidget);
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Username baru'),
        'suna_moki',
      );
      await tester.tap(find.text('Simpan'));
      await tester.pumpAndSettle();

      expect(find.text('@suna_moki'), findsOneWidget);
    });
  });

  group('Marketplace edit, foto, seller, revoke contact, dan moderasi', () {
    test('MarketplaceRepository memanggil semua endpoint baru dengan benar', () async {
      final calls = <String>[];
      final client = _makeClient((options, handler) {
        calls.add('${options.method} ${options.path}');
        if (options.method == 'PUT' &&
            options.path == '/api/marketplace/listings/listing-1') {
          handler.resolve(
            Response(
              requestOptions: options,
              data: {'data': _sampleListingJson()},
            ),
          );
          return;
        }
        if (options.method == 'DELETE' &&
            options.path == '/api/marketplace/listings/listing-1/images/img-2') {
          handler.resolve(Response(requestOptions: options, statusCode: 204));
          return;
        }
        if (options.method == 'POST' &&
            options.path ==
                '/api/marketplace/listings/listing-1/images/img-2/cover') {
          handler.resolve(
            Response(
              requestOptions: options,
              data: {
                'data': {'image_id': 'img-2', 'is_cover': true},
              },
            ),
          );
          return;
        }
        if (options.method == 'GET' &&
            options.path == '/api/marketplace/users/seller-1/listings') {
          handler.resolve(
            Response(
              requestOptions: options,
              data: {
                'data': [_sampleListingJson()],
                'pagination': {'next_cursor': null},
              },
            ),
          );
          return;
        }
        if (options.method == 'DELETE' &&
            options.path == '/api/marketplace/listings/listing-1/contact') {
          expect(options.queryParameters['buyer_id'], 'buyer-1');
          handler.resolve(
            Response(
              requestOptions: options,
              data: {
                'data': {'listing_id': 'listing-1', 'revoked': true},
              },
            ),
          );
          return;
        }
        if (options.method == 'GET' &&
            options.path == '/api/marketplace/moderation/reports') {
          handler.resolve(
            Response(
              requestOptions: options,
              data: {
                'data': [
                  {
                    'id': 'rep-1',
                    'listing_id': 'listing-1',
                    'reporter_user_id': 'buyer-1',
                    'reason': 'scam',
                    'status': 'open',
                    'listing_title': 'Kamera Bekas Mulus',
                    'reporter_username': 'pembeli',
                  },
                ],
                'pagination': {'next_cursor': null},
              },
            ),
          );
          return;
        }
        if (options.method == 'POST' &&
            options.path ==
                '/api/marketplace/moderation/reports/rep-1/review') {
          handler.resolve(
            Response(
              requestOptions: options,
              data: {
                'data': {
                  'id': 'rep-1',
                  'listing_id': 'listing-1',
                  'reporter_user_id': 'buyer-1',
                  'reason': 'scam',
                  'status': 'resolved',
                  'resolution': 'resolved',
                  'review_note': 'Dihapus',
                },
              },
            ),
          );
          return;
        }
        handler.reject(DioException(requestOptions: options));
      });

      final repo = MarketplaceRepository(client);
      await repo.updateListing(
        token: 'tok',
        id: 'listing-1',
        category: 'electronics',
        title: 'Kamera Baru',
        description: 'Mulus',
        priceIdr: 1500000,
        city: 'Jakarta',
        condition: 'good',
      );
      await repo.deleteImage(
        token: 'tok',
        listingId: 'listing-1',
        imageId: 'img-2',
      );
      await repo.setCoverImage(
        token: 'tok',
        listingId: 'listing-1',
        imageId: 'img-2',
      );
      final sellerPage = await repo.sellerListings('tok', 'seller-1');
      expect(sellerPage.data.single.id, 'listing-1');

      final revoked = await repo.revokeContact(
        'tok',
        'listing-1',
        buyerId: 'buyer-1',
      );
      expect(revoked, isTrue);

      final reports = await repo.listModerationReports(
        token: 'tok',
        status: 'open',
      );
      expect(reports.data.single.reason, 'scam');

      final reviewed = await repo.reviewModerationReport(
        token: 'tok',
        reportId: 'rep-1',
        resolution: 'resolved',
        note: 'Dihapus',
      );
      expect(reviewed.status, 'resolved');

      expect(calls, [
        'PUT /api/marketplace/listings/listing-1',
        'DELETE /api/marketplace/listings/listing-1/images/img-2',
        'POST /api/marketplace/listings/listing-1/images/img-2/cover',
        'GET /api/marketplace/users/seller-1/listings',
        'DELETE /api/marketplace/listings/listing-1/contact',
        'GET /api/marketplace/moderation/reports',
        'POST /api/marketplace/moderation/reports/rep-1/review',
      ]);
    });

    testWidgets('EditListingPage bisa mengubah foto sampul, hapus foto, dan simpan iklan', (
      tester,
    ) async {
      final calls = <String>[];
      final listing = Listing.fromJson(_sampleListingJson());
      final client = _makeClient((options, handler) {
        calls.add('${options.method} ${options.path}');
        if (options.path.endsWith('/cover')) {
          handler.resolve(
            Response(
              requestOptions: options,
              data: {
                'data': {'image_id': 'img-2', 'is_cover': true},
              },
            ),
          );
          return;
        }
        if (options.method == 'DELETE') {
          handler.resolve(Response(requestOptions: options, statusCode: 204));
          return;
        }
        if (options.method == 'PUT') {
          handler.resolve(
            Response(
              requestOptions: options,
              data: {'data': _sampleListingJson()},
            ),
          );
          return;
        }
        handler.reject(DioException(requestOptions: options));
      });

      await tester.pumpWidget(
        MaterialApp(
          home: EditListingPage(
            repository: MarketplaceRepository(client),
            accessToken: 'tok',
            listing: listing,
            categories: const [
              MarketplaceCategory(slug: 'electronics', name: 'Elektronik'),
            ],
          ),
        ),
      );

      expect(find.text('Jadi sampul'), findsOneWidget);
      await tester.tap(find.text('Jadi sampul'));
      await tester.pumpAndSettle();
      expect(calls, contains('POST /api/marketplace/listings/listing-1/images/img-2/cover'));

      ScaffoldMessenger.of(
        tester.element(find.byType(EditListingPage)),
      ).hideCurrentSnackBar();
      await tester.pumpAndSettle();

      await tester.drag(find.byType(ListView).first, const Offset(0, -600));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Simpan perubahan'));
      await tester.pumpAndSettle();
      expect(calls, contains('PUT /api/marketplace/listings/listing-1'));
    });

    testWidgets('ModerationReportsPage menampilkan laporan dan aksi review', (
      tester,
    ) async {
      final client = _makeClient((options, handler) {
        if (options.method == 'GET' &&
            options.path == '/api/marketplace/moderation/reports') {
          handler.resolve(
            Response(
              requestOptions: options,
              data: {
                'data': [
                  {
                    'id': 'rep-1',
                    'listing_id': 'listing-1',
                    'reporter_user_id': 'buyer-1',
                    'reason': 'scam',
                    'details': 'Penjual mencurigakan',
                    'status': 'open',
                    'listing_title': 'Kamera Bekas Mulus',
                    'reporter_username': 'pembeli',
                  },
                ],
                'pagination': {'next_cursor': null},
              },
            ),
          );
          return;
        }
        if (options.method == 'POST' &&
            options.path ==
                '/api/marketplace/moderation/reports/rep-1/review') {
          handler.resolve(
            Response(
              requestOptions: options,
              data: {
                'data': {
                  'id': 'rep-1',
                  'listing_id': 'listing-1',
                  'reporter_user_id': 'buyer-1',
                  'reason': 'scam',
                  'status': 'resolved',
                  'resolution': 'resolved',
                },
              },
            ),
          );
          return;
        }
        handler.reject(DioException(requestOptions: options));
      });

      await tester.pumpWidget(
        MaterialApp(
          home: ModerationReportsPage(
            repository: MarketplaceRepository(client),
            accessToken: 'tok',
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Kamera Bekas Mulus'), findsOneWidget);
      expect(find.text('Penipuan'), findsOneWidget);

      await tester.tap(find.text('Selesaikan'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Selesaikan').last);
      await tester.pumpAndSettle();

      expect(find.text('Tidak ada laporan untuk filter ini.'), findsOneWidget);
    });

    testWidgets('ListingDetailPage membuka SellerListingsPage dan SellerListingsPage memuat iklan penjual', (
      tester,
    ) async {
      final listing = Listing.fromJson(_sampleListingJson());
      final client = _makeClient((options, handler) {
        if (options.path == '/api/marketplace/listings/listing-1') {
          handler.resolve(
            Response(
              requestOptions: options,
              data: {'data': _sampleListingJson()},
            ),
          );
          return;
        }
        if (options.path == '/api/marketplace/users/seller-1/listings') {
          handler.resolve(
            Response(
              requestOptions: options,
              data: {
                'data': [_sampleListingJson()],
                'pagination': {'next_cursor': null},
              },
            ),
          );
          return;
        }
        handler.reject(DioException(requestOptions: options));
      });

      await tester.pumpWidget(
        MaterialApp(
          home: ListingDetailPage(
            repository: MarketplaceRepository(client),
            accessToken: 'tok',
            listing: listing,
            currentUserId: 'buyer-1',
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.drag(find.byType(ListView).first, const Offset(0, -700));
      await tester.pumpAndSettle();
      expect(find.text('Lihat semua iklan penjual'), findsOneWidget);
      await tester.tap(find.text('Lihat semua iklan penjual'));
      await tester.pumpAndSettle();

      expect(find.byType(SellerListingsPage), findsOneWidget);
      expect(find.text('Kamera Bekas Mulus'), findsOneWidget);
    });
  });
}
