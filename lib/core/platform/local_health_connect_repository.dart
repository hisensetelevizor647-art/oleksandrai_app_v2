import 'package:flutter/services.dart';

import '../interfaces/health_connect_repository.dart';

class LocalHealthConnectRepository implements HealthConnectRepository {
  static const _channel = MethodChannel('ai.oleksandrai.app/health');

  @override
  Future<bool> checkAvailability() async {
    final result = await _channel.invokeMethod<bool>('checkAvailability');
    return result ?? false;
  }

  @override
  Future<bool> requestPermissions() async {
    final result = await _channel.invokeMethod<bool>('requestPermissions');
    return result ?? false;
  }

  @override
  Future<int?> readSteps() async {
    return _channel.invokeMethod<int>('readSteps');
  }

  @override
  Future<double?> readSleep() async {
    return _channel.invokeMethod<double>('readSleep');
  }
}
