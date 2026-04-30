import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/localization/app_strings.dart';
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
    final t = (String key) => AppStrings.of(key, language);
    return Scaffold(
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: Card(
            margin: const EdgeInsets.all(20),
            child: Padding(
              padding: const EdgeInsets.all(22),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    t('welcome_title'),
                    style: Theme.of(context).textTheme.headlineMedium,
                  ),
                  const SizedBox(height: 10),
                  Text(t('welcome_choose_language')),
                  const SizedBox(height: 8),
                  SegmentedButton<String>(
                    segments: [
                      ButtonSegment(value: 'en', label: Text(t('lang_en'))),
                      ButtonSegment(value: 'uk', label: Text(t('lang_uk'))),
                      ButtonSegment(value: 'sk', label: Text(t('lang_sk'))),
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
                  Text(t('welcome_register_or_skip')),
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
                    label: Text(t('welcome_register_google')),
                  ),
                  const SizedBox(height: 8),
                  OutlinedButton(
                    onPressed: loading ? null : _skip,
                    child: Text(t('common_skip')),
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
