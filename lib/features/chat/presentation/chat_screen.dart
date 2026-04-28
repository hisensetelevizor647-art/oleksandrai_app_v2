import 'package:flutter/material.dart';

import '../../../shared/providers/message_store_provider.dart';
import '../../../shared/widgets/ai_conversation_screen.dart';

class ChatScreen extends StatelessWidget {
  const ChatScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return AiConversationScreen(
      title: 'Chat',
      storeProvider: chatMessageStoreProvider,
      systemPrompt:
          'You are OleksandrAi chat assistant. Reply clearly and directly.',
      emptyHint: 'Start a new chat in OleksandrAi.',
      enableTemporaryChat: true,
      enableLearnShortcut: true,
      allowImageGenerationInChat: true,
    );
  }
}
