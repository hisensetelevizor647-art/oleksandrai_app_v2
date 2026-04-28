import 'package:flutter_test/flutter_test.dart';
import 'package:oleksandrai_app_v2/core/parity/web_parity_manifest.dart';
import 'package:oleksandrai_app_v2/core/routing/mode_router.dart';

void main() {
  group('ModeRouter parity mapping', () {
    final router = ModeRouter(WebParityManifest.fallback());

    test('routes pro-3 to Groq scout model', () {
      final route = router.resolveChatRoute('pro-3', const ChatRouteContext());
      expect(route.provider, RouteProvider.groq);
      expect(route.model, 'meta-llama/llama-4-scout-17b-16e-instruct');
    });

    test('routes ultra-3 to OpenRouter power map', () {
      final route = router.resolveChatRoute(
        'ultra-3',
        const ChatRouteContext(ultraPowerLevel: 'high'),
      );
      expect(route.provider, RouteProvider.openrouter);
      expect(route.model, 'meta-llama/llama-3.3-70b-instruct:free');
    });

    test('routes search ai mode to pollinations', () {
      final route = router.resolveSearchRoute('ai');
      expect(route.aiSearchMode, isTrue);
      expect(route.provider, RouteProvider.pollinations);
    });

    test('resolve mode behavior contract', () {
      final behavior = router.resolveModeBehavior('chat');
      expect(behavior.mode, 'chat');
      expect(behavior.entry, isNotEmpty);
      expect(behavior.exit, isNotEmpty);
    });
  });
}
