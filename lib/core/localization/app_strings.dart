class AppStrings {
  static const _values = <String, Map<String, String>>{
    'welcome_title': {
      'en': 'Welcome to OleksandrAi',
      'uk':
          '\u041b\u0430\u0441\u043a\u0430\u0432\u043e \u043f\u0440\u043e\u0441\u0438\u043c\u043e \u0434\u043e OleksandrAi',
      'sk': 'Vitajte v OleksandrAi',
    },
    'welcome_choose_language': {
      'en': 'Choose app language',
      'uk':
          '\u041e\u0431\u0435\u0440\u0456\u0442\u044c \u043c\u043e\u0432\u0443 \u0434\u043e\u0434\u0430\u0442\u043a\u0430',
      'sk': 'Vyberte jazyk aplikacie',
    },
    'lang_en': {'en': 'English', 'uk': 'English', 'sk': 'English'},
    'lang_uk': {
      'en': 'Ukrainian',
      'uk': '\u0423\u043a\u0440\u0430\u0457\u043d\u0441\u044c\u043a\u0430',
      'sk': 'Ukrajin\u010dina',
    },
    'lang_sk': {
      'en': 'Slovak',
      'uk': '\u0421\u043b\u043e\u0432\u0430\u0446\u044c\u043a\u0430',
      'sk': 'Slovencina',
    },
    'welcome_register_or_skip': {
      'en': 'Register now or continue in guest mode.',
      'uk':
          '\u0417\u0430\u0440\u0435\u0454\u0441\u0442\u0440\u0443\u0439\u0442\u0435\u0441\u044c \u0437\u0430\u0440\u0430\u0437 \u0430\u0431\u043e \u043f\u0440\u043e\u0434\u043e\u0432\u0436\u0443\u0439\u0442\u0435 \u0432 \u0433\u043e\u0441\u0442\u044c\u043e\u0432\u043e\u043c\u0443 \u0440\u0435\u0436\u0438\u043c\u0456.',
      'sk': 'Zaregistrujte sa teraz alebo pokracujte v rezime hosta.',
    },
    'welcome_register_google': {
      'en': 'Register with Google',
      'uk':
          '\u0417\u0430\u0440\u0435\u0454\u0441\u0442\u0440\u0443\u0432\u0430\u0442\u0438\u0441\u044f \u0447\u0435\u0440\u0435\u0437 Google',
      'sk': 'Registrovat cez Google',
    },
    'common_skip': {
      'en': 'Skip',
      'uk': '\u041f\u0440\u043e\u043f\u0443\u0441\u0442\u0438\u0442\u0438',
      'sk': 'Preskocit',
    },
    'common_cancel': {
      'en': 'Cancel',
      'uk': '\u0421\u043a\u0430\u0441\u0443\u0432\u0430\u0442\u0438',
      'sk': 'Zrusit',
    },
    'common_create': {
      'en': 'Create',
      'uk': '\u0421\u0442\u0432\u043e\u0440\u0438\u0442\u0438',
      'sk': 'Vytvorit',
    },
    'common_delete': {
      'en': 'Delete',
      'uk': '\u0412\u0438\u0434\u0430\u043b\u0438\u0442\u0438',
      'sk': 'Odstranit',
    },
    'sidebar_chat': {
      'en': 'Chat',
      'uk': 'Чат',
      'sk': 'Chat',
    },
    'sidebar_code': {
      'en': 'Code',
      'uk': 'Код',
      'sk': 'Kód',
    },
    'sidebar_work': {
      'en': 'Work',
      'uk': 'Робота',
      'sk': 'Práca',
    },
    'work_greeting': {
      'en': 'Work and automate your tasks',
      'uk': 'Працюйте і автоматизуйте працю',
      'sk': 'Pracujte a automatizujte prácu',
    },
    'work_title': {
      'en': 'Work',
      'uk': 'Робота',
      'sk': 'Práca',
    },
    'work_new_session': {
      'en': 'New work session',
      'uk': 'Нова робоча сесія',
      'sk': 'Nové pracovné sedenie',
    },
    'sidebar_new_chat': {
      'en': 'New chat',
      'uk': 'Новий чат',
      'sk': 'Novy chat',
    },
    'sidebar_temporary_chat': {
      'en': 'Temporary chat',
      'uk':
          'Тимчасовий чат',
      'sk': 'Docasny chat',
    },
    'sidebar_chat_mode': {
      'en': 'Chat mode',
      'uk': 'Режим чату',
      'sk': 'Rezim chatu',
    },
    'sidebar_chat_history': {
      'en': 'Chat history',
      'uk':
          'Історія чатів',
      'sk': 'Historia chatov',
    },
    'sidebar_projects': {
      'en': 'Projects',
      'uk': 'Проєкти',
      'sk': 'Projekty',
    },
    'sidebar_create_project': {
      'en': 'Create project',
      'uk':
          'Створити проєкт',
      'sk': 'Vytvorit projekt',
    },
    'sidebar_no_chats': {
      'en': 'No chats yet',
      'uk':
          'Чатів поки немає',
      'sk': 'Zatial ziadne chaty',
    },
    'sidebar_settings': {
      'en': 'Settings',
      'uk':
          'Налаштування',
      'sk': 'Nastavenia',
    },
    'sidebar_history': {
      'en': 'History',
      'uk': 'Історія',
      'sk': 'Historia',
    },
    'sidebar_code_studio': {
      'en': 'Code',
      'uk': 'Код',
      'sk': 'Kód',
    },
    'sidebar_oleksandr_test': {
      'en': 'Connectors',
      'uk': 'Конектори',
      'sk': 'Connectors',
    },
  };

  static String of(String key, String language) {
    final entry = _values[key];
    if (entry == null) {
      return key;
    }
    return entry[language] ?? entry['en'] ?? key;
  }
}
