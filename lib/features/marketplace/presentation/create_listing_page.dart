import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../data/marketplace_repository.dart';
import '../models/listing.dart';

class CreateListingPage extends StatefulWidget {
  const CreateListingPage({
    required this.repository,
    required this.accessToken,
    required this.categories,
    super.key,
  });

  final MarketplaceRepository repository;
  final String accessToken;
  final List<MarketplaceCategory> categories;

  @override
  State<CreateListingPage> createState() => _CreateListingPageState();
}

class _CreateListingPageState extends State<CreateListingPage> {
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
  final _title = TextEditingController();
  final _desc = TextEditingController();
  final _price = TextEditingController();
  final _city = TextEditingController();
  final _picker = ImagePicker();
  final _photos = <XFile>[];
  String? _category;
  String _condition = 'good';
  bool _saving = false;

  List<MarketplaceCategory> get _cats =>
      widget.categories.isEmpty ? _fallbackCategories : widget.categories;

  @override
  void dispose() {
    _title.dispose();
    _desc.dispose();
    _price.dispose();
    _city.dispose();
    super.dispose();
  }

  Future<void> _pickPhotos() async {
    final files = await _picker.pickMultiImage(limit: 5);
    if (files.isEmpty) return;
    setState(() {
      _photos
        ..addAll(files)
        ..removeRange(_photos.length > 5 ? 5 : _photos.length, _photos.length);
    });
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate() || _saving) return;
    setState(() => _saving = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      final listing = await widget.repository.create(
        token: widget.accessToken,
        category: _category!,
        title: _title.text.trim(),
        description: _desc.text.trim(),
        priceIdr: int.parse(_price.text.replaceAll(RegExp(r'\D'), '')),
        city: _city.text.trim(),
        condition: _condition,
      );
      var failed = 0;
      for (final photo in _photos) {
        try {
          await widget.repository.uploadImage(
            token: widget.accessToken,
            listingId: listing.id,
            file: photo,
          );
        } catch (_) {
          failed++;
        }
      }
      if (failed > 0) {
        messenger.showSnackBar(
          SnackBar(content: Text('$failed foto gagal diunggah.')),
        );
      }
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text('$e')));
      if (mounted) setState(() => _saving = false);
    }
  }

  String? _required(String? v) =>
      (v == null || v.trim().isEmpty) ? 'Wajib diisi' : null;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      backgroundColor: Colors.black,
      title: const Text('Jual barang'),
    ),
    body: Form(
      key: _formKey,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          SizedBox(
            height: 96,
            child: ListView(
              scrollDirection: Axis.horizontal,
              children: [
                InkWell(
                  onTap: _photos.length >= 5 ? null : _pickPhotos,
                  child: Container(
                    width: 96,
                    decoration: BoxDecoration(
                      color: const Color(0xFF1A1A1A),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.add_a_photo_outlined),
                        SizedBox(height: 4),
                        Text('Foto', style: TextStyle(fontSize: 12)),
                      ],
                    ),
                  ),
                ),
                for (final p in _photos)
                  Padding(
                    padding: const EdgeInsets.only(left: 8),
                    child: Stack(
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(12),
                          child: FutureBuilder<Uint8List>(
                            future: p.readAsBytes(),
                            builder: (_, s) => s.hasData
                                ? Image.memory(
                                    s.data!,
                                    width: 96,
                                    height: 96,
                                    fit: BoxFit.cover,
                                  )
                                : const SizedBox(width: 96, height: 96),
                          ),
                        ),
                        Positioned(
                          top: 0,
                          right: 0,
                          child: GestureDetector(
                            onTap: () => setState(() => _photos.remove(p)),
                            child: const CircleAvatar(
                              radius: 11,
                              backgroundColor: Colors.black87,
                              child: Icon(Icons.close, size: 14),
                            ),
                          ),
                        ),
                      ],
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
            onChanged: (v) => setState(() => _category = v),
            validator: (v) => v == null ? 'Pilih kategori' : null,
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
              final n = int.tryParse((v ?? '').replaceAll(RegExp(r'\D'), ''));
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
                : const Text('Pasang iklan'),
          ),
        ],
      ),
    ),
  );
}
