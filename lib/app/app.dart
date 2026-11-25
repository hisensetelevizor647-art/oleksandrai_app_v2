import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../features/auth/presentation/welcome_screen.dart';
import '../shared/providers/app_bootstrap_provider.dart';
import 'router/app_router.dart';
import 'theme/app_theme.dart';

class OleksandrAiApp extends ConsumerWidget {
  const OleksandrAiApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bootstrap = ref.watch(appBootstrapProvider);

    return bootstrap.when(
      data: (_) {
        final router = ref.watch(appRouterProvider);
        final themeMode = ref.watch(themeModeProvider);
        final gradientEnabled = ref.watch(gradientThemeEnabledProvider);
        final gradientPreset = ref.watch(gradientThemePresetProvider);
        final showWelcome = ref.watch(showWelcomeProvider);
        final accent = oaAccentColorFromValue(ref.watch(accentColorProvider));
        final theme = buildLightTheme(
          seedColor: accent,
          gradientEnabled: gradientEnabled,
        );
        final darkTheme = buildDarkTheme(
          seedColor: accent,
          gradientEnabled: gradientEnabled,
        );

        Widget wrapGradient(BuildContext ctx, Widget? child) {
          if (!gradientEnabled || child == null) {
            return child ?? const SizedBox.shrink();
          }
          final brightness = Theme.of(ctx).brightness;
          return DecoratedBox(
            decoration: buildGradientDecoration(gradientPreset, brightness),
            child: child,
          );
        }

        if (showWelcome) {
          return MaterialApp(
            title: 'OleksandrAi',
            debugShowCheckedModeBanner: false,
            theme: theme,
            darkTheme: darkTheme,
            themeMode: themeMode,
            builder: wrapGradient,
            home: const WelcomeScreen(),
          );
        }

        return MaterialApp.router(
          title: 'OleksandrAi',
          debugShowCheckedModeBanner: false,
          theme: theme,
          darkTheme: darkTheme,
          themeMode: themeMode,
          builder: wrapGradient,
          routerConfig: router,
        );
      },
      loading: () => const MaterialApp(
        debugShowCheckedModeBanner: false,
        home: Scaffold(body: Center(child: CircularProgressIndicator())),
      ),
      error: (error, stack) => MaterialApp(
        debugShowCheckedModeBanner: false,
        home: Scaffold(
          body: Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Text('Bootstrap failed: $error'),
            ),
          ),
        ),
      ),
    );
  }
}
