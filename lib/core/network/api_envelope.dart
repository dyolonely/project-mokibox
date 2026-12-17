class ApiEnvelope<T> {
  const ApiEnvelope({required this.data});

  factory ApiEnvelope.fromJson(
    Map<String, dynamic> json,
    T Function(Object? value) parse,
  ) {
    return ApiEnvelope(data: parse(json['data']));
  }

  final T data;
}

class PaginatedResponse<T> {
  const PaginatedResponse({required this.data, this.nextCursor});

  factory PaginatedResponse.fromJson(
    Map<String, dynamic> json,
    T Function(Object? value) parse,
  ) {
    final pagination = json['pagination'];
    final paginationMap = pagination is Map<String, dynamic>
        ? pagination
        : null;
    return PaginatedResponse(
      data: (json['data'] as List<dynamic>? ?? []).map(parse).toList(),
      nextCursor: paginationMap?['next_cursor']?.toString(),
    );
  }

  final List<T> data;
  final String? nextCursor;
}

Map<String, dynamic> unwrapDataMap(Object? body) {
  final map = Map<String, dynamic>.from(body as Map);
  final inner = map['data'];
  if (inner is Map) {
    return Map<String, dynamic>.from(inner);
  }
  return map;
}
