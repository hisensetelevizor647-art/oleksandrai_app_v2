import 'ui_element_logic_record.dart';

class WebParityManifest {
  WebParityManifest({
    required this.generatedAt,
    required this.webRoot,
    required this.providers,
    required this.endpoints,
    required this.modelProfiles,
    required this.modeRouting,
    required this.storageKeys,
    required this.uiTokens,
    required this.featureFlags,
    required this.uiElements,
    required this.stateTransitions,
    required this.actionHandlers,
    required this.modeBehavior,
  });

  final DateTime generatedAt;
  final String webRoot;
  final ManifestProviders providers;
  final Map<String, String> endpoints;
  final Map<String, ManifestModelProfile> modelProfiles;
  final ManifestModeRouting modeRouting;
  final List<String> storageKeys;
  final Map<String, String> uiTokens;
  final ManifestFeatureFlags featureFlags;
  final List<UiElementLogicRecord> uiElements;
  final Map<String, List<String>> stateTransitions;
  final Map<String, List<String>> actionHandlers;
  final Map<String, dynamic> modeBehavior;

  factory WebParityManifest.fromJson(Map<String, dynamic> json) {
    final providersJson =
        (json['providers'] as Map?)?.cast<String, dynamic>() ??
        const <String, dynamic>{};
    final endpointsJson =
        (json['endpoints'] as Map?)?.cast<String, dynamic>() ??
        const <String, dynamic>{};
    final profileJson =
        (json['modelProfiles'] as Map?)?.cast<String, dynamic>() ??
        const <String, dynamic>{};
    final routingJson =
        (json['modeRouting'] as Map?)?.cast<String, dynamic>() ??
        const <String, dynamic>{};
    final uiTokensJson =
        (json['uiTokens'] as Map?)?.cast<String, dynamic>() ??
        const <String, dynamic>{};
    final featureFlagsJson =
        (json['featureFlags'] as Map?)?.cast<String, dynamic>() ??
        const <String, dynamic>{};

    final parsedProfiles = <String, ManifestModelProfile>{};
    for (final entry in profileJson.entries) {
      final value = entry.value;
      if (value is Map<String, dynamic>) {
        parsedProfiles[entry.key] = ManifestModelProfile.fromJson(
          entry.key,
          value,
        );
      } else if (value is Map) {
        parsedProfiles[entry.key] = ManifestModelProfile.fromJson(
          entry.key,
          value.cast<String, dynamic>(),
        );
      }
    }

    final uiElements = ((json['uiElements'] as List?) ?? const <dynamic>[])
        .whereType<Map>()
        .map(
          (entry) =>
              UiElementLogicRecord.fromJson(entry.cast<String, dynamic>()),
        )
        .toList(growable: false);

    return WebParityManifest(
      generatedAt:
          DateTime.tryParse((json['generatedAt'] ?? '').toString()) ??
          DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
      webRoot: (json['webRoot'] ?? '').toString(),
      providers: ManifestProviders.fromJson(providersJson),
      endpoints: endpointsJson.map(
        (key, value) => MapEntry(key, (value ?? '').toString()),
      ),
      modelProfiles: parsedProfiles,
      modeRouting: ManifestModeRouting.fromJson(routingJson),
      storageKeys:
          (json['storageKeys'] as List?)
              ?.map((item) => item.toString())
              .toList(growable: false) ??
          const <String>[],
      uiTokens: uiTokensJson.map(
        (key, value) => MapEntry(key, (value ?? '').toString()),
      ),
      featureFlags: ManifestFeatureFlags.fromJson(featureFlagsJson),
      uiElements: uiElements,
      stateTransitions: _toStringListMap(json['stateTransitions']),
      actionHandlers: _toStringListMap(json['actionHandlers']),
      modeBehavior:
          (json['modeBehavior'] as Map?)?.cast<String, dynamic>() ??
          const <String, dynamic>{},
    );
  }

  factory WebParityManifest.fallback() {
    return WebParityManifest(
      generatedAt: DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
      webRoot: '',
      providers: ManifestProviders.empty(),
      endpoints: const {
        'groqChat': 'https://api.groq.com/openai/v1/chat/completions',
        'pollinationsChat': 'https://gen.pollinations.ai/v1/chat/completions',
        'openRouterChat': 'https://openrouter.ai/api/v1/chat/completions',
        'searchApi': 'https://www.searchapi.io/api/v1/search',
        'siliconFlowImage': 'https://api.siliconflow.com/v1/images/generations',
        'hyperealImage': 'https://api.hypereal.cloud/api/v1/images/generate',
        'openMeteo': 'https://api.open-meteo.com/v1/forecast',
        'nominatimSearch': 'https://nominatim.openstreetmap.org/search',
        'rss2json': 'https://api.rss2json.com/v1/api.json',
      },
      modelProfiles: {
        'pro-3': const ManifestModelProfile(
          id: 'pro-3',
          model: 'meta-llama/llama-4-scout-17b-16e-instruct',
          temperature: 1,
          maxTokens: 8192,
        ),
        'fast-3': const ManifestModelProfile(
          id: 'fast-3',
          model: 'qwen/qwen3-32b',
          temperature: 0.6,
          maxTokens: 4096,
        ),
        'thinking-3': const ManifestModelProfile(
          id: 'thinking-3',
          model: 'openai/gpt-oss-120b',
          temperature: 1,
          maxTokens: 8192,
        ),
        'ultra-3': const ManifestModelProfile(
          id: 'ultra-3',
          model: 'openai/gpt-oss-120b:free',
          temperature: 0.7,
          maxTokens: 8192,
        ),
        'jules': const ManifestModelProfile(
          id: 'jules',
          model: 'meta-llama/llama-4-scout-17b-16e-instruct',
          temperature: 0.9,
          maxTokens: 8192,
        ),
        'pro': const ManifestModelProfile(
          id: 'pro',
          model: 'kimi',
          temperature: 0.7,
          maxTokens: 4096,
        ),
        'flash': const ManifestModelProfile(
          id: 'flash',
          model: 'deepseek',
          temperature: 0.5,
          maxTokens: 4096,
        ),
        'thinking': const ManifestModelProfile(
          id: 'thinking',
          model: 'openai',
          temperature: 1,
          maxTokens: 4096,
        ),
      },
      modeRouting: ManifestModeRouting.fallback(),
      storageKeys: const [],
      uiTokens: const {
        'rounded-radius': '12px',
        'pill-radius': '999px',
        'accent-color': '#000000',
      },
      featureFlags: const ManifestFeatureFlags(
        privacyPolicyVersion: '2026-03-privacy-v1',
        usageFreeLimit: 10,
        videoGenEnabledDefaultTrue: true,
        auraEnabledDefaultFalse: false,
      ),
      uiElements: const [
        UiElementLogicRecord(
          page: 'index.html',
          selector: '#combined-chat-btn',
          action: 'click',
          stateBefore: 'chat mode inactive',
          stateAfter: 'chat mode active',
          storageKeys: ['aiMode'],
          apiCalls: [],
          flutterTarget: 'AppShell/navigation',
          edgeCases: ['mobile drawer closed'],
        ),
      ],
      stateTransitions: const {
        'aiMode': ['pro-3', 'fast-3', 'thinking-3', 'ultra-3', 'jules'],
        'theme': ['light', 'dark'],
      },
      actionHandlers: const {
        'chat': ['sendMessage', 'regenerate', 'editMessage', 'copyMessage'],
        'images': ['generateImage', 'saveImage', 'shareImage'],
      },
      modeBehavior: const {
        'chat': {'entry': 'open_latest_history', 'exit': 'persist_history'},
      },
    );
  }

  String endpoint(String key, {String fallback = ''}) =>
      endpoints[key] ?? fallback;

  String providerKey(String key, {String fallback = ''}) =>
      providers.keys[key] ?? fallback;
}

class ManifestProviders {
  const ManifestProviders({
    required this.keys,
    required this.heygenDefaults,
    required this.firebase,
  });

  final Map<String, String> keys;
  final List<String> heygenDefaults;
  final ManifestFirebaseConfig firebase;

  factory ManifestProviders.fromJson(Map<String, dynamic> json) {
    final keys = <String, String>{};
    for (final entry in json.entries) {
      if (entry.key == 'firebase' || entry.key == 'heygenDefaults') {
        continue;
      }
      keys[entry.key] = (entry.value ?? '').toString();
    }

    return ManifestProviders(
      keys: keys,
      heygenDefaults:
          (json['heygenDefaults'] as List?)
              ?.map((item) => item.toString())
              .toList(growable: false) ??
          const <String>[],
      firebase: ManifestFirebaseConfig.fromJson(
        (json['firebase'] as Map?)?.cast<String, dynamic>() ??
            const <String, dynamic>{},
      ),
    );
  }

  factory ManifestProviders.empty() {
    return const ManifestProviders(
      keys: <String, String>{},
      heygenDefaults: <String>[],
      firebase: ManifestFirebaseConfig.empty(),
    );
  }
}

class ManifestFirebaseConfig {
  const ManifestFirebaseConfig({
    required this.apiKey,
    required this.authDomain,
    required this.projectId,
    required this.storageBucket,
    required this.messagingSenderId,
    required this.appId,
  });

  final String apiKey;
  final String authDomain;
  final String projectId;
  final String storageBucket;
  final String messagingSenderId;
  final String appId;

  factory ManifestFirebaseConfig.fromJson(Map<String, dynamic> json) {
    return ManifestFirebaseConfig(
      apiKey: (json['apiKey'] ?? '').toString(),
      authDomain: (json['authDomain'] ?? '').toString(),
      projectId: (json['projectId'] ?? '').toString(),
      storageBucket: (json['storageBucket'] ?? '').toString(),
      messagingSenderId: (json['messagingSenderId'] ?? '').toString(),
      appId: (json['appId'] ?? '').toString(),
    );
  }

  const ManifestFirebaseConfig.empty()
    : apiKey = '',
      authDomain = '',
      projectId = '',
      storageBucket = '',
      messagingSenderId = '',
      appId = '';
}

class ManifestModelProfile {
  const ManifestModelProfile({
    required this.id,
    required this.model,
    required this.temperature,
    required this.maxTokens,
  });

  final String id;
  final String model;
  final double temperature;
  final int maxTokens;

  factory ManifestModelProfile.fromJson(String id, Map<String, dynamic> json) {
    return ManifestModelProfile(
      id: id,
      model: (json['model'] ?? '').toString(),
      temperature: (json['temperature'] is num)
          ? (json['temperature'] as num).toDouble()
          : double.tryParse((json['temperature'] ?? '0.7').toString()) ?? 0.7,
      maxTokens: (json['maxTokens'] is num)
          ? (json['maxTokens'] as num).toInt()
          : int.tryParse((json['maxTokens'] ?? '4096').toString()) ?? 4096,
    );
  }
}

class ManifestModeRouting {
  const ManifestModeRouting({
    required this.chatModes,
    required this.imageModes,
    required this.imageModelMap,
    required this.openRouterPower,
    required this.openRouterDesignModel,
    required this.groqModelRouting,
    required this.pollinationsModelRouting,
    required this.legacyModeMap,
  });

  final List<String> chatModes;
  final List<String> imageModes;
  final Map<String, String> imageModelMap;
  final Map<String, String> openRouterPower;
  final String openRouterDesignModel;
  final Map<String, String> groqModelRouting;
  final Map<String, String> pollinationsModelRouting;
  final Map<String, String> legacyModeMap;

  factory ManifestModeRouting.fromJson(Map<String, dynamic> json) {
    return ManifestModeRouting(
      chatModes:
          (json['chatModes'] as List?)
              ?.map((item) => item.toString())
              .toList(growable: false) ??
          const <String>[],
      imageModes:
          (json['imageModes'] as List?)
              ?.map((item) => item.toString())
              .toList(growable: false) ??
          const <String>[],
      imageModelMap: _toStringMap(json['imageModelMap']),
      openRouterPower: _toStringMap(json['openRouterPower']),
      openRouterDesignModel: (json['openRouterDesignModel'] ?? '').toString(),
      groqModelRouting: _toStringMap(json['groqModelRouting']),
      pollinationsModelRouting: _toStringMap(json['pollinationsModelRouting']),
      legacyModeMap: _toStringMap(json['legacyModeMap']),
    );
  }

  factory ManifestModeRouting.fallback() {
    return const ManifestModeRouting(
      chatModes: <String>[
        'pro-3',
        'fast-3',
        'thinking-3',
        'ultra-3',
        'jules',
        'design-1-2',
        'pro',
        'flash',
        'thinking',
      ],
      imageModes: <String>['fast', 'pro', 'ultra'],
      imageModelMap: <String, String>{
        'fast': 'black-forest-labs/FLUX.1-schnell',
        'pro': 'black-forest-labs/FLUX.1-dev',
        'ultra': 'nano-banana-t2i',
      },
      openRouterPower: <String, String>{
        'ultra': 'openai/gpt-oss-120b:free',
        'high': 'meta-llama/llama-3.3-70b-instruct:free',
        'medium': 'google/gemma-4-26b-a4b-it:free',
        'low': 'nvidia/nemotron-3-nano-30b-a3b:free',
      },
      openRouterDesignModel: 'nousresearch/hermes-3-llama-3.1-405b:free',
      groqModelRouting: <String, String>{
        'pro-3': 'meta-llama/llama-4-scout-17b-16e-instruct',
        'fast-3': 'qwen/qwen3-32b',
        'thinking-3': 'openai/gpt-oss-120b',
        'jules': 'meta-llama/llama-4-scout-17b-16e-instruct',
      },
      pollinationsModelRouting: <String, String>{
        'pro': 'kimi',
        'flash': 'deepseek',
        'thinking': 'openai',
        'search': 'sonar-reasoning',
      },
      legacyModeMap: <String, String>{
        'pro': 'pro-3',
        'flash': 'fast-3',
        'thinking': 'thinking-3',
      },
    );
  }
}

class ManifestFeatureFlags {
  const ManifestFeatureFlags({
    required this.privacyPolicyVersion,
    required this.usageFreeLimit,
    required this.videoGenEnabledDefaultTrue,
    required this.auraEnabledDefaultFalse,
  });

  final String privacyPolicyVersion;
  final int usageFreeLimit;
  final bool videoGenEnabledDefaultTrue;
  final bool auraEnabledDefaultFalse;

  factory ManifestFeatureFlags.fromJson(Map<String, dynamic> json) {
    return ManifestFeatureFlags(
      privacyPolicyVersion:
          (json['privacyPolicyVersion'] ?? '2026-03-privacy-v1').toString(),
      usageFreeLimit: (json['usageFreeLimit'] is num)
          ? (json['usageFreeLimit'] as num).toInt()
          : int.tryParse((json['usageFreeLimit'] ?? '10').toString()) ?? 10,
      videoGenEnabledDefaultTrue:
          (json['videoGenEnabledDefaultTrue'] as bool?) ?? true,
      auraEnabledDefaultFalse:
          (json['auraEnabledDefaultFalse'] as bool?) ?? false,
    );
  }
}

Map<String, String> _toStringMap(dynamic value) {
  if (value is! Map) {
    return const <String, String>{};
  }
  return value.map(
    (key, val) => MapEntry(key.toString(), (val ?? '').toString()),
  );
}

Map<String, List<String>> _toStringListMap(dynamic value) {
  if (value is! Map) {
    return const <String, List<String>>{};
  }
  final map = <String, List<String>>{};
  for (final entry in value.entries) {
    final key = entry.key.toString();
    final val = entry.value;
    if (val is List) {
      map[key] = val.map((item) => item.toString()).toList(growable: false);
    } else {
      map[key] = const <String>[];
    }
  }
  return map;
}
