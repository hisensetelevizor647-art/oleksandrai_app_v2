import 'package:flutter/cupertino.dart';

enum AppMode {
  chat,
  work,
  code,
  images,
  search,
  translator,
  widgets,
  history,
  learn,
  test,
  voice,
  alexander,
  settings,
}

extension AppModeX on AppMode {
  String get route {
    switch (this) {
      case AppMode.chat:
        return '/chat';
      case AppMode.work:
        return '/work';
      case AppMode.code:
        return '/code';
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
      case AppMode.learn:
        return '/learn';
      case AppMode.test:
        return '/test';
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
      case AppMode.work:
        return 'Work';
      case AppMode.code:
        return 'Code';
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
      case AppMode.learn:
        return 'Learn';
      case AppMode.test:
        return 'Oleksandr Test';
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
        return CupertinoIcons.sparkles;
      case AppMode.work:
        return CupertinoIcons.briefcase;
      case AppMode.code:
        return CupertinoIcons.chevron_left_slash_chevron_right;
      case AppMode.images:
        return CupertinoIcons.photo_on_rectangle;
      case AppMode.search:
        return CupertinoIcons.search;
      case AppMode.translator:
        return CupertinoIcons.globe;
      case AppMode.widgets:
        return CupertinoIcons.square_grid_2x2;
      case AppMode.history:
        return CupertinoIcons.clock;
      case AppMode.learn:
        return CupertinoIcons.book;
      case AppMode.test:
        return CupertinoIcons.checkmark_seal;
      case AppMode.voice:
        return CupertinoIcons.waveform;
      case AppMode.alexander:
        return CupertinoIcons.link;
      case AppMode.settings:
        return CupertinoIcons.gear;
    }
  }

  IconData get selectedIcon {
    switch (this) {
      case AppMode.chat:
        return CupertinoIcons.sparkles;
      case AppMode.work:
        return CupertinoIcons.briefcase_fill;
      case AppMode.code:
        return CupertinoIcons.chevron_left_slash_chevron_right;
      case AppMode.images:
        return CupertinoIcons.photo_fill_on_rectangle_fill;
      case AppMode.search:
        return CupertinoIcons.search;
      case AppMode.translator:
        return CupertinoIcons.globe;
      case AppMode.widgets:
        return CupertinoIcons.square_grid_2x2_fill;
      case AppMode.history:
        return CupertinoIcons.clock_fill;
      case AppMode.learn:
        return CupertinoIcons.book_fill;
      case AppMode.test:
        return CupertinoIcons.checkmark_seal_fill;
      case AppMode.voice:
        return CupertinoIcons.waveform;
      case AppMode.alexander:
        return CupertinoIcons.link_circle_fill;
      case AppMode.settings:
        return CupertinoIcons.gear_solid;
    }
  }

  static List<AppMode> get shellModes => [
    AppMode.chat,
    AppMode.work,
    AppMode.code,
    AppMode.images,
    AppMode.search,
    AppMode.translator,
    AppMode.widgets,
    AppMode.history,
    AppMode.learn,
    AppMode.test,
    AppMode.voice,
    AppMode.alexander,
    AppMode.settings,
  ];
}
