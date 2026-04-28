class ImageHistoryRecord {
  const ImageHistoryRecord({
    required this.id,
    required this.url,
    required this.prompt,
    required this.createdAt,
    required this.sourceRoute,
  });

  final String id;
  final String url;
  final String prompt;
  final DateTime createdAt;
  final String sourceRoute;

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'url': url,
      'prompt': prompt,
      'createdAt': createdAt.toIso8601String(),
      'sourceRoute': sourceRoute,
    };
  }

  factory ImageHistoryRecord.fromDynamic(dynamic value) {
    if (value is String) {
      return ImageHistoryRecord(
        id: value.hashCode.toString(),
        url: value,
        prompt: '',
        createdAt: DateTime.now(),
        sourceRoute: '/images',
      );
    }
    if (value is Map<String, dynamic>) {
      return ImageHistoryRecord(
        id: (value['id'] ?? value['url'] ?? '').toString(),
        url: (value['url'] ?? '').toString(),
        prompt: (value['prompt'] ?? '').toString(),
        createdAt:
            DateTime.tryParse((value['createdAt'] ?? '').toString()) ??
            DateTime.now(),
        sourceRoute: (value['sourceRoute'] ?? '/images').toString(),
      );
    }
    if (value is Map) {
      return ImageHistoryRecord.fromDynamic(
        value.map((k, v) => MapEntry(k.toString(), v)),
      );
    }
    return ImageHistoryRecord(
      id: DateTime.now().microsecondsSinceEpoch.toString(),
      url: '',
      prompt: '',
      createdAt: DateTime.now(),
      sourceRoute: '/images',
    );
  }
}
