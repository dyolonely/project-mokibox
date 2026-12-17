import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../../feed/data/feed_repository.dart';
import '../../feed/models/hashtag.dart';
import '../data/upload_service.dart';

class UploadPage extends StatefulWidget {
  const UploadPage({
    required this.service,
    required this.accessToken,
    this.feedRepository,
    this.onUploadSuccess,
    super.key,
  });

  final UploadService service;
  final String? accessToken;
  final FeedRepository? feedRepository;
  final VoidCallback? onUploadSuccess;

  @override
  State<UploadPage> createState() => _UploadPageState();
}

class _UploadPageState extends State<UploadPage> {
  final _titleController = TextEditingController();
  final _descriptionController = TextEditingController();
  final _picker = ImagePicker();
  XFile? _file;
  CancelToken? _cancelToken;
  String _stage = 'Rekam atau pilih video untuk mulai';
  String? _videoStatus;
  String? _error;
  double? _progress;
  bool _uploading = false;
  Timer? _hashtagDebounce;
  List<HashtagSummary> _hashtagSuggestions = const [];
  String _activeHashtagPrefix = '';

  // Backend menolak (FAILED saat transcode) video > 180 detik, tapi tidak
  // mengecek di depan. Batasi di sisi klien.
  static const _maxDuration = Duration(seconds: 180);

  @override
  void initState() {
    super.initState();
    _descriptionController.addListener(_onDescriptionChanged);
  }

  void _onDescriptionChanged() {
    final repo = widget.feedRepository;
    if (repo == null) return;
    final token = widget.accessToken;
    final value = _descriptionController.value;
    final cursor = value.selection.baseOffset;
    if (cursor < 0 || cursor > value.text.length) {
      _clearHashtagSuggestions();
      return;
    }
    final beforeCursor = value.text.substring(0, cursor);
    final match = RegExp(r'(?:^|\s)#([a-zA-Z0-9_]*)$').firstMatch(beforeCursor);
    if (match == null) {
      _clearHashtagSuggestions();
      return;
    }
    final prefix = match.group(1) ?? '';
    if (prefix.isEmpty) {
      _hashtagDebounce?.cancel();
      _activeHashtagPrefix = '';
      _hashtagDebounce = Timer(const Duration(milliseconds: 250), () async {
        try {
          final trending = await repo.getTrendingHashtags(
            accessToken: token,
            limit: 8,
          );
          if (!mounted) return;
          setState(() => _hashtagSuggestions = trending);
        } catch (_) {}
      });
      return;
    }
    if (prefix == _activeHashtagPrefix) return;
    _activeHashtagPrefix = prefix;
    _hashtagDebounce?.cancel();
    _hashtagDebounce = Timer(const Duration(milliseconds: 300), () async {
      try {
        final results = await repo.searchHashtags(
          query: prefix,
          accessToken: token,
          limit: 8,
        );
        if (!mounted || _activeHashtagPrefix != prefix) return;
        setState(() => _hashtagSuggestions = results);
      } catch (_) {
        if (mounted) setState(() => _hashtagSuggestions = const []);
      }
    });
  }

  void _clearHashtagSuggestions() {
    _hashtagDebounce?.cancel();
    if (_hashtagSuggestions.isNotEmpty || _activeHashtagPrefix.isNotEmpty) {
      setState(() {
        _hashtagSuggestions = const [];
        _activeHashtagPrefix = '';
      });
    }
  }

  void _applyHashtagSuggestion(HashtagSummary tag) {
    final value = _descriptionController.value;
    final cursor = value.selection.baseOffset;
    if (cursor < 0 || cursor > value.text.length) return;
    final beforeCursor = value.text.substring(0, cursor);
    final match = RegExp(r'(?:^|\s)#([a-zA-Z0-9_]*)$').firstMatch(beforeCursor);
    if (match == null) return;
    final hashIndex = beforeCursor.lastIndexOf('#');
    if (hashIndex < 0) return;
    final replacement = '#${tag.name} ';
    final updatedText =
        value.text.substring(0, hashIndex) +
        replacement +
        value.text.substring(cursor);
    final nextOffset = hashIndex + replacement.length;
    _descriptionController.value = TextEditingValue(
      text: updatedText,
      selection: TextSelection.collapsed(offset: nextOffset),
    );
    _clearHashtagSuggestions();
  }

  Future<void> _pickVideo(ImageSource source) async {
    try {
      final file = await _picker.pickVideo(
        source: source,
        maxDuration: _maxDuration,
      );
      if (file == null || !mounted) return;
      setState(() {
        _file = file;
        _error = null;
        _stage = 'Video siap diunggah';
      });
    } catch (_) {
      if (mounted) {
        setState(() => _error = source == ImageSource.camera
            ? 'Kamera tidak dapat dibuka. Pastikan izin kamera diberikan.'
            : 'Video tidak dapat dipilih.');
      }
    }
  }

  Future<void> _chooseSource() async {
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.videocam),
              title: const Text('Rekam video'),
              subtitle: const Text('Maksimal 3 menit'),
              onTap: () => Navigator.pop(context, ImageSource.camera),
            ),
            ListTile(
              leading: const Icon(Icons.video_library),
              title: const Text('Pilih dari galeri'),
              onTap: () => Navigator.pop(context, ImageSource.gallery),
            ),
          ],
        ),
      ),
    );
    if (source != null) await _pickVideo(source);
  }

  Future<void> _startUpload() async {
    final token = widget.accessToken;
    final file = _file;
    final title = _titleController.text.trim();
    if (token == null || token.isEmpty) {
      setState(() => _error = 'Login diperlukan untuk upload.');
      return;
    }
    if (file == null) {
      setState(() => _error = 'Pilih video terlebih dahulu.');
      return;
    }
    if (title.isEmpty) {
      setState(() => _error = 'Judul video wajib diisi.');
      return;
    }

    final cancelToken = CancelToken();
    setState(() {
      _uploading = true;
      _cancelToken = cancelToken;
      _progress = null;
      _videoStatus = null;
      _error = null;
      _stage = 'Meminta upload URL...';
    });
    try {
      final intent = await widget.service.createIntent(
        title: title,
        description: _descriptionController.text.trim(),
        accessToken: token,
      );
      final size = await file.length();
      if (size < intent.minSizeBytes || size > intent.maxSizeBytes) {
        throw UploadException(
          'Ukuran video harus antara ${_formatBytes(intent.minSizeBytes)} dan ${_formatBytes(intent.maxSizeBytes)}.',
        );
      }
      if (!mounted || cancelToken.isCancelled) return;
      setState(() {
        _stage = 'Mengunggah ke storage...';
        _progress = 0;
      });
      await widget.service.uploadToStorage(
        intent: intent,
        file: file,
        cancelToken: cancelToken,
        onProgress: (sent, total) {
          if (mounted && total > 0) setState(() => _progress = sent / total);
        },
      );
      if (!mounted || cancelToken.isCancelled) return;
      setState(() {
        _stage = 'Mengonfirmasi upload...';
        _progress = 1;
      });
      await widget.service.confirm(
        videoId: intent.videoId,
        r2Key: intent.r2Key,
        accessToken: token,
      );
      if (!mounted || cancelToken.isCancelled) return;
      _onUploadSuccess();
    } on DioException catch (error) {
      if (mounted && !CancelToken.isCancel(error)) {
        _fail('Upload gagal pada koneksi storage.');
      }
    } on UploadException catch (error) {
      if (mounted) _fail(error.message);
    } catch (_) {
      if (mounted) _fail('Upload gagal. Periksa koneksi dan coba lagi.');
    } finally {
      if (mounted && !cancelToken.isCancelled) {
        setState(() {
          _uploading = false;
          _cancelToken = null;
        });
      }
    }
  }

  void _onUploadSuccess() {
    if (!mounted) return;

    // Tampilkan notifikasi "vidio telah diposting"
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Row(
          children: [
            Text('🎬', style: TextStyle(fontSize: 18)),
            SizedBox(width: 8),
            Text(
              'vidio telah diposting',
              style: TextStyle(
                fontWeight: FontWeight.bold,
                color: Colors.white,
              ),
            ),
          ],
        ),
        backgroundColor: Color(0xFF10B981),
        behavior: SnackBarBehavior.floating,
        duration: Duration(seconds: 3),
      ),
    );

    // Reset input dan state upload
    setState(() {
      _file = null;
      _titleController.clear();
      _descriptionController.clear();
      _progress = null;
      _stage = 'Rekam atau pilih video untuk mulai';
      _videoStatus = null;
      _uploading = false;
      _cancelToken = null;
    });

    // Langsung kembali ke beranda buat nonton video
    if (widget.onUploadSuccess != null) {
      widget.onUploadSuccess!();
    } else if (Navigator.canPop(context)) {
      Navigator.pop(context);
    }
  }

  void _cancelUpload() {
    _cancelToken?.cancel('Upload dibatalkan oleh pengguna.');
    if (mounted) {
      setState(() {
        _uploading = false;
        _cancelToken = null;
        _stage = 'Upload dibatalkan';
      });
    }
  }

  void _fail(String message) {
    setState(() {
      _uploading = false;
      _cancelToken = null;
      _error = message;
      _stage = 'Upload gagal';
    });
  }

  String _formatBytes(int bytes) {
    if (bytes >= 1024 * 1024) {
      return '${(bytes / (1024 * 1024)).toStringAsFixed(0)} MB';
    }
    return '${(bytes / 1024).toStringAsFixed(0)} KB';
  }

  @override
  void dispose() {
    _hashtagDebounce?.cancel();
    _cancelToken?.cancel('Halaman ditutup.');
    _titleController.dispose();
    _descriptionController.removeListener(_onDescriptionChanged);
    _descriptionController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.accessToken == null || widget.accessToken!.isEmpty) {
      return const Center(child: Text('Masuk ke Sarang Moki 🍌 untuk mengunggah video.'));
    }
    return SafeArea(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 28, 20, 32),
        children: [
          Row(
            children: [
              const Text('🍌', style: TextStyle(fontSize: 18)),
              const SizedBox(width: 8),
              Text('KOTAK MOKI', style: Theme.of(context).textTheme.labelLarge),
            ],
          ),
          const SizedBox(height: 14),
          Text(
            'Unggah Video Rimba 🐒📹',
            style: Theme.of(context).textTheme.headlineMedium,
          ),
          const SizedBox(height: 8),
          const Text(
            'Bagikan keseruan videomu ke seluruh penjelajah MokiBox!',
          ),
          const SizedBox(height: 24),
          OutlinedButton.icon(
            onPressed: _uploading ? null : _chooseSource,
            icon: const Text('🎬', style: TextStyle(fontSize: 18)),
            label: Text(_file == null ? 'Rekam / Pilih Video 🌴' : _file!.name),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _titleController,
            maxLength: 200,
            decoration: const InputDecoration(
              labelText: 'Judul Video Moki',
              hintText: 'Tulis judul yang seru... 🍌',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _descriptionController,
            maxLength: 5000,
            maxLines: 3,
            decoration: const InputDecoration(
              labelText: 'Deskripsi Video (opsional)',
              hintText: 'Ceritakan kisah unik videomu di sini... #mokibox 🐒',
              border: OutlineInputBorder(),
            ),
          ),
          if (_hashtagSuggestions.isNotEmpty) ...[
            const SizedBox(height: 6),
            SizedBox(
              height: 40,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: _hashtagSuggestions.length,
                separatorBuilder: (_, _) => const SizedBox(width: 8),
                itemBuilder: (context, index) {
                  final tag = _hashtagSuggestions[index];
                  return ActionChip(
                    label: Text('#${tag.name} (${tag.videosCount})'),
                    onPressed: () => _applyHashtagSuggestion(tag),
                  );
                },
              ),
            ),
          ],
          const SizedBox(height: 8),
          if (_progress != null) ...[
            LinearProgressIndicator(value: _progress),
            const SizedBox(height: 8),
            Text('${(_progress! * 100).toStringAsFixed(0)}% terkirim 🍌'),
          ],
          const SizedBox(height: 8),
          Text(
            _videoStatus == null ? _stage : 'Status: $_videoStatus 🐒',
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
          if (_error != null) ...[
            const SizedBox(height: 8),
            Text(
              _error!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ],
          const SizedBox(height: 20),
          if (_uploading)
            OutlinedButton.icon(
              onPressed: _cancelUpload,
              icon: const Icon(Icons.stop_circle_outlined),
              label: const Text('Batalkan Upload ✋'),
            )
          else
            FilledButton.icon(
              onPressed: _startUpload,
              icon: const Text('🍌', style: TextStyle(fontSize: 18)),
              label: const Text('Sebarkan ke Sarang Moki 📦'),
            ),
        ],
      ),
    );
  }
}
