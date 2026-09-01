import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/localization/app_strings.dart';
import '../../../shared/models/app_message.dart';
import '../../../shared/providers/app_bootstrap_provider.dart';
import '../../../shared/providers/work_threads_provider.dart';
import '../../../shared/widgets/ai_conversation_screen.dart';

class WorkScreen extends ConsumerStatefulWidget {
  const WorkScreen({super.key});

  @override
  ConsumerState<WorkScreen> createState() => _WorkScreenState();
}

class _WorkScreenState extends ConsumerState<WorkScreen> {
  @override
  void initState() {
    super.initState();
    ref.listenManual<AsyncValue<List<AppMessage>>>(workMessageStoreProvider, (
      _,
      next,
    ) async {
      final messages = next.value;
      if (messages == null) {
        return;
      }
      await ref
          .read(workThreadsProvider.notifier)
          .syncFromActiveMessages(messages);
    }, fireImmediately: true);
  }

  @override
  Widget build(BuildContext context) {
    final language = ref.watch(appLanguageProvider);
    ref.watch(workThreadsProvider);

    return AiConversationScreen(
      title: AppStrings.of('work_title', language),
      storeProvider: workMessageStoreProvider,
      systemPrompt:
          'You are OleksandrAi Work assistant with deep Model Context Protocol (MCP) integration. '
          'Help users automate tasks, analyze data, manage tools, connect APIs, and coordinate work operations.',
      emptyHint: AppStrings.of('work_greeting', language),
      enableTemporaryChat: false,
      enableLearnShortcut: false,
      allowImageGenerationInChat: true,
      customGreeting: AppStrings.of('work_greeting', language),
    );
  }
}
