import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../core/models/ai_model_profile.dart';
import '../../shared/models/app_message.dart';
import '../../shared/providers/app_bootstrap_provider.dart';
import '../../shared/providers/message_store_provider.dart';

class AiConversationScreen extends ConsumerStatefulWidget {
  const AiConversationScreen({
    super.key,
    required this.title,
    required this.storeProvider,
    this.systemPrompt,
    this.emptyHint,
  });

  final String title;
  final AsyncNotifierProvider<MessageStoreController, List<AppMessage>>
  storeProvider;
  final String? systemPrompt;
  final String? emptyHint;

  @override
  ConsumerState<AiConversationScreen> createState() =>
      _AiConversationScreenState();
}

class _AiConversationScreenState extends ConsumerState<AiConversationScreen> {
  final inputController = TextEditingController();
  final scrollController = ScrollController();
  final uuid = const Uuid();

  bool sending = false;

  @override
  void dispose() {
    inputController.dispose();
    scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final messagesAsync = ref.watch(widget.storeProvider);
    final modelId = ref.watch(selectedModelProvider);
    final modelProfiles = ref.watch(modelProfilesProvider);
    final selectedUltraPower = ref.watch(selectedUltraPowerProvider);
    final ultraPowers = ref.watch(ultraPowerOptionsProvider);
    final availableModelIds = modelProfiles.map((profile) => profile.id).toSet();
    final safeModelId = availableModelIds.contains(modelId)
        ? modelId
        : modelProfiles.first.id;
    final safeUltraPower = ultraPowers.contains(selectedUltraPower)
        ? selectedUltraPower
        : ultraPowers.first;

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
          child: Row(
            children: [
              Expanded(
                child: DropdownButtonFormField<String>(
                  key: ValueKey('chat-model-$safeModelId'),
                  initialValue: safeModelId,
                  decoration: const InputDecoration(labelText: 'Model'),
                  items: modelProfiles
                      .map(
                        (profile) => DropdownMenuItem(
                          value: profile.id,
                          child: Text(profile.displayName),
                        ),
                      )
                      .toList(growable: false),
                  onChanged: (value) {
                    if (value == null) {
                      return;
                    }
                    ref.read(selectedModelProvider.notifier).state = value;
                    ref.read(parityStorageProvider).setAiMode(value);
                  },
                ),
              ),
              if (safeModelId == 'ultra-3') ...[
                const SizedBox(width: 10),
                SizedBox(
                  width: 132,
                  child: DropdownButtonFormField<String>(
                    key: ValueKey('ultra-power-$safeUltraPower'),
                    initialValue: safeUltraPower,
                    decoration: const InputDecoration(labelText: 'Power'),
                    items: ultraPowers
                        .map(
                          (power) => DropdownMenuItem(
                            value: power,
                            child: Text(power),
                          ),
                        )
                        .toList(growable: false),
                    onChanged: (value) {
                      if (value == null) {
                        return;
                      }
                      ref.read(selectedUltraPowerProvider.notifier).state = value;
                      ref.read(parityStorageProvider).setUltraPowerLevel(value);
                    },
                  ),
                ),
              ],
            ],
          ),
        ),
        Expanded(
          child: messagesAsync.when(
            data: (messages) => messages.isEmpty
                ? Center(
                    child: Text(
                      widget.emptyHint ?? 'No messages yet.',
                      style: Theme.of(context).textTheme.bodyLarge,
                    ),
                  )
                : ListView.builder(
                    controller: scrollController,
                    padding: const EdgeInsets.all(16),
                    itemCount: messages.length,
                    itemBuilder: (context, index) {
                      final message = messages[index];
                      final isUser = message.role == 'user';

                      return Align(
                        alignment: isUser
                            ? Alignment.centerRight
                            : Alignment.centerLeft,
                        child: Container(
                          margin: const EdgeInsets.symmetric(vertical: 6),
                          constraints: const BoxConstraints(maxWidth: 760),
                          decoration: BoxDecoration(
                            color: isUser
                                ? Theme.of(
                                    context,
                                  ).colorScheme.primary.withValues(alpha: 0.13)
                                : Theme.of(context).cardColor,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(
                              color: Theme.of(
                                context,
                              ).dividerColor.withValues(alpha: 0.3),
                            ),
                          ),
                          padding: const EdgeInsets.all(12),
                          child: SelectableText(message.content),
                        ),
                      );
                    },
                  ),
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (error, _) =>
                Center(child: Text('Error loading messages: $error')),
          ),
        ),
        const Divider(height: 1),
        Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  controller: inputController,
                  minLines: 1,
                  maxLines: 5,
                  decoration: InputDecoration(
                    hintText: 'Write a message for ${widget.title}...',
                  ),
                  onSubmitted: (_) => _send(),
                ),
              ),
              const SizedBox(width: 8),
              sending
                  ? const SizedBox(
                      width: 40,
                      height: 40,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : IconButton.filled(
                      onPressed: _send,
                      icon: const Icon(Icons.send_rounded),
                    ),
            ],
          ),
        ),
      ],
    );
  }

  Future<void> _send() async {
    final text = inputController.text.trim();
    if (text.isEmpty || sending) {
      return;
    }

    final limited = await ref.read(authRepositoryProvider).isLimited();
    if (limited) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Guest free limit reached. Sign in to continue.'),
          ),
        );
      }
      return;
    }

    final store = ref.read(widget.storeProvider.notifier);
    final aiClient = ref.read(aiProviderClientProvider);
    final modelId = ref.read(selectedModelProvider);
    final profiles = ref.read(modelProfilesProvider);
    final profile = AiModelProfile.byId(modelId, profiles: profiles);
    final ultraPowerLevel = ref.read(selectedUltraPowerProvider);

    inputController.clear();

    final current =
        ref.read(widget.storeProvider).value ?? const <AppMessage>[];
    final userMessage = AppMessage(
      id: uuid.v4(),
      role: 'user',
      content: text,
      timestamp: DateTime.now(),
    );
    await store.add(userMessage);

    setState(() => sending = true);

    try {
      final history = current
          .map((m) => <String, String>{'role': m.role, 'content': m.content})
          .toList();

      final response = await aiClient.sendChat(
        history: history,
        prompt: text,
        profile: profile,
        ultraPowerLevel: ultraPowerLevel,
        systemPrompt: widget.systemPrompt,
      );

      await store.add(
        AppMessage(
          id: uuid.v4(),
          role: 'assistant',
          content: response,
          timestamp: DateTime.now(),
        ),
      );
      await ref.read(authRepositoryProvider).incrementUsage();
    } catch (error) {
      await store.add(
        AppMessage(
          id: uuid.v4(),
          role: 'assistant',
          content: 'Request failed: $error',
          timestamp: DateTime.now(),
        ),
      );
    } finally {
      setState(() => sending = false);
      await Future<void>.delayed(const Duration(milliseconds: 60));
      if (scrollController.hasClients) {
        scrollController.animateTo(
          scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOut,
        );
      }
    }
  }
}
