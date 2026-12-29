import 'package:hive_flutter/hive_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../interfaces/app_storage.dart';

class LocalAppStorage implements AppStorage {
  LocalAppStorage();

  static const _boxName = 'oa_storage';
  SharedPreferences? _prefs;
  Box<dynamic>? _box;

  @override
  Future<void> initialize() async {
    await Hive.initFlutter();
    _box = await Hive.openBox<dynamic>(_boxName);
    _prefs = await SharedPreferences.getInstance();
  }

  @override
  Future<String?> getString(String key) async {
    final inPrefs = _prefs?.get(key);
    if (inPrefs is String) {
      return inPrefs;
    }

    final inHive = _box?.get(key);
    if (inHive is String) {
      return inHive;
    }

    return null;
  }

  @override
  Future<void> setString(String key, String value) async {
    await _prefs?.setString(key, value);
    await _box?.put(key, value);
  }

  @override
  Future<void> setBool(String key, bool value) async {
    await _prefs?.setBool(key, value);
    await _box?.put(key, value);
  }

  @override
  Future<bool?> getBool(String key) async {
    final inPrefs = _prefs?.get(key);
    if (inPrefs is bool) {
      return inPrefs;
    }
    if (inPrefs is String) {
      final parsed = _parseBoolString(inPrefs);
      if (parsed != null) {
        return parsed;
      }
    }

    final inHive = _box?.get(key);
    if (inHive is bool) {
      return inHive;
    }
    if (inHive is String) {
      return _parseBoolString(inHive);
    }

    return null;
  }

  bool? _parseBoolString(String raw) {
    switch (raw.trim().toLowerCase()) {
      case 'true':
      case '1':
      case 'yes':
      case 'on':
        return true;
      case 'false':
      case '0':
      case 'no':
      case 'off':
        return false;
      default:
        return null;
    }
  }

  @override
  Future<void> remove(String key) async {
    await _prefs?.remove(key);
    await _box?.delete(key);
  }

  @override
  Future<List<String>> getStringList(String key) async {
    final inPrefs = _prefs?.get(key);
    if (inPrefs is List) {
      return inPrefs.map((e) => e.toString()).toList();
    }

    final inHive = _box?.get(key);
    if (inHive is List) {
      return inHive.map((e) => e.toString()).toList();
    }

    return const [];
  }

  @override
  Future<void> setStringList(String key, List<String> values) async {
    await _prefs?.setStringList(key, values);
    await _box?.put(key, values);
  }
}
