import 'dart:convert';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/connectors/mcp_connector_health.dart';
import '../../core/connectors/mcp_connectors.dart';
import '../../core/constants/api_defaults.dart';
import '../../core/enums/chat_session_mode.dart';
import '../../core/constants/web_storage_keys.dart';
import '../../core/interfaces/app_storage.dart';
import '../../core/interfaces/auth_repository.dart';
import '../../core/interfaces/assistant_integration_service.dart';
import '../../core/interfaces/health_connect_repository.dart';
import '../../core/models/ai_model_profile.dart';
import '../../core/models/oauth_profile.dart';
import '../../core/models/thinking_budget.dart';
import '../../core/network/mcp_connector_client.dart';
import '../../core/network/retrying_http_client.dart';
import '../../core/network/unified_ai_provider_client.dart';
import '../../core/parity/parity_manifest_loader.dart';
import '../../core/parity/ui_logic_matrix.dart';
import '../../core/parity/web_parity_manifest.dart';
import '../../core/routing/mode_router.dart';
import '../../core/services/firestore_sync_service.dart';
import '../../core/platform/local_assistant_integration_service.dart';
import '../../core/platform/local_health_connect_repository.dart';
import '../../core/storage/local_app_storage.dart';
import '../../core/storage/parity_storage.dart';
import '../../features/auth/data/local_oauth_repository.dart';
import '../models/api_settings.dart';

final appStorageProvider = Provider<AppStorage>((ref) => LocalAppStorage());
final assistantIntegrationServiceProvider =
    Provider<AssistantIntegrationService>(
      (ref) => LocalAssistantIntegrationService(),
    );
final healthConnectRepositoryProvider = Provider<HealthConnectRepository>(
  (ref) => LocalHealthConnectRepository(),
);

final parityStorageProvider = Provider<ParityStorage>(
  (ref) => ParityStorage(ref.read(appStorageProvider)),
);

final parityManifestProvider = StateProvider<WebParityManifest>(
  (ref) => WebParityManifest.fallback(),
);

final modeRouterProvider = Provider<ModeRouter>(
  (ref) => ModeRouter(ref.watch(parityManifestProvider)),
);

final uiLogicMatrixProvider = Provider<UiLogicMatrix>(
  (ref) => UiLogicMatrix(ref.watch(parityManifestProvider).uiElements),
);

final modelProfilesProvider = Provider<List<AiModelProfile>>((ref) {
  final manifest = ref.watch(parityManifestProvider);
  final manifestProfiles = AiModelProfile.fromManifest(manifest);
  final ids = manifestProfiles.map((e) => e.id).toSet();
  final merged = <AiModelProfile>[
    ...manifestProfiles,
    ...AiModelProfile.fallbackProfiles.where((p) => !ids.contains(p.id)),
  ];
  final order = <String, int>{
    for (var i = 0; i < AiModelProfile.fallbackProfiles.length; i++)
      AiModelProfile.fallbackProfiles[i].id: i,
  };
  merged.sort((a, b) => (order[a.id] ?? 1000).compareTo(order[b.id] ?? 1000));
  return merged;
});

final imageModeOptionsProvider = Provider<List<String>>((ref) {
  final values = ref.watch(parityManifestProvider).modeRouting.imageModes;
  if (values.isEmpty) {
    return const ['fast', 'pro', 'ultra'];
  }
  return values;
});

final ultraPowerOptionsProvider = Provider<List<String>>((ref) {
  final values = ref.watch(parityManifestProvider).modeRouting.openRouterPower;
  if (values.isEmpty) {
    return const ['ultra', 'high', 'medium', 'low'];
  }
  final keys = values.keys.toList()..sort(_powerOrder);
  return keys;
});

final appBootstrapProvider = FutureProvider<void>((ref) async {
  final storage = ref.read(appStorageProvider);
  await storage.initialize();

  final manifest = await loadParityManifest();
  ref.read(parityManifestProvider.notifier).state = manifest;

  final currentUser = await ref.read(authRepositoryProvider).getCurrentUser();
  ref.read(authUserProvider.notifier).state = currentUser;

  const legacyOpenRouterKeys = <String>{
    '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',
    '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',
  };
  final defaults = ApiSettings.fromManifest(manifest);
  final defaultKeys = Map<String, String>.from(defaults.keys)
    ..['openrouter'] = ApiDefaults.keys['openrouter'] ?? ''
    ..['gemini'] = ApiDefaults.keys['gemini'] ?? '';
  final defaultEndpoints = Map<String, String>.from(defaults.endpoints)
    ..['geminiStreamGenerateContent'] =
        ApiDefaults.endpoints['geminiStreamGenerateContent'] ?? '';

  final existingKeys = await storage.getString('oa_api_keys_v1');
  if (existingKeys == null || existingKeys.isEmpty) {
    await storage.setString('oa_api_keys_v1', jsonEncode(defaultKeys));
  } else {
    try {
      final decoded = jsonDecode(existingKeys);
      if (decoded is Map) {
        final migrated = decoded.map((k, v) => MapEntry(k.toString(), (v ?? '').toString()));
        var changed = false;
        final currentOr = (migrated['openrouter'] ?? '').trim();
        if (currentOr.isEmpty || legacyOpenRouterKeys.contains(currentOr)) {
          migrated['openrouter'] = defaultKeys['openrouter'] ?? '';
          changed = true;
        }
        final currentGemini = (migrated['gemini'] ?? '').trim();
        if (currentGemini.isEmpty || currentGemini.startsWith('AIzaSyD2p4kc')) {
          migrated['gemini'] = defaultKeys['gemini'] ?? '';
          changed = true;
        }
        if (changed) {
          await storage.setString('oa_api_keys_v1', jsonEncode(migrated));
        }
      }
    } catch (_) {
      await storage.setString('oa_api_keys_v1', jsonEncode(defaultKeys));
    }
  }

  final existingEndpoints = await storage.getString('oa_api_endpoints_v1');
  if (existingEndpoints == null || existingEndpoints.isEmpty) {
    await storage.setString(
      'oa_api_endpoints_v1',
      jsonEncode(defaultEndpoints),
    );
  } else {
    try {
      final decoded = jsonDecode(existingEndpoints);
      if (decoded is Map) {
        final migrated = decoded.map((k, v) => MapEntry(k.toString(), (v ?? '').toString()));
        if ((migrated['geminiStreamGenerateContent'] ?? '').trim().isEmpty) {
          migrated['geminiStreamGenerateContent'] =
              defaultEndpoints['geminiStreamGenerateContent'] ?? '';
          await storage.setString('oa_api_endpoints_v1', jsonEncode(migrated));
        }
      }
    } catch (_) {
      await storage.setString(
        'oa_api_endpoints_v1',
        jsonEncode(defaultEndpoints),
      );
    }
  }

  final savedThinkingLevel =
      await storage.getString(CloudFirestoreSyncService.thinkingLevelStorageKey);
  ThinkingBudget.setFromString(savedThinkingLevel);

  final parityStorage = ref.read(parityStorageProvider);
  ref.read(selectedModelProvider.notifier).state = await parityStorage
      .getAiMode();
  ref.read(selectedUltraPowerProvider.notifier).state = await parityStorage
      .getUltraPowerLevel();
  ref.read(selectedImageModelProvider.notifier).state = await parityStorage
      .getImageMode();
  ref.read(selectedSearchEngineProvider.notifier).state = await parityStorage
      .getSearchEngine();

  final dark = await storage.getBool(WebStorageKeys.darkTheme) ?? false;
  final themeRaw = await storage.getString(WebStorageKeys.theme);
  final resolvedTheme = switch (themeRaw) {
    'light' => ThemeMode.light,
    'dark' => ThemeMode.dark,
    'system' => ThemeMode.system,
    _ => (dark ? ThemeMode.dark : ThemeMode.system),
  };
  ref.read(themeModeProvider.notifier).setMode(resolvedTheme);

  final gradEnabled =
      await storage.getBool(WebStorageKeys.gradientThemeEnabled) ?? false;
  ref.read(gradientThemeEnabledProvider.notifier).state = gradEnabled;
  final gradPreset =
      await storage.getString(WebStorageKeys.gradientThemePreset) ?? 'aurora';
  ref.read(gradientThemePresetProvider.notifier).state =
      gradPreset.trim().isEmpty ? 'aurora' : gradPreset;

  final savedLang = await storage.getString(WebStorageKeys.language);
  final language = (savedLang != null &&
          const {'uk', 'en', 'sk'}.contains(savedLang.trim()))
      ? savedLang.trim()
      : _systemAppLanguage();
  await storage.setString(WebStorageKeys.language, language);
  ref.read(appLanguageProvider.notifier).state = language;
  ref.read(assistantModeProvider.notifier).state =
      await storage.getBool(WebStorageKeys.assistantMode) ?? false;
  final sidebarMode = await storage.getString(WebStorageKeys.sidebarPanelMode);
  ref.read(sidebarPanelModeProvider.notifier).state =
      sidebarMode == 'overlay' ? 'overlay' : 'page';
  final activeConnectorId = await storage.getString(
    WebStorageKeys.oaMcpActiveConnectorId,
  );
  final resolvedConnector = findMcpConnectorById(activeConnectorId);
  ref.read(activeMcpConnectorIdProvider.notifier).state = resolvedConnector?.id;
  final autoRoutingRaw = await storage.getString(
    WebStorageKeys.oaAutoTaskRoutingEnabled,
  );
  final autoRoutingBool = await storage.getBool(
    WebStorageKeys.oaAutoTaskRoutingEnabled,
  );
  final autoRoutingEnabled = switch (autoRoutingRaw?.trim().toLowerCase()) {
    'false' || '0' || 'off' || 'no' => false,
    'true' || '1' || 'on' || 'yes' => true,
    _ => autoRoutingBool ?? true,
  };
  ref.read(autoTaskRoutingEnabledProvider.notifier).state = autoRoutingEnabled;
  final onboardingSeen = await _readBoolFlexible(
    storage,
    WebStorageKeys.onboardingSeen,
  );
  final languageSelected = await _readBoolFlexible(
    storage,
    WebStorageKeys.languageSelected,
  );
  final onboardingCompleted = await _readBoolFlexible(
    storage,
    WebStorageKeys.onboardingCompleted,
  );
  final shouldShowWelcome = !onboardingSeen;
  ref.read(showWelcomeProvider.notifier).state = shouldShowWelcome;

  if (shouldShowWelcome) {
    await storage.setBool(WebStorageKeys.onboardingSeen, true);
  } else {
    // Keep legacy flags consistent for existing app logic.
    if (!languageSelected) {
      await storage.setBool(WebStorageKeys.languageSelected, true);
    }
    if (!onboardingCompleted) {
      await storage.setBool(WebStorageKeys.onboardingCompleted, true);
    }
  }

  final accentHex = await storage.getString(WebStorageKeys.accentColor);
  if (accentHex != null && accentHex.isNotEmpty) {
    final parsed = int.tryParse(accentHex, radix: 16);
    if (parsed != null) {
      ref.read(accentColorProvider.notifier).state = parsed;
    }
  }

  // Start Cloud Firestore real-time sync when signed into Firebase Auth.
  if (currentUser != null && Firebase.apps.isNotEmpty) {
    try {
      final fbUid = FirebaseAuth.instance.currentUser?.uid;
      if (fbUid != null && fbUid.isNotEmpty) {
        if (currentUser.id != fbUid) {
          ref.read(authUserProvider.notifier).state = OAuthProfile(
            id: fbUid,
            email: currentUser.email,
            displayName: currentUser.displayName,
            photoUrl: currentUser.photoUrl,
            accessTokenMeta: currentUser.accessTokenMeta,
          );
        }
        await ref.read(firestoreSyncServiceProvider).startForUser(fbUid);
      }
    } catch (_) {
      // Offline / unauthenticated fallback stays purely local.
    }
  }
});

class ThemeModeController extends Notifier<ThemeMode> {
  @override
  ThemeMode build() => ThemeMode.system;

  void setDirect(ThemeMode mode) {
    state = mode;
  }

  Future<void> setMode(ThemeMode mode) async {
    state = mode;
    final storage = ref.read(appStorageProvider);
    final value = switch (mode) {
      ThemeMode.light => 'light',
      ThemeMode.dark => 'dark',
      ThemeMode.system => 'system',
    };
    await storage.setString(WebStorageKeys.theme, value);
    await storage.setBool(WebStorageKeys.darkTheme, mode == ThemeMode.dark);
    ref.read(firestoreSyncServiceProvider).scheduleSyncSettings();
  }

  Future<void> toggle() async {
    final next = state == ThemeMode.dark ? ThemeMode.light : ThemeMode.dark;
    await setMode(next);
  }
}

String _systemAppLanguage() {
  final code = WidgetsBinding.instance.platformDispatcher.locale.languageCode
      .toLowerCase();
  switch (code) {
    case 'uk':
      return 'uk';
    case 'ru':
      return 'uk';
    case 'sk':
      return 'sk';
    default:
      return 'en';
  }
}

final themeModeProvider = NotifierProvider<ThemeModeController, ThemeMode>(
  ThemeModeController.new,
);

class ApiSettingsController extends AsyncNotifier<ApiSettings> {
  @override
  Future<ApiSettings> build() async {
    final storage = ref.read(appStorageProvider);
    final manifest = ref.read(parityManifestProvider);
    final defaults = ApiSettings.fromManifest(manifest);

    final rawKeys = await storage.getString('oa_api_keys_v1');
    final rawEndpoints = await storage.getString('oa_api_endpoints_v1');

    Map<String, String> keys = Map<String, String>.from(defaults.keys)
      ..['openrouter'] = ApiDefaults.keys['openrouter'] ?? ''
      ..['gemini'] = ApiDefaults.keys['gemini'] ?? '';
    Map<String, String> endpoints = Map<String, String>.from(
      defaults.endpoints,
    )..['geminiStreamGenerateContent'] =
        ApiDefaults.endpoints['geminiStreamGenerateContent'] ?? '';

    if (rawKeys != null && rawKeys.isNotEmpty) {
      final decoded = jsonDecode(rawKeys);
      if (decoded is Map<String, dynamic>) {
        keys = {
          ...keys,
          ...decoded.map((k, v) => MapEntry(k, (v ?? '').toString())),
        };
      }
    }
    const legacyOr = <String>{
      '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',
      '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',
    };
    if ((keys['openrouter'] ?? '').trim().isEmpty ||
        legacyOr.contains((keys['openrouter'] ?? '').trim())) {
      keys['openrouter'] = ApiDefaults.keys['openrouter'] ?? '';
    }
    if ((keys['gemini'] ?? '').trim().isEmpty ||
        (keys['gemini'] ?? '').trim().startsWith('AIzaSyD2p4kc')) {
      keys['gemini'] = ApiDefaults.keys['gemini'] ?? '';
    }

    if (rawEndpoints != null && rawEndpoints.isNotEmpty) {
      final decoded = jsonDecode(rawEndpoints);
      if (decoded is Map<String, dynamic>) {
        endpoints = {
          ...endpoints,
          ...decoded.map((k, v) => MapEntry(k, (v ?? '').toString())),
        };
      }
    }

    return ApiSettings(keys: keys, endpoints: endpoints);
  }

  Future<void> setKey(String key, String value) async {
    final current = state.value ?? ApiSettings.defaults();
    final next = Map<String, String>.from(current.keys)..[key] = value.trim();
    final updated = current.copyWith(keys: next);
    state = AsyncData(updated);

    final storage = ref.read(appStorageProvider);
    await storage.setString('oa_api_keys_v1', jsonEncode(updated.keys));
  }

  Future<void> setEndpoint(String key, String value) async {
    final current = state.value ?? ApiSettings.defaults();
    final next = Map<String, String>.from(current.endpoints)
      ..[key] = value.trim();
    final updated = current.copyWith(endpoints: next);
    state = AsyncData(updated);

    final storage = ref.read(appStorageProvider);
    await storage.setString(
      'oa_api_endpoints_v1',
      jsonEncode(updated.endpoints),
    );
  }
}

final apiSettingsProvider =
    AsyncNotifierProvider<ApiSettingsController, ApiSettings>(
      ApiSettingsController.new,
    );

final retryingHttpClientProvider = Provider<RetryingHttpClient>(
  (ref) => RetryingHttpClient(),
);

final mcpConnectorClientProvider = Provider<McpConnectorClient>(
  (ref) =>
      McpConnectorClient(httpClient: ref.watch(retryingHttpClientProvider)),
);

final aiProviderClientProvider = Provider<UnifiedAiProviderClient>((ref) {
  final settings =
      ref.watch(apiSettingsProvider).value ??
      ApiSettings.fromManifest(ref.watch(parityManifestProvider));
  return UnifiedAiProviderClient(
    httpClient: ref.watch(retryingHttpClientProvider),
    modeRouter: ref.watch(modeRouterProvider),
    getApiKey: (provider) => settings.keys[provider] ?? '',
    getEndpoint: (endpointKey) => settings.endpoints[endpointKey] ?? '',
  );
});

final authRepositoryProvider = Provider<AuthRepository>((ref) {
  final manifest = ref.watch(parityManifestProvider);
  return LocalOAuthRepository(
    storage: ref.read(appStorageProvider),
    freeLimit: manifest.featureFlags.usageFreeLimit,
  );
});

final authUserProvider = StateProvider<OAuthProfile?>((ref) => null);

final selectedModelProvider = StateProvider<String>((ref) => 'pro-3');
final selectedUltraPowerProvider = StateProvider<String>((ref) => 'ultra');
final selectedImageModelProvider = StateProvider<String>((ref) => 'fast');

final selectedSearchEngineProvider = StateProvider<String>((ref) => 'bing');
final selectedSearchModeProvider = StateProvider<String>((ref) => 'web');

final selectedTranslateFromProvider = StateProvider<String>((ref) => 'uk');
final selectedTranslateToProvider = StateProvider<String>((ref) => 'en');

final compactModeProvider = StateProvider<bool>((ref) => false);
final assistantModeProvider = StateProvider<bool>((ref) => false);
final sidebarPanelModeProvider = StateProvider<String>((ref) => 'page');
final activeMcpConnectorIdProvider = StateProvider<String?>((ref) => null);

final accentColorProvider = StateProvider<int>((ref) => 0xFF000000);
final gradientThemeEnabledProvider = StateProvider<bool>((ref) => false);
final gradientThemePresetProvider = StateProvider<String>((ref) => 'aurora');
final appLanguageProvider = StateProvider<String>((ref) => 'en');
final showWelcomeProvider = StateProvider<bool>((ref) => false);

final isLimitedProvider = FutureProvider<bool>((ref) {
  return ref.watch(authRepositoryProvider).isLimited();
});

final appIconProvider = StateProvider<String>((ref) => 'default');

final chatSessionModeProvider = StateProvider<ChatSessionMode>(
  (ref) => ChatSessionMode.persistent,
);

final chatResetCounterProvider = StateProvider<int>((ref) => 0);

final imageStudioResetCounterProvider = StateProvider<int>((ref) => 0);
final testStudioResetCounterProvider = StateProvider<int>((ref) => 0);
final searchResetCounterProvider = StateProvider<int>((ref) => 0);
final translatorResetCounterProvider = StateProvider<int>((ref) => 0);

final chatImageGenerationModeProvider = StateProvider<bool>((ref) => false);
final autoTaskRoutingEnabledProvider = StateProvider<bool>((ref) => true);
final chatCompareRequestCounterProvider = StateProvider<int>((ref) => 0);
final chatTimelineJumpRequestCounterProvider = StateProvider<int>((ref) => 0);
final chatVoicePanelRequestProvider = StateProvider<int>((ref) => 0);
final chatScreenshotRequestProvider = StateProvider<int>((ref) => 0);

Future<void> persistAccent(WidgetRef ref) async {
  final storage = ref.read(appStorageProvider);
  final value = ref.read(accentColorProvider).toRadixString(16);
  await storage.setString(WebStorageKeys.accentColor, value);
  ref.read(firestoreSyncServiceProvider).scheduleSyncSettings();
}

Future<void> setGradientTheme(
  WidgetRef ref, {
  required bool enabled,
  String? preset,
}) async {
  ref.read(gradientThemeEnabledProvider.notifier).state = enabled;
  final storage = ref.read(appStorageProvider);
  await storage.setBool(WebStorageKeys.gradientThemeEnabled, enabled);
  if (preset != null && preset.isNotEmpty) {
    ref.read(gradientThemePresetProvider.notifier).state = preset;
    await storage.setString(WebStorageKeys.gradientThemePreset, preset);
  }
  ref.read(firestoreSyncServiceProvider).scheduleSyncSettings();
}

Future<void> refreshAuthUser(WidgetRef ref) async {
  final current = await ref.read(authRepositoryProvider).getCurrentUser();
  ref.read(authUserProvider.notifier).state = current;
  final sync = ref.read(firestoreSyncServiceProvider);
  if (current != null && Firebase.apps.isNotEmpty) {
    try {
      final fbUid = FirebaseAuth.instance.currentUser?.uid ?? current.id;
      await sync.startForUser(fbUid);
      return;
    } catch (_) {
      // Ignore if Firebase Auth is unavailable.
    }
  }
  await sync.stop();
}

Future<void> setAppLanguage(WidgetRef ref, String language) async {
  ref.read(appLanguageProvider.notifier).state = language;
  ref.read(showWelcomeProvider.notifier).state = false;
  final storage = ref.read(appStorageProvider);
  await storage.setString(WebStorageKeys.language, language);
  await storage.setBool(WebStorageKeys.languageSelected, true);
  await storage.setBool(WebStorageKeys.onboardingCompleted, true);
  await storage.setBool(WebStorageKeys.onboardingSeen, true);
  ref.read(firestoreSyncServiceProvider).scheduleSyncSettings();
}

Future<void> setAutoTaskRoutingEnabled(WidgetRef ref, bool enabled) async {
  ref.read(autoTaskRoutingEnabledProvider.notifier).state = enabled;
  await ref
      .read(appStorageProvider)
      .setBool(WebStorageKeys.oaAutoTaskRoutingEnabled, enabled);
  ref.read(firestoreSyncServiceProvider).scheduleSyncSettings();
}

Future<void> setSidebarPanelMode(WidgetRef ref, String mode) async {
  final normalized = mode == 'overlay' ? 'overlay' : 'page';
  ref.read(sidebarPanelModeProvider.notifier).state = normalized;
  await ref
      .read(appStorageProvider)
      .setString(WebStorageKeys.sidebarPanelMode, normalized);
  ref.read(firestoreSyncServiceProvider).scheduleSyncSettings();
}

Future<Map<String, String>> readMcpConnectorTokens(WidgetRef ref) async {
  final raw = await ref
      .read(appStorageProvider)
      .getString(WebStorageKeys.oaMcpConnectorTokensV1);
  if (raw == null || raw.trim().isEmpty) {
    return const <String, String>{};
  }
  try {
    final decoded = jsonDecode(raw);
    if (decoded is Map<String, dynamic>) {
      return decoded.map(
        (key, value) => MapEntry(key, (value ?? '').toString().trim()),
      )..removeWhere((key, value) => value.isEmpty);
    }
  } catch (_) {
    return const <String, String>{};
  }
  return const <String, String>{};
}

Future<void> setMcpConnectorToken(
  WidgetRef ref, {
  required String connectorId,
  required String token,
}) async {
  final current = await readMcpConnectorTokens(ref);
  final next = Map<String, String>.from(current);
  final normalizedId = connectorId.trim();
  final normalizedToken = token.trim();
  if (normalizedId.isEmpty) {
    return;
  }
  if (normalizedToken.isEmpty) {
    next.remove(normalizedId);
    await setMcpConnectorHealth(
      ref,
      connectorId: normalizedId,
      state: McpConnectorHealthState.tokenMissing,
      message: 'Token removed',
    );
  } else {
    next[normalizedId] = normalizedToken;
    await setMcpConnectorHealth(
      ref,
      connectorId: normalizedId,
      state: McpConnectorHealthState.unknown,
      message: 'Token saved. Run test to verify connectivity.',
    );
  }
  await ref
      .read(appStorageProvider)
      .setString(WebStorageKeys.oaMcpConnectorTokensV1, jsonEncode(next));
  ref.read(firestoreSyncServiceProvider).scheduleSyncMcp(
    patch: {'connectorTokens': next},
  );
}

Future<String?> readMcpConnectorToken(WidgetRef ref, String connectorId) async {
  final map = await readMcpConnectorTokens(ref);
  final token = map[connectorId.trim()];
  if (token == null || token.trim().isEmpty) {
    return null;
  }
  return token.trim();
}

Future<Map<String, McpConnectorHealthRecord>> readMcpConnectorHealthMap(
  WidgetRef ref,
) async {
  final raw = await ref
      .read(appStorageProvider)
      .getString(WebStorageKeys.oaMcpConnectorHealthV1);
  if (raw == null || raw.trim().isEmpty) {
    return const <String, McpConnectorHealthRecord>{};
  }
  try {
    final decoded = jsonDecode(raw);
    if (decoded is! Map<String, dynamic>) {
      return const <String, McpConnectorHealthRecord>{};
    }
    final map = <String, McpConnectorHealthRecord>{};
    for (final entry in decoded.entries) {
      final key = entry.key.trim();
      if (key.isEmpty) {
        continue;
      }
      final value = entry.value;
      if (value is Map<String, dynamic>) {
        map[key] = McpConnectorHealthRecord.fromJson(value);
      } else if (value is Map) {
        map[key] = McpConnectorHealthRecord.fromJson(
          value.map((k, v) => MapEntry(k.toString(), v)),
        );
      }
    }
    return map;
  } catch (_) {
    return const <String, McpConnectorHealthRecord>{};
  }
}

Future<McpConnectorHealthRecord?> readMcpConnectorHealth(
  WidgetRef ref,
  String connectorId,
) async {
  final normalizedId = connectorId.trim();
  if (normalizedId.isEmpty) {
    return null;
  }
  final map = await readMcpConnectorHealthMap(ref);
  return map[normalizedId];
}

Future<void> setMcpConnectorHealth(
  WidgetRef ref, {
  required String connectorId,
  required McpConnectorHealthState state,
  String message = '',
  DateTime? checkedAt,
}) async {
  final normalizedId = connectorId.trim();
  if (normalizedId.isEmpty) {
    return;
  }
  final current = await readMcpConnectorHealthMap(ref);
  final next = Map<String, McpConnectorHealthRecord>.from(current);
  next[normalizedId] = McpConnectorHealthRecord(
    state: state,
    checkedAt: checkedAt ?? DateTime.now(),
    message: message.trim(),
  );
  final encoded = next.map((key, value) => MapEntry(key, value.toJson()));
  await ref
      .read(appStorageProvider)
      .setString(WebStorageKeys.oaMcpConnectorHealthV1, jsonEncode(encoded));
  ref.read(firestoreSyncServiceProvider).scheduleSyncMcp(
    patch: {'connectorHealth': encoded},
  );
}

Future<void> clearMcpConnectorHealth(WidgetRef ref, String connectorId) async {
  final normalizedId = connectorId.trim();
  if (normalizedId.isEmpty) {
    return;
  }
  final current = await readMcpConnectorHealthMap(ref);
  if (!current.containsKey(normalizedId)) {
    return;
  }
  final next = Map<String, McpConnectorHealthRecord>.from(current)
    ..remove(normalizedId);
  final encoded = next.map((key, value) => MapEntry(key, value.toJson()));
  await ref
      .read(appStorageProvider)
      .setString(WebStorageKeys.oaMcpConnectorHealthV1, jsonEncode(encoded));
  ref.read(firestoreSyncServiceProvider).scheduleSyncMcp(
    patch: {'connectorHealth': encoded},
  );
}

Future<void> setActiveMcpConnector(WidgetRef ref, String? connectorId) async {
  final resolved = findMcpConnectorById(connectorId);
  ref.read(activeMcpConnectorIdProvider.notifier).state = resolved?.id;
  final storage = ref.read(appStorageProvider);
  if (resolved == null) {
    await storage.remove(WebStorageKeys.oaMcpActiveConnectorId);
    ref.read(firestoreSyncServiceProvider).scheduleSyncMcp(
      patch: {'activeConnectorId': ''},
    );
    return;
  }
  await storage.setString(WebStorageKeys.oaMcpActiveConnectorId, resolved.id);
  ref.read(firestoreSyncServiceProvider).scheduleSyncMcp(
    patch: {'activeConnectorId': resolved.id},
  );
}

int _powerOrder(String a, String b) {
  const order = <String, int>{'ultra': 0, 'high': 1, 'medium': 2, 'low': 3};
  final rankA = order[a] ?? 100;
  final rankB = order[b] ?? 100;
  return rankA.compareTo(rankB);
}

Future<bool> _readBoolFlexible(AppStorage storage, String key) async {
  final boolValue = await storage.getBool(key);
  if (boolValue != null) {
    return boolValue;
  }
  final stringValue = await storage.getString(key);
  if (stringValue == null) {
    return false;
  }
  final normalized = stringValue.trim().toLowerCase();
  return normalized == 'true' ||
      normalized == '1' ||
      normalized == 'yes' ||
      normalized == 'on';
}
