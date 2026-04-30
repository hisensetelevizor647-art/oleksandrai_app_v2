import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/localization/app_strings.dart';
import '../../../shared/providers/app_bootstrap_provider.dart';
import '../../auth/presentation/auth_screen.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final authUser = ref.watch(authUserProvider);
    final themeMode = ref.watch(themeModeProvider);
    final language = ref.watch(appLanguageProvider);
    final accent = ref.watch(accentColorProvider);
    final t = (String key) => AppStrings.of(key, language);

    const accentOptions = <int>[
      0xFF000000,
      0xFF1565C0,
      0xFF2E7D32,
      0xFF6A1B9A,
      0xFFEF6C00,
      0xFF00897B,
    ];

    return ListView(
      padding: const EdgeInsets.all(14),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Profile & Auth'),
                const SizedBox(height: 8),
                Text(
                  authUser == null
                      ? 'Guest mode (usage limits apply)'
                      : 'Signed in as ${authUser.email}',
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    FilledButton(
                      onPressed: () {
                        Navigator.of(context).push(
                          MaterialPageRoute(builder: (_) => const AuthScreen()),
                        );
                      },
                      child: Text(authUser == null ? 'Sign in' : 'Manage'),
                    ),
                    const SizedBox(width: 10),
                    if (authUser != null)
                      OutlinedButton(
                        onPressed: () async {
                          await ref.read(authRepositoryProvider).signOut();
                          await refreshAuthUser(ref);
                        },
                        child: const Text('Sign out'),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Assistant integrations'),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    FilledButton.tonalIcon(
                      onPressed: () async {
                        final ok = await ref
                            .read(assistantIntegrationServiceProvider)
                            .requestAssistantRole();
                        if (!context.mounted) {
                          return;
                        }
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                              ok
                                  ? 'Assistant role request opened.'
                                  : 'Assistant role unavailable on this device.',
                            ),
                          ),
                        );
                      },
                      icon: const Icon(Icons.assistant_rounded),
                      label: const Text('Assistant role'),
                    ),
                    FilledButton.tonalIcon(
                      onPressed: () async {
                        final granted = await ref
                            .read(assistantIntegrationServiceProvider)
                            .requestOverlayPermission();
                        if (!context.mounted) {
                          return;
                        }
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                              granted
                                  ? 'Overlay permission is granted.'
                                  : 'Overlay permission screen opened.',
                            ),
                          ),
                        );
                      },
                      icon: const Icon(Icons.layers_rounded),
                      label: const Text('Overlay permission'),
                    ),
                    FilledButton.tonalIcon(
                      onPressed: () async {
                        await ref
                            .read(assistantIntegrationServiceProvider)
                            .openOverlayPrompt();
                      },
                      icon: const Icon(Icons.open_in_new_rounded),
                      label: const Text('Open prompt'),
                    ),
                    FilledButton.tonalIcon(
                      onPressed: () async {
                        final ok = await ref
                            .read(assistantIntegrationServiceProvider)
                            .requestQuickSettingsTile();
                        if (!context.mounted) {
                          return;
                        }
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                              ok
                                  ? 'Quick Settings tile request opened.'
                                  : 'Quick Settings tile can be added manually from system panel.',
                            ),
                          ),
                        );
                      },
                      icon: const Icon(Icons.dashboard_customize_outlined),
                      label: const Text('Quick tile'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Appearance'),
                const SizedBox(height: 10),
                DropdownButtonFormField<ThemeMode>(
                  initialValue: themeMode,
                  decoration: const InputDecoration(labelText: 'Theme'),
                  items: const [
                    DropdownMenuItem(
                      value: ThemeMode.system,
                      child: Text('System'),
                    ),
                    DropdownMenuItem(
                      value: ThemeMode.light,
                      child: Text('Light'),
                    ),
                    DropdownMenuItem(
                      value: ThemeMode.dark,
                      child: Text('Dark'),
                    ),
                  ],
                  onChanged: (value) {
                    if (value != null) {
                      ref.read(themeModeProvider.notifier).setMode(value);
                    }
                  },
                ),
                const SizedBox(height: 10),
                const Text('Material color'),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: accentOptions
                      .map((color) {
                        final selected = accent == color;
                        return InkWell(
                          borderRadius: BorderRadius.circular(100),
                          onTap: () async {
                            ref.read(accentColorProvider.notifier).state =
                                color;
                            await persistAccent(ref);
                          },
                          child: Container(
                            width: 34,
                            height: 34,
                            decoration: BoxDecoration(
                              color: _accentFromValue(color),
                              shape: BoxShape.circle,
                              border: Border.all(
                                width: selected ? 3 : 1.2,
                                color: selected
                                    ? Theme.of(context).colorScheme.onSurface
                                    : Theme.of(
                                        context,
                                      ).colorScheme.outlineVariant,
                              ),
                            ),
                          ),
                        );
                      })
                      .toList(growable: false),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Language'),
                const SizedBox(height: 8),
                SegmentedButton<String>(
                  segments: [
                    ButtonSegment(value: 'en', label: Text(t('lang_en'))),
                    ButtonSegment(value: 'uk', label: Text(t('lang_uk'))),
                    ButtonSegment(value: 'sk', label: Text(t('lang_sk'))),
                  ],
                  selected: {language},
                  onSelectionChanged: (selection) async {
                    if (selection.isNotEmpty) {
                      await setAppLanguage(ref, selection.first);
                    }
                  },
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

dynamic _accentFromValue(int value) {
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
