import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../shared/providers/app_bootstrap_provider.dart';

class TranslatorScreen extends ConsumerStatefulWidget {
  const TranslatorScreen({super.key});

  @override
  ConsumerState<TranslatorScreen> createState() => _TranslatorScreenState();
}

class _TranslatorScreenState extends ConsumerState<TranslatorScreen> {
  final sourceController = TextEditingController();
  final translatedController = TextEditingController();
  bool loading = false;

  @override
  void dispose() {
    sourceController.dispose();
    translatedController.dispose();
    super.dispose();
  }

  Future<void> _translate() async {
    final text = sourceController.text.trim();
    if (text.isEmpty || loading) {
      return;
    }

    setState(() => loading = true);
    try {
      final from = ref.read(selectedTranslateFromProvider);
      final to = ref.read(selectedTranslateToProvider);
      final translated = await ref
          .read(aiProviderClientProvider)
          .translate(text: text, from: from, to: to);
      translatedController.text = translated;
    } catch (error) {
      translatedController.text = 'Translate failed: $error';
    } finally {
      setState(() => loading = false);
    }
  }

  void _resetTranslator() {
    sourceController.clear();
    translatedController.clear();
    if (!mounted) {
      return;
    }
    setState(() => loading = false);
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<int>(translatorResetCounterProvider, (previous, next) {
      if (previous != null && previous != next) {
        _resetTranslator();
      }
    });
    final from = ref.watch(selectedTranslateFromProvider);
    final to = ref.watch(selectedTranslateToProvider);

    return ListView(
      padding: const EdgeInsets.all(14),
      children: [
        Row(
          children: [
            Expanded(
              child: DropdownButtonFormField<String>(
                initialValue: from,
                decoration: const InputDecoration(labelText: 'From'),
                items: const [
                  DropdownMenuItem(value: 'uk', child: Text('Ukrainian')),
                  DropdownMenuItem(value: 'en', child: Text('English')),
                  DropdownMenuItem(value: 'sk', child: Text('Slovak')),
                  DropdownMenuItem(value: 'de', child: Text('German')),
                ],
                onChanged: (value) {
                  if (value != null) {
                    ref.read(selectedTranslateFromProvider.notifier).state =
                        value;
                  }
                },
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: DropdownButtonFormField<String>(
                initialValue: to,
                decoration: const InputDecoration(labelText: 'To'),
                items: const [
                  DropdownMenuItem(value: 'uk', child: Text('Ukrainian')),
                  DropdownMenuItem(value: 'en', child: Text('English')),
                  DropdownMenuItem(value: 'sk', child: Text('Slovak')),
                  DropdownMenuItem(value: 'de', child: Text('German')),
                ],
                onChanged: (value) {
                  if (value != null) {
                    ref.read(selectedTranslateToProvider.notifier).state =
                        value;
                  }
                },
              ),
            ),
            const SizedBox(width: 10),
            FilledButton(
              onPressed: loading ? null : _translate,
              child: loading
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Text('Translate'),
            ),
          ],
        ),
        const SizedBox(height: 12),
        TextField(
          controller: sourceController,
          maxLines: 8,
          decoration: const InputDecoration(hintText: 'Source text'),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: translatedController,
          maxLines: 8,
          readOnly: true,
          decoration: const InputDecoration(hintText: 'Translated text'),
        ),
      ],
    );
  }
}
