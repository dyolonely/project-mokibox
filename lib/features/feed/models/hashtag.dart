class HashtagSummary {
  const HashtagSummary({required this.name, required this.videosCount});

  factory HashtagSummary.fromJson(Map<String, dynamic> json) => HashtagSummary(
    name: (json['name']?.toString() ?? '').replaceFirst('#', '').trim(),
    videosCount: (json['videos_count'] as num?)?.toInt() ?? 0,
  );

  final String name;
  final int videosCount;
}
