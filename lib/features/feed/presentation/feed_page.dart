import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

import '../../../core/media/avatar_helper.dart';
import '../../../core/media/hls_controller.dart';
import '../../../core/network/api_error.dart';
import '../data/feed_repository.dart';
import '../models/video.dart';
import 'hashtag_page.dart';
import 'video_search_delegate.dart';
import 'video_share_sheet.dart';
import '../../dm/presentation/dm_badge_button.dart';
import '../../profile/data/user_repository.dart';
import '../../profile/presentation/profile_page.dart';
import '../../social/data/social_repository.dart';
import '../../social/presentation/comments_sheet.dart';

class FeedPage extends StatefulWidget {
  const FeedPage({
    required this.repository,
    required this.socialRepository,
    this.userRepository,
    this.accessToken,
    super.key,
  });

  final FeedRepository repository;
  final SocialRepository socialRepository;
  final UserRepository? userRepository;
  final String? accessToken;

  @override
  State<FeedPage> createState() => _FeedPageState();
}

class _FeedPageState extends State<FeedPage> with WidgetsBindingObserver {
  final _pageController = PageController();
  final _videos = <Video>[];
  final _players = <int, VideoPlayerController>{};
  int _feedGeneration = 0;
  final _autoRetries = <int, int>{};
  final _playerListeners = <int, VoidCallback>{};
  final _playerErrors = <int, String>{};
  final _initializing = <int>{};
  final _viewedVideoIds = <String>{};
  String? _nextCursor;
  Object? _error;
  int _activeIndex = 0;
  bool _isLoading = false;
  bool _hasMore = true;
  bool _isMuted = true;
  final _likeBusy = <String>{};
  final _followStates = <String, bool>{};

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (widget.accessToken != null && widget.accessToken!.isNotEmpty) {
      _loadNextPage();
    }
  }

  @override
  void didUpdateWidget(covariant FeedPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    final oldToken = oldWidget.accessToken;
    final newToken = widget.accessToken;
    if (oldToken != newToken) {
      _resetFeed().then((_) {
        if (mounted && newToken != null && newToken.isNotEmpty) {
          _loadNextPage();
        }
      });
    }
  }

  Future<void> _disposePlayer(int index) async {
    final listener = _playerListeners.remove(index);
    final player = _players.remove(index);
    if (player != null) {
      if (listener != null) {
        player.removeListener(listener);
      }
      await player.dispose();
    }
  }

  Future<void> _resetFeed() async {
    _feedGeneration++;
    _autoRetries.clear();
    _pauseAll();
    final oldMap = Map<int, VideoPlayerController>.from(_players);
    final oldListeners = Map<int, VoidCallback>.from(_playerListeners);
    _playerListeners.clear();
    _players.clear();
    _playerErrors.clear();
    _initializing.clear();
    _videos.clear();
    _viewedVideoIds.clear();
    _nextCursor = null;
    _activeIndex = 0;
    _error = null;
    _isLoading = false;
    _hasMore = true;
    if (mounted) setState(() {});
    for (final entry in oldMap.entries) {
      final l = oldListeners[entry.key];
      if (l != null) entry.value.removeListener(l);
    }
    if (oldMap.isNotEmpty) {
      await Future.wait(oldMap.values.map((p) => p.dispose()));
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _playActive();
    } else {
      _pauseAll();
    }
  }

  Future<void> _loadNextPage() async {
    final token = widget.accessToken;
    if (token == null || token.isEmpty || _isLoading || !_hasMore) return;
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final page = await widget.repository.getHome(
        accessToken: token,
        cursor: _nextCursor,
      );
      if (!mounted) return;
      setState(() {
        _videos.addAll(page.data);
        _nextCursor = page.nextCursor;
        _hasMore = page.nextCursor != null;
        _isLoading = false;
      });
      await _prepareAround(_activeIndex);
      if (_videos.isNotEmpty) _trackView(_videos[_activeIndex]);
    } catch (error) {
      if (!mounted) return;
      final resolvedError = await _resolveNetworkError(error);
      setState(() {
        _error = resolvedError;
        _isLoading = false;
      });
    }
  }

  Future<Object> _resolveNetworkError(Object error) async {
    if (error is ApiError) {
      if (error.statusCode == 429) {
        final seconds = error.retryAfter;
        final waitMsg = seconds != null && seconds > 0
            ? ' Tunggu $seconds detik sebelum mencoba lagi.'
            : ' Silakan tunggu beberapa saat lalu coba lagi.';
        return ApiError(
          statusCode: 429,
          code: 'TOO_MANY_REQUESTS',
          message:
              'Terlalu banyak permintaan (Rate Limit 429).$waitMsg 🍌',
          retryAfter: error.retryAfter,
        );
      }
      if (error.statusCode == 401) {
        return const ApiError(
          statusCode: 401,
          code: 'AUTH_REJECTED',
          message: 'Token login ditolak server. Logout, hapus sesi lama, lalu login ulang.',
        );
      }
      if (error.statusCode != null && error.statusCode! >= 500) {
        return ApiError(
          statusCode: error.statusCode,
          code: 'SERVER_5XX_ERROR',
          message:
              'Server backend MokiBox (${error.statusCode} Bad Gateway) sedang mengalami gangguan. Silakan tekan Coba Lagi beberapa saat lagi. 🐒',
        );
      }
    }
    if (error is! ApiError || error.statusCode != null) return error;
    final reachable = await widget.repository.isServerReachable();
    if (reachable) {
      return const ApiError(
        statusCode: null,
        code: 'AUTH_OR_SERVER_ERROR',
        message:
            'Server bisa dijangkau, tetapi sesi login ditolak. Login ulang.',
      );
    }
    return const ApiError(
      statusCode: null,
      code: 'DEVICE_NETWORK_ERROR',
      message: 'HP tidak bisa menjangkau server. Periksa data seluler, Wi-Fi, atau DNS.',
    );
  }

  Future<void> _prepareAround(int index) async {
    final generation = _feedGeneration;
    if (index >= 0 && index < _videos.length) {
      await _initializePlayer(index);
    }
    if (!mounted || generation != _feedGeneration) return;
    // Hanya preload video berikutnya jika video aktif berhasil siap,
    // supaya tidak membanjiri server saat sedang terkena rate limit.
    if (_players.containsKey(index)) {
      final next = index + 1;
      if (next >= 0 && next < _videos.length) {
        _initializePlayer(next);
      }
    }
    _disposeOutsideWindow(index);
    _playActive();
  }

  Future<void> _initializePlayer(int index, {bool isRetry = false}) async {
    if (_initializing.contains(index)) return;
    if (!isRetry &&
        (_players.containsKey(index) || _playerErrors.containsKey(index))) {
      return;
    }
    if (index < 0 || index >= _videos.length) return;
    final url = _videos[index].hlsPlaylistUrl;
    if (url == null || url.isEmpty) return;

    if (isRetry) {
      invalidateHlsCache(url);
      await _disposePlayer(index);
      _playerErrors.remove(index);
    }

    final generation = _feedGeneration;
    _initializing.add(index);
    VideoPlayerController? controller;
    var scheduleAutoRetry = false;
    try {
      controller = await createHlsController(url);

      void listener() {
        if (!mounted || generation != _feedGeneration) return;
        final ctrl = _players[index];
        if (ctrl != null && ctrl.value.hasError) {
          ctrl.pause();
          invalidateHlsCache(url);
          final errorDesc =
              ctrl.value.errorDescription ?? 'ExoPlaybackException: Source error';
          debugPrint('[MokiBox] Video $index ExoPlayer error: $errorDesc');
          if (_tryAutoRetry(index)) return;
          final formatted = _formatVideoError(errorDesc);
          if (_playerErrors[index] != formatted) {
            if (mounted) {
              setState(() {
                _playerErrors[index] = formatted;
              });
            }
          }
        }
      }

      controller.addListener(listener);
      _playerListeners[index] = listener;

      await controller.initialize();
      controller.setLooping(true);
      controller.setVolume(_isMuted ? 0 : 1);

      // Feed di-refresh / widget dibuang saat inisialisasi berjalan:
      // buang player lama agar tidak menimpa video baru di index yang sama.
      if (!mounted || generation != _feedGeneration) {
        controller.removeListener(listener);
        if (generation == _feedGeneration) _playerListeners.remove(index);
        await controller.dispose();
        return;
      }

      _players[index] = controller;
      if (index == _activeIndex) {
        controller.play();
      }
      setState(() {});
    } catch (error) {
      debugPrint('[MokiBox] gagal memutar video: $error');
      debugPrint('[MokiBox] URL playlist: $url');
      if (controller != null) {
        final stale = generation != _feedGeneration;
        final l = stale ? null : _playerListeners.remove(index);
        if (l != null) controller.removeListener(l);
        await controller.dispose();
      }
      if (mounted && generation == _feedGeneration) {
        if (_canAutoRetry(index)) {
          scheduleAutoRetry = true;
        } else if (index == _activeIndex) {
          final formattedError = _formatVideoError(error);
          setState(() {
            _playerErrors[index] = formattedError;
          });
        }
      }
    } finally {
      if (generation == _feedGeneration) _initializing.remove(index);
    }
    if (scheduleAutoRetry) _tryAutoRetry(index);
  }

  bool _canAutoRetry(int index) =>
      index == _activeIndex && (_autoRetries[index] ?? 0) < 2;

  /// Coba ulang otomatis (dengan jeda) karena server bisa sesaat menolak
  /// request (mis. rate limit) saat feed di-refresh berulang kali.
  bool _tryAutoRetry(int index) {
    if (!_canAutoRetry(index)) return false;
    final attempt = (_autoRetries[index] ?? 0) + 1;
    _autoRetries[index] = attempt;
    final generation = _feedGeneration;
    Future<void>.delayed(Duration(seconds: attempt * 2), () {
      if (!mounted || generation != _feedGeneration) return;
      if (index != _activeIndex) return;
      _initializePlayer(index, isRetry: true);
    });
    return true;
  }

  String _formatVideoError(Object error) {
    if (error is ApiError && error.statusCode == 429) {
      return error.message;
    }
    final str = error.toString();
    if (str.contains('429')) {
      return 'Terlalu banyak permintaan (429). Silakan tunggu sejenak lalu coba lagi.';
    }
    if (str.contains('ExoPlaybackException') || str.contains('Source error')) {
      return 'Gagal memutar video (Source error). Silakan coba lagi.';
    }
    return 'Gagal memuat video: $error';
  }

  void _disposeOutsideWindow(int index) {
    final stale = _players.keys
        .where((key) => (key - index).abs() > 1)
        .toList();
    for (final key in stale) {
      _disposePlayer(key);
    }
    final staleErrors = _playerErrors.keys
        .where((key) => (key - index).abs() > 2)
        .toList();
    for (final key in staleErrors) {
      _playerErrors.remove(key);
    }
  }

  void _onPageChanged(int index) {
    _pauseAll();
    setState(() => _activeIndex = index);
    if (_playerErrors.containsKey(index) && !_players.containsKey(index)) {
      _playerErrors.remove(index);
      _autoRetries.remove(index);
    }
    if (index >= _videos.length - 2) _loadNextPage();
    _prepareAround(index);
    _trackView(_videos[index]);
  }

  void _trackView(Video video) {
    final token = widget.accessToken;
    if (token != null && token.isNotEmpty && _viewedVideoIds.add(video.id)) {
      widget.repository.trackView(videoId: video.id, accessToken: token);
    }
  }

  Future<void> _toggleLike(int index) async {
    final token = widget.accessToken;
    if (token == null ||
        token.isEmpty ||
        _likeBusy.contains(_videos[index].id)) {
      return;
    }
    final current = _videos[index];
    final nextLiked = !current.likedByMe;
    _likeBusy.add(current.id);
    setState(
      () => _videos[index] = current.copyWith(
        likedByMe: nextLiked,
        likesCount: current.likesCount + (nextLiked ? 1 : -1),
      ),
    );
    try {
      final result = await widget.socialRepository.setLike(
        videoId: current.id,
        accessToken: token,
        liked: nextLiked,
      );
      if (!mounted) return;
      setState(
        () => _videos[index] = _videos[index].copyWith(
          likedByMe: result.liked,
          likesCount: result.likesCount,
        ),
      );
    } catch (_) {
      if (!mounted) return;
      setState(() => _videos[index] = current);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Like gagal diperbarui.')));
    } finally {
      _likeBusy.remove(current.id);
    }
  }

  Future<void> _toggleFollow(int index) async {
    final token = widget.accessToken;
    final user = _videos[index].user;
    if (token == null || token.isEmpty || user == null) return;
    final following = !(_followStates[user.id] ?? false);
    setState(() => _followStates[user.id] = following);
    try {
      final result = await widget.socialRepository.setFollow(
        userId: user.id,
        accessToken: token,
        following: following,
      );
      if (mounted) setState(() => _followStates[user.id] = result.isFollowing);
    } catch (_) {
      if (!mounted) return;
      setState(() => _followStates[user.id] = !following);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Status follow gagal diperbarui.')),
      );
    }
  }

  Future<void> _openComments(int index) async {
    final token = widget.accessToken;
    if (token == null || token.isEmpty) return;
    final result = await showModalBottomSheet<dynamic>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      builder: (context) => CommentsSheet(
        repository: widget.socialRepository,
        userRepository: widget.userRepository,
        videoId: _videos[index].id,
        accessToken: token,
      ),
    );
    if (!mounted) return;
    if (result is int && result > 0) {
      setState(
        () => _videos[index] = _videos[index].copyWith(
          commentsCount: _videos[index].commentsCount + result,
        ),
      );
    } else if (result == true) {
      setState(
        () => _videos[index] = _videos[index].copyWith(
          commentsCount: _videos[index].commentsCount + 1,
        ),
      );
    }
  }

  void _openProfile(String? userId) {
    if (userId == null || userId.isEmpty || widget.userRepository == null) {
      return;
    }
    Navigator.of(context, rootNavigator: true).push(
      MaterialPageRoute(
        builder: (context) => ProfilePage(
          repository: widget.userRepository!,
          socialRepository: widget.socialRepository,
          feedRepository: widget.repository,
          accessToken: widget.accessToken,
          userId: userId,
        ),
      ),
    );
  }

  void _openHashtag(String tag) {
    Navigator.of(context, rootNavigator: true).push(
      MaterialPageRoute(
        builder: (context) => HashtagPage(
          tagName: tag,
          repository: widget.repository,
          socialRepository: widget.socialRepository,
          userRepository: widget.userRepository,
          accessToken: widget.accessToken,
        ),
      ),
    );
  }

  void _openShare(int index) {
    showVideoShareSheet(
      context,
      video: _videos[index],
      repository: widget.repository,
      accessToken: widget.accessToken,
      onVideoUpdated: (updated) {
        if (mounted) {
          setState(() => _videos[index] = updated);
        }
      },
    );
  }

  void _pauseAll() {
    for (final player in _players.values) {
      player.pause();
    }
  }

  void _playActive() {
    _players[_activeIndex]?.play();
  }

  Future<void> _openSearch() async {
    final accessToken = widget.accessToken;
    if (accessToken == null || accessToken.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Silakan login untuk mencari video atau akun.'),
        ),
      );
      return;
    }

    final selection = await showSearch<SearchSelection?>(
      context: context,
      delegate: VideoSearchDelegate(
        repository: widget.repository,
        accessToken: accessToken,
      ),
    );
    if (!mounted || selection == null) return;

    switch (selection) {
      case VideoSearchSelection(:final video):
        var index = _videos.indexWhere((candidate) => candidate.id == video.id);
        if (index < 0) {
          setState(() {
            _videos.add(video);
            index = _videos.length - 1;
          });
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted && _pageController.hasClients) {
              _pageController.jumpToPage(index);
            }
          });
        } else {
          _pageController.jumpToPage(index);
        }
      case UserSearchSelection(:final user):
        _openProfile(user.id);
      case HashtagSearchSelection(:final hashtag):
        _openHashtag(hashtag.name);
    }
  }

  void _toggleMute() {
    setState(() => _isMuted = !_isMuted);
    for (final player in _players.values) {
      player.setVolume(_isMuted ? 0 : 1);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _pageController.dispose();
    for (final index in _players.keys.toList()) {
      _disposePlayer(index);
    }
    _playerListeners.clear();
    _players.clear();
    _playerErrors.clear();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.accessToken == null || widget.accessToken!.isEmpty) {
      return const _FeedMessage(
        icon: Icons.lock_outline,
        emoji: '',
        title: 'Masuk untuk menonton',
        message: 'Login dulu untuk melihat video.',
      );
    }
    if (_videos.isEmpty && _isLoading) {
      return const _FeedMessage(
        icon: Icons.hourglass_top,
        emoji: '🍌',
        title: 'Memuat video...',
        message: '',
      );
    }
    if (_videos.isEmpty && _error != null) {
      final errorMessage = _error is ApiError
          ? '${(_error as ApiError).code}: ${(_error as ApiError).message}'
          : 'Periksa koneksi lalu coba lagi.';
      return _FeedMessage(
        icon: Icons.cloud_off,
        emoji: '🐒',
        title: 'Koneksi terputus',
        message: errorMessage,
        action: FilledButton.icon(
          onPressed: _loadNextPage,
          icon: const Icon(Icons.refresh),
          label: const Text('Coba lagi'),
        ),
      );
    }
    if (_videos.isEmpty) {
      return const _FeedMessage(
        icon: Icons.video_library_outlined,
        emoji: '🐵',
        title: 'Belum ada video',
        message: 'Jadilah yang pertama mengunggah video.',
      );
    }
    return Stack(
      children: [
        RefreshIndicator(
          onRefresh: () async {
            if (_isLoading) return;
            await _resetFeed();
            await _loadNextPage();
          },
          child: PageView.builder(
            controller: _pageController,
            scrollDirection: Axis.vertical,
            physics: const AlwaysScrollableScrollPhysics(),
            itemCount: _videos.length,
            onPageChanged: _onPageChanged,
            itemBuilder: (context, index) => _VideoPage(
              video: _videos[index],
              controller: _players[index],
              error: _playerErrors[index],
              isActive: index == _activeIndex,
              isMuted: _isMuted,
              onToggleMute: _toggleMute,
              onRetry: () {
                _autoRetries.remove(index);
                _initializePlayer(index, isRetry: true);
              },
              onLike: () => _toggleLike(index),
              onComment: () => _openComments(index),
              onShare: () => _openShare(index),
              onFollow: () => _toggleFollow(index),
              onOpenProfile: () => _openProfile(
                _videos[index].user?.id ?? _videos[index].userId,
              ),
              onTapHashtag: _openHashtag,
              isLiked: _videos[index].likedByMe,
              isFollowing: _followStates[_videos[index].user?.id] ?? false,
            ),
          ),
        ),
        // Top Brand Header Badge
        Positioned(
          top: MediaQuery.of(context).padding.top + 14,
          left: 0,
          right: 0,
          child: const IgnorePointer(
            child: Center(
              child: Text(
                'Untuk Kamu',
                style: TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w700,
                  fontSize: 16,
                  shadows: [Shadow(blurRadius: 8, color: Colors.black87)],
                ),
              ),
            ),
          ),
        ),
        Positioned(
          top: MediaQuery.of(context).padding.top + 6,
          right: 12,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              DmBadgeButton(
                backgroundColor: Colors.black.withValues(alpha: 0.45),
              ),
              const SizedBox(width: 6),
              IconButton(
                tooltip: 'Cari video',
                onPressed: _openSearch,
                style: IconButton.styleFrom(
                  backgroundColor: Colors.black.withValues(alpha: 0.45),
                  foregroundColor: Colors.white,
                ),
                icon: const Icon(Icons.search_rounded),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _VideoPage extends StatelessWidget {
  const _VideoPage({
    required this.video,
    required this.controller,
    required this.isActive,
    required this.isMuted,
    required this.onToggleMute,
    required this.onRetry,
    required this.onLike,
    required this.onComment,
    required this.onShare,
    required this.onFollow,
    required this.onOpenProfile,
    required this.onTapHashtag,
    required this.isLiked,
    required this.isFollowing,
    this.error,
  });

  final Video video;
  final VideoPlayerController? controller;
  final String? error;
  final bool isActive;
  final bool isMuted;
  final VoidCallback onToggleMute;
  final VoidCallback onRetry;
  final VoidCallback onLike;
  final VoidCallback onComment;
  final VoidCallback onShare;
  final VoidCallback onFollow;
  final VoidCallback? onOpenProfile;
  final ValueChanged<String> onTapHashtag;
  final bool isLiked;
  final bool isFollowing;

  void _togglePlayPause() {
    if (controller == null || !controller!.value.isInitialized) return;
    if (controller!.value.isPlaying) {
      controller!.pause();
    } else {
      controller!.play();
    }
  }

  @override
  Widget build(BuildContext context) {
    final effectiveError = error ??
        (controller?.value.hasError == true
            ? (controller!.value.errorDescription ??
                'ExoPlaybackException: Source error')
            : null);
    return ColoredBox(
      color: Colors.black,
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (video.thumbnailUrl != null)
            Image.network(video.thumbnailUrl!, fit: BoxFit.cover),
          if (controller?.value.isInitialized == true && effectiveError == null)
            Center(
              child: AspectRatio(
                aspectRatio: controller!.value.aspectRatio,
                child: VideoPlayer(controller!),
              ),
            ),
          // Fullscreen tap target for play/pause toggle
          Positioned.fill(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: _togglePlayPause,
              child: const SizedBox.expand(),
            ),
          ),
          if (effectiveError != null)
            Center(
              child: Container(
                margin: const EdgeInsets.symmetric(horizontal: 28),
                padding:
                    const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
                decoration: BoxDecoration(
                  color: const Color(0xFF0F1513).withValues(alpha: 0.92),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: const Color(0xFFFFB800).withValues(alpha: 0.5),
                    width: 1.5,
                  ),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.warning_amber_rounded,
                      color: Color(0xFFFFB800),
                      size: 44,
                    ),
                    const SizedBox(height: 12),
                    Text(
                      effectiveError,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 14,
                        height: 1.4,
                      ),
                    ),
                    const SizedBox(height: 16),
                    FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: const Color(0xFFFFB800),
                        foregroundColor: Colors.black,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 20,
                          vertical: 12,
                        ),
                      ),
                      onPressed: onRetry,
                      icon: const Icon(Icons.refresh_rounded),
                      label: const Text(
                        'Coba lagi',
                        style: TextStyle(fontWeight: FontWeight.bold),
                      ),
                    ),
                  ],
                ),
              ),
            )
          else if (controller == null && video.hlsPlaylistUrl != null)
            const Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text('🐵', style: TextStyle(fontSize: 32)),
                  SizedBox(height: 8),
                  CircularProgressIndicator(color: Color(0xFFFFB800)),
                ],
              ),
            ),
          if (video.hlsPlaylistUrl == null)
            const Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text('🐒', style: TextStyle(fontSize: 48)),
                  SizedBox(height: 8),
                  Text(
                    'Video belum siap ditonton',
                    style: TextStyle(color: Colors.white70),
                  ),
                ],
              ),
            ),
          if (controller?.value.isInitialized == true)
            ValueListenableBuilder<VideoPlayerValue>(
              valueListenable: controller!,
              builder: (context, value, _) {
                if (value.isPlaying) return const SizedBox.shrink();
                return IgnorePointer(
                  child: Center(
                    child: Icon(
                      Icons.play_arrow_rounded,
                      size: 84,
                      color: Colors.white.withValues(alpha: 0.7),
                    ),
                  ),
                );
              },
            ),
          const IgnorePointer(child: _VideoShade()),
          Positioned(
            left: 16,
            right: 84,
            bottom: 24,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                GestureDetector(
                  onTap: onOpenProfile,
                  child: Text(
                    (video.user?.displayName?.trim().isNotEmpty ?? false)
                        ? video.user!.displayName!.trim()
                        : '@${video.user?.username ?? 'moki'}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w700,
                      fontSize: 16,
                      shadows: [Shadow(blurRadius: 6, color: Colors.black87)],
                    ),
                  ),
                ),
                if (video.title?.isNotEmpty == true) ...[
                  const SizedBox(height: 6),
                  Text(
                    video.title!,
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 14,
                      height: 1.3,
                      shadows: [Shadow(blurRadius: 6, color: Colors.black87)],
                    ),
                  ),
                ],
                if (video.description?.isNotEmpty == true) ...[
                  const SizedBox(height: 4),
                  Text(
                    video.description!,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white70,
                      fontSize: 13,
                      height: 1.3,
                    ),
                  ),
                ],
                if (video.hashtags.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    children: [
                      for (final tag in video.hashtags)
                        GestureDetector(
                          onTap: () => onTapHashtag(tag),
                          child: Text(
                            '#$tag',
                            style: const TextStyle(
                              color: Color(0xFFC6F432),
                              fontWeight: FontWeight.w700,
                              fontSize: 13,
                              shadows: [Shadow(blurRadius: 6, color: Colors.black87)],
                            ),
                          ),
                        ),
                    ],
                  ),
                ],
              ],
            ),
          ),
          Positioned(
            right: 10,
            bottom: 20,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Padding(
                  padding: const EdgeInsets.only(bottom: 22),
                  child: GestureDetector(
                    onTap: onOpenProfile,
                    child: SizedBox(
                      width: 52,
                      height: 60,
                      child: Stack(
                        alignment: Alignment.topCenter,
                        clipBehavior: Clip.none,
                        children: [
                          Container(
                            padding: const EdgeInsets.all(1.5),
                            decoration: const BoxDecoration(
                              color: Colors.white,
                              shape: BoxShape.circle,
                            ),
                            child: MokiAvatar(
                              radius: 22,
                              avatarUrl: video.user?.avatarUrl,
                              fallbackText: video.user?.username ?? 'M',
                            ),
                          ),
                          if (!isFollowing)
                            Positioned(
                              bottom: 0,
                              child: GestureDetector(
                                onTap: onFollow,
                                child: Container(
                                  width: 22,
                                  height: 22,
                                  decoration: const BoxDecoration(
                                    color: Color(0xFFC6F432),
                                    shape: BoxShape.circle,
                                  ),
                                  child: const Icon(
                                    Icons.add_rounded,
                                    size: 16,
                                    color: Colors.black,
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
                _RailButton(
                  icon: isLiked
                      ? Icons.favorite_rounded
                      : Icons.favorite_border_rounded,
                  label: '${video.likesCount}',
                  color: isLiked ? const Color(0xFFFF3B5C) : Colors.white,
                  tooltip: isLiked ? 'Batal suka' : 'Suka',
                  onPressed: onLike,
                ),
                _RailButton(
                  icon: Icons.chat_bubble_outline_rounded,
                  label: '${video.commentsCount}',
                  tooltip: 'Komentar',
                  onPressed: onComment,
                ),
                _RailButton(
                  icon: Icons.share_rounded,
                  label: 'Bagikan',
                  tooltip: 'Bagikan & Unduh',
                  onPressed: onShare,
                ),
                _RailButton(
                  icon: effectiveError != null || controller == null
                      ? Icons.refresh_rounded
                      : (isMuted
                          ? Icons.volume_off_rounded
                          : Icons.volume_up_rounded),
                  label: effectiveError != null || controller == null
                      ? 'Muat ulang'
                      : (isMuted ? 'Senyap' : 'Suara'),
                  tooltip: 'Suara',
                  onPressed: effectiveError != null || controller == null
                      ? onRetry
                      : onToggleMute,
                ),
              ],
            ),
          ),
          if (controller?.value.isInitialized == true)
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: SizedBox(
                height: 2,
                child: VideoProgressIndicator(
                  controller!,
                  allowScrubbing: false,
                  padding: EdgeInsets.zero,
                  colors: const VideoProgressColors(
                    playedColor: Colors.white,
                    bufferedColor: Colors.white24,
                    backgroundColor: Colors.white12,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _RailButton extends StatelessWidget {
  const _RailButton({
    required this.icon,
    required this.label,
    required this.onPressed,
    required this.tooltip,
    this.color = Colors.white,
  });

  final IconData icon;
  final String label;
  final VoidCallback onPressed;
  final String tooltip;
  final Color color;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 18),
    child: Tooltip(
      message: tooltip,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onPressed,
        child: Column(
          children: [
            Icon(
              icon,
              color: color,
              size: 34,
              shadows: const [Shadow(blurRadius: 8, color: Colors.black54)],
            ),
            const SizedBox(height: 3),
            Text(
              label,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 12,
                fontWeight: FontWeight.w600,
                shadows: [Shadow(blurRadius: 6, color: Colors.black87)],
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

class _VideoShade extends StatelessWidget {
  const _VideoShade();

  @override
  Widget build(BuildContext context) => const DecoratedBox(
    decoration: BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [Color(0x33000000), Colors.transparent, Color(0xEE0B100E)],
      ),
    ),
  );
}

class _FeedMessage extends StatelessWidget {
  const _FeedMessage({
    required this.icon,
    required this.title,
    required this.message,
    this.emoji = '🐵',
    this.action,
  });

  final IconData icon;
  final String emoji;
  final String title;
  final String message;
  final Widget? action;

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: Colors.black,
    child: Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 56, color: Colors.white38),
            const SizedBox(height: 16),
            Text(
              title,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 22,
                fontWeight: FontWeight.w800,
              ),
            ),
            if (message.isNotEmpty) ...[
              const SizedBox(height: 10),
              Text(
                message,
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.white70, fontSize: 14),
              ),
            ],
            if (action != null) ...[const SizedBox(height: 24), action!],
          ],
        ),
      ),
    ),
  );
}
