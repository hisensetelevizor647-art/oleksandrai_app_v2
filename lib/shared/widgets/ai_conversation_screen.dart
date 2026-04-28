import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:uuid/uuid.dart';

import '../../core/constants/web_storage_keys.dart';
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
  final inputFocusNode = FocusNode();
  final scrollController = ScrollController();
  final imagePicker = ImagePicker();
  final uuid = const Uuid();

  bool sending = false;
  String? editingMessageId;
  String? regeneratingAssistantId;
  List<_PickedAttachment> attachments = const [];
  List<String> templates = const <String>[
    'Summarize this clearly',
    'Explain step by step',
    'Generate actionable plan',
    'Review and improve this text',
  ];

  @override
  void initState() {
    super.initState();
    _loadTemplates();
  }

  @override
  void dispose() {
    inputController.dispose();
    inputFocusNode.dispose();
    scrollController.dispose();
    super.dispose();
  }

  Future<void> _loadTemplates() async {
    final storage = ref.read(appStorageProvider);
    final raw = await storage.getString(WebStorageKeys.customPromptTemplates);
    if (raw == null || raw.isEmpty) {
      return;
    }

    try {
      final decoded = jsonDecode(raw);
      if (decoded is List) {
        final parsed = decoded
            .map((e) => e.toString().trim())
            .where((e) => e.isNotEmpty)
            .toSet()
            .toList(growable: false);
        if (parsed.isNotEmpty && mounted) {
          setState(() => templates = parsed);
        }
      }
    } catch (_) {
      // Keep defaults when JSON payload is malformed.
    }
  }

  @override
  Widget build(BuildContext context) {
    final messagesAsync = ref.watch(widget.storeProvider);
    final modelId = ref.watch(selectedModelProvider);
    final modelProfiles = ref.watch(modelProfilesProvider);
    final selectedUltraPower = ref.watch(selectedUltraPowerProvider);
    final ultraPowers = ref.watch(ultraPowerOptionsProvider);
    final compactMode = ref.watch(compactModeProvider);
    final assistantMode = ref.watch(assistantModeProvider);

    final availableModelIds = modelProfiles.map((profile) => profile.id).toSet();
    final safeModelId = availableModelIds.contains(modelId)
        ? modelId
        : modelProfiles.first.id;
    final safeUltraPower = ultraPowers.contains(selectedUltraPower)
        ? selectedUltraPower
        : ultraPowers.first;
    final primaryModelIds = modelProfiles
        .where(
          (profile) => const ['pro-3', 'fast-3', 'thinking-3', 'ultra-3']
              .contains(profile.id),
        )
        .map((profile) => profile.id)
        .toList(growable: false);
    final legacyModelIds = modelProfiles
        .where((profile) => !primaryModelIds.contains(profile.id))
        .map((profile) => profile.id)
        .toList(growable: false);

    return Column(
      children: [
        _ModelToolbar(
          safeModelId: safeModelId,
          safeUltraPower: safeUltraPower,
          modelProfiles: modelProfiles,
          primaryModelIds: primaryModelIds,
          legacyModelIds: legacyModelIds,
          ultraPowers: ultraPowers,
          onModelChanged: (value) {
            ref.read(selectedModelProvider.notifier).state = value;
            ref.read(parityStorageProvider).setAiMode(value);
          },
          onUltraPowerChanged: (value) {
            ref.read(selectedUltraPowerProvider.notifier).state = value;
            ref.read(parityStorageProvider).setUltraPowerLevel(value);
          },
        ),
        if (templates.isNotEmpty)
          SizedBox(
            height: compactMode ? 40 : 46,
            child: ListView.separated(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
              scrollDirection: Axis.horizontal,
              itemCount: templates.length,
              separatorBuilder: (_, _) => const SizedBox(width: 8),
              itemBuilder: (context, index) {
                final template = templates[index];
                return ActionChip(
                  label: Text(template),
                  onPressed: () {
                    inputController.text = template;
                    inputFocusNode.requestFocus();
                  },
                );
              },
            ),
          ),
        Expanded(
          child: messagesAsync.when(
            data: (messages) {
              if (messages.isEmpty) {
                return Center(
                  child: Text(
                    widget.emptyHint ?? 'No messages yet.',
                    style: Theme.of(context).textTheme.bodyLarge,
                  ),
                );
              }

              return ListView.builder(
                controller: scrollController,
                padding: EdgeInsets.all(compactMode ? 12 : 16),
                itemCount: messages.length,
                itemBuilder: (context, index) {
                  final message = messages[index];
                  final isUser = message.role == 'user';
                  final isRegenerating =
                      regeneratingAssistantId == message.id && sending;
                  return _MessageCard(
                    message: message,
                    isUser: isUser,
                    compactMode: compactMode,
                    assistantMode: assistantMode,
                    isBusy: isRegenerating,
                    onCopy: () => _copyMessage(message.content),
                    onEdit: isUser ? () => _editUserMessage(message) : null,
                    onRegenerate: !isUser
                        ? () => _regenerateFromAssistant(index, messages)
                        : null,
                  );
                },
              );
            },
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (error, _) =>
                Center(child: Text('Error loading messages: $error')),
          ),
        ),
        const Divider(height: 1),
        _ComposerPanel(
          compactMode: compactMode,
          sending: sending,
          attachments: attachments,
          editingMessageId: editingMessageId,
          inputController: inputController,
          inputFocusNode: inputFocusNode,
          onPickImage: _pickImage,
          onPickFile: _pickFile,
          onRemoveAttachment: _removeAttachment,
          onCancelEdit: () {
            setState(() => editingMessageId = null);
            inputController.clear();
          },
          onSend: () => _send(),
        ),
      ],
    );
  }

  Future<void> _pickImage() async {
    final file = await imagePicker.pickImage(source: ImageSource.gallery);
    if (file == null) {
      return;
    }
    final bytes = await file.readAsBytes();
    final next = [
      ...attachments,
      _PickedAttachment(
        name: file.name,
        bytesBase64: base64Encode(bytes),
        isImage: true,
      ),
    ];
    setState(() => attachments = next);
  }

  Future<void> _pickFile() async {
    final result = await FilePicker.platform.pickFiles(
      allowMultiple: true,
      withData: true,
    );
    if (result == null) {
      return;
    }

    final selected = <_PickedAttachment>[];
    for (final file in result.files) {
      List<int>? bytes = file.bytes;
      if (bytes == null && file.path != null) {
        try {
          bytes = await File(file.path!).readAsBytes();
        } catch (_) {
          bytes = null;
        }
      }
      if (bytes == null || bytes.isEmpty) {
        continue;
      }
      selected.add(
        _PickedAttachment(
          name: file.name,
          bytesBase64: base64Encode(bytes),
          isImage: file.extension?.toLowerCase() == 'png' ||
              file.extension?.toLowerCase() == 'jpg' ||
              file.extension?.toLowerCase() == 'jpeg' ||
              file.extension?.toLowerCase() == 'webp',
        ),
      );
    }

    if (selected.isNotEmpty) {
      setState(() => attachments = [...attachments, ...selected]);
    }
  }

  void _removeAttachment(int index) {
    final copy = [...attachments]..removeAt(index);
    setState(() => attachments = copy);
  }

  Future<void> _copyMessage(String content) async {
    await Clipboard.setData(ClipboardData(text: content));
    if (!mounted) {
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Copied to clipboard')),
    );
  }

  void _editUserMessage(AppMessage message) {
    setState(() => editingMessageId = message.id);
    inputController.text = message.content;
    inputFocusNode.requestFocus();
  }

  Future<void> _regenerateFromAssistant(
    int assistantIndex,
    List<AppMessage> messages,
  ) async {
    for (var i = assistantIndex - 1; i >= 0; i--) {
      final candidate = messages[i];
      if (candidate.role == 'user') {
        await _send(
          overridePrompt: candidate.content,
          regenerateAssistantId: messages[assistantIndex].id,
        );
        return;
      }
    }
    if (!mounted) {
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('No source user prompt found for regenerate')),
    );
  }

  Future<void> _send({
    String? overridePrompt,
    String? regenerateAssistantId,
  }) async {
    final text = (overridePrompt ?? inputController.text).trim();
    if ((text.isEmpty && attachments.isEmpty) || sending) {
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

    final existing = ref.read(widget.storeProvider).value ?? const <AppMessage>[];
    final working = [...existing];
    AppMessage? userMessage;

    if (overridePrompt == null && regenerateAssistantId == null) {
      inputController.clear();
    }

    if (editingMessageId != null) {
      final index = working.indexWhere((message) => message.id == editingMessageId);
      if (index != -1) {
        working[index] = working[index].copyWith(content: text);
        await store.setAll(working);
      }
      editingMessageId = null;
    } else if (regenerateAssistantId == null) {
      userMessage = AppMessage(
        id: uuid.v4(),
        role: 'user',
        content: text,
        timestamp: DateTime.now(),
      );
      await store.add(userMessage);
    }

    final attachmentSummary = attachments.isEmpty
        ? ''
        : '\n\n[attachments]\n${attachments.map((item) => item.name).join('\n')}';
    final imageAttachments = attachments.where((item) => item.isImage);
    final firstImage =
        imageAttachments.isEmpty ? null : imageAttachments.first;
    final mergedPrompt = '$text$attachmentSummary';
    final history = (ref.read(widget.storeProvider).value ?? const <AppMessage>[])
        .map((m) => <String, String>{'role': m.role, 'content': m.content})
        .toList(growable: false);

    setState(() {
      sending = true;
      regeneratingAssistantId = regenerateAssistantId;
    });

    try {
      final response = await aiClient.sendChat(
        history: history,
        prompt: mergedPrompt,
        profile: profile,
        ultraPowerLevel: ultraPowerLevel,
        systemPrompt: widget.systemPrompt,
        imageBase64: firstImage?.bytesBase64,
      );

      if (regenerateAssistantId != null) {
        final snapshot = ref.read(widget.storeProvider).value ?? const <AppMessage>[];
        final index = snapshot.indexWhere((m) => m.id == regenerateAssistantId);
        if (index != -1) {
          final replacement = [...snapshot];
          replacement[index] = replacement[index].copyWith(
            content: response,
            timestamp: DateTime.now(),
          );
          await store.setAll(replacement);
        } else {
          await store.add(
            AppMessage(
              id: uuid.v4(),
              role: 'assistant',
              content: response,
              timestamp: DateTime.now(),
            ),
          );
        }
      } else {
        await store.add(
          AppMessage(
            id: uuid.v4(),
            role: 'assistant',
            content: response,
            timestamp: DateTime.now(),
          ),
        );
      }

      if (userMessage != null || regenerateAssistantId != null) {
        await ref.read(authRepositoryProvider).incrementUsage();
      }
      setState(() => attachments = const []);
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
      setState(() {
        sending = false;
        regeneratingAssistantId = null;
      });
      await Future<void>.delayed(const Duration(milliseconds: 80));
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

class _ModelToolbar extends StatelessWidget {
  const _ModelToolbar({
    required this.safeModelId,
    required this.safeUltraPower,
    required this.modelProfiles,
    required this.primaryModelIds,
    required this.legacyModelIds,
    required this.ultraPowers,
    required this.onModelChanged,
    required this.onUltraPowerChanged,
  });

  final String safeModelId;
  final String safeUltraPower;
  final List<AiModelProfile> modelProfiles;
  final List<String> primaryModelIds;
  final List<String> legacyModelIds;
  final List<String> ultraPowers;
  final ValueChanged<String> onModelChanged;
  final ValueChanged<String> onUltraPowerChanged;

  @override
  Widget build(BuildContext context) {
    final primarySelected = primaryModelIds.contains(safeModelId)
        ? safeModelId
        : (primaryModelIds.isNotEmpty ? primaryModelIds.first : safeModelId);

    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 8),
      child: Wrap(
        spacing: 10,
        runSpacing: 10,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          if (primaryModelIds.isNotEmpty)
            SegmentedButton<String>(
              segments: primaryModelIds
                  .map(
                    (id) => ButtonSegment<String>(
                      value: id,
                      label: Text(_displayName(modelProfiles, id)),
                    ),
                  )
                  .toList(growable: false),
              selected: {primarySelected},
              onSelectionChanged: (selection) {
                if (selection.isNotEmpty) {
                  onModelChanged(selection.first);
                }
              },
            ),
          if (legacyModelIds.isNotEmpty)
            DropdownMenu<String>(
              label: const Text('Old models'),
              initialSelection:
                  legacyModelIds.contains(safeModelId) ? safeModelId : null,
              dropdownMenuEntries: legacyModelIds
                  .map(
                    (id) => DropdownMenuEntry(
                      value: id,
                      label: _displayName(modelProfiles, id),
                    ),
                  )
                  .toList(growable: false),
              onSelected: (value) {
                if (value != null) {
                  onModelChanged(value);
                }
              },
            ),
          if (safeModelId == 'ultra-3')
            SizedBox(
              width: 178,
              child: DropdownButtonFormField<String>(
                key: ValueKey('ultra-power-$safeUltraPower'),
                initialValue: safeUltraPower,
                decoration: const InputDecoration(labelText: 'Ultra power'),
                items: ultraPowers
                    .map(
                      (power) => DropdownMenuItem(
                        value: power,
                        child: Text(power),
                      ),
                    )
                    .toList(growable: false),
                onChanged: (value) {
                  if (value != null) {
                    onUltraPowerChanged(value);
                  }
                },
              ),
            ),
        ],
      ),
    );
  }

  static String _displayName(List<AiModelProfile> profiles, String id) {
    for (final profile in profiles) {
      if (profile.id == id) {
        return profile.displayName;
      }
    }
    return id;
  }
}

class _ComposerPanel extends StatelessWidget {
  const _ComposerPanel({
    required this.compactMode,
    required this.sending,
    required this.attachments,
    required this.editingMessageId,
    required this.inputController,
    required this.inputFocusNode,
    required this.onPickImage,
    required this.onPickFile,
    required this.onRemoveAttachment,
    required this.onCancelEdit,
    required this.onSend,
  });

  final bool compactMode;
  final bool sending;
  final List<_PickedAttachment> attachments;
  final String? editingMessageId;
  final TextEditingController inputController;
  final FocusNode inputFocusNode;
  final Function() onPickImage;
  final Function() onPickFile;
  final ValueChanged<int> onRemoveAttachment;
  final Function() onCancelEdit;
  final Function() onSend;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(12, 10, 12, compactMode ? 8 : 12),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (editingMessageId != null)
            Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(12),
                color: Theme.of(context).colorScheme.secondaryContainer.withValues(alpha: 0.35),
              ),
              child: Row(
                children: [
                  const Expanded(child: Text('Editing user message')),
                  TextButton(
                    onPressed: onCancelEdit,
                    child: const Text('Cancel'),
                  ),
                ],
              ),
            ),
          if (attachments.isNotEmpty)
            SizedBox(
              height: 52,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: attachments.length,
                separatorBuilder: (_, _) => const SizedBox(width: 8),
                itemBuilder: (context, index) {
                  final item = attachments[index];
                  return InputChip(
                    avatar: Icon(
                      item.isImage
                          ? Icons.image_outlined
                          : Icons.attach_file_rounded,
                    ),
                    label: Text(item.name, overflow: TextOverflow.ellipsis),
                    onDeleted: () => onRemoveAttachment(index),
                  );
                },
              ),
            ),
          if (attachments.isNotEmpty) const SizedBox(height: 8),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              IconButton(
                tooltip: 'Attach image',
                onPressed: sending ? null : onPickImage,
                icon: const Icon(Icons.add_photo_alternate_outlined),
              ),
              IconButton(
                tooltip: 'Attach file',
                onPressed: sending ? null : onPickFile,
                icon: const Icon(Icons.attach_file_rounded),
              ),
              Expanded(
                child: TextField(
                  controller: inputController,
                  focusNode: inputFocusNode,
                  minLines: compactMode ? 1 : 2,
                  maxLines: compactMode ? 4 : 6,
                  decoration: const InputDecoration(
                    hintText: 'Write your message...',
                  ),
                  onSubmitted: (_) => onSend(),
                ),
              ),
              const SizedBox(width: 8),
              sending
                  ? const SizedBox(
                      width: 44,
                      height: 44,
                      child: CircularProgressIndicator(strokeWidth: 2.2),
                    )
                  : IconButton.filled(
                      onPressed: onSend,
                      icon: const Icon(Icons.send_rounded),
                    ),
            ],
          ),
        ],
      ),
    );
  }
}

class _MessageCard extends StatelessWidget {
  const _MessageCard({
    required this.message,
    required this.isUser,
    required this.compactMode,
    required this.assistantMode,
    required this.isBusy,
    required this.onCopy,
    this.onEdit,
    this.onRegenerate,
  });

  final AppMessage message;
  final bool isUser;
  final bool compactMode;
  final bool assistantMode;
  final bool isBusy;
  final Function() onCopy;
  final Function()? onEdit;
  final Function()? onRegenerate;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final cardColor = isUser
        ? colorScheme.primaryContainer.withValues(alpha: 0.35)
        : colorScheme.surfaceContainerLow;

    return Align(
      alignment: isUser ? Alignment.centerRight : Alignment.centerLeft,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 860),
        child: Card(
          color: cardColor,
          child: Padding(
            padding: EdgeInsets.all(compactMode ? 10 : 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    if (assistantMode && !isUser)
                      CircleAvatar(
                        radius: 11,
                        backgroundColor: Colors.white,
                        child: Image.asset(
                          'assets/branding/ai-open-icon.png',
                          fit: BoxFit.contain,
                        ),
                      ),
                    if (assistantMode && !isUser) const SizedBox(width: 6),
                    Text(
                      isUser ? 'You' : 'OleksandrAi',
                      style: Theme.of(context).textTheme.labelLarge,
                    ),
                    const Spacer(),
                    Text(
                      _formatTime(message.timestamp),
                      style: Theme.of(context).textTheme.labelSmall,
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                SelectableText(message.content),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 4,
                  children: [
                    IconButton(
                      tooltip: 'Copy',
                      visualDensity: VisualDensity.compact,
                      onPressed: onCopy,
                      icon: const Icon(Icons.content_copy_rounded, size: 18),
                    ),
                    if (onEdit != null)
                      IconButton(
                        tooltip: 'Edit',
                        visualDensity: VisualDensity.compact,
                        onPressed: onEdit,
                        icon: const Icon(Icons.edit_outlined, size: 18),
                      ),
                    if (onRegenerate != null)
                      IconButton(
                        tooltip: 'Regenerate',
                        visualDensity: VisualDensity.compact,
                        onPressed: isBusy ? null : onRegenerate,
                        icon: isBusy
                            ? const SizedBox(
                                width: 15,
                                height: 15,
                                child: CircularProgressIndicator(strokeWidth: 2),
                              )
                            : const Icon(Icons.refresh_rounded, size: 18),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  static String _formatTime(DateTime value) {
    final hours = value.hour.toString().padLeft(2, '0');
    final minutes = value.minute.toString().padLeft(2, '0');
    return '$hours:$minutes';
  }
}

class _PickedAttachment {
  const _PickedAttachment({
    required this.name,
    required this.bytesBase64,
    required this.isImage,
  });

  final String name;
  final String bytesBase64;
  final bool isImage;
}
