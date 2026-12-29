import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/constants/web_storage_keys.dart';
import '../../core/models/ai_model_profile.dart';
import '../../core/prompts/company_prompts.dart';
import '../providers/app_bootstrap_provider.dart';
import 'oa_icons.dart';

class CodeStudioSheet extends StatefulWidget {
  const CodeStudioSheet({
    super.key,
    required this.initialCode,
    required this.initialLanguage,
  });

  final String initialCode;
  final String initialLanguage;

  @override
  State<CodeStudioSheet> createState() => _CodeStudioSheetState();
}

class _CodeStudioSheetState extends State<CodeStudioSheet> {
  static const _languages = <String>['html', 'python', 'javascript', 'cpp'];

  late final TextEditingController codeController;
  late String language;
  Map<String, String>? downloadMeta;

  @override
  void initState() {
    super.initState();
    language = _languages.contains(widget.initialLanguage)
        ? widget.initialLanguage
        : 'html';
    codeController = TextEditingController(text: widget.initialCode);
  }

  @override
  void dispose() {
    codeController.dispose();
    super.dispose();
  }

  Future<void> _copyCode() async {
    final text = codeController.text;
    if (text.trim().isEmpty) {
      return;
    }
    await Clipboard.setData(ClipboardData(text: text));
    if (!mounted) {
      return;
    }
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('Code copied')));
  }

  Future<void> _downloadCode() async {
    final code = codeController.text;
    if (code.trim().isEmpty) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('No code to download yet.')));
      return;
    }

    final extension = _extensionForLanguage(language);
    final bytes = utf8.encode(code);
    final filePath = await FilePicker.platform.saveFile(
      dialogTitle: 'Save generated code',
      fileName: 'oleksandrai_code.$extension',
      type: FileType.custom,
      allowedExtensions: [extension],
      bytes: (Platform.isAndroid || Platform.isIOS) ? bytes : null,
    );

    if (filePath == null) {
      return;
    }

    if (!Platform.isAndroid && !Platform.isIOS) {
      await File(filePath).writeAsString(code);
    }
    if (!mounted) {
      return;
    }

    setState(() {
      downloadMeta = {
        'path': filePath,
        'timestamp': DateTime.now().toIso8601String(),
      };
    });

    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text('Saved to $filePath')));
  }

  void _openPreview() {
    final code = codeController.text.trim();
    if (code.isEmpty) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('No code to preview yet.')));
      return;
    }
    final html = language == 'html'
        ? code
        : '''
<!doctype html>
<html>
  <head><meta charset="utf-8"></head>
  <body style="font-family:monospace;padding:16px;">
    <pre>${_escapeHtml(code)}</pre>
  </body>
</html>
''';
    final payload = base64Encode(utf8.encode(html));
    final dataUri = 'data:text/html;base64,$payload';
    context.push('/browser?url=${_encodeQueryValue(dataUri)}');
  }

  String _escapeHtml(String text) {
    return text
        .replaceAll('&', '&amp;')
        .replaceAll('<', '&lt;')
        .replaceAll('>', '&gt;')
        .replaceAll('"', '&quot;')
        .replaceAll("'", '&#39;');
  }

  String _encodeQueryValue(String value) {
    final safe = RegExp(r'[A-Za-z0-9._~-]');
    final bytes = utf8.encode(value);
    final buffer = StringBuffer();
    for (final byte in bytes) {
      final char = String.fromCharCode(byte);
      if (safe.hasMatch(char)) {
        buffer.write(char);
      } else {
        buffer.write(
          '%${byte.toRadixString(16).toUpperCase().padLeft(2, '0')}',
        );
      }
    }
    return buffer.toString();
  }

  String _extensionForLanguage(String currentLanguage) {
    switch (currentLanguage) {
      case 'html':
        return 'html';
      case 'python':
        return 'py';
      case 'javascript':
        return 'js';
      case 'cpp':
        return 'cpp';
      default:
        return 'txt';
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 6, 8, 6),
          child: Row(
            children: [
              Text('Code', style: Theme.of(context).textTheme.titleMedium),
              const Spacer(),
              IconButton(
                tooltip: 'Close',
                onPressed: () => Navigator.of(context).pop(),
                icon: OaIcons.icon(OaIcons.close, size: 20, color: Theme.of(context).colorScheme.onSurface),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
          child: DropdownButtonFormField<String>(
            initialValue: language,
            decoration: const InputDecoration(labelText: 'Language'),
            items: _languages
                .map((item) => DropdownMenuItem(value: item, child: Text(item)))
                .toList(growable: false),
            onChanged: (value) {
              if (value == null) {
                return;
              }
              setState(() => language = value);
            },
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              OutlinedButton.icon(
                onPressed: () =>
                    context.push('/browser?url=https%3A%2F%2Fvscode.dev%2F'),
                icon: const Icon(Icons.open_in_browser_rounded),
                label: const Text('Open VS Code Web'),
              ),
              OutlinedButton.icon(
                onPressed: _openPreview,
                icon: const Icon(Icons.preview_rounded),
                label: const Text('Preview'),
              ),
              OutlinedButton.icon(
                onPressed: _copyCode,
                icon: OaIcons.icon(OaIcons.copy, size: 17, color: Theme.of(context).colorScheme.onSurface),
                label: const Text('Copy'),
              ),
              FilledButton.icon(
                onPressed: _downloadCode,
                icon: const Icon(Icons.download_rounded),
                label: const Text('Download'),
              ),
            ],
          ),
        ),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
            child: TextField(
              controller: codeController,
              expands: true,
              maxLines: null,
              minLines: null,
              style: const TextStyle(fontSize: 16),
              decoration: const InputDecoration(
                hintText: 'Generated code appears here. You can edit it.',
              ),
            ),
          ),
        ),
        if (downloadMeta != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(14),
                color: Theme.of(
                  context,
                ).colorScheme.secondaryContainer.withValues(alpha: 0.4),
              ),
              child: Text(
                'Last file:\n${downloadMeta!['path']}\n${downloadMeta!['timestamp']}',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
          ),
      ],
    );
  }
}

class InteractiveTestsSheet extends ConsumerStatefulWidget {
  const InteractiveTestsSheet({super.key, required this.initialSource});

  final String initialSource;

  @override
  ConsumerState<InteractiveTestsSheet> createState() =>
      _InteractiveTestsSheetState();
}

class _InteractiveTestsSheetState extends ConsumerState<InteractiveTestsSheet> {
  final sourceController = TextEditingController();

  bool generating = false;
  List<_InteractiveQuestion> questions = const [];
  List<int?> answers = const [];

  @override
  void initState() {
    super.initState();
    sourceController.text = widget.initialSource;
  }

  @override
  void dispose() {
    sourceController.dispose();
    super.dispose();
  }

  Future<void> _generateTests() async {
    final source = sourceController.text.trim();
    if (source.isEmpty || generating) {
      return;
    }

    setState(() => generating = true);
    try {
      final model = AiModelProfile.byId(
        ref.read(selectedModelProvider),
        profiles: ref.read(modelProfilesProvider),
      );
      final custom = await ref
          .read(appStorageProvider)
          .getString(WebStorageKeys.customSystemPrompt);
      final response = await ref
          .read(aiProviderClientProvider)
          .sendChat(
            history: const [],
            prompt:
                'Generate 8 multiple-choice questions from this content. '
                'Return strict JSON array, each item: '
                '{"question":"...", "options":["...","...","...","..."], "correctIndex":0}. '
                'No markdown.\n\nContent:\n$source',
            profile: model,
            ultraPowerLevel: ref.read(selectedUltraPowerProvider),
            systemPrompt: CompanyPrompts.compose(
              basePrompt:
                  'You are OleksandrAi test generator. Return only strict JSON array.',
              userInstruction: custom,
            ),
          );

      final parsed = _parseQuestions(response);
      setState(() {
        questions = parsed;
        answers = List<int?>.filled(parsed.length, null);
      });
    } catch (error) {
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Test generation failed: $error')));
    } finally {
      if (mounted) {
        setState(() => generating = false);
      }
    }
  }

  List<_InteractiveQuestion> _parseQuestions(String raw) {
    final normalized = raw
        .replaceAll('```json', '')
        .replaceAll('```JSON', '')
        .replaceAll('```', '')
        .trim();
    final variants = <String>[
      normalized,
      _extractJsonArray(normalized),
    ].where((item) => item.isNotEmpty).toList(growable: false);

    for (final candidate in variants) {
      try {
        final decoded = jsonDecode(candidate);
        if (decoded is List) {
          final items = decoded
              .whereType<Map<String, dynamic>>()
              .map(_InteractiveQuestion.fromJson)
              .where((item) => item.options.length >= 2)
              .toList(growable: false);
          if (items.isNotEmpty) {
            return items;
          }
        }
      } catch (_) {
        continue;
      }
    }
    return const [];
  }

  String _extractJsonArray(String input) {
    final first = input.indexOf('[');
    final last = input.lastIndexOf(']');
    if (first == -1 || last == -1 || last <= first) {
      return '';
    }
    return input.substring(first, last + 1).trim();
  }

  int _score() {
    var value = 0;
    for (var i = 0; i < questions.length; i++) {
      if (answers[i] == questions[i].correctIndex) {
        value++;
      }
    }
    return value;
  }

  bool _allAnswered() => answers.every((item) => item != null);

  @override
  Widget build(BuildContext context) {
    final score = _score();
    final allDone = _allAnswered();
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 6, 8, 6),
          child: Row(
            children: [
              Text(
                'Interactive tests',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const Spacer(),
              IconButton(
                tooltip: 'Close',
                onPressed: () => Navigator.of(context).pop(),
                icon: OaIcons.icon(OaIcons.close, size: 20, color: Theme.of(context).colorScheme.onSurface),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
          child: TextField(
            controller: sourceController,
            minLines: 3,
            maxLines: 7,
            decoration: const InputDecoration(
              hintText: 'Paste text or task to generate test...',
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
          child: Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  onPressed: generating ? null : _generateTests,
                  icon: generating
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.auto_fix_high_rounded),
                  label: const Text('Generate tests'),
                ),
              ),
              const SizedBox(width: 8),
              OutlinedButton.icon(
                onPressed: () {
                  setState(() {
                    questions = const [];
                    answers = const [];
                  });
                },
                icon: const Icon(Icons.clear_rounded),
                label: const Text('Clear'),
              ),
            ],
          ),
        ),
        if (questions.isEmpty)
          Expanded(
            child: Center(
              child: Text(
                generating
                    ? 'Generating...'
                    : 'Generate interactive tests to start.',
              ),
            ),
          )
        else
          Expanded(
            child: ListView.separated(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
              itemCount: questions.length,
              separatorBuilder: (_, _) => const SizedBox(height: 8),
              itemBuilder: (context, index) {
                final question = questions[index];
                return Card(
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${index + 1}. ${question.question}',
                          style: Theme.of(context).textTheme.titleSmall,
                        ),
                        const SizedBox(height: 8),
                        ...List.generate(question.options.length, (
                          optionIndex,
                        ) {
                          return RadioListTile<int>(
                            dense: true,
                            contentPadding: EdgeInsets.zero,
                            value: optionIndex,
                            groupValue: answers[index],
                            title: Text(question.options[optionIndex]),
                            onChanged: (value) {
                              if (value == null) {
                                return;
                              }
                              final next = [...answers];
                              next[index] = value;
                              setState(() => answers = next);
                            },
                          );
                        }),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        if (questions.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(14),
                color: Theme.of(
                  context,
                ).colorScheme.primaryContainer.withValues(alpha: 0.45),
              ),
              child: Text(
                allDone
                    ? 'Score: $score / ${questions.length}'
                    : 'Answered: ${answers.where((item) => item != null).length} / ${questions.length}',
              ),
            ),
          ),
      ],
    );
  }
}

class _InteractiveQuestion {
  const _InteractiveQuestion({
    required this.question,
    required this.options,
    required this.correctIndex,
  });

  final String question;
  final List<String> options;
  final int correctIndex;

  factory _InteractiveQuestion.fromJson(Map<String, dynamic> json) {
    final parsedQuestion = (json['question'] ?? '').toString().trim();
    final parsedOptions =
        (json['options'] as List?)
            ?.map((item) => item.toString().trim())
            .where((item) => item.isNotEmpty)
            .toList(growable: false) ??
        const <String>[];
    final rawCorrect = int.tryParse((json['correctIndex'] ?? '0').toString());
    final safeCorrect = parsedOptions.isEmpty
        ? 0
        : (rawCorrect ?? 0).clamp(0, parsedOptions.length - 1);
    return _InteractiveQuestion(
      question: parsedQuestion.isEmpty ? 'Question' : parsedQuestion,
      options: parsedOptions.isEmpty
          ? const <String>['Option A', 'Option B']
          : parsedOptions,
      correctIndex: safeCorrect,
    );
  }
}
