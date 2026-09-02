import '../parity/web_parity_manifest.dart';

enum RouteProvider {
  groq,
  pollinations,
  openrouter,
  gemini,
  siliconflow,
  hypereal,
  searchapi,
}

class ChatRouteContext {
  const ChatRouteContext({
    this.ultraPowerLevel = 'ultra',
    this.designMode = false,
  });

  final String ultraPowerLevel;
  final bool designMode;
}

class ChatRoute {
  const ChatRoute({
    required this.provider,
    required this.endpointKey,
    required this.providerKey,
    required this.model,
    required this.temperature,
    required this.maxTokens,
    this.reasoningEffort,
  });

  final RouteProvider provider;
  final String endpointKey;
  final String providerKey;
  final String model;
  final double temperature;
  final int maxTokens;
  final String? reasoningEffort;
}

class ImageRoute {
  const ImageRoute({
    required this.model,
    required this.primaryProvider,
    required this.fallbackProviders,
  });

  final String model;
  final RouteProvider primaryProvider;
  final List<RouteProvider> fallbackProviders;
}

class SearchRoute {
  const SearchRoute({
    required this.aiSearchMode,
    required this.provider,
    required this.endpointKey,
    this.model,
  });

  final bool aiSearchMode;
  final RouteProvider provider;
  final String endpointKey;
  final String? model;
}

class ModeBehavior {
  const ModeBehavior({
    required this.mode,
    required this.entry,
    required this.exit,
    required this.fallback,
    required this.actions,
  });

  final String mode;
  final String entry;
  final String exit;
  final String fallback;
  final List<String> actions;
}

class ModeRouter {
  const ModeRouter(this.manifest);

  final WebParityManifest manifest;

  ChatRoute resolveChatRoute(String aiMode, ChatRouteContext context) {
    final normalized = manifest.modeRouting.legacyModeMap[aiMode] ?? aiMode;
    final profiles = manifest.modelProfiles;
    final explicitProfile = profiles[normalized];
    final profile = explicitProfile ?? profiles['pro-3'];

    if (normalized == 'ultra-4') {
      return ChatRoute(
        provider: RouteProvider.gemini,
        endpointKey: 'geminiGenerateContent',
        providerKey: 'gemini',
        model: explicitProfile?.model.isNotEmpty == true
            ? explicitProfile!.model
            : 'gemini-3.7-flash',
        temperature: profile?.temperature ?? 0.7,
        maxTokens: profile?.maxTokens ?? 16384,
        reasoningEffort: context.ultraPowerLevel,
      );
    }

    if (normalized == 'pro-4') {
      return ChatRoute(
        provider: RouteProvider.openrouter,
        endpointKey: 'openRouterChat',
        providerKey: 'openrouter',
        model: explicitProfile?.model.isNotEmpty == true
            ? explicitProfile!.model
            : 'cohere/north-mini-code:free',
        temperature: profile?.temperature ?? 0.6,
        maxTokens: profile?.maxTokens ?? 8192,
      );
    }

    if (normalized == 'jules-4') {
      return ChatRoute(
        provider: RouteProvider.gemini,
        endpointKey: 'geminiGenerateContent',
        providerKey: 'gemini',
        model: explicitProfile?.model.isNotEmpty == true
            ? explicitProfile!.model
            : 'antigravity-preview-05-2026',
        temperature: profile?.temperature ?? 0.5,
        maxTokens: profile?.maxTokens ?? 16384,
        reasoningEffort: 'medium',
      );
    }

    if (normalized == 'fast-4') {
      return ChatRoute(
        provider: RouteProvider.openrouter,
        endpointKey: 'openRouterChat',
        providerKey: 'openrouter',
        model: profile?.model.isNotEmpty == true
            ? profile!.model
            : 'liquid/lfm-2.5-2.6b:free',
        temperature: profile?.temperature ?? 0.6,
        maxTokens: profile?.maxTokens ?? 8192,
      );
    }

    if (normalized == 'thinking-4') {
      return ChatRoute(
        provider: RouteProvider.openrouter,
        endpointKey: 'openRouterChat',
        providerKey: 'openrouter',
        model: profile?.model.isNotEmpty == true
            ? profile!.model
            : 'liquid/lfm-2.5-2.6b:free',
        temperature: profile?.temperature ?? 1.0,
        maxTokens: profile?.maxTokens ?? 16384,
        reasoningEffort: context.ultraPowerLevel,
      );
    }

    if (normalized == 'design-1-3') {
      return ChatRoute(
        provider: RouteProvider.openrouter,
        endpointKey: 'openRouterChat',
        providerKey: 'openrouter',
        model: profile?.model.isNotEmpty == true
            ? profile!.model
            : 'cohere/north-mini-code:free',
        temperature: 0.6,
        maxTokens: 8192,
      );
    }

    if (normalized == 'ultra-3') {
      final selectedPower =
          manifest.modeRouting.openRouterPower.containsKey(
            context.ultraPowerLevel,
          )
          ? context.ultraPowerLevel
          : 'ultra';
      final model =
          manifest.modeRouting.openRouterPower[selectedPower] ??
          profile?.model ??
          'openai/gpt-oss-120b:free';

      return ChatRoute(
        provider: RouteProvider.openrouter,
        endpointKey: 'openRouterChat',
        providerKey: 'openrouter',
        model: model,
        temperature: profile?.temperature ?? 0.7,
        maxTokens: profile?.maxTokens ?? 8192,
      );
    }

    if (normalized == 'design-1-2' || context.designMode) {
      return ChatRoute(
        provider: RouteProvider.openrouter,
        endpointKey: 'openRouterChat',
        providerKey: 'openrouter',
        model: manifest.modeRouting.openRouterDesignModel.isNotEmpty
            ? manifest.modeRouting.openRouterDesignModel
            : 'nousresearch/hermes-3-llama-3.1-405b:free',
        temperature: 0.6,
        maxTokens: 8192,
      );
    }

    if (normalized == 'pro-3' ||
        normalized == 'fast-3' ||
        normalized == 'thinking-3' ||
        normalized == 'jules') {
      final mappedModel =
          manifest.modeRouting.groqModelRouting[normalized] ??
          profile?.model ??
          'qwen/qwen3.6-27b';

      return ChatRoute(
        provider: RouteProvider.groq,
        endpointKey: 'groqChat',
        providerKey: 'groq',
        model: mappedModel,
        temperature: profile?.temperature ?? 0.7,
        maxTokens: profile?.maxTokens ?? 4096,
        reasoningEffort: normalized == 'thinking-3' ? 'medium' : null,
      );
    }

    if (normalized == 'pro' ||
        normalized == 'flash' ||
        normalized == 'thinking') {
      final mappedModel =
          manifest.modeRouting.pollinationsModelRouting[normalized] ??
          profile?.model ??
          'openai';
      return ChatRoute(
        provider: RouteProvider.pollinations,
        endpointKey: 'pollinationsChat',
        providerKey: 'pollinations',
        model: mappedModel,
        temperature: profile?.temperature ?? 0.7,
        maxTokens: profile?.maxTokens ?? 4096,
      );
    }

    if (normalized == 'gemini') {
      return ChatRoute(
        provider: RouteProvider.gemini,
        endpointKey: 'geminiGenerateContent',
        providerKey: 'gemini',
        model: profile?.model.isNotEmpty == true
            ? profile!.model
            : 'gemini-2.0-flash-exp',
        temperature: profile?.temperature ?? 0.7,
        maxTokens: profile?.maxTokens ?? 4096,
      );
    }

    return resolveChatRoute('pro-3', context);
  }

  ImageRoute resolveImageRoute(
    String imageModel, {
    bool preferHypereal = false,
  }) {
    final normalized =
        manifest.modeRouting.imageModelMap.containsKey(imageModel)
        ? imageModel
        : 'fast';
    final model =
        manifest.modeRouting.imageModelMap[normalized] ??
        'black-forest-labs/FLUX.1-schnell';

    if (preferHypereal || normalized == 'ultra') {
      return ImageRoute(
        model: model,
        primaryProvider: RouteProvider.hypereal,
        fallbackProviders: const [
          RouteProvider.siliconflow,
          RouteProvider.gemini,
        ],
      );
    }

    return ImageRoute(
      model: model,
      primaryProvider: RouteProvider.siliconflow,
      fallbackProviders: const [RouteProvider.hypereal, RouteProvider.gemini],
    );
  }

  SearchRoute resolveSearchRoute(String mode) {
    if (mode == 'ai') {
      final model =
          manifest.modeRouting.pollinationsModelRouting['search'] ??
          'sonar-reasoning';
      return SearchRoute(
        aiSearchMode: true,
        provider: RouteProvider.pollinations,
        endpointKey: 'pollinationsChat',
        model: model,
      );
    }

    return const SearchRoute(
      aiSearchMode: false,
      provider: RouteProvider.searchapi,
      endpointKey: 'searchApi',
    );
  }

  ModeBehavior resolveModeBehavior(String mode) {
    final normalized = mode.toLowerCase();
    final modeData = manifest.modeBehavior[normalized];
    final modeMap = modeData is Map
        ? modeData.cast<String, dynamic>()
        : const <String, dynamic>{};
    final actions = manifest.actionHandlers.entries
        .where((entry) => entry.key.toLowerCase().contains(normalized))
        .expand((entry) => entry.value)
        .toSet()
        .toList(growable: false);

    return ModeBehavior(
      mode: mode,
      entry: (modeMap['entry'] ?? 'persist-selection').toString(),
      exit: (modeMap['exit'] ?? 'save-state').toString(),
      fallback: (modeMap['fallback'] ?? 'pro-3').toString(),
      actions: actions,
    );
  }

  List<String> resolveStateTransitions(String key) {
    return manifest.stateTransitions[key] ?? const <String>[];
  }
}
