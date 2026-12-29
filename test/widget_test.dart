import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oleksandrai_app_v2/app/theme/app_theme.dart';
import 'package:oleksandrai_app_v2/shared/models/app_message.dart';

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
      expect(theme.colorScheme.surface, Colors.white);
    },
  );

  test('AppMessage.fromJson handles content/text/parts, role/sender, and int/ISO timestamps', () {
    final fromParts = AppMessage.fromJson({
      'sender': 'model',
      'parts': [
        {'thought': true, 'text': 'secret thought'},
        {'text': 'Hello '},
        {'text': 'world'},
      ],
      'timestamp': 1700000000000,
    });
    expect(fromParts.role, 'assistant');
    expect(fromParts.content, 'Hello world');
    expect(fromParts.id, isNotEmpty);
    expect(fromParts.timestamp.millisecondsSinceEpoch, 1700000000000);

    final fromText = AppMessage.fromJson({
      'role': 'human',
      'text': 'Hi there',
      'timestamp': '2026-12-29T12:00:00.000Z',
    });
    expect(fromText.role, 'user');
    expect(fromText.content, 'Hi there');
    expect(fromText.toJson()['content'], 'Hi there');
    expect(fromText.toJson()['text'], 'Hi there');
  });
}
