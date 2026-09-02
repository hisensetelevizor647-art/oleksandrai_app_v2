import 'package:flutter_test/flutter_test.dart';
import 'package:oleksandrai_app_v2/core/parity/web_parity_manifest.dart';
import 'package:oleksandrai_app_v2/core/routing/mode_router.dart';
import 'package:oleksandrai_app_v2/core/utils/canvas_exporter.dart';
import 'package:oleksandrai_app_v2/features/learn/domain/learn_notebook.dart';

void main() {
  group('Agent 4.0 & ModeRouter Tests', () {
    final router = ModeRouter(WebParityManifest.fallback());

    test('routes jules-4 to Gemini antigravity-preview-05-2026', () {
      final route = router.resolveChatRoute('jules-4', const ChatRouteContext());
      expect(route.provider, RouteProvider.gemini);
      expect(route.model, 'antigravity-preview-05-2026');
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
}
