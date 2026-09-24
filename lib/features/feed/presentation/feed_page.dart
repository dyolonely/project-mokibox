import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

import '../../../core/network/api_error.dart';
import '../data/feed_repository.dart';
import '../models/video.dart';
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
      _resetFeed();
      if (newToken != null && newToken.isNotEmpty) {
        _loadNextPage();
      }
    }
  }

  void _resetFeed() {
    _pauseAll();
    for (final player in _players.values) {
      player.dispose();
    }
    _players.clear();
    _initializing.clear();
    _videos.clear();
    _viewedVideoIds.clear();
    _nextCursor = null;
    _activeIndex = 0;
    _error = null;
    _isLoading = false;
    _hasMore = true;
    if (mounted) setState(() {});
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
    for (final candidate in [index - 1, index, index + 1]) {
      if (candidate >= 0 && candidate < _videos.length) {
        await _initializePlayer(candidate);
      }
    }
    _disposeOutsideWindow(index);
    _playActive();
  }

  Future<void> _initializePlayer(int index) async {
    if (_players.containsKey(index) || _initializing.contains(index)) return;
    final url = _videos[index].hlsPlaylistUrl;
    if (url == null || url.isEmpty) return;
    _initializing.add(index);
    final controller = VideoPlayerController.networkUrl(Uri.parse(url));
    try {
      await controller.initialize();
      controller.setLooping(true);
      controller.setVolume(_isMuted ? 0 : 1);
      if (!mounted) {
        await controller.dispose();
        return;
      }
      _players[index] = controller;
      setState(() {});
    } catch (_) {
      await controller.dispose();
    } finally {
      _initializing.remove(index);
    }
  }

  void _disposeOutsideWindow(int index) {
    final stale = _players.keys
        .where((key) => (key - index).abs() > 1)
        .toList();
    for (final key in stale) {
      _players.remove(key)?.dispose();
    }
  }

  void _onPageChanged(int index) {
    _pauseAll();
    setState(() => _activeIndex = index);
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
          accessToken: widget.accessToken,
          userId: userId,
        ),
      ),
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
    for (final player in _players.values) {
      player.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.accessToken == null || widget.accessToken!.isEmpty) {
      return const _FeedMessage(
        icon: Icons.lock_outline,
        emoji: '🔒',
        title: 'Masuk ke Hutan Moki',
        message: 'Feed MokiBox hanya tersedia setelah login akun Moki.',
      );
    }
    if (_videos.isEmpty && _isLoading) {
      return const _FeedMessage(
        icon: Icons.hourglass_top,
        emoji: '🍌',
        title: 'Moki sedang mencari video...',
        message: 'Menyiapkan tayangan seru untukmu...',
      );
    }
    if (_videos.isEmpty && _error != null) {
      final errorMessage = _error is ApiError
          ? '${(_error as ApiError).code}: ${(_error as ApiError).message}'
          : 'Periksa koneksi lalu coba lagi.';
      return _FeedMessage(
        icon: Icons.cloud_off,
        emoji: '🐒',
        title: 'Hutan Moki terputus',
        message: errorMessage,
        action: FilledButton.icon(
          onPressed: _loadNextPage,
          icon: const Icon(Icons.refresh),
          label: const Text('Coba Lagi 🍌'),
        ),
      );
    }
    if (_videos.isEmpty) {
      return const _FeedMessage(
        icon: Icons.video_library_outlined,
        emoji: '🐵',
        title: 'Hutan Moki Masih Sepi',
        message: 'Jadilah Moki pertama yang mengunggah video seru ke Kotak Moki! 🍌📦',
      );
    }
    return Stack(
      children: [
        RefreshIndicator(
          onRefresh: () async {
            _resetFeed();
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
              isActive: index == _activeIndex,
              isMuted: _isMuted,
              onToggleMute: _toggleMute,
              onRetry: () => _initializePlayer(index),
              onLike: () => _toggleLike(index),
              onComment: () => _openComments(index),
              onFollow: () => _toggleFollow(index),
              onOpenProfile: () =>
                  _openProfile(_videos[index].user?.id ?? _videos[index].userId),
              isLiked: _videos[index].likedByMe,
              isFollowing: _followStates[_videos[index].user?.id] ?? false,
            ),
          ),
        ),
        // Top Brand Header Badge
        Positioned(
          top: MediaQuery.of(context).padding.top + 10,
          left: 16,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: Colors.black.withValues(alpha: 0.45),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: const Color(0xFFFFB800).withValues(alpha: 0.4), width: 1),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text('🐵', style: TextStyle(fontSize: 16)),
                const SizedBox(width: 6),
                const Text(
                  'MokiBox',
                  style: TextStyle(
                    color: Color(0xFFFFB800),
                    fontWeight: FontWeight.w900,
                    fontSize: 14,
                    letterSpacing: 0.5,
                  ),
                ),
                const SizedBox(width: 6),
                Container(
                  width: 6,
                  height: 6,
                  decoration: const BoxDecoration(
                    color: Color(0xFF10B981),
                    shape: BoxShape.circle,
                  ),
                ),
              ],
            ),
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
    required this.onFollow,
    required this.onOpenProfile,
    required this.isLiked,
    required this.isFollowing,
  });

  final Video video;
  final VideoPlayerController? controller;
  final bool isActive;
  final bool isMuted;
  final VoidCallback onToggleMute;
  final VoidCallback onRetry;
  final VoidCallback onLike;
  final VoidCallback onComment;
  final VoidCallback onFollow;
  final VoidCallback? onOpenProfile;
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
    final userName =
        video.user?.displayName ?? video.user?.username ?? 'MokiBox';
    return ColoredBox(
      color: Colors.black,
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (video.thumbnailUrl != null)
            Image.network(video.thumbnailUrl!, fit: BoxFit.cover),
          if (controller?.value.isInitialized == true)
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
          if (controller == null && video.hlsPlaylistUrl != null)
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
          // Play indicator when paused
          if (controller?.value.isInitialized == true)
            ValueListenableBuilder<VideoPlayerValue>(
              valueListenable: controller!,
              builder: (context, value, _) {
                if (!value.isPlaying) {
                  return Center(
                    child: GestureDetector(
                      onTap: _togglePlayPause,
                      child: Container(
                        padding: const EdgeInsets.all(18),
                        decoration: BoxDecoration(
                          color: const Color(0xFF0F1513).withValues(alpha: 0.75),
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: const Color(0xFFFFB800).withValues(alpha: 0.6),
                            width: 2,
                          ),
                        ),
                        child: const Icon(
                          Icons.play_arrow_rounded,
                          size: 54,
                          color: Color(0xFFFFB800),
                        ),
                      ),
                    ),
                  );
                }
                return const SizedBox.shrink();
              },
            ),
          const IgnorePointer(child: _VideoShade()),
          Positioned(
            left: 20,
            right: 72,
            bottom: 30,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                GestureDetector(
                  onTap: onOpenProfile,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        padding: const EdgeInsets.all(2),
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: const LinearGradient(
                            colors: [Color(0xFFFFB800), Color(0xFF10B981)],
                          ),
                        ),
                        child: CircleAvatar(
                          radius: 17,
                          backgroundColor: const Color(0xFF17201D),
                          backgroundImage: video.user?.avatarUrl != null
                              ? NetworkImage(video.user!.avatarUrl!)
                              : null,
                          child: video.user?.avatarUrl == null
                              ? const Text('🐵', style: TextStyle(fontSize: 16))
                              : null,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        '@${video.user?.username ?? 'moki'}',
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w700,
                          fontSize: 16,
                        ),
                      ),
                      const SizedBox(width: 6),
                      const Text('🌴', style: TextStyle(fontSize: 13)),
                    ],
                  ),
                ),
                if (video.title?.isNotEmpty == true) ...[
                  const SizedBox(height: 8),
                  Text(
                    video.title!,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
                const SizedBox(height: 6),
                GestureDetector(
                  onTap: onOpenProfile,
                  child: Text(
                    '$userName  ·  🍌 ${video.likesCount} suka  ·  💬 ${video.commentsCount}',
                    style: const TextStyle(color: Colors.white70, fontSize: 13),
                  ),
                ),
              ],
            ),
          ),
          Positioned(
            right: 12,
            bottom: 30,
            child: Column(
              children: [
                _SocialButton(
                  emoji: '🍌',
                  label: '${video.likesCount}',
                  color: isLiked ? const Color(0xFFFFB800) : Colors.white,
                  tooltip: isLiked ? 'Batal beri pisang' : 'Beri Pisang 🍌',
                  onPressed: onLike,
                  isHighlight: isLiked,
                ),
                _SocialButton(
                  icon: Icons.mode_comment_outlined,
                  label: '${video.commentsCount}',
                  tooltip: 'Komentar Moki 💬',
                  onPressed: onComment,
                ),
                _SocialButton(
                  icon: isFollowing
                      ? Icons.check_circle_outline
                      : Icons.person_add_alt_1_outlined,
                  label: isFollowing ? 'Teman' : 'Ikuti 🐒',
                  color: isFollowing ? const Color(0xFF10B981) : Colors.white,
                  tooltip: isFollowing ? 'Berhenti mengikuti' : 'Ikuti Moki',
                  onPressed: onFollow,
                ),
                IconButton.filled(
                  onPressed: controller == null ? onRetry : onToggleMute,
                  tooltip: controller == null
                      ? 'Coba muat video lagi'
                      : (isMuted ? 'Nyalakan suara' : 'Matikan suara'),
                  icon: Icon(
                    controller == null
                        ? Icons.refresh
                        : (isMuted ? Icons.volume_off : Icons.volume_up),
                  ),
                  color: const Color(0xFFFFB800),
                  style: IconButton.styleFrom(
                    backgroundColor: const Color(0xFF0F1513).withValues(alpha: 0.75),
                    side: const BorderSide(color: Colors.white24, width: 0.5),
                  ),
                ),
              ],
            ),
          ),
          if (controller?.value.isInitialized == true)
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: VideoProgressIndicator(
                controller!,
                allowScrubbing: false,
                colors: const VideoProgressColors(
                  playedColor: Color(0xFFFFB800),
                  bufferedColor: Color(0xFF10B981),
                  backgroundColor: Colors.white24,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _SocialButton extends StatelessWidget {
  const _SocialButton({
    required this.label,
    required this.onPressed,
    required this.tooltip,
    this.icon,
    this.emoji,
    this.color = Colors.white,
    this.isHighlight = false,
  });

  final IconData? icon;
  final String? emoji;
  final String label;
  final VoidCallback onPressed;
  final String tooltip;
  final Color color;
  final bool isHighlight;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Column(
      children: [
        IconButton(
          onPressed: onPressed,
          tooltip: tooltip,
          icon: emoji != null
              ? AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  padding: const EdgeInsets.all(4),
                  decoration: isHighlight
                      ? BoxDecoration(
                          color: const Color(0xFFFFB800).withValues(alpha: 0.25),
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: const Color(0xFFFFB800),
                            width: 1.5,
                          ),
                        )
                      : null,
                  child: Text(emoji!, style: const TextStyle(fontSize: 24)),
                )
              : Icon(icon, color: color, size: 30),
        ),
        Text(
          label,
          style: TextStyle(
            color: isHighlight ? const Color(0xFFFFB800) : Colors.white,
            fontSize: 11,
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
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
        colors: [
          Color(0x33000000),
          Colors.transparent,
          Color(0xEE0B100E),
        ],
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
    color: const Color(0xFF0F1513),
    child: Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(emoji, style: const TextStyle(fontSize: 64)),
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
