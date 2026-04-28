import 'ui_element_logic_record.dart';

class UiLogicMatrix {
  const UiLogicMatrix(this.records);

  final List<UiElementLogicRecord> records;

  List<UiElementLogicRecord> recordsForPage(String page) {
    return records
        .where((record) => record.page.toLowerCase() == page.toLowerCase())
        .toList(growable: false);
  }

  List<UiElementLogicRecord> recordsForMode(String mode) {
    final needle = mode.toLowerCase();
    return records
        .where((record) {
          final haystack =
              '${record.page} ${record.selector} ${record.action} ${record.flutterTarget}'
                  .toLowerCase();
          return haystack.contains(needle);
        })
        .toList(growable: false);
  }

  List<UiElementLogicRecord> actionMatches(String action) {
    final needle = action.toLowerCase();
    return records
        .where((record) => record.action.toLowerCase().contains(needle))
        .toList(growable: false);
  }

  bool get everyRecordHasFlutterTarget =>
      records.every((record) => record.flutterTarget.trim().isNotEmpty);
}
