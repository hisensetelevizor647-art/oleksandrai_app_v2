import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:camera/camera.dart';
import 'package:dio/dio.dart';
import 'package:flutter/cupertino.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:speech_to_text/speech_to_text.dart';
import 'package:uuid/uuid.dart';

import '../../core/connectors/mcp_connector_health.dart';
import '../../core/connectors/mcp_connectors.dart';
import '../../core/constants/web_storage_keys.dart';
import '../../core/enums/app_mode.dart';
import '../../core/enums/chat_session_mode.dart';
import '../../core/enums/prompt_action_state.dart';
import '../../core/localization/app_strings.dart';
import '../../core/models/ai_model_profile.dart';
import '../../core/prompts/company_prompts.dart';
import '../../core/services/url_content_fetcher.dart';
import '../../core/utils/external_link_launcher.dart';
import '../../shared/models/app_message.dart';
import '../../shared/models/chat_thread.dart';
import '../../shared/models/image_history_record.dart';
import '../../shared/providers/app_bootstrap_provider.dart';
import '../../shared/providers/message_store_provider.dart';
import '../../shared/providers/chat_timeline_provider.dart';
import '../../shared/providers/chat_threads_provider.dart';
import 'chat_extension_sheets.dart';
import 'model_picker_sheet.dart';
import 'neural_spark_icon.dart';
import 'oa_icons.dart';
import 'rich_markdown_text.dart';
import 'unified_prompt_bar.dart';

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
    this.customGreeting,
  });

  final String title;
  final AsyncNotifierProvider<MessageStoreController, List<AppMessage>>
  storeProvider;
  final String? systemPrompt;
  final String? emptyHint;
  final bool enableTemporaryChat;
  final bool enableLearnShortcut;
  final bool allowImageGenerationInChat;
  final String? customGreeting;

  @override
  ConsumerState<AiConversationScreen> createState() =>
      _AiConversationScreenState();
}

const Map<String, List<String>> _autoRouteConnectorKeywords =
    <String, List<String>>{
      'github_copilot': <String>[
        'github',
        'repo',
        'repository',
        'pull request',
        'pr review',
        'commit',
      ],
      'figma': <String>['figma', 'design system', 'ui kit', 'component'],
      'canva': <String>['canva', 'poster', 'banner', 'social post'],
      'notion': <String>['notion', 'workspace note', 'database page', 'wiki'],
      'linear': <String>['linear', 'issue', 'sprint', 'roadmap'],
      'atlassian': <String>['jira', 'confluence', 'atlassian', 'ticket'],
      'slack': <String>['slack', 'channel', 'teammate'],
      'zoom': <String>['zoom', 'meeting recap', 'recording'],
      'shopify': <String>['shopify', 'storefront', 'ecommerce', 'product sku'],
      'supabase': <String>['supabase', 'postgres', 'database schema', 'sql'],
      'vercel': <String>['vercel', 'deployment', 'preview deploy'],
      'cloudflare': <String>['cloudflare', 'workers', 'dns', 'cdn'],
    };

class _InlineConnectorBrandIcon extends StatelessWidget {
  const _InlineConnectorBrandIcon({
    required this.connector,
    required this.selected,
  });

  final McpConnectorDefinition connector;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    if (selected) {
      return const Icon(CupertinoIcons.checkmark_circle_fill);
    }

    final asset = connector.brandAsset;
    if (asset == null) {
      return Icon(connector.icon);
    }

    return SizedBox(
      width: 26,
      height: 26,
      child: Center(
        child: SvgPicture.asset(
          asset,
          width: 21,
          height: 21,
          fit: BoxFit.contain,
        ),
      ),
    );
  }
}

class _AutoRouteDecision {
  const _AutoRouteDecision({
    required this.modelId,
    required this.imageMode,
    required this.connectorId,
    required this.reason,
  });

  final String modelId;
  final String imageMode;
  final String? connectorId;
  final String reason;
}

class _AiConversationScreenState extends ConsumerState<AiConversationScreen> {
  static const String _privacyPolicyVersion = 'oa_privacy_policy_v2_2026_05';

  final inputController = TextEditingController();
  final inputFocusNode = FocusNode();
  final scrollController = ScrollController();
  final imagePicker = ImagePicker();
  final speech = SpeechToText();
  final uuid = const Uuid();
  AppLifecycleListener? appLifecycleListener;

  bool sending = false;
  bool imageModeEnabled = false;
  bool searchModeEnabled = false;
  String? editingMessageId;
  String? regeneratingAssistantId;
  List<_PickedAttachment> attachments = const [];
  List<PromptLinkAttachment> linkAttachments = const [];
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
  bool compareModeEnabled = false;
  String compareModelId = 'fast-3';
  bool inlineMicListening = false;
  int inlineMicSeconds = 0;
  Timer? inlineMicTimer;
  String inlineMicBaseInput = '';
  bool voicePanelOpen = false;
  bool voiceCameraLive = false;
  bool voiceScreenLive = false;
  bool notificationPermissionGranted = false;
  bool refiningPrompt = false;
  String _lastTimelineThreadIdsKey = '';
  String? autoRouteSummary;
  int observedCompareRequestCounter = 0;
  int observedTimelineJumpRequestCounter = 0;
  int observedVoicePanelRequestCounter = 0;
  int observedScreenshotRequestCounter = 0;

  late final int _sessionGreetingIndex;

  @override
  void initState() {
    super.initState();
    _sessionGreetingIndex = DateTime.now().millisecondsSinceEpoch;
    appLifecycleListener = AppLifecycleListener(
      onResume: _consumePendingAssistantIntent,
    );
    _loadTemplates();
    inputController.addListener(_onInputChanged);
    _consumePendingAssistantIntent();
  }

  @override
  void dispose() {
    appLifecycleListener?.dispose();
    inputController.removeListener(_onInputChanged);
    activeCancelToken?.cancel('dispose');
    thinkingTimer?.cancel();
    inlineMicTimer?.cancel();
    speech.stop();
    unawaited(_clearLiveStatus());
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
    final compactMode = ref.watch(compactModeProvider);
    final assistantMode = ref.watch(assistantModeProvider);
    final appLanguage = ref.watch(appLanguageProvider);
    final activeConnector = findMcpConnectorById(
      ref.watch(activeMcpConnectorIdProvider),
    );
    final threadsState =
        ref.watch(chatThreadsProvider).value ?? ChatThreadsState.empty;
    final timelineState =
        ref.watch(chatTimelineProvider).value ?? ChatTimelineState.empty;
    final authUser = ref.watch(authUserProvider);
    final isMobile = MediaQuery.sizeOf(context).width < 740;
    final greetingName =
        _firstDisplayName(authUser?.displayName) ??
        authUser?.initial ??
        'friend';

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

    final temporaryMessages = ref.watch(temporaryMessagesProvider);
    final persistentMessages = messagesAsync.value ?? const <AppMessage>[];
    final activeMessages = _isTemporarySession(sessionMode)
        ? temporaryMessages
        : persistentMessages;
    final activeThreadId = threadsState.activeThreadId;
    final activeThread = threadsState.threads.cast<ChatThread?>().firstWhere(
      (thread) => thread?.id == activeThreadId,
      orElse: () => null,
    );
    final hasActiveThreadContent =
        activeThreadId.isNotEmpty &&
        ((activeThread?.preview.trim().isNotEmpty ?? false) ||
            persistentMessages.isNotEmpty);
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
    final compareRequestCounter = ref.watch(chatCompareRequestCounterProvider);
    final timelineJumpRequestCounter = ref.watch(
      chatTimelineJumpRequestCounterProvider,
    );
    if (widget.enableTemporaryChat &&
        compareRequestCounter != observedCompareRequestCounter) {
      observedCompareRequestCounter = compareRequestCounter;
      if (compareRequestCounter > 0) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) {
            unawaited(_openCompareModelPicker());
          }
        });
      }
    }
    if (widget.enableTemporaryChat &&
        timelineJumpRequestCounter != observedTimelineJumpRequestCounter) {
      observedTimelineJumpRequestCounter = timelineJumpRequestCounter;
      if (timelineJumpRequestCounter > 0) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) {
            return;
          }
          if (jumpPointId == null) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('No saved chat point yet.')),
            );
            return;
          }
          unawaited(
            _jumpToMessage(messageId: jumpPointId, inMessages: activeMessages),
          );
        });
      }
    }
    final voicePanelRequestCounter = ref.watch(chatVoicePanelRequestProvider);
    if (widget.enableTemporaryChat &&
        voicePanelRequestCounter != observedVoicePanelRequestCounter) {
      observedVoicePanelRequestCounter = voicePanelRequestCounter;
      if (voicePanelRequestCounter > 0) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) {
            return;
          }
          context.push(AppMode.voice.route);
        });
      }
    }
    final screenshotRequestCounter = ref.watch(chatScreenshotRequestProvider);
    if (screenshotRequestCounter != observedScreenshotRequestCounter) {
      observedScreenshotRequestCounter = screenshotRequestCounter;
      if (screenshotRequestCounter > 0) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) {
            return;
          }
          unawaited(_toggleVoiceScreenLive());
        });
      }
    }

    final actionState = _resolveActionState();
    final navBottomInset = MediaQuery.of(context).viewPadding.bottom;
    final hasSystemNavigationArea = navBottomInset > 0;
    final isGestureNavigation = hasSystemNavigationArea && navBottomInset <= 24;
    final adaptiveSafeAreaBottomPadding = !hasSystemNavigationArea
        ? (compactMode ? 6.0 : 10.0)
        : (isGestureNavigation
              ? (compactMode ? 4.0 : 6.0)
              : (compactMode ? 2.0 : 4.0));
    final adaptiveComposerBottomPadding = isGestureNavigation
        ? (compactMode ? 8.0 : 10.0)
        : (compactMode ? 6.0 : 8.0);
    final scheme = Theme.of(context).colorScheme;
    final screenHeight = MediaQuery.sizeOf(context).height;
    final lastAssistantPreview = activeMessages.reversed
        .where((message) => message.role == 'assistant')
        .map((message) => message.content.trim())
        .firstWhere((content) => content.isNotEmpty, orElse: () => '');

    final activeProfile = AiModelProfile.byId(safeModelId, profiles: modelProfiles);
    final isTempChat = _isTemporarySession(sessionMode);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final photoGenActiveLabel = switch (appLanguage) {
      'uk' => 'Генерація фото',
      'sk' => 'Generovanie fotiek',
      _ => 'Photo Generation',
    };
    final editingLabel = switch (appLanguage) {
      'uk' => 'Редагування повідомлення',
      'sk' => 'Úprava správy',
      _ => 'Editing message',
    };
    final footerDisclaimer = switch (appLanguage) {
      'uk' => 'ШІ може помилятись. Політика конфіденційності',
      'sk' => 'AI sa môže mýliť. Ochrana súkromia',
      _ => 'AI can make mistakes. Privacy policy',
    };

    String? activeModeBadgeLabel;
    String? activeModeBadgeSvg;
    VoidCallback? onClearActiveMode;
    if (widget.allowImageGenerationInChat && imageModeEnabled) {
      activeModeBadgeLabel = photoGenActiveLabel;
      activeModeBadgeSvg = OaIcons.photoStudio;
      onClearActiveMode = () => setState(() => imageModeEnabled = false);
    } else if (searchModeEnabled) {
      activeModeBadgeLabel = 'Fast Research';
      activeModeBadgeSvg = OaIcons.fastResearch;
      onClearActiveMode = () => setState(() => searchModeEnabled = false);
    } else if (activeConnector != null) {
      activeModeBadgeLabel = activeConnector.name;
      activeModeBadgeSvg = OaIcons.connectors;
      onClearActiveMode = () => setActiveMcpConnector(ref, null);
    }

    Widget? promptTopControls;
    if (editingMessageId != null ||
        ((widget.allowImageGenerationInChat && imageModeEnabled || searchModeEnabled) &&
            activeConnector != null)) {
      promptTopControls = Wrap(
        spacing: 6,
        runSpacing: 4,
        children: [
          if (editingMessageId != null)
            _ComposerStatusPill(
              label: editingLabel,
              actionLabel: AppStrings.of('common_cancel', appLanguage),
              onAction: () {
                setState(() => editingMessageId = null);
                inputController.clear();
              },
              color: scheme.secondaryContainer.withValues(alpha: 0.45),
            ),
          if ((widget.allowImageGenerationInChat && imageModeEnabled || searchModeEnabled) &&
              activeConnector != null)
            _ComposerStatusPill(
              label: 'Connectors: ${activeConnector.name}',
              icon: CupertinoIcons.link,
              actionIcon: CupertinoIcons.xmark_circle,
              onAction: sending ? null : () => setActiveMcpConnector(ref, null),
              color: scheme.primaryContainer.withValues(alpha: 0.45),
            ),
        ],
      );
    }

    Widget? attachmentsStrip;
    if (attachments.isNotEmpty) {
      attachmentsStrip = SizedBox(
        height: 40,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          itemCount: attachments.length,
          separatorBuilder: (_, _) => const SizedBox(width: 6),
          itemBuilder: (context, index) {
            final item = attachments[index];
            return InputChip(
              avatar: OaIcons.icon(
                item.isImage ? OaIcons.gallery : OaIcons.files,
                size: 14,
                color: isTempChat || isDark ? Colors.white : scheme.onSurface,
              ),
              label: Text(
                item.name,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 12),
              ),
              onDeleted: () => _removeAttachment(index),
            );
          },
        ),
      );
    }

    Widget buildComposerSection() {
      return UnifiedPromptBar(
        controller: inputController,
        focusNode: inputFocusNode,
        hintText: AppStrings.of('composer_hint', appLanguage),
        language: appLanguage,
        isDarkPanel: isTempChat,
        isGenerating: sending,
        onSubmit: () => _handlePrimaryAction(actionState),
        onStop: () => activeCancelToken?.cancel('user_stop'),
        onPlusPressed: _showAttachmentPicker,
        onMicPressed: _toggleInlineMic,
        isMicListening: inlineMicListening,
        micTimerText: inlineMicListening
            ? _ComposerPanel._formatDuration(inlineMicSeconds)
            : null,
        onVoiceModePressed: widget.enableTemporaryChat
            ? () => context.push(AppMode.voice.route)
            : null,
        onRefinePressed: _refinePromptWithAi,
        isRefining: refiningPrompt,
        modelLabel: safeModelDisplayName(activeProfile),
        onModelTap: () => ModelPickerSheet.show(
          context,
          selectedId: safeModelId,
          profiles: modelProfiles,
          language: appLanguage,
          mode: AppMode.chat,
          onSelected: (picked) {
            if (picked.trim().isEmpty) return;
            ref.read(selectedModelProvider.notifier).state = picked;
            ref.read(parityStorageProvider).setAiMode(picked);
          },
          onThinkingLevelChanged: (level) {
            ref.read(selectedUltraPowerProvider.notifier).state = level;
            ref.read(parityStorageProvider).setUltraPowerLevel(level);
          },
        ),
        activeModeLabel: activeModeBadgeLabel,
        activeModeIconSvg: activeModeBadgeSvg,
        onClearMode: onClearActiveMode,
        topControls: promptTopControls,
        attachmentsWidget: attachmentsStrip,
        linkAttachments: linkAttachments,
        onRemoveLink: (index) {
          if (index < 0 || index >= linkAttachments.length) return;
          setState(() {
            final next = [...linkAttachments]..removeAt(index);
            linkAttachments = next;
          });
        },
        onTapLink: _showLinkPreviewDialog,
        footerNote: footerDisclaimer,
        footerOnTap: () => _showPrivacyPolicyDialog(
          requireAcceptance: false,
          appLanguage: appLanguage,
        ),
      );
    }

    Widget buildChatBody() {
      if (messagesAsync.hasError && activeMessages.isEmpty) {
        return Center(
          child: Text('Error loading messages: ${messagesAsync.error}'),
        );
      }

      final displayMessages = [...activeMessages];
      if (sending) {
        displayMessages.add(
          AppMessage(
            id: '__thinking__',
            role: 'assistant',
            content: 'Thinking... ${thinkingSeconds}s',
            timestamp: DateTime.now(),
          ),
        );
      }

      if (displayMessages.isEmpty) {
        return SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 24),
          child: _GeminiEmptyState(
            name: greetingName,
            temporary: _isTemporarySession(sessionMode),
            appLanguage: appLanguage,
            hint: widget.emptyHint,
            customGreeting: widget.customGreeting,
            templates: templates,
            onTemplateTap: _applyTemplate,
            sending: sending,
            greetingIndex: _sessionGreetingIndex,
          ),
        );
      }

      return Stack(
        children: [
          ListView.builder(
            controller: scrollController,
            padding: EdgeInsets.all(
              isMobile ? 18 : (compactMode ? 12 : 16),
            ),
            itemCount: displayMessages.length,
            itemBuilder: (context, index) {
              final message = displayMessages[index];
              final isThinkingMessage = message.id == '__thinking__';
              final isUser = message.role == 'user';
              final isRegenerating =
                  regeneratingAssistantId == message.id && sending;
              final showTimelineControl =
                  isUser &&
                  !_isTemporarySession(sessionMode) &&
                  activeThreadId.isNotEmpty;
              final isTimelinePoint = requestPointIds.contains(message.id);
              final isCurrentResume = currentResumePointId == message.id;
              final showSnapshotControl =
                  !isUser &&
                  !_isTemporarySession(sessionMode) &&
                  activeThreadId.isNotEmpty;
              final isSnapshotPoint = snapshotPointIds.contains(message.id);
              final isCurrentSnapshot = currentSnapshotPointId == message.id;
              return _MessageCard(
                message: message,
                isUser: isUser,
                appLanguage: appLanguage,
                isThinkingIndicator: isThinkingMessage,
                compactMode: compactMode,
                assistantMode: assistantMode,
                isBusy: isRegenerating,
                onCopy: () => _copyMessage(message.content),
                onDownloadImage: _downloadGeneratedImage,
                showCompareControl: !isUser && !isThinkingMessage,
                compareModeEnabled: compareModeEnabled,
                compareModelLabel: compareProfileLabel,
                onCompareTap: !isUser ? () => _openCompareModelPicker() : null,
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
          if (activeMessages.isNotEmpty)
            Positioned(
              right: 2,
              top: 0,
              bottom: 0,
              child: Center(
                child: _ConversationDotRail(
                  messages: activeMessages,
                  activeMessageId: jumpPointId,
                  onTap: () => _showConversationNavigatorSheet(
                    messages: activeMessages,
                    activeMessageId: jumpPointId,
                    appLanguage: appLanguage,
                  ),
                ),
              ),
            ),
        ],
      );
    }

    Widget buildComposerStack() {
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(height: 4),
          if (compareModeEnabled && !imageModeEnabled)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(24),
                  color: Theme.of(context)
                      .colorScheme
                      .primaryContainer
                      .withValues(alpha: 0.45),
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
          if (activeMessages.isEmpty && templates.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 6, 12, 2),
              child: SizedBox(
                height: 38,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  physics: const BouncingScrollPhysics(),
                  itemCount: templates.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 8),
                  itemBuilder: (context, index) {
                    final template = templates[index];
                    return ActionChip(
                      elevation: 0,
                      pressElevation: 1,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(20),
                        side: BorderSide(
                          color: Theme.of(context).colorScheme.outlineVariant.withValues(alpha: 0.45),
                        ),
                      ),
                      backgroundColor: Theme.of(context).colorScheme.surfaceContainerHigh.withValues(alpha: 0.65),
                      label: Text(
                        template,
                        style: TextStyle(
                          fontSize: 13,
                          color: Theme.of(context).colorScheme.onSurface,
                        ),
                      ),
                      onPressed: sending ? null : () => _applyTemplate(template),
                    );
                  },
                ),
              ),
            ),
          buildComposerSection(),
        ],
      );
    }

    final screen = Column(
      children: [
        Expanded(child: buildChatBody()),
        buildComposerStack(),
      ],
    );

    Widget buildVoiceOverlay() {
      if (!voicePanelOpen) {
        return const SizedBox.shrink();
      }
      return Positioned(
        left: 0,
        right: 0,
        bottom: 0,
        height: screenHeight * 0.5,
        child: Material(
          elevation: 10,
          color: scheme.surfaceContainerLowest,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          clipBehavior: Clip.antiAlias,
          child: _ChatVoicePanel(
            listening: inlineMicListening,
            seconds: inlineMicSeconds,
            cameraLive: voiceCameraLive,
            screenLive: voiceScreenLive,
            draftText: inputController.text.trim(),
            lastAssistantPreview: lastAssistantPreview,
            onClose: _closeVoicePanel,
            onMicTap: _toggleInlineMic,
            onCameraTap: _toggleVoiceCameraLive,
            onScreenTap: _toggleVoiceScreenLive,
            onSendTap: () => _handlePrimaryAction(_resolveActionState()),
          ),
        ),
      );
    }

    if (!isMobile) {
      return Stack(
        fit: StackFit.expand,
        children: [
          screen,
          buildVoiceOverlay(),
        ],
      );
    }

    if (assistantMode) {
      return GestureDetector(
        behavior: HitTestBehavior.translucent,
        onHorizontalDragEnd: widget.enableTemporaryChat
            ? (details) {
                final velocity = details.primaryVelocity ?? 0;
                if (velocity < -420) {
                  context.go('/widgets');
                }
              }
            : null,
        child: Stack(
          fit: StackFit.expand,
          children: [
            Positioned.fill(
              child: ColoredBox(
                color: Colors.black.withValues(alpha: 0.4),
              ),
            ),
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              height: screenHeight * 0.5,
              child: Material(
                elevation: 16,
                color: scheme.surfaceContainerLowest,
                borderRadius: const BorderRadius.vertical(top: Radius.circular(32)),
                clipBehavior: Clip.antiAlias,
                child: Column(
                  children: [
                    const SizedBox(height: 10),
                    Center(
                      child: Container(
                        width: 40,
                        height: 5,
                        decoration: BoxDecoration(
                          color: scheme.onSurfaceVariant.withValues(alpha: 0.4),
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Expanded(child: screen),
                  ],
                ),
              ),
            ),
            buildVoiceOverlay(),
          ],
        ),
      );
    }

    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onHorizontalDragEnd: widget.enableTemporaryChat
          ? (details) {
              final velocity = details.primaryVelocity ?? 0;
              if (velocity < -420) {
                context.go('/widgets');
              }
            }
          : null,
      child: Stack(
        fit: StackFit.expand,
        children: [
          Container(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  scheme.surface,
                  scheme.surface,
                  scheme.primaryContainer.withValues(alpha: .36),
                  scheme.tertiaryContainer.withValues(alpha: .24),
                ],
                stops: const [0, .54, .78, 1],
              ),
            ),
          ),
          screen,
          buildVoiceOverlay(),
        ],
      ),
    );
  }

  static String? _firstDisplayName(String? displayName) {
    final raw = (displayName ?? '').trim();
    if (raw.isEmpty) {
      return null;
    }
    final first = raw.split(RegExp(r'\s+')).first.trim();
    return first.isEmpty ? null : first;
  }

  Future<void> _closeVoicePanel() async {
    if (inlineMicListening) {
      await speech.stop();
      inlineMicTimer?.cancel();
      await _clearLiveStatus();
    }
    if (!mounted) {
      return;
    }
    setState(() {
      inlineMicListening = false;
      voicePanelOpen = false;
      voiceCameraLive = false;
      voiceScreenLive = false;
    });
  }

  void _syncSessionMode(ChatSessionMode sessionMode) {
    if (!widget.enableTemporaryChat || previousSessionMode == sessionMode) {
      return;
    }

    if (previousSessionMode == ChatSessionMode.temporary &&
        sessionMode == ChatSessionMode.persistent) {
      ref.read(temporaryMessagesProvider.notifier).state = const [];
    }
    previousSessionMode = sessionMode;
  }

  void _toggleSessionMode(ChatSessionMode currentMode) {
    final newMode = currentMode == ChatSessionMode.temporary
        ? ChatSessionMode.persistent
        : ChatSessionMode.temporary;
    final provider = ref.read(chatSessionModeProvider.notifier);
    provider.state = newMode;
  }

  void _syncResetCounter(int counter, ChatSessionMode sessionMode) {
    if (!widget.enableTemporaryChat || counter == observedResetCounter) {
      return;
    }
    observedResetCounter = counter;

    if (_isTemporarySession(sessionMode)) {
      ref.read(temporaryMessagesProvider.notifier).state = const [];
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
    if (sending || inlineMicListening) {
      return PromptActionState.stop;
    }
    final hasInput =
        inputController.text.trim().isNotEmpty || attachments.isNotEmpty;
    if (hasInput) {
      return PromptActionState.send;
    }
    return PromptActionState.mic;
  }

  bool _isTemporarySession(ChatSessionMode mode) {
    return widget.enableTemporaryChat && mode == ChatSessionMode.temporary;
  }

  Future<List<AppMessage>> _readActiveMessages(ChatSessionMode mode) async {
    if (_isTemporarySession(mode)) {
      return List<AppMessage>.from(ref.read(temporaryMessagesProvider));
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
      ref.read(temporaryMessagesProvider.notifier).state = messages;
      return;
    }
    await ref.read(widget.storeProvider.notifier).setAll(messages);
  }

  Future<void> _appendMessage(ChatSessionMode mode, AppMessage message) async {
    if (_isTemporarySession(mode)) {
      ref.read(temporaryMessagesProvider.notifier).state = [
        ...ref.read(temporaryMessagesProvider),
        message,
      ];
      return;
    }
    await ref.read(widget.storeProvider.notifier).add(message);
  }

  Future<bool> _ensureNotificationPermission() async {
    if (notificationPermissionGranted) {
      return true;
    }
    final status = await Permission.notification.request();
    notificationPermissionGranted = status.isGranted;
    return notificationPermissionGranted;
  }

  Future<void> _updateLiveStatus({
    required String mode,
    required String title,
    String? subtitle,
    bool showChronometer = false,
  }) async {
    final canNotify = await _ensureNotificationPermission();
    if (!canNotify) {
      return;
    }
    await ref
        .read(assistantIntegrationServiceProvider)
        .updateLiveStatus(
          source: 'chat_inline_mic',
          mode: mode,
          title: title,
          subtitle: subtitle,
          showChronometer: showChronometer,
        );
  }

  Future<void> _clearLiveStatus() async {
    await ref
        .read(assistantIntegrationServiceProvider)
        .clearLiveStatus(source: 'chat_inline_mic');
  }

  Future<void> _toggleInlineMic() async {
    if (inlineMicListening) {
      await speech.stop();
      inlineMicTimer?.cancel();
      if (mounted) {
        setState(() => inlineMicListening = false);
      }
      await _clearLiveStatus();
      return;
    }

    final permission = await Permission.microphone.request();
    if (!permission.isGranted) {
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Microphone permission is required.')),
      );
      return;
    }

    final available = await speech.initialize(
      onStatus: (status) {
        if (!mounted) {
          return;
        }
        if (status == 'done' || status == 'notListening') {
          inlineMicTimer?.cancel();
          setState(() => inlineMicListening = false);
          unawaited(_clearLiveStatus());
        }
      },
      onError: (_) {
        if (!mounted) {
          return;
        }
        inlineMicTimer?.cancel();
        if (inlineMicListening) {
          setState(() => inlineMicListening = false);
        }
        unawaited(_clearLiveStatus());
      },
    );
    if (!available) {
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Speech recognition is unavailable.')),
      );
      return;
    }

    if (!mounted) {
      return;
    }
    setState(() {
      inlineMicListening = true;
      inlineMicSeconds = 0;
      inlineMicBaseInput = inputController.text.trim();
    });
    await _updateLiveStatus(
      mode: 'voice_recording',
      title: 'OleksandrAi',
      subtitle: 'Listening in chat',
      showChronometer: true,
    );
    inlineMicTimer?.cancel();
    inlineMicTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted || !inlineMicListening) {
        return;
      }
      setState(() => inlineMicSeconds += 1);
    });

    speech.listen(
      localeId: 'uk_UA',
      listenOptions: SpeechListenOptions(listenMode: ListenMode.dictation),
      onResult: (result) {
        if (!mounted) {
          return;
        }
        if (result.recognizedWords.trim().isNotEmpty) {
          final recognized = result.recognizedWords.trim();
          inputController.text = inlineMicBaseInput.isEmpty
              ? recognized
              : '${inlineMicBaseInput.trim()} $recognized';
          inputController.selection = TextSelection.collapsed(
            offset: inputController.text.length,
          );
        }
        if (result.finalResult) {
          inlineMicTimer?.cancel();
          setState(() => inlineMicListening = false);
          unawaited(_clearLiveStatus());
          inputFocusNode.requestFocus();
        }
      },
      onSoundLevelChange: (_) {},
    );
  }

  Future<void> _showAttachmentPicker() async {
    if (sending) {
      return;
    }

    final lang = ref.read(appLanguageProvider);
    final hasActiveConnector =
        findMcpConnectorById(ref.read(activeMcpConnectorIdProvider)) != null;
    final action = await PromptPlusBottomSheet.show(
      context,
      language: lang,
      searchModeEnabled: searchModeEnabled,
      imageModeEnabled: imageModeEnabled,
      showPhotoGeneration: widget.allowImageGenerationInChat,
      hasActiveConnector: hasActiveConnector,
    );

    if (action == null || !mounted) {
      return;
    }

    switch (action) {
      case PromptPlusAction.camera:
        await _pickImageFromCamera();
      case PromptPlusAction.gallery:
        await _pickImageFromGallery();
      case PromptPlusAction.files:
        await _pickFile();
      case PromptPlusAction.link:
        await _promptForLink();
      case PromptPlusAction.connectors:
        await _showConnectorPickerSheet();
      case PromptPlusAction.fastResearch:
        setState(() => searchModeEnabled = !searchModeEnabled);
      case PromptPlusAction.photoGeneration:
        setState(() => imageModeEnabled = !imageModeEnabled);
      case PromptPlusAction.codeEditor:
        context.go(AppMode.code.route);
      case PromptPlusAction.deepResearch:
        context.go(AppMode.search.route);
      case PromptPlusAction.photoStudio:
        context.go(AppMode.images.route);
      case PromptPlusAction.tests:
        context.go(AppMode.test.route);
      case PromptPlusAction.learnMode:
        context.go(AppMode.learn.route);
    }
  }

  Future<void> _showConnectorPickerSheet() async {
    final activeConnector = findMcpConnectorById(
      ref.read(activeMcpConnectorIdProvider),
    );
    final tokenByConnector = await readMcpConnectorTokens(ref);
    final healthByConnector = await readMcpConnectorHealthMap(ref);
    final grouped = groupMcpConnectorsByCategory();
    const selectPrefix = 'select_connector:';
    const authPrefix = 'auth_connector:';
    const connectorOffAction = 'connector:off';

    final action = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (context) {
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ...grouped.entries.expand((entry) {
                final category = entry.key;
                final connectors = entry.value;
                return [
                  ListTile(
                    dense: true,
                    leading: Icon(category.icon, size: 18),
                    title: Text(category.label),
                  ),
                  ...connectors.map((connector) {
                    final selected = activeConnector?.id == connector.id;
                    final token = (tokenByConnector[connector.id] ?? '').trim();
                    final health = healthByConnector[connector.id];
                    final state = token.isEmpty
                        ? McpConnectorHealthState.tokenMissing
                        : (health?.state ?? McpConnectorHealthState.unknown);
                    return ListTile(
                      leading: _InlineConnectorBrandIcon(
                        connector: connector,
                        selected: selected,
                      ),
                      title: Text(connector.name),
                      subtitle: Text(
                        selected
                            ? 'Active in chat - ${state.label}'
                            : '${state.label} - ${connector.endpoint}',
                      ),
                      trailing: IconButton(
                        tooltip: 'Authorize',
                        onPressed: () => Navigator.of(
                          context,
                        ).pop('$authPrefix${connector.id}'),
                        icon: const Icon(CupertinoIcons.compass),
                      ),
                      onTap: () => Navigator.of(
                        context,
                      ).pop('$selectPrefix${connector.id}'),
                    );
                  }),
                  const Divider(height: 1),
                ];
              }),
              if (activeConnector != null)
                ListTile(
                  leading: const Icon(CupertinoIcons.xmark_circle),
                  title: Text('Stop ${activeConnector.name}'),
                  onTap: () => Navigator.of(context).pop(connectorOffAction),
                ),
              ListTile(
                leading: const Icon(CupertinoIcons.slider_horizontal_3),
                title: const Text('Open connectors page'),
                onTap: () => Navigator.of(context).pop('open_connectors_page'),
              ),
            ],
          ),
        );
      },
    );

    if (action == null || action.isEmpty) {
      return;
    }

    if (action == connectorOffAction) {
      await setActiveMcpConnector(ref, null);
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Connector disabled')));
      return;
    }

    if (action == 'open_connectors_page') {
      if (!mounted) {
        return;
      }
      context.go('/alexander');
      return;
    }

    if (action.startsWith(authPrefix)) {
      final connectorId = action.substring(authPrefix.length).trim();
      final connector = findMcpConnectorById(connectorId);
      if (connector == null) {
        return;
      }
      await _openConnectorAuthorizationWebsite(connector);
      return;
    }

    if (action.startsWith(selectPrefix)) {
      final connectorId = action.substring(selectPrefix.length).trim();
      final connector = findMcpConnectorById(connectorId);
      if (connector == null) {
        return;
      }
      final savedToken = (tokenByConnector[connector.id] ?? '').trim();
      if (savedToken.isEmpty) {
        if (!mounted) {
          return;
        }
        final openAuthNow = await showDialog<bool>(
          context: context,
          builder: (dialogContext) => AlertDialog(
            title: Text('${connector.name}: token not found'),
            content: const Text(
              'Connector token is missing. Open authorization website now?',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(dialogContext).pop(false),
                child: const Text('No'),
              ),
              FilledButton(
                onPressed: () => Navigator.of(dialogContext).pop(true),
                child: const Text('Yes'),
              ),
            ],
          ),
        );
        if (openAuthNow == true) {
          await _openConnectorAuthorizationWebsite(
            connector,
            askConfirm: false,
          );
        }
        return;
      }
      await setActiveMcpConnector(ref, connector.id);
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('${connector.name} is active for chat')),
      );
    }
  }

  Future<void> _openConnectorAuthorizationWebsite(
    McpConnectorDefinition connector, {
    bool askConfirm = true,
  }) async {
    if (askConfirm) {
      final shouldOpen = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: Text('Authorize ${connector.name}?'),
          content: Text(
            'OAuth will open inside the app through Chrome Custom Tabs.\nRedirect URI: ${connectorRedirectUri(connector.id)}',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('No'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('Yes'),
            ),
          ],
        ),
      );
      if (!mounted || shouldOpen != true) {
        return;
      }
    }
    if (!mounted) {
      return;
    }
    try {
      await openExternalLink(resolveConnectorAuthorizationUrl(connector));
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'In-app browser OAuth opened. Paste token/code in Connectors to activate.',
          ),
        ),
      );
    } catch (error) {
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Unable to open in-app browser: $error')),
      );
    }
  }

  Future<void> _openCodeStudioSheet() async {
    final sessionMode = widget.enableTemporaryChat
        ? ref.read(chatSessionModeProvider)
        : ChatSessionMode.persistent;
    final messages = await _readActiveMessages(sessionMode);
    final extracted = _extractLatestCodePayload(messages);
    if (!mounted) {
      return;
    }
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) => FractionallySizedBox(
        heightFactor: 0.93,
        child: CodeStudioSheet(
          initialCode: extracted.code,
          initialLanguage: extracted.language,
        ),
      ),
    );
  }

  Future<void> _openInteractiveTestsSheet() async {
    final initialSource = inputController.text.trim();
    if (!mounted) {
      return;
    }
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) => FractionallySizedBox(
        heightFactor: 0.93,
        child: InteractiveTestsSheet(initialSource: initialSource),
      ),
    );
  }

  ({String code, String language}) _extractLatestCodePayload(
    List<AppMessage> messages,
  ) {
    for (final message in messages.reversed) {
      if (message.role != 'assistant') {
        continue;
      }
      final content = message.content.trim();
      if (content.isEmpty) {
        continue;
      }
      final fenceMatch = RegExp(
        r'```([a-zA-Z0-9+#._-]+)?\n([\s\S]*?)```',
      ).firstMatch(content);
      if (fenceMatch != null) {
        final rawLanguage = (fenceMatch.group(1) ?? '').toLowerCase().trim();
        final code = (fenceMatch.group(2) ?? '').trim();
        return (code: code, language: _normalizeCodeLanguage(rawLanguage));
      }
      return (code: content, language: 'html');
    }
    return (code: '', language: 'html');
  }

  String _normalizeCodeLanguage(String rawLanguage) {
    if (rawLanguage.contains('python') || rawLanguage == 'py') {
      return 'python';
    }
    if (rawLanguage == 'js' ||
        rawLanguage == 'javascript' ||
        rawLanguage == 'ts' ||
        rawLanguage == 'typescript') {
      return 'javascript';
    }
    if (rawLanguage == 'cpp' ||
        rawLanguage == 'c++' ||
        rawLanguage == 'cc' ||
        rawLanguage == 'cxx') {
      return 'cpp';
    }
    if (rawLanguage.contains('html')) {
      return 'html';
    }
    return 'html';
  }

  Future<void> _promptForLink() async {
    final lang = ref.read(appLanguageProvider);
    final link = await showPromptLinkDialog(context, language: lang);
    if (link == null || link.isEmpty || !mounted) {
      return;
    }
    await _attachLink(link);
    inputFocusNode.requestFocus();
  }

  Future<void> _attachLink(String rawUrl) async {
    final normalized = UrlContentFetcher.normalizeUrl(rawUrl) ?? rawUrl.trim();
    if (normalized.isEmpty) return;
    if (linkAttachments.any((item) => item.url == normalized)) return;

    setState(() {
      linkAttachments = [
        ...linkAttachments,
        PromptLinkAttachment(url: normalized, isLoading: true),
      ];
    });

    try {
      final fetched = await ref
          .read(urlContentFetcherProvider)
          .fetch(normalized, maxChars: 8000);
      if (!mounted) return;
      setState(() {
        linkAttachments = linkAttachments
            .map(
              (item) => item.url == normalized
                  ? item.copyWith(
                      title: fetched.title,
                      content: fetched.content,
                      isLoading: false,
                      clearError: true,
                    )
                  : item,
            )
            .toList(growable: false);
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        linkAttachments = linkAttachments
            .map(
              (item) => item.url == normalized
                  ? item.copyWith(
                      isLoading: false,
                      error: e.toString(),
                    )
                  : item,
            )
            .toList(growable: false);
      });
    }
  }

  void _showLinkPreviewDialog(PromptLinkAttachment link) {
    final lang = ref.read(appLanguageProvider);
    final closeLabel = AppStrings.of('common_close', lang);
    final preview = (link.content ?? '').trim();
    showDialog<void>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        title: Row(
          children: [
            OaIcons.icon(
              OaIcons.link,
              size: 18,
              color: Theme.of(dialogCtx).colorScheme.onSurface,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                link.displayLabel,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 16),
              ),
            ),
          ],
        ),
        content: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              SelectableText(
                link.url,
                style: TextStyle(
                  fontSize: 12,
                  color: Theme.of(dialogCtx).colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 10),
              if (link.error != null)
                Text(
                  link.error!,
                  style: TextStyle(
                    fontSize: 13,
                    color: Theme.of(dialogCtx).colorScheme.error,
                  ),
                )
              else if (preview.isEmpty)
                const Text('...', style: TextStyle(fontSize: 13))
              else
                SelectableText(
                  preview.length > 1400 ? '${preview.substring(0, 1400)}…' : preview,
                  style: const TextStyle(fontSize: 13, height: 1.4),
                ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogCtx).pop(),
            child: Text(closeLabel),
          ),
        ],
      ),
    );
  }

  Future<void> _pickImageFromCamera() async {
    final mode = await _chooseCameraMode();
    if (mode == null) {
      return;
    }
    final file = mode == 'app'
        ? await _captureWithAppCamera()
        : await _pickImageFromSystemCamera();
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

  Future<XFile?> _pickImageFromSystemCamera() async {
    final status = await Permission.camera.request();
    if (!status.isGranted) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Camera permission is required.')),
        );
      }
      return null;
    }
    return imagePicker.pickImage(source: ImageSource.camera);
  }

  Future<XFile?> _captureWithAppCamera() async {
    final status = await Permission.camera.request();
    if (!status.isGranted) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Camera permission is required.')),
        );
      }
      return null;
    }
    return _openAppCameraSheet();
  }

  Future<String?> _chooseCameraMode() async {
    return showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            const ListTile(title: Text('Camera source')),
            ListTile(
              leading: const Icon(CupertinoIcons.camera),
              title: const Text('System camera'),
              onTap: () => Navigator.of(context).pop('system'),
            ),
            ListTile(
              leading: const Icon(Icons.center_focus_strong_rounded),
              title: const Text('App camera'),
              subtitle: const Text('Open camera panel inside OleksandrAi'),
              onTap: () => Navigator.of(context).pop('app'),
            ),
          ],
        ),
      ),
    );
  }

  Future<XFile?> _openAppCameraSheet() {
    return showModalBottomSheet<XFile?>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (context) => const _InlineAppCameraSheet(),
    );
  }

  Future<void> _toggleVoiceCameraLive() async {
    if (voiceCameraLive) {
      setState(() => voiceCameraLive = false);
      return;
    }
    await _pickImageFromCamera();
    if (!mounted) {
      return;
    }
    setState(() => voiceCameraLive = true);
  }

  Future<void> _toggleVoiceScreenLive() async {
    if (voiceScreenLive) {
      setState(() => voiceScreenLive = false);
      return;
    }

    try {
      final capture = await ref
          .read(assistantIntegrationServiceProvider)
          .captureScreenshotFlow();
      final captured = capture?['captured'] == true;
      final path = (capture?['path'] ?? '').toString();
      if (!captured || path.isEmpty) {
        return;
      }
      final file = File(path);
      if (!await file.exists()) {
        return;
      }
      final bytes = await file.readAsBytes();
      if (!mounted) {
        return;
      }
      setState(() {
        voiceScreenLive = true;
        attachments = [
          ...attachments,
          _PickedAttachment(
            name: 'live-screen-${DateTime.now().millisecondsSinceEpoch}.png',
            bytesBase64: base64Encode(bytes),
            isImage: true,
          ),
        ];
      });
    } catch (error) {
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Live screen failed: $error')));
    }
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
      final ext = file.extension?.toLowerCase() ?? '';
      final isImage = ext == 'png' || ext == 'jpg' || ext == 'jpeg' || ext == 'webp';
      String? textContent;
      if (!isImage) {
        try {
          textContent = utf8.decode(bytes, allowMalformed: true);
        } catch (_) {
          textContent = null;
        }
      }
      selected.add(
        _PickedAttachment(
          name: file.name,
          bytesBase64: base64Encode(bytes),
          isImage: isImage,
          textContent: textContent,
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

  Future<void> _showConversationNavigatorSheet({
    required List<AppMessage> messages,
    String? activeMessageId,
    required String appLanguage,
  }) async {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final sheetBg = isDark ? const Color(0xFF09090B) : const Color(0xFFFFFFFF);
    final cardBg = isDark ? const Color(0xFF18181B) : const Color(0xFFF4F4F5);
    final border = isDark ? const Color(0xFF27272A) : const Color(0xFFE4E4E7);
    final fg = isDark ? const Color(0xFFFAFAFA) : const Color(0xFF09090B);
    final muted = isDark ? const Color(0xFFA1A1AA) : const Color(0xFF52525B);

    final titleText = switch (appLanguage) {
      'uk' => 'Навігатор діалогу',
      'sk' => 'Navigátor konverzácie',
      _ => 'Conversation navigator',
    };
    final youLabel = switch (appLanguage) {
      'uk' => 'Ви',
      'sk' => 'Vy',
      _ => 'You',
    };

    String previewOf(String raw) {
      final cleaned = raw
          .replaceAll(RegExp(r'```[\s\S]*?```'), ' [code] ')
          .replaceAll(RegExp(r'[#*`>_~]'), '')
          .replaceAll(RegExp(r'\s+'), ' ')
          .trim();
      if (cleaned.isEmpty) return '…';
      return cleaned;
    }

    final targetId = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: sheetBg,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetCtx) => SafeArea(
        top: false,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(sheetCtx).height * 0.72,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 36,
                  height: 4,
                  margin: const EdgeInsets.only(top: 10, bottom: 10),
                  decoration: BoxDecoration(
                    color: muted.withValues(alpha: 0.35),
                    borderRadius: BorderRadius.circular(999),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 0, 12, 10),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        '$titleText (${messages.length})',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          color: fg,
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: AppStrings.of('common_close', appLanguage),
                      onPressed: () => Navigator.of(sheetCtx).pop(),
                      icon: OaIcons.icon(OaIcons.close, size: 19, color: muted),
                    ),
                  ],
                ),
              ),
              Divider(height: 1, color: border),
              Flexible(
                child: ListView.separated(
                  shrinkWrap: true,
                  padding: const EdgeInsets.fromLTRB(12, 10, 12, 14),
                  itemCount: messages.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 6),
                  itemBuilder: (ctx, index) {
                    final msg = messages[index];
                    final isUser = msg.role == 'user';
                    final isHighlighted = msg.id == activeMessageId;
                    return Material(
                      color: isHighlighted ? cardBg : Colors.transparent,
                      borderRadius: BorderRadius.circular(14),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(14),
                        onTap: () => Navigator.of(sheetCtx).pop(msg.id),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 10,
                          ),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: isHighlighted
                                  ? fg.withValues(alpha: 0.3)
                                  : border.withValues(alpha: 0.65),
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Row(
                                children: [
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 7,
                                      vertical: 2,
                                    ),
                                    decoration: BoxDecoration(
                                      color: isUser ? fg : cardBg,
                                      borderRadius: BorderRadius.circular(6),
                                      border: Border.all(
                                        color: isUser ? Colors.transparent : border,
                                      ),
                                    ),
                                    child: Text(
                                      isUser ? youLabel : 'OleksandrAi',
                                      style: TextStyle(
                                        fontSize: 10.5,
                                        fontWeight: FontWeight.w700,
                                        color: isUser
                                            ? (isDark
                                                ? const Color(0xFF09090B)
                                                : const Color(0xFFFFFFFF))
                                            : fg,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Text(
                                    '#${index + 1}',
                                    style: TextStyle(fontSize: 11, color: muted),
                                  ),
                                  const Spacer(),
                                  Text(
                                    '${msg.timestamp.hour.toString().padLeft(2, '0')}:${msg.timestamp.minute.toString().padLeft(2, '0')}',
                                    style: TextStyle(fontSize: 11, color: muted),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 5),
                              Text(
                                previewOf(msg.content),
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 13.5,
                                  height: 1.32,
                                  color: fg.withValues(alpha: isUser ? 0.96 : 0.82),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );

    if (targetId != null && mounted) {
      await _jumpToMessage(messageId: targetId, inMessages: messages);
    }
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
        context.push(AppMode.voice.route);
        break;
      case PromptActionState.send:
        final sessionMode = widget.enableTemporaryChat
            ? ref.read(chatSessionModeProvider)
            : ChatSessionMode.persistent;
        await _send(sessionMode: sessionMode);
        break;
      case PromptActionState.stop:
        if (inlineMicListening) {
          await _toggleInlineMic();
        } else {
          _cancelActiveRequest();
        }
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

  Future<void> _refinePromptWithAi() async {
    final rawText = inputController.text.trim();
    if (rawText.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Введіть текст промпта для покращення')),
      );
      return;
    }
    setState(() => refiningPrompt = true);
    try {
      final client = ref.read(aiProviderClientProvider);
      final modelId = ref.read(selectedModelProvider);
      final profiles = ref.read(modelProfilesProvider);
      final profile = profiles.firstWhere(
        (p) => p.id == modelId,
        orElse: () => profiles.first,
      );
      final response = await client.sendChat(
        history: const [],
        profile: profile,
        prompt:
            'You are an expert AI prompt engineer. Polish, refine, and improve this user prompt to make it clear, detailed, actionable, and structured for an AI model. Keep the exact same language (e.g. Ukrainian if input is Ukrainian). Output ONLY the refined prompt text with no intro, markdown quote, or extra commentary:\n\n$rawText',
      );
      final refined = response.trim();
      if (refined.isNotEmpty && mounted) {
        inputController.text = refined;
        inputController.selection = TextSelection.collapsed(
          offset: inputController.text.length,
        );
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Промпт успішно покращено за допомогою ШІ')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Не вдалося вдосконалити промпт: $e')),
        );
      }
    } finally {
      if (mounted) {
        setState(() => refiningPrompt = false);
      }
    }
  }

  Future<void> _openCompareModelPicker() async {
    if (sending) {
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
              if (compareModeEnabled)
                ListTile(
                  leading: const Icon(CupertinoIcons.xmark_circle),
                  title: const Text('Disable compare mode'),
                  onTap: () => Navigator.of(context).pop('__off__'),
                ),
              ...profiles.map(
                (profile) => ListTile(
                  leading: Icon(
                    compareModeEnabled && profile.id == compareModelId
                        ? CupertinoIcons.checkmark_circle_fill
                        : CupertinoIcons.circle,
                  ),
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
    if (picked == '__off__') {
      setState(() => compareModeEnabled = false);
      return;
    }
    setState(() {
      compareModeEnabled = true;
      compareModelId = picked.trim();
    });
  }

  _AutoRouteDecision _resolveAutoRouteDecision({
    required String prompt,
    required List<_PickedAttachment> attachments,
    required String fallbackModelId,
    required String fallbackImageMode,
    required String? currentConnectorId,
    required Set<String> availableModelIds,
    required Map<String, String> tokenByConnectorId,
  }) {
    final text = prompt.trim().toLowerCase();
    final hasImageAttachment = attachments.any((item) => item.isImage);
    var resolvedModelId = fallbackModelId;
    var resolvedImageMode = fallbackImageMode;

    final designIntent =
        text.contains('figma') ||
        text.contains('design') ||
        text.contains('ui') ||
        text.contains('prototype') ||
        text.contains('mockup');
    final deepReasoningIntent =
        text.contains('analy') ||
        text.contains('architecture') ||
        text.contains('root cause') ||
        text.contains('step by step') ||
        text.contains('reasoning');
    final quickIntent =
        text.contains('quick') ||
        text.contains('fast') ||
        text.contains('short answer') ||
        text.contains('tl;dr');
    final codingIntent =
        text.contains('code') ||
        text.contains('bug') ||
        text.contains('refactor') ||
        text.contains('stack trace') ||
        text.contains('flutter');
    final highQualityImageIntent =
        text.contains('4k') ||
        text.contains('8k') ||
        text.contains('ultra') ||
        text.contains('photoreal');

    if (designIntent && availableModelIds.contains('design-1-2')) {
      resolvedModelId = 'design-1-2';
    } else if (deepReasoningIntent &&
        availableModelIds.contains('thinking-3')) {
      resolvedModelId = 'thinking-3';
    } else if (codingIntent && availableModelIds.contains('pro-3')) {
      resolvedModelId = 'pro-3';
    } else if (quickIntent && availableModelIds.contains('fast-3')) {
      resolvedModelId = 'fast-3';
    }

    if (highQualityImageIntent) {
      resolvedImageMode = 'ultra';
    } else if (quickIntent) {
      resolvedImageMode = 'fast';
    } else if (hasImageAttachment || designIntent) {
      resolvedImageMode = 'pro';
    }

    String? resolvedConnectorId;
    for (final entry in _autoRouteConnectorKeywords.entries) {
      final connectorId = entry.key;
      final token = (tokenByConnectorId[connectorId] ?? '').trim();
      if (token.isEmpty) {
        continue;
      }
      final matched = entry.value.any((keyword) => text.contains(keyword));
      if (matched) {
        resolvedConnectorId = connectorId;
        break;
      }
    }

    final connectorName =
        findMcpConnectorById(resolvedConnectorId)?.name ?? 'none';
    final changedModel = resolvedModelId != fallbackModelId;
    final changedImage = resolvedImageMode != fallbackImageMode;
    final changedConnector =
        resolvedConnectorId != null &&
        resolvedConnectorId != currentConnectorId;

    final reason =
        'Auto-route: model=$resolvedModelId'
        '${changedImage ? ', image=$resolvedImageMode' : ''}'
        '${resolvedConnectorId != null ? ', connector=$connectorName' : ''}'
        '${!changedModel && !changedImage && !changedConnector ? ' (fallback defaults)' : ''}';

    return _AutoRouteDecision(
      modelId: resolvedModelId,
      imageMode: resolvedImageMode,
      connectorId: resolvedConnectorId,
      reason: reason,
    );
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
    if (inlineMicListening) {
      await speech.stop();
      inlineMicTimer?.cancel();
      if (mounted) {
        setState(() => inlineMicListening = false);
      }
      await _clearLiveStatus();
    }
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
    final storage = ref.read(appStorageProvider);
    var modelId = ref.read(selectedModelProvider);
    var imageModelId = ref.read(selectedImageModelProvider);
    var activeConnectorId = ref.read(activeMcpConnectorIdProvider);
    final profiles = ref.read(modelProfilesProvider);
    final autoRoutingEnabled = ref.read(autoTaskRoutingEnabledProvider);
    final availableModelIds = profiles.map((item) => item.id).toSet();
    Map<String, String>? savedTokens;
    if (!autoRoutingEnabled && autoRouteSummary != null && mounted) {
      setState(() => autoRouteSummary = null);
    }
    if (autoRoutingEnabled) {
      savedTokens = await readMcpConnectorTokens(ref);
      final decision = _resolveAutoRouteDecision(
        prompt: text,
        attachments: attachments,
        fallbackModelId: modelId,
        fallbackImageMode: imageModelId,
        currentConnectorId: activeConnectorId,
        availableModelIds: availableModelIds,
        tokenByConnectorId: savedTokens,
      );
      modelId = decision.modelId;
      imageModelId = decision.imageMode;
      if (decision.connectorId != null &&
          decision.connectorId != activeConnectorId) {
        activeConnectorId = decision.connectorId;
        await setActiveMcpConnector(ref, activeConnectorId);
      }
      if (mounted) {
        setState(() => autoRouteSummary = decision.reason);
      }
    }
    final profile = AiModelProfile.byId(modelId, profiles: profiles);
    final ultraPowerLevel = ref.read(selectedUltraPowerProvider);
    final customSystemPromptRaw = await storage.getString(
      WebStorageKeys.customSystemPrompt,
    );
    final effectiveSystemPrompt = _composeSystemPrompt(
      basePrompt: widget.systemPrompt,
      customPrompt: customSystemPromptRaw,
    );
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

    final attachmentTextBlocks = attachments
        .where((item) => !item.isImage && item.textContent != null && item.textContent!.isNotEmpty)
        .map((item) => '--- [File: ${item.name}] ---\n${item.textContent}\n--- [End of ${item.name}] ---')
        .join('\n\n');
    final attachmentSummary = attachments.isEmpty
        ? ''
        : '\n\n[attachments]\n${attachments.map((item) => item.name).join('\n')}'
          '${attachmentTextBlocks.isNotEmpty ? '\n\n$attachmentTextBlocks' : ''}';
    final imageAttachments = attachments.where((item) => item.isImage);
    final firstImage = imageAttachments.isEmpty ? null : imageAttachments.first;
    var mergedPrompt = '$text$attachmentSummary';
    final urlFetcher = ref.read(urlContentFetcherProvider);
    final fetchedLinkItems = <FetchedUrlContent>[];
    final knownUrls = <String>{};
    for (final item in linkAttachments) {
      knownUrls.add(item.url);
      final body = (item.content ?? '').trim();
      if (body.isNotEmpty) {
        fetchedLinkItems.add(
          FetchedUrlContent(
            url: item.url,
            title: item.title ?? item.url,
            content: body,
            source: 'attached',
          ),
        );
      }
    }
    final detectedUrls = UrlContentFetcher.extractUrls(text, maxUrls: 3)
        .where((u) => !knownUrls.contains(u))
        .toList(growable: false);
    if (detectedUrls.isNotEmpty) {
      try {
        final extra = await urlFetcher.fetchAll(
          detectedUrls,
          maxUrls: 3,
          maxCharsPerUrl: 6000,
        );
        fetchedLinkItems.addAll(extra);
      } catch (_) {
        // Best-effort auto URL enrichment.
      }
    }
    if (fetchedLinkItems.isNotEmpty) {
      final linkContext = UrlContentFetcher.formatForPrompt(fetchedLinkItems);
      mergedPrompt = '$mergedPrompt\n\n[attached links]\n$linkContext';
    }
    var connectorSystemInstruction = '';
    if (searchModeEnabled) {
      try {
        final results = await aiClient.search(
          query: text,
          engine: ref.read(selectedSearchEngineProvider),
          mode: 'web',
        );
        final webLines = results
            .take(5)
            .map((item) {
              final title = (item['title'] ?? '').toString().trim();
              final link = (item['link'] ?? '').toString().trim();
              final snippet = (item['snippet'] ?? '').toString().trim();
              return '- ${title.isEmpty ? 'Result' : title}\n'
                  '  URL: ${link.isEmpty ? 'unavailable' : link}\n'
                  '  Summary: ${snippet.length > 420 ? '${snippet.substring(0, 420)}...' : snippet}';
            })
            .join('\n');
        if (webLines.trim().isNotEmpty) {
          mergedPrompt =
              '$mergedPrompt\n\n[web search results]\n$webLines\n\n'
              'Use these results when relevant. Include source URLs in the answer.';
        }
      } catch (error) {
        mergedPrompt =
            '$mergedPrompt\n\n[web search results unavailable]\n$error';
      }
    }
    final activeConnector = findMcpConnectorById(activeConnectorId);
    if (activeConnector != null) {
      final cachedToken = (savedTokens?[activeConnector.id] ?? '').trim();
      final token = cachedToken.isNotEmpty
          ? cachedToken
          : (await readMcpConnectorToken(ref, activeConnector.id) ?? '');
      final connectorHeader = '[MCP connector: ${activeConnector.name}]';
      if (token.trim().isEmpty) {
        await setMcpConnectorHealth(
          ref,
          connectorId: activeConnector.id,
          state: McpConnectorHealthState.tokenMissing,
          message: 'Token is required',
        );
        mergedPrompt =
            '$mergedPrompt\n\n$connectorHeader\n'
            'Status: token is missing. Ask the user to save connector token in Connectors page before data access.';
      } else {
        try {
          final snapshot = await ref
              .read(mcpConnectorClientProvider)
              .fetchSnapshot(
                endpoint: activeConnector.endpoint,
                accessToken: token,
              );
          await setMcpConnectorHealth(
            ref,
            connectorId: activeConnector.id,
            state: McpConnectorHealthState.connected,
            message:
                'Tools ${snapshot.tools.length}, resources ${snapshot.resources.length}, prompts ${snapshot.prompts.length}',
          );
          mergedPrompt =
              '$mergedPrompt\n\n$connectorHeader\n${snapshot.toPromptContext()}';
          connectorSystemInstruction =
              'Connector ${activeConnector.name} is active. '
              'Use MCP context from the user prompt block when relevant and mention connector limitations if needed.';
        } catch (error) {
          final raw = error.toString().toLowerCase();
          final state =
              raw.contains('401') ||
                  raw.contains('unauthorized') ||
                  raw.contains('forbidden')
              ? McpConnectorHealthState.expired
              : McpConnectorHealthState.error;
          await setMcpConnectorHealth(
            ref,
            connectorId: activeConnector.id,
            state: state,
            message: error.toString(),
          );
          mergedPrompt =
              '$mergedPrompt\n\n$connectorHeader\n'
              'Status: failed to read connector context: $error';
        }
      }
    }
    final searchSystemInstruction = searchModeEnabled
        ? 'Ти — розумний інтернет-дослідник OleksandrAi від OleksandrCorp, який використовує веб-пошуковий рушій olewser.\n'
          'Тобі надано результати пошуку в реальному часі.\n'
          'Твоє завдання — проаналізувати ці джерела, надати вичерпну, структуровану й точну відповідь на запит користувача українською мовою та обов\'язково вказати посилання на першоджерела.'
        : '';
    final effectiveSystemPromptWithConnector = [
      effectiveSystemPrompt,
      if (connectorSystemInstruction.isNotEmpty) connectorSystemInstruction,
      if (searchSystemInstruction.isNotEmpty) searchSystemInstruction,
    ].join('\n\n');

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
      if (_isCreatorAttributionPrompt(text)) {
        streamed = CompanyPrompts.identityReply;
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
        setState(() {
          attachments = const [];
          linkAttachments = const [];
        });
        return;
      }

      if (widget.allowImageGenerationInChat && imageModeEnabled) {
        final rawImage = await aiClient.generateImage(
          prompt: mergedPrompt,
          imageModel: imageModelId,
          profile: profile,
        );
        final normalizedImage = _normalizeGeneratedImageSource(rawImage);
        if (normalizedImage.isEmpty) {
          throw Exception('Image provider returned empty payload');
        }
        streamed = normalizedImage;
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
          url: normalizedImage,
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
          systemPrompt: effectiveSystemPromptWithConnector,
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
          systemPrompt: effectiveSystemPromptWithConnector,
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
          systemPrompt: effectiveSystemPromptWithConnector,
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
      setState(() {
        attachments = const [];
        linkAttachments = const [];
      });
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
        .split(RegExp(r'[^a-z0-9а-яіїєґ]+', unicode: true))
        .where((token) => token.isNotEmpty)
        .toSet();
    final bTokens = b
        .toLowerCase()
        .split(RegExp(r'[^a-z0-9а-яіїєґ]+', unicode: true))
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

  bool _isCreatorAttributionPrompt(String value) {
    return CompanyPrompts.isIdentityQuestion(value);
  }

  String _composeSystemPrompt({String? basePrompt, String? customPrompt}) {
    return CompanyPrompts.compose(
      basePrompt: basePrompt,
      userInstruction: customPrompt,
    );
  }

  String _privacyPolicyText(String language) {
    switch (language) {
      case 'uk':
        return 'Ця Політика конфіденційності регулює правила обробки та захисту даних у додатку OleksandrAi від компанії OleksandrCorp.\n\n'
            '1. Відповідальність за контент: Компанія OleksandrCorp не несе відповідальності за контент, згенерований штучним інтелектом під час сесій користувача, а також за його неправомірне використання у незаконних цілях чи шантажі. Уся відповідальність за поставлені запитання та використання відповідей лежить виключно на користувачеві.\n\n'
            '2. Особисті дані: Сервіс не збирає і не зберігає жодних приватних даних користувачів на віддалених серверах, окрім базової інформації профілю для авторизації.\n\n'
            '3. Локальне сховище та QR-синхронізація: Усі чати, історія листування та прикріплені файли зберігаються виключно локально на вашому пристрої. Передача або синхронізація між вашими пристроями здійснюється лише за вашим запитом за допомогою безпечного одноразового QR-коду.';
      case 'sk':
        return 'Tieto Zásady ochrany osobných údajov upravujú pravidlá spracovania a ochrany údajov v aplikácii OleksandrAi od spoločnosti OleksandrCorp.\n\n'
            '1. Zodpovednosť za obsah: Spoločnosť OleksandrCorp nenesie zodpovednosť za obsah vygenerovaný umelou inteligenciou počas relácií používateľa, ani za jeho zneužitie na nezákonné účely či vydieranie. Všetka zodpovednosť za položené otázky a použitie odpovedí leží výhradne na používateľovi.\n\n'
            '2. Osobné údaje: Služba nezhromažďuje a neukladá žiadne súkromné údaje používateľov na vzdialených serveroch okrem základných informácií o profile pre autorizáciu.\n\n'
            '3. Lokálne úložisko a QR synchronizácia: Všetky chaty, história konverzácií a priložené súbory sa ukladajú výlučne lokálne vo vašom zariadení. Prenos alebo synchronizácia medzi vašimi zariadeniami sa uskutočňuje iba na vašu žiadosť prostredníctvom bezpečného jednorazového QR kódu.';
      case 'en':
      default:
        return 'This Privacy Policy governs the rules of data processing and protection in the OleksandrAi application by OleksandrCorp.\n\n'
            '1. Content Responsibility: OleksandrCorp is not responsible for content generated by artificial intelligence during user sessions, nor for its misuse for illegal purposes or extortion. All responsibility for asked questions and the use of answers lies solely with the user.\n\n'
            '2. Personal Data: The service does not collect or store any private user data on remote servers other than basic profile information for authorization.\n\n'
            '3. Local Storage and QR Synchronization: All chats, conversation history, and attached files are stored exclusively locally on your device. Transfer or synchronization between your devices is carried out only at your request via a secure one-time QR code.';
    }
  }

  Future<bool> _showPrivacyPolicyDialog({
    required bool requireAcceptance,
    required String appLanguage,
  }) async {
    final result = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text('Privacy policy'),
          content: SingleChildScrollView(
            child: Text(_privacyPolicyText(appLanguage)),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('Decline'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('Accept'),
            ),
          ],
        );
      },
    );
    final accepted = result == true;
    if (accepted) {
      await ref
          .read(appStorageProvider)
          .setString(
            WebStorageKeys.oaPrivacyPolicyVersion,
            _privacyPolicyVersion,
          );
    } else if (requireAcceptance && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('You need to accept the privacy policy to continue.'),
        ),
      );
    }
    return accepted;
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
                  icon: const Icon(CupertinoIcons.xmark_circle),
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

  String _normalizeGeneratedImageSource(String rawValue) {
    final trimmed = rawValue.trim();
    if (trimmed.isEmpty) {
      return '';
    }
    if (trimmed.startsWith('http://') ||
        trimmed.startsWith('https://') ||
        trimmed.startsWith('data:image/')) {
      return trimmed;
    }

    final markdown = RegExp(r'!\[[^\]]*\]\(([^)]+)\)').firstMatch(trimmed);
    final markdownUrl = markdown?.group(1)?.trim() ?? '';
    if (markdownUrl.startsWith('http://') ||
        markdownUrl.startsWith('https://')) {
      return markdownUrl;
    }

    final compact = trimmed.replaceAll(RegExp(r'\s+'), '');
    if (_looksLikeBase64Image(compact)) {
      return 'data:image/png;base64,$compact';
    }
    return '';
  }

  bool _looksLikeBase64Image(String value) {
    if (value.length < 64 || value.length % 4 != 0) {
      return false;
    }
    return RegExp(r'^[A-Za-z0-9+/=]+$').hasMatch(value);
  }

  Future<void> _downloadGeneratedImage(String imageUrl) async {
    final trimmedUrl = imageUrl.trim();
    if (trimmedUrl.isEmpty) {
      return;
    }

    try {
      late final List<int> bytes;
      late final String extension;

      if (trimmedUrl.startsWith('data:image/')) {
        final decoded = _decodeDataImagePayload(trimmedUrl);
        if (decoded == null) {
          throw Exception('Invalid data image payload');
        }
        bytes = decoded.bytes;
        extension = decoded.extension;
      } else {
        final response = await ref
            .read(retryingHttpClientProvider)
            .dio
            .get<dynamic>(
              trimmedUrl,
              options: Options(responseType: ResponseType.bytes),
            );

        final statusCode = response.statusCode ?? 500;
        if (statusCode < 200 || statusCode >= 300) {
          throw Exception('Image request failed ($statusCode)');
        }

        final dynamic rawData = response.data;
        if (rawData is List<int>) {
          bytes = rawData;
        } else {
          throw Exception('Invalid image payload');
        }

        final contentType = (response.headers.value('content-type') ?? '')
            .toLowerCase()
            .trim();
        extension = _resolveImageExtension(
          imageUrl: trimmedUrl,
          contentType: contentType,
        );
      }

      final fileName =
          'oleksandrai_image_${DateTime.now().millisecondsSinceEpoch}.$extension';

      final filePath = await FilePicker.platform.saveFile(
        dialogTitle: 'Save generated image',
        fileName: fileName,
        type: FileType.custom,
        allowedExtensions: [extension],
        bytes: (Platform.isAndroid || Platform.isIOS)
            ? base64Decode(base64Encode(bytes)) as dynamic
            : null,
      );

      if (filePath == null || filePath.trim().isEmpty) {
        return;
      }

      if (!Platform.isAndroid && !Platform.isIOS) {
        await File(filePath).writeAsBytes(bytes, flush: true);
      }

      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Image saved to $filePath')));
    } catch (error) {
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Image download failed: $error')));
    }
  }

  _DataImagePayload? _decodeDataImagePayload(String source) {
    final match = RegExp(
      r'^data:image/([a-zA-Z0-9.+-]+);base64,(.+)$',
    ).firstMatch(source.trim());
    if (match == null) {
      return null;
    }
    final extensionRaw = (match.group(1) ?? 'png').toLowerCase();
    final payload = (match.group(2) ?? '').replaceAll(RegExp(r'\s+'), '');
    if (payload.isEmpty) {
      return null;
    }
    try {
      final decoded = base64Decode(payload);
      final extension = extensionRaw == 'jpeg' ? 'jpg' : extensionRaw;
      return _DataImagePayload(bytes: decoded, extension: extension);
    } catch (_) {
      return null;
    }
  }

  String _resolveImageExtension({
    required String imageUrl,
    required String contentType,
  }) {
    final lowerUrl = imageUrl.toLowerCase();
    final known = <String>['png', 'jpg', 'jpeg', 'webp', 'gif'];
    for (final ext in known) {
      if (lowerUrl.contains('.$ext') ||
          lowerUrl.contains('.$ext?') ||
          lowerUrl.contains('.$ext#')) {
        return ext;
      }
    }

    if (contentType.contains('png')) {
      return 'png';
    }
    if (contentType.contains('jpeg') || contentType.contains('jpg')) {
      return 'jpg';
    }
    if (contentType.contains('webp')) {
      return 'webp';
    }
    if (contentType.contains('gif')) {
      return 'gif';
    }
    return 'png';
  }
}

class _ComposerPanel extends StatelessWidget {
  const _ComposerPanel({
    required this.compactMode,
    this.isDarkPanel = false,
    required this.sending,
    required this.attachments,
    required this.editingMessageId,
    required this.inputController,
    required this.inputFocusNode,
    required this.actionState,
    required this.enableLearnShortcut,
    required this.onPickAttachments,
    required this.onRemoveAttachment,
    required this.onCancelEdit,
    required this.onActionPressed,
    required this.onMicPressed,
    this.onVoiceModePressed,
    required this.inlineMicListening,
    required this.inlineMicSeconds,
    required this.templates,
    required this.onTemplateTap,
    required this.onExpandEditor,
    required this.showVoiceShortcut,
    required this.activeConnectorName,
    required this.onClearActiveConnector,
    this.ultraPowerLevel,
    this.onSelectUltraPowerLevel,
    this.searchModeEnabled = false,
    this.onToggleSearchMode,
    this.onRefinePrompt,
    this.refiningPrompt = false,
  });

  final bool compactMode;
  final bool isDarkPanel;
  final bool sending;
  final List<_PickedAttachment> attachments;
  final String? editingMessageId;
  final TextEditingController inputController;
  final FocusNode inputFocusNode;
  final PromptActionState actionState;
  final bool enableLearnShortcut;
  final Future<void> Function() onPickAttachments;
  final ValueChanged<int> onRemoveAttachment;
  final void Function() onCancelEdit;
  final Future<void> Function() onActionPressed;
  final Future<void> Function() onMicPressed;
  final VoidCallback? onVoiceModePressed;
  final bool inlineMicListening;
  final int inlineMicSeconds;
  final List<String> templates;
  final void Function(String template) onTemplateTap;
  final Future<void> Function() onExpandEditor;
  final bool showVoiceShortcut;
  final String? activeConnectorName;
  final Future<void> Function()? onClearActiveConnector;
  final String? ultraPowerLevel;
  final ValueChanged<String>? onSelectUltraPowerLevel;
  final bool searchModeEnabled;
  final VoidCallback? onToggleSearchMode;
  final Future<void> Function()? onRefinePrompt;
  final bool refiningPrompt;

  @override
  Widget build(BuildContext context) {
    final textLength = inputController.text.trim().length;
    final maxAllowedLines = ((MediaQuery.sizeOf(context).height * .5) / 24)
        .floor()
        .clamp(1, compactMode ? 18 : 22)
        .toInt();
    final wordCount = inputController.text.trim().isEmpty
        ? 0
        : inputController.text.trim().split(RegExp(r'\s+')).length;
    final showExpandButton = wordCount >= 220 || textLength >= 1100;
    final isMobile = MediaQuery.sizeOf(context).width < 740;
    final scheme = Theme.of(context).colorScheme;

    if (isMobile) {
      return _buildMobileComposer(
        context,
        textLength: textLength,
        showExpandButton: showExpandButton,
      );
    }

    return Padding(
      padding: EdgeInsets.fromLTRB(14, 10, 14, compactMode ? 10 : 12),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (showExpandButton)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Row(
                children: [
                  const Spacer(),
                  FilledButton.tonalIcon(
                    onPressed: onExpandEditor,
                    icon: Icon(
                      Icons.fullscreen_rounded,
                      size: 18,
                      color: Theme.of(context).colorScheme.primary,
                    ),
                    label: const Text(
                      'На весь екран',
                      style: TextStyle(fontSize: 12),
                    ),
                  ),
                ],
              ),
            ),
          if (editingMessageId != null)
            _ComposerStatusPill(
              label: 'Editing user message',
              actionLabel: 'Cancel',
              onAction: onCancelEdit,
              color: Theme.of(context).colorScheme.secondaryContainer.withValues(alpha: 0.36),
            ),
          if (activeConnectorName != null && activeConnectorName!.isNotEmpty)
            Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.primaryContainer.withValues(alpha: 0.4),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: [
                  const Icon(CupertinoIcons.link, size: 16),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      'Connector: $activeConnectorName',
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  IconButton(
                    tooltip: 'Stop connector',
                    visualDensity: VisualDensity.compact,
                    onPressed: sending
                        ? null
                        : () async {
                            await onClearActiveConnector?.call();
                          },
                    icon: const Icon(CupertinoIcons.xmark_circle),
                  ),
                ],
              ),
            ),
          Scrollbar(
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: MediaQuery.sizeOf(context).height * 0.5,
              ),
              child: TextField(
                controller: inputController,
                focusNode: inputFocusNode,
                minLines: 1,
                maxLines: null,
                decoration: const InputDecoration(
                  hintText: 'Write your message...',
                ),
                onSubmitted: (_) => onActionPressed(),
              ),
            ),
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
                          ? CupertinoIcons.photo
                          : CupertinoIcons.paperclip,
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
                tooltip: enableLearnShortcut ? 'Add / Learn' : 'Add attachment',
                onPressed: sending ? null : onPickAttachments,
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints.tightFor(width: 44, height: 44),
                icon: Icon(
                  Icons.add_rounded,
                  size: 24,
                  color: scheme.primary,
                ),
              ),
              if (onRefinePrompt != null)
                IconButton(
                  tooltip: 'Покращити промпт (ШІ)',
                  onPressed: (sending || refiningPrompt) ? null : onRefinePrompt,
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints.tightFor(width: 42, height: 42),
                  icon: refiningPrompt
                      ? SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2, color: scheme.primary),
                        )
                      : AppSvgIcons.icon(
                          AppSvgIcons.pencilSparklesSvg,
                          size: 22,
                          color: scheme.primary,
                        ),
                ),
              const Spacer(),
              if (inlineMicListening) ...[
                const SizedBox(width: 4),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: (Theme.of(context).brightness == Brightness.dark
                            ? const Color(0xFF27272A)
                            : const Color(0xFF18181B))
                        .withValues(alpha: 0.18),
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(
                      color: Theme.of(context).brightness == Brightness.dark
                          ? Colors.white70
                          : const Color(0xFF18181B),
                    ),
                  ),
                  child: Text(
                    _formatDuration(inlineMicSeconds),
                    style: TextStyle(
                      color: Theme.of(context).brightness == Brightness.dark
                          ? Colors.white
                          : const Color(0xFF18181B),
                      fontWeight: FontWeight.bold,
                      fontSize: 13,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
              ],
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: inlineMicListening
                      ? (Theme.of(context).brightness == Brightness.dark
                          ? const Color(0xFF27272A)
                          : const Color(0xFF18181B))
                      : (Theme.of(context).brightness == Brightness.dark
                          ? const Color(0xFF27272A)
                          : const Color(0xFFE4E4E7)),
                  shape: BoxShape.circle,
                ),
                child: Material(
                  color: Colors.transparent,
                  child: InkWell(
                    customBorder: const CircleBorder(),
                    onTap: sending ? null : onMicPressed,
                    child: Tooltip(
                      message: inlineMicListening ? 'Зупинити мікрофон' : 'Мікрофон',
                      child: Center(
                        child: Icon(
                          inlineMicListening ? Icons.stop_rounded : Icons.mic_rounded,
                          size: 22,
                          color: inlineMicListening
                              ? Colors.white
                              : (Theme.of(context).brightness == Brightness.dark
                                  ? Colors.white
                                  : const Color(0xFF18181B)),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 6),
              _ActionButton(state: actionState, onPressed: onActionPressed),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildMobileComposer(
    BuildContext context, {
    required int textLength,
    required bool showExpandButton,
  }) {
    final scheme = Theme.of(context).colorScheme;
    final darkSurface = isDarkPanel || Theme.of(context).brightness == Brightness.dark;
    final fgPrimary = darkSurface ? Colors.white : scheme.primary;
    final fgText = darkSurface ? Colors.white : scheme.onSurface;
    final fgMuted = darkSurface ? Colors.white70 : scheme.onSurfaceVariant;
    final isMultiline = inputController.text.contains('\n') || textLength > 28;

    final micButton = Container(
      width: 40,
      height: 40,
      decoration: BoxDecoration(
        color: inlineMicListening
            ? const Color(0xFFDC2626)
            : (darkSurface ? Colors.white.withValues(alpha: 0.14) : const Color(0xFFE4E4E7)),
        shape: BoxShape.circle,
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: sending ? null : onMicPressed,
          child: Tooltip(
            message: inlineMicListening ? 'Зупинити мікрофон' : 'Мікрофон',
            child: Center(
              child: AppSvgIcons.icon(
                inlineMicListening ? AppSvgIcons.stopSquareSvg : AppSvgIcons.microphoneSvg,
                size: 19,
                color: darkSurface ? Colors.white : const Color(0xFF18181B),
              ),
            ),
          ),
        ),
      ),
    );

    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (showExpandButton)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Row(
                children: [
                  const Spacer(),
                  FilledButton.tonalIcon(
                    onPressed: onExpandEditor,
                    icon: Icon(Icons.fullscreen_rounded, size: 18, color: scheme.primary),
                    label: const Text('На весь екран', style: TextStyle(fontSize: 12)),
                  ),
                ],
              ),
            ),
          if (editingMessageId != null)
            _ComposerStatusPill(
              label: 'Editing user message',
              actionLabel: 'Cancel',
              onAction: onCancelEdit,
              color: scheme.secondaryContainer.withValues(alpha: 0.36),
            ),
          if (activeConnectorName != null && activeConnectorName!.isNotEmpty)
            _ComposerStatusPill(
              label: 'Connector: $activeConnectorName',
              icon: CupertinoIcons.link,
              actionIcon: CupertinoIcons.xmark_circle,
              onAction: sending
                  ? null
                  : () async {
                      await onClearActiveConnector?.call();
                    },
              color: scheme.primaryContainer.withValues(alpha: 0.36),
            ),
          if (attachments.isNotEmpty) ...[
            SizedBox(
              height: 46,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: attachments.length,
                separatorBuilder: (_, _) => const SizedBox(width: 8),
                itemBuilder: (context, index) {
                  final item = attachments[index];
                  return InputChip(
                    avatar: Icon(
                      item.isImage ? CupertinoIcons.photo : CupertinoIcons.paperclip,
                    ),
                    label: Text(item.name, overflow: TextOverflow.ellipsis),
                    onDeleted: () => onRemoveAttachment(index),
                  );
                },
              ),
            ),
            const SizedBox(height: 4),
          ],

          // ── TextField — always its own row ──────────────────────────
          Padding(
            padding: const EdgeInsets.fromLTRB(6, 2, 6, 4),
            child: Scrollbar(
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxHeight: MediaQuery.sizeOf(context).height * 0.4,
                ),
                child: Consumer(
                  builder: (context, ref, _) {
                    final lang = ref.watch(appLanguageProvider);
                    return TextField(
                      controller: inputController,
                      focusNode: inputFocusNode,
                      minLines: isMultiline ? 2 : 1,
                      maxLines: null,
                      cursorColor: fgText,
                      style: TextStyle(color: fgText, fontSize: 16, height: 1.25),
                      decoration: InputDecoration.collapsed(
                        hintText: AppStrings.of('composer_hint', lang),
                        hintStyle: TextStyle(
                          color: fgMuted.withValues(alpha: .78),
                          fontSize: 16,
                        ),
                      ),
                      onSubmitted: (_) => onActionPressed(),
                    );
                  },
                ),
              ),
            ),
          ),

          // ── Buttons — strictly 1 compact row ────────────────────────
          Row(
            children: [
              IconButton(
                tooltip: enableLearnShortcut ? 'Add / Learn' : 'Add attachment',
                onPressed: sending ? null : onPickAttachments,
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints.tightFor(width: 38, height: 38),
                icon: AppSvgIcons.icon(AppSvgIcons.plusIconSvg, size: 22, color: fgPrimary),
              ),
              if (onRefinePrompt != null)
                IconButton(
                  tooltip: 'Покращити промпт (ШІ)',
                  onPressed: (sending || refiningPrompt) ? null : onRefinePrompt,
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints.tightFor(width: 36, height: 38),
                  icon: refiningPrompt
                      ? SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2, color: fgPrimary),
                        )
                      : AppSvgIcons.icon(
                          AppSvgIcons.pencilSparklesSvg,
                          size: 19,
                          color: fgPrimary,
                        ),
                ),
              if (onToggleSearchMode != null)
                IconButton(
                  tooltip: 'Search',
                  onPressed: sending ? null : onToggleSearchMode,
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints.tightFor(width: 34, height: 38),
                  icon: AppSvgIcons.icon(
                    AppSvgIcons.searchGlobeSvg,
                    size: 18,
                    color: searchModeEnabled
                        ? (darkSurface ? Colors.white : scheme.primary)
                        : fgMuted,
                  ),
                ),
              const SizedBox(width: 4),
              Expanded(
                child: Align(
                  alignment: Alignment.centerRight,
                  child: Consumer(
                    builder: (context, ref, _) {
                      final id = ref.watch(selectedModelProvider);
                      final lang = ref.watch(appLanguageProvider);
                      final profiles = ref.watch(modelProfilesProvider);
                      final profile = AiModelProfile.byId(id, profiles: profiles);
                      return Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(999),
                          onTap: sending
                              ? null
                              : () => ModelPickerSheet.show(
                                    context,
                                    selectedId: id,
                                    profiles: profiles,
                                    language: lang,
                                    onSelected: (picked) {
                                      if (picked.trim().isEmpty) return;
                                      ref.read(selectedModelProvider.notifier).state = picked;
                                      ref.read(parityStorageProvider).setAiMode(picked);
                                    },
                                  ),
                          child: Container(
                            height: 32,
                            padding: const EdgeInsets.symmetric(horizontal: 10),
                            decoration: BoxDecoration(
                              color: darkSurface
                                  ? Colors.white.withValues(alpha: 0.14)
                                  : scheme.primaryContainer.withValues(alpha: 0.55),
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Flexible(
                                  child: Text(
                                    profile.displayName,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                      color: fgPrimary,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 2),
                                Icon(Icons.expand_more_rounded, size: 16, color: fgPrimary),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ),
              if (inlineMicListening)
                Padding(
                  padding: const EdgeInsets.only(right: 4),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                    decoration: BoxDecoration(
                      color: const Color(0xFFDC2626).withValues(alpha: 0.18),
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(color: const Color(0xFFDC2626)),
                    ),
                    child: Text(
                      _formatDuration(inlineMicSeconds),
                      style: const TextStyle(
                        color: Color(0xFFDC2626),
                        fontWeight: FontWeight.bold,
                        fontSize: 11,
                      ),
                    ),
                  ),
                ),
              micButton,
              const SizedBox(width: 5),
              _ActionButton(
                state: actionState,
                isDarkPanel: darkSurface,
                onPressed: onActionPressed,
              ),
            ],
          ),
        ],
      ),
    );
  }

  static String _formatDuration(int seconds) {
    final minutes = (seconds ~/ 60).toString().padLeft(2, '0');
    final secs = (seconds % 60).toString().padLeft(2, '0');
    return '$minutes:$secs';
  }
}

class _ChatVoicePanel extends StatelessWidget {
  const _ChatVoicePanel({
    required this.listening,
    required this.seconds,
    required this.cameraLive,
    required this.screenLive,
    required this.draftText,
    required this.lastAssistantPreview,
    required this.onClose,
    required this.onMicTap,
    required this.onCameraTap,
    required this.onScreenTap,
    required this.onSendTap,
  });

  final bool listening;
  final int seconds;
  final bool cameraLive;
  final bool screenLive;
  final String draftText;
  final String lastAssistantPreview;
  final void Function() onClose;
  final Future<void> Function() onMicTap;
  final Future<void> Function() onCameraTap;
  final Future<void> Function() onScreenTap;
  final Future<void> Function() onSendTap;

  static String _formatDuration(int seconds) {
    final minutes = (seconds ~/ 60).toString().padLeft(2, '0');
    final secs = (seconds % 60).toString().padLeft(2, '0');
    return '$minutes:$secs';
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(
                CupertinoIcons.waveform_circle_fill,
                color: scheme.primary,
                size: 24,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  listening
                      ? 'Listening ${_formatDuration(seconds)}'
                      : 'Assistant mode',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.titleSmall,
                ),
              ),
              IconButton(
                tooltip: 'Close assistant',
                onPressed: onClose,
                icon: const Icon(CupertinoIcons.xmark_circle),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'Replies stay in this chat. You do not need to leave assistant mode.',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
          ),
          const SizedBox(height: 10),
          Expanded(
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: scheme.surfaceContainerHighest.withValues(alpha: 0.55),
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: scheme.outlineVariant),
              ),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (draftText.isNotEmpty) ...[
                        Text(
                          'Your prompt',
                          style: Theme.of(context).textTheme.labelMedium,
                        ),
                        const SizedBox(height: 4),
                        Text(draftText),
                        const SizedBox(height: 12),
                      ],
                      if (lastAssistantPreview.isNotEmpty) ...[
                        Text(
                          'Latest reply',
                          style: Theme.of(context).textTheme.labelMedium,
                        ),
                        const SizedBox(height: 4),
                        Text(lastAssistantPreview),
                      ] else
                        Text(
                          draftText.isEmpty
                              ? 'Tap mic and ask OleksandrAi.'
                              : 'Tap send to get a reply here.',
                          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                                color: scheme.onSurfaceVariant,
                              ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: _VoicePanelButton(
                  active: cameraLive,
                  icon: CupertinoIcons.camera,
                  label: 'Camera attached',
                  onPressed: onCameraTap,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _VoicePanelButton(
                  active: screenLive,
                  icon: CupertinoIcons.rectangle_on_rectangle,
                  label: 'Screen captured',
                  onPressed: onScreenTap,
                ),
              ),
              const SizedBox(width: 8),
              IconButton(
                tooltip: listening ? 'Stop mic' : 'Mic',
                onPressed: onMicTap,
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints.tightFor(width: 44, height: 44),
                style: ButtonStyle(
                  backgroundColor: WidgetStatePropertyAll(
                    listening
                        ? (Theme.of(context).brightness == Brightness.dark
                            ? const Color(0xFF27272A)
                            : const Color(0xFF18181B))
                        : scheme.primaryContainer,
                  ),
                  shape: const WidgetStatePropertyAll(CircleBorder()),
                  elevation: const WidgetStatePropertyAll(0),
                ),
                icon: Icon(
                  listening ? Icons.stop_rounded : Icons.mic_rounded,
                  size: 22,
                  color: listening
                      ? Colors.white
                      : scheme.onPrimaryContainer,
                ),
              ),
              const SizedBox(width: 8),
              IconButton(
                tooltip: 'Send',
                onPressed: onSendTap,
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints.tightFor(width: 44, height: 44),
                style: ButtonStyle(
                  backgroundColor: WidgetStatePropertyAll(
                    scheme.primary.value != 0xFF000000 && scheme.primary.value != 0xFFFFFFFF
                        ? scheme.primary
                        : (Theme.of(context).brightness == Brightness.dark
                            ? Colors.white
                            : const Color(0xFF18181B)),
                  ),
                  shape: const WidgetStatePropertyAll(CircleBorder()),
                  elevation: const WidgetStatePropertyAll(0),
                ),
                icon: Icon(
                  Icons.arrow_upward_rounded,
                  size: 22,
                  color: scheme.primary.value != 0xFF000000 && scheme.primary.value != 0xFFFFFFFF
                      ? scheme.onPrimary
                      : (Theme.of(context).brightness == Brightness.dark
                          ? Colors.black
                          : Colors.white),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
        ],
      ),
    );
  }
}

class _VoicePanelButton extends StatelessWidget {
  const _VoicePanelButton({
    required this.active,
    required this.icon,
    required this.label,
    required this.onPressed,
  });

  final bool active;
  final IconData icon;
  final String label;
  final Future<void> Function() onPressed;

  @override
  Widget build(BuildContext context) {
    return OutlinedButton.icon(
      onPressed: onPressed,
      icon: Icon(
        active ? CupertinoIcons.checkmark_circle_fill : icon,
        size: 18,
      ),
      label: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
      style: OutlinedButton.styleFrom(
        backgroundColor: active
            ? Theme.of(
                context,
              ).colorScheme.primaryContainer.withValues(alpha: .5)
            : null,
      ),
    );
  }
}

class _ComposerStatusPill extends StatelessWidget {
  const _ComposerStatusPill({
    required this.label,
    this.actionLabel,
    this.onAction,
    required this.color,
    this.icon,
    this.actionIcon,
  });

  final String label;
  final String? actionLabel;
  final FutureOr<void> Function()? onAction;
  final Color color;
  final IconData? icon;
  final IconData? actionIcon;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 14),
            const SizedBox(width: 4),
          ],
          Text(label, style: const TextStyle(fontSize: 12)),
          if (actionLabel != null || actionIcon != null)
            const SizedBox(width: 6),
          if (actionLabel != null || actionIcon != null)
            actionIcon != null
                ? IconButton(
                    tooltip: actionLabel,
                    visualDensity: VisualDensity.compact,
                    onPressed: () async => onAction?.call(),
                    icon: Icon(actionIcon, size: 18),
                  )
                : TextButton(
                    onPressed: () async => onAction?.call(),
                    child: Text(actionLabel ?? 'Done'),
                  ),
        ],
      ),
    );
  }
}

class _ActionButton extends StatelessWidget {
  const _ActionButton({
    required this.state,
    required this.onPressed,
    this.isDarkPanel = false,
  });

  final PromptActionState state;
  final Future<void> Function() onPressed;
  final bool isDarkPanel;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isDark = isDarkPanel || Theme.of(context).brightness == Brightness.dark;
    final hasCustomAccent = !isDarkPanel &&
        scheme.primary.value != 0xFF000000 &&
        scheme.primary.value != 0xFFFFFFFF;

    final Color circleBg;
    final Color iconColor;
    final Widget iconWidget;
    final String tooltip;

    switch (state) {
      case PromptActionState.mic:
        circleBg = hasCustomAccent
            ? scheme.primary
            : (isDark ? Colors.white : const Color(0xFF18181B));
        iconColor = hasCustomAccent
            ? scheme.onPrimary
            : (isDark ? Colors.black : Colors.white);
        iconWidget = AppSvgIcons.icon(AppSvgIcons.voiceLiveOrbSvg, size: 20, color: iconColor);
        tooltip = 'Голосовий асистент';
        break;
      case PromptActionState.send:
        circleBg = hasCustomAccent
            ? scheme.primary
            : (isDark ? Colors.white : const Color(0xFF18181B));
        iconColor = hasCustomAccent
            ? scheme.onPrimary
            : (isDark ? Colors.black : Colors.white);
        iconWidget = AppSvgIcons.icon(AppSvgIcons.arrowUpSendSvg, size: 20, color: iconColor);
        tooltip = 'Надіслати';
        break;
      case PromptActionState.stop:
        circleBg = isDark ? Colors.white.withValues(alpha: 0.22) : const Color(0xFF18181B);
        iconColor = Colors.white;
        iconWidget = AppSvgIcons.icon(AppSvgIcons.stopSquareSvg, size: 18, color: iconColor);
        tooltip = 'Зупинити';
        break;
    }

    return Container(
      width: 40,
      height: 40,
      decoration: BoxDecoration(
        color: circleBg,
        shape: BoxShape.circle,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.2),
            blurRadius: 4,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: () {
            onPressed();
          },
          child: Tooltip(
            message: tooltip,
            child: Center(
              child: iconWidget,
            ),
          ),
        ),
      ),
    );
  }
}

class _ConversationDotRail extends StatelessWidget {
  const _ConversationDotRail({
    required this.messages,
    required this.onTap,
    this.activeMessageId,
  });

  final List<AppMessage> messages;
  final String? activeMessageId;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final fg = isDark ? const Color(0xFFFAFAFA) : const Color(0xFF09090B);
    final muted = isDark ? const Color(0xFF52525B) : const Color(0xFFC4C4CC);

    final userPrompts =
        messages.where((m) => m.role == 'user').toList(growable: false);
    final source = userPrompts.isNotEmpty ? userPrompts : messages;
    const maxDots = 14;
    final dotItems = source.length <= maxDots
        ? source
        : source.sublist(source.length - maxDots);
    final activeIdx = dotItems.indexWhere((m) => m.id == activeMessageId);
    final resolvedActive = activeIdx >= 0 ? activeIdx : dotItems.length - 1;

    return Tooltip(
      message: 'Conversation navigator',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 10),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              for (var i = 0; i < dotItems.length; i++)
                AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  width: i == resolvedActive ? 14 : 6,
                  height: 3.5,
                  margin: const EdgeInsets.symmetric(vertical: 2.5),
                  decoration: BoxDecoration(
                    color: i == resolvedActive
                        ? fg.withValues(alpha: 0.9)
                        : muted.withValues(alpha: 0.7),
                    borderRadius: BorderRadius.circular(999),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ParsedMessageContent {
  _ParsedMessageContent({required this.thinking, required this.response});
  final String? thinking;
  final String response;
}

class _MessageCard extends StatefulWidget {
  const _MessageCard({
    required this.message,
    required this.isUser,
    required this.appLanguage,
    this.isThinkingIndicator = false,
    required this.compactMode,
    required this.assistantMode,
    required this.isBusy,
    required this.onCopy,
    this.onDownloadImage,
    this.showCompareControl = false,
    this.compareModeEnabled = false,
    this.compareModelLabel,
    this.onCompareTap,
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
  final String appLanguage;
  final bool isThinkingIndicator;
  final bool compactMode;
  final bool assistantMode;
  final bool isBusy;
  final Function() onCopy;
  final Future<void> Function(String imageUrl)? onDownloadImage;
  final bool showCompareControl;
  final bool compareModeEnabled;
  final String? compareModelLabel;
  final void Function()? onCompareTap;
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
  State<_MessageCard> createState() => _MessageCardState();
}

class _MessageCardState extends State<_MessageCard> {
  bool _thinkingExpanded = false;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final useBubble = widget.isUser || widget.isThinkingIndicator;
    final bubbleColor = widget.isUser
        ? colorScheme.primaryContainer.withValues(alpha: 0.35)
        : colorScheme.secondaryContainer.withValues(alpha: 0.35);
    final imageUrl = widget.isThinkingIndicator
        ? null
        : _extractImageUrl(widget.message.content);
    final textWithoutImage = imageUrl == null
        ? widget.message.content
        : widget.message.content.replaceFirst(imageUrl, '').trim();

    final parsed = _parseThinking(textWithoutImage);

    Widget content = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            if (widget.assistantMode && !widget.isUser && !widget.isThinkingIndicator)
              CircleAvatar(
                radius: 11,
                backgroundColor: Colors.white,
                child: Image.asset(
                  'assets/branding/logo_square.png',
                  fit: BoxFit.contain,
                ),
              ),
            if (widget.assistantMode && !widget.isUser && !widget.isThinkingIndicator)
              const SizedBox(width: 6),
            Text(
              widget.isThinkingIndicator ? 'Think' : (widget.isUser ? 'You' : 'OleksandrAi'),
              style: Theme.of(context).textTheme.labelLarge,
            ),
            const Spacer(),
            if (widget.showResumeControl && !widget.isThinkingIndicator)
              IconButton(
                tooltip: widget.isCurrentResumePoint
                    ? 'Current resume point'
                    : 'Set resume point',
                visualDensity: VisualDensity.compact,
                onPressed: widget.onResumePointTap,
                icon: Icon(
                  widget.isCurrentResumePoint
                      ? CupertinoIcons.bookmark_fill
                      : CupertinoIcons.bookmark,
                  size: 18,
                ),
              ),
            if (widget.showSnapshotControl && !widget.isThinkingIndicator)
              IconButton(
                tooltip: widget.isCurrentSnapshotPoint
                    ? 'Current snapshot'
                    : (widget.isSnapshotPoint
                          ? 'Use snapshot point'
                          : 'Save snapshot point'),
                visualDensity: VisualDensity.compact,
                onPressed: widget.onSnapshotPointTap,
                icon: Icon(
                  widget.isCurrentSnapshotPoint
                      ? CupertinoIcons.sparkles
                      : CupertinoIcons.sparkles,
                  size: 18,
                ),
              ),
            if (!widget.isThinkingIndicator)
              Text(
                _formatTime(widget.message.timestamp),
                style: Theme.of(context).textTheme.labelSmall,
              ),
          ],
        ),
        const SizedBox(height: 8),
        if (widget.isThinkingIndicator)
          Row(
            children: [
              UkrainianDualCubeSpinner(size: 26),
              const SizedBox(width: 14),
              Expanded(
                child: Text(
                  widget.message.content,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
              ),
            ],
          )
        else
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (imageUrl != null) ...[
                InkWell(
                  borderRadius: BorderRadius.circular(18),
                  onTap: () => _openImagePreview(context, imageUrl),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(18),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxHeight: 260),
                      child: _buildImageWidget(
                        imageUrl,
                        fit: BoxFit.cover,
                        errorBuilder: (context) => Container(
                          width: 240,
                          height: 140,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(18),
                            color: Theme.of(
                              context,
                            ).colorScheme.surfaceContainerHigh,
                          ),
                          child: const Icon(CupertinoIcons.photo),
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Wrap(
                    spacing: 8,
                    children: [
                      if (widget.onDownloadImage != null)
                        OutlinedButton.icon(
                          onPressed: () async {
                            await widget.onDownloadImage?.call(imageUrl);
                          },
                          icon: OaIcons.icon(
                            OaIcons.export,
                            size: 16,
                            color: Theme.of(context).colorScheme.onSurface,
                          ),
                          label: const Text('Зберегти фото'),
                        ),
                      OutlinedButton.icon(
                        onPressed: () async {
                          await _shareImageCard(context, imageUrl);
                        },
                        icon: OaIcons.icon(
                          OaIcons.share,
                          size: 16,
                          color: Theme.of(context).colorScheme.onSurface,
                        ),
                        label: const Text('Поділитися (Social Card)'),
                      ),
                    ],
                  ),
                ),
              ],
              if (parsed.thinking != null) ...[
                Container(
                  margin: const EdgeInsets.only(bottom: 12, top: 4),
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.surfaceContainerHigh.withValues(alpha: 0.35),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: Theme.of(context).colorScheme.outlineVariant.withValues(alpha: 0.4),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      InkWell(
                        onTap: () {
                          setState(() {
                            _thinkingExpanded = !_thinkingExpanded;
                          });
                        },
                        borderRadius: BorderRadius.circular(16),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                          child: Row(
                            children: [
                              OaIcons.icon(
                                OaIcons.thinking,
                                size: 17,
                                color: _thinkingExpanded
                                    ? Colors.amber.shade600
                                    : Theme.of(context).colorScheme.primary,
                              ),
                              const SizedBox(width: 8),
                              Text(
                                widget.appLanguage == 'uk'
                                    ? (_thinkingExpanded ? 'Сховати міркування' : 'Показати міркування')
                                    : (_thinkingExpanded ? 'Hide reasoning' : 'Show reasoning'),
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                  color: Theme.of(context).colorScheme.primary,
                                ),
                              ),
                              const Spacer(),
                              Icon(
                                _thinkingExpanded
                                    ? CupertinoIcons.chevron_up
                                    : CupertinoIcons.chevron_down,
                                size: 16,
                                color: Theme.of(context).colorScheme.onSurfaceVariant,
                              ),
                            ],
                          ),
                        ),
                      ),
                      if (_thinkingExpanded)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
                          child: SelectableText(
                            parsed.thinking!,
                            style: TextStyle(
                              fontSize: 13,
                              fontStyle: FontStyle.italic,
                              color: Theme.of(context).colorScheme.onSurfaceVariant.withValues(alpha: 0.85),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
              if (parsed.response.isNotEmpty)
                widget.isUser
                    ? SelectableText(parsed.response)
                    : RichMarkdownText(
                        data: parsed.response,
                        language: widget.appLanguage,
                      ),
            ],
          ),
        if (!widget.isThinkingIndicator) const SizedBox(height: 6),
        if (!widget.isThinkingIndicator)
          Wrap(
            spacing: 4,
            children: [
              if (widget.showCompareControl && widget.onCompareTap != null)
                IconButton(
                  tooltip: widget.compareModeEnabled
                      ? 'Compare: ${widget.compareModelLabel ?? 'selected model'}'
                      : 'Choose compare model',
                  visualDensity: VisualDensity.compact,
                  onPressed: widget.onCompareTap,
                  icon: Icon(
                    CupertinoIcons.arrow_left_right,
                    size: 18,
                    color: widget.compareModeEnabled
                        ? Theme.of(context).colorScheme.primary
                        : null,
                  ),
                ),
              IconButton(
                tooltip: 'Copy',
                visualDensity: VisualDensity.compact,
                onPressed: widget.onCopy,
                icon: OaIcons.icon(
                  OaIcons.copy,
                  size: 17,
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
              if (widget.onEdit != null)
                IconButton(
                  tooltip: 'Edit',
                  visualDensity: VisualDensity.compact,
                  onPressed: widget.onEdit,
                  icon: OaIcons.icon(
                    OaIcons.editMessage,
                    size: 17,
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
              if (widget.onRegenerate != null)
                IconButton(
                  tooltip: 'Regenerate',
                  visualDensity: VisualDensity.compact,
                  onPressed: widget.isBusy ? null : widget.onRegenerate,
                  icon: widget.isBusy
                      ? const SizedBox(
                          width: 15,
                          height: 15,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : OaIcons.icon(
                          OaIcons.refresh,
                          size: 17,
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                ),
            ],
          ),
      ],
    );

    if (useBubble) {
      content = Container(
        decoration: BoxDecoration(
          color: bubbleColor,
          borderRadius: BorderRadius.circular(24),
        ),
        padding: EdgeInsets.all(widget.compactMode ? 10 : 12),
        child: content,
      );
    } else {
      content = Padding(
        padding: EdgeInsets.symmetric(horizontal: widget.compactMode ? 2 : 4),
        child: content,
      );
    }

    return Align(
      alignment: widget.isUser ? Alignment.centerRight : Alignment.centerLeft,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 860),
        child: content,
      ),
    );
  }

  static String _formatTime(DateTime value) {
    final hours = value.hour.toString().padLeft(2, '0');
    final minutes = value.minute.toString().padLeft(2, '0');
    return '$hours:$minutes';
  }

  static _ParsedMessageContent _parseThinking(String text) {
    const startTag = '<think>';
    const endTag = '</think>';
    final startIndex = text.indexOf(startTag);
    if (startIndex == -1) {
      return _ParsedMessageContent(thinking: null, response: text);
    }
    final endIndex = text.indexOf(endTag, startIndex + startTag.length);
    if (endIndex == -1) {
      final thinking = text.substring(startIndex + startTag.length);
      final response = text.substring(0, startIndex);
      return _ParsedMessageContent(
        thinking: thinking.trim().isEmpty ? null : thinking.trim(),
        response: response.trim(),
      );
    }
    final thinking = text.substring(startIndex + startTag.length, endIndex);
    final response = (text.substring(0, startIndex) + text.substring(endIndex + endTag.length)).trim();
    return _ParsedMessageContent(
      thinking: thinking.trim().isEmpty ? null : thinking.trim(),
      response: response,
    );
  }

  static String? _extractImageUrl(String input) {
    final dataMatch = RegExp(
      r'data:image/[a-zA-Z0-9.+-]+;base64,[a-zA-Z0-9+/=\s]+',
      caseSensitive: false,
    ).firstMatch(input);
    if (dataMatch != null) {
      final candidate = dataMatch.group(0)?.replaceAll(RegExp(r'\s+'), '');
      if (candidate != null && candidate.isNotEmpty) {
        return candidate;
      }
    }

    final markdownMatch = RegExp(
      r'!\[[^\]]*\]\((https?://[^)\s]+)\)',
      caseSensitive: false,
    ).firstMatch(input);
    if (markdownMatch != null) {
      final candidate = markdownMatch.group(1);
      if (candidate != null && candidate.isNotEmpty) {
        return candidate;
      }
    }

    final trimmedInput = input.trim();
    final matches = RegExp(r'https?://[^\s]+').allMatches(input);
    for (final match in matches) {
      final candidate = _sanitizeImageUrl(match.group(0));
      if (candidate == null || candidate.isEmpty) {
        continue;
      }
      if (_looksLikeImageUrl(candidate) || trimmedInput == candidate) {
        return candidate;
      }
    }
    return null;
  }

  static bool _looksLikeImageUrl(String url) {
    final lower = url.toLowerCase();
    if (lower.contains('image.pollinations.ai')) {
      return true;
    }
    if (lower.contains('api.siliconflow.com') ||
        lower.contains('hypereal.cloud') ||
        lower.startsWith('data:image/')) {
      return true;
    }
    return lower.endsWith('.png') ||
        lower.endsWith('.jpg') ||
        lower.endsWith('.jpeg') ||
        lower.endsWith('.webp') ||
        lower.endsWith('.gif') ||
        lower.contains('.png?') ||
        lower.contains('.jpg?') ||
        lower.contains('.jpeg?') ||
        lower.contains('.webp?') ||
        lower.contains('.gif?') ||
        lower.contains('/images/');
  }

  static String? _sanitizeImageUrl(String? raw) {
    if (raw == null) {
      return null;
    }
    var candidate = raw.trim();
    while (candidate.isNotEmpty &&
        RegExp(r"""[)\],.;"'`]$""").hasMatch(candidate)) {
      candidate = candidate.substring(0, candidate.length - 1);
    }
    return candidate.trim();
  }

  static Widget _buildImageWidget(
    String source, {
    BoxFit fit = BoxFit.cover,
    required Widget Function(BuildContext context) errorBuilder,
  }) {
    return Image.network(
      source,
      fit: fit,
      errorBuilder: (context, error, stackTrace) => errorBuilder(context),
    );
  }

  static Future<void> _shareImageCard(BuildContext context, String imageUrl) async {
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                '🎨 Картка зображення OleksandrAi',
                style: Theme.of(sheetContext).textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 12),
              Container(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: Theme.of(sheetContext).colorScheme.primary, width: 2),
                ),
                clipBehavior: Clip.antiAlias,
                child: Column(
                  children: [
                    _buildImageWidget(
                      imageUrl,
                      fit: BoxFit.cover,
                      errorBuilder: (context) => const SizedBox(
                        height: 120,
                        child: Center(child: Icon(CupertinoIcons.photo)),
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                      color: Theme.of(sheetContext).colorScheme.surfaceContainerHighest,
                      child: Row(
                        children: [
                          const Text('⚡ Згенеровано в OleksandrAi', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 12)),
                          const Spacer(),
                          Text('oleksandrai.netlify.app', style: TextStyle(color: Theme.of(sheetContext).colorScheme.primary, fontSize: 12, fontWeight: FontWeight.bold)),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () async {
                        await Clipboard.setData(ClipboardData(text: '$imageUrl\n\nЗгенеровано за допомогою OleksandrAi: https://oleksandrai.netlify.app'));
                        if (sheetContext.mounted) {
                          Navigator.of(sheetContext).pop();
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('Посилання на соц-картку скопійовано!')),
                          );
                        }
                      },
                      icon: const Icon(CupertinoIcons.doc_on_doc, size: 16),
                      label: const Text('Скопіювати'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: () async {
                        await openExternalLink(imageUrl);
                        if (sheetContext.mounted) {
                          Navigator.of(sheetContext).pop();
                        }
                      },
                      icon: const Icon(CupertinoIcons.share, size: 16),
                      label: const Text('Відкрити картку'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  static Future<void> _openImagePreview(
    BuildContext context,
    String url,
  ) async {
    await showDialog<void>(
      context: context,
      builder: (context) => Dialog.fullscreen(
        child: Scaffold(
          appBar: AppBar(
            title: const Text('Image Preview'),
            actions: [
              IconButton(
                onPressed: () => Navigator.of(context).pop(),
                icon: const Icon(CupertinoIcons.xmark_circle),
              ),
            ],
          ),
          body: Center(
            child: InteractiveViewer(
              child: _buildImageWidget(
                url,
                fit: BoxFit.contain,
                errorBuilder: (context) =>
                    const Icon(CupertinoIcons.photo, size: 48),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _PickedAttachment {
  const _PickedAttachment({
    required this.name,
    required this.bytesBase64,
    required this.isImage,
    this.textContent,
  });

  final String name;
  final String bytesBase64;
  final bool isImage;
  final String? textContent;
}

class _DataImagePayload {
  const _DataImagePayload({required this.bytes, required this.extension});

  final List<int> bytes;
  final String extension;
}

class _GeminiEmptyState extends StatelessWidget {
  const _GeminiEmptyState({
    required this.name,
    required this.temporary,
    required this.appLanguage,
    this.hint,
    this.customGreeting,
    this.templates = const <String>[],
    this.onTemplateTap,
    this.sending = false,
    this.greetingIndex,
  });

  final String name;
  final bool temporary;
  final String appLanguage;
  final String? hint;
  final String? customGreeting;
  final List<String> templates;
  final ValueChanged<String>? onTemplateTap;
  final bool sending;
  final int? greetingIndex;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final width = MediaQuery.sizeOf(context).width;
    final titleSize = width < 390 ? 26.0 : 30.0;
    final greeting = customGreeting ?? _greetingFor(
      name,
      temporary: temporary,
      appLanguage: appLanguage,
      seedIndex: greetingIndex,
    );

    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: Image.asset(
                'assets/branding/logo_square.png',
                width: 46,
                height: 46,
                fit: BoxFit.cover,
                errorBuilder: (context, error, stackTrace) {
                  return Icon(
                    CupertinoIcons.sparkles,
                    size: 46,
                    color: scheme.primary,
                  );
                },
              ),
            ),
            const SizedBox(height: 22),
            Text(
              greeting,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                color: scheme.onSurface.withValues(alpha: .86),
                fontSize: titleSize,
                height: 1.18,
              ),
            ),
          ],
        ),
    );
  }

  static String _greetingFor(
    String name, {
    required bool temporary,
    required String appLanguage,
    int? seedIndex,
  }) {
    final isUk = appLanguage == 'uk';
    final items = temporary
        ? (isUk
            ? <String>[
                'Цей тимчасовий чат не збережеться в історії, $name',
                'Тимчасовий чат увімкнено, $name',
                'Запитуйте вільно в тимчасовому чаті, $name',
                'Тимчасовий режим готовий до роботи, $name',
              ]
            : <String>[
                'This temporary chat will not stay in history, $name',
                'Temporary chat is active, $name',
                'Ask freely in temporary mode, $name',
                'Temporary mode is ready, $name',
              ])
        : (isUk
            ? <String>[
                'Чим я можу допомогти вам сьогодні, $name?',
                'Що ми створимо сьогодні, $name?',
                'Готовий до роботи, $name',
                'Запитайте OleksandrAi, $name',
              ]
            : <String>[
                'How can I help you today, $name?',
                'What are we making, $name?',
                'Ready when you are, $name',
                'Ask OleksandrAi, $name',
              ]);
    final rawSeed = seedIndex ?? DateTime.now().millisecondsSinceEpoch;
    final index = rawSeed % items.length;
    return items[index];
  }
}

class _TemporaryChatGlyphPainter extends CustomPainter {
  const _TemporaryChatGlyphPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final stroke = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = size.width * .07
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final fill = Paint()
      ..color = color
      ..style = PaintingStyle.fill;

    final brimY = size.height * .34;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(size.width * .19, brimY, size.width * .62, size.height * .1),
        Radius.circular(size.width * .05),
      ),
      fill,
    );
    final hat = Path()
      ..moveTo(size.width * .34, brimY)
      ..lineTo(size.width * .41, size.height * .17)
      ..quadraticBezierTo(
        size.width * .5,
        size.height * .1,
        size.width * .59,
        size.height * .17,
      )
      ..lineTo(size.width * .66, brimY)
      ..close();
    canvas.drawPath(hat, fill);

    final lensRadius = size.width * .15;
    final left = Offset(size.width * .35, size.height * .62);
    final right = Offset(size.width * .65, size.height * .62);
    canvas.drawCircle(left, lensRadius, stroke);
    canvas.drawCircle(right, lensRadius, stroke);
    canvas.drawLine(
      Offset(left.dx + lensRadius, left.dy),
      Offset(right.dx - lensRadius, right.dy),
      stroke,
    );
    canvas.drawLine(
      Offset(size.width * .18, size.height * .59),
      Offset(left.dx - lensRadius, left.dy),
      stroke,
    );
    canvas.drawLine(
      Offset(right.dx + lensRadius, right.dy),
      Offset(size.width * .82, size.height * .59),
      stroke,
    );
  }

  @override
  bool shouldRepaint(covariant _TemporaryChatGlyphPainter oldDelegate) {
    return oldDelegate.color != color;
  }
}

class _InlineAppCameraSheet extends StatefulWidget {
  const _InlineAppCameraSheet();

  @override
  State<_InlineAppCameraSheet> createState() => _InlineAppCameraSheetState();
}

class _InlineAppCameraSheetState extends State<_InlineAppCameraSheet> {
  CameraController? _controller;
  List<CameraDescription> _cameras = const [];
  int _cameraIndex = 0;
  bool _initializing = true;
  bool _capturing = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _initCamera();
  }

  Future<void> _initCamera({int? cameraIndex}) async {
    setState(() {
      _initializing = true;
      _error = null;
    });
    await _controller?.dispose();
    _controller = null;
    try {
      _cameras = await availableCameras();
      if (_cameras.isEmpty) {
        throw CameraException('no_camera', 'No cameras found');
      }
      final index = (cameraIndex ?? _cameraIndex).clamp(0, _cameras.length - 1);
      final controller = CameraController(
        _cameras[index],
        ResolutionPreset.high,
        enableAudio: false,
        imageFormatGroup: ImageFormatGroup.jpeg,
      );
      await controller.initialize();
      if (!mounted) {
        await controller.dispose();
        return;
      }
      setState(() {
        _cameraIndex = index;
        _controller = controller;
        _initializing = false;
      });
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _error = error.toString();
        _initializing = false;
      });
    }
  }

  Future<void> _flipCamera() async {
    if (_cameras.length < 2) {
      return;
    }
    await _initCamera(cameraIndex: (_cameraIndex + 1) % _cameras.length);
  }

  Future<void> _capture() async {
    final controller = _controller;
    if (controller == null || !controller.value.isInitialized || _capturing) {
      return;
    }
    setState(() => _capturing = true);
    try {
      final file = await controller.takePicture();
      if (mounted) {
        Navigator.of(context).pop(file);
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not capture photo: $error')),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _capturing = false);
      }
    }
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final height = MediaQuery.sizeOf(context).height * 0.5;
    return SizedBox(
      height: height,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: Column(
          children: [
            Expanded(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(24),
                child: ColoredBox(
                  color: scheme.surfaceContainerHighest,
                  child: _buildPreview(),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                IconButton.filledTonal(
                  tooltip: 'Flip camera',
                  onPressed:
                      _cameras.length < 2 || _initializing ? null : _flipCamera,
                  icon: const Icon(Icons.cameraswitch_rounded),
                ),
                const Spacer(),
                FilledButton(
                  onPressed: _initializing || _capturing || _controller == null
                      ? null
                      : _capture,
                  child: _capturing
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Text('Take photo'),
                ),
                const Spacer(),
                IconButton.filledTonal(
                  tooltip: 'Close',
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(CupertinoIcons.xmark),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPreview() {
    if (_initializing) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text('Camera unavailable.\n$_error', textAlign: TextAlign.center),
        ),
      );
    }
    final controller = _controller;
    if (controller == null || !controller.value.isInitialized) {
      return const Center(child: CircularProgressIndicator());
    }
    return CameraPreview(controller);
  }
}
