import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/constants/web_storage_keys.dart';
import '../../../core/models/ai_model_profile.dart';
import '../../../shared/providers/app_bootstrap_provider.dart';

class ImagesScreen extends ConsumerStatefulWidget {
  const ImagesScreen({super.key});

  @override
  ConsumerState<ImagesScreen> createState() => _ImagesScreenState();
}

class _ImagesScreenState extends ConsumerState<ImagesScreen> {
  final promptController = TextEditingController();
  final styles = const [
    'sketch',
    'festive',
    'dramatic',
    'plush',
    'bobblehead',
    'doll',
  ];

  String selectedStyle = '';
  String selectedAspect = '1:1';
  bool loading = false;
  List<String> history = const [];

  @override
  void initState() {
    super.initState();
    _loadHistory();
  }

  Future<void> _loadHistory() async {
    final storage = ref.read(appStorageProvider);
    final raw = await storage.getString(WebStorageKeys.imageHistory);
    if (raw == null || raw.isEmpty) {
      return;
    }

    final decoded = jsonDecode(raw);
    if (decoded is List) {
      setState(() {
        history = decoded.map((e) => e.toString()).toList();
      });
    }
  }

  Future<void> _generate() async {
    final prompt = promptController.text.trim();
    if (prompt.isEmpty || loading) {
      return;
    }

    setState(() => loading = true);
    try {
      final profiles = ref.read(modelProfilesProvider);
      final profile = AiModelProfile.byId(
        ref.read(selectedModelProvider),
        profiles: profiles,
      );
      final options = ref.read(imageModeOptionsProvider);
      final imageModel = options.contains(ref.read(selectedImageModelProvider))
          ? ref.read(selectedImageModelProvider)
          : options.first;
      final url = await ref
          .read(aiProviderClientProvider)
          .generateImage(
            prompt: prompt,
            imageModel: imageModel,
            style: selectedStyle,
            aspectRatio: selectedAspect,
            profile: profile,
          );

      final next = [url, ...history].take(40).toList();
      setState(() {
        history = next;
      });

      final storage = ref.read(appStorageProvider);
      await storage.setString(WebStorageKeys.imageHistory, jsonEncode(next));
    } catch (error) {
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Image generation failed: $error')),
      );
    } finally {
      setState(() => loading = false);
    }
  }

  @override
  void dispose() {
    promptController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final imageMode = ref.watch(selectedImageModelProvider);
    final imageModeOptions = ref.watch(imageModeOptionsProvider);
    final safeImageMode = imageModeOptions.contains(imageMode)
        ? imageMode
        : imageModeOptions.first;

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            children: [
              TextField(
                controller: promptController,
                minLines: 1,
                maxLines: 4,
                decoration: const InputDecoration(
                  hintText: 'Describe image you want to generate...',
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      initialValue: selectedAspect,
                      decoration: const InputDecoration(
                        labelText: 'Aspect ratio',
                      ),
                      items: const [
                        DropdownMenuItem(value: '1:1', child: Text('1:1')),
                        DropdownMenuItem(value: '16:9', child: Text('16:9')),
                        DropdownMenuItem(value: '9:16', child: Text('9:16')),
                        DropdownMenuItem(value: '4:3', child: Text('4:3')),
                      ],
                      onChanged: (value) {
                        if (value != null) {
                          setState(() => selectedAspect = value);
                        }
                      },
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      key: ValueKey('image-model-$safeImageMode'),
                      initialValue: safeImageMode,
                      decoration: const InputDecoration(labelText: 'Image model'),
                      items: imageModeOptions
                          .map(
                            (mode) => DropdownMenuItem(
                              value: mode,
                              child: Text(mode),
                            ),
                          )
                          .toList(growable: false),
                      onChanged: (value) {
                        if (value == null) {
                          return;
                        }
                        ref.read(selectedImageModelProvider.notifier).state =
                            value;
                        ref.read(parityStorageProvider).setImageMode(value);
                      },
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      initialValue: selectedStyle.isEmpty
                          ? null
                          : selectedStyle,
                      decoration: const InputDecoration(labelText: 'Style'),
                      items: [
                        const DropdownMenuItem(
                          value: '',
                          child: Text('Default'),
                        ),
                        ...styles.map(
                          (style) => DropdownMenuItem(
                            value: style,
                            child: Text(style),
                          ),
                        ),
                      ],
                      onChanged: (value) {
                        setState(() => selectedStyle = value ?? '');
                      },
                    ),
                  ),
                  const SizedBox(width: 10),
                  FilledButton.icon(
                    onPressed: loading ? null : _generate,
                    icon: loading
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.auto_fix_high_rounded),
                    label: const Text('Generate'),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              SizedBox(
                height: 74,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: styles.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 8),
                  itemBuilder: (context, index) {
                    final style = styles[index];
                    final selected = selectedStyle == style;
                    return GestureDetector(
                      onTap: () => setState(() => selectedStyle = style),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 120),
                        width: 120,
                        padding: const EdgeInsets.all(4),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: selected
                                ? Theme.of(context).colorScheme.primary
                                : Theme.of(context).dividerColor,
                          ),
                        ),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(9),
                          child: Image.asset(
                            'assets/web/styles/previews/style_$style.png',
                            fit: BoxFit.cover,
                            errorBuilder: (context, error, stackTrace) =>
                                Center(child: Text(style)),
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
        const Divider(height: 1),
        Expanded(
          child: GridView.builder(
            padding: const EdgeInsets.all(14),
            itemCount: history.length,
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 3,
              mainAxisSpacing: 10,
              crossAxisSpacing: 10,
              childAspectRatio: 1,
            ),
            itemBuilder: (context, index) {
              final item = history[index];
              return ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: Image.network(
                  item,
                  fit: BoxFit.cover,
                  errorBuilder: (context, error, stackTrace) => Container(
                    color: Theme.of(context).cardColor,
                    alignment: Alignment.center,
                    child: const Icon(Icons.broken_image_outlined),
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}
