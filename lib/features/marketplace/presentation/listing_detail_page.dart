import 'package:flutter/material.dart';

import '../../dm/presentation/dm_chat_page.dart';
import '../../feed/models/video.dart';
import '../data/marketplace_repository.dart';
import '../models/listing.dart';
import 'edit_listing_page.dart';
import 'seller_listings_page.dart';

class ListingDetailPage extends StatefulWidget {
  const ListingDetailPage({
    required this.repository,
    required this.accessToken,
    required this.listing,
    this.currentUserId,
    this.categories = const [],
    super.key,
  });

  final MarketplaceRepository repository;
  final String accessToken;
  final Listing listing;
  final String? currentUserId;
  final List<MarketplaceCategory> categories;

  @override
  State<ListingDetailPage> createState() => _ListingDetailPageState();
}

class _ListingDetailPageState extends State<ListingDetailPage> {
  late Listing _listing = widget.listing;
  bool _busy = false;

  bool get _isOwner =>
      widget.currentUserId != null &&
      widget.currentUserId!.isNotEmpty &&
      widget.currentUserId == _listing.sellerId;

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  void _toast(String msg) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));

  Future<void> _refresh() async {
    try {
      final l = await widget.repository.detail(
        widget.accessToken,
        _listing.id,
      );
      if (mounted) setState(() => _listing = l);
    } catch (_) {}
  }

  Future<void> _run(Future<void> Function() action, String okMsg) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await action();
      if (mounted) _toast(okMsg);
    } catch (e) {
      if (mounted) _toast('$e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _toggleFavorite() async {
    final next = !_listing.isFavorite;
    await _run(() async {
      await widget.repository.setFavorite(
        widget.accessToken,
        _listing.id,
        next,
      );
      setState(() => _listing = _listing.copyWith(isFavorite: next));
    }, next ? 'Disimpan ke favorit' : 'Dihapus dari favorit');
  }

  Future<void> _setStatus(String status) => _run(() async {
    await widget.repository.setStatus(widget.accessToken, _listing.id, status);
    setState(() => _listing = _listing.copyWith(status: status));
  }, 'Status diperbarui');

  Future<void> _archive() async {
    await _run(
      () => widget.repository.archive(widget.accessToken, _listing.id),
      'Iklan diarsipkan',
    );
    if (mounted) Navigator.of(context).pop();
  }

  Future<void> _openEdit() async {
    final updated = await Navigator.of(context).push<Listing>(
      MaterialPageRoute(
        builder: (_) => EditListingPage(
          repository: widget.repository,
          accessToken: widget.accessToken,
          listing: _listing,
          categories: widget.categories,
        ),
      ),
    );
    if (updated != null && mounted) {
      setState(() => _listing = updated);
    }
    await _refresh();
  }

  void _openSellerListings() {
    if (_listing.sellerId.isEmpty) return;
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => SellerListingsPage(
          repository: widget.repository,
          accessToken: widget.accessToken,
          sellerUserId: _listing.sellerId,
          sellerLabel: _listing.sellerLabel,
          currentUserId: widget.currentUserId,
          categories: widget.categories,
        ),
      ),
    );
  }

  Future<void> _revokeContact() async {
    String? buyerId;
    if (_isOwner) {
      final ctrl = TextEditingController();
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Cabut izin kontak pembeli'),
          content: TextField(
            controller: ctrl,
            decoration: const InputDecoration(
              labelText: 'User ID pembeli (UUID)',
              hintText: 'Masukkan ID pembeli...',
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Batal'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Cabut izin'),
            ),
          ],
        ),
      );
      buyerId = ctrl.text.trim();
      ctrl.dispose();
      if (ok != true || buyerId.isEmpty) return;
    } else {
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Cabut izin kontak?'),
          content: const Text(
            'Izin DM untuk iklan ini akan dicabut dan riwayat izin kontak dibersihkan.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Batal'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Cabut izin'),
            ),
          ],
        ),
      );
      if (ok != true) return;
    }
    if (!mounted) return;
    await _run(() async {
      final revoked = await widget.repository.revokeContact(
        widget.accessToken,
        _listing.id,
        buyerId: buyerId,
      );
      if (!revoked && mounted) {
        _toast('Tidak ada izin kontak aktif untuk dicabut.');
      }
    }, 'Izin kontak dicabut');
  }

  Future<void> _contact() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await widget.repository.contactSeller(widget.accessToken, _listing.id);
      if (!mounted) return;
      await Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => DmChatPage(
            startChat: true,
            peerUserId: _listing.sellerId,
            peerHint: UserSummary(
              id: _listing.sellerId,
              username: _listing.sellerUsername,
              displayName: _listing.sellerName,
              isPrivate: false,
            ),
            listingId: _listing.id,
            listingTitle: _listing.title,
          ),
        ),
      );
    } catch (e) {
      if (mounted) _toast('$e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _report() async {
    const reasons = {
      'scam': 'Penipuan',
      'prohibited': 'Barang terlarang',
      'misleading': 'Menyesatkan',
      'other': 'Lainnya',
    };
    final reason = await showModalBottomSheet<String>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final e in reasons.entries)
              ListTile(
                title: Text(e.value),
                onTap: () => Navigator.pop(ctx, e.key),
              ),
          ],
        ),
      ),
    );
    if (reason == null) return;
    await _run(
      () => widget.repository.report(widget.accessToken, _listing.id, reason),
      'Laporan terkirim',
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = _listing;
    return Scaffold(
      appBar: AppBar(
        backgroundColor: Colors.black,
        actions: [
          IconButton(
            onPressed: _busy ? null : _toggleFavorite,
            icon: Icon(
              l.isFavorite ? Icons.favorite : Icons.favorite_border,
              color: l.isFavorite ? const Color(0xFFFF3B5C) : null,
            ),
          ),
          PopupMenuButton<String>(
            onSelected: (v) {
              switch (v) {
                case 'edit':
                  _openEdit();
                case 'report':
                  _report();
                case 'revoke_contact':
                  _revokeContact();
                case 'sold':
                  _setStatus('sold');
                case 'active':
                  _setStatus('active');
                case 'archive':
                  _archive();
              }
            },
            itemBuilder: (_) => [
              if (_isOwner) ...[
                const PopupMenuItem(
                  value: 'edit',
                  child: Text('Edit iklan & foto'),
                ),
                if (l.status == 'active')
                  const PopupMenuItem(
                    value: 'sold',
                    child: Text('Tandai terjual'),
                  ),
                if (l.status != 'active')
                  const PopupMenuItem(
                    value: 'active',
                    child: Text('Aktifkan lagi'),
                  ),
                const PopupMenuItem(
                  value: 'revoke_contact',
                  child: Text('Cabut izin kontak pembeli'),
                ),
                const PopupMenuItem(value: 'archive', child: Text('Arsipkan')),
              ] else ...[
                const PopupMenuItem(
                  value: 'revoke_contact',
                  child: Text('Cabut izin kontak'),
                ),
                const PopupMenuItem(value: 'report', child: Text('Laporkan')),
              ],
            ],
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 100),
        children: [
          if (l.images.isEmpty)
            const AspectRatio(
              aspectRatio: 1,
              child: ColoredBox(
                color: Color(0xFF1F1F1F),
                child: Icon(Icons.image_outlined, size: 56, color: Colors.white24),
              ),
            )
          else
            AspectRatio(
              aspectRatio: 1,
              child: PageView(
                children: [
                  for (final img in l.images)
                    Image.network(
                      img.url,
                      fit: BoxFit.cover,
                      errorBuilder: (_, _, _) => const ColoredBox(
                        color: Color(0xFF1F1F1F),
                        child: Icon(
                          Icons.broken_image_outlined,
                          size: 56,
                          color: Colors.white24,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  formatRupiah(l.priceIdr),
                  style: TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.w800,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  l.title,
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  children: [
                    Chip(label: Text(l.categoryName)),
                    Chip(label: Text(l.conditionLabel)),
                    if (l.status == 'sold') const Chip(label: Text('Terjual')),
                    if (l.status == 'archived')
                      const Chip(label: Text('Diarsipkan')),
                  ],
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    const Icon(Icons.place_outlined, size: 18),
                    const SizedBox(width: 4),
                    Text(l.city),
                  ],
                ),
                const Divider(height: 32),
                const Text(
                  'Deskripsi',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 6),
                Text(l.description),
                const Divider(height: 32),
                InkWell(
                  onTap: _openSellerListings,
                  borderRadius: BorderRadius.circular(12),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Row(
                      children: [
                        const CircleAvatar(child: Icon(Icons.person)),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                l.sellerLabel,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const Text(
                                'Lihat semua iklan penjual',
                                style: TextStyle(
                                  color: Color(0xFFC6F432),
                                  fontSize: 12,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const Icon(Icons.chevron_right_rounded),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
      bottomNavigationBar: _isOwner
          ? SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: FilledButton.icon(
                  onPressed: _busy ? null : _openEdit,
                  icon: const Icon(Icons.edit_outlined),
                  label: const Text('Edit iklan & foto'),
                ),
              ),
            )
          : (l.status == 'active'
                ? SafeArea(
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: FilledButton.icon(
                        onPressed: _busy ? null : _contact,
                        icon: const Icon(Icons.chat_bubble_outline_rounded),
                        label: const Text('Hubungi penjual'),
                      ),
                    ),
                  )
                : null),
    );
  }
}
