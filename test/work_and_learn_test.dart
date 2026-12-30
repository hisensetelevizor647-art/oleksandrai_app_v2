import 'package:flutter_test/flutter_test.dart';
import 'package:oleksandrai_app_v2/core/parity/web_parity_manifest.dart';
import 'package:oleksandrai_app_v2/core/routing/mode_router.dart';
import 'package:oleksandrai_app_v2/core/utils/canvas_exporter.dart';
import 'package:oleksandrai_app_v2/core/utils/chat_title_helper.dart';
import 'package:oleksandrai_app_v2/features/learn/domain/learn_notebook.dart';

void main() {
  group('Agent 4.0 & ModeRouter Tests', () {
    final router = ModeRouter(WebParityManifest.fallback());

    test('routes jules-4 to Gemini gemini-2.5-pro and 4.0 modes to live OpenRouter models', () {
      final route = router.resolveChatRoute('jules-4', const ChatRouteContext());
      expect(route.provider, RouteProvider.gemini);
      expect(route.model, 'gemini-2.5-pro');

      expect(
        router.resolveChatRoute('pro-4', const ChatRouteContext()).model,
        'google/gemma-4-31b-it:free',
      );
      expect(
        router.resolveChatRoute('fast-4', const ChatRouteContext()).model,
        'google/gemma-4-26b-a4b-it:free',
      );
      expect(
        router.resolveChatRoute('thinking-4', const ChatRouteContext()).model,
        'nvidia/nemotron-3-nano-omni-30b-a3b-reasoning:free',
      );
      expect(
        router.resolveChatRoute('design-1-3', const ChatRouteContext()).model,
        'z-ai/glm-5.3:free',
      );
    });
  });

  group('CanvasExporter Tests', () {
    test('extracts code blocks from markdown text', () {
      const markdown = '''
Here is the python implementation:
```python
def solve():
    return 42
```
And here is html:
```html
<h1>Hello World</h1>
```
''';
      final blocks = CanvasExporter.extractCodeBlocks(markdown);
      expect(blocks.length, 2);
      expect(blocks[0].language, 'python');
      expect(blocks[0].code.contains('return 42'), isTrue);
      expect(blocks[1].language, 'html');
      expect(blocks[1].code.contains('Hello World'), isTrue);
    });

    test('generates valid docx bytes package', () {
      final bytes = CanvasExporter.createDocxBytes(
        '# Title\nThis is a test paragraph for DOCX generation.',
      );
      expect(bytes.isNotEmpty, isTrue);
      // Valid ZIP archive starts with PK signature
      expect(bytes[0], 0x50);
      expect(bytes[1], 0x4B);
    });

    test('generates valid zip bytes package for multi-file code project', () {
      const blocks = [
        ExtractedCodeBlock(language: 'html', code: '<h1>Test</h1>', fileExtension: 'html'),
        ExtractedCodeBlock(language: 'css', code: 'body { color: red; }', fileExtension: 'css'),
        ExtractedCodeBlock(language: 'javascript', code: 'console.log("hi");', fileExtension: 'js'),
      ];
      final zipBytes = CanvasExporter.createZipBytes(blocks, markdownText: '# Project Docs');
      expect(zipBytes.isNotEmpty, isTrue);
      expect(zipBytes[0], 0x50);
      expect(zipBytes[1], 0x4B);
    });

    test('builds full HTML preview from code blocks or text', () {
      const blocks = [
        ExtractedCodeBlock(language: 'html', code: '<div id="app">Hello</div>', fileExtension: 'html'),
      ];
      final html = CanvasExporter.buildPreviewHtml(text: 'Some text', codeBlocks: blocks);
      expect(html, '<div id="app">Hello</div>');

      final fallbackHtml = CanvasExporter.buildPreviewHtml(text: 'Simple text', codeBlocks: const []);
      expect(fallbackHtml.contains('<!DOCTYPE html>'), isTrue);
      expect(fallbackHtml.contains('Simple text'), isTrue);
    });
  });

  group('Learn Notebooks Domain Tests', () {
    test('serializes and deserializes LearnNotebook with resources', () {
      final resource = LearnResource(
        id: 'res-1',
        title: 'Quantum Computing Notes',
        type: LearnResourceType.file,
        content: 'Superposition and entanglement principles...',
        createdAt: DateTime.now(),
      );

      final notebook = LearnNotebook(
        id: 'nb-1',
        title: 'Physics 101',
        emoji: '🔬',
        resources: [resource],
        createdAt: DateTime.now(),
        updatedAt: DateTime.now(),
      );

      final json = notebook.toJson();
      final revived = LearnNotebook.fromJson(json);

      expect(revived.id, 'nb-1');
      expect(revived.title, 'Physics 101');
      expect(revived.emoji, '🔬');
      expect(revived.resources.length, 1);
      expect(revived.resources.first.title, 'Quantum Computing Notes');
      expect(revived.resources.first.type, LearnResourceType.file);
    });
  });

  group('ChatTitleHelper Tests', () {
    test('cleans conversational greetings and derives concise smart title in Ukrainian', () {
      final title1 = ChatTitleHelper.deriveSmartTitle('Привіт, допоможи мені створити алгоритм сортування масиву');
      expect(title1, 'Створити алгоритм сортування масиву');

      final title2 = ChatTitleHelper.deriveSmartTitle('Добрий день! Розкажи про чорні діри та горизонт подій');
      expect(title2, 'Чорні діри та горизонт подій');

      final title3 = ChatTitleHelper.deriveSmartTitle('Будь ласка, напиши простий веб-сервер на Go');
      expect(title3, 'Простий веб-сервер на Go');
    });

    test('cleans conversational greetings in English and handles fallback', () {
      final title1 = ChatTitleHelper.deriveSmartTitle('Hello, can you help me build a Flutter app');
      expect(title1, 'Build a Flutter app');

      final title2 = ChatTitleHelper.deriveSmartTitle('   ');
      expect(title2, 'Новий чат');
    });
  });
}
