import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:oleksandrai_app_v2/core/parity/ui_element_logic_record.dart';
import 'package:oleksandrai_app_v2/core/parity/ui_logic_matrix.dart';
import 'package:oleksandrai_app_v2/core/parity/web_parity_manifest.dart';

void main() {
  group('Parity artifacts', () {
    test('manifest contains extended browser matrix fields', () {
      final file = File('assets/parity/web_parity_manifest.json');
      expect(file.existsSync(), isTrue);

      final raw = file.readAsStringSync();
      final json = jsonDecode(raw) as Map<String, dynamic>;
      final manifest = WebParityManifest.fromJson(json);

      expect(manifest.uiElements, isNotEmpty);
      expect(manifest.stateTransitions, isNotEmpty);
      expect(manifest.actionHandlers, isNotEmpty);
      expect(manifest.modeBehavior, isNotEmpty);

      final matrix = UiLogicMatrix(manifest.uiElements);
      expect(matrix.everyRecordHasFlutterTarget, isTrue);
    });

    test('ui matrix file matches contract shape', () {
      final file = File('assets/parity/ui_logic_matrix.json');
      expect(file.existsSync(), isTrue);

      final raw = file.readAsStringSync();
      final json = jsonDecode(raw) as Map<String, dynamic>;
      final records = (json['records'] as List<dynamic>)
          .whereType<Map<String, dynamic>>()
          .map(UiElementLogicRecord.fromJson)
          .toList(growable: false);

      expect(records.length, greaterThan(50));
      expect(
        records.every((record) => record.page.trim().isNotEmpty),
        isTrue,
      );
      expect(
        records.every((record) => record.selector.trim().isNotEmpty),
        isTrue,
      );
      expect(
        records.every((record) => record.action.trim().isNotEmpty),
        isTrue,
      );
    });
  });
}
