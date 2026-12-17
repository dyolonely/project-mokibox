import 'package:cross_file/cross_file.dart';

import '../../../core/network/api_client.dart';
import '../../../core/network/api_envelope.dart';
import '../models/listing.dart';

class MarketplaceRepository {
  const MarketplaceRepository(this._api);

  final ApiClient _api;

  Future<List<MarketplaceCategory>> categories(String token) async {
    final res = await _api.get(
      '/api/marketplace/categories',
      accessToken: token,
    );
    final data = (res.data as Map<String, dynamic>)['data'] as List<dynamic>;
    return data
        .map((e) => MarketplaceCategory.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  PaginatedResponse<Listing> _page(dynamic data) => PaginatedResponse.fromJson(
    data as Map<String, dynamic>,
    (v) => Listing.fromJson(v as Map<String, dynamic>),
  );

  Future<PaginatedResponse<Listing>> browse({
    required String token,
    String? query,
    String? category,
    String? city,
    int? minPrice,
    int? maxPrice,
    String? cursor,
    int limit = 20,
  }) async {
    final q = <String, dynamic>{'limit': limit};
    if (query != null && query.trim().isNotEmpty) q['q'] = query.trim();
    if (category != null) q['category'] = category;
    if (city != null && city.trim().isNotEmpty) q['city'] = city.trim();
    if (minPrice != null) q['min_price_idr'] = minPrice;
    if (maxPrice != null) q['max_price_idr'] = maxPrice;
    if (cursor != null) q['cursor'] = cursor;
    final res = await _api.get(
      '/api/marketplace/listings',
      accessToken: token,
      queryParameters: q,
    );
    return _page(res.data);
  }

  Future<PaginatedResponse<Listing>> mine(String token, {String? cursor}) =>
      _simpleList('/api/marketplace/me/listings', token, cursor);

  Future<PaginatedResponse<Listing>> favorites(String token, {String? cursor}) =>
      _simpleList('/api/marketplace/me/favorites', token, cursor);

  Future<PaginatedResponse<Listing>> _simpleList(
    String path,
    String token,
    String? cursor,
  ) async {
    final q = <String, dynamic>{'limit': 20};
    if (cursor != null) q['cursor'] = cursor;
    final res = await _api.get(path, accessToken: token, queryParameters: q);
    return _page(res.data);
  }

  Future<Listing> detail(String token, String id) async {
    final res = await _api.get(
      '/api/marketplace/listings/$id',
      accessToken: token,
    );
    return Listing.fromJson(
      (res.data as Map<String, dynamic>)['data'] as Map<String, dynamic>,
    );
  }

  Future<Listing> create({
    required String token,
    required String category,
    required String title,
    required String description,
    required int priceIdr,
    required String city,
    required String condition,
  }) async {
    final res = await _api.post(
      '/api/marketplace/listings',
      accessToken: token,
      data: {
        'category': category,
        'title': title,
        'description': description,
        'price_idr': priceIdr,
        'city': city,
        'condition': condition,
      },
    );
    return Listing.fromJson(
      (res.data as Map<String, dynamic>)['data'] as Map<String, dynamic>,
    );
  }

  Future<Listing> updateListing({
    required String token,
    required String id,
    required String category,
    required String title,
    required String description,
    required int priceIdr,
    required String city,
    required String condition,
  }) async {
    final res = await _api.put(
      '/api/marketplace/listings/$id',
      accessToken: token,
      data: {
        'category': category,
        'title': title,
        'description': description,
        'price_idr': priceIdr,
        'city': city,
        'condition': condition,
      },
    );
    return Listing.fromJson(unwrapDataMap(res.data));
  }

  Future<ListingImage> uploadImage({
    required String token,
    required String listingId,
    required XFile file,
  }) async {
    final length = await file.length();
    final lower = file.path.toLowerCase();
    final type = lower.endsWith('.png')
        ? 'image/png'
        : lower.endsWith('.webp')
        ? 'image/webp'
        : 'image/jpeg';
    final intentRes = await _api.post(
      '/api/marketplace/listings/$listingId/images/upload-intent',
      accessToken: token,
      data: {'content_type': type, 'size_bytes': length},
    );
    final intent = unwrapDataMap(intentRes.data);
    final headers = <String, String>{
      for (final e
          in (intent['upload_headers'] as Map<String, dynamic>? ?? {}).entries)
        e.key: e.value.toString(),
    };
    headers.putIfAbsent('Content-Type', () => type);
    await _api.putExternalFile(
      url: intent['upload_url'].toString(),
      stream: file.openRead(),
      length: length,
      headers: headers,
    );
    final confirmRes = await _api.post(
      '/api/marketplace/listings/$listingId/images/${intent['image_id']}/confirm',
      accessToken: token,
    );
    return ListingImage.fromJson(unwrapDataMap(confirmRes.data));
  }

  Future<void> deleteImage({
    required String token,
    required String listingId,
    required String imageId,
  }) async {
    await _api.delete(
      '/api/marketplace/listings/$listingId/images/$imageId',
      accessToken: token,
    );
  }

  Future<void> setCoverImage({
    required String token,
    required String listingId,
    required String imageId,
  }) async {
    await _api.post(
      '/api/marketplace/listings/$listingId/images/$imageId/cover',
      accessToken: token,
    );
  }

  Future<PaginatedResponse<Listing>> sellerListings(
    String token,
    String sellerUserId, {
    String? cursor,
  }) => _simpleList(
    '/api/marketplace/users/$sellerUserId/listings',
    token,
    cursor,
  );

  Future<bool> revokeContact(
    String token,
    String listingId, {
    String? buyerId,
  }) async {
    final res = await _api.delete(
      '/api/marketplace/listings/$listingId/contact',
      accessToken: token,
      queryParameters: {
        if (buyerId != null && buyerId.trim().isNotEmpty)
          'buyer_id': buyerId.trim(),
      },
    );
    return unwrapDataMap(res.data)['revoked'] == true;
  }

  Future<PaginatedResponse<ListingModerationReport>> listModerationReports({
    required String token,
    String? status,
    String? cursor,
    int limit = 20,
  }) async {
    final q = <String, dynamic>{'limit': limit};
    if (status != null && status.isNotEmpty) q['status'] = status;
    if (cursor != null) q['cursor'] = cursor;
    final res = await _api.get(
      '/api/marketplace/moderation/reports',
      accessToken: token,
      queryParameters: q,
    );
    return PaginatedResponse.fromJson(
      res.data as Map<String, dynamic>,
      (v) => ListingModerationReport.fromJson(v as Map<String, dynamic>),
    );
  }

  Future<ListingModerationReport> reviewModerationReport({
    required String token,
    required String reportId,
    required String resolution,
    String? note,
  }) async {
    final res = await _api.post(
      '/api/marketplace/moderation/reports/$reportId/review',
      accessToken: token,
      data: {
        'resolution': resolution,
        if (note != null && note.trim().isNotEmpty) 'note': note.trim(),
      },
    );
    return ListingModerationReport.fromJson(unwrapDataMap(res.data));
  }

  Future<void> setFavorite(String token, String id, bool favorite) async {
    final path = '/api/marketplace/listings/$id/favorite';
    if (favorite) {
      await _api.post(path, accessToken: token);
    } else {
      await _api.delete(path, accessToken: token);
    }
  }

  Future<void> setStatus(String token, String id, String status) async {
    await _api.patch(
      '/api/marketplace/listings/$id/status',
      accessToken: token,
      data: {'status': status},
    );
  }

  Future<void> archive(String token, String id) async {
    await _api.delete('/api/marketplace/listings/$id', accessToken: token);
  }

  Future<void> report(
    String token,
    String id,
    String reason, {
    String? details,
  }) async {
    await _api.post(
      '/api/marketplace/listings/$id/report',
      accessToken: token,
      data: {
        'reason': reason,
        if (details != null && details.isNotEmpty) 'details': details,
      },
    );
  }

  Future<void> contactSeller(String token, String id) async {
    await _api.post('/api/marketplace/listings/$id/contact', accessToken: token);
  }
}
