import 'dart:async';

import 'package:flutter/material.dart';

import '../data/feed_repository.dart';
import '../models/hashtag.dart';
import '../models/video.dart';

sealed class SearchSelection {
  const SearchSelection();
}

class VideoSearchSelection extends SearchSelection {
  const VideoSearchSelection(this.video);

  final Video video;
}

class UserSearchSelection extends SearchSelection {
  const UserSearchSelection(this.user);

  final UserSummary user;
}

class HashtagSearchSelection extends SearchSelection {
  const HashtagSearchSelection(this.hashtag);

  final HashtagSummary hashtag;
}

class VideoSearchDelegate extends SearchDelegate<SearchSelection?> {
  VideoSearchDelegate({required this.repository, required this.accessToken})
    : super(searchFieldLabel: 'Cari video, #hashtag, atau @username');

  final FeedRepository repository;
  final String accessToken;

  @override
  List<Widget> buildActions(BuildContext context) => [
    if (query.isNotEmpty)
      IconButton(
        tooltip: 'Hapus pencarian',
        icon: const Icon(Icons.clear),
        onPressed: () => query = '',
      ),
  ];

  @override
  Widget? buildLeading(BuildContext context) => IconButton(
    tooltip: 'Kembali',
    icon: const Icon(Icons.arrow_back),
    onPressed: () => close(context, null),
  );

  @override
  Widget buildResults(BuildContext context) => _buildSearchResults(context);

  @override
  Widget buildSuggestions(BuildContext context) => _buildSearchResults(context);

  Widget _buildSearchResults(BuildContext context) {
    if (query.trim().isEmpty) {
      return _TrendingHashtagsView(
        repository: repository,
        accessToken: accessToken,
        onSelect: (tag) => close(context, HashtagSearchSelection(tag)),
      );
    }

    return _RemoteSearchResults(
      query: query,
      repository: repository,
      accessToken: accessToken,
      onSelect: (selection) => close(context, selection),
    );
  }
}

class _TrendingHashtagsView extends StatefulWidget {
  const _TrendingHashtagsView({
    required this.repository,
    required this.accessToken,
    required this.onSelect,
  });

  final FeedRepository repository;
  final String accessToken;
  final ValueChanged<HashtagSummary> onSelect;

  @override
  State<_TrendingHashtagsView> createState() => _TrendingHashtagsViewState();
}

class _TrendingHashtagsViewState extends State<_TrendingHashtagsView> {
  List<HashtagSummary> _trending = const [];
  bool _loading = true;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final tags = await widget.repository.getTrendingHashtags(
        accessToken: widget.accessToken,
      );
      if (!mounted) return;
      setState(() {
        _trending = tags;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e;
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null || _trending.isEmpty) {
      return const Center(
        child: Text(
          'Cari video, #hashtag, atau akun Moki.',
          style: TextStyle(color: Colors.white70),
        ),
      );
    }
    return ListView(
      padding: const EdgeInsets.only(bottom: 24),
      children: [
        const _SearchSectionHeader(title: 'Hashtag Trending (24 jam)'),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final tag in _trending)
                ActionChip(
                  avatar: const Text(
                    '#',
                    style: TextStyle(
                      color: Color(0xFFC6F432),
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  label: Text('${tag.name} (${tag.videosCount})'),
                  onPressed: () => widget.onSelect(tag),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _RemoteSearchResults extends StatefulWidget {
  const _RemoteSearchResults({
    required this.query,
    required this.repository,
    required this.accessToken,
    required this.onSelect,
  });

  final String query;
  final FeedRepository repository;
  final String accessToken;
  final ValueChanged<SearchSelection> onSelect;

  @override
  State<_RemoteSearchResults> createState() => _RemoteSearchResultsState();
}

class _RemoteSearchResultsState extends State<_RemoteSearchResults> {
  static const _debounceDuration = Duration(milliseconds: 450);

  final _videos = <Video>[];
  final _users = <UserSummary>[];
  final _hashtags = <HashtagSummary>[];
  Timer? _debounce;
  String? _nextCursor;
  Object? _error;
  int _requestGeneration = 0;
  bool _isLoading = false;
  bool _hasMore = false;

  String get _normalizedQuery => normalizeSearchQuery(widget.query);
  String get _normalizedHashtagQuery => normalizeHashtagName(widget.query);

  @override
  void initState() {
    super.initState();
    _scheduleSearch(notify: false);
  }

  @override
  void didUpdateWidget(covariant _RemoteSearchResults oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.query != widget.query) _scheduleSearch();
  }

  void _scheduleSearch({bool notify = true}) {
    _debounce?.cancel();
    final generation = ++_requestGeneration;
    void reset() {
      _videos.clear();
      _users.clear();
      _hashtags.clear();
      _nextCursor = null;
      _hasMore = false;
      _error = null;
      _isLoading =
          _normalizedQuery.isNotEmpty || _normalizedHashtagQuery.isNotEmpty;
    }

    if (notify) {
      setState(reset);
    } else {
      reset();
    }
    if (_normalizedQuery.isEmpty && _normalizedHashtagQuery.isEmpty) return;

    _debounce = Timer(_debounceDuration, () => _loadPage(generation));
  }

  Future<void> _loadPage(int generation, {String? cursor}) async {
    if (_isLoading && cursor != null) return;
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final searchQuery = _normalizedHashtagQuery.isNotEmpty &&
              widget.query.trim().startsWith('#')
          ? _normalizedHashtagQuery
          : _normalizedQuery;
      final pageFuture = searchQuery.isEmpty
          ? Future.value(
              const SearchResultsPage(users: [], videos: [], nextCursor: null),
            )
          : widget.repository.search(
              accessToken: widget.accessToken,
              query: searchQuery,
              cursor: cursor,
            );
      final hashtagsFuture = (cursor == null &&
              _normalizedHashtagQuery.isNotEmpty)
          ? widget.repository
              .searchHashtags(
                query: _normalizedHashtagQuery,
                accessToken: widget.accessToken,
              )
              .catchError((_) => const <HashtagSummary>[])
          : Future.value(const <HashtagSummary>[]);

      final page = await pageFuture;
      final hashtags = await hashtagsFuture;
      if (!mounted || generation != _requestGeneration) return;
      setState(() {
        if (cursor == null) _hashtags.addAll(hashtags);
        _videos.addAll(page.videos);
        _users.addAll(page.users);
        _nextCursor = page.nextCursor;
        _hasMore = page.nextCursor != null;
        _isLoading = false;
      });
    } catch (error) {
      if (!mounted || generation != _requestGeneration) return;
      setState(() {
        _error = error;
        _isLoading = false;
      });
    }
  }

  @override
  void dispose() {
    _debounce?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading &&
        _videos.isEmpty &&
        _users.isEmpty &&
        _hashtags.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null &&
        _videos.isEmpty &&
        _users.isEmpty &&
        _hashtags.isEmpty) {
      return _SearchError(error: _error!, onRetry: _retry);
    }
    if (_videos.isEmpty && _users.isEmpty && _hashtags.isEmpty) {
      return const Center(
        child: Text(
          'Tidak ada hasil pencarian.',
          style: TextStyle(color: Colors.white70),
        ),
      );
    }

    return ListView(
      children: [
        if (_hashtags.isNotEmpty) ...[
          const _SearchSectionHeader(title: 'Hashtag'),
          for (final tag in _hashtags)
            ListTile(
              leading: const CircleAvatar(
                backgroundColor: Color(0xFF1B2420),
                child: Text(
                  '#',
                  style: TextStyle(
                    color: Color(0xFFC6F432),
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              title: Text('#${tag.name}'),
              subtitle: Text('${tag.videosCount} video'),
              onTap: () => widget.onSelect(HashtagSearchSelection(tag)),
            ),
        ],
        if (_videos.isNotEmpty) ...[
          const _SearchSectionHeader(title: 'Video'),
          for (final video in _videos)
            _VideoResultTile(
              video: video,
              onTap: () => widget.onSelect(VideoSearchSelection(video)),
            ),
        ],
        if (_users.isNotEmpty) ...[
          const _SearchSectionHeader(title: 'Akun'),
          for (final user in _users)
            _UserResultTile(
              user: user,
              onTap: () => widget.onSelect(UserSearchSelection(user)),
            ),
        ],
        if (_isLoading)
          const Padding(
            padding: EdgeInsets.all(16),
            child: Center(child: CircularProgressIndicator()),
          )
        else if (_error != null)
          _SearchError(error: _error!, onRetry: _retry)
        else if (_hasMore)
          Center(
            child: TextButton(
              onPressed: _loadMore,
              child: const Text('Muat hasil lainnya'),
            ),
          ),
      ],
    );
  }

  void _retry() => _loadPage(_requestGeneration, cursor: _nextCursor);

  void _loadMore() {
    final cursor = _nextCursor;
    if (cursor == null || _isLoading) return;
    _loadPage(_requestGeneration, cursor: cursor);
  }
}

class _SearchSectionHeader extends StatelessWidget {
  const _SearchSectionHeader({required this.title});

  final String title;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
    child: Text(
      title,
      style: const TextStyle(
        color: Color(0xFFFFB800),
        fontWeight: FontWeight.w800,
      ),
    ),
  );
}

class _VideoResultTile extends StatelessWidget {
  const _VideoResultTile({required this.video, required this.onTap});

  final Video video;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final title = video.title?.trim();
    final description = video.description?.trim();
    final heading = title == null || title.isEmpty
        ? (description == null || description.isEmpty
              ? 'Video Moki'
              : description)
        : title;
    final username = video.user?.username;

    return ListTile(
      leading: const CircleAvatar(
        backgroundColor: Color(0xFF1B2420),
        child: Icon(Icons.play_arrow_rounded, color: Color(0xFFFFB800)),
      ),
      title: Text(heading, maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: Text(
        [
          if (username != null && username.isNotEmpty) '@$username',
          if (description != null &&
              description.isNotEmpty &&
              description != heading)
            description,
        ].join(' · '),
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
      ),
      onTap: onTap,
    );
  }
}

class _UserResultTile extends StatelessWidget {
  const _UserResultTile({required this.user, required this.onTap});

  final UserSummary user;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => ListTile(
    leading: const CircleAvatar(
      backgroundColor: Color(0xFF1B2420),
      child: Icon(Icons.person_outline, color: Color(0xFFFFB800)),
    ),
    title: Text(user.displayName ?? '@${user.username}'),
    subtitle: Text('@${user.username}'),
    onTap: onTap,
  );
}

class _SearchError extends StatelessWidget {
  const _SearchError({required this.error, required this.onRetry});

  final Object error;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(24),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Icon(Icons.cloud_off, color: Colors.white70),
        const SizedBox(height: 8),
        Text(
          'Pencarian gagal: $error',
          textAlign: TextAlign.center,
          style: const TextStyle(color: Colors.white70),
        ),
        const SizedBox(height: 8),
        TextButton(onPressed: onRetry, child: const Text('Coba lagi')),
      ],
    ),
  );
}
