import 'dart:convert';

import '../constants/web_storage_keys.dart';
import '../interfaces/app_storage.dart';

class ParityStorage {
  const ParityStorage(this.storage);

  final AppStorage storage;

  Future<String> getAiMode({String fallback = 'pro-3'}) async {
    return await storage.getString(WebStorageKeys.aiMode) ?? fallback;
  }

  Future<void> setAiMode(String mode) =>
      storage.setString(WebStorageKeys.aiMode, mode);

  Future<String> getUltraPowerLevel({String fallback = 'ultra'}) async {
    return await storage.getString(WebStorageKeys.oaUltraPowerLevel) ??
        fallback;
  }

  Future<void> setUltraPowerLevel(String level) =>
      storage.setString(WebStorageKeys.oaUltraPowerLevel, level);

  Future<String> getSearchEngine({String fallback = 'bing'}) async {
    return await storage.getString(WebStorageKeys.olbookSearchEngine) ??
        await storage.getString(WebStorageKeys.searchEngine) ??
        fallback;
  }

  Future<void> setSearchEngine(String engine) async {
    await storage.setString(WebStorageKeys.olbookSearchEngine, engine);
    await storage.setString(WebStorageKeys.searchEngine, engine);
  }

  Future<String> getImageMode({String fallback = 'fast'}) async {
    return await storage.getString(WebStorageKeys.tempChatImageModel) ??
        fallback;
  }

  Future<void> setImageMode(String imageMode) =>
      storage.setString(WebStorageKeys.tempChatImageModel, imageMode);

  Future<String?> getJsonString(String key) => storage.getString(key);

  Future<void> setJson(String key, Object value) =>
      storage.setString(key, jsonEncode(value));
}
