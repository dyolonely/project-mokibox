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
    this.sortOrder = 0,
  });

  factory ListingImage.fromJson(Map<String, dynamic> json) => ListingImage(
    id: json['id']?.toString() ?? '',
    url: json['url']?.toString() ?? '',
    isCover: json['is_cover'] as bool? ?? false,
    sortOrder: (json['sort_order'] as num?)?.toInt() ?? 0,
  );

  final String id;
  final String url;
  final bool isCover;
  final int sortOrder;

  ListingImage copyWith({bool? isCover, int? sortOrder}) => ListingImage(
    id: id,
    url: url,
    isCover: isCover ?? this.isCover,
    sortOrder: sortOrder ?? this.sortOrder,
  );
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

  Listing copyWith({
    String? categorySlug,
    String? categoryName,
    String? title,
    String? description,
    int? priceIdr,
    String? city,
    String? condition,
    String? status,
    List<ListingImage>? images,
    bool? isFavorite,
  }) => Listing(
    id: id,
    sellerId: sellerId,
    sellerUsername: sellerUsername,
    sellerName: sellerName,
    categorySlug: categorySlug ?? this.categorySlug,
    categoryName: categoryName ?? this.categoryName,
    title: title ?? this.title,
    description: description ?? this.description,
    priceIdr: priceIdr ?? this.priceIdr,
    city: city ?? this.city,
    condition: condition ?? this.condition,
    status: status ?? this.status,
    images: images ?? this.images,
    isFavorite: isFavorite ?? this.isFavorite,
    distanceKm: distanceKm,
  );
}

class ListingModerationReport {
  const ListingModerationReport({
    required this.id,
    required this.listingId,
    required this.reporterUserId,
    required this.reason,
    required this.status,
    this.details,
    this.resolution,
    this.reviewNote,
    this.reviewedAt,
    this.createdAt,
    this.listingTitle,
    this.reporterUsername,
    this.reviewerUserId,
  });

  factory ListingModerationReport.fromJson(Map<String, dynamic> json) =>
      ListingModerationReport(
        id: json['id']?.toString() ?? '',
        listingId: json['listing_id']?.toString() ?? '',
        reporterUserId: json['reporter_user_id']?.toString() ?? '',
        reason: json['reason']?.toString() ?? 'other',
        status: json['status']?.toString() ?? 'open',
        details: json['details']?.toString(),
        resolution: json['resolution']?.toString(),
        reviewNote: json['review_note']?.toString(),
        reviewedAt: DateTime.tryParse(json['reviewed_at']?.toString() ?? ''),
        createdAt: DateTime.tryParse(json['created_at']?.toString() ?? ''),
        listingTitle: json['listing_title']?.toString(),
        reporterUsername: json['reporter_username']?.toString(),
        reviewerUserId: json['reviewer_user_id']?.toString(),
      );

  final String id;
  final String listingId;
  final String reporterUserId;
  final String reason;
  final String status;
  final String? details;
  final String? resolution;
  final String? reviewNote;
  final DateTime? reviewedAt;
  final DateTime? createdAt;
  final String? listingTitle;
  final String? reporterUsername;
  final String? reviewerUserId;

  String get reasonLabel => switch (reason) {
    'scam' => 'Penipuan',
    'prohibited' => 'Barang terlarang',
    'misleading' => 'Menyesatkan',
    'other' => 'Lainnya',
    _ => reason,
  };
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
