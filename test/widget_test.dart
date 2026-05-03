import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oleksandrai_app_v2/app/theme/app_theme.dart';

void main() {
  test('sanity', () {
    expect(2 + 2, 4);
  });

  test(
    'app theme uses custom neutral styling instead of Material defaults',
    () {
      final theme = buildLightTheme(
        seedColor: oaAccentColorFromValue(0xFF000000),
      );

      expect(theme.useMaterial3, isFalse);
      expect(theme.colorScheme.surfaceTint, Colors.transparent);
      expect(theme.cardTheme.elevation, 0);
      expect(theme.colorScheme.primary, Colors.black);
      expect(theme.colorScheme.surface, Colors.grey.shade50);
    },
  );
}
