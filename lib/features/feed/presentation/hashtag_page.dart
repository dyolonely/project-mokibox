import 'package:flutter/material.dart';

import '../../profile/data/user_repository.dart';
import '../../profile/presentation/profile_page.dart';
import '../../social/data/social_repository.dart';
import '../data/feed_repository.dart';
import '../models/hashtag.dart';
import '../models/video.dart';

class HashtagPage extends StatefulWidget {
  const HashtagPage({
    required this.tagName,
    required this.repository,
    required this.socialRepository,
    this.userRepository,
    this.accessToken,
    super.key,
  });

  final String tagName;
  final FeedRepository repository;
  final SocialRepository socialRepository;
  final UserRepository? userRepository;
  final String? accessToken;

  @override
  State<HashtagPage> createState() => _HashtagPageState();
}

class _HashtagPageState extends State<HashtagPage> {
  final _videos = <Video>[];
  final _scrollController = ScrollController();
  HashtagSummary? _summary;
  String? _nextCursor;
  Object? _error;
  bool _loading = true;
  bool _loadingMore = false;

  String get _cleanTag => normalizeHashtagName(widget.tagName);

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(() {
      if (_scrollController.position.pixels >
              _scrollController.position.maxScrollExtent - 300 &&
          _nextCursor != null &&
          !_loading &&
          !_loadingMore) {
        _load(append: true);
      }
    });
    _load();
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _load({bool append = false}) async {
    setState(() {
      if (append) {
        _loadingMore = true;
      } else {
        _loading = true;
        _error = null;
      }
    });
    try {
      if (!append) {
        final results = await Future.wait([
          widget.repository.getHashtag(
            name: _cleanTag,
            accessToken: widget.accessToken,
          ),
          widget.repository.getHashtagVideos(
            name: _cleanTag,
            accessToken: widget.accessToken,
          ),
        ]);
        if (!mounted) return;
        final summary = results[0] as HashtagSummary;
        final page = results[1] as VideoPage;
        setState(() {
          _summary = summary;
          _videos
            ..clear()
            ..addAll(page.data);
          _nextCursor = page.nextCursor;
          _loading = false;
        });
      } else {
        final page = await widget.repository.getHashtagVideos(
          name: _cleanTag,
          accessToken: widget.accessToken,
          cursor: _nextCursor,
        );
        if (!mounted) return;
        setState(() {
          _videos.addAll(page.data);
          _nextCursor = page.nextCursor;
          _loadingMore = false;
        });
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e;
        _loading = false;
        _loadingMore = false;
      });
    }
  }

  void _openVideo(int index) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => ProfileVideoViewerPage(
          videos: _videos,
          initialIndex: index,
          accessToken: widget.accessToken,
          socialRepository: widget.socialRepository,
          userRepository: widget.userRepository,
          feedRepository: widget.repository,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final titleTag = _summary?.name.isNotEmpty == true
        ? _summary!.name
        : _cleanTag;
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        title: Text('#$titleTag'),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null && _videos.isEmpty
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.tag_rounded, size: 48, color: Colors.white38),
                    const SizedBox(height: 12),
                    Text(
                      'Hashtag #$titleTag belum tersedia atau tidak ditemukan.',
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: Colors.white70),
                    ),
                    const SizedBox(height: 12),
                    FilledButton(
                      onPressed: _load,
                      child: const Text('Coba lagi'),
                    ),
                  ],
                ),
              ),
            )
          : RefreshIndicator(
              onRefresh: _load,
              child: CustomScrollView(
                controller: _scrollController,
                physics: const AlwaysScrollableScrollPhysics(),
                slivers: [
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
                      child: Row(
                        children: [
                          Container(
                            width: 56,
                            height: 56,
                            decoration: BoxDecoration(
                              color: const Color(0xFF1A1A1A),
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(color: Colors.white12),
                            ),
                            child: const Center(
                              child: Text(
                                '#',
                                style: TextStyle(
                                  fontSize: 28,
                                  fontWeight: FontWeight.w800,
                                  color: Color(0xFFC6F432),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  '#$titleTag',
                                  style: const TextStyle(
                                    fontSize: 20,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  '${_summary?.videosCount ?? _videos.length} video',
                                  style: const TextStyle(color: Colors.white60),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  if (_videos.isEmpty)
                    const SliverFillRemaining(
                      hasScrollBody: false,
                      child: Center(
                        child: Text(
                          'Belum ada video untuk hashtag ini.',
                          style: TextStyle(color: Colors.white60),
                        ),
                      ),
                    )
                  else
                    SliverPadding(
                      padding: const EdgeInsets.only(bottom: 24),
                      sliver: SliverGrid.builder(
                        gridDelegate:
                            const SliverGridDelegateWithFixedCrossAxisCount(
                              crossAxisCount: 3,
                              crossAxisSpacing: 2,
                              mainAxisSpacing: 2,
                              childAspectRatio: 0.75,
                            ),
                        itemCount: _videos.length + (_loadingMore ? 1 : 0),
                        itemBuilder: (context, index) {
                          if (index >= _videos.length) {
                            return const Center(
                              child: CircularProgressIndicator(),
                            );
                          }
                          final v = _videos[index];
                          return InkWell(
                            onTap: () => _openVideo(index),
                            child: Stack(
                              fit: StackFit.expand,
                              children: [
                                if (v.thumbnailUrl != null &&
                                    v.thumbnailUrl!.isNotEmpty)
                                  Image.network(
                                    v.thumbnailUrl!,
                                    fit: BoxFit.cover,
                                    errorBuilder: (_, _, _) => const ColoredBox(
                                      color: Color(0xFF1A1A1A),
                                      child: Icon(Icons.play_arrow_rounded),
                                    ),
                                  )
                                else
                                  const ColoredBox(
                                    color: Color(0xFF1A1A1A),
                                    child: Icon(Icons.play_arrow_rounded),
                                  ),
                                Positioned(
                                  left: 6,
                                  bottom: 6,
                                  child: Row(
                                    children: [
                                      const Icon(
                                        Icons.play_arrow_rounded,
                                        size: 16,
                                        color: Colors.white,
                                      ),
                                      Text(
                                        '${v.viewsCount}',
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 11,
                                          fontWeight: FontWeight.w700,
                                          shadows: [Shadow(blurRadius: 4)],
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          );
                        },
                      ),
                    ),
                ],
              ),
            ),
    );
  }
}
