import '../../shared/models/app_message.dart';

abstract interface class ChatRepository {
  Future<List<AppMessage>> loadMessages();
  Future<String> send({
    required String prompt,
    String? systemPrompt,
    String? modelId,
  });
  Future<void> saveMessages(List<AppMessage> messages);
}
