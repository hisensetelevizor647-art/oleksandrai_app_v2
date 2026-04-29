import 'dart:convert';
import 'dart:io';

import 'package:cross_file/cross_file.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_plus/share_plus.dart';
import 'package:uuid/uuid.dart';

import '../../../core/constants/web_storage_keys.dart';
import '../../../core/models/ai_model_profile.dart';
import '../../../shared/providers/app_bootstrap_provider.dart';
import '../../../shared/providers/message_store_provider.dart';
import '../../../shared/widgets/ai_conversation_screen.dart';

class AlexanderScreen extends ConsumerStatefulWidget {
  const AlexanderScreen({super.key});

  @override
  ConsumerState<AlexanderScreen> createState() => _AlexanderScreenState();
}

class _AlexanderScreenState extends ConsumerState<AlexanderScreen> {
  final sourceController = TextEditingController();
  final uuid = const Uuid();

  _AlexanderTab activeTab = _AlexanderTab.chat;
  bool generating = false;
  List<_TestQuestion> questions = const [];
  List<int?> answers = const [];
  List<_SavedTest> savedTests = const [];

  @override
  void initState() {
    super.initState();
    _loadSavedTests();
  }

  @override
  void dispose() {
    sourceController.dispose();
    super.dispose();
  }

  Future<void> _loadSavedTests() async {
    final storage = ref.read(appStorageProvider);
    final raw = await storage.getString(WebStorageKeys.savedTests);
    if (raw == null || raw.isEmpty) {
      return;
    }
    final decoded = jsonDecode(raw);
    if (decoded is! List) {
      return;
    }
    setState(() {
      savedTests = decoded.map(_SavedTest.fromDynamic).toList();
    });
  }

  Future<void> _persistSavedTests() async {
    final storage = ref.read(appStorageProvider);
    await storage.setString(
      WebStorageKeys.savedTests,
      jsonEncode(savedTests.map((item) => item.toJson()).toList()),
    );
  }

  Future<void> _generateTests() async {
    final source = sourceController.text.trim();
    if (source.isEmpty || generating) {
      return;
    }

    setState(() => generating = true);
    try {
      final profile = AiModelProfile.byId(
        ref.read(selectedModelProvider),
        profiles: ref.read(modelProfilesProvider),
      );
      final response = await ref
          .read(aiProviderClientProvider)
          .sendChat(
            history: const [],
            prompt:
                'Generate 8 multiple-choice questions from this content. '
                'Return strict JSON array, each item: '
                '{"question":"...", "options":["...","...","...","..."], "correctIndex":0}. '
                'No markdown.\n\nContent:\n$source',
            profile: profile,
            ultraPowerLevel: ref.read(selectedUltraPowerProvider),
            systemPrompt:
                'You are OleksandrTest generator. Return only strict JSON.',
          );

      final parsed = _parseQuestions(response);
      setState(() {
        questions = parsed;
        answers = List<int?>.filled(parsed.length, null);
        activeTab = _AlexanderTab.tests;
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

  List<_TestQuestion> _parseQuestions(String raw) {
    final variants = <String>[
      raw.trim(),
      _extractJsonArray(raw),
      _stripCodeFence(raw),
      _extractJsonArray(_stripCodeFence(raw)),
    ].where((item) => item.isNotEmpty).toList(growable: false);

    for (final candidate in variants) {
      final parsed = _tryParseQuestionList(candidate);
      if (parsed.isNotEmpty) {
        return parsed;
      }
    }
    return [
      _TestQuestion(
        question: 'Unable to parse test JSON. Please regenerate.',
        options: const ['Regenerate', 'Use another source'],
        correctIndex: 0,
      ),
    ];
  }

  List<_TestQuestion> _tryParseQuestionList(String candidate) {
    try {
      final decoded = jsonDecode(candidate);
      if (decoded is List) {
        return decoded
            .whereType<Map<String, dynamic>>()
            .map(_TestQuestion.fromJson)
            .where((q) => q.options.length >= 2)
            .toList(growable: false);
      }
    } catch (_) {
      return const [];
    }
    return const [];
  }

  String _stripCodeFence(String input) {
    return input
        .replaceAll('```json', '')
        .replaceAll('```JSON', '')
        .replaceAll('```', '')
        .trim();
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
    var points = 0;
    for (var i = 0; i < questions.length; i++) {
      if (answers[i] == questions[i].correctIndex) {
        points++;
      }
    }
    return points;
  }

  bool _allAnswered() {
    return answers.every((item) => item != null);
  }

  Future<void> _saveCurrentTest() async {
    if (questions.isEmpty) {
      return;
    }
    final session = _SavedTest(
      id: uuid.v4(),
      title: sourceController.text.trim().isEmpty
          ? 'OleksandrTest ${DateTime.now()}'
          : sourceController.text.trim().split('\n').first,
      createdAt: DateTime.now(),
      questions: questions,
      answers: answers,
      score: _score(),
    );
    setState(() {
      savedTests = [session, ...savedTests].take(60).toList();
    });
    await _persistSavedTests();
    if (!mounted) {
      return;
    }
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('Test saved locally')));
  }

  Future<void> _shareOrSaveHtml() async {
    if (questions.isEmpty || !_allAnswered()) {
      return;
    }
    final html = _buildResultHtml();
    final tempPath =
        '${Directory.systemTemp.path}\\oleksandrai_test_result.html';
    final file = File(tempPath);
    await file.writeAsString(html);

    if (!mounted) {
      return;
    }

    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (context) {
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: const Icon(Icons.ios_share_rounded),
                title: const Text('Share HTML'),
                onTap: () async {
                  Navigator.of(context).pop();
                  await SharePlus.instance.share(
                    ShareParams(
                      files: [XFile(file.path)],
                      text: 'OleksandrTest result',
                    ),
                  );
                },
              ),
              ListTile(
                leading: const Icon(Icons.download_rounded),
                title: const Text('Save HTML'),
                onTap: () async {
                  final bytes = utf8.encode(html);
                  final path = await FilePicker.platform.saveFile(
                    dialogTitle: 'Save test result html',
                    fileName: 'oleksandrai_test_result.html',
                    type: FileType.custom,
                    allowedExtensions: const ['html'],
                    bytes: (Platform.isAndroid || Platform.isIOS)
                        ? bytes
                        : null,
                  );
                  if (path != null && !Platform.isAndroid && !Platform.isIOS) {
                    await File(path).writeAsString(html);
                  }
                  if (context.mounted) {
                    Navigator.of(context).pop();
                  }
                },
              ),
            ],
          ),
        );
      },
    );
  }

  String _buildResultHtml() {
    final score = _score();
    final total = questions.length;
    final rows = <String>[];
    for (var i = 0; i < questions.length; i++) {
      final q = questions[i];
      final selected = answers[i];
      final selectedLabel = selected == null
          ? '-'
          : q.options[selected.clamp(0, q.options.length - 1)];
      final correct = q.options[q.correctIndex.clamp(0, q.options.length - 1)];
      final ok = selected == q.correctIndex;
      rows.add(
        '<li><b>${_escapeHtml(q.question)}</b><br/>'
        'Your answer: ${_escapeHtml(selectedLabel)}<br/>'
        'Correct answer: ${_escapeHtml(correct)}<br/>'
        '<span style="color:${ok ? 'green' : 'red'}">${ok ? 'Correct' : 'Wrong'}</span>'
        '</li><hr/>',
      );
    }

    return '''
<!doctype html>
<html>
<head><meta charset="utf-8"/><title>OleksandrTest Result</title></head>
<body style="font-family:Arial,sans-serif;padding:16px;">
<h1>OleksandrTest Result</h1>
<p>Score: <b>$score / $total</b></p>
<ol>${rows.join('\n')}</ol>
</body>
</html>
''';
  }

  String _escapeHtml(String text) {
    return text
        .replaceAll('&', '&amp;')
        .replaceAll('<', '&lt;')
        .replaceAll('>', '&gt;')
        .replaceAll('"', '&quot;')
        .replaceAll("'", '&#39;');
  }

  Future<void> _deleteAllSaved() async {
    setState(() => savedTests = const []);
    await _persistSavedTests();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
          child: SegmentedButton<_AlexanderTab>(
            segments: const [
              ButtonSegment(value: _AlexanderTab.chat, label: Text('Chat')),
              ButtonSegment(value: _AlexanderTab.tests, label: Text('Tests')),
              ButtonSegment(value: _AlexanderTab.saved, label: Text('Saved')),
            ],
            selected: {activeTab},
            onSelectionChanged: (selection) {
              if (selection.isNotEmpty) {
                setState(() => activeTab = selection.first);
              }
            },
          ),
        ),
        Expanded(
          child: switch (activeTab) {
            _AlexanderTab.chat => AiConversationScreen(
              title: 'Alexander',
              storeProvider: alexanderMessageStoreProvider,
              systemPrompt:
                  'You are OleksandrAi Alexander mode. Build tests, summaries, and analysis from provided content.',
              emptyHint:
                  'Ask to generate tests, flashcards, or structured analysis from your text.',
            ),
            _AlexanderTab.tests => _buildTestStudio(),
            _AlexanderTab.saved => _buildSavedTests(),
          },
        ),
      ],
    );
  }

  Widget _buildTestStudio() {
    final score = _score();
    final allDone = _allAnswered();

    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              children: [
                TextField(
                  controller: sourceController,
                  minLines: 3,
                  maxLines: 8,
                  decoration: const InputDecoration(
                    hintText: 'Paste text for test generation...',
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: generating ? null : _generateTests,
                        icon: generating
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : const Icon(Icons.auto_fix_high_rounded),
                        label: const Text('Generate'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    IconButton.filledTonal(
                      onPressed: _saveCurrentTest,
                      icon: const Icon(Icons.save_rounded),
                      tooltip: 'Save test',
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 10),
        if (questions.isEmpty)
          const Card(
            child: Padding(
              padding: EdgeInsets.all(14),
              child: Text('Generate a test to start.'),
            ),
          )
        else
          ...List.generate(questions.length, (index) {
            final question = questions[index];
            final selected = answers[index];
            final isCorrect = selected == question.correctIndex;
            return Card(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('${index + 1}. ${question.question}'),
                    const SizedBox(height: 8),
                    ...List.generate(question.options.length, (optionIndex) {
                      final option = question.options[optionIndex];
                      final showResult = selected != null;
                      final highlightCorrect =
                          showResult && optionIndex == question.correctIndex;
                      final highlightWrong =
                          showResult &&
                          optionIndex == selected &&
                          optionIndex != question.correctIndex;
                      return Container(
                        margin: const EdgeInsets.only(bottom: 6),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(12),
                          color: highlightCorrect
                              ? Theme.of(context).colorScheme.tertiaryContainer
                                    .withValues(alpha: 0.5)
                              : highlightWrong
                              ? Theme.of(context).colorScheme.errorContainer
                                    .withValues(alpha: 0.6)
                              : null,
                        ),
                        child: RadioListTile<int>(
                          value: optionIndex,
                          groupValue: selected,
                          title: Text(option),
                          onChanged: (value) {
                            if (value == null) {
                              return;
                            }
                            final next = [...answers];
                            next[index] = value;
                            setState(() => answers = next);
                          },
                        ),
                      );
                    }),
                    if (selected != null)
                      Text(
                        isCorrect ? 'Correct' : 'Wrong',
                        style: TextStyle(
                          color: isCorrect ? Colors.green : Colors.red,
                        ),
                      ),
                  ],
                ),
              ),
            );
          }),
        if (questions.isNotEmpty && allDone) ...[
          const SizedBox(height: 10),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Result: $score / ${questions.length}',
                    style: const TextStyle(),
                  ),
                  const SizedBox(height: 8),
                  FilledButton.icon(
                    onPressed: _shareOrSaveHtml,
                    icon: const Icon(Icons.share_rounded),
                    label: const Text('Share / Save HTML'),
                  ),
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildSavedTests() {
    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        Row(
          children: [
            const Expanded(
              child: Text('Saved tests (local device)', style: TextStyle()),
            ),
            IconButton.filledTonal(
              onPressed: _deleteAllSaved,
              icon: const Icon(Icons.delete_forever_rounded),
              tooltip: 'Delete all',
            ),
          ],
        ),
        const SizedBox(height: 8),
        if (savedTests.isEmpty)
          const Card(
            child: Padding(
              padding: EdgeInsets.all(14),
              child: Text('No saved tests yet.'),
            ),
          )
        else
          ...savedTests.map(
            (item) => Card(
              child: ListTile(
                title: Text(item.title),
                subtitle: Text(
                  'Score ${item.score}/${item.questions.length} • ${item.createdAt.toLocal()}',
                ),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () {
                  setState(() {
                    questions = item.questions;
                    answers = item.answers;
                    activeTab = _AlexanderTab.tests;
                  });
                },
              ),
            ),
          ),
      ],
    );
  }
}

enum _AlexanderTab { chat, tests, saved }

class _TestQuestion {
  const _TestQuestion({
    required this.question,
    required this.options,
    required this.correctIndex,
  });

  final String question;
  final List<String> options;
  final int correctIndex;

  Map<String, dynamic> toJson() {
    return {
      'question': question,
      'options': options,
      'correctIndex': correctIndex,
    };
  }

  factory _TestQuestion.fromJson(Map<String, dynamic> json) {
    final optionsRaw = json['options'];
    final options = optionsRaw is List
        ? optionsRaw.map((e) => e.toString()).toList()
        : <String>[];
    final correctIndex = (json['correctIndex'] is num)
        ? (json['correctIndex'] as num).toInt()
        : 0;
    return _TestQuestion(
      question: (json['question'] ?? '').toString(),
      options: options,
      correctIndex: correctIndex < 0 || correctIndex >= options.length
          ? 0
          : correctIndex,
    );
  }
}

class _SavedTest {
  const _SavedTest({
    required this.id,
    required this.title,
    required this.createdAt,
    required this.questions,
    required this.answers,
    required this.score,
  });

  final String id;
  final String title;
  final DateTime createdAt;
  final List<_TestQuestion> questions;
  final List<int?> answers;
  final int score;

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'title': title,
      'createdAt': createdAt.toIso8601String(),
      'questions': questions.map((item) => item.toJson()).toList(),
      'answers': answers,
      'score': score,
    };
  }

  factory _SavedTest.fromDynamic(dynamic value) {
    if (value is! Map) {
      return _SavedTest(
        id: '',
        title: 'Invalid test',
        createdAt: DateTime.now(),
        questions: const [],
        answers: const [],
        score: 0,
      );
    }
    final map = value.map((k, v) => MapEntry(k.toString(), v));
    final questionRaw = map['questions'];
    final questions = questionRaw is List
        ? questionRaw
              .whereType<Map<String, dynamic>>()
              .map(_TestQuestion.fromJson)
              .toList()
        : <_TestQuestion>[];
    final answersRaw = map['answers'];
    final answers = answersRaw is List
        ? answersRaw
              .map((item) => item == null ? null : (item as num).toInt())
              .toList()
        : List<int?>.filled(questions.length, null);
    return _SavedTest(
      id: (map['id'] ?? '').toString(),
      title: (map['title'] ?? 'Saved test').toString(),
      createdAt:
          DateTime.tryParse((map['createdAt'] ?? '').toString()) ??
          DateTime.now(),
      questions: questions,
      answers: answers,
      score: (map['score'] as num?)?.toInt() ?? 0,
    );
  }
}
