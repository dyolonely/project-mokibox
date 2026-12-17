import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

import '../../../core/media/avatar_helper.dart';
import '../../../core/media/hls_controller.dart';
import '../../../core/network/api_error.dart';
import '../../profile/data/user_repository.dart';
import '../../profile/presentation/profile_page.dart';
import '../../social/data/social_repository.dart';
import '../../social/presentation/comments_sheet.dart';
import '../data/feed_repository.dart';
import '../models/video.dart';
import 'hashtag_page.dart';
import 'video_share_sheet.dart';

class VideoDetailPage extends StatefulWidget {
  const VideoDetailPage({
    required this.videoId,
    required this.repository,
    required this.socialRepository,
    this.userRepository,
    this.accessToken,
    this.initialVideo,
    super.key,
  });

  final String videoId;
  final FeedRepository repository;
  final SocialRepository socialRepository;
  final UserRepository? userRepository;
  final String? accessToken;
  final Video? initialVideo;

  @override
  State<VideoDetailPage> createState() => _VideoDetailPageState();
}

class _VideoDetailPageState extends State<VideoDetailPage>
    with WidgetsBindingObserver {
  Video? _video;
  VideoPlayerController? _controller;
  bool _loading = true;
  Object? _error;
  String? _playerError;
  bool _isMuted = false;
  bool _likeBusy = false;
  bool _isFollowing = false;
  bool _viewTracked = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _video = widget.initialVideo;
    _load();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _controller?.play();
    } else {
      _controller?.pause();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _controller?.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final video = await widget.repository.getVideoDetail(
        videoId: widget.videoId,
        accessToken: widget.accessToken,
      );
      if (!mounted) return;
      setState(() {
        _video = video;
        _loading = false;
      });
      _trackView();
      await _initPlayer(video);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e;
        _loading = false;
      });
    }
  }

  void _trackView() {
    final token = widget.accessToken;
    if (_viewTracked || token == null || token.isEmpty) return;
    _viewTracked = true;
    widget.repository
        .trackView(videoId: widget.videoId, accessToken: token)
        .catchError((_) {});
  }

  Future<void> _initPlayer(Video video) async {
    final url = video.hlsPlaylistUrl;
    if (url == null || url.isEmpty) return;
    await _controller?.dispose();
    _controller = null;
    setState(() => _playerError = null);

    try {
      final ctrl = await createHlsController(
        url,
        accessToken: widget.accessToken,
      );
      await ctrl.initialize();
      ctrl.setLooping(true);
      ctrl.setVolume(_isMuted ? 0 : 1);
      if (!mounted) {
        await ctrl.dispose();
        return;
      }
      ctrl.play();
      setState(() => _controller = ctrl);
    } catch (e) {
      if (!mounted) return;
      setState(() => _playerError = 'Gagal memuat video: $e');
    }
  }

  Future<void> _toggleLike() async {
    final token = widget.accessToken;
    final current = _video;
    if (token == null || token.isEmpty || current == null || _likeBusy) return;
    final nextLiked = !current.likedByMe;
    setState(() {
      _likeBusy = true;
      _video = current.copyWith(
        likedByMe: nextLiked,
        likesCount: current.likesCount + (nextLiked ? 1 : -1),
      );
    });
    try {
      final res = await widget.socialRepository.setLike(
        videoId: current.id,
        accessToken: token,
        liked: nextLiked,
      );
      if (!mounted) return;
      setState(() {
        _video = _video?.copyWith(
          likedByMe: res.liked,
          likesCount: res.likesCount,
        );
      });
    } catch (_) {
      if (mounted) setState(() => _video = current);
    } finally {
      if (mounted) setState(() => _likeBusy = false);
    }
  }

  Future<void> _toggleFollow() async {
    final token = widget.accessToken;
    final user = _video?.user;
    if (token == null || token.isEmpty || user == null) return;
    final next = !_isFollowing;
    setState(() => _isFollowing = next);
    try {
      final res = await widget.socialRepository.setFollow(
        userId: user.id,
        accessToken: token,
        following: next,
      );
      if (mounted) setState(() => _isFollowing = res.isFollowing);
    } catch (_) {
      if (mounted) setState(() => _isFollowing = !next);
    }
  }

  Future<void> _openComments() async {
    final token = widget.accessToken;
    final video = _video;
    if (token == null || token.isEmpty || video == null) return;
    final result = await showModalBottomSheet<dynamic>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      builder: (_) => CommentsSheet(
        repository: widget.socialRepository,
        userRepository: widget.userRepository,
        videoId: video.id,
        accessToken: token,
      ),
    );
    if (!mounted) return;
    if (result is int && result > 0) {
      setState(() {
        _video = _video?.copyWith(
          commentsCount: (_video?.commentsCount ?? 0) + result,
        );
      });
    } else if (result == true) {
      setState(() {
        _video = _video?.copyWith(
          commentsCount: (_video?.commentsCount ?? 0) + 1,
        );
      });
    }
  }

  void _openShareSheet() {
    final video = _video;
    if (video == null) return;
    showVideoShareSheet(
      context,
      video: video,
      repository: widget.repository,
      accessToken: widget.accessToken,
      onVideoUpdated: (updated) {
        if (mounted) setState(() => _video = updated);
      },
    );
  }

  void _openProfile() {
    final userId = _video?.user?.id ?? _video?.userId;
    if (userId == null || userId.isEmpty || widget.userRepository == null) {
      return;
    }
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => ProfilePage(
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
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => HashtagPage(
          tagName: tag,
          repository: widget.repository,
          socialRepository: widget.socialRepository,
          userRepository: widget.userRepository,
          accessToken: widget.accessToken,
        ),
      ),
    );
  }

  void _togglePlayPause() {
    final ctrl = _controller;
    if (ctrl == null || !ctrl.value.isInitialized) return;
    if (ctrl.value.isPlaying) {
      ctrl.pause();
    } else {
      ctrl.play();
    }
  }

  @override
  Widget build(BuildContext context) {
    final video = _video;
    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        fit: StackFit.expand,
        children: [
          if (_loading && video == null)
            const Center(child: CircularProgressIndicator())
          else if (_error != null && video == null)
            Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.video_library_outlined,
                      size: 56,
                      color: Colors.white38,
                    ),
                    const SizedBox(height: 12),
                    Text(
                      _error is ApiError && (_error as ApiError).statusCode == 404
                          ? 'Video tidak ditemukan atau tidak dapat diakses.'
                          : '$_error',
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: Colors.white70),
                    ),
                    const SizedBox(height: 16),
                    FilledButton(
                      onPressed: _load,
                      child: const Text('Coba lagi'),
                    ),
                  ],
                ),
              ),
            )
          else if (video != null) ...[
            if (video.thumbnailUrl != null && video.thumbnailUrl!.isNotEmpty)
              Image.network(video.thumbnailUrl!, fit: BoxFit.cover),
            if (_controller?.value.isInitialized == true &&
                _playerError == null)
              Center(
                child: AspectRatio(
                  aspectRatio: _controller!.value.aspectRatio,
                  child: VideoPlayer(_controller!),
                ),
              ),
            Positioned.fill(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: _togglePlayPause,
                child: const SizedBox.expand(),
              ),
            ),
            if (_controller == null &&
                video.hlsPlaylistUrl != null &&
                _playerError == null)
              const Center(child: CircularProgressIndicator()),
            if (_playerError != null)
              Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: FilledButton.icon(
                    onPressed: () => _initPlayer(video),
                    icon: const Icon(Icons.refresh),
                    label: const Text('Muat ulang video'),
                  ),
                ),
              ),
            Positioned(
              left: 16,
              right: 84,
              bottom: 24,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  GestureDetector(
                    onTap: _openProfile,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        MokiAvatar(
                          radius: 16,
                          avatarUrl: video.user?.avatarUrl,
                          fallbackText: video.user?.username ?? 'M',
                        ),
                        const SizedBox(width: 8),
                        Flexible(
                          child: Text(
                            (video.user?.displayName?.trim().isNotEmpty ??
                                    false)
                                ? video.user!.displayName!.trim()
                                : '@${video.user?.username ?? 'moki'}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w700,
                              fontSize: 16,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (video.title?.isNotEmpty == true) ...[
                    const SizedBox(height: 6),
                    Text(
                      video.title!,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                  if (video.description?.isNotEmpty == true) ...[
                    const SizedBox(height: 4),
                    Text(
                      video.description!,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: Colors.white70, fontSize: 13),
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
                            onTap: () => _openHashtag(tag),
                            child: Text(
                              '#$tag',
                              style: const TextStyle(
                                color: Color(0xFFC6F432),
                                fontWeight: FontWeight.w700,
                                fontSize: 13,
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
              right: 12,
              bottom: 24,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (!video.isOwner && video.user != null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 14),
                      child: IconButton.filled(
                        onPressed: _toggleFollow,
                        tooltip: _isFollowing ? 'Mengikuti' : 'Ikuti',
                        icon: Icon(
                          _isFollowing
                              ? Icons.check_rounded
                              : Icons.person_add_alt_1_rounded,
                        ),
                      ),
                    ),
                  IconButton(
                    onPressed: _toggleLike,
                    icon: Icon(
                      video.likedByMe
                          ? Icons.favorite_rounded
                          : Icons.favorite_border_rounded,
                      color: video.likedByMe
                          ? const Color(0xFFFF3B5C)
                          : Colors.white,
                      size: 32,
                    ),
                  ),
                  Text(
                    '${video.likesCount}',
                    style: const TextStyle(color: Colors.white, fontSize: 12),
                  ),
                  const SizedBox(height: 12),
                  IconButton(
                    onPressed: _openComments,
                    icon: const Icon(
                      Icons.chat_bubble_outline_rounded,
                      color: Colors.white,
                      size: 30,
                    ),
                  ),
                  Text(
                    '${video.commentsCount}',
                    style: const TextStyle(color: Colors.white, fontSize: 12),
                  ),
                  const SizedBox(height: 12),
                  IconButton(
                    onPressed: _openShareSheet,
                    tooltip: 'Bagikan & Unduh',
                    icon: const Icon(
                      Icons.share_rounded,
                      color: Colors.white,
                      size: 30,
                    ),
                  ),
                  const Text(
                    'Bagikan',
                    style: TextStyle(color: Colors.white, fontSize: 12),
                  ),
                  const SizedBox(height: 12),
                  IconButton(
                    onPressed: () {
                      setState(() => _isMuted = !_isMuted);
                      _controller?.setVolume(_isMuted ? 0 : 1);
                    },
                    icon: Icon(
                      _isMuted
                          ? Icons.volume_off_rounded
                          : Icons.volume_up_rounded,
                      color: Colors.white,
                      size: 28,
                    ),
                  ),
                ],
              ),
            ),
          ],
          Positioned(
            top: MediaQuery.of(context).padding.top + 8,
            left: 12,
            child: CircleAvatar(
              backgroundColor: Colors.black54,
              child: IconButton(
                icon: const Icon(Icons.arrow_back, color: Colors.white),
                onPressed: () => Navigator.of(context).pop(),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
