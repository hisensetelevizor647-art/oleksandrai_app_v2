import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter/cupertino.dart';

import '../../../app/theme/app_theme.dart';
import '../../../core/constants/web_storage_keys.dart';
import '../../../core/utils/external_link_launcher.dart';
import '../../../shared/providers/app_bootstrap_provider.dart';
import '../../auth/presentation/auth_screen.dart';

class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  final customInstructionController = TextEditingController();
  bool customLoaded = false;

  @override
  void initState() {
    super.initState();
    _loadCustomInstruction();
  }

  @override
  void dispose() {
    customInstructionController.dispose();
    super.dispose();
  }

  Future<void> _loadCustomInstruction() async {
    final current = await ref
        .read(appStorageProvider)
        .getString(WebStorageKeys.customSystemPrompt);
    if (!mounted) {
      return;
    }
    customInstructionController.text = (current ?? '').trim();
    setState(() => customLoaded = true);
  }

  Future<void> _saveCustomInstruction() async {
    await ref
        .read(appStorageProvider)
        .setString(
          WebStorageKeys.customSystemPrompt,
          customInstructionController.text.trim(),
        );
    if (!mounted) {
      return;
    }
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('Custom instruction saved')));
  }

  @override
  Widget build(BuildContext context) {
    final authUser = ref.watch(authUserProvider);
    final themeMode = ref.watch(themeModeProvider);
    final language = ref.watch(appLanguageProvider);
    final accent = ref.watch(accentColorProvider);
    final assistantMode = ref.watch(assistantModeProvider);
    final languageLabel = switch (language) {
      'uk' => 'Українська',
      'sk' => 'Slovencina',
      _ => 'English',
    };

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
                const Text('Oleksandr services'),
                const SizedBox(height: 8),
                const Text('Open our other services in the in-app browser.'),
                const SizedBox(height: 10),
                FilledButton.icon(
                  onPressed: () => openExternalLink(
                    'https://oleksandraiservice.netlify.app/',
                  ),
                  icon: const Icon(CupertinoIcons.compass),
                  label: const Text('Try our other services'),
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
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Assistant mode'),
                  subtitle: const Text(
                    'Use OleksandrAi assistant controls across the app.',
                  ),
                  value: assistantMode,
                  onChanged: (value) async {
                    ref.read(assistantModeProvider.notifier).state = value;
                    await ref
                        .read(appStorageProvider)
                        .setBool(WebStorageKeys.assistantMode, value);
                  },
                ),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    OutlinedButton.icon(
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
                      icon: const Icon(CupertinoIcons.sparkles),
                      label: const Text('Assistant role'),
                    ),
                    OutlinedButton.icon(
                      onPressed: () async {
                        final ok = await ref
                            .read(assistantIntegrationServiceProvider)
                            .openDefaultAssistantSettings();
                        if (!context.mounted) {
                          return;
                        }
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                              ok
                                  ? 'Default assistant settings opened.'
                                  : 'Default assistant settings unavailable.',
                            ),
                          ),
                        );
                      },
                      icon: const Icon(CupertinoIcons.gear),
                      label: const Text('Default assistant settings'),
                    ),
                    OutlinedButton.icon(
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
                      icon: const Icon(CupertinoIcons.square_stack_3d_up),
                      label: const Text('Overlay permission'),
                    ),
                    OutlinedButton.icon(
                      onPressed: () async {
                        await ref
                            .read(assistantIntegrationServiceProvider)
                            .openOverlayPrompt();
                      },
                      icon: const Icon(CupertinoIcons.compass),
                      label: const Text('Open prompt'),
                    ),
                    OutlinedButton.icon(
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
                      icon: const Icon(CupertinoIcons.rectangle_grid_2x2),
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
                const Text('Accent color'),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: oaAccentOptions
                      .map((color) {
                        final selected = accent == color;
                        return InkWell(
                          borderRadius: BorderRadius.circular(8),
                          onTap: () async {
                            ref.read(accentColorProvider.notifier).state =
                                color;
                            await persistAccent(ref);
                          },
                          child: Container(
                            width: 34,
                            height: 34,
                            decoration: BoxDecoration(
                              color: oaAccentColorFromValue(color),
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(
                                width: selected ? 2.5 : 1.2,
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
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(CupertinoIcons.device_phone_portrait),
                  title: Text(languageLabel),
                  subtitle: const Text('Selected from the device language.'),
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
                const Text('Custom instructions'),
                const SizedBox(height: 8),
                const Text(
                  'These instructions are appended after OleksandrCorp company rules.',
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: customInstructionController,
                  minLines: 2,
                  maxLines: 6,
                  enabled: customLoaded,
                  decoration: const InputDecoration(
                    hintText:
                        'Example: Always reply concise, with code-first solutions.',
                  ),
                ),
                const SizedBox(height: 8),
                Align(
                  alignment: Alignment.centerRight,
                  child: FilledButton.icon(
                    onPressed: customLoaded ? _saveCustomInstruction : null,
                    icon: const Icon(CupertinoIcons.square_arrow_down),
                    label: const Text('Save instruction'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
