import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/enums/app_mode.dart';
import '../../features/auth/presentation/auth_screen.dart';
import '../../features/browser/presentation/browser_screen.dart';
import '../../features/chat/presentation/chat_screen.dart';
import '../../features/code/presentation/code_screen.dart';
import '../../features/connectors/presentation/connectors_screen.dart';
import '../../features/guide/presentation/app_guide_screen.dart';
import '../../features/history/presentation/history_screen.dart';
import '../../features/images/presentation/images_screen.dart';
import '../../features/learn/presentation/learn_screen.dart';
import '../../features/search/presentation/search_screen.dart';
import '../../features/settings/presentation/settings_screen.dart';
import '../../features/shell/presentation/app_shell.dart';
import '../../features/test/presentation/test_screen.dart';
import '../../features/translator/presentation/translator_screen.dart';
import '../../features/voice/presentation/voice_screen.dart';
import '../../features/widgets/presentation/widgets_screen.dart';
import '../../features/work/presentation/work_screen.dart';

final appRouterProvider = Provider<GoRouter>((ref) {
  return GoRouter(
    initialLocation: AppMode.chat.route,
    routes: [
      GoRoute(path: '/auth', builder: (context, state) => const AuthScreen()),
      GoRoute(
        path: '/browser',
        builder: (context, state) {
          final url =
              state.uri.queryParameters['url'] ??
              'https://oleksandraiservice.netlify.app/';
          return AppShell(
            mode: AppMode.chat,
            child: BrowserScreen(initialUrl: url),
          );
        },
      ),
      GoRoute(
        path: AppMode.chat.route,
        builder: (context, state) =>
            const AppShell(mode: AppMode.chat, child: ChatScreen()),
      ),
      GoRoute(
        path: AppMode.work.route,
        builder: (context, state) =>
            const AppShell(mode: AppMode.work, child: WorkScreen()),
      ),
      GoRoute(
        path: AppMode.images.route,
        builder: (context, state) =>
            const AppShell(mode: AppMode.images, child: ImagesScreen()),
      ),
      GoRoute(
        path: AppMode.search.route,
        builder: (context, state) =>
            const AppShell(mode: AppMode.search, child: SearchScreen()),
      ),
      GoRoute(
        path: AppMode.translator.route,
        builder: (context, state) =>
            const AppShell(mode: AppMode.translator, child: TranslatorScreen()),
      ),
      GoRoute(
        path: AppMode.widgets.route,
        builder: (context, state) =>
            const AppShell(mode: AppMode.widgets, child: WidgetsScreen()),
      ),
      GoRoute(
        path: AppMode.history.route,
        builder: (context, state) =>
            const AppShell(mode: AppMode.history, child: HistoryScreen()),
      ),
      GoRoute(
        path: AppMode.code.route,
        builder: (context, state) =>
            const AppShell(mode: AppMode.code, child: CodeScreen()),
      ),
      GoRoute(
        path: AppMode.learn.route,
        builder: (context, state) =>
            const AppShell(mode: AppMode.learn, child: LearnScreen()),
      ),
      GoRoute(
        path: AppMode.test.route,
        builder: (context, state) =>
            const AppShell(mode: AppMode.test, child: TestScreen()),
      ),
      GoRoute(
        path: AppMode.voice.route,
        pageBuilder: (context, state) => CustomTransitionPage<void>(
          key: state.pageKey,
          opaque: false,
          child: const VoiceScreen(),
          transitionsBuilder: (context, animation, secondaryAnimation, child) =>
              FadeTransition(opacity: animation, child: child),
        ),
      ),
      GoRoute(
        path: AppMode.alexander.route,
        builder: (context, state) =>
            const AppShell(mode: AppMode.alexander, child: ConnectorsScreen()),
      ),
      GoRoute(
        path: AppMode.settings.route,
        builder: (context, state) =>
            const AppShell(mode: AppMode.settings, child: SettingsScreen()),
      ),
      GoRoute(
        path: '/guide',
        pageBuilder: (context, state) => CustomTransitionPage<void>(
          key: state.pageKey,
          fullscreenDialog: true,
          child: const AppGuideScreen(),
          transitionsBuilder: (context, animation, secondaryAnimation, child) {
            final curved = CurvedAnimation(
              parent: animation,
              curve: Curves.easeOutCubic,
            );
            return FadeTransition(
              opacity: curved,
              child: SlideTransition(
                position: Tween<Offset>(
                  begin: const Offset(0, 0.04),
                  end: Offset.zero,
                ).animate(curved),
                child: child,
              ),
            );
          },
        ),
      ),
    ],
  );
});
