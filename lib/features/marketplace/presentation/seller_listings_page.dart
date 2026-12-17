import 'package:flutter/material.dart';

import '../data/marketplace_repository.dart';
import '../models/listing.dart';
import 'listing_detail_page.dart';

class SellerListingsPage extends StatefulWidget {
  const SellerListingsPage({
    required this.repository,
    required this.accessToken,
    required this.sellerUserId,
    required this.sellerLabel,
    this.currentUserId,
    this.categories = const [],
    super.key,
  });

  final MarketplaceRepository repository;
  final String accessToken;
  final String sellerUserId;
  final String sellerLabel;
  final String? currentUserId;
  final List<MarketplaceCategory> categories;

  @override
  State<SellerListingsPage> createState() => _SellerListingsPageState();
}

class _SellerListingsPageState extends State<SellerListingsPage> {
  final _items = <Listing>[];
  final _scroll = ScrollController();
  String? _cursor;
  Object? _error;
  bool _loading = true;
  bool _loadingMore = false;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(() {
      if (_scroll.position.pixels > _scroll.position.maxScrollExtent - 300 &&
          _cursor != null &&
          !_loading &&
          !_loadingMore) {
        _load(append: true);
      }
    });
    _load();
  }

  @override
  void dispose() {
    _scroll.dispose();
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
      final page = await widget.repository.sellerListings(
        widget.accessToken,
        widget.sellerUserId,
        cursor: append ? _cursor : null,
      );
      if (!mounted) return;
      setState(() {
        if (!append) _items.clear();
        _items.addAll(page.data);
        _cursor = page.nextCursor;
        _loading = false;
        _loadingMore = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e;
        _loading = false;
        _loadingMore = false;
      });
    }
  }

  Future<void> _openDetail(Listing listing) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ListingDetailPage(
          repository: widget.repository,
          accessToken: widget.accessToken,
          listing: listing,
          currentUserId: widget.currentUserId,
          categories: widget.categories,
        ),
      ),
    );
    if (mounted) _load();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: Colors.black,
        title: Text('Iklan ${widget.sellerLabel}'),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null && _items.isEmpty
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text('$_error', textAlign: TextAlign.center),
                    const SizedBox(height: 12),
                    FilledButton(
                      onPressed: _load,
                      child: const Text('Coba lagi'),
                    ),
                  ],
                ),
              ),
            )
          : _items.isEmpty
          ? const Center(
              child: Text(
                'Penjual belum memiliki iklan aktif lainnya.',
                style: TextStyle(color: Colors.white60),
              ),
            )
          : RefreshIndicator(
              onRefresh: _load,
              child: GridView.builder(
                controller: _scroll,
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.all(12),
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 2,
                  mainAxisSpacing: 12,
                  crossAxisSpacing: 12,
                  childAspectRatio: 0.72,
                ),
                itemCount: _items.length + (_loadingMore ? 1 : 0),
                itemBuilder: (context, index) {
                  if (index >= _items.length) {
                    return const Center(child: CircularProgressIndicator());
                  }
                  final item = _items[index];
                  final cover = item.coverUrl;
                  return InkWell(
                    onTap: () => _openDetail(item),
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
                            child: cover == null
                                ? const ColoredBox(
                                    color: Color(0xFF1F1F1F),
                                    child: Center(
                                      child: Icon(
                                        Icons.image_outlined,
                                        color: Colors.white24,
                                        size: 40,
                                      ),
                                    ),
                                  )
                                : Image.network(
                                    cover,
                                    fit: BoxFit.cover,
                                    width: double.infinity,
                                    errorBuilder: (_, _, _) => const ColoredBox(
                                      color: Color(0xFF1F1F1F),
                                      child: Center(
                                        child: Icon(
                                          Icons.broken_image_outlined,
                                          color: Colors.white24,
                                        ),
                                      ),
                                    ),
                                  ),
                          ),
                          Padding(
                            padding: const EdgeInsets.all(10),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  item.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  formatRupiah(item.priceIdr),
                                  style: TextStyle(
                                    color: Theme.of(
                                      context,
                                    ).colorScheme.primary,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  item.city,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: Colors.white54,
                                    fontSize: 12,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
    );
  }
}
