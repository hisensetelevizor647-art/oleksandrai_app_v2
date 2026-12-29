import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/enums/app_mode.dart';
import 'oa_icons.dart';

class ModeSwitchPopup extends StatelessWidget {
  const ModeSwitchPopup({
    super.key,
    required this.currentMode,
    this.language = 'uk',
  });

  final AppMode currentMode;
  final String language;

  static Future<void> show(
    BuildContext context, {
    required AppMode currentMode,
    String language = 'uk',
  }) {
    final topPadding = MediaQuery.paddingOf(context).top + kToolbarHeight + 4;

    return showGeneralDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Close mode switcher',
      barrierColor: Colors.black.withValues(alpha: 0.32),
      transitionDuration: const Duration(milliseconds: 200),
      transitionBuilder: (context, animation, secondaryAnimation, child) {
        final curved = CurvedAnimation(parent: animation, curve: Curves.easeOutCubic);
        return FadeTransition(
          opacity: curved,
          child: ScaleTransition(
            scale: Tween<double>(begin: 0.95, end: 1.0).animate(curved),
            alignment: Alignment.topCenter,
            child: child,
          ),
        );
      },
      pageBuilder: (dialogContext, animation, secondaryAnimation) {
        return Stack(
          children: [
            Positioned(
              top: topPadding,
              left: 16,
              right: 16,
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 360),
                  child: ModeSwitchPopup(
                    currentMode: currentMode,
                    language: language,
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  String _tr(String key) {
    const map = <String, Map<String, String>>{
      'title': {'uk': 'Режими OleksandrAi', 'en': 'OleksandrAi Modes', 'sk': 'Režimy OleksandrAi'},
      'chat': {'uk': 'Чат', 'en': 'Chat', 'sk': 'Chat'},
      'chat_sub': {'uk': 'Асистент та швидкі відповіді', 'en': 'Assistant and fast replies', 'sk': 'Asistent a rýchle odpovede'},
      'work': {'uk': 'Work', 'en': 'Work', 'sk': 'Work'},
      'work_sub': {'uk': 'Документи, полотно та інтерактивні застосунки', 'en': 'Documents, canvas & interactive apps', 'sk': 'Dokumenty, plátno a interaktívne aplikácie'},
      'code': {'uk': 'Редактор коду', 'en': 'Code Editor', 'sk': 'Editor kódu'},
      'code_sub': {'uk': 'Код з живим переглядом', 'en': 'Code with live preview', 'sk': 'Kód so živým náhľadom'},
      'learn': {'uk': 'Learn Mode', 'en': 'Learn Mode', 'sk': 'Learn Mode'},
      'learn_sub': {'uk': 'Блокноти, джерела та студія', 'en': 'Notebooks, sources & studio', 'sk': 'Zošity, zdroje a štúdio'},
    };
    return map[key]?[language] ?? map[key]?['en'] ?? key;
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = isDark ? const Color(0xFF09090B) : const Color(0xFFFFFFFF);
    final border = isDark ? const Color(0xFF27272A) : const Color(0xFFE4E4E7);
    final fg = isDark ? const Color(0xFFFAFAFA) : const Color(0xFF09090B);
    final muted = isDark ? const Color(0xFFA1A1AA) : const Color(0xFF52525B);
    final activeBg = isDark ? const Color(0xFF18181B) : const Color(0xFFF4F4F5);

    final primaryModes = [
      (mode: AppMode.chat, title: _tr('chat'), subtitle: _tr('chat_sub'), svg: OaIcons.newChat),
      (mode: AppMode.work, title: _tr('work'), subtitle: _tr('work_sub'), svg: OaIcons.work),
      (mode: AppMode.code, title: _tr('code'), subtitle: _tr('code_sub'), svg: OaIcons.codeEditor),
      (mode: AppMode.learn, title: _tr('learn'), subtitle: _tr('learn_sub'), svg: OaIcons.learnMode),
    ];

    return Container(
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: border),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.55 : 0.12),
            blurRadius: 28,
            offset: const Offset(0, 12),
          ),
        ],
      ),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
      child: Material(
        color: Colors.transparent,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 2, 10, 8),
              child: Row(
                children: [
                  ClipOval(
                    child: Image.asset(
                      'assets/branding/logo_square.png',
                      width: 20,
                      height: 20,
                      fit: BoxFit.cover,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    _tr('title'),
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: muted,
                    ),
                  ),
                ],
              ),
            ),
            ...primaryModes.map((item) {
              final isSelected = item.mode == currentMode;
              return Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: InkWell(
                  borderRadius: BorderRadius.circular(14),
                  onTap: () {
                    Navigator.of(context).pop();
                    if (!isSelected) {
                      context.go(item.mode.route);
                    }
                  },
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    decoration: BoxDecoration(
                      color: isSelected ? activeBg : Colors.transparent,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: isSelected ? fg.withValues(alpha: 0.25) : Colors.transparent,
                      ),
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 36,
                          height: 36,
                          decoration: BoxDecoration(
                            color: isSelected ? fg : activeBg,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Center(
                            child: OaIcons.icon(
                              item.svg,
                              size: 18,
                              color: isSelected ? bg : fg,
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                item.title,
                                style: TextStyle(
                                  fontSize: 14.5,
                                  fontWeight: isSelected ? FontWeight.w700 : FontWeight.w600,
                                  color: fg,
                                ),
                              ),
                              Text(
                                item.subtitle,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(fontSize: 11.5, color: muted),
                              ),
                            ],
                          ),
                        ),
                        if (isSelected)
                          OaIcons.icon(OaIcons.check, size: 18, color: fg),
                      ],
                    ),
                  ),
                ),
              );
            }),
          ],
        ),
      ),
    );
  }
}
