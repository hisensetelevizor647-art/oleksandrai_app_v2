abstract interface class HistoryRepository {
  Future<List<Map<String, dynamic>>> loadItems();
  Future<void> saveItems(List<Map<String, dynamic>> items);
}
