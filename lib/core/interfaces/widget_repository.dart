abstract interface class WidgetRepository {
  Future<Map<String, dynamic>> fetchWeather({
    required double lat,
    required double lon,
  });
  Future<List<Map<String, dynamic>>> fetchNews({required String language});
}
