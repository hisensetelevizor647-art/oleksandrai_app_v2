import 'package:flutter/material.dart';

import '../../../shared/providers/message_store_provider.dart';
import '../../../shared/widgets/ai_conversation_screen.dart';

class LearnScreen extends StatelessWidget {
  const LearnScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return AiConversationScreen(
      title: 'Learn',
      storeProvider: learnMessageStoreProvider,
      systemPrompt:
          'You are OleksandrAi Learn mode. Teach, summarize, and quiz the user based on study context.',
      emptyHint:
          'Paste material and ask for explanations, summaries, and quiz cards.',
    );
  }
}
