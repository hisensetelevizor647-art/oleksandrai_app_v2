import 'package:flutter/material.dart';

import '../../../shared/providers/message_store_provider.dart';
import '../../../shared/widgets/ai_conversation_screen.dart';

class AlexanderScreen extends StatelessWidget {
  const AlexanderScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return AiConversationScreen(
      title: 'Alexander',
      storeProvider: alexanderMessageStoreProvider,
      systemPrompt:
          'You are OleksandrAi Alexander mode. Build tests, summaries, and analysis from provided content.',
      emptyHint:
          'Ask to generate tests, flashcards, or structured analysis from your text.',
    );
  }
}
