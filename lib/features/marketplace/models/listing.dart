class MarketplaceCategory {
  const MarketplaceCategory({required this.slug, required this.name});

  factory MarketplaceCategory.fromJson(Map<String, dynamic> json) =>
      MarketplaceCategory(
        slug: json['slug']?.toString() ?? '',
        name: json['name']?.toString() ?? '',
      );

  final String slug;
  final String name;
}

class ListingImage {
  const ListingImage({
    required this.id,
    required this.url,
    required this.isCover,
  });

  factory ListingImage.fromJson(Map<String, dynamic> json) => ListingImage(
    id: json['id']?.toString() ?? '',
    url: json['url']?.toString() ?? '',
    isCover: json['is_cover'] as bool? ?? false,
  );

  final String id;
  final String url;
  final bool isCover;
}

class Listing {
  const Listing({
    required this.id,
    required this.sellerId,
    required this.sellerUsername,
    required this.sellerName,
    required this.categorySlug,
    required this.categoryName,
    required this.title,
    required this.description,
    required this.priceIdr,
    required this.city,
    required this.condition,
    required this.status,
    required this.images,
    required this.isFavorite,
    this.distanceKm,
  });

  factory Listing.fromJson(Map<String, dynamic> json) {
    final seller = json['seller'] as Map<String, dynamic>? ?? const {};
    final category = json['category'] as Map<String, dynamic>? ?? const {};
    final images = (json['images'] as List<dynamic>? ?? [])
        .map((e) => ListingImage.fromJson(e as Map<String, dynamic>))
        .toList();
    return Listing(
      id: json['id']?.toString() ?? '',
      sellerId: seller['user_id']?.toString() ?? '',
      sellerUsername: seller['username']?.toString() ?? '',
      sellerName: seller['display_name']?.toString(),
      categorySlug: category['slug']?.toString() ?? '',
      categoryName: category['name']?.toString() ?? '',
      title: json['title']?.toString() ?? '',
      description: json['description']?.toString() ?? '',
      priceIdr: (json['price_idr'] as num?)?.toInt() ?? 0,
      city: json['city']?.toString() ?? '',
      condition: json['condition']?.toString() ?? 'good',
      status: json['status']?.toString() ?? 'active',
      images: images,
      isFavorite: json['is_favorite'] as bool? ?? false,
      distanceKm: (json['distance_km'] as num?)?.toDouble(),
    );
  }

  final String id;
  final String sellerId;
  final String sellerUsername;
  final String? sellerName;
  final String categorySlug;
  final String categoryName;
  final String title;
  final String description;
  final int priceIdr;
  final String city;
  final String condition;
  final String status;
  final List<ListingImage> images;
  final bool isFavorite;
  final double? distanceKm;

  String? get coverUrl {
    if (images.isEmpty) return null;
    return images.firstWhere((i) => i.isCover, orElse: () => images.first).url;
  }

  String get sellerLabel =>
      (sellerName != null && sellerName!.isNotEmpty)
      ? sellerName!
      : '@$sellerUsername';

  String get conditionLabel => switch (condition) {
    'new' => 'Baru',
    'like_new' => 'Seperti baru',
    'good' => 'Bagus',
    'fair' => 'Layak pakai',
    _ => condition,
  };

  Listing copyWith({bool? isFavorite, String? status}) => Listing(
    id: id,
    sellerId: sellerId,
    sellerUsername: sellerUsername,
    sellerName: sellerName,
    categorySlug: categorySlug,
    categoryName: categoryName,
    title: title,
    description: description,
    priceIdr: priceIdr,
    city: city,
    condition: condition,
    status: status ?? this.status,
    images: images,
    isFavorite: isFavorite ?? this.isFavorite,
    distanceKm: distanceKm,
  );
}

String formatRupiah(int value) {
  final s = value.toString();
  final buf = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) buf.write('.');
    buf.write(s[i]);
  }
  return 'Rp$buf';
}
