import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:oleksandrai_app_v2/core/storage/local_app_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const pathProviderChannel = MethodChannel('plugins.flutter.io/path_provider');
  late Directory tempDir;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('oa_storage_test_');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(pathProviderChannel, (call) async {
      if (call.method == 'getApplicationDocumentsDirectory') {
        return tempDir.path;
      }
      return null;
    });
  });

  tearDown(() async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(pathProviderChannel, null);
    await Hive.close();
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  test('LocalAppStorage does not throw on bool/String type mismatches', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      'bool_key': true,
      'string_bool_true': 'true',
      'string_bool_false': '0',
      'string_key': 'hello',
    });

    final storage = LocalAppStorage();
    await storage.initialize();

    expect(await storage.getString('bool_key'), isNull);
    expect(await storage.getBool('bool_key'), isTrue);
    expect(await storage.getBool('string_bool_true'), isTrue);
    expect(await storage.getBool('string_bool_false'), isFalse);
    expect(await storage.getBool('string_key'), isNull);
    expect(await storage.getString('string_key'), 'hello');
    expect(await storage.getStringList('bool_key'), isEmpty);
  });
}
