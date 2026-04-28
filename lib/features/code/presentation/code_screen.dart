import 'package:flutter/material.dart';

import '../../../shared/providers/message_store_provider.dart';
import '../../../shared/widgets/ai_conversation_screen.dart';

class CodeScreen extends StatelessWidget {
  const CodeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return AiConversationScreen(
      title: 'Code',
      storeProvider: codeMessageStoreProvider,
      systemPrompt:
          'You are OleksandrAi code assistant. Return practical code-first answers.',
      emptyHint:
          'Ask for code generation, debugging, refactoring, or architecture help.',
    );
  }
}
