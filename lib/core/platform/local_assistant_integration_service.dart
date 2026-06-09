import 'package:flutter/services.dart';

import '../interfaces/assistant_integration_service.dart';

class LocalAssistantIntegrationService implements AssistantIntegrationService {
  static const _channel = MethodChannel('ai.oleksandrai.app/assistant');

  @override
  Future<bool> updateLiveStatus({
    required String source,
    required String mode,
    required String title,
    String? subtitle,
    bool showChronometer = false,
  }) async {
    final result = await _channel.invokeMethod<bool>('updateLiveStatus', {
      'source': source,
      'mode': mode,
      'title': title,
      'subtitle': subtitle,
      'showChronometer': showChronometer,
    });
    return result ?? false;
  }

  @override
  Future<void> clearLiveStatus({required String source}) async {
    await _channel.invokeMethod('clearLiveStatus', {'source': source});
  }

  @override
  Future<bool> requestAssistantRole() async {
    final result = await _channel.invokeMethod<bool>('requestAssistantRole');
    return result ?? false;
  }

  @override
  Future<bool> openDefaultAssistantSettings() async {
    final result = await _channel.invokeMethod<bool>(
      'openDefaultAssistantSettings',
    );
    return result ?? false;
  }

  @override
  Future<bool> requestOverlayPermission() async {
    final result = await _channel.invokeMethod<bool>(
      'requestOverlayPermission',
    );
    return result ?? false;
  }

  @override
  Future<void> openOverlayPrompt() async {
    await _channel.invokeMethod('openOverlayPrompt');
  }

  @override
  Future<bool> startOverlayAssistant() async {
    final result = await _channel.invokeMethod<bool>('startOverlayAssistant');
    return result ?? false;
  }

  @override
  Future<void> stopOverlayAssistant() async {
    await _channel.invokeMethod('stopOverlayAssistant');
  }

  @override
  Future<Map<String, dynamic>?> captureScreenshotFlow() async {
    final result = await _channel.invokeMethod<dynamic>(
      'captureScreenshotFlow',
    );
    if (result is Map) {
      return result.map((key, value) => MapEntry(key.toString(), value));
    }
    return null;
  }

  @override
  Future<void> handleProcessTextIntent(String text) async {
    await _channel.invokeMethod('handleProcessTextIntent', {'text': text});
  }

  @override
  Future<void> handleShareIntent({
    String? text,
    List<String>? filePaths,
  }) async {
    await _channel.invokeMethod('handleShareIntent', {
      'text': text,
      'files': filePaths ?? const <String>[],
    });
  }

  @override
  Future<bool> requestQuickSettingsTile() async {
    final result = await _channel.invokeMethod<bool>(
      'requestQuickSettingsTile',
    );
    return result ?? false;
  }

  @override
  Future<bool> createPinnedChatShortcut({
    required String threadId,
    required String title,
  }) async {
    final result = await _channel.invokeMethod<bool>(
      'createPinnedChatShortcut',
      {'threadId': threadId, 'title': title},
    );
    return result ?? false;
  }

  @override
  Future<Map<String, dynamic>?> readPendingIntentPayload() async {
    final result = await _channel.invokeMethod<dynamic>(
      'readPendingIntentPayload',
    );
    if (result is Map) {
      return result.map((key, value) => MapEntry(key.toString(), value));
    }
    return null;
  }

  @override
  Future<void> clearPendingIntentPayload() async {
    await _channel.invokeMethod('clearPendingIntentPayload');
  }
}
