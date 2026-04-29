import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:dynamic_color/dynamic_color.dart';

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
        final showWelcome = ref.watch(showWelcomeProvider);
        final accent = _accentFromValue(ref.watch(accentColorProvider));

        return DynamicColorBuilder(
          builder: (lightDynamic, darkDynamic) {
            final theme = buildLightTheme(
              dynamicScheme: lightDynamic,
              seedColor: accent,
            );
            final darkTheme = buildDarkTheme(
              dynamicScheme: darkDynamic,
              seedColor: accent,
            );

            if (showWelcome) {
              return MaterialApp(
                title: 'OleksandrAi',
                debugShowCheckedModeBanner: false,
                theme: theme,
                darkTheme: darkTheme,
                themeMode: themeMode,
                home: const WelcomeScreen(),
              );
            }

            return MaterialApp.router(
              title: 'OleksandrAi',
              debugShowCheckedModeBanner: false,
              theme: theme,
              darkTheme: darkTheme,
              themeMode: themeMode,
              routerConfig: router,
            );
          },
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

Object _accentFromValue(int value) {
  switch (value) {
    case 0xFF1565C0:
      return Colors.blue.shade800;
    case 0xFF2E7D32:
      return Colors.green.shade800;
    case 0xFF6A1B9A:
      return Colors.purple.shade800;
    case 0xFFEF6C00:
      return Colors.orange.shade800;
    case 0xFF00897B:
      return Colors.teal.shade600;
    case 0xFF000000:
    default:
      return Colors.black;
  }
}
