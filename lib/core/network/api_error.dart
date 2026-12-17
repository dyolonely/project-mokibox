class ApiError implements Exception {
  const ApiError({
    required this.statusCode,
    required this.code,
    required this.message,
    this.details = const [],
    this.requestInfo,
    this.retryAfter,
  });

  final int? statusCode;
  final String code;
  final String message;
  final List<ApiErrorDetail> details;
  final String? requestInfo;
  final int? retryAfter;

  @override
  String toString() =>
      '$code: $message${requestInfo == null ? '' : ' ($requestInfo)'}';
}

class ApiErrorDetail {
  const ApiErrorDetail({required this.field, required this.message});

  final String field;
  final String message;
}
