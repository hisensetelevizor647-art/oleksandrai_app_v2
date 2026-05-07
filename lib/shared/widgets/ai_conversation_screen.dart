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
import '../../shared/models/chat_thread.dart';
import '../../shared/models/image_history_record.dart';
import '../../shared/providers/app_bootstrap_provider.dart';
import '../../shared/providers/message_store_provider.dart';
import '../../shared/providers/chat_timeline_provider.dart';
import '../../shared/providers/chat_threads_provider.dart';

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
  bool compareModeEnabled = false;
  String compareModelId = 'fast-3';
  String _lastTimelineThreadIdsKey = '';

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
    final type = (payload['type'] ?? '').toString();
    if (type == 'open_chat_thread') {
      final threadId = (payload['threadId'] ?? '').toString().trim();
      if (threadId.isNotEmpty) {
        await ref.read(chatThreadsProvider.notifier).activateThread(threadId);
      }
      await service.clearPendingIntentPayload();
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
    final threadsState =
        ref.watch(chatThreadsProvider).value ?? ChatThreadsState.empty;
    final timelineState =
        ref.watch(chatTimelineProvider).value ?? ChatTimelineState.empty;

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
    final compareCandidates = modelProfiles
        .where((profile) => profile.id != safeModelId)
        .toList(growable: false);
    final safeCompareModelId =
        compareCandidates.any((profile) => profile.id == compareModelId)
        ? compareModelId
        : (compareCandidates.isEmpty
              ? safeModelId
              : compareCandidates.first.id);
    final compareProfileLabel = modelProfiles
        .firstWhere(
          (profile) => profile.id == safeCompareModelId,
          orElse: () => modelProfiles.first,
        )
        .displayName;
    final safeUltraPower = ultraPowers.contains(selectedUltraPower)
        ? selectedUltraPower
        : ultraPowers.first;

    final persistentMessages = messagesAsync.value ?? const <AppMessage>[];
    final activeMessages = _isTemporarySession(sessionMode)
        ? temporaryMessages
        : persistentMessages;
    final activeThreadId = threadsState.activeThreadId;
    _syncTimelineThreadIds(threadsState.threads);
    final requestPointIds = activeThreadId.isEmpty
        ? const <String>[]
        : timelineState.requestIdsForThread(activeThreadId);
    final snapshotPointIds = activeThreadId.isEmpty
        ? const <String>[]
        : timelineState.snapshotIdsForThread(activeThreadId);
    final currentResumePointId = activeThreadId.isEmpty
        ? null
        : timelineState.currentResumeForThread(activeThreadId);
    final currentSnapshotPointId = activeThreadId.isEmpty
        ? null
        : timelineState.currentSnapshotForThread(activeThreadId);
    final jumpPointId = currentSnapshotPointId ?? currentResumePointId;

    final actionState = _resolveActionState();

    return Column(
      children: [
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

              return Stack(
                children: [
                  ListView.builder(
                    controller: scrollController,
                    padding: EdgeInsets.all(compactMode ? 12 : 16),
                    itemCount: activeMessages.length,
                    itemBuilder: (context, index) {
                      final message = activeMessages[index];
                      final isUser = message.role == 'user';
                      final isRegenerating =
                          regeneratingAssistantId == message.id && sending;
                      final showTimelineControl =
                          isUser &&
                          !_isTemporarySession(sessionMode) &&
                          activeThreadId.isNotEmpty;
                      final isTimelinePoint = requestPointIds.contains(
                        message.id,
                      );
                      final isCurrentResume =
                          currentResumePointId == message.id;
                      final showSnapshotControl =
                          !isUser &&
                          !_isTemporarySession(sessionMode) &&
                          activeThreadId.isNotEmpty;
                      final isSnapshotPoint = snapshotPointIds.contains(
                        message.id,
                      );
                      final isCurrentSnapshot =
                          currentSnapshotPointId == message.id;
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
                        showResumeControl: showTimelineControl,
                        isResumePoint: isTimelinePoint,
                        isCurrentResumePoint: isCurrentResume,
                        onResumePointTap: showTimelineControl
                            ? () => _setResumePoint(
                                threadId: activeThreadId,
                                messageId: message.id,
                              )
                            : null,
                        showSnapshotControl: showSnapshotControl,
                        isSnapshotPoint: isSnapshotPoint,
                        isCurrentSnapshotPoint: isCurrentSnapshot,
                        onSnapshotPointTap: showSnapshotControl
                            ? () => _setSnapshotPoint(
                                threadId: activeThreadId,
                                messageId: message.id,
                              )
                            : null,
                      );
                    },
                  ),
                  if (jumpPointId != null)
                    Positioned(
                      right: 12,
                      bottom: 10,
                      child: FloatingActionButton.small(
                        heroTag: 'resume-point-jump-${widget.title}',
                        onPressed: () => _jumpToMessage(
                          messageId: jumpPointId,
                          inMessages: activeMessages,
                        ),
                        child: Icon(
                          currentSnapshotPointId != null
                              ? Icons.auto_awesome_rounded
                              : Icons.vertical_align_center_rounded,
                        ),
                      ),
                    ),
                ],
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
                borderRadius: BorderRadius.circular(8),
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
        if (compareModeEnabled && !imageModeEnabled)
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(8),
                color: Theme.of(
                  context,
                ).colorScheme.primaryContainer.withValues(alpha: 0.45),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      'Compare mode: $safeModelId vs $compareProfileLabel',
                    ),
                  ),
                  TextButton(
                    onPressed: () {
                      setState(() => compareModeEnabled = false);
                    },
                    child: const Text('Close'),
                  ),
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
                borderRadius: BorderRadius.circular(8),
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
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.surfaceContainerLowest,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(
                color: Theme.of(context).colorScheme.outlineVariant,
              ),
            ),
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
              compareModeEnabled: compareModeEnabled,
              onToggleCompareMode: _toggleCompareMode,
              templates: templates,
              onTemplateTap: _applyTemplate,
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
  }

  void _syncTimelineThreadIds(List<ChatThread> threads) {
    final key = threads.map((thread) => thread.id).join('|');
    if (key == _lastTimelineThreadIdsKey) {
      return;
    }
    _lastTimelineThreadIdsKey = key;
    Future<void>.microtask(() async {
      await ref.read(chatTimelineProvider.notifier).pruneThreads(threads);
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

  Future<void> _setResumePoint({
    required String threadId,
    required String messageId,
  }) async {
    await ref
        .read(chatTimelineProvider.notifier)
        .setResumePoint(threadId: threadId, messageId: messageId);
    if (!mounted) {
      return;
    }
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('Resume point updated')));
  }

  Future<void> _setSnapshotPoint({
    required String threadId,
    required String messageId,
  }) async {
    await ref
        .read(chatTimelineProvider.notifier)
        .registerAssistantSnapshot(threadId: threadId, messageId: messageId);
    if (!mounted) {
      return;
    }
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('Snapshot point updated')));
  }

  Future<void> _jumpToMessage({
    required String messageId,
    required List<AppMessage> inMessages,
  }) async {
    final index = inMessages.indexWhere((message) => message.id == messageId);
    if (index == -1 || !scrollController.hasClients) {
      return;
    }
    final estimatedOffset = (index * 230.0).clamp(
      0.0,
      scrollController.position.maxScrollExtent,
    );
    await scrollController.animateTo(
      estimatedOffset,
      duration: const Duration(milliseconds: 240),
      curve: Curves.easeOutCubic,
    );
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

  void _applyTemplate(String template) {
    inputController.text = template;
    inputController.selection = TextSelection.collapsed(
      offset: inputController.text.length,
    );
    inputFocusNode.requestFocus();
  }

  Future<void> _toggleCompareMode() async {
    if (sending) {
      return;
    }
    if (compareModeEnabled) {
      setState(() => compareModeEnabled = false);
      return;
    }

    final selectedModel = ref.read(selectedModelProvider);
    final profiles = ref
        .read(modelProfilesProvider)
        .where((profile) => profile.id != selectedModel)
        .toList(growable: false);
    if (profiles.isEmpty) {
      return;
    }

    final picked = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (context) {
        return SafeArea(
          child: ListView(
            shrinkWrap: true,
            children: [
              const ListTile(title: Text('Choose compare model')),
              ...profiles.map(
                (profile) => ListTile(
                  title: Text(profile.displayName),
                  subtitle: Text(profile.id),
                  onTap: () => Navigator.of(context).pop(profile.id),
                ),
              ),
            ],
          ),
        );
      },
    );
    if (picked == null || picked.trim().isEmpty) {
      return;
    }
    setState(() {
      compareModeEnabled = true;
      compareModelId = picked.trim();
    });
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
    final activeThreadId =
        ref.read(chatThreadsProvider).value?.activeThreadId ?? '';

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
      if (!_isTemporarySession(sessionMode) && activeThreadId.isNotEmpty) {
        await ref
            .read(chatTimelineProvider.notifier)
            .registerRequest(
              threadId: activeThreadId,
              messageId: userMessage.id,
            );
      }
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
      } else if (compareModeEnabled) {
        final compareProfile = _resolveCompareProfile(
          profiles: profiles,
          primaryProfile: profile,
        );
        String primaryOutput = '';
        String compareOutput = '';

        void pushCompareView({required bool comparePending}) {
          streamed = _buildCompareResponse(
            primaryProfile: profile,
            compareProfile: compareProfile,
            primaryOutput: primaryOutput,
            compareOutput: compareOutput,
            comparePending: comparePending,
          );
          unawaited(patchAssistantContent(streamed));
        }

        final primaryResponse = await aiClient.sendChat(
          history: history,
          prompt: mergedPrompt,
          profile: profile,
          ultraPowerLevel: ultraPowerLevel,
          systemPrompt: widget.systemPrompt,
          imageBase64: firstImage?.bytesBase64,
          cancelToken: cancelToken,
          onChunk: (chunk) {
            primaryOutput += chunk;
            pushCompareView(comparePending: true);
          },
        );
        if (primaryOutput.isEmpty) {
          primaryOutput = primaryResponse;
        }
        pushCompareView(comparePending: true);

        final compareResponse = await aiClient.sendChat(
          history: history,
          prompt: mergedPrompt,
          profile: compareProfile,
          ultraPowerLevel: ultraPowerLevel,
          systemPrompt: widget.systemPrompt,
          imageBase64: firstImage?.bytesBase64,
          cancelToken: cancelToken,
          onChunk: (chunk) {
            compareOutput += chunk;
            pushCompareView(comparePending: true);
          },
        );
        if (compareOutput.isEmpty) {
          compareOutput = compareResponse;
        }

        streamed = _buildCompareResponse(
          primaryProfile: profile,
          compareProfile: compareProfile,
          primaryOutput: primaryOutput,
          compareOutput: compareOutput,
          comparePending: false,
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
      if (!_isTemporarySession(sessionMode) && activeThreadId.isNotEmpty) {
        await _maybeRegisterAutoSnapshot(
          threadId: activeThreadId,
          messageId: assistantId,
          content: streamed,
        );
      }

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

  Future<void> _maybeRegisterAutoSnapshot({
    required String threadId,
    required String messageId,
    required String content,
  }) async {
    final normalized = content.trim();
    if (!_shouldCaptureTimelineSnapshot(normalized)) {
      return;
    }
    await ref
        .read(chatTimelineProvider.notifier)
        .registerAssistantSnapshot(threadId: threadId, messageId: messageId);
  }

  bool _shouldCaptureTimelineSnapshot(String content) {
    if (content.isEmpty) {
      return false;
    }
    if (content.startsWith('Request failed:')) {
      return false;
    }
    if (compareModeEnabled) {
      return true;
    }
    final hasMultipleParagraphs = '\n'.allMatches(content).length >= 3;
    final hasListOrCode =
        content.contains('```') ||
        content.contains('* ') ||
        content.contains('- ') ||
        content.contains('1. ');
    final longAnswer = content.length >= 260;
    final imageLike =
        content.startsWith('http://') || content.startsWith('https://');
    return hasMultipleParagraphs || hasListOrCode || longAnswer || imageLike;
  }

  AiModelProfile _resolveCompareProfile({
    required List<AiModelProfile> profiles,
    required AiModelProfile primaryProfile,
  }) {
    for (final profile in profiles) {
      if (profile.id == compareModelId && profile.id != primaryProfile.id) {
        return profile;
      }
    }
    for (final profile in profiles) {
      if (profile.id != primaryProfile.id) {
        return profile;
      }
    }
    return primaryProfile;
  }

  String _buildCompareResponse({
    required AiModelProfile primaryProfile,
    required AiModelProfile compareProfile,
    required String primaryOutput,
    required String compareOutput,
    required bool comparePending,
  }) {
    final first = primaryOutput.trim().isEmpty
        ? '[waiting]'
        : primaryOutput.trim();
    final second = compareOutput.trim().isEmpty
        ? (comparePending ? '[thinking...]' : '[waiting]')
        : compareOutput.trim();
    final diffSummary = _buildCompareDiffSummary(
      primaryOutput: primaryOutput,
      compareOutput: compareOutput,
      comparePending: comparePending,
    );
    return 'Compare mode\n\n'
        '$diffSummary\n\n'
        'Model A (${primaryProfile.id})\n$first\n\n'
        '------------------------------\n\n'
        'Model B (${compareProfile.id})\n$second';
  }

  String _buildCompareDiffSummary({
    required String primaryOutput,
    required String compareOutput,
    required bool comparePending,
  }) {
    final a = _normalizeForDiff(primaryOutput);
    final b = _normalizeForDiff(compareOutput);
    if (a.isEmpty && b.isEmpty) {
      return 'Diff summary\nWaiting for both model answers...';
    }
    if (b.isEmpty && comparePending) {
      return 'Diff summary\nModel A answered. Model B is still generating...';
    }
    if (a.isEmpty || b.isEmpty) {
      return 'Diff summary\nNot enough data for diff yet.';
    }

    final aLines = _compactLines(a);
    final bLines = _compactLines(b);
    final aSet = aLines.map((line) => line.toLowerCase()).toSet();
    final bSet = bLines.map((line) => line.toLowerCase()).toSet();

    final common = <String>[];
    for (final line in aLines) {
      if (bSet.contains(line.toLowerCase())) {
        common.add(line);
      }
      if (common.length >= 3) {
        break;
      }
    }

    final onlyA = <String>[];
    for (final line in aLines) {
      if (!bSet.contains(line.toLowerCase())) {
        onlyA.add(line);
      }
      if (onlyA.length >= 3) {
        break;
      }
    }

    final onlyB = <String>[];
    for (final line in bLines) {
      if (!aSet.contains(line.toLowerCase())) {
        onlyB.add(line);
      }
      if (onlyB.length >= 3) {
        break;
      }
    }

    final similarity = _tokenSimilarityPercent(a, b);
    final buffer = StringBuffer('Diff summary\n');
    buffer.writeln('Similarity: $similarity%');
    if (common.isNotEmpty) {
      buffer.writeln('Common: ${common.join(' | ')}');
    }
    if (onlyA.isNotEmpty) {
      buffer.writeln('Only A: ${onlyA.join(' | ')}');
    }
    if (onlyB.isNotEmpty) {
      buffer.writeln('Only B: ${onlyB.join(' | ')}');
    }
    return buffer.toString().trimRight();
  }

  String _normalizeForDiff(String input) {
    final lines = input.replaceAll('\r\n', '\n').split('\n');
    final cleaned = lines
        .map((line) => line.replaceAll(RegExp(r'\s+'), ' ').trim())
        .where((line) => line.isNotEmpty)
        .toList(growable: false);
    return cleaned.join('\n').trim();
  }

  List<String> _compactLines(String input) {
    final raw = input.replaceAll('\r\n', '\n').split('\n');
    final lines = <String>[];
    for (final line in raw) {
      final clean = line.trim();
      if (clean.isEmpty) {
        continue;
      }
      final normalized = clean.replaceAll(RegExp(r'\s+'), ' ');
      if (normalized.length < 5) {
        continue;
      }
      if (lines.contains(normalized)) {
        continue;
      }
      lines.add(normalized);
    }
    return lines;
  }

  int _tokenSimilarityPercent(String a, String b) {
    final aTokens = a
        .toLowerCase()
        .split(RegExp(r'[^a-z0-9а-яіїєґ]+'))
        .where((token) => token.isNotEmpty)
        .toSet();
    final bTokens = b
        .toLowerCase()
        .split(RegExp(r'[^a-z0-9а-яіїєґ]+'))
        .where((token) => token.isNotEmpty)
        .toSet();
    if (aTokens.isEmpty || bTokens.isEmpty) {
      return 0;
    }
    final intersection = aTokens.intersection(bTokens).length;
    final union = aTokens.union(bTokens).length;
    if (union == 0) {
      return 0;
    }
    return ((intersection / union) * 100).round();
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
    required this.compareModeEnabled,
    required this.onToggleCompareMode,
    required this.templates,
    required this.onTemplateTap,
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
  final bool compareModeEnabled;
  final Future<void> Function() onToggleCompareMode;
  final List<String> templates;
  final void Function(String template) onTemplateTap;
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
    final width = MediaQuery.sizeOf(context).width;
    final isPhone = width < 740;
    final hasDraft = inputController.text.trim().isNotEmpty;
    final showTwoRows =
        !isPhone ||
        sending ||
        hasDraft ||
        attachments.isNotEmpty ||
        editingMessageId != null ||
        imageModeEnabled;

    final powerLabel = selectedUltraPower.isEmpty
        ? 'Ultra'
        : '${selectedUltraPower[0].toUpperCase()}${selectedUltraPower.substring(1)}';

    return Padding(
      padding: EdgeInsets.fromLTRB(14, 10, 14, compactMode ? 10 : 12),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (showTwoRows)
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
                borderRadius: BorderRadius.circular(8),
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
          if (templates.isNotEmpty && showTwoRows) ...[
            SizedBox(
              height: compactMode ? 38 : 44,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: templates.length,
                separatorBuilder: (_, _) => const SizedBox(width: 8),
                itemBuilder: (context, index) {
                  final template = templates[index];
                  return ActionChip(
                    visualDensity: VisualDensity.compact,
                    label: Text(template),
                    onPressed: sending ? null : () => onTemplateTap(template),
                  );
                },
              ),
            ),
            const SizedBox(height: 8),
          ],
          AnimatedSize(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            alignment: Alignment.bottomCenter,
            child: showTwoRows
                ? Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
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
                            separatorBuilder: (_, _) =>
                                const SizedBox(width: 8),
                            itemBuilder: (context, index) {
                              final item = attachments[index];
                              return InputChip(
                                avatar: Icon(
                                  item.isImage
                                      ? Icons.image_outlined
                                      : Icons.attach_file_rounded,
                                ),
                                label: Text(
                                  item.name,
                                  overflow: TextOverflow.ellipsis,
                                ),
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
                            onPressed: sending || onOpenLearn == null
                                ? null
                                : onOpenLearn,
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
                          IconButton(
                            tooltip: compareModeEnabled
                                ? 'Disable compare mode'
                                : 'Enable compare mode',
                            onPressed: sending ? null : onToggleCompareMode,
                            icon: Icon(
                              Icons.compare_arrows_rounded,
                              color: compareModeEnabled
                                  ? Theme.of(context).colorScheme.primary
                                  : null,
                            ),
                          ),
                          const SizedBox(width: 6),
                          IconButton(
                            tooltip: 'Voice mode',
                            onPressed: sending ? null : onOpenVoiceMode,
                            icon: const Icon(Icons.graphic_eq_rounded),
                          ),
                          const SizedBox(width: 4),
                          _ActionButton(
                            state: actionState,
                            onPressed: onActionPressed,
                          ),
                        ],
                      ),
                      if (selectedModelId == 'ultra-3') ...[
                        const SizedBox(height: 8),
                        DropdownButtonFormField<String>(
                          key: ValueKey('ultra-power-$selectedUltraPower'),
                          initialValue: selectedUltraPower,
                          decoration: const InputDecoration(
                            labelText: 'Ultra power',
                          ),
                          items: ultraPowerOptions
                              .map(
                                (power) => DropdownMenuItem(
                                  value: power,
                                  child: Text(power),
                                ),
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
                  )
                : Row(
                    children: [
                      IconButton(
                        tooltip: 'Add attachment',
                        onPressed: sending ? null : onPickAttachments,
                        icon: const Icon(Icons.add_rounded),
                      ),
                      Expanded(
                        child: TextField(
                          controller: inputController,
                          focusNode: inputFocusNode,
                          minLines: 1,
                          maxLines: 1,
                          decoration: const InputDecoration(
                            hintText: 'Write your message...',
                            isDense: true,
                            contentPadding: EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 11,
                            ),
                          ),
                          onSubmitted: (_) => onActionPressed(),
                        ),
                      ),
                      if (selectedModelId == 'ultra-3')
                        Padding(
                          padding: const EdgeInsets.only(left: 6),
                          child: PopupMenuButton<String>(
                            enabled: !sending,
                            initialValue: selectedUltraPower,
                            tooltip: 'Ultra power',
                            onSelected: onUltraPowerChanged,
                            itemBuilder: (context) => ultraPowerOptions
                                .map(
                                  (power) => PopupMenuItem<String>(
                                    value: power,
                                    child: Text(power),
                                  ),
                                )
                                .toList(growable: false),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 8,
                              ),
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                  color: Theme.of(
                                    context,
                                  ).colorScheme.outlineVariant,
                                ),
                              ),
                              child: Text(
                                powerLabel,
                                style: Theme.of(context).textTheme.labelMedium,
                              ),
                            ),
                          ),
                        ),
                      IconButton(
                        tooltip: 'Voice mode',
                        onPressed: sending ? null : onOpenVoiceMode,
                        icon: const Icon(Icons.graphic_eq_rounded),
                      ),
                      _ActionButton(
                        state: actionState,
                        onPressed: onActionPressed,
                      ),
                    ],
                  ),
          ),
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
    this.showResumeControl = false,
    this.isResumePoint = false,
    this.isCurrentResumePoint = false,
    this.onResumePointTap,
    this.showSnapshotControl = false,
    this.isSnapshotPoint = false,
    this.isCurrentSnapshotPoint = false,
    this.onSnapshotPointTap,
    this.onEdit,
    this.onRegenerate,
  });

  final AppMessage message;
  final bool isUser;
  final bool compactMode;
  final bool assistantMode;
  final bool isBusy;
  final Function() onCopy;
  final bool showResumeControl;
  final bool isResumePoint;
  final bool isCurrentResumePoint;
  final void Function()? onResumePointTap;
  final bool showSnapshotControl;
  final bool isSnapshotPoint;
  final bool isCurrentSnapshotPoint;
  final void Function()? onSnapshotPointTap;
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
                    if (showResumeControl)
                      IconButton(
                        tooltip: isCurrentResumePoint
                            ? 'Current resume point'
                            : 'Set resume point',
                        visualDensity: VisualDensity.compact,
                        onPressed: onResumePointTap,
                        icon: Icon(
                          isCurrentResumePoint
                              ? Icons.bookmark_rounded
                              : (isResumePoint
                                    ? Icons.bookmark_border_rounded
                                    : Icons.bookmark_add_outlined),
                          size: 18,
                        ),
                      ),
                    if (showSnapshotControl)
                      IconButton(
                        tooltip: isCurrentSnapshotPoint
                            ? 'Current snapshot'
                            : (isSnapshotPoint
                                  ? 'Use snapshot point'
                                  : 'Save snapshot point'),
                        visualDensity: VisualDensity.compact,
                        onPressed: onSnapshotPointTap,
                        icon: Icon(
                          isCurrentSnapshotPoint
                              ? Icons.auto_awesome_rounded
                              : (isSnapshotPoint
                                    ? Icons.auto_awesome_outlined
                                    : Icons.auto_fix_high_outlined),
                          size: 18,
                        ),
                      ),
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
