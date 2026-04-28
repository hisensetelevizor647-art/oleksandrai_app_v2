abstract interface class AlexanderRepository {
  Future<String> analyzeText({
    required String sourceText,
    required String task,
  });
}
