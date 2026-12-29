import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:oleksandrai_app_v2/app/theme/app_theme.dart';
import 'package:oleksandrai_app_v2/core/interfaces/app_storage.dart';
import 'package:oleksandrai_app_v2/core/models/ai_model_profile.dart';
import 'package:oleksandrai_app_v2/core/models/thinking_budget.dart';
import 'package:oleksandrai_app_v2/features/settings/presentation/settings_screen.dart';
import 'package:oleksandrai_app_v2/features/test/presentation/test_screen.dart';
import 'package:oleksandrai_app_v2/features/translator/presentation/translator_screen.dart';
import 'package:oleksandrai_app_v2/features/voice/presentation/voice_screen.dart';
import 'package:oleksandrai_app_v2/features/widgets/presentation/widgets_screen.dart';
import 'package:oleksandrai_app_v2/shared/providers/app_bootstrap_provider.dart';
import 'package:oleksandrai_app_v2/shared/widgets/model_picker_sheet.dart';

class _MemoryAppStorage implements AppStorage {
  final Map<String, Object> _data = {};

  @override
  Future<void> initialize() async {}

  @override
  Future<bool?> getBool(String key) async => _data[key] as bool?;

  @override
  Future<String?> getString(String key) async => _data[key] as String?;

  @override
  Future<List<String>> getStringList(String key) async =>
      (_data[key] as List<String>?) ?? const [];

  @override
  Future<void> remove(String key) async => _data.remove(key);

  @override
  Future<void> setBool(String key, bool value) async => _data[key] = value;

  @override
  Future<void> setString(String key, String value) async => _data[key] = value;

  @override
  Future<void> setStringList(String key, List<String> values) async =>
      _data[key] = values;
}

Future<void> _pumpScreen(
  WidgetTester tester, {
  required Widget child,
  required Size size,
  required ThemeMode themeMode,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);

  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        appStorageProvider.overrideWithValue(_MemoryAppStorage()),
        appLanguageProvider.overrideWith((ref) => 'uk'),
      ],
      child: MaterialApp(
        theme: buildLightTheme(),
        darkTheme: buildDarkTheme(),
        themeMode: themeMode,
        home: Scaffold(body: child),
      ),
    ),
  );
  await tester.pump(const Duration(milliseconds: 100));
  expect(tester.takeException(), isNull);
}

void main() {
  for (final size in const [Size(360, 800), Size(390, 844)]) {
    for (final mode in const [ThemeMode.light, ThemeMode.dark]) {
      testWidgets('ModelPickerSheet renders cleanly at $size ($mode)', (tester) async {
        ThinkingBudget.index = 3;
        await _pumpScreen(
          tester,
          size: size,
          themeMode: mode,
          child: ModelPickerSheet(
            selectedId: 'ultra-4',
            profiles: AiModelProfile.fallbackProfiles,
            language: 'uk',
            onSelected: (_) {},
          ),
        );
        expect(find.text('Моделі'), findsOneWidget);
        expect(find.text('Min'), findsOneWidget);
        expect(find.text('Low'), findsOneWidget);
        expect(find.text('Med'), findsOneWidget);
        expect(find.text('XHigh'), findsOneWidget);
        await tester.tap(find.text('Med'));
        await tester.pump();
        expect(find.text('Medium'), findsOneWidget);
        await tester.tap(find.text('XHigh'));
        await tester.pump();
        expect(ThinkingBudget.level, 'xhigh');
        expect(find.text('gemini-helium'), findsNothing);
      });

      testWidgets('TranslatorScreen renders cleanly at $size ($mode)', (tester) async {
        await _pumpScreen(
          tester,
          size: size,
          themeMode: mode,
          child: const TranslatorScreen(),
        );
        expect(find.text('Перекласти'), findsOneWidget);
      });

      testWidgets('TestScreen renders cleanly at $size ($mode)', (tester) async {
        await _pumpScreen(
          tester,
          size: size,
          themeMode: mode,
          child: const TestScreen(),
        );
        expect(find.text('Oleksandrtest'), findsOneWidget);
        expect(find.text('0/8'), findsOneWidget);
      });

      testWidgets('SettingsScreen renders cleanly at $size ($mode)', (tester) async {
        await _pumpScreen(
          tester,
          size: size,
          themeMode: mode,
          child: const SettingsScreen(),
        );
        expect(find.text('Зберегти налаштування'), findsOneWidget);
      });

      testWidgets('WidgetsScreen renders cleanly at $size ($mode)', (tester) async {
        await _pumpScreen(
          tester,
          size: size,
          themeMode: mode,
          child: const WidgetsScreen(),
        );
        expect(find.text('Віджети'), findsOneWidget);
      });

      testWidgets('VoiceScreen renders cleanly at $size ($mode)', (tester) async {
        await _pumpScreen(
          tester,
          size: size,
          themeMode: mode,
          child: const VoiceScreen(),
        );
        expect(find.text('Puck'), findsOneWidget);
        expect(find.text('gemini-helium'), findsNothing);
      });
    }
  }
}
