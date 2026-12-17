import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../data/marketplace_repository.dart';
import '../models/listing.dart';

class EditListingPage extends StatefulWidget {
  const EditListingPage({
    required this.repository,
    required this.accessToken,
    required this.listing,
    required this.categories,
    super.key,
  });

  final MarketplaceRepository repository;
  final String accessToken;
  final Listing listing;
  final List<MarketplaceCategory> categories;

  @override
  State<EditListingPage> createState() => _EditListingPageState();
}

class _EditListingPageState extends State<EditListingPage> {
  static const _fallbackCategories = [
    MarketplaceCategory(slug: 'electronics', name: 'Elektronik'),
    MarketplaceCategory(slug: 'vehicles', name: 'Kendaraan'),
    MarketplaceCategory(slug: 'home_living', name: 'Rumah & Living'),
    MarketplaceCategory(slug: 'fashion', name: 'Fashion'),
    MarketplaceCategory(slug: 'sports_hobbies', name: 'Olahraga & Hobi'),
    MarketplaceCategory(slug: 'baby_kids', name: 'Bayi & Anak'),
    MarketplaceCategory(slug: 'books_media', name: 'Buku & Media'),
    MarketplaceCategory(slug: 'other', name: 'Lainnya'),
  ];
  static const _conditions = {
    'new': 'Baru',
    'like_new': 'Seperti baru',
    'good': 'Bagus',
    'fair': 'Layak pakai',
  };

  final _formKey = GlobalKey<FormState>();
  final _picker = ImagePicker();
  late Listing _listing = widget.listing;
  late final _title = TextEditingController(text: widget.listing.title);
  late final _desc = TextEditingController(text: widget.listing.description);
  late final _price = TextEditingController(
    text: widget.listing.priceIdr.toString(),
  );
  late final _city = TextEditingController(text: widget.listing.city);
  late String _category = widget.listing.categorySlug;
  late String _condition = widget.listing.condition;
  bool _saving = false;
  bool _photoBusy = false;

  List<MarketplaceCategory> get _cats {
    final base = widget.categories.isEmpty
        ? _fallbackCategories
        : widget.categories;
    if (base.any((c) => c.slug == _category)) return base;
    return [
      MarketplaceCategory(
        slug: _category,
        name: widget.listing.categoryName.isEmpty
            ? _category
            : widget.listing.categoryName,
      ),
      ...base,
    ];
  }

  @override
  void dispose() {
    _title.dispose();
    _desc.dispose();
    _price.dispose();
    _city.dispose();
    super.dispose();
  }

  void _toast(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  Future<void> _addPhotos() async {
    if (_photoBusy || _listing.images.length >= 5) return;
    final remaining = 5 - _listing.images.length;
    final files = await _picker.pickMultiImage(limit: remaining);
    if (files.isEmpty || !mounted) return;

    setState(() => _photoBusy = true);
    var added = 0;
    try {
      for (final file in files.take(remaining)) {
        final image = await widget.repository.uploadImage(
          token: widget.accessToken,
          listingId: _listing.id,
          file: file,
        );
        added++;
        if (mounted) {
          setState(() {
            _listing = _listing.copyWith(
              images: [..._listing.images, image],
            );
          });
        }
      }
      if (added > 0) _toast('$added foto berhasil ditambahkan');
    } catch (e) {
      _toast('Gagal mengunggah foto: $e');
    } finally {
      if (mounted) setState(() => _photoBusy = false);
    }
  }

  Future<void> _setCover(ListingImage img) async {
    if (_photoBusy || img.isCover) return;
    setState(() => _photoBusy = true);
    try {
      await widget.repository.setCoverImage(
        token: widget.accessToken,
        listingId: _listing.id,
        imageId: img.id,
      );
      if (!mounted) return;
      setState(() {
        _listing = _listing.copyWith(
          images: [
            for (final item in _listing.images)
              item.copyWith(isCover: item.id == img.id),
          ],
        );
      });
      _toast('Foto sampul diperbarui');
    } catch (e) {
      _toast('Gagal memilih sampul: $e');
    } finally {
      if (mounted) setState(() => _photoBusy = false);
    }
  }

  Future<void> _deletePhoto(ListingImage img) async {
    if (_photoBusy) return;
    setState(() => _photoBusy = true);
    try {
      await widget.repository.deleteImage(
        token: widget.accessToken,
        listingId: _listing.id,
        imageId: img.id,
      );
      if (!mounted) return;
      final remaining = _listing.images.where((e) => e.id != img.id).toList();
      setState(() => _listing = _listing.copyWith(images: remaining));
      _toast('Foto dihapus');
    } catch (e) {
      _toast('Gagal menghapus foto: $e');
    } finally {
      if (mounted) setState(() => _photoBusy = false);
    }
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate() || _saving) return;
    setState(() => _saving = true);
    try {
      final updated = await widget.repository.updateListing(
        token: widget.accessToken,
        id: _listing.id,
        category: _category,
        title: _title.text.trim(),
        description: _desc.text.trim(),
        priceIdr: int.parse(_price.text.replaceAll(RegExp(r'\D'), '')),
        city: _city.text.trim(),
        condition: _condition,
      );
      if (!mounted) return;
      Navigator.of(context).pop(updated);
    } catch (e) {
      _toast('Gagal menyimpan perubahan: $e');
      if (mounted) setState(() => _saving = false);
    }
  }

  String? _required(String? v) =>
      (v == null || v.trim().isEmpty) ? 'Wajib diisi' : null;

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) {
          Navigator.of(context).pop(_listing);
        }
      },
      child: Scaffold(
        appBar: AppBar(
          backgroundColor: Colors.black,
          title: const Text('Edit iklan'),
        ),
        body: Form(
          key: _formKey,
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Foto Iklan (maks. 5)',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                  if (_photoBusy)
                    const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              SizedBox(
                height: 120,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  children: [
                    InkWell(
                      onTap: (_photoBusy || _listing.images.length >= 5)
                          ? null
                          : _addPhotos,
                      child: Container(
                        width: 100,
                        decoration: BoxDecoration(
                          color: const Color(0xFF1A1A1A),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: Colors.white12),
                        ),
                        child: const Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(Icons.add_a_photo_outlined),
                            SizedBox(height: 4),
                            Text('Tambah', style: TextStyle(fontSize: 12)),
                          ],
                        ),
                      ),
                    ),
                    for (final img in _listing.images)
                      Padding(
                        padding: const EdgeInsets.only(left: 10),
                        child: SizedBox(
                          width: 110,
                          child: Column(
                            children: [
                              Expanded(
                                child: Stack(
                                  fit: StackFit.expand,
                                  children: [
                                    ClipRRect(
                                      borderRadius: BorderRadius.circular(10),
                                      child: Image.network(
                                        img.url,
                                        fit: BoxFit.cover,
                                        errorBuilder: (_, _, _) =>
                                            const ColoredBox(
                                              color: Color(0xFF1F1F1F),
                                              child: Icon(Icons.broken_image),
                                            ),
                                      ),
                                    ),
                                    if (img.isCover)
                                      Positioned(
                                        left: 4,
                                        top: 4,
                                        child: Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 6,
                                            vertical: 2,
                                          ),
                                          decoration: BoxDecoration(
                                            color: const Color(0xFFC6F432),
                                            borderRadius: BorderRadius.circular(
                                              6,
                                            ),
                                          ),
                                          child: const Text(
                                            'Sampul',
                                            style: TextStyle(
                                              color: Colors.black,
                                              fontSize: 10,
                                              fontWeight: FontWeight.w800,
                                            ),
                                          ),
                                        ),
                                      ),
                                    Positioned(
                                      top: 2,
                                      right: 2,
                                      child: GestureDetector(
                                        onTap: _photoBusy
                                            ? null
                                            : () => _deletePhoto(img),
                                        child: const CircleAvatar(
                                          radius: 12,
                                          backgroundColor: Colors.black87,
                                          child: Icon(
                                            Icons.delete_outline,
                                            size: 14,
                                            color: Colors.redAccent,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(height: 4),
                              SizedBox(
                                height: 24,
                                child: TextButton(
                                  onPressed: (_photoBusy || img.isCover)
                                      ? null
                                      : () => _setCover(img),
                                  style: TextButton.styleFrom(
                                    padding: EdgeInsets.zero,
                                    minimumSize: Size.zero,
                                  ),
                                  child: Text(
                                    img.isCover ? 'Sampul aktif' : 'Jadi sampul',
                                    style: const TextStyle(fontSize: 11),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _title,
                maxLength: 120,
                decoration: const InputDecoration(labelText: 'Judul'),
                validator: _required,
              ),
              const SizedBox(height: 8),
              DropdownButtonFormField<String>(
                initialValue: _category,
                decoration: const InputDecoration(labelText: 'Kategori'),
                items: [
                  for (final c in _cats)
                    DropdownMenuItem(value: c.slug, child: Text(c.name)),
                ],
                onChanged: (v) {
                  if (v != null) setState(() => _category = v);
                },
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _price,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'Harga',
                  prefixText: 'Rp ',
                ),
                validator: (v) {
                  final n = int.tryParse(
                    (v ?? '').replaceAll(RegExp(r'\D'), ''),
                  );
                  return (n == null || n < 1) ? 'Harga tidak valid' : null;
                },
              ),
              const SizedBox(height: 16),
              DropdownButtonFormField<String>(
                initialValue: _condition,
                decoration: const InputDecoration(labelText: 'Kondisi'),
                items: [
                  for (final e in _conditions.entries)
                    DropdownMenuItem(value: e.key, child: Text(e.value)),
                ],
                onChanged: (v) => setState(() => _condition = v ?? 'good'),
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _city,
                maxLength: 100,
                decoration: const InputDecoration(labelText: 'Kota'),
                validator: _required,
              ),
              const SizedBox(height: 8),
              TextFormField(
                controller: _desc,
                maxLength: 5000,
                minLines: 4,
                maxLines: 8,
                decoration: const InputDecoration(labelText: 'Deskripsi'),
                validator: _required,
              ),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: _saving ? null : _submit,
                child: _saving
                    ? const SizedBox(
                        height: 20,
                        width: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Text('Simpan perubahan'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
