import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../shared/models/app_message.dart';
import '../../../shared/providers/message_store_provider.dart';
import '../../../shared/providers/chat_threads_provider.dart';
import '../../../shared/widgets/ai_conversation_screen.dart';

class ChatScreen extends ConsumerStatefulWidget {
  const ChatScreen({super.key});

  @override
  ConsumerState<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends ConsumerState<ChatScreen> {
  @override
  void initState() {
    super.initState();
    ref.listenManual<AsyncValue<List<AppMessage>>>(
      chatMessageStoreProvider,
      (_, next) async {
        final messages = next.value;
        if (messages == null) {
          return;
        }
        await ref.read(chatThreadsProvider.notifier).syncFromActiveMessages(
          messages,
        );
      },
      fireImmediately: true,
    );
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(chatThreadsProvider);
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
