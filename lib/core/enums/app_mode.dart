import 'package:flutter/material.dart';

enum AppMode {
  chat,
  images,
  search,
  translator,
  widgets,
  history,
  code,
  learn,
  voice,
  alexander,
  settings,
}

extension AppModeX on AppMode {
  String get route {
    switch (this) {
      case AppMode.chat:
        return '/chat';
      case AppMode.images:
        return '/images';
      case AppMode.search:
        return '/search';
      case AppMode.translator:
        return '/translator';
      case AppMode.widgets:
        return '/widgets';
      case AppMode.history:
        return '/history';
      case AppMode.code:
        return '/code';
      case AppMode.learn:
        return '/learn';
      case AppMode.voice:
        return '/voice';
      case AppMode.alexander:
        return '/alexander';
      case AppMode.settings:
        return '/settings';
    }
  }

  String get title {
    switch (this) {
      case AppMode.chat:
        return 'Chat';
      case AppMode.images:
        return 'Images';
      case AppMode.search:
        return 'Search';
      case AppMode.translator:
        return 'Translator';
      case AppMode.widgets:
        return 'Widgets';
      case AppMode.history:
        return 'History';
      case AppMode.code:
        return 'Code Studio';
      case AppMode.learn:
        return 'Learn';
      case AppMode.voice:
        return 'Voice';
      case AppMode.alexander:
        return 'Connectors';
      case AppMode.settings:
        return 'Settings';
    }
  }

  IconData get icon {
    switch (this) {
      case AppMode.chat:
        return Icons.chat_bubble_outline_rounded;
      case AppMode.images:
        return Icons.auto_awesome_rounded;
      case AppMode.search:
        return Icons.search_rounded;
      case AppMode.translator:
        return Icons.translate;
      case AppMode.widgets:
        return Icons.widgets_rounded;
      case AppMode.history:
        return Icons.history_rounded;
      case AppMode.code:
        return Icons.code_rounded;
      case AppMode.learn:
        return Icons.menu_book_rounded;
      case AppMode.voice:
        return Icons.keyboard_voice_rounded;
      case AppMode.alexander:
        return Icons.account_tree_rounded;
      case AppMode.settings:
        return Icons.settings_rounded;
    }
  }

  IconData get selectedIcon {
    switch (this) {
      case AppMode.chat:
        return Icons.chat_rounded;
      case AppMode.images:
        return Icons.auto_awesome_rounded;
      case AppMode.search:
        return Icons.manage_search_rounded;
      case AppMode.translator:
        return Icons.translate;
      case AppMode.widgets:
        return Icons.widgets_rounded;
      case AppMode.history:
        return Icons.history_rounded;
      case AppMode.code:
        return Icons.code_rounded;
      case AppMode.learn:
        return Icons.menu_book_rounded;
      case AppMode.voice:
        return Icons.graphic_eq_rounded;
      case AppMode.alexander:
        return Icons.account_tree_rounded;
      case AppMode.settings:
        return Icons.settings_rounded;
    }
  }

  static List<AppMode> get shellModes => [
    AppMode.chat,
    AppMode.images,
    AppMode.search,
    AppMode.translator,
    AppMode.widgets,
    AppMode.history,
    AppMode.code,
    AppMode.learn,
    AppMode.voice,
    AppMode.alexander,
    AppMode.settings,
  ];
}
