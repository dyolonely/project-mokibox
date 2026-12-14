import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:video_player/video_player.dart';

import '../config/app_config.dart';
import '../network/api_error.dart';

const String kAndroidUserAgent =
    'Mozilla/5.0 (Linux; Android 13) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Mobile Safari/537.36';

const Map<String, String> kStandardHttpHeaders = {
  'User-Agent': kAndroidUserAgent,
  'Accept': '*/*',
};

/// Masa berlaku cache playlist lokal (segmen presigned R2 berlaku 15 menit).
const Duration _kPlaylistCacheTtl = Duration(minutes: 10);

class _CachedPlaylist {
  const _CachedPlaylist({required this.file, required this.cachedAt});

  final File file;
  final DateTime cachedAt;

  bool get isFresh =>
      DateTime.now().difference(cachedAt) < _kPlaylistCacheTtl;
}

final Map<String, _CachedPlaylist> _playlistCache = {};
final Map<String, Future<File>> _inFlightPlaylists = {};

final Dio _playlistDio = Dio(
  BaseOptions(
    connectTimeout: const Duration(seconds: 15),
    receiveTimeout: const Duration(seconds: 20),
    sendTimeout: const Duration(seconds: 20),
    headers: kStandardHttpHeaders,
    responseType: ResponseType.plain,
  ),
);

/// Membuat [VideoPlayerController] untuk link playlist HLS dari backend.
///
/// Endpoint `/api/videos/{id}/playlist.m3u8` menerapkan rate limit per-IP (~30
/// burst). Jika ExoPlayer mengambil master + varian berulang kali saat user
/// melakukan refresh cepat, server membalas HTTP 429 (`RATE_LIMITED`) yang oleh
/// ExoPlayer diubah menjadi `ExoPlaybackException: Source error`.
///
/// Di Android, fungsi ini mengambil playlist varian (`720p`, fallback `480p`)
/// satu kali lewat Dio dan menyimpannya di cache lokal selama 10 menit (segmen
/// `.ts` mengarah langsung ke Cloudflare R2 presigned URL berdurasi 15 menit),
/// sehingga refresh berulang tidak memicu 429 pada gateway API.
Future<VideoPlayerController> createHlsController(
  String rawUrl, {
  String? accessToken,
}) async {
  final authHeaders = <String, String>{
    if (accessToken != null && accessToken.isNotEmpty)
      'Authorization': 'Bearer $accessToken',
  };
  final uri = Uri.parse(rawUrl);
  final base = Uri.parse(AppConfig.fromEnvironment().apiBaseUrl);
  final fixed = uri.host == base.host
      ? uri
      : uri.replace(scheme: base.scheme, host: base.host);

  if (kIsWeb || !Platform.isAndroid) {
    return VideoPlayerController.networkUrl(
      fixed,
      formatHint: VideoFormat.hls,
      httpHeaders: {...kStandardHttpHeaders, ...authHeaders},
    );
  }

  final videoId = _extractVideoId(fixed);
  final cached = _playlistCache[videoId];
  if (cached != null && cached.isFresh && await cached.file.exists()) {
    return VideoPlayerController.file(cached.file);
  }

  final inflight = _inFlightPlaylists[videoId];
  final fileFuture = inflight ?? _fetchAndCacheVariantPlaylist(fixed, videoId, authHeaders);
  if (inflight == null) {
    _inFlightPlaylists[videoId] = fileFuture;
  }

  try {
    final file = await fileFuture;
    return VideoPlayerController.file(file);
  } finally {
    if (identical(_inFlightPlaylists[videoId], fileFuture)) {
      _inFlightPlaylists.remove(videoId);
    }
  }
}

/// Menghapus cache playlist untuk 1 video (mis. saat segmen kedaluwarsa).
void invalidateHlsCache(String rawUrl) {
  final id = _extractVideoId(Uri.parse(rawUrl));
  _playlistCache.remove(id);
}

String _extractVideoId(Uri uri) {
  final segs = uri.pathSegments;
  final videosIdx = segs.indexOf('videos');
  if (videosIdx != -1 && videosIdx + 1 < segs.length) {
    return segs[videosIdx + 1];
  }
  return uri.path.hashCode.abs().toString();
}

Future<File> _fetchAndCacheVariantPlaylist(
  Uri masterUri,
  String videoId,
  Map<String, String> headers,
) async {
  final apiPrefix = Uri(
    scheme: masterUri.scheme,
    host: masterUri.host,
    port: masterUri.hasPort ? masterUri.port : null,
  ).toString();

  // Ambil langsung varian 720p (hanya 1 request ke API, bukan master + varian).
  // Jika video hanya punya 480p, fallback ke 480p lalu master.
  String? body = await _tryFetchM3u8(
    masterUri.replace(
      queryParameters: {...masterUri.queryParameters, 'variant': '720p'},
    ),
    headers,
  );
  body ??= await _tryFetchM3u8(
    masterUri.replace(
      queryParameters: {...masterUri.queryParameters, 'variant': '480p'},
    ),
    headers,
  );
  body ??= await _fetchM3u8WithRetry(masterUri, headers);

  final rewritten = body.replaceAll(
    RegExp(r'https?://[^/\s"]+/api/videos/'),
    '$apiPrefix/api/videos/',
  );

  final file = File('${Directory.systemTemp.path}/moki_hls_$videoId.m3u8');
  await file.writeAsString(rewritten, flush: true);
  _playlistCache[videoId] = _CachedPlaylist(
    file: file,
    cachedAt: DateTime.now(),
  );
  return file;
}

Future<String?> _tryFetchM3u8(Uri uri, Map<String, String> headers) async {
  try {
    return await _fetchM3u8WithRetry(uri, headers);
  } on DioException catch (e) {
    final code = e.response?.statusCode;
    if (code == 400 || code == 404) return null;
    rethrow;
  }
}

Future<String> _fetchM3u8WithRetry(Uri uri, Map<String, String> headers) async {
  for (var attempt = 0; attempt < 2; attempt++) {
    try {
      final response = await _playlistDio.get<String>(
        uri.toString(),
        options: Options(headers: headers),
      );
      final body = response.data ?? '';
      if (!body.trimLeft().startsWith('#EXTM3U')) {
        throw StateError('Respons playlist bukan HLS: ${uri.host}');
      }
      return body;
    } on DioException catch (e) {
      if (e.response?.statusCode == 429) {
        final retryAfterRaw = e.response?.headers.value('retry-after');
        final retrySeconds = int.tryParse(retryAfterRaw ?? '');
        if (attempt == 0) {
          final waitSec = (retrySeconds != null && retrySeconds > 0 && retrySeconds <= 5)
              ? retrySeconds
              : 2;
          await Future<void>.delayed(Duration(seconds: waitSec));
          continue;
        }
        final retryMsg = retrySeconds != null && retrySeconds > 0
            ? 'Terlalu banyak refresh dalam waktu singkat (429). Tunggu $retrySeconds detik lalu coba lagi.'
            : 'Terlalu banyak refresh dalam waktu singkat (Rate Limit 429). Tunggu beberapa detik lalu tekan Coba Lagi.';
        throw ApiError(
          statusCode: 429,
          code: 'RATE_LIMITED',
          message: retryMsg,
          retryAfter: retrySeconds,
        );
      }
      rethrow;
    }
  }
  throw StateError('Gagal mengambil playlist HLS.');
}
