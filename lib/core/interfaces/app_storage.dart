abstract interface class AppStorage {
  Future<void> initialize();

  Future<void> setString(String key, String value);
  Future<String?> getString(String key);

  Future<void> setBool(String key, bool value);
  Future<bool?> getBool(String key);

  Future<void> setStringList(String key, List<String> values);
  Future<List<String>> getStringList(String key);

  Future<void> remove(String key);
}
