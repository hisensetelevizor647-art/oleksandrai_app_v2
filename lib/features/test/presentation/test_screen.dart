import 'dart:async';
import 'dart:convert';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:speech_to_text/speech_to_text.dart';

import '../../../core/constants/web_storage_keys.dart';
import '../../../core/models/ai_model_profile.dart';
import '../../../core/prompts/company_prompts.dart';
import '../../../shared/providers/app_bootstrap_provider.dart';

class TestScreen extends ConsumerStatefulWidget {
  const TestScreen({super.key});

  @override
  ConsumerState<TestScreen> createState() => _TestScreenState();
}

class _TestScreenState extends ConsumerState<TestScreen> {
  static const _testHistoryKey = 'oa_test_history_v1';

  final promptController = TextEditingController();
  final speech = SpeechToText();
  bool generating = false;
  bool promptMicListening = false;
  String promptMicBaseInput = '';
  int questionCount = 8;
  List<_TestQuestion> questions = const [];
  List<int?> answers = const [];

  @override
  void dispose() {
    unawaited(speech.stop());
    promptController.dispose();
    super.dispose();
  }

  Future<void> _openPromptEditor() async {
    await showDialog<void>(
      context: context,
      builder: (context) {
        return Dialog.fullscreen(
          child: Scaffold(
            appBar: AppBar(
              title: const Text('Prompt editor'),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text('Done'),
                ),
              ],
            ),
            body: SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: TextField(
                  controller: promptController,
                  minLines: 14,
                  maxLines: null,
                  autofocus: true,
                  decoration: const InputDecoration(
                    hintText: 'Write your test prompt...',
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Future<void> _generate() async {
    final prompt = promptController.text.trim();
    if (prompt.isEmpty || generating) {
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
                'Create an interactive test from this request. Return strict JSON array only. '
                'Each item must be {"question":"...","options":["...","...","...","..."],"correctIndex":0}. '
                'Make $questionCount questions.\n\nRequest:\n$prompt',
            profile: model,
            ultraPowerLevel: ref.read(selectedUltraPowerProvider),
            systemPrompt: CompanyPrompts.compose(
              basePrompt:
                  'You are OleksandrAi test builder. Return only strict JSON.',
              userInstruction: custom,
            ),
          );
      final parsed = _parse(response);
      setState(() {
        questions = parsed;
        answers = List<int?>.filled(parsed.length, null);
      });
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        questions = [
          _TestQuestion(
            question: 'Generation failed. Try a clearer topic.',
            options: [error.toString(), 'Retry', 'Change model', 'Cancel'],
            correctIndex: 1,
          ),
        ];
        answers = List<int?>.filled(1, null);
      });
    } finally {
      if (mounted) {
        setState(() => generating = false);
      }
    }
  }

  List<_TestQuestion> _parse(String raw) {
    final normalized = raw
        .replaceAll('```json', '')
        .replaceAll('```JSON', '')
        .replaceAll('```', '')
        .trim();
    final first = normalized.indexOf('[');
    final last = normalized.lastIndexOf(']');
    final candidate = first >= 0 && last > first
        ? normalized.substring(first, last + 1)
        : normalized;
    final decoded = jsonDecode(candidate);
    final items = decoded is List
        ? decoded
        : decoded is Map<String, dynamic> && decoded['questions'] is List
        ? decoded['questions'] as List<dynamic>
        : const <dynamic>[];
    if (items.isEmpty) {
      return const [];
    }
    return items
        .whereType<Map<String, dynamic>>()
        .map(_TestQuestion.fromJson)
        .where((item) => item.options.length >= 2)
        .toList(growable: false);
  }

  int get _answeredCount => answers.where((answer) => answer != null).length;

  int get _score {
    var score = 0;
    for (var index = 0; index < questions.length; index++) {
      if (answers[index] == questions[index].correctIndex) {
        score++;
      }
    }
    return score;
  }

  Future<void> _saveCurrentTest() async {
    if (questions.isEmpty) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Generate a test first.')));
      return;
    }
    final storage = ref.read(appStorageProvider);
    final raw = await storage.getString(_testHistoryKey);
    final existing = raw == null || raw.isEmpty
        ? <dynamic>[]
        : (jsonDecode(raw) as List<dynamic>);
    final entry = {
      'createdAt': DateTime.now().toIso8601String(),
      'score': _score,
      'answered': _answeredCount,
      'total': questions.length,
      'questions': questions.map((item) => item.toJson()).toList(),
    };
    final next = [entry, ...existing].take(30).toList(growable: false);
    await storage.setString(_testHistoryKey, jsonEncode(next));
    if (!mounted) {
      return;
    }
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('Test saved.')));
  }

  Future<void> _showAnalytics() async {
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Test analytics',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 12),
              ListTile(
                leading: const Icon(CupertinoIcons.chart_bar),
                title: Text('Score $_score / ${questions.length}'),
                subtitle: Text('Answered $_answeredCount questions'),
              ),
              ListTile(
                leading: const Icon(CupertinoIcons.checkmark_circle),
                title: Text(
                  questions.isEmpty
                      ? 'No test generated yet'
                      : '${((_score / questions.length) * 100).round()}% correct',
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _openTestSettings() async {
    final picked = await showModalBottomSheet<int>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [5, 8, 12, 20]
              .map(
                (count) => ListTile(
                  leading: Icon(
                    count == questionCount
                        ? CupertinoIcons.checkmark_circle_fill
                        : CupertinoIcons.circle,
                  ),
                  title: Text('$count questions'),
                  onTap: () => Navigator.of(context).pop(count),
                ),
              )
              .toList(growable: false),
        ),
      ),
    );
    if (picked != null) {
      setState(() => questionCount = picked);
    }
  }

  Future<void> _openModelPicker() async {
    final profiles = ref.read(modelProfilesProvider);
    final current = ref.read(selectedModelProvider);
    final picked = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: profiles
              .map(
                (profile) => ListTile(
                  leading: Icon(
                    profile.id == current
                        ? CupertinoIcons.checkmark_circle_fill
                        : CupertinoIcons.circle,
                  ),
                  title: Text(profile.displayName),
                  subtitle: Text(profile.modelName),
                  onTap: () => Navigator.of(context).pop(profile.id),
                ),
              )
              .toList(growable: false),
        ),
      ),
    );
    if (picked != null) {
      ref.read(selectedModelProvider.notifier).state = picked;
      await ref.read(parityStorageProvider).setAiMode(picked);
    }
  }

  Future<void> _togglePromptMic() async {
    if (promptMicListening) {
      await speech.stop();
      if (mounted) {
        setState(() => promptMicListening = false);
      }
      return;
    }
    final permission = await Permission.microphone.request();
    if (!permission.isGranted) {
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Microphone permission is required.')),
      );
      return;
    }
    final available = await speech.initialize(
      onStatus: (status) {
        if (!mounted) {
          return;
        }
        if (status == 'done' || status == 'notListening') {
          setState(() => promptMicListening = false);
        }
      },
      onError: (_) {
        if (mounted && promptMicListening) {
          setState(() => promptMicListening = false);
        }
      },
    );
    if (!available) {
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Speech recognition is unavailable.')),
      );
      return;
    }
    setState(() {
      promptMicListening = true;
      promptMicBaseInput = promptController.text.trim();
    });
    speech.listen(
      localeId: 'uk_UA',
      listenOptions: SpeechListenOptions(listenMode: ListenMode.dictation),
      onResult: (result) {
        if (!mounted) {
          return;
        }
        final recognized = result.recognizedWords.trim();
        if (recognized.isNotEmpty) {
          promptController.text = promptMicBaseInput.isEmpty
              ? recognized
              : '${promptMicBaseInput.trim()} $recognized';
          promptController.selection = TextSelection.collapsed(
            offset: promptController.text.length,
          );
        }
        if (result.finalResult) {
          setState(() => promptMicListening = false);
        }
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final model = AiModelProfile.byId(
      ref.watch(selectedModelProvider),
      profiles: ref.watch(modelProfilesProvider),
    );
    final scheme = Theme.of(context).colorScheme;
    final hasResults = questions.isNotEmpty;
    final progress = questions.isEmpty
        ? 0.0
        : _answeredCount / questions.length;

    return Scaffold(
      backgroundColor: scheme.surface,
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
              child: Row(
                children: [
                  _BrandPill(),
                  const Spacer(),
                  _RoundIconButton(
                    tooltip: 'Saved tests',
                    icon: CupertinoIcons.bookmark,
                    onPressed: _saveCurrentTest,
                  ),
                  const SizedBox(width: 8),
                  _RoundIconButton(
                    tooltip: 'Stats',
                    icon: CupertinoIcons.chart_bar,
                    onPressed: _showAnalytics,
                  ),
                  const SizedBox(width: 8),
                  _RoundIconButton(
                    tooltip: 'Settings',
                    icon: CupertinoIcons.gear,
                    onPressed: _openTestSettings,
                  ),
                ],
              ),
            ),
            Expanded(
              child: hasResults
                  ? ListView.separated(
                      padding: const EdgeInsets.fromLTRB(14, 18, 14, 18),
                      itemCount: questions.length + 1,
                      separatorBuilder: (_, _) => const SizedBox(height: 10),
                      itemBuilder: (context, index) {
                        if (index == 0) {
                          return _ScoreRing(
                            progress: progress,
                            label: '$_score / ${questions.length}',
                            subtitle: 'Answered $_answeredCount',
                          );
                        }
                        final questionIndex = index - 1;
                        final question = questions[questionIndex];
                        return _QuestionCard(
                          index: questionIndex,
                          question: question,
                          answer: answers[questionIndex],
                          onSelect: (value) {
                            final next = [...answers];
                            next[questionIndex] = value;
                            setState(() => answers = next);
                          },
                        );
                      },
                    )
                  : Center(
                      child: generating
                          ? const CircularProgressIndicator()
                          : const SizedBox.shrink(),
                    ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
              child: _TestPromptPanel(
                controller: promptController,
                modelLabel: model.displayName,
                generating: generating,
                micListening: promptMicListening,
                onModelTap: _openModelPicker,
                onExpandPrompt: _openPromptEditor,
                onMic: _togglePromptMic,
                onGenerate: _generate,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _BrandPill extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      height: 54,
      padding: const EdgeInsets.fromLTRB(8, 6, 14, 6),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(28),
        border: Border.all(color: scheme.outlineVariant.withValues(alpha: .5)),
      ),
      child: Row(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(13),
            child: Image.asset(
              'assets/branding/logo_square.png',
              width: 38,
              height: 38,
              fit: BoxFit.cover,
            ),
          ),
          const SizedBox(width: 10),
          const Text('Oleksandr Test', style: TextStyle(fontSize: 16)),
        ],
      ),
    );
  }
}

class _RoundIconButton extends StatelessWidget {
  const _RoundIconButton({
    required this.tooltip,
    required this.icon,
    required this.onPressed,
  });

  final String tooltip;
  final IconData icon;
  final void Function() onPressed;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: tooltip,
      onPressed: onPressed,
      icon: Icon(icon),
      style: ButtonStyle(
        backgroundColor: WidgetStatePropertyAll(
          Theme.of(context).colorScheme.surfaceContainerLowest,
        ),
        shape: const WidgetStatePropertyAll(CircleBorder()),
        side: WidgetStatePropertyAll(
          BorderSide(color: Theme.of(context).colorScheme.outlineVariant),
        ),
      ),
    );
  }
}

class _TestPromptPanel extends StatelessWidget {
  const _TestPromptPanel({
    required this.controller,
    required this.modelLabel,
    required this.generating,
    required this.micListening,
    required this.onModelTap,
    required this.onExpandPrompt,
    required this.onMic,
    required this.onGenerate,
  });

  final TextEditingController controller;
  final String modelLabel;
  final bool generating;
  final bool micListening;
  final Future<void> Function() onModelTap;
  final Future<void> Function() onExpandPrompt;
  final Future<void> Function() onMic;
  final Future<void> Function() onGenerate;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ValueListenableBuilder<TextEditingValue>(
      valueListenable: controller,
      builder: (context, value, _) {
        final maxLines = _promptMaxLines(value.text, 8);
        final showFullscreen = _promptWordCount(value.text) >= 300;

        return Container(
          padding: const EdgeInsets.fromLTRB(16, 14, 12, 10),
          decoration: BoxDecoration(
            color: scheme.surfaceContainerLowest,
            borderRadius: BorderRadius.circular(28),
            border: Border.all(
              color: scheme.outlineVariant.withValues(alpha: .55),
            ),
            boxShadow: [
              BoxShadow(
                color: scheme.shadow.withValues(alpha: .05),
                blurRadius: 20,
              ),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (showFullscreen)
                Align(
                  alignment: Alignment.centerRight,
                  child: IconButton(
                    tooltip: 'Open full-screen editor',
                    onPressed: onExpandPrompt,
                    icon: const Icon(
                      CupertinoIcons.arrow_up_left_arrow_down_right,
                    ),
                  ),
                ),
              AnimatedSize(
                duration: const Duration(milliseconds: 180),
                curve: Curves.easeOutCubic,
                alignment: Alignment.bottomCenter,
                child: TextField(
                  controller: controller,
                  minLines: 1,
                  maxLines: maxLines,
                  decoration: const InputDecoration.collapsed(
                    hintText: 'Про що створити тест?',
                  ),
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  IconButton(
                    tooltip: 'Add source',
                    onPressed: () {},
                    icon: const Icon(CupertinoIcons.plus),
                  ),
                  Expanded(
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          TextButton.icon(
                            onPressed: () {},
                            icon: const Icon(
                              CupertinoIcons.slider_horizontal_3,
                              size: 18,
                            ),
                            label: const Text('Інструменти'),
                          ),
                          const SizedBox(width: 6),
                          TextButton(
                            onPressed: onModelTap,
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(modelLabel),
                                const SizedBox(width: 4),
                                const Icon(
                                  CupertinoIcons.chevron_down,
                                  size: 15,
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: micListening ? 'Stop mic' : 'Mic',
                    onPressed: generating ? null : onMic,
                    icon: Icon(
                      micListening
                          ? CupertinoIcons.stop_circle
                          : CupertinoIcons.mic,
                    ),
                  ),
                  IconButton.filled(
                    tooltip: 'Generate',
                    onPressed: generating ? null : onGenerate,
                    icon: generating
                        ? const SizedBox(
                            width: 17,
                            height: 17,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(CupertinoIcons.arrow_up),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }
}

int _promptWordCount(String value) {
  final trimmed = value.trim();
  if (trimmed.isEmpty) {
    return 0;
  }
  return trimmed.split(RegExp(r'\s+')).length;
}

int _promptMaxLines(String value, int limit) {
  final calculated = 1 + (value.trim().length ~/ 80);
  if (calculated < 1) {
    return 1;
  }
  if (calculated > limit) {
    return limit;
  }
  return calculated;
}

class _ScoreRing extends StatelessWidget {
  const _ScoreRing({
    required this.progress,
    required this.label,
    required this.subtitle,
  });

  final double progress;
  final String label;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Center(
      child: SizedBox(
        width: 132,
        height: 132,
        child: Stack(
          alignment: Alignment.center,
          children: [
            SizedBox(
              width: 132,
              height: 132,
              child: CircularProgressIndicator(
                value: progress,
                strokeWidth: 10,
                backgroundColor: scheme.surfaceContainerHighest,
              ),
            ),
            Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(label, style: Theme.of(context).textTheme.titleLarge),
                Text(subtitle, style: Theme.of(context).textTheme.bodySmall),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _QuestionCard extends StatelessWidget {
  const _QuestionCard({
    required this.index,
    required this.question,
    required this.answer,
    required this.onSelect,
  });

  final int index;
  final _TestQuestion question;
  final int? answer;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('${index + 1}. ${question.question}'),
            const SizedBox(height: 10),
            ...List.generate(question.options.length, (optionIndex) {
              final selected = answer == optionIndex;
              final correct = question.correctIndex == optionIndex;
              return ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                leading: Icon(
                  selected
                      ? (correct
                            ? CupertinoIcons.checkmark_circle_fill
                            : CupertinoIcons.xmark_circle_fill)
                      : CupertinoIcons.circle,
                ),
                title: Text(question.options[optionIndex]),
                onTap: () => onSelect(optionIndex),
              );
            }),
          ],
        ),
      ),
    );
  }
}

class _TestQuestion {
  const _TestQuestion({
    required this.question,
    required this.options,
    required this.correctIndex,
  });

  final String question;
  final List<String> options;
  final int correctIndex;

  factory _TestQuestion.fromJson(Map<String, dynamic> json) {
    final options =
        (json['options'] as List?)
            ?.map((item) => item.toString().trim())
            .where((item) => item.isNotEmpty)
            .toList(growable: false) ??
        const <String>[];
    final correctIndex =
        int.tryParse((json['correctIndex'] ?? '0').toString()) ?? 0;
    return _TestQuestion(
      question: (json['question'] ?? 'Question').toString(),
      options: options,
      correctIndex: options.isEmpty
          ? 0
          : correctIndex.clamp(0, options.length - 1).toInt(),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'question': question,
      'options': options,
      'correctIndex': correctIndex,
    };
  }
}
