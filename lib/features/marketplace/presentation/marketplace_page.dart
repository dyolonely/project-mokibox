import 'package:flutter/material.dart';

import '../../../core/network/api_envelope.dart';
import '../../dm/presentation/dm_badge_button.dart';
import '../../profile/data/user_repository.dart';
import '../data/marketplace_repository.dart';
import '../models/listing.dart';
import 'create_listing_page.dart';
import 'listing_detail_page.dart';
import 'moderation_reports_page.dart';

enum MarketplaceTab { browse, mine, favorites }

class MarketplacePage extends StatefulWidget {
  const MarketplacePage({
    required this.repository,
    required this.accessToken,
    this.userRepository,
    super.key,
  });

  final MarketplaceRepository repository;
  final String? accessToken;
  final UserRepository? userRepository;

  @override
  State<MarketplacePage> createState() => _MarketplacePageState();
}

class _MarketplacePageState extends State<MarketplacePage> {
  final _items = <Listing>[];
  final _search = TextEditingController();
  final _scroll = ScrollController();
  List<MarketplaceCategory> _categories = [];
  MarketplaceTab _tab = MarketplaceTab.browse;
  String? _category;
  String? _cursor;
  String? _currentUserId;
  bool _isModerator = false;
  Object? _error;
  bool _loading = true;
  bool _loadingMore = false;

  String? get _token => widget.accessToken;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(() {
      if (_scroll.position.pixels > _scroll.position.maxScrollExtent - 300 &&
          _cursor != null &&
          !_loadingMore &&
          !_loading) {
        _load(append: true);
      }
    });
    _loadCategories();
    _loadViewerContext();
    _load();
  }

  @override
  void didUpdateWidget(covariant MarketplacePage old) {
    super.didUpdateWidget(old);
    if (old.accessToken != widget.accessToken) {
      _loadCategories();
      _loadViewerContext();
      _load();
    }
  }

  Future<void> _loadViewerContext() async {
    final token = _token;
    if (token == null || token.isEmpty) {
      if (mounted) {
        setState(() {
          _currentUserId = null;
          _isModerator = false;
        });
      }
      return;
    }
    if (widget.userRepository != null) {
      try {
        final me = await widget.userRepository!.getMe(token);
        if (mounted) setState(() => _currentUserId = me.id);
      } catch (_) {}
    }
    try {
      await widget.repository.listModerationReports(token: token, limit: 1);
      if (mounted) setState(() => _isModerator = true);
    } catch (_) {
      if (mounted) setState(() => _isModerator = false);
    }
  }

  @override
  void dispose() {
    _search.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _loadCategories() async {
    final token = _token;
    if (token == null || token.isEmpty) return;
    try {
      final cats = await widget.repository.categories(token);
      if (mounted) setState(() => _categories = cats);
    } catch (_) {}
  }

  Future<void> _load({bool append = false}) async {
    final token = _token;
    if (token == null || token.isEmpty) {
      setState(() => _loading = false);
      return;
    }
    setState(() {
      if (append) {
        _loadingMore = true;
      } else {
        _loading = true;
        _error = null;
      }
    });
    try {
      final cursor = append ? _cursor : null;
      final PaginatedResponse<Listing> page = switch (_tab) {
        MarketplaceTab.browse => await widget.repository.browse(
          token: token,
          query: _search.text,
          category: _category,
          cursor: cursor,
        ),
        MarketplaceTab.mine => await widget.repository.mine(
          token,
          cursor: cursor,
        ),
        MarketplaceTab.favorites => await widget.repository.favorites(
          token,
          cursor: cursor,
        ),
      };
      if (!mounted) return;
      setState(() {
        if (!append) _items.clear();
        _items.addAll(page.data);
        _cursor = page.nextCursor;
      });
    } catch (e) {
      if (mounted) setState(() => _error = e);
    } finally {
      if (mounted) {
        setState(() {
          _loading = false;
          _loadingMore = false;
        });
      }
    }
  }

  Future<void> _openDetail(Listing listing) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ListingDetailPage(
          repository: widget.repository,
          accessToken: _token!,
          listing: listing,
          currentUserId: _currentUserId,
          categories: _categories,
        ),
      ),
    );
    if (mounted) _load();
  }

  Future<void> _openModeration() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ModerationReportsPage(
          repository: widget.repository,
          accessToken: _token!,
          currentUserId: _currentUserId,
          categories: _categories,
        ),
      ),
    );
    if (mounted) _load();
  }

  Future<void> _openCreate() async {
    final created = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => CreateListingPage(
          repository: widget.repository,
          accessToken: _token!,
          categories: _categories,
        ),
      ),
    );
    if (created == true && mounted) {
      setState(() => _tab = MarketplaceTab.mine);
      _load();
    }
  }

  @override
  Widget build(BuildContext context) {
    final loggedIn = _token != null && _token!.isNotEmpty;
    return Scaffold(
      appBar: AppBar(
        backgroundColor: Colors.black,
        title: const Text(
          'Pasar',
          style: TextStyle(fontWeight: FontWeight.w800),
        ),
        actions: [
          if (loggedIn && _isModerator)
            IconButton(
              tooltip: 'Moderasi laporan',
              onPressed: _openModeration,
              icon: const Icon(Icons.admin_panel_settings_outlined),
            ),
          const DmBadgeButton(),
        ],
      ),
      floatingActionButton: loggedIn
          ? FloatingActionButton.extended(
              onPressed: _openCreate,
              icon: const Icon(Icons.add_rounded),
              label: const Text('Jual'),
            )
          : null,
      body: !loggedIn
          ? const Center(child: Text('Masuk dulu untuk melihat pasar.'))
          : Column(
              children: [
                _buildTabs(),
                if (_tab == MarketplaceTab.browse) ...[
                  _buildSearch(),
                  _buildCategories(),
                ],
                Expanded(child: _buildBody()),
              ],
            ),
    );
  }

  Widget _buildTabs() => Padding(
    padding: const EdgeInsets.fromLTRB(12, 4, 12, 0),
    child: SegmentedButton<MarketplaceTab>(
      showSelectedIcon: false,
      segments: const [
        ButtonSegment(value: MarketplaceTab.browse, label: Text('Jelajah')),
        ButtonSegment(value: MarketplaceTab.mine, label: Text('Jualan saya')),
        ButtonSegment(value: MarketplaceTab.favorites, label: Text('Favorit')),
      ],
      selected: {_tab},
      onSelectionChanged: (s) {
        setState(() => _tab = s.first);
        _load();
      },
    ),
  );

  Widget _buildSearch() => Padding(
    padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
    child: TextField(
      controller: _search,
      textInputAction: TextInputAction.search,
      onSubmitted: (_) => _load(),
      decoration: InputDecoration(
        hintText: 'Cari barang...',
        prefixIcon: const Icon(Icons.search_rounded),
        suffixIcon: _search.text.isEmpty
            ? null
            : IconButton(
                icon: const Icon(Icons.close_rounded),
                onPressed: () {
                  _search.clear();
                  _load();
                },
              ),
        isDense: true,
      ),
      onChanged: (_) => setState(() {}),
    ),
  );

  Widget _buildCategories() => SizedBox(
    height: 48,
    child: ListView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      children: [
        Padding(
          padding: const EdgeInsets.only(right: 8),
          child: ChoiceChip(
            label: const Text('Semua'),
            selected: _category == null,
            onSelected: (_) {
              setState(() => _category = null);
              _load();
            },
          ),
        ),
        for (final c in _categories)
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: ChoiceChip(
              label: Text(c.name),
              selected: _category == c.slug,
              onSelected: (_) {
                setState(() => _category = c.slug);
                _load();
              },
            ),
          ),
      ],
    ),
  );

  Widget _buildBody() {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('$_error', textAlign: TextAlign.center),
              const SizedBox(height: 12),
              FilledButton(onPressed: _load, child: const Text('Coba lagi')),
            ],
          ),
        ),
      );
    }
    if (_items.isEmpty) {
      return const Center(
        child: Text('Belum ada barang.', style: TextStyle(color: Colors.white54)),
      );
    }
    return RefreshIndicator(
      onRefresh: _load,
      child: GridView.builder(
        controller: _scroll,
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 90),
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 2,
          mainAxisSpacing: 12,
          crossAxisSpacing: 12,
          childAspectRatio: 0.72,
        ),
        itemCount: _items.length + (_loadingMore ? 1 : 0),
        itemBuilder: (context, i) {
          if (i >= _items.length) {
            return const Center(child: CircularProgressIndicator());
          }
          return _ListingCard(
            listing: _items[i],
            onTap: () => _openDetail(_items[i]),
          );
        },
      ),
    );
  }
}

class _ListingCard extends StatelessWidget {
  const _ListingCard({required this.listing, required this.onTap});

  final Listing listing;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final cover = listing.coverUrl;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        decoration: BoxDecoration(
          color: const Color(0xFF121212),
          borderRadius: BorderRadius.circular(14),
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Stack(
                fit: StackFit.expand,
                children: [
                  cover == null
                      ? const ColoredBox(
                          color: Color(0xFF1F1F1F),
                          child: Icon(
                            Icons.image_outlined,
                            color: Colors.white24,
                            size: 40,
                          ),
                        )
                      : Image.network(
                          cover,
                          fit: BoxFit.cover,
                          errorBuilder: (_, _, _) => const ColoredBox(
                            color: Color(0xFF1F1F1F),
                            child: Icon(
                              Icons.broken_image_outlined,
                              color: Colors.white24,
                            ),
                          ),
                        ),
                  if (listing.status == 'sold')
                    const Positioned(
                      top: 8,
                      left: 8,
                      child: Chip(
                        label: Text('TERJUAL'),
                        visualDensity: VisualDensity.compact,
                      ),
                    ),
                  if (listing.isFavorite)
                    const Positioned(
                      top: 8,
                      right: 8,
                      child: Icon(Icons.favorite, color: Color(0xFFFF3B5C)),
                    ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    listing.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    formatRupiah(listing.priceIdr),
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.primary,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    listing.city,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Colors.white54, fontSize: 12),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
