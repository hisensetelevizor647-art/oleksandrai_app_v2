abstract interface class AssistantIntegrationService {
  Future<bool> requestAssistantRole();
  Future<bool> openDefaultAssistantSettings();
  Future<bool> requestOverlayPermission();
  Future<void> openOverlayPrompt();
  Future<bool> startOverlayAssistant();
  Future<void> stopOverlayAssistant();
  Future<bool> updateLiveStatus({
    required String source,
    required String mode,
    required String title,
    String? subtitle,
    bool showChronometer = false,
  });
  Future<void> clearLiveStatus({required String source});
  Future<Map<String, dynamic>?> captureScreenshotFlow();
  Future<void> handleProcessTextIntent(String text);
  Future<void> handleShareIntent({String? text, List<String>? filePaths});
  Future<bool> requestQuickSettingsTile();
  Future<bool> createPinnedChatShortcut({
    required String threadId,
    required String title,
  });
  Future<Map<String, dynamic>?> readPendingIntentPayload();
  Future<void> clearPendingIntentPayload();
}
