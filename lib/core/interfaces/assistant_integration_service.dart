abstract interface class AssistantIntegrationService {
  Future<bool> requestAssistantRole();
  Future<bool> requestOverlayPermission();
  Future<void> openOverlayPrompt();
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
