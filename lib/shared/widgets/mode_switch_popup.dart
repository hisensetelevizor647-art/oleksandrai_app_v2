import 'dart:ui';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/enums/app_mode.dart';
import '../../core/models/ai_model_profile.dart';
import '../providers/app_bootstrap_provider.dart';

class ModeSwitchPopup extends ConsumerWidget {
  const ModeSwitchPopup({
    super.key,
    required this.currentMode,
  });

  final AppMode currentMode;

  static Future<void> show(BuildContext context, {required AppMode currentMode}) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) => ModeSwitchPopup(currentMode: currentMode),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final primaryModes = [
      (
        mode: AppMode.chat,
        title: 'Чат',
        subtitle: 'Миттєві відповіді, запитання, веб-пошук',
        icon: CupertinoIcons.sparkles,
        selectedIcon: CupertinoIcons.sparkles,
        accentColor: const Color(0xFF3B82F6),
      ),
      (
        mode: AppMode.work,
        title: 'Ворк',
        subtitle: 'Робочий асистент, Агент 4.0 та Канвас',
        icon: CupertinoIcons.briefcase,
        selectedIcon: CupertinoIcons.briefcase_fill,
        accentColor: const Color(0xFF10B981),
      ),
      (
        mode: AppMode.code,
        title: 'Код',
        subtitle: 'Студія кодингу, прев\'ю та виконання',
        icon: CupertinoIcons.chevron_left_slash_chevron_right,
        selectedIcon: CupertinoIcons.chevron_left_slash_chevron_right,
        accentColor: const Color(0xFF8B5CF6),
      ),
      (
        mode: AppMode.learn,
        title: 'Learn Studio',
        subtitle: 'Блокноти, ресурси, тести та аналіз PDF',
        icon: CupertinoIcons.book,
        selectedIcon: CupertinoIcons.book_fill,
        accentColor: const Color(0xFFF59E0B),
      ),
    ];

    final selectedModelId = ref.watch(selectedModelProvider);
    final profiles = ref.watch(modelProfilesProvider);
    final currentProfile = AiModelProfile.byId(selectedModelId, profiles: profiles);

    return ClipRRect(
      borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
        child: Container(
          decoration: BoxDecoration(
            color: isDark
                ? scheme.surface.withValues(alpha: 0.92)
                : scheme.surface.withValues(alpha: 0.95),
            borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
            border: Border.all(
              color: scheme.outlineVariant.withValues(alpha: 0.35),
            ),
          ),
          padding: const EdgeInsets.fromLTRB(18, 6, 18, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  ClipOval(
                    child: Image.asset(
                      'assets/branding/logo_square.png',
                      width: 26,
                      height: 26,
                      fit: BoxFit.cover,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Text(
                    'Режими OleksandrAi',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                      color: scheme.onSurface,
                    ),
                  ),
                  const Spacer(),
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close_rounded, size: 22),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              ...primaryModes.map((item) {
                final active = currentMode == item.mode;
                return Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Material(
                    color: Colors.transparent,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(20),
                      onTap: () {
                        Navigator.of(context).pop();
                        if (currentMode != item.mode) {
                          context.go(item.mode.route);
                        }
                      },
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 180),
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: active
                              ? item.accentColor.withValues(alpha: isDark ? 0.22 : 0.12)
                              : (isDark
                                  ? scheme.surfaceContainerHigh.withValues(alpha: 0.4)
                                  : scheme.surfaceContainerHighest.withValues(alpha: 0.5)),
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(
                            color: active
                                ? item.accentColor.withValues(alpha: 0.7)
                                : scheme.outlineVariant.withValues(alpha: 0.3),
                            width: active ? 1.8 : 1,
                          ),
                        ),
                        child: Row(
                          children: [
                            Container(
                              width: 44,
                              height: 44,
                              decoration: BoxDecoration(
                                color: active
                                    ? item.accentColor
                                    : (isDark
                                        ? scheme.surfaceContainerHighest
                                        : scheme.surface),
                                shape: BoxShape.circle,
                                boxShadow: active
                                    ? [
                                        BoxShadow(
                                          color: item.accentColor.withValues(alpha: 0.4),
                                          blurRadius: 10,
                                        ),
                                      ]
                                    : null,
                              ),
                              child: Center(
                                child: Icon(
                                  active ? item.selectedIcon : item.icon,
                                  color: active
                                      ? Colors.white
                                      : scheme.onSurfaceVariant,
                                  size: 22,
                                ),
                              ),
                            ),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Text(
                                        item.title,
                                        style: TextStyle(
                                          fontSize: 16,
                                          fontWeight: FontWeight.w700,
                                          color: active
                                              ? (isDark ? Colors.white : scheme.onSurface)
                                              : scheme.onSurface,
                                        ),
                                      ),
                                      if (active) ...[
                                        const SizedBox(width: 8),
                                        Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                                          decoration: BoxDecoration(
                                            color: item.accentColor,
                                            borderRadius: BorderRadius.circular(999),
                                          ),
                                          child: const Text(
                                            'Активний',
                                            style: TextStyle(
                                              color: Colors.white,
                                              fontSize: 10,
                                              fontWeight: FontWeight.bold,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    item.subtitle,
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: scheme.onSurfaceVariant,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Icon(
                              CupertinoIcons.chevron_right,
                              size: 16,
                              color: active ? item.accentColor : scheme.onSurfaceVariant.withValues(alpha: 0.5),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                );
              }),
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: isDark
                      ? scheme.surfaceContainerHigh.withValues(alpha: 0.5)
                      : scheme.surfaceContainerLowest,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(
                    color: scheme.outlineVariant.withValues(alpha: 0.3),
                  ),
                ),
                child: Row(
                  children: [
                    Icon(CupertinoIcons.slider_horizontal_3, size: 18, color: scheme.primary),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Поточна модель ШІ',
                            style: TextStyle(fontSize: 11, fontWeight: FontWeight.w500),
                          ),
                          Text(
                            currentProfile.displayName,
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                              color: scheme.primary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    TextButton(
                      onPressed: () {
                        Navigator.of(context).pop();
                        // Allows picking 4.0 models directly
                        _showQuickModelPicker(context, ref);
                      },
                      child: const Text('Змінити'),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  static void _showQuickModelPicker(BuildContext context, WidgetRef ref) {
    final profiles = ref.read(modelProfilesProvider);
    final selectedId = ref.read(selectedModelProvider);

    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 18, vertical: 8),
              child: Text(
                'Вибір моделі ШІ',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
              ),
            ),
            ...profiles.take(6).map((p) => ListTile(
              leading: Icon(
                p.id == selectedId
                    ? CupertinoIcons.checkmark_circle_fill
                    : CupertinoIcons.circle,
                color: Theme.of(context).colorScheme.primary,
              ),
              title: Text(p.displayName),
              subtitle: Text('${p.provider.name.toUpperCase()} • ${p.modelName}'),
              onTap: () {
                ref.read(selectedModelProvider.notifier).state = p.id;
                ref.read(parityStorageProvider).setAiMode(p.id);
                Navigator.of(ctx).pop();
              },
            )),
          ],
        ),
      ),
    );
  }
}
