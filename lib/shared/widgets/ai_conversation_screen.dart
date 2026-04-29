import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:uuid/uuid.dart';

import '../../core/constants/web_storage_keys.dart';
import '../../core/enums/chat_session_mode.dart';
import '../../core/enums/prompt_action_state.dart';
import '../../core/models/ai_model_profile.dart';
import '../../shared/models/app_message.dart';
import '../../shared/models/image_history_record.dart';
import '../../shared/providers/app_bootstrap_provider.dart';
import '../../shared/providers/message_store_provider.dart';

class AiConversationScreen extends ConsumerStatefulWidget {
  const AiConversationScreen({
    super.key,
    required this.title,
    required this.storeProvider,
    this.systemPrompt,
    this.emptyHint,
    this.enableTemporaryChat = false,
    this.enableLearnShortcut = false,
    this.allowImageGenerationInChat = false,
  });

  final String title;
  final AsyncNotifierProvider<MessageStoreController, List<AppMessage>>
  storeProvider;
  final String? systemPrompt;
  final String? emptyHint;
  final bool enableTemporaryChat;
  final bool enableLearnShortcut;
  final bool allowImageGenerationInChat;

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
  bool imageModeEnabled = false;
  String? editingMessageId;
  String? regeneratingAssistantId;
  List<_PickedAttachment> attachments = const [];
  List<AppMessage> temporaryMessages = const [];
  List<String> templates = const <String>[
    'Summarize this clearly',
    'Explain step by step',
    'Generate actionable plan',
    'Review and improve this text',
  ];

  ChatSessionMode previousSessionMode = ChatSessionMode.persistent;
  int observedResetCounter = 0;
  CancelToken? activeCancelToken;
  Timer? thinkingTimer;
  int thinkingSeconds = 0;
  bool oldModelsExpanded = false;

  @override
  void initState() {
    super.initState();
    _loadTemplates();
    inputController.addListener(_onInputChanged);
    _consumePendingAssistantIntent();
  }

  @override
  void dispose() {
    inputController.removeListener(_onInputChanged);
    activeCancelToken?.cancel('dispose');
    thinkingTimer?.cancel();
    inputController.dispose();
    inputFocusNode.dispose();
    scrollController.dispose();
    super.dispose();
  }

  void _onInputChanged() {
    if (mounted) {
      setState(() {});
    }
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

  Future<void> _consumePendingAssistantIntent() async {
    if (!widget.enableTemporaryChat) {
      return;
    }
    final service = ref.read(assistantIntegrationServiceProvider);
    final payload = await service.readPendingIntentPayload();
    if (payload == null) {
      return;
    }
    final text = (payload['text'] ?? '').toString().trim();
    final files = payload['files'];
    final fileCount = files is List ? files.length : 0;
    final prefix = fileCount > 0 ? '[Shared files: $fileCount]\n' : '';
    if (text.isNotEmpty || fileCount > 0) {
      inputController.text = '$prefix$text'.trim();
      inputController.selection = TextSelection.collapsed(
        offset: inputController.text.length,
      );
      if (mounted) {
        setState(() {});
      }
    }
    await service.clearPendingIntentPayload();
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

    final sessionMode = widget.enableTemporaryChat
        ? ref.watch(chatSessionModeProvider)
        : ChatSessionMode.persistent;
    final resetCounter = widget.enableTemporaryChat
        ? ref.watch(chatResetCounterProvider)
        : 0;

    _syncSessionMode(sessionMode);
    _syncResetCounter(resetCounter, sessionMode);

    final availableModelIds = modelProfiles
        .map((profile) => profile.id)
        .toSet();
    final safeModelId = availableModelIds.contains(modelId)
        ? modelId
        : modelProfiles.first.id;
    final safeUltraPower = ultraPowers.contains(selectedUltraPower)
        ? selectedUltraPower
        : ultraPowers.first;

    final persistentMessages = messagesAsync.value ?? const <AppMessage>[];
    final activeMessages = _isTemporarySession(sessionMode)
        ? temporaryMessages
        : persistentMessages;

    final actionState = _resolveActionState();

    return Column(
      children: [
        if (templates.isNotEmpty)
          SizedBox(
            height: compactMode ? 40 : 46,
            child: ListView.separated(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
              scrollDirection: Axis.horizontal,
              itemCount: templates.length,
              separatorBuilder: (_, _) => const SizedBox(width: 8),
              itemBuilder: (context, index) {
                final template = templates[index];
                return ActionChip(
                  label: Text(template),
                  onPressed: () {
                    inputController.text = template;
                    inputController.selection = TextSelection.collapsed(
                      offset: inputController.text.length,
                    );
                    inputFocusNode.requestFocus();
                  },
                );
              },
            ),
          ),
        Expanded(
          child: messagesAsync.when(
            data: (_) {
              if (activeMessages.isEmpty) {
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
                itemCount: activeMessages.length,
                itemBuilder: (context, index) {
                  final message = activeMessages[index];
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
                        ? () => _regenerateFromAssistant(
                            index,
                            List<AppMessage>.from(activeMessages),
                            sessionMode,
                          )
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
        const SizedBox(height: 4),
        if (sending)
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 4, 12, 0),
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(16),
                color: Theme.of(
                  context,
                ).colorScheme.secondaryContainer.withValues(alpha: 0.4),
              ),
              child: Row(
                children: [
                  const SizedBox(
                    width: 14,
                    height: 14,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                  const SizedBox(width: 10),
                  Text('Thinking... ${thinkingSeconds}s'),
                ],
              ),
            ),
          ),
        if (widget.allowImageGenerationInChat && imageModeEnabled)
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: Theme.of(
                  context,
                ).colorScheme.tertiaryContainer.withValues(alpha: 0.45),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: [
                  const Expanded(
                    child: Text('Image generation in chat is enabled'),
                  ),
                  TextButton(
                    onPressed: () => setState(() => imageModeEnabled = false),
                    child: const Text('Close'),
                  ),
                ],
              ),
            ),
          ),
        Padding(
          padding: EdgeInsets.fromLTRB(12, 8, 12, compactMode ? 8 : 12),
          child: Material(
            elevation: 8,
            borderRadius: BorderRadius.circular(24),
            color: Theme.of(context).colorScheme.surfaceContainerLow,
            child: _ComposerPanel(
              compactMode: compactMode,
              sending: sending,
              attachments: attachments,
              editingMessageId: editingMessageId,
              imageModeEnabled: imageModeEnabled,
              inputController: inputController,
              inputFocusNode: inputFocusNode,
              actionState: actionState,
              modelProfiles: modelProfiles,
              selectedModelId: safeModelId,
              selectedUltraPower: safeUltraPower,
              ultraPowerOptions: ultraPowers,
              onPickAttachments: _showAttachmentPicker,
              onRemoveAttachment: _removeAttachment,
              onCancelEdit: () {
                setState(() => editingMessageId = null);
                inputController.clear();
              },
              onActionPressed: () => _handlePrimaryAction(actionState),
              onOpenLearn: widget.enableLearnShortcut ? _showLearnModal : null,
              onOpenVoiceMode: () => context.push('/voice'),
              onModelMenuTap: _showModelPicker,
              onModelChanged: (value) {
                ref.read(selectedModelProvider.notifier).state = value;
                ref.read(parityStorageProvider).setAiMode(value);
              },
              onUltraPowerChanged: (value) {
                ref.read(selectedUltraPowerProvider.notifier).state = value;
                ref.read(parityStorageProvider).setUltraPowerLevel(value);
              },
              onExpandEditor: _showFullscreenEditor,
            ),
          ),
        ),
      ],
    );
  }

  void _syncSessionMode(ChatSessionMode sessionMode) {
    if (!widget.enableTemporaryChat || previousSessionMode == sessionMode) {
      return;
    }

    if (previousSessionMode == ChatSessionMode.temporary &&
        sessionMode == ChatSessionMode.persistent) {
      temporaryMessages = const [];
    }
    previousSessionMode = sessionMode;
  }

  void _syncResetCounter(int counter, ChatSessionMode sessionMode) {
    if (!widget.enableTemporaryChat || counter == observedResetCounter) {
      return;
    }
    observedResetCounter = counter;

    if (_isTemporarySession(sessionMode)) {
      temporaryMessages = const [];
      if (mounted) {
        setState(() {});
      }
      return;
    }

    Future<void>.microtask(() {
      ref.read(widget.storeProvider.notifier).clear();
    });
  }

  PromptActionState _resolveActionState() {
    if (sending) {
      return PromptActionState.stop;
    }
    final hasInput =
        inputController.text.trim().isNotEmpty ||
        attachments.isNotEmpty ||
        editingMessageId != null;
    return hasInput ? PromptActionState.send : PromptActionState.mic;
  }

  bool _isTemporarySession(ChatSessionMode mode) {
    return widget.enableTemporaryChat && mode == ChatSessionMode.temporary;
  }

  Future<List<AppMessage>> _readActiveMessages(ChatSessionMode mode) async {
    if (_isTemporarySession(mode)) {
      return List<AppMessage>.from(temporaryMessages);
    }
    final current =
        ref.read(widget.storeProvider).value ?? const <AppMessage>[];
    return List<AppMessage>.from(current);
  }

  Future<void> _setActiveMessages(
    ChatSessionMode mode,
    List<AppMessage> messages,
  ) async {
    if (_isTemporarySession(mode)) {
      if (!mounted) {
        return;
      }
      setState(() => temporaryMessages = messages);
      return;
    }
    await ref.read(widget.storeProvider.notifier).setAll(messages);
  }

  Future<void> _appendMessage(ChatSessionMode mode, AppMessage message) async {
    if (_isTemporarySession(mode)) {
      if (!mounted) {
        return;
      }
      setState(() => temporaryMessages = [...temporaryMessages, message]);
      return;
    }
    await ref.read(widget.storeProvider.notifier).add(message);
  }

  Future<void> _showAttachmentPicker() async {
    if (sending) {
      return;
    }

    final action = await showModalBottomSheet<_AttachmentMenuAction>(
      context: context,
      showDragHandle: true,
      builder: (context) {
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: const Icon(Icons.photo_camera_outlined),
                title: const Text('Camera'),
                onTap: () =>
                    Navigator.of(context).pop(_AttachmentMenuAction.camera),
              ),
              ListTile(
                leading: const Icon(Icons.photo_library_outlined),
                title: const Text('Gallery'),
                onTap: () =>
                    Navigator.of(context).pop(_AttachmentMenuAction.gallery),
              ),
              ListTile(
                leading: const Icon(Icons.folder_outlined),
                title: const Text('Files'),
                onTap: () =>
                    Navigator.of(context).pop(_AttachmentMenuAction.files),
              ),
              if (widget.allowImageGenerationInChat)
                ListTile(
                  leading: Icon(
                    imageModeEnabled
                        ? Icons.image_not_supported_outlined
                        : Icons.image_search_outlined,
                  ),
                  title: Text(
                    imageModeEnabled
                        ? 'Disable image generation mode'
                        : 'Enable image generation mode',
                  ),
                  onTap: () => Navigator.of(
                    context,
                  ).pop(_AttachmentMenuAction.toggleImageMode),
                ),
              ListTile(
                leading: const Icon(Icons.link_rounded),
                title: const Text('Add link for analysis'),
                onTap: () =>
                    Navigator.of(context).pop(_AttachmentMenuAction.addLink),
              ),
            ],
          ),
        );
      },
    );

    switch (action) {
      case _AttachmentMenuAction.camera:
        await _pickImageFromCamera();
        break;
      case _AttachmentMenuAction.gallery:
        await _pickImageFromGallery();
        break;
      case _AttachmentMenuAction.files:
        await _pickFile();
        break;
      case _AttachmentMenuAction.toggleImageMode:
        setState(() => imageModeEnabled = !imageModeEnabled);
        break;
      case _AttachmentMenuAction.addLink:
        await _promptForLink();
        break;
      case null:
        break;
    }
  }

  Future<void> _promptForLink() async {
    final controller = TextEditingController();
    final result = await showDialog<String>(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: const Text('Add link'),
          content: TextField(
            controller: controller,
            decoration: const InputDecoration(
              hintText: 'https://example.com/article',
            ),
            autofocus: true,
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () =>
                  Navigator.of(context).pop(controller.text.trim()),
              child: const Text('Add'),
            ),
          ],
        );
      },
    );
    controller.dispose();

    final link = result?.trim() ?? '';
    if (link.isEmpty) {
      return;
    }
    final next = inputController.text.trim();
    inputController.text = next.isEmpty ? link : '$next\n$link';
    inputController.selection = TextSelection.collapsed(
      offset: inputController.text.length,
    );
    inputFocusNode.requestFocus();
  }

  Future<void> _pickImageFromCamera() async {
    final file = await imagePicker.pickImage(source: ImageSource.camera);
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

  Future<void> _pickImageFromGallery() async {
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
          isImage:
              file.extension?.toLowerCase() == 'png' ||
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
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('Copied to clipboard')));
  }

  void _editUserMessage(AppMessage message) {
    setState(() => editingMessageId = message.id);
    inputController.text = message.content;
    inputController.selection = TextSelection.collapsed(
      offset: inputController.text.length,
    );
    inputFocusNode.requestFocus();
  }

  Future<void> _regenerateFromAssistant(
    int assistantIndex,
    List<AppMessage> messages,
    ChatSessionMode sessionMode,
  ) async {
    for (var i = assistantIndex - 1; i >= 0; i--) {
      final candidate = messages[i];
      if (candidate.role == 'user') {
        await _send(
          sessionMode: sessionMode,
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
      const SnackBar(
        content: Text('No source user prompt found for regenerate'),
      ),
    );
  }

  Future<void> _handlePrimaryAction(PromptActionState state) async {
    switch (state) {
      case PromptActionState.mic:
        if (!mounted) {
          return;
        }
        context.push('/voice');
        break;
      case PromptActionState.send:
        final sessionMode = widget.enableTemporaryChat
            ? ref.read(chatSessionModeProvider)
            : ChatSessionMode.persistent;
        await _send(sessionMode: sessionMode);
        break;
      case PromptActionState.stop:
        _cancelActiveRequest();
        break;
    }
  }

  void _cancelActiveRequest() {
    final token = activeCancelToken;
    if (token != null && !token.isCancelled) {
      token.cancel('stopped-by-user');
    }
  }

  Future<void> _send({
    required ChatSessionMode sessionMode,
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

    final aiClient = ref.read(aiProviderClientProvider);
    final modelId = ref.read(selectedModelProvider);
    final profiles = ref.read(modelProfilesProvider);
    final profile = AiModelProfile.byId(modelId, profiles: profiles);
    final ultraPowerLevel = ref.read(selectedUltraPowerProvider);

    final working = await _readActiveMessages(sessionMode);
    AppMessage? userMessage;

    if (overridePrompt == null && regenerateAssistantId == null) {
      inputController.clear();
    }

    if (editingMessageId != null) {
      final index = working.indexWhere(
        (message) => message.id == editingMessageId,
      );
      if (index != -1) {
        working[index] = working[index].copyWith(content: text);
        await _setActiveMessages(sessionMode, working);
      }
      editingMessageId = null;
    } else if (regenerateAssistantId == null) {
      userMessage = AppMessage(
        id: uuid.v4(),
        role: 'user',
        content: text,
        timestamp: DateTime.now(),
      );
      await _appendMessage(sessionMode, userMessage);
    }

    final attachmentSummary = attachments.isEmpty
        ? ''
        : '\n\n[attachments]\n${attachments.map((item) => item.name).join('\n')}';
    final imageAttachments = attachments.where((item) => item.isImage);
    final firstImage = imageAttachments.isEmpty ? null : imageAttachments.first;
    final mergedPrompt = '$text$attachmentSummary';

    final liveMessages = await _readActiveMessages(sessionMode);
    final history = liveMessages
        .map((m) => <String, String>{'role': m.role, 'content': m.content})
        .toList(growable: false);

    final assistantId = regenerateAssistantId ?? uuid.v4();
    if (regenerateAssistantId == null) {
      await _appendMessage(
        sessionMode,
        AppMessage(
          id: assistantId,
          role: 'assistant',
          content: '',
          timestamp: DateTime.now(),
        ),
      );
    }

    final cancelToken = CancelToken();
    activeCancelToken = cancelToken;

    setState(() {
      sending = true;
      regeneratingAssistantId = regenerateAssistantId;
      thinkingSeconds = 0;
    });
    thinkingTimer?.cancel();
    thinkingTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted || !sending) {
        return;
      }
      setState(() => thinkingSeconds += 1);
    });

    Future<void> patchAssistantContent(String value) async {
      final snapshot = await _readActiveMessages(sessionMode);
      final index = snapshot.indexWhere((m) => m.id == assistantId);
      if (index == -1) {
        return;
      }
      final updated = [...snapshot];
      updated[index] = updated[index].copyWith(
        content: value,
        timestamp: DateTime.now(),
      );
      await _setActiveMessages(sessionMode, updated);
    }

    var streamed = '';

    try {
      if (widget.allowImageGenerationInChat && imageModeEnabled) {
        final imageMode = ref.read(selectedImageModelProvider);
        final url = await aiClient.generateImage(
          prompt: mergedPrompt,
          imageModel: imageMode,
          profile: profile,
        );
        streamed = url;
        final storage = ref.read(appStorageProvider);
        final existingRaw = await storage.getString(
          WebStorageKeys.imageHistory,
        );
        final existing = <ImageHistoryRecord>[];
        if (existingRaw != null && existingRaw.isNotEmpty) {
          final decoded = jsonDecode(existingRaw);
          if (decoded is List) {
            existing.addAll(decoded.map(ImageHistoryRecord.fromDynamic));
          }
        }
        final record = ImageHistoryRecord(
          id: uuid.v4(),
          url: url,
          prompt: text,
          createdAt: DateTime.now(),
          sourceRoute: '/chat',
        );
        final next = [record, ...existing].take(80).toList(growable: false);
        await storage.setString(
          WebStorageKeys.imageHistory,
          jsonEncode(next.map((item) => item.toJson()).toList()),
        );
      } else {
        final response = await aiClient.sendChat(
          history: history,
          prompt: mergedPrompt,
          profile: profile,
          ultraPowerLevel: ultraPowerLevel,
          systemPrompt: widget.systemPrompt,
          imageBase64: firstImage?.bytesBase64,
          cancelToken: cancelToken,
          onChunk: (chunk) async {
            streamed += chunk;
            await patchAssistantContent(streamed);
          },
        );
        if (streamed.isEmpty) {
          streamed = response;
        }
      }

      await patchAssistantContent(streamed);

      if (userMessage != null || regenerateAssistantId != null) {
        await ref.read(authRepositoryProvider).incrementUsage();
      }
      setState(() => attachments = const []);
    } on DioException catch (error) {
      if (error.type == DioExceptionType.cancel) {
        final stoppedText = streamed.trim().isEmpty
            ? '[stopped]'
            : '${streamed.trim()}\n\n[stopped]';
        await patchAssistantContent(stoppedText);
      } else {
        await patchAssistantContent('Request failed: ${error.message}');
      }
    } catch (error) {
      await patchAssistantContent('Request failed: $error');
    } finally {
      thinkingTimer?.cancel();
      setState(() {
        sending = false;
        regeneratingAssistantId = null;
        activeCancelToken = null;
        thinkingSeconds = 0;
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

  Future<void> _showModelPicker() async {
    final profiles = ref.read(modelProfilesProvider);
    final selectedId = ref.read(selectedModelProvider);
    final modern = profiles
        .where(
          (profile) =>
              profile.id.endsWith('-3') ||
              profile.id == 'jules' ||
              profile.id == 'design-1-2',
        )
        .toList(growable: false);
    final old = profiles
        .where(
          (profile) =>
              profile.id == 'pro' ||
              profile.id == 'flash' ||
              profile.id == 'thinking',
        )
        .toList(growable: false);

    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setModalState) {
            return SafeArea(
              child: ListView(
                shrinkWrap: true,
                padding: const EdgeInsets.fromLTRB(12, 4, 12, 16),
                children: [
                  const ListTile(title: Text('Select model')),
                  ...modern.map(
                    (profile) => ListTile(
                      leading: Icon(
                        profile.id == selectedId
                            ? Icons.check_circle_rounded
                            : Icons.circle_outlined,
                      ),
                      title: Text(profile.displayName),
                      subtitle: Text(profile.id),
                      onTap: () {
                        ref.read(selectedModelProvider.notifier).state =
                            profile.id;
                        ref.read(parityStorageProvider).setAiMode(profile.id);
                        Navigator.of(context).pop();
                      },
                    ),
                  ),
                  if (old.isNotEmpty)
                    ListTile(
                      leading: Icon(
                        oldModelsExpanded
                            ? Icons.expand_less_rounded
                            : Icons.expand_more_rounded,
                      ),
                      title: const Text('Use old models'),
                      onTap: () {
                        setModalState(() {
                          oldModelsExpanded = !oldModelsExpanded;
                        });
                      },
                    ),
                  if (oldModelsExpanded)
                    ...old.map(
                      (profile) => ListTile(
                        contentPadding: const EdgeInsets.only(
                          left: 30,
                          right: 8,
                        ),
                        leading: Icon(
                          profile.id == selectedId
                              ? Icons.check_circle_rounded
                              : Icons.circle_outlined,
                        ),
                        title: Text(profile.displayName),
                        subtitle: Text(profile.id),
                        onTap: () {
                          ref.read(selectedModelProvider.notifier).state =
                              profile.id;
                          ref.read(parityStorageProvider).setAiMode(profile.id);
                          Navigator.of(context).pop();
                        },
                      ),
                    ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  Future<void> _showLearnModal() async {
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (context) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 18),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Learn mode'),
                const SizedBox(height: 8),
                const Text(
                  'Open Learn to build structured notes, tests, and analysis from your text.',
                ),
                const SizedBox(height: 12),
                FilledButton.icon(
                  onPressed: () {
                    Navigator.of(context).pop();
                    this.context.go('/learn');
                  },
                  icon: const Icon(Icons.menu_book_rounded),
                  label: const Text('Open Learn'),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> _showFullscreenEditor() async {
    await showDialog<void>(
      context: context,
      builder: (context) {
        return Dialog.fullscreen(
          child: Scaffold(
            appBar: AppBar(
              title: const Text('Prompt editor'),
              actions: [
                IconButton(
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.close_rounded),
                ),
              ],
            ),
            body: Padding(
              padding: const EdgeInsets.all(16),
              child: TextField(
                controller: inputController,
                minLines: 12,
                maxLines: null,
                autofocus: true,
                decoration: const InputDecoration(
                  hintText: 'Write your message...',
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _ComposerPanel extends StatelessWidget {
  const _ComposerPanel({
    required this.compactMode,
    required this.sending,
    required this.attachments,
    required this.editingMessageId,
    required this.imageModeEnabled,
    required this.inputController,
    required this.inputFocusNode,
    required this.actionState,
    required this.modelProfiles,
    required this.selectedModelId,
    required this.selectedUltraPower,
    required this.ultraPowerOptions,
    required this.onPickAttachments,
    required this.onRemoveAttachment,
    required this.onCancelEdit,
    required this.onActionPressed,
    required this.onModelChanged,
    required this.onModelMenuTap,
    required this.onUltraPowerChanged,
    required this.onExpandEditor,
    this.onOpenLearn,
    this.onOpenVoiceMode,
  });

  final bool compactMode;
  final bool sending;
  final List<_PickedAttachment> attachments;
  final String? editingMessageId;
  final bool imageModeEnabled;
  final TextEditingController inputController;
  final FocusNode inputFocusNode;
  final PromptActionState actionState;
  final List<AiModelProfile> modelProfiles;
  final String selectedModelId;
  final String selectedUltraPower;
  final List<String> ultraPowerOptions;
  final Future<void> Function() onPickAttachments;
  final ValueChanged<int> onRemoveAttachment;
  final void Function() onCancelEdit;
  final Future<void> Function() onActionPressed;
  final ValueChanged<String> onModelChanged;
  final Future<void> Function() onModelMenuTap;
  final ValueChanged<String> onUltraPowerChanged;
  final Future<void> Function() onExpandEditor;
  final Future<void> Function()? onOpenLearn;
  final void Function()? onOpenVoiceMode;

  @override
  Widget build(BuildContext context) {
    final selected = modelProfiles.firstWhere(
      (profile) => profile.id == selectedModelId,
      orElse: () => modelProfiles.first,
    );

    return Padding(
      padding: EdgeInsets.fromLTRB(14, 10, 14, compactMode ? 10 : 12),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              const Spacer(),
              IconButton(
                tooltip: 'Expand editor',
                onPressed: onExpandEditor,
                icon: const Icon(Icons.open_in_full_rounded),
              ),
            ],
          ),
          if (editingMessageId != null)
            Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(12),
                color: Theme.of(
                  context,
                ).colorScheme.secondaryContainer.withValues(alpha: 0.35),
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
          TextField(
            controller: inputController,
            focusNode: inputFocusNode,
            minLines: compactMode ? 2 : 3,
            maxLines: compactMode ? 5 : 8,
            decoration: const InputDecoration(
              hintText: 'Write your message...',
            ),
            onSubmitted: (_) => onActionPressed(),
          ),
          if (attachments.isNotEmpty) ...[
            const SizedBox(height: 8),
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
          ],
          const SizedBox(height: 8),
          Row(
            children: [
              IconButton(
                tooltip: 'Add attachment',
                onPressed: sending ? null : onPickAttachments,
                icon: const Icon(Icons.add_rounded),
              ),
              IconButton(
                tooltip: 'Learn',
                onPressed: sending || onOpenLearn == null ? null : onOpenLearn,
                icon: const Icon(Icons.school_rounded),
              ),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: sending ? null : onModelMenuTap,
                  icon: const Icon(Icons.tune_rounded, size: 18),
                  label: Text(
                    selected.displayName,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
              const SizedBox(width: 6),
              IconButton(
                tooltip: 'Voice mode',
                onPressed: sending ? null : onOpenVoiceMode,
                icon: const Icon(Icons.graphic_eq_rounded),
              ),
              const SizedBox(width: 4),
              _ActionButton(state: actionState, onPressed: onActionPressed),
            ],
          ),
          if (selectedModelId == 'ultra-3') ...[
            const SizedBox(height: 8),
            DropdownButtonFormField<String>(
              key: ValueKey('ultra-power-$selectedUltraPower'),
              initialValue: selectedUltraPower,
              decoration: const InputDecoration(labelText: 'Ultra power'),
              items: ultraPowerOptions
                  .map(
                    (power) =>
                        DropdownMenuItem(value: power, child: Text(power)),
                  )
                  .toList(growable: false),
              onChanged: sending
                  ? null
                  : (value) {
                      if (value != null) {
                        onUltraPowerChanged(value);
                      }
                    },
            ),
          ],
        ],
      ),
    );
  }
}

class _ActionButton extends StatelessWidget {
  const _ActionButton({required this.state, required this.onPressed});

  final PromptActionState state;
  final Future<void> Function() onPressed;

  @override
  Widget build(BuildContext context) {
    IconData icon;
    switch (state) {
      case PromptActionState.mic:
        icon = Icons.mic_rounded;
        break;
      case PromptActionState.send:
        icon = Icons.send_rounded;
        break;
      case PromptActionState.stop:
        icon = Icons.stop_rounded;
        break;
    }

    return IconButton.filled(
      onPressed: () {
        onPressed();
      },
      icon: Icon(icon),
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
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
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

enum _AttachmentMenuAction { camera, gallery, files, toggleImageMode, addLink }
