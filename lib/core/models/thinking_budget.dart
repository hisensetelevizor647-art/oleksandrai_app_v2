/// Thinking effort levels for `4.0 ultra` (`minimal`, `low`, `medium`, `high`, `xhigh`).
enum ThinkingLevel {
  minimal,
  low,
  medium,
  high,
  xhigh;

  String get key => name;
  String get apiValue => name.toUpperCase();
  String get shortLabel => ThinkingBudget.shortLabels[index];
  String get fullLabel => ThinkingBudget.fullLabels[index];
}

/// Global thinking level chosen in the model picker.
class ThinkingBudget {
  ThinkingBudget._();

  static const levelKeys = <String>[
    'minimal',
    'low',
    'medium',
    'high',
    'xhigh',
  ];

  static const shortLabels = <String>[
    'Min',
    'Low',
    'Med',
    'High',
    'XHigh',
  ];

  static const fullLabels = <String>[
    'Minimal',
    'Low',
    'Medium',
    'High',
    'XHigh',
  ];

  /// Legacy token budget values kept only for backward compatibility with older models.
  static const levels = <int>[0, 1024, 4096, 8192, 16384];

  /// Index into [levelKeys]; default High (`3`).
  static int index = 3;

  static String get level => levelKeys[index.clamp(0, levelKeys.length - 1)];

  static String get apiValue => level.toUpperCase();

  static ThinkingLevel get current =>
      ThinkingLevel.values[index.clamp(0, ThinkingLevel.values.length - 1)];

  static String get shortLabel =>
      shortLabels[index.clamp(0, shortLabels.length - 1)];

  static String get fullLabel =>
      fullLabels[index.clamp(0, fullLabels.length - 1)];

  static int get value => levels[index.clamp(0, levels.length - 1)];

  static String normalize(String? raw) {
    final cleaned = (raw ?? '').trim().toLowerCase();
    if (cleaned.isEmpty) {
      return 'high';
    }
    switch (cleaned) {
      case 'off':
      case 'none':
      case 'min':
      case 'minimal':
        return 'minimal';
      case 'low':
        return 'low';
      case 'med':
      case 'medium':
      case 'default':
        return 'medium';
      case 'high':
        return 'high';
      case 'super':
      case 'max':
      case 'ultra':
      case 'xhigh':
        return 'xhigh';
      default:
        return 'high';
    }
  }

  static void setFromString(String? raw) {
    final normalized = normalize(raw);
    final resolved = levelKeys.indexOf(normalized);
    index = resolved >= 0 ? resolved : 3;
  }

  static void setLevel(ThinkingLevel target) {
    index = target.index;
  }
}
