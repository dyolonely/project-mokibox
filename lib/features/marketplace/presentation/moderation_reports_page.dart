import 'package:flutter/material.dart';

import '../../../core/network/api_error.dart';
import '../data/marketplace_repository.dart';
import '../models/listing.dart';
import 'listing_detail_page.dart';

class ModerationReportsPage extends StatefulWidget {
  const ModerationReportsPage({
    required this.repository,
    required this.accessToken,
    this.currentUserId,
    this.categories = const [],
    super.key,
  });

  final MarketplaceRepository repository;
  final String accessToken;
  final String? currentUserId;
  final List<MarketplaceCategory> categories;

  @override
  State<ModerationReportsPage> createState() => _ModerationReportsPageState();
}

class _ModerationReportsPageState extends State<ModerationReportsPage> {
  final _reports = <ListingModerationReport>[];
  final _scroll = ScrollController();
  String? _statusFilter = 'open';
  String? _cursor;
  Object? _error;
  bool _loading = true;
  bool _loadingMore = false;
  bool _forbidden = false;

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
        _forbidden = false;
      }
    });
    try {
      final page = await widget.repository.listModerationReports(
        token: widget.accessToken,
        status: _statusFilter,
        cursor: append ? _cursor : null,
      );
      if (!mounted) return;
      setState(() {
        if (!append) _reports.clear();
        _reports.addAll(page.data);
        _cursor = page.nextCursor;
        _loading = false;
        _loadingMore = false;
      });
    } on ApiError catch (e) {
      if (!mounted) return;
      setState(() {
        _forbidden = e.statusCode == 403;
        _error = e;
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

  Future<void> _openListing(String listingId) async {
    try {
      final listing = await widget.repository.detail(
        widget.accessToken,
        listingId,
      );
      if (!mounted) return;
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
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Iklan tidak dapat dibuka: $e')),
      );
    }
  }

  Future<void> _review(
    ListingModerationReport report,
    String resolution,
  ) async {
    final noteController = TextEditingController();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(
          resolution == 'resolved'
              ? 'Tindak laporan ini?'
              : 'Tolak laporan ini?',
        ),
        content: TextField(
          controller: noteController,
          maxLength: 1000,
          maxLines: 3,
          decoration: const InputDecoration(
            labelText: 'Catatan moderasi (opsional)',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(resolution == 'resolved' ? 'Selesaikan' : 'Tolak'),
          ),
        ],
      ),
    );
    final note = noteController.text.trim();
    noteController.dispose();
    if (confirmed != true || !mounted) return;

    try {
      final updated = await widget.repository.reviewModerationReport(
        token: widget.accessToken,
        reportId: report.id,
        resolution: resolution,
        note: note.isEmpty ? null : note,
      );
      if (!mounted) return;
      setState(() {
        final idx = _reports.indexWhere((r) => r.id == report.id);
        if (idx >= 0) {
          if (_statusFilter != null && _statusFilter != updated.status) {
            _reports.removeAt(idx);
          } else {
            _reports[idx] = updated;
          }
        }
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            resolution == 'resolved'
                ? 'Laporan ditandai selesai'
                : 'Laporan ditolak',
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Gagal memproses laporan: $e')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: Colors.black,
        title: const Text('Moderasi Laporan Pasar'),
      ),
      body: Column(
        children: [
          SizedBox(
            height: 48,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              children: [
                for (final entry in const {
                  'open': 'Terbuka',
                  'resolved': 'Selesai',
                  'dismissed': 'Ditolak',
                  '': 'Semua',
                }.entries)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text(entry.value),
                      selected: (_statusFilter ?? '') == entry.key,
                      onSelected: (_) {
                        setState(
                          () => _statusFilter = entry.key.isEmpty
                              ? null
                              : entry.key,
                        );
                        _load();
                      },
                    ),
                  ),
              ],
            ),
          ),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _forbidden
                ? const Center(
                    child: Padding(
                      padding: EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.shield_outlined,
                            size: 48,
                            color: Colors.white38,
                          ),
                          SizedBox(height: 12),
                          Text(
                            'Halaman ini khusus moderator marketplace.',
                            textAlign: TextAlign.center,
                            style: TextStyle(color: Colors.white70),
                          ),
                        ],
                      ),
                    ),
                  )
                : _error != null && _reports.isEmpty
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
                : _reports.isEmpty
                ? const Center(
                    child: Text(
                      'Tidak ada laporan untuk filter ini.',
                      style: TextStyle(color: Colors.white60),
                    ),
                  )
                : RefreshIndicator(
                    onRefresh: _load,
                    child: ListView.separated(
                      controller: _scroll,
                      padding: const EdgeInsets.all(12),
                      itemCount: _reports.length + (_loadingMore ? 1 : 0),
                      separatorBuilder: (_, _) => const SizedBox(height: 10),
                      itemBuilder: (context, index) {
                        if (index >= _reports.length) {
                          return const Center(
                            child: CircularProgressIndicator(),
                          );
                        }
                        final r = _reports[index];
                        return Card(
                          color: const Color(0xFF151515),
                          child: Padding(
                            padding: const EdgeInsets.all(14),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Chip(
                                      label: Text(r.reasonLabel),
                                      visualDensity: VisualDensity.compact,
                                    ),
                                    const SizedBox(width: 8),
                                    Chip(
                                      label: Text(r.status.toUpperCase()),
                                      visualDensity: VisualDensity.compact,
                                    ),
                                    const Spacer(),
                                    TextButton(
                                      onPressed: () => _openListing(r.listingId),
                                      child: const Text('Lihat iklan'),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  r.listingTitle?.isNotEmpty == true
                                      ? r.listingTitle!
                                      : 'Listing ${r.listingId}',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                    fontSize: 15,
                                  ),
                                ),
                                if (r.reporterUsername?.isNotEmpty == true)
                                  Text(
                                    'Pelapor: @${r.reporterUsername}',
                                    style: const TextStyle(
                                      color: Colors.white60,
                                      fontSize: 12,
                                    ),
                                  ),
                                if (r.details?.isNotEmpty == true) ...[
                                  const SizedBox(height: 6),
                                  Text(
                                    r.details!,
                                    style: const TextStyle(color: Colors.white70),
                                  ),
                                ],
                                if (r.reviewNote?.isNotEmpty == true) ...[
                                  const SizedBox(height: 6),
                                  Text(
                                    'Catatan: ${r.reviewNote}',
                                    style: const TextStyle(
                                      color: Color(0xFFC6F432),
                                      fontSize: 12,
                                    ),
                                  ),
                                ],
                                if (r.status == 'open') ...[
                                  const SizedBox(height: 12),
                                  Row(
                                    children: [
                                      Expanded(
                                        child: OutlinedButton(
                                          onPressed: () =>
                                              _review(r, 'dismissed'),
                                          child: const Text('Tolak'),
                                        ),
                                      ),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: FilledButton(
                                          onPressed: () =>
                                              _review(r, 'resolved'),
                                          child: const Text('Selesaikan'),
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}
