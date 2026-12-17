import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

import '../../../core/config/app_config.dart';
import '../../../core/network/api_error.dart';
import '../data/feed_repository.dart';
import '../models/video.dart';

Future<void> showVideoShareSheet(
  BuildContext context, {
  required Video video,
  required FeedRepository repository,
  required String? accessToken,
  ValueChanged<Video>? onVideoUpdated,
}) {
  return showModalBottomSheet<void>(
    context: context,
    backgroundColor: const Color(0xFF121212),
    isScrollControlled: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (context) => VideoShareSheet(
      video: video,
      repository: repository,
      accessToken: accessToken,
      onVideoUpdated: onVideoUpdated,
    ),
  );
}

class VideoShareSheet extends StatefulWidget {
  const VideoShareSheet({
    required this.video,
    required this.repository,
    required this.accessToken,
    this.onVideoUpdated,
    super.key,
  });

  final Video video;
  final FeedRepository repository;
  final String? accessToken;
  final ValueChanged<Video>? onVideoUpdated;

  @override
  State<VideoShareSheet> createState() => _VideoShareSheetState();
}

class _VideoShareSheetState extends State<VideoShareSheet> {
  late Video _video = widget.video;
  bool _updatingPermission = false;
  bool _downloading = false;
  double? _downloadProgress;
  String? _statusMessage;
  String? _errorMessage;
  CancelToken? _downloadCancelToken;

  String? get _effectiveShareUrl {
    final explicit = _video.shareUrl;
    if (explicit != null && explicit.isNotEmpty) return explicit;
    final isReady = _video.status.toUpperCase() == 'READY';
    final isPrivateOwner = _video.user?.isPrivate ?? false;
    if (_video.id.isNotEmpty && isReady && !isPrivateOwner) {
      final base = AppConfig.fromEnvironment().apiBaseUrl.replaceFirst(
        RegExp(r'/+$'),
        '',
      );
      return '$base/v/${_video.id}';
    }
    return null;
  }

  @override
  void dispose() {
    _downloadCancelToken?.cancel('Sheet closed');
    super.dispose();
  }

  Future<void> _copyShareLink(String url) async {
    await Clipboard.setData(ClipboardData(text: url));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Tautan video disalin ke clipboard')),
    );
  }

  Future<Directory> _resolveDownloadDirectory() async {
    if (Platform.isAndroid) {
      final publicDownloads = Directory('/storage/emulated/0/Download');
      try {
        if (await publicDownloads.exists()) {
          final probe = File(
            '${publicDownloads.path}/.mokibox_write_probe_${DateTime.now().millisecondsSinceEpoch}',
          );
          await probe.writeAsString('ok');
          await probe.delete();
          return publicDownloads;
        }
      } catch (_) {
        // Fallback to app-specific directory when scoped storage restricts /Download.
      }
    }
    final downloads = await getDownloadsDirectory();
    if (downloads != null) return downloads;
    return getApplicationDocumentsDirectory();
  }

  String _sanitizeFilename(String raw) {
    final cleaned = raw.replaceAll(RegExp(r'[\\/:*?"<>|]+'), '_').trim();
    if (cleaned.isEmpty) return 'mokibox-${_video.id}.mp4';
    return cleaned.toLowerCase().endsWith('.mp4') ? cleaned : '$cleaned.mp4';
  }

  Future<void> _startDownload() async {
    final token = widget.accessToken;
    if (token == null || token.isEmpty) {
      setState(() => _errorMessage = 'Login diperlukan untuk mengunduh video.');
      return;
    }
    if (_downloading) return;

    final cancelToken = CancelToken();
    setState(() {
      _downloading = true;
      _downloadProgress = null;
      _statusMessage = 'Meminta tautan unduhan...';
      _errorMessage = null;
      _downloadCancelToken = cancelToken;
    });

    try {
      final info = await widget.repository.getDownloadInfo(
        videoId: _video.id,
        accessToken: token,
      );
      if (!mounted || cancelToken.isCancelled) return;

      final dir = await _resolveDownloadDirectory();
      final filename = _sanitizeFilename(info.filename);
      final savePath = '${dir.path}${Platform.pathSeparator}$filename';

      setState(() {
        _statusMessage = 'Mengunduh $filename...';
        _downloadProgress = 0;
      });

      await widget.repository.downloadVideoFile(
        downloadUrl: info.downloadUrl,
        savePath: savePath,
        cancelToken: cancelToken,
        onProgress: (received, total) {
          if (!mounted) return;
          final effectiveTotal = total > 0 ? total : info.sizeBytes;
          if (effectiveTotal > 0) {
            setState(() => _downloadProgress = received / effectiveTotal);
          }
        },
      );

      if (!mounted || cancelToken.isCancelled) return;
      setState(() {
        _downloading = false;
        _downloadCancelToken = null;
        _downloadProgress = 1;
        _statusMessage = 'Tersimpan di: $savePath';
      });
    } on DioException catch (e) {
      if (!mounted || CancelToken.isCancel(e)) return;
      setState(() {
        _downloading = false;
        _downloadCancelToken = null;
        _errorMessage = 'Gagal mengunduh file MP4: ${e.message ?? e.type}';
      });
    } on ApiError catch (e) {
      if (!mounted) return;
      final friendly = switch (e.code) {
        'DOWNLOAD_DISABLED' => 'Pemilik video menonaktifkan fitur unduhan.',
        'DOWNLOAD_NOT_READY' =>
          'File MP4 untuk video ini belum selesai diproses server.',
        _ => e.message,
      };
      setState(() {
        _downloading = false;
        _downloadCancelToken = null;
        _errorMessage = friendly;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _downloading = false;
        _downloadCancelToken = null;
        _errorMessage = 'Gagal mengunduh video: $e';
      });
    }
  }

  Future<void> _toggleDownloadPermission(bool allow) async {
    final token = widget.accessToken;
    if (token == null || token.isEmpty || _updatingPermission) return;

    final previous = _video;
    setState(() {
      _updatingPermission = true;
      _errorMessage = null;
      _video = _video.copyWith(
        allowDownload: allow,
        canDownload: _video.isOwner
            ? _video.status.toUpperCase() == 'READY'
            : allow,
      );
    });

    try {
      final result = await widget.repository.updateDownloadPermission(
        videoId: _video.id,
        accessToken: token,
        allowDownload: allow,
      );
      if (!mounted) return;
      final updated = _video.copyWith(allowDownload: result.allowDownload);
      setState(() {
        _video = updated;
        _updatingPermission = false;
      });
      widget.onVideoUpdated?.call(updated);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            result.allowDownload
                ? 'Unduhan diizinkan untuk video ini'
                : 'Unduhan dinonaktifkan untuk video ini',
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _video = previous;
        _updatingPermission = false;
        _errorMessage = 'Gagal mengubah izin unduh: $e';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final shareUrl = _effectiveShareUrl;
    final canRequestDownload =
        widget.accessToken != null &&
        widget.accessToken!.isNotEmpty &&
        (_video.canDownload || _video.isOwner);
    final allowDownloadValue = _video.allowDownload ?? _video.canDownload;

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: Colors.white24,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 16),
            const Text(
              'Bagikan & Unduh Video',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 12),
            if (shareUrl != null) ...[
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFF1D1D1D),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: Colors.white12),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        if (_video.thumbnailUrl != null &&
                            _video.thumbnailUrl!.isNotEmpty)
                          ClipRRect(
                            borderRadius: BorderRadius.circular(8),
                            child: Image.network(
                              _video.thumbnailUrl!,
                              width: 48,
                              height: 64,
                              fit: BoxFit.cover,
                              errorBuilder: (_, _, _) => const SizedBox(
                                width: 48,
                                height: 64,
                                child: Icon(Icons.movie_outlined),
                              ),
                            ),
                          )
                        else
                          Container(
                            width: 48,
                            height: 64,
                            decoration: BoxDecoration(
                              color: Colors.white10,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: const Icon(Icons.movie_outlined),
                          ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                (_video.title?.trim().isNotEmpty ?? false)
                                    ? _video.title!.trim()
                                    : 'Video MokiBox',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              if (_video.user != null)
                                Text(
                                  '@${_video.user!.username}',
                                  style: const TextStyle(
                                    color: Colors.white60,
                                    fontSize: 12,
                                  ),
                                ),
                              const SizedBox(height: 4),
                              Text(
                                shareUrl,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: Color(0xFFC6F432),
                                  fontSize: 12,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    FilledButton.icon(
                      onPressed: () => _copyShareLink(shareUrl),
                      icon: const Icon(Icons.link_rounded),
                      label: const Text('Salin tautan video'),
                    ),
                  ],
                ),
              ),
            ] else
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFF1A1A1A),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Text(
                  'Tautan bagikan publik hanya tersedia untuk video READY milik akun publik.',
                  style: TextStyle(color: Colors.white70, fontSize: 13),
                ),
              ),
            const SizedBox(height: 12),
            if (_downloading) ...[
              LinearProgressIndicator(value: _downloadProgress),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      _statusMessage ?? 'Mengunduh...',
                      style: const TextStyle(fontSize: 12),
                    ),
                  ),
                  TextButton(
                    onPressed: () {
                      _downloadCancelToken?.cancel('Cancelled by user');
                      setState(() {
                        _downloading = false;
                        _downloadCancelToken = null;
                        _statusMessage = 'Unduhan dibatalkan';
                      });
                    },
                    child: const Text('Batal'),
                  ),
                ],
              ),
            ] else
              OutlinedButton.icon(
                onPressed: canRequestDownload ? _startDownload : null,
                icon: const Icon(Icons.download_rounded),
                label: Text(
                  canRequestDownload
                      ? 'Unduh Video (MP4)'
                      : (_video.canDownload
                          ? 'Login untuk mengunduh'
                          : 'Unduhan dinonaktifkan oleh kreator'),
                ),
              ),
            if (_statusMessage != null && !_downloading) ...[
              const SizedBox(height: 8),
              Text(
                _statusMessage!,
                style: const TextStyle(color: Color(0xFF10B981), fontSize: 12),
              ),
            ],
            if (_errorMessage != null) ...[
              const SizedBox(height: 8),
              Text(
                _errorMessage!,
                style: TextStyle(
                  color: Theme.of(context).colorScheme.error,
                  fontSize: 12,
                ),
              ),
            ],
            if (_video.isOwner &&
                widget.accessToken != null &&
                widget.accessToken!.isNotEmpty) ...[
              const Divider(height: 24, color: Colors.white12),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Izinkan video diunduh'),
                subtitle: const Text(
                  'Atur apakah penonton lain boleh mengunduh MP4 video ini',
                ),
                value: allowDownloadValue,
                onChanged: _updatingPermission
                    ? null
                    : _toggleDownloadPermission,
              ),
            ],
          ],
        ),
      ),
    );
  }
}
