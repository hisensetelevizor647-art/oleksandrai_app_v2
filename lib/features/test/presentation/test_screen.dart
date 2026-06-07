import 'dart:convert';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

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
  final promptController = TextEditingController();
  bool generating = false;
  List<_TestQuestion> questions = const [];
  List<int?> answers = const [];

  @override
  void dispose() {
    promptController.dispose();
    super.dispose();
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
                'Make 8 questions.\n\nRequest:\n$prompt',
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
    if (decoded is! List) {
      return const [];
    }
    return decoded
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
                    onPressed: () {},
                  ),
                  const SizedBox(width: 8),
                  _RoundIconButton(
                    tooltip: 'Stats',
                    icon: CupertinoIcons.chart_bar,
                    onPressed: () {},
                  ),
                  const SizedBox(width: 8),
                  _RoundIconButton(
                    tooltip: 'Settings',
                    icon: CupertinoIcons.gear,
                    onPressed: () {},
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
    required this.onGenerate,
  });

  final TextEditingController controller;
  final String modelLabel;
  final bool generating;
  final Future<void> Function() onGenerate;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 14, 12, 10),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(28),
        border: Border.all(color: scheme.outlineVariant.withValues(alpha: .55)),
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
          TextField(
            controller: controller,
            minLines: 1,
            maxLines: 4,
            decoration: const InputDecoration.collapsed(
              hintText: 'Про що створити тест?',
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
              TextButton.icon(
                onPressed: () {},
                icon: const Icon(CupertinoIcons.slider_horizontal_3, size: 18),
                label: const Text('Інструменти'),
              ),
              const Spacer(),
              TextButton(
                onPressed: () {},
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(modelLabel),
                    const SizedBox(width: 4),
                    const Icon(CupertinoIcons.chevron_down, size: 15),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Mic',
                onPressed: () {},
                icon: const Icon(CupertinoIcons.mic),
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
  }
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
}
