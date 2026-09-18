class ApiError implements Exception {
  const ApiError({
    required this.statusCode,
    required this.code,
    required this.message,
    this.details = const [],
  });

  final int? statusCode;
  final String code;
  final String message;
  final List<ApiErrorDetail> details;

  @override
  String toString() => '$code: $message';
}

class ApiErrorDetail {
  const ApiErrorDetail({required this.field, required this.message});

  final String field;
  final String message;
}
