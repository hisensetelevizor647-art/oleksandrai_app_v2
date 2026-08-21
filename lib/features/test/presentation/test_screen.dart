import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:speech_to_text/speech_to_text.dart';

import '../../../core/constants/web_storage_keys.dart';
import '../../../core/models/ai_model_profile.dart';
import '../../../core/prompts/company_prompts.dart';
import '../../../shared/providers/app_bootstrap_provider.dart';
import '../../../shared/widgets/neural_spark_icon.dart';
import 'saved_tests_screen.dart';

class TestScreen extends ConsumerStatefulWidget {
  const TestScreen({super.key});

  @override
  ConsumerState<TestScreen> createState() => _TestScreenState();
}

class _TestScreenState extends ConsumerState<TestScreen> {
  static const _testHistoryKey = 'oa_test_history_v1';

  final promptController = TextEditingController();
  final speech = SpeechToText();
  final imagePicker = ImagePicker();
  bool generating = false;
  bool promptMicListening = false;
  int promptMicSeconds = 0;
  Timer? promptMicTimer;
  String promptMicBaseInput = '';
  int questionCount = 8;
  String testType = 'multiple choice';
  List<_TestQuestion> questions = const [];
  List<int?> answers = const [];

  @override
  void dispose() {
    promptMicTimer?.cancel();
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
                'Make $questionCount questions. Test type: $testType.\n\nRequest:\n$prompt',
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

  Future<void> _exportTestAsInteractiveHtml() async {
    if (questions.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Спочатку згенеруйте або відкрийте тест.')),
      );
      return;
    }

    final questionsJson = jsonEncode(questions.map((q) => q.toJson()).toList());
    final htmlDoc = '''<!DOCTYPE html>
<html lang="uk">
<head>
  <meta charset="UTF-8">
  <meta name="viewport" content="width=device-width, initial-scale=1.0">
  <title>Інтерактивний Тест - OleksandrAi</title>
  <style>
    body { font-family: -apple-system, BlinkMacSystemFont, 'Segoe UI', Roboto, sans-serif; background: #0f172a; color: #f8fafc; padding: 20px; margin: 0; }
    .container { max-width: 680px; margin: 0 auto; background: #1e293b; border-radius: 16px; padding: 24px; box-shadow: 0 10px 25px rgba(0,0,0,0.3); }
    h1 { font-size: 22px; color: #38bdf8; margin-top: 0; }
    .card { background: #334155; border-radius: 12px; padding: 16px; margin-bottom: 16px; }
    .question { font-weight: 600; margin-bottom: 12px; font-size: 16px; }
    .option-btn { display: block; width: 100%; text-align: left; background: #1e293b; border: 1px solid #475569; color: white; padding: 10px 14px; border-radius: 8px; margin-bottom: 8px; cursor: pointer; transition: 0.2s; font-size: 14px; }
    .option-btn:hover { background: #005BBA; }
    .option-btn.correct { background: #16a34a !important; border-color: #22c55e; }
    .option-btn.wrong { background: #dc2626 !important; border-color: #ef4444; }
    .footer { margin-top: 30px; padding: 16px; border-top: 1px solid #475569; display: flex; align-items: center; justify-content: space-between; background: #0f172a; border-radius: 12px; }
    .btn-brand { background: #005BBA; color: white; text-decoration: none; padding: 8px 16px; border-radius: 20px; font-weight: 600; font-size: 13px; }
  </style>
</head>
<body>
  <div class="container">
    <h1>📝 Тест від OleksandrAi</h1>
    <div id="test-body"></div>
    <div class="footer">
      <div style="display:flex;align-items:center;gap:10px;">
        <div style="width:28px;height:28px;border-radius:8px;background:linear-gradient(135deg,#005BBA,#FED500);display:flex;align-items:center;justify-content:center;font-weight:bold;">O</div>
        <span style="font-size:14px;font-weight:600;">Створено в OleksandrAi</span>
      </div>
      <a class="btn-brand" href="https://oleksandrai.netlify.app" target="_blank">Спробувати сервіс</a>
    </div>
  </div>
  <script>
    const data = $questionsJson;
    const container = document.getElementById('test-body');
    data.forEach((q, idx) => {
      const card = document.createElement('div');
      card.className = 'card';
      card.innerHTML = `<div class="question">\${idx + 1}. \${q.question}</div>`;
      q.options.forEach((opt, optIdx) => {
        const btn = document.createElement('button');
        btn.className = 'option-btn';
        btn.innerText = opt;
        btn.onclick = () => {
          if (optIdx === q.correctIndex) {
            btn.classList.add('correct');
          } else {
            btn.classList.add('wrong');
          }
        };
        card.appendChild(btn);
      });
      container.appendChild(card);
    });
  </script>
</body>
</html>''';

    final bytes = utf8.encode(htmlDoc);
    final filePath = await FilePicker.platform.saveFile(
      dialogTitle: 'Експортувати інтерактивний тест HTML',
      fileName: 'oleksandrai_interactive_test.html',
      type: FileType.custom,
      allowedExtensions: ['html'],
      bytes: (Platform.isAndroid || Platform.isIOS) ? Uint8List.fromList(bytes) : null,
    );
    if (filePath != null && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Інтерактивний HTML тест збережено з логотипом та посиланням на oleksandrai.netlify.app!')),
      );
    }
  }

  Future<void> _handleSaveTap() async {
    if (questions.isEmpty) {
      await _openSavedTests();
      return;
    }
    final choice = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(CupertinoIcons.bookmark),
              title: const Text('Зберегти в історії додатку'),
              onTap: () => Navigator.of(context).pop('save_local'),
            ),
            ListTile(
              leading: const Icon(CupertinoIcons.share),
              title: const Text('Поділитись як інтерактивний HTML'),
              subtitle: const Text('З логотипом та посиланням на oleksandrai.netlify.app'),
              onTap: () => Navigator.of(context).pop('share_html'),
            ),
          ],
        ),
      ),
    );
    if (choice == 'save_local') {
      await _saveCurrentTest();
    } else if (choice == 'share_html') {
      await _exportTestAsInteractiveHtml();
    }
  }

  Future<void> _openSavedTests() async {
    if (!mounted) {
      return;
    }
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (context) => const SavedTestsScreen(),
      ),
    );
  }

  Future<void> _pickTestSources() async {
    final action = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            const ListTile(title: Text('Додати джерело тестів')),
            ListTile(
              leading: const Icon(CupertinoIcons.photo_on_rectangle),
              title: const Text('Галерея'),
              onTap: () => Navigator.of(context).pop('gallery'),
            ),
            ListTile(
              leading: const Icon(CupertinoIcons.folder),
              title: const Text('Файли'),
              onTap: () => Navigator.of(context).pop('files'),
            ),
            ListTile(
              leading: const Icon(CupertinoIcons.camera),
              title: const Text('Камера'),
              onTap: () => Navigator.of(context).pop('camera'),
            ),
          ],
        ),
      ),
    );
    if (action == null) {
      return;
    }
    if (action == 'files') {
      await _pickFileSources();
      return;
    }
    if (action == 'gallery') {
      await _pickImageSource(ImageSource.gallery);
      return;
    }
    if (action == 'camera') {
      final source = await _pickCameraSource();
      if (source == 'system') {
        await _pickImageSource(ImageSource.camera);
      } else if (source == 'app') {
        await _openAppCamera();
      }
    }
  }

  Future<void> _pickFileSources() async {
    final result = await FilePicker.platform.pickFiles(
      allowMultiple: true,
      withData: true,
    );
    if (result == null) {
      return;
    }
    final parts = <String>[];
    for (final file in result.files) {
      var text = '';
      if (file.bytes != null) {
        text = String.fromCharCodes(file.bytes!);
      } else if (file.path != null) {
        try {
          text = await File(file.path!).readAsString();
        } catch (_) {
          text = '';
        }
      }
      parts.add(
        text.trim().isEmpty
            ? 'Attached source: ${file.name}'
            : 'Source ${file.name}:\n$text',
      );
    }
    if (parts.isEmpty) {
      return;
    }
    _appendPromptParts(parts);
  }

  Future<String?> _pickCameraSource() {
    return showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            const ListTile(title: Text('Camera source')),
            ListTile(
              leading: const Icon(CupertinoIcons.camera),
              title: const Text('System camera'),
              onTap: () => Navigator.of(context).pop('system'),
            ),
            ListTile(
              leading: const Icon(Icons.center_focus_strong_rounded),
              title: const Text('App camera'),
              onTap: () => Navigator.of(context).pop('app'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _openAppCamera() async {
    var useFrontCamera = false;
    final capture = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setSheetState) => FractionallySizedBox(
            heightFactor: .5,
            child: SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(18, 8, 18, 18),
                child: Column(
                  children: [
                    Expanded(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: Theme.of(context).colorScheme.surfaceContainerHighest,
                          borderRadius: BorderRadius.circular(24),
                        ),
                        child: Center(
                          child: Icon(
                            useFrontCamera
                                ? Icons.photo_camera_front_rounded
                                : Icons.center_focus_strong_rounded,
                            size: 48,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        IconButton.filledTonal(
                          tooltip: 'Flip camera',
                          onPressed: () => setSheetState(
                            () => useFrontCamera = !useFrontCamera,
                          ),
                          icon: const Icon(Icons.flip_camera_android_rounded),
                        ),
                        const Spacer(),
                        IconButton.filled(
                          tooltip: 'Take photo',
                          iconSize: 30,
                          onPressed: () => Navigator.of(context).pop(true),
                          icon: const Icon(CupertinoIcons.circle),
                        ),
                        const Spacer(),
                        const SizedBox(width: 48),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
    if (capture == true) {
      await _pickImageSource(
        ImageSource.camera,
        cameraDevice: useFrontCamera ? CameraDevice.front : CameraDevice.rear,
      );
    }
  }

  Future<void> _pickImageSource(
    ImageSource source, {
    CameraDevice cameraDevice = CameraDevice.rear,
  }) async {
    final picked = await imagePicker.pickImage(
      source: source,
      preferredCameraDevice: cameraDevice,
    );
    if (picked == null) {
      return;
    }
    _appendPromptParts([
      'Attached image source: ${picked.name}. Use it as study context if image analysis is available.',
    ]);
  }

  void _appendPromptParts(List<String> parts) {
    final current = promptController.text.trimRight();
    promptController.text = current.isEmpty
        ? parts.join('\n\n')
        : '$current\n\n${parts.join('\n\n')}';
    promptController.selection = TextSelection.collapsed(
      offset: promptController.text.length,
    );
  }

  Future<void> _openTestTypePicker() async {
    final picked = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            const ListTile(title: Text('Test type')),
            ListTile(
              leading: const Icon(CupertinoIcons.checkmark_square),
              title: const Text('Multiple choice test'),
              subtitle: const Text('Classic options with one correct answer'),
              onTap: () => Navigator.of(context).pop('multiple choice'),
            ),
            ListTile(
              leading: const Icon(CupertinoIcons.square_stack_3d_up),
              title: const Text('Flashcards'),
              subtitle: const Text('Question and answer cards'),
              onTap: () => Navigator.of(context).pop('flashcards'),
            ),
            ListTile(
              leading: const Icon(CupertinoIcons.pencil),
              title: const Text('Written answers'),
              subtitle: const Text('User types the answer'),
              onTap: () => Navigator.of(context).pop('written answers'),
            ),
          ],
        ),
      ),
    );
    if (picked != null) {
      setState(() => testType = picked);
    }
  }

  Future<void> _shareAsInteractiveHtml(BuildContext context) async {
    if (questions.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Спочатку згенеруйте тест!')),
      );
      return;
    }
    final buffer = StringBuffer();
    buffer.writeln('<!DOCTYPE html>');
    buffer.writeln('<html lang="uk">');
    buffer.writeln('<head><meta charset="utf-8"/><meta name="viewport" content="width=device-width, initial-scale=1.0"/>');
    buffer.writeln('<title>OleksandrAi Інтерактивний тест</title>');
    buffer.writeln('<style>');
    buffer.writeln('body { font-family: system-ui, -apple-system, sans-serif; background: #0f172a; color: #f8fafc; margin: 0; padding: 24px; }');
    buffer.writeln('.card { background: #1e293b; border-radius: 16px; padding: 20px; margin-bottom: 20px; border: 1px solid #334155; }');
    buffer.writeln('.btn { background: #6366f1; color: white; border: none; padding: 10px 18px; border-radius: 10px; cursor: pointer; font-size: 15px; margin-top: 12px; }');
    buffer.writeln('.option { display: block; margin: 8px 0; padding: 10px 14px; background: #334155; border-radius: 8px; cursor: pointer; }');
    buffer.writeln('</style></head><body>');
    buffer.writeln('<h1>📝 Інтерактивний тест OleksandrAi</h1>');
    buffer.writeln('<p>Формат: $testType | Запитань: ${questions.length}</p>');
    for (int i = 0; i < questions.length; i++) {
      final q = questions[i];
      buffer.writeln('<div class="card">');
      buffer.writeln('<h3>${i + 1}. ${q.question}</h3>');
      for (final opt in q.options) {
        buffer.writeln('<label class="option"><input type="radio" name="q$i" value="$opt"> $opt</label>');
      }
      buffer.writeln('</div>');
    }
    buffer.writeln('<div style="margin-top: 32px; padding: 16px; background: rgba(99,102,241,0.15); border-radius: 14px; border: 1px solid rgba(99,102,241,0.3); text-align: center;">');
    buffer.writeln('<p style="margin: 0; font-size: 15px;">⚡ Спробувати сервіс: <a href="https://oleksandrai.netlify.app" target="_blank" style="color: #818cf8; font-weight: bold; text-decoration: none;">oleksandrai.netlify.app</a></p>');
    buffer.writeln('</div></body></html>');

    final html = buffer.toString();
    final bytes = utf8.encode(html);
    final filePath = await FilePicker.platform.saveFile(
      dialogTitle: 'Поділитися / Зберегти інтерактивний тест HTML',
      fileName: 'oleksandrai_test_preview.html',
      type: FileType.custom,
      allowedExtensions: ['html'],
      bytes: (Platform.isAndroid || Platform.isIOS) ? Uint8List.fromList(bytes) : null,
    );
    if (filePath != null) {
      if (!Platform.isAndroid && !Platform.isIOS) {
        await File(filePath).writeAsString(html);
      }
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Інтерактивний HTML тест збережено!')),
        );
      }
    }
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

  Future<void> _openModelPicker({String? subSection}) async {
    final selectedId = ref.read(selectedModelProvider);
    final profiles = ref.read(modelProfilesProvider);

    final models4 = profiles.where((p) => p.id.endsWith('-4') || p.id == 'design-1-3').toList();
    final models3 = profiles.where((p) => p.id.endsWith('-3') || p.id == 'jules' || p.id == 'design-1-2').toList();
    final legacyModels = profiles.where((p) => !models4.contains(p) && !models3.contains(p)).toList();

    List<Widget> items;
    if (subSection == '3.0') {
      items = [
        ListTile(
          leading: const Icon(CupertinoIcons.arrow_left),
          title: const Text('Назад до 4.0 моделей', style: TextStyle(fontWeight: FontWeight.bold)),
          onTap: () => Navigator.of(context).pop('__back__'),
        ),
        const Divider(),
        ...models3.map(
          (profile) => ListTile(
            leading: Icon(
              profile.id == selectedId ? CupertinoIcons.checkmark_circle_fill : CupertinoIcons.circle,
            ),
            title: Text(profile.displayName),
            onTap: () => Navigator.of(context).pop(profile.id),
          ),
        ),
      ];
    } else if (subSection == 'old') {
      items = [
        ListTile(
          leading: const Icon(CupertinoIcons.arrow_left),
          title: const Text('Назад до 4.0 моделей', style: TextStyle(fontWeight: FontWeight.bold)),
          onTap: () => Navigator.of(context).pop('__back__'),
        ),
        const Divider(),
        ...legacyModels.map(
          (profile) => ListTile(
            leading: Icon(
              profile.id == selectedId ? CupertinoIcons.checkmark_circle_fill : CupertinoIcons.circle,
            ),
            title: Text(profile.displayName),
            onTap: () => Navigator.of(context).pop(profile.id),
          ),
        ),
      ];
    } else {
      items = [
        ...models4.map(
          (profile) => ListTile(
            leading: Icon(
              profile.id == selectedId ? CupertinoIcons.checkmark_circle_fill : CupertinoIcons.circle,
            ),
            title: Text(profile.displayName),
            onTap: () => Navigator.of(context).pop(profile.id),
          ),
        ),
        const Divider(),
        ListTile(
          leading: const Icon(CupertinoIcons.folder),
          title: const Text('Old 3.0 models'),
          trailing: const Icon(CupertinoIcons.chevron_right, size: 16),
          onTap: () => Navigator.of(context).pop('__section_3.0__'),
        ),
        ListTile(
          leading: const Icon(CupertinoIcons.archivebox),
          title: const Text('Older models (Pro, Flash, Thinking)'),
          trailing: const Icon(CupertinoIcons.chevron_right, size: 16),
          onTap: () => Navigator.of(context).pop('__section_old__'),
        ),
      ];
    }

    final picked = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: ListView(shrinkWrap: true, children: items),
      ),
    );
    if (picked == null) {
      return;
    }
    if (picked == '__back__') {
      if (mounted) {
        await _openModelPicker();
      }
      return;
    }
    if (picked == '__section_3.0__') {
      if (mounted) {
        await _openModelPicker(subSection: '3.0');
      }
      return;
    }
    if (picked == '__section_old__') {
      if (mounted) {
        await _openModelPicker(subSection: 'old');
      }
      return;
    }
    ref.read(selectedModelProvider.notifier).state = picked;
    await ref.read(parityStorageProvider).setAiMode(picked);
  }

  Future<void> _togglePromptMic() async {
    if (promptMicListening) {
      await speech.stop();
      promptMicTimer?.cancel();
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
          promptMicTimer?.cancel();
          setState(() => promptMicListening = false);
        }
      },
      onError: (_) {
        if (mounted && promptMicListening) {
          promptMicTimer?.cancel();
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
      promptMicSeconds = 0;
      promptMicBaseInput = promptController.text.trim();
    });
    promptMicTimer?.cancel();
    promptMicTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted && promptMicListening) {
        setState(() => promptMicSeconds += 1);
      }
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
          promptMicTimer?.cancel();
          setState(() => promptMicListening = false);
        }
      },
    );
  }

  void _resetStudio() {
    promptMicTimer?.cancel();
    unawaited(speech.stop());
    promptController.clear();
    if (!mounted) {
      return;
    }
    setState(() {
      generating = false;
      promptMicListening = false;
      promptMicSeconds = 0;
      promptMicBaseInput = '';
      questionCount = 8;
      testType = 'multiple choice';
      questions = const [];
      answers = const [];
    });
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<int>(testStudioResetCounterProvider, (previous, next) {
      if (previous != null && previous != next) {
        _resetStudio();
      }
    });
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
                    tooltip: 'Share test',
                    customIcon: AppSvgIcons.icon(AppSvgIcons.share2Svg, size: 18, color: scheme.onSurface),
                    onPressed: () => _shareAsInteractiveHtml(context),
                  ),
                  const SizedBox(width: 8),
                  GestureDetector(
                    onDoubleTap: _openSavedTests,
                    child: _RoundIconButton(
                      tooltip: questions.isEmpty ? 'Saved tests' : 'Save test',
                      icon: CupertinoIcons.bookmark,
                      onPressed: _handleSaveTap,
                    ),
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
                micSeconds: promptMicSeconds,
                onModelTap: _openModelPicker,
                onAddSource: _pickTestSources,
                onToolsTap: _openTestTypePicker,
                onExpandPrompt: _openPromptEditor,
                onMic: _togglePromptMic,
                onGenerate: _generate,
                onStop: () => setState(() => generating = false),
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
    this.icon,
    this.customIcon,
    required this.onPressed,
  });

  final String tooltip;
  final IconData? icon;
  final Widget? customIcon;
  final void Function() onPressed;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: tooltip,
      onPressed: onPressed,
      icon: customIcon ?? Icon(icon ?? CupertinoIcons.circle),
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
    required this.micSeconds,
    required this.onModelTap,
    required this.onAddSource,
    required this.onToolsTap,
    required this.onExpandPrompt,
    required this.onMic,
    required this.onGenerate,
    this.onStop,
  });

  final TextEditingController controller;
  final String modelLabel;
  final bool generating;
  final bool micListening;
  final int micSeconds;
  final Future<void> Function() onModelTap;
  final Future<void> Function() onAddSource;
  final Future<void> Function() onToolsTap;
  final Future<void> Function() onExpandPrompt;
  final Future<void> Function() onMic;
  final Future<void> Function() onGenerate;
  final VoidCallback? onStop;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return ValueListenableBuilder<TextEditingValue>(
      valueListenable: controller,
      builder: (context, value, _) {
        final maxLines = _promptMaxLines(context, value.text);
        final showFullscreen = value.text.trim().length >= 300;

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
              ConstrainedBox(
                constraints: BoxConstraints(
                  maxHeight: MediaQuery.sizeOf(context).height * 0.5,
                ),
                child: TextField(
                  controller: controller,
                  minLines: 1,
                  maxLines: null,
                  decoration: const InputDecoration.collapsed(
                    hintText: 'Про що створити тест?',
                  ),
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  IconButton(
                    tooltip: 'Додати джерело',
                    onPressed: generating ? null : onAddSource,
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints.tightFor(width: 36, height: 36),
                    icon: Icon(CupertinoIcons.plus, size: 20, color: scheme.primary),
                  ),
                  const SizedBox(width: 2),
                  IconButton(
                    tooltip: 'Формат тесту',
                    onPressed: onToolsTap,
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints.tightFor(width: 36, height: 36),
                    icon: AppSvgIcons.icon(
                      AppSvgIcons.testFormatSwitchSvg,
                      size: 18,
                      color: scheme.onSurface,
                    ),
                  ),
                  const SizedBox(width: 2),
                  TextButton(
                    onPressed: onModelTap,
                    style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          modelLabel,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: scheme.onSurface,
                          ),
                        ),
                        const SizedBox(width: 2),
                        Icon(
                          CupertinoIcons.chevron_down,
                          size: 12,
                          color: scheme.onSurfaceVariant,
                        ),
                      ],
                    ),
                  ),
                  const Spacer(),
                  if (micListening)
                    Padding(
                      padding: const EdgeInsets.only(right: 4),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                          color: (isDark ? const Color(0xFF27272A) : const Color(0xFF18181B))
                              .withValues(alpha: 0.18),
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(
                            color: isDark ? Colors.white70 : const Color(0xFF18181B),
                          ),
                        ),
                        child: Text(
                          '${micSeconds}s',
                          style: TextStyle(
                            color: isDark ? Colors.white : const Color(0xFF18181B),
                            fontWeight: FontWeight.bold,
                            fontSize: 11,
                          ),
                        ),
                      ),
                    ),
                  Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      color: micListening
                          ? (isDark ? const Color(0xFF27272A) : const Color(0xFF18181B))
                          : (isDark ? const Color(0xFF27272A) : const Color(0xFFE4E4E7)),
                      shape: BoxShape.circle,
                    ),
                    child: Material(
                      color: Colors.transparent,
                      child: InkWell(
                        customBorder: const CircleBorder(),
                        onTap: generating ? null : onMic,
                        child: Tooltip(
                          message: micListening ? 'Зупинити мікрофон' : 'Мікрофон',
                          child: Center(
                            child: Icon(
                              micListening ? Icons.stop_rounded : Icons.mic_rounded,
                              size: 19,
                              color: micListening
                                  ? Colors.white
                                  : (isDark ? Colors.white : const Color(0xFF18181B)),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 5),
                  Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      color: generating
                          ? (isDark ? const Color(0xFF27272A) : const Color(0xFF18181B))
                          : (scheme.primary.value != 0xFF000000 && scheme.primary.value != 0xFFFFFFFF
                              ? scheme.primary
                              : (isDark ? Colors.white : const Color(0xFF18181B))),
                      shape: BoxShape.circle,
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.15),
                          blurRadius: 3,
                          offset: const Offset(0, 1),
                        ),
                      ],
                    ),
                    child: Material(
                      color: Colors.transparent,
                      child: InkWell(
                        customBorder: const CircleBorder(),
                        onTap: generating ? onStop : onGenerate,
                        child: Tooltip(
                          message: generating ? 'Зупинити' : 'Згенерувати',
                          child: Center(
                            child: Icon(
                              generating ? Icons.stop_rounded : Icons.arrow_upward_rounded,
                              size: 19,
                              color: generating
                                  ? Colors.white
                                  : (scheme.primary.value != 0xFF000000 && scheme.primary.value != 0xFFFFFFFF
                                      ? scheme.onPrimary
                                      : (isDark ? Colors.black : Colors.white)),
                            ),
                          ),
                        ),
                      ),
                    ),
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

int _promptMaxLines(BuildContext context, String value) {
  final maxAllowed = ((MediaQuery.sizeOf(context).height * .5) / 24)
      .floor()
      .clamp(1, 22)
      .toInt();
  final calculated = 1 + (value.trim().length ~/ 64);
  if (calculated < 1) {
    return 1;
  }
  if (calculated > maxAllowed) {
    return maxAllowed;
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
