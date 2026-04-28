abstract interface class ImageRepository {
  Future<String> generate({
    required String prompt,
    String aspectRatio,
    String? style,
    String? modelId,
  });
  Future<List<String>> loadHistory();
  Future<void> saveHistory(List<String> urls);
}
