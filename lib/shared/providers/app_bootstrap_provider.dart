import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/constants/web_storage_keys.dart';
import '../../core/interfaces/app_storage.dart';
import '../../core/models/ai_model_profile.dart';
import '../../core/network/retrying_http_client.dart';
import '../../core/network/unified_ai_provider_client.dart';
import '../../core/parity/parity_manifest_loader.dart';
import '../../core/parity/ui_logic_matrix.dart';
import '../../core/parity/web_parity_manifest.dart';
import '../../core/routing/mode_router.dart';
import '../../core/storage/local_app_storage.dart';
import '../../core/storage/parity_storage.dart';
import '../../features/auth/data/firebase_auth_repository.dart';
import '../../firebase_options.dart';
import '../models/api_settings.dart';

final appStorageProvider = Provider<AppStorage>((ref) => LocalAppStorage());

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
  return AiModelProfile.fromManifest(manifest);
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

  if (Firebase.apps.isEmpty) {
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );
  }

  final defaults = ApiSettings.fromManifest(manifest);
  final existingKeys = await storage.getString('oa_api_keys_v1');
  if (existingKeys == null || existingKeys.isEmpty) {
    await storage.setString('oa_api_keys_v1', jsonEncode(defaults.keys));
  }

  final existingEndpoints = await storage.getString('oa_api_endpoints_v1');
  if (existingEndpoints == null || existingEndpoints.isEmpty) {
    await storage.setString(
      'oa_api_endpoints_v1',
      jsonEncode(defaults.endpoints),
    );
  }

  final parityStorage = ref.read(parityStorageProvider);
  ref.read(selectedModelProvider.notifier).state = await parityStorage.getAiMode();
  ref.read(selectedUltraPowerProvider.notifier).state =
      await parityStorage.getUltraPowerLevel();
  ref.read(selectedImageModelProvider.notifier).state =
      await parityStorage.getImageMode();
  ref.read(selectedSearchEngineProvider.notifier).state =
      await parityStorage.getSearchEngine();

  final dark = await storage.getBool(WebStorageKeys.darkTheme) ?? false;
  ref.read(themeModeProvider.notifier).setDirect(
    dark ? ThemeMode.dark : ThemeMode.light,
  );
});

class ThemeModeController extends Notifier<ThemeMode> {
  @override
  ThemeMode build() => ThemeMode.system;

  void setDirect(ThemeMode mode) {
    state = mode;
  }

  Future<void> toggle() async {
    final next = state == ThemeMode.dark ? ThemeMode.light : ThemeMode.dark;
    state = next;
    final storage = ref.read(appStorageProvider);
    await storage.setBool(WebStorageKeys.darkTheme, next == ThemeMode.dark);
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

    Map<String, String> keys = Map<String, String>.from(defaults.keys);
    Map<String, String> endpoints = Map<String, String>.from(defaults.endpoints);

    if (rawKeys != null && rawKeys.isNotEmpty) {
      final decoded = jsonDecode(rawKeys);
      if (decoded is Map<String, dynamic>) {
        keys = {
          ...keys,
          ...decoded.map((k, v) => MapEntry(k, (v ?? '').toString())),
        };
      }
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

final aiProviderClientProvider = Provider<UnifiedAiProviderClient>((ref) {
  final settings =
      ref.watch(apiSettingsProvider).value ?? ApiSettings.fromManifest(
        ref.watch(parityManifestProvider),
      );
  return UnifiedAiProviderClient(
    httpClient: ref.watch(retryingHttpClientProvider),
    modeRouter: ref.watch(modeRouterProvider),
    getApiKey: (provider) => settings.keys[provider] ?? '',
    getEndpoint: (endpointKey) => settings.endpoints[endpointKey] ?? '',
  );
});

final authRepositoryProvider = Provider<FirebaseAuthRepository>((ref) {
  final manifest = ref.watch(parityManifestProvider);
  return FirebaseAuthRepository(
    auth: FirebaseAuth.instance,
    db: FirebaseFirestore.instance,
    storage: ref.read(appStorageProvider),
    freeLimit: manifest.featureFlags.usageFreeLimit,
  );
});

final selectedModelProvider = StateProvider<String>((ref) => 'pro-3');
final selectedUltraPowerProvider = StateProvider<String>((ref) => 'ultra');
final selectedImageModelProvider = StateProvider<String>((ref) => 'fast');

final selectedSearchEngineProvider = StateProvider<String>((ref) => 'bing');
final selectedSearchModeProvider = StateProvider<String>((ref) => 'web');

final selectedTranslateFromProvider = StateProvider<String>((ref) => 'uk');
final selectedTranslateToProvider = StateProvider<String>((ref) => 'en');

final compactModeProvider = StateProvider<bool>((ref) => false);
final assistantModeProvider = StateProvider<bool>((ref) => false);

final accentColorProvider = StateProvider<int>((ref) => 0xFF000000);

final authUserProvider = StreamProvider<User?>(
  (ref) => FirebaseAuth.instance.authStateChanges(),
);

final isLimitedProvider = FutureProvider<bool>((ref) {
  return ref.watch(authRepositoryProvider).isLimited();
});

final appIconProvider = StateProvider<String>((ref) => 'default');

Future<void> persistAccent(WidgetRef ref) async {
  final storage = ref.read(appStorageProvider);
  final value = ref.read(accentColorProvider).toRadixString(16);
  await storage.setString(WebStorageKeys.accentColor, value);
}

int _powerOrder(String a, String b) {
  const order = <String, int>{'ultra': 0, 'high': 1, 'medium': 2, 'low': 3};
  final rankA = order[a] ?? 100;
  final rankB = order[b] ?? 100;
  return rankA.compareTo(rankB);
}
