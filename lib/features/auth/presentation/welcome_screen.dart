import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../shared/providers/app_bootstrap_provider.dart';

class WelcomeScreen extends ConsumerStatefulWidget {
  const WelcomeScreen({super.key});

  @override
  ConsumerState<WelcomeScreen> createState() => _WelcomeScreenState();
}

class _WelcomeScreenState extends ConsumerState<WelcomeScreen> {
  bool loading = false;

  Future<void> _skip() async {
    await setAppLanguage(ref, ref.read(appLanguageProvider));
  }

  Future<void> _signIn() async {
    if (loading) {
      return;
    }
    setState(() => loading = true);
    try {
      await ref.read(authRepositoryProvider).signInGoogle();
      await refreshAuthUser(ref);
      await setAppLanguage(ref, ref.read(appLanguageProvider));
    } catch (error) {
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Sign in failed: $error')));
    } finally {
      if (mounted) {
        setState(() => loading = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final language = ref.watch(appLanguageProvider);
    return Scaffold(
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: Card(
            margin: const EdgeInsets.all(20),
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Welcome to OleksandrAi',
                    style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 10),
                  const Text('Select app language'),
                  const SizedBox(height: 8),
                  SegmentedButton<String>(
                    segments: const [
                      ButtonSegment(value: 'en', label: Text('English')),
                      ButtonSegment(value: 'uk', label: Text('Українська')),
                      ButtonSegment(value: 'sk', label: Text('Slovenčina')),
                    ],
                    selected: {language},
                    onSelectionChanged: (selection) {
                      if (selection.isNotEmpty) {
                        ref.read(appLanguageProvider.notifier).state =
                            selection.first;
                      }
                    },
                  ),
                  const SizedBox(height: 14),
                  const Text(
                    'You can register now or skip and continue in guest mode.',
                  ),
                  const SizedBox(height: 14),
                  FilledButton.icon(
                    onPressed: loading ? null : _signIn,
                    icon: loading
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.login_rounded),
                    label: const Text('Register with Google'),
                  ),
                  const SizedBox(height: 8),
                  OutlinedButton(
                    onPressed: loading ? null : _skip,
                    child: const Text('Skip'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
