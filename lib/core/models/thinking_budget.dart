/// Global thinking budget chosen in the model picker (Gemini thinking_budget).
class ThinkingBudget {
  ThinkingBudget._();

  static const levels = <int>[0, 1024, 4096, 8192, 16384];

  /// Index into [levels]; default Medium.
  static int index = 2;

  static int get value => levels[index];
}
