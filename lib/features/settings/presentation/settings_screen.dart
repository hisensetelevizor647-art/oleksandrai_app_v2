import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../shared/providers/app_bootstrap_provider.dart';
import '../../auth/presentation/auth_screen.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final api = ref.watch(apiSettingsProvider);
    final authUser = ref.watch(authUserProvider).value;
    final manifest = ref.watch(parityManifestProvider);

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
                      : 'Signed in as ${authUser.email ?? authUser.uid}',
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
                      child: Text(
                        authUser == null ? 'Sign in' : 'Manage account',
                      ),
                    ),
                    const SizedBox(width: 10),
                    if (authUser != null)
                      OutlinedButton(
                        onPressed: () =>
                            ref.read(authRepositoryProvider).signOut(),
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
                const Text('App Preferences'),
                SwitchListTile(
                  title: const Text('Compact mode'),
                  value: ref.watch(compactModeProvider),
                  onChanged: (v) =>
                      ref.read(compactModeProvider.notifier).state = v,
                ),
                SwitchListTile(
                  title: const Text('Assistant mode'),
                  value: ref.watch(assistantModeProvider),
                  onChanged: (v) =>
                      ref.read(assistantModeProvider.notifier).state = v,
                ),
                ListTile(
                  title: const Text('Theme'),
                  subtitle: const Text('Switch between light and dark theme'),
                  trailing: IconButton(
                    onPressed: () =>
                        ref.read(themeModeProvider.notifier).toggle(),
                    icon: const Icon(Icons.brightness_6_rounded),
                  ),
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
                const Text('Web parity manifest'),
                const SizedBox(height: 8),
                Text(
                  'Generated: ${manifest.generatedAt.toLocal()} | Storage keys: ${manifest.storageKeys.length} | Models: ${manifest.modelProfiles.length}',
                ),
                const SizedBox(height: 12),
                const Divider(height: 1),
                const SizedBox(height: 12),
                const Text('API keys (client-side parity)'),
                const SizedBox(height: 8),
                api.when(
                  data: (settings) {
                    final entries = settings.keys.entries.toList()
                      ..sort((a, b) => a.key.compareTo(b.key));
                    return Column(
                      children: entries
                          .map(
                            (entry) => Padding(
                              padding: const EdgeInsets.only(bottom: 10),
                              child: _ApiField(
                                title: entry.key,
                                value: entry.value,
                                onSubmitted: (value) {
                                  ref
                                      .read(apiSettingsProvider.notifier)
                                      .setKey(entry.key, value);
                                },
                              ),
                            ),
                          )
                          .toList(),
                    );
                  },
                  loading: () => const Padding(
                    padding: EdgeInsets.all(8),
                    child: LinearProgressIndicator(),
                  ),
                  error: (error, _) => Text('Failed to load settings: $error'),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _ApiField extends StatefulWidget {
  const _ApiField({
    required this.title,
    required this.value,
    required this.onSubmitted,
  });

  final String title;
  final String value;
  final ValueChanged<String> onSubmitted;

  @override
  State<_ApiField> createState() => _ApiFieldState();
}

class _ApiFieldState extends State<_ApiField> {
  late final TextEditingController controller;

  @override
  void initState() {
    super.initState();
    controller = TextEditingController(text: widget.value);
  }

  @override
  void didUpdateWidget(covariant _ApiField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.value != widget.value && controller.text != widget.value) {
      controller.text = widget.value;
    }
  }

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: controller,
      obscureText: true,
      decoration: InputDecoration(
        labelText: widget.title,
        suffixIcon: IconButton(
          onPressed: () => widget.onSubmitted(controller.text),
          icon: const Icon(Icons.save_rounded),
        ),
      ),
      onSubmitted: widget.onSubmitted,
    );
  }
}
