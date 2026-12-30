import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:image_picker/image_picker.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:speech_to_text/speech_to_text.dart';

import '../../../core/localization/app_strings.dart';
import '../../../shared/providers/app_bootstrap_provider.dart';
import '../../../shared/widgets/oa_icons.dart';

class _TranslatorAttachment {
  const _TranslatorAttachment({
    required this.name,
    required this.mimeType,
    this.bytes,
    this.base64Data,
    this.textContent,
  });

  final String name;
  final String mimeType;
  final Uint8List? bytes;
  final String? base64Data;
  final String? textContent;

  bool get isImage => bytes != null && base64Data != null;
}

class TranslatorScreen extends ConsumerStatefulWidget {
  const TranslatorScreen({super.key});

  @override
  ConsumerState<TranslatorScreen> createState() => _TranslatorScreenState();
}

class _TranslatorScreenState extends ConsumerState<TranslatorScreen> {
  final sourceController = TextEditingController();
  final translatedController = TextEditingController();
  final imagePicker = ImagePicker();
  final speech = SpeechToText();
  final tts = FlutterTts();

  final List<_TranslatorAttachment> attachments = [];
  bool loading = false;
  bool micListening = false;
  bool speaking = false;

  @override
  void initState() {
    super.initState();
    tts.setCompletionHandler(() {
      if (mounted) setState(() => speaking = false);
    });
    tts.setCancelHandler(() {
      if (mounted) setState(() => speaking = false);
    });
  }

  @override
  void dispose() {
    tts.stop();
    speech.stop();
    sourceController.dispose();
    translatedController.dispose();
    super.dispose();
  }

  bool get _canTranslate =>
      !loading &&
      (sourceController.text.trim().isNotEmpty || attachments.isNotEmpty);

  Future<void> _translate() async {
    if (!_canTranslate) return;
    setState(() => loading = true);
    try {
      final from = ref.read(selectedTranslateFromProvider);
      final to = ref.read(selectedTranslateToProvider);
      final textFiles = attachments
          .where((a) => !a.isImage && (a.textContent ?? '').trim().isNotEmpty)
          .map((a) => '${a.name}:\n${a.textContent}')
          .join('\n\n');
      final combinedText = [
        sourceController.text.trim(),
        textFiles,
      ].where((s) => s.isNotEmpty).join('\n\n');
      final images = attachments
          .where((a) => a.isImage)
          .map((a) => (base64Data: a.base64Data!, mimeType: a.mimeType))
          .toList(growable: false);

      final translated = await ref
          .read(aiProviderClientProvider)
          .translateWithImages(
            text: combinedText,
            from: from,
            to: to,
            images: images,
          );
      if (mounted) {
        translatedController.text = translated;
      }
    } catch (error) {
      if (mounted) {
        translatedController.text = 'Translate failed: $error';
      }
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  void _resetTranslator() {
    sourceController.clear();
    translatedController.clear();
    attachments.clear();
    if (!mounted) return;
    setState(() {
      loading = false;
      speaking = false;
    });
  }

  void _swapLanguages() {
    final from = ref.read(selectedTranslateFromProvider);
    final to = ref.read(selectedTranslateToProvider);
    if (from == 'auto') return;
    ref.read(selectedTranslateFromProvider.notifier).state = to;
    ref.read(selectedTranslateToProvider.notifier).state = from;
    if (translatedController.text.trim().isNotEmpty) {
      final prevOut = translatedController.text;
      translatedController.text = sourceController.text;
      sourceController.text = prevOut;
    }
  }

  Future<void> _pickImage(ImageSource source) async {
    final picked = await imagePicker.pickImage(
      source: source,
      imageQuality: 85,
      maxWidth: 1600,
    );
    if (picked == null) return;
    final bytes = await picked.readAsBytes();
    final lower = picked.name.toLowerCase();
    final mime = lower.endsWith('.png')
        ? 'image/png'
        : lower.endsWith('.webp')
            ? 'image/webp'
            : 'image/jpeg';
    if (!mounted) return;
    setState(() {
      attachments.add(
        _TranslatorAttachment(
          name: picked.name,
          mimeType: mime,
          bytes: bytes,
          base64Data: base64Encode(bytes),
        ),
      );
    });
  }

  Future<void> _pickFiles() async {
    final res = await FilePicker.platform.pickFiles(
      allowMultiple: true,
      withData: true,
    );
    if (res == null) return;
    for (final file in res.files) {
      final bytes = file.bytes ??
          (file.path != null ? await File(file.path!).readAsBytes() : null);
      if (bytes == null) continue;
      final lower = file.name.toLowerCase();
      final isImg = lower.endsWith('.png') ||
          lower.endsWith('.jpg') ||
          lower.endsWith('.jpeg') ||
          lower.endsWith('.webp');
      if (isImg) {
        final mime = lower.endsWith('.png')
            ? 'image/png'
            : lower.endsWith('.webp')
                ? 'image/webp'
                : 'image/jpeg';
        if (mounted) {
          setState(() {
            attachments.add(
              _TranslatorAttachment(
                name: file.name,
                mimeType: mime,
                bytes: bytes,
                base64Data: base64Encode(bytes),
              ),
            );
          });
        }
      } else {
        final text = utf8.decode(bytes, allowMalformed: true);
        if (mounted) {
          setState(() {
            attachments.add(
              _TranslatorAttachment(
                name: file.name,
                mimeType: 'text/plain',
                textContent: text,
              ),
            );
          });
        }
      }
    }
  }

  Future<void> _pasteFromClipboard(String lang) async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final text = (data?.text ?? '').trim();
    if (text.isNotEmpty) {
      final cur = sourceController.text;
      sourceController.text = cur.isEmpty ? text : '$cur\n$text';
      setState(() {});
      return;
    }
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(AppStrings.of('tr_no_clipboard', lang))),
      );
    }
  }

  Future<void> _toggleMic() async {
    if (micListening) {
      await speech.stop();
      if (mounted) setState(() => micListening = false);
      return;
    }
    final perm = await Permission.microphone.request();
    if (!perm.isGranted) return;
    final ok = await speech.initialize();
    if (!ok || !mounted) return;
    setState(() => micListening = true);
    await speech.listen(
      onResult: (result) {
        if (!mounted) return;
        sourceController.text = result.recognizedWords;
        if (result.finalResult) {
          setState(() => micListening = false);
        } else {
          setState(() {});
        }
      },
    );
  }

  Future<void> _toggleSpeak() async {
    final text = translatedController.text.trim();
    if (text.isEmpty) return;
    if (speaking) {
      await tts.stop();
      if (mounted) setState(() => speaking = false);
      return;
    }
    final to = ref.read(selectedTranslateToProvider);
    final locale = switch (to) {
      'uk' => 'uk-UA',
      'sk' => 'sk-SK',
      'de' => 'de-DE',
      'pl' => 'pl-PL',
      'fr' => 'fr-FR',
      'es' => 'es-ES',
      _ => 'en-US',
    };
    await tts.setLanguage(locale);
    setState(() => speaking = true);
    await tts.speak(text);
  }

  String _langName(String code, String appLang) {
    return switch (code) {
      'auto' => AppStrings.of('tr_auto', appLang),
      'uk' => AppStrings.of('lang_uk', appLang),
      'en' => AppStrings.of('lang_en', appLang),
      'sk' => AppStrings.of('lang_sk', appLang),
      'de' => 'Deutsch',
      'pl' => 'Polski',
      'fr' => 'Français',
      'es' => 'Español',
      _ => code,
    };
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
    final appLang = ref.watch(appLanguageProvider);
    final t = (String key) => AppStrings.of(key, appLang);
    final scheme = Theme.of(context).colorScheme;
    final fromCodes = ['auto', 'uk', 'en', 'sk', 'de', 'pl', 'fr', 'es'];
    final toCodes = ['uk', 'en', 'sk', 'de', 'pl', 'fr', 'es'];
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final pageBg = isDark ? const Color(0xFF09090B) : Colors.white;

    return ColoredBox(
      color: pageBg,
      child: SafeArea(
        top: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 20),
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 0, 4, 10),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Row(
                      children: [
                        OaIcons.icon(
                          OaIcons.translator,
                          size: 19,
                          color: Theme.of(context).colorScheme.onSurface,
                        ),
                        const SizedBox(width: 8),
                        const Flexible(
                          child: Text(
                            'Translator',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: isDark ? const Color(0xFF18181B) : const Color(0xFFF4F4F5),
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(color: isDark ? Colors.white12 : Colors.black12),
                    ),
                    child: const Text(
                      '4.0 ultra',
                      maxLines: 1,
                      softWrap: false,
                      style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700),
                    ),
                  ),
                ],
              ),
            ),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: isDark ? const Color(0xFF121215) : Colors.white,
                borderRadius: BorderRadius.circular(26),
                border: Border.all(
                  color: isDark ? Colors.white12 : Colors.black12,
                ),
              ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Language selector pills + round swap button
              Row(
                children: [
                  Expanded(
                    child: Container(
                      height: 42,
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      decoration: BoxDecoration(
                        color: scheme.surfaceContainerHigh.withValues(alpha: 0.72),
                        borderRadius: BorderRadius.circular(9999),
                      ),
                      child: DropdownButtonHideUnderline(
                        child: DropdownButton<String>(
                          value: fromCodes.contains(from) ? from : 'uk',
                          isExpanded: true,
                          items: fromCodes
                              .map(
                                (c) => DropdownMenuItem(
                                  value: c,
                                  child: Text(
                                    _langName(c, appLang),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                                  ),
                                ),
                              )
                              .toList(growable: false),
                          onChanged: (v) {
                            if (v != null) {
                              ref.read(selectedTranslateFromProvider.notifier).state = v;
                            }
                          },
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  SizedBox.square(
                    dimension: 40,
                    child: IconButton.filledTonal(
                      tooltip: t('tr_swap'),
                      padding: EdgeInsets.zero,
                      style: IconButton.styleFrom(shape: const CircleBorder()),
                      onPressed: from == 'auto' ? null : _swapLanguages,
                      icon: const Icon(Icons.swap_horiz_rounded, size: 20),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Container(
                      height: 42,
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      decoration: BoxDecoration(
                        color: scheme.surfaceContainerHigh.withValues(alpha: 0.72),
                        borderRadius: BorderRadius.circular(9999),
                      ),
                      child: DropdownButtonHideUnderline(
                        child: DropdownButton<String>(
                          value: toCodes.contains(to) ? to : 'en',
                          isExpanded: true,
                          items: toCodes
                              .map(
                                (c) => DropdownMenuItem(
                                  value: c,
                                  child: Text(
                                    _langName(c, appLang),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                                  ),
                                ),
                              )
                              .toList(growable: false),
                          onChanged: (v) {
                            if (v != null) {
                              ref.read(selectedTranslateToProvider.notifier).state = v;
                            }
                          },
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),

              // Source input block (21dp) with attachment preview strip
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: scheme.surfaceContainerLow.withValues(alpha: 0.75),
                  borderRadius: BorderRadius.circular(21),
                  border: Border.all(
                    color: scheme.outlineVariant.withValues(alpha: 0.4),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (attachments.isNotEmpty) ...[
                      SizedBox(
                        height: 62,
                        child: ListView.separated(
                          scrollDirection: Axis.horizontal,
                          itemCount: attachments.length,
                          separatorBuilder: (_, _) => const SizedBox(width: 8),
                          itemBuilder: (context, index) {
                            final item = attachments[index];
                            return Stack(
                              children: [
                                if (item.isImage)
                                  ClipRRect(
                                    borderRadius: BorderRadius.circular(14),
                                    child: Image.memory(
                                      item.bytes!,
                                      width: 58,
                                      height: 58,
                                      fit: BoxFit.cover,
                                    ),
                                  )
                                else
                                  Container(
                                    height: 58,
                                    padding: const EdgeInsets.symmetric(horizontal: 10),
                                    decoration: BoxDecoration(
                                      color: scheme.primaryContainer.withValues(alpha: 0.55),
                                      borderRadius: BorderRadius.circular(14),
                                    ),
                                    child: Center(
                                      child: Text(
                                        item.name,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(fontSize: 12),
                                      ),
                                    ),
                                  ),
                                Positioned(
                                  right: 2,
                                  top: 2,
                                  child: InkWell(
                                    onTap: () => setState(() => attachments.removeAt(index)),
                                    child: Container(
                                      width: 18,
                                      height: 18,
                                      decoration: const BoxDecoration(
                                        color: Colors.black87,
                                        shape: BoxShape.circle,
                                      ),
                                      child: OaIcons.icon(OaIcons.close, size: 11, color: Colors.white),
                                    ),
                                  ),
                                ),
                              ],
                            );
                          },
                        ),
                      ),
                      const SizedBox(height: 8),
                    ],
                    TextField(
                      controller: sourceController,
                      minLines: 4,
                      maxLines: 8,
                      style: const TextStyle(fontSize: 16),
                      onChanged: (_) => setState(() {}),
                      decoration: InputDecoration.collapsed(
                        hintText: t('tr_source_hint'),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        PopupMenuButton<String>(
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(18),
                          ),
                          onSelected: (action) {
                            switch (action) {
                              case 'camera':
                                _pickImage(ImageSource.camera);
                              case 'gallery':
                                _pickImage(ImageSource.gallery);
                              case 'files':
                                _pickFiles();
                              case 'paste':
                                _pasteFromClipboard(appLang);
                            }
                          },
                          itemBuilder: (context) => [
                            PopupMenuItem(
                              value: 'camera',
                              child: Row(
                                children: [
                                  OaIcons.icon(OaIcons.camera, size: 18, color: scheme.onSurface),
                                  const SizedBox(width: 10),
                                  Text(t('test_attach_camera')),
                                ],
                              ),
                            ),
                            PopupMenuItem(
                              value: 'gallery',
                              child: Row(
                                children: [
                                  OaIcons.icon(OaIcons.gallery, size: 18, color: scheme.onSurface),
                                  const SizedBox(width: 10),
                                  Text(t('test_attach_gallery')),
                                ],
                              ),
                            ),
                            PopupMenuItem(
                              value: 'files',
                              child: Row(
                                children: [
                                  OaIcons.icon(OaIcons.files, size: 18, color: scheme.onSurface),
                                  const SizedBox(width: 10),
                                  Text(t('test_attach_files')),
                                ],
                              ),
                            ),
                            PopupMenuItem(
                              value: 'paste',
                              child: Row(
                                children: [
                                  OaIcons.icon(OaIcons.copy, size: 18, color: scheme.onSurface),
                                  const SizedBox(width: 10),
                                  Text(t('tr_paste_image')),
                                ],
                              ),
                            ),
                          ],
                          child: Container(
                            width: 38,
                            height: 38,
                            decoration: BoxDecoration(
                              color: scheme.primaryContainer.withValues(alpha: 0.6),
                              shape: BoxShape.circle,
                            ),
                            child: Center(
                              child: OaIcons.icon(OaIcons.plus, size: 20, color: scheme.primary),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        SizedBox.square(
                          dimension: 38,
                          child: IconButton.filledTonal(
                            padding: EdgeInsets.zero,
                            style: IconButton.styleFrom(shape: const CircleBorder()),
                            onPressed: _toggleMic,
                            icon: OaIcons.icon(
                              micListening ? OaIcons.stop : OaIcons.mic,
                              size: 19,
                              color: scheme.onSecondaryContainer,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Align(
                            alignment: Alignment.centerRight,
                            child: FilledButton(
                              style: FilledButton.styleFrom(
                                shape: const StadiumBorder(),
                                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                              ),
                              onPressed: _canTranslate ? _translate : null,
                              child: loading
                                  ? const SizedBox(
                                      width: 16,
                                      height: 16,
                                      child: CircularProgressIndicator(strokeWidth: 2),
                                    )
                                  : Text(
                                      t('tr_translate_btn'),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),

              // Translated output block (21dp) with TTS + Copy circular buttons
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: scheme.surfaceContainerLow.withValues(alpha: 0.75),
                  borderRadius: BorderRadius.circular(21),
                  border: Border.all(
                    color: scheme.outlineVariant.withValues(alpha: 0.4),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    TextField(
                      controller: translatedController,
                      minLines: 4,
                      maxLines: 10,
                      readOnly: true,
                      style: const TextStyle(fontSize: 16),
                      decoration: InputDecoration.collapsed(
                        hintText: loading ? t('tr_translating') : t('tr_result_hint'),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        SizedBox.square(
                          dimension: 38,
                          child: IconButton.filledTonal(
                            tooltip: speaking ? t('tr_stop_listen') : t('tr_listen'),
                            padding: EdgeInsets.zero,
                            style: IconButton.styleFrom(shape: const CircleBorder()),
                            onPressed: _toggleSpeak,
                            icon: Icon(
                              speaking ? Icons.stop_rounded : Icons.volume_up_rounded,
                              size: 19,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        SizedBox.square(
                          dimension: 38,
                          child: IconButton.filledTonal(
                            tooltip: t('common_copy'),
                            padding: EdgeInsets.zero,
                            style: IconButton.styleFrom(shape: const CircleBorder()),
                            onPressed: () async {
                              final out = translatedController.text.trim();
                              if (out.isEmpty) return;
                              await Clipboard.setData(ClipboardData(text: out));
                              if (context.mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(content: Text(t('common_copied'))),
                                );
                              }
                            },
                            icon: OaIcons.icon(OaIcons.copy, size: 17, color: scheme.onSecondaryContainer),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    ),
      ),
    );
  }
}
