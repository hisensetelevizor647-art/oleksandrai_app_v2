import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme/oa_theme_tokens.dart';
import '../../../core/localization/app_strings.dart';
import '../../../core/enums/app_mode.dart';
import '../../../core/enums/chat_session_mode.dart';
import '../../../core/models/ai_model_profile.dart';
import '../../../shared/models/app_message.dart';
import '../../../shared/models/chat_folders_state.dart';
import '../../../shared/models/chat_thread.dart';
import '../../../shared/providers/app_bootstrap_provider.dart';
import '../../../shared/providers/chat_folders_provider.dart';
import '../../../shared/providers/message_store_provider.dart';
import '../../../shared/providers/chat_threads_provider.dart';
import '../../../shared/providers/work_threads_provider.dart';
import '../../../shared/widgets/neural_spark_icon.dart';
import '../../../shared/widgets/mode_switch_popup.dart';
import '../../../shared/widgets/model_picker_sheet.dart';

const _folderIconOptions = <String, IconData>{
  'folder': CupertinoIcons.folder,
  'work': CupertinoIcons.briefcase,
  'school': CupertinoIcons.book,
  'rocket': CupertinoIcons.paperplane,
  'favorite': CupertinoIcons.heart,
  'code': CupertinoIcons.chevron_left_slash_chevron_right,
};

IconData _folderIconData(String iconKey) {
  return _folderIconOptions[iconKey] ?? CupertinoIcons.folder;
}

class AppShell extends ConsumerStatefulWidget {
  const AppShell({super.key, required this.mode, required this.child});

  final AppMode mode;
  final Widget child;

  @override
  ConsumerState<AppShell> createState() => _AppShellState();
}

class _AppShellState extends ConsumerState<AppShell> {
  bool railExtended = true;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _consumeOpenRouteIntent();
    });
  }

  Future<void> _consumeOpenRouteIntent() async {
    if (!mounted) {
      return;
    }
    final service = ref.read(assistantIntegrationServiceProvider);
    final payload = await service.readPendingIntentPayload();
    if (!mounted || payload == null) {
      return;
    }
    final type = (payload['type'] ?? '').toString();
    if (type == 'open_chat_prompt') {
      if (widget.mode != AppMode.chat) {
        context.go(AppMode.chat.route);
      }
      return;
    }
    if (type != 'open_route') {
      return;
    }
    final route = (payload['route'] ?? '').toString().trim();
    if (route.isEmpty) {
      return;
    }
    final oauthToken = (payload['oauthToken'] ?? '').toString().trim();
    final oauthConnectorId = (payload['oauthConnectorId'] ?? '')
        .toString()
        .trim();
    final openVoicePanel = payload['openVoicePanel'] == true;
    final startScreenshot = payload['startScreenshot'] == true;
    if (openVoicePanel) {
      ref.read(chatVoicePanelRequestProvider.notifier).state++;
    }
    if (startScreenshot) {
      ref.read(chatScreenshotRequestProvider.notifier).state++;
    }
    if (oauthToken.isNotEmpty && oauthConnectorId.isNotEmpty) {
      await setMcpConnectorToken(
        ref,
        connectorId: oauthConnectorId,
        token: oauthToken,
      );
      await setActiveMcpConnector(ref, oauthConnectorId);
    }
    await service.clearPendingIntentPayload();
    if (!mounted) {
      return;
    }
    final normalizedRoute = route == AppMode.voice.route ? AppMode.chat.route : route;
    context.go(normalizedRoute);
  }

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final isDesktop = width >= 980;
    final isTablet = width >= 740 && width < 980;
    const railModes = <AppMode>[
      AppMode.chat,
      AppMode.work,
      AppMode.code,
      AppMode.images,
      AppMode.search,
      AppMode.translator,
      AppMode.alexander,
      AppMode.history,
      AppMode.settings,
    ];

    if (!isDesktop && !isTablet) {
      final appLanguage = ref.watch(appLanguageProvider);
      final sidebarPanelMode = ref.watch(sidebarPanelModeProvider);
      final foldersState =
          ref.watch(chatFoldersProvider).value ?? ChatFoldersState.empty;
      final chatThreadsState =
          ref.watch(chatThreadsProvider).value ?? ChatThreadsState.empty;
      final workThreadsState =
          ref.watch(workThreadsProvider).value ?? ChatThreadsState.empty;
      final activeThreads = widget.mode == AppMode.work
          ? workThreadsState.threads
          : chatThreadsState.threads;
      final activeThreadId = widget.mode == AppMode.work
          ? workThreadsState.activeThreadId
          : chatThreadsState.activeThreadId;

      return Scaffold(
        appBar: _buildMobileTopBar(context),
        drawer: _MobileModeDrawer(
          currentMode: widget.mode,
          chatThreads: activeThreads,
          activeThreadId: activeThreadId,
          pinnedThreadIds: foldersState.pinnedMessageIds,
          foldersState: foldersState,
          appLanguage: appLanguage,
          panelMode: sidebarPanelMode,
          onNavigate: (mode) {
            Navigator.of(context).pop();
            context.go(mode.route);
          },
          onClose: () => Navigator.of(context).pop(),
          onNewChat: () async {
            Navigator.of(context).pop();
            await _handleNewChat(context);
          },
          onTemporaryChat: () async {
            Navigator.of(context).pop();
            await _startTemporaryChatFromTopBar();
          },
          temporaryChatActive:
              ref.watch(chatSessionModeProvider) == ChatSessionMode.temporary,
          onOpenThread: (threadId) async {
            Navigator.of(context).pop();
            if (widget.mode == AppMode.work) {
              await ref
                  .read(workThreadsProvider.notifier)
                  .activateThread(threadId);
              if (!mounted) {
                return;
              }
              context.go(AppMode.work.route);
            } else {
              await ref
                  .read(chatThreadsProvider.notifier)
                  .activateThread(threadId);
              if (!mounted) {
                return;
              }
              context.go(AppMode.chat.route);
            }
          },
          onTogglePinnedThread: (threadId) async {
            await ref.read(chatFoldersProvider.notifier).togglePinned(threadId);
          },
          onDeleteThread: (threadId) async {
            if (widget.mode == AppMode.work) {
              await ref.read(workThreadsProvider.notifier).deleteThread(threadId);
            } else {
              await ref.read(chatThreadsProvider.notifier).deleteThread(threadId);
            }
          },
          onRenameThread: (threadId, newTitle) async {
            if (widget.mode == AppMode.work) {
              await ref.read(workThreadsProvider.notifier).renameThread(threadId, newTitle);
            } else {
              await ref.read(chatThreadsProvider.notifier).renameThread(threadId, newTitle);
            }
          },
          onCreateProjectFolder: (name, icon) async {
            await ref
                .read(chatFoldersProvider.notifier)
                .createFolder(name, icon: icon);
          },
          onAssignThreadToFolder: (threadId, folderId) async {
            await ref
                .read(chatFoldersProvider.notifier)
                .assignMessageToFolder(messageId: threadId, folderId: folderId);
          },
          onRemoveThreadFromFolder: (threadId) async {
            await ref
                .read(chatFoldersProvider.notifier)
                .removeMessageFromFolder(threadId);
          },
          onDeleteProjectFolder: (folderId) async {
            await ref.read(chatFoldersProvider.notifier).deleteFolder(folderId);
          },
          onPinThreadToHome: (threadId, title) async {
            final ok = await ref
                .read(assistantIntegrationServiceProvider)
                .createPinnedChatShortcut(threadId: threadId, title: title);
            if (!context.mounted) {
              return;
            }
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(
                  ok
                      ? 'Chat shortcut pin request sent.'
                      : 'Unable to pin shortcut on this device.',
                ),
              ),
            );
          },
        ),
        body: widget.child,
      );
    }

    final history = _historyForCurrentMode(ref);
    final showHistoryRail =
        widget.mode != AppMode.history && history.isNotEmpty;
    final tokens = Theme.of(context).extension<OaThemeTokens>();
    final sidePadding = railExtended ? 12.0 : 8.0;
    final trailingWidth = showHistoryRail ? 290.0 : 0.0;

    return Scaffold(
      appBar: _buildDesktopTopBar(context),
      body: Row(
        children: [
          AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            curve: Curves.easeOutCubic,
            width: railExtended
                ? (tokens?.sidebarExpandedWidth ?? 286)
                : (tokens?.sidebarCollapsedWidth ?? 76),
            padding: EdgeInsets.symmetric(horizontal: sidePadding, vertical: 8),
            child: NavigationRail(
              extended: railExtended,
              minExtendedWidth: tokens?.sidebarExpandedWidth ?? 286,
              selectedIndex: railModes.contains(widget.mode)
                  ? railModes.indexOf(widget.mode)
                  : null,
              onDestinationSelected: (index) {
                context.go(railModes[index].route);
              },
              leading: Column(
                children: [
                  const SizedBox(height: 4),
                  _LogoBadge(compact: !railExtended),
                  const SizedBox(height: 12),
                  const SizedBox(height: 8),
                  IconButton(
                    tooltip: railExtended ? 'Collapse' : 'Expand',
                    onPressed: () =>
                        setState(() => railExtended = !railExtended),
                    icon: AppSvgIcons.icon(
                      railExtended
                          ? AppSvgIcons.sidebarCloseSvg
                          : AppSvgIcons.sidebarOpenSvg,
                      size: 22,
                    ),
                  ),
                ],
              ),
              destinations: railModes
                  .map(
                    (mode) => NavigationRailDestination(
                      icon: _PremiumModeGlyph(icon: mode.icon, active: false),
                      selectedIcon: _PremiumModeGlyph(
                        icon: mode.selectedIcon,
                        active: true,
                      ),
                      label: Text(mode.title),
                    ),
                  )
                  .toList(growable: false),
            ),
          ),
          VerticalDivider(
            width: 1,
            color: Theme.of(
              context,
            ).colorScheme.outlineVariant.withValues(alpha: 0.55),
          ),
          Expanded(
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              curve: Curves.easeOutCubic,
              color: Theme.of(context).colorScheme.surface,
              child: widget.child,
            ),
          ),
          if (showHistoryRail) ...[
            VerticalDivider(
              width: 1,
              color: Theme.of(
                context,
              ).colorScheme.outlineVariant.withValues(alpha: 0.55),
            ),
            SizedBox(
              width: trailingWidth,
              child: _HistoryRail(mode: widget.mode, records: history),
            ),
          ],
        ],
      ),
    );
  }

  PreferredSizeWidget _buildMobileTopBar(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final lang = ref.watch(appLanguageProvider);
    final t = (String key) => AppStrings.of(key, lang);
    final temporaryActive =
        ref.watch(chatSessionModeProvider) == ChatSessionMode.temporary;
    final chatState = ref.watch(chatThreadsProvider).value;
    final activeThread = chatState?.activeThread;
    final chatMessages =
        ref.watch(chatMessageStoreProvider).value ?? const <AppMessage>[];
    final tempMessages = ref.watch(temporaryMessagesProvider);
    final activeChatIsEmpty =
        widget.mode == AppMode.chat &&
        chatMessages.isEmpty &&
        tempMessages.isEmpty &&
        ((activeThread?.messages.isEmpty ?? true) &&
            (activeThread?.preview.trim().isEmpty ?? true));
    final activeChatHasMessages =
        widget.mode == AppMode.chat && !activeChatIsEmpty;

    return AppBar(
      toolbarHeight: 58,
      titleSpacing: 0,
      backgroundColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      leadingWidth: 54,
      leading: Padding(
        padding: const EdgeInsets.only(left: 8),
        child: Center(
          child: Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: scheme.surfaceContainerLowest.withValues(alpha: 0.85),
              shape: BoxShape.circle,
            ),
            child: Builder(
              builder: (barContext) => IconButton(
                tooltip: t('top_menu'),
                padding: EdgeInsets.zero,
                onPressed: () => Scaffold.of(barContext).openDrawer(),
                icon: Icon(Icons.menu_rounded, size: 22, color: scheme.onSurface),
              ),
            ),
          ),
        ),
      ),
      title: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          ClipOval(
            child: Image.asset(
              'assets/branding/logo_square.png',
              width: 22,
              height: 22,
              fit: BoxFit.cover,
            ),
          ),
          const SizedBox(width: 7),
          const Flexible(
            child: Text(
              'OleksandrAi',
              style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
      actions: [
        Padding(
          padding: const EdgeInsets.only(right: 8),
          child: Center(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 3),
              decoration: BoxDecoration(
                color: scheme.surfaceContainerLowest.withValues(alpha: 0.88),
                borderRadius: BorderRadius.circular(999),
                border: Border.all(
                  color: scheme.outlineVariant.withValues(alpha: 0.35),
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    tooltip: t('top_back_to_chat'),
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints.tightFor(width: 34, height: 34),
                    onPressed: () => context.go(AppMode.chat.route),
                    icon: AppSvgIcons.icon(
                      AppSvgIcons.backToChatSvg,
                      size: 18,
                      color: widget.mode == AppMode.chat
                          ? scheme.primary
                          : scheme.onSurface,
                    ),
                  ),
                  IconButton(
                    tooltip: t('top_guide'),
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints.tightFor(width: 34, height: 34),
                    onPressed: () => _openGuideSheet(context),
                    icon: Icon(
                      Icons.menu_book_outlined,
                      size: 18,
                      color: scheme.onSurface,
                    ),
                  ),
                  IconButton(
                    tooltip: t('sidebar_temporary_chat'),
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints.tightFor(width: 34, height: 34),
                    onPressed: _startTemporaryChatFromTopBar,
                    icon: Icon(
                      Icons.visibility_off_outlined,
                      size: 18,
                      color: temporaryActive ? scheme.primary : scheme.onSurface,
                    ),
                  ),
                  IconButton(
                    tooltip: t('top_widgets'),
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints.tightFor(width: 34, height: 34),
                    onPressed: () => context.go(AppMode.widgets.route),
                    icon: Icon(
                      Icons.widgets_outlined,
                      size: 18,
                      color: widget.mode == AppMode.widgets
                          ? scheme.primary
                          : scheme.onSurface,
                    ),
                  ),
                  if (activeChatHasMessages)
                    PopupMenuButton<String>(
                      tooltip: t('sidebar_chat'),
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints.tightFor(width: 32, height: 34),
                      icon: Icon(
                        CupertinoIcons.ellipsis_circle,
                        size: 19,
                        color: scheme.onSurface,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                      color: scheme.surfaceContainerHigh,
                      elevation: 6,
                      onSelected: _handleChatMoreAction,
                      itemBuilder: (context) => [
                        PopupMenuItem(
                          value: 'pin_home',
                          child: Row(
                            children: [
                              Icon(Icons.push_pin_outlined, size: 20, color: scheme.onSurface),
                              const SizedBox(width: 12),
                              const Text('Додати на екран'),
                            ],
                          ),
                        ),
                        PopupMenuItem(
                          value: 'rename',
                          child: Row(
                            children: [
                              Icon(Icons.drive_file_rename_outline_rounded, size: 20, color: scheme.onSurface),
                              const SizedBox(width: 12),
                              Text(t('sidebar_rename_chat')),
                            ],
                          ),
                        ),
                        const PopupMenuItem(
                          value: 'compare',
                          child: Row(
                            children: [
                              Icon(CupertinoIcons.arrow_right_arrow_left, size: 20),
                              SizedBox(width: 12),
                              Text('Порівняти дві моделі'),
                            ],
                          ),
                        ),
                        PopupMenuItem(
                          value: 'delete',
                          child: Row(
                            children: [
                              Icon(Icons.delete_outline_rounded, size: 20, color: scheme.error),
                              const SizedBox(width: 12),
                              Text(t('common_delete'), style: TextStyle(color: scheme.error)),
                            ],
                          ),
                        ),
                      ],
                    ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  Future<void> _openGuideSheet(BuildContext context) async {
    final lang = ref.read(appLanguageProvider);
    final t = (String key) => AppStrings.of(key, lang);
    final scheme = Theme.of(context).colorScheme;
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheetCtx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 4, 18, 18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                t('guide_title'),
                style: Theme.of(sheetCtx).textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                t('guide_subtitle'),
                style: Theme.of(sheetCtx).textTheme.bodySmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 12),
              for (final item in [
                (Icons.chat_bubble_outline_rounded, t('guide_chat_desc'), AppMode.chat),
                (CupertinoIcons.briefcase, t('guide_work_desc'), AppMode.work),
                (Icons.code_rounded, t('guide_code_desc'), AppMode.code),
                (CupertinoIcons.checkmark_seal, t('guide_tests_desc'), AppMode.test),
                (Icons.translate_rounded, t('guide_translator_desc'), AppMode.translator),
              ])
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: CircleAvatar(
                    radius: 18,
                    backgroundColor: scheme.primaryContainer.withValues(alpha: 0.55),
                    child: Icon(item.$1, size: 18, color: scheme.primary),
                  ),
                  title: Text(item.$2, style: const TextStyle(fontSize: 13)),
                  onTap: () {
                    Navigator.of(sheetCtx).pop();
                    context.go(item.$3.route);
                  },
                ),
            ],
          ),
        ),
      ),
    );
  }

  PreferredSizeWidget _buildDesktopTopBar(BuildContext context) {
    final user = ref.watch(authUserProvider);
    final compactMode = ref.watch(compactModeProvider);
    final assistantMode = ref.watch(assistantModeProvider);
    ref.watch(selectedModelProvider);
    ref.watch(modelProfilesProvider);
    const modeItems = <AppMode>[
      AppMode.chat,
      AppMode.images,
      AppMode.search,
      AppMode.translator,
      AppMode.alexander,
      AppMode.history,
      AppMode.settings,
    ];
    final modelLabel = _selectedModelLabel();

    return AppBar(
      titleSpacing: 14,
      title: Row(
        children: [
          ClipOval(
            child: Image.asset(
              'assets/branding/logo_square.png',
              width: 28,
              height: 28,
              fit: BoxFit.cover,
            ),
          ),
          const SizedBox(width: 10),
          const Text('OleksandrAi v2'),
          if (widget.mode == AppMode.chat ||
              widget.mode == AppMode.learn) ...[
            const SizedBox(width: 12),
            OutlinedButton.icon(
              onPressed: () => _openModelPickerMenu(context),
              icon: const Icon(CupertinoIcons.slider_horizontal_3, size: 16),
              label: Text(modelLabel),
            ),
          ],
        ],
      ),
      actions: [
        PopupMenuButton<AppMode>(
          tooltip: 'Switch mode',
          initialValue: modeItems.contains(widget.mode)
              ? widget.mode
              : AppMode.chat,
          onSelected: (mode) => context.go(mode.route),
          itemBuilder: (context) => modeItems
              .map(
                (mode) => PopupMenuItem(
                  value: mode,
                  child: Row(
                    children: [
                      Icon(
                        mode == widget.mode ? mode.selectedIcon : mode.icon,
                        size: 18,
                      ),
                      const SizedBox(width: 8),
                      Text(mode.title),
                    ],
                  ),
                ),
              )
              .toList(growable: false),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Chip(
              avatar: Icon(widget.mode.selectedIcon, size: 18),
              label: Text(widget.mode.title),
            ),
          ),
        ),
        IconButton(
          tooltip: 'New chat',
          onPressed: () => _handleNewChat(context),
          icon: const Icon(CupertinoIcons.plus_bubble),
        ),
        IconButton(
          tooltip: 'Widgets',
          onPressed: () => context.go(AppMode.widgets.route),
          icon: Icon(
            widget.mode == AppMode.widgets
                ? AppMode.widgets.selectedIcon
                : AppMode.widgets.icon,
          ),
        ),
        IconButton(
          tooltip: compactMode ? 'Disable compact mode' : 'Enable compact mode',
          onPressed: () =>
              ref.read(compactModeProvider.notifier).state = !compactMode,
          icon: Icon(
            compactMode
                ? CupertinoIcons.list_bullet
                : CupertinoIcons.square_grid_2x2,
          ),
        ),
        IconButton(
          tooltip: assistantMode
              ? 'Disable assistant mode'
              : 'Enable assistant mode',
          onPressed: () =>
              ref.read(assistantModeProvider.notifier).state = !assistantMode,
          icon: Icon(
            assistantMode ? CupertinoIcons.sparkles : CupertinoIcons.circle,
          ),
        ),
        IconButton(
          tooltip: 'Toggle theme',
          onPressed: () => ref.read(themeModeProvider.notifier).toggle(),
          icon: Icon(
            Theme.of(context).brightness == Brightness.dark
                ? CupertinoIcons.sun_max
                : CupertinoIcons.moon,
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(right: 6),
          child: IconButton(
            tooltip: 'Account',
            onPressed: () => _openAccountSheet(context),
            icon: CircleAvatar(
              radius: 16,
              backgroundColor: Theme.of(
                context,
              ).colorScheme.secondaryContainer.withValues(alpha: 0.65),
              child: Text(
                user?.initial ?? 'OA',
                style: TextStyle(
                  fontSize: 11,
                  color: Theme.of(context).colorScheme.onSecondaryContainer,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Future<void> _openAccountSheet(BuildContext context) async {
    final authRepository = ref.read(authRepositoryProvider);
    final authUser = ref.read(authUserProvider);
    final usage = await authRepository.getUsageCount();
    final limited = await authRepository.isLimited();

    if (!mounted) {
      return;
    }

    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  authUser == null
                      ? 'Guest mode'
                      : 'Signed in as ${authUser.displayName}',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 6),
                Text(authUser?.email ?? 'Sign in to unlock higher limits.'),
                const SizedBox(height: 10),
                Text('Used requests: $usage'),
                Text('Limit status: ${limited ? 'limited' : 'available'}'),
                const SizedBox(height: 14),
                Row(
                  children: [
                    if (authUser == null)
                      FilledButton.icon(
                        onPressed: () {
                          Navigator.of(sheetContext).pop();
                          context.push('/auth');
                        },
                        icon: const Icon(
                          CupertinoIcons.person_crop_circle_badge_plus,
                        ),
                        label: const Text('Sign in'),
                      )
                    else
                      OutlinedButton.icon(
                        onPressed: () async {
                          Navigator.of(sheetContext).pop();
                          await ref.read(authRepositoryProvider).signOut();
                          await refreshAuthUser(ref);
                        },
                        icon: const Icon(CupertinoIcons.escape),
                        label: const Text('Sign out'),
                      ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> _handleNewChat(BuildContext context) async {
    final sessionMode = ref.read(chatSessionModeProvider);
    switch (widget.mode) {
      case AppMode.work:
        await ref.read(workThreadsProvider.notifier).startNewThread();
        return;
      case AppMode.code:
        await ref.read(codeMessageStoreProvider.notifier).clear();
        return;
      case AppMode.images:
        ref.read(imageStudioResetCounterProvider.notifier).state++;
        return;
      case AppMode.search:
        ref.read(searchResetCounterProvider.notifier).state++;
        return;
      case AppMode.translator:
        ref.read(translatorResetCounterProvider.notifier).state++;
        return;
      case AppMode.learn:
        await ref.read(learnMessageStoreProvider.notifier).clear();
        return;
      case AppMode.test:
        ref.read(testStudioResetCounterProvider.notifier).state++;
        return;
      case AppMode.alexander:
        await ref.read(alexanderMessageStoreProvider.notifier).clear();
        return;
      default:
        break;
    }

    if (sessionMode == ChatSessionMode.temporary) {
      ref.read(chatSessionModeProvider.notifier).state =
          ChatSessionMode.persistent;
      ref.read(chatResetCounterProvider.notifier).state++;
      await ref.read(chatThreadsProvider.notifier).startNewThread();
    } else {
      await ref.read(chatThreadsProvider.notifier).startNewThread();
    }

    if (mounted && widget.mode != AppMode.chat) {
      context.go(widget.mode.route);
    }
  }

  Future<void> _startTemporaryChatFromTopBar() async {
    ref.read(chatSessionModeProvider.notifier).state =
        ChatSessionMode.temporary;
    ref.read(chatResetCounterProvider.notifier).state++;
    if (mounted && widget.mode != AppMode.chat) {
      context.go(AppMode.chat.route);
    }
  }

  Future<void> _handleChatMoreAction(String value) async {
    if (value == 'pin_home') {
      await _pinActiveChatToHome();
      return;
    }
    if (value == 'rename') {
      final state = ref.read(chatThreadsProvider).value ?? ChatThreadsState.empty;
      final thread = state.activeThread;
      if (thread != null) {
        final ctrl = TextEditingController(text: thread.title);
        final newTitle = await showDialog<String>(
          context: context,
          builder: (dialogCtx) => AlertDialog(
            title: const Text('Перейменувати чат'),
            content: TextField(
              controller: ctrl,
              autofocus: true,
              decoration: const InputDecoration(hintText: 'Введіть назву чату'),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(dialogCtx).pop(),
                child: const Text('Скасувати'),
              ),
              FilledButton(
                onPressed: () => Navigator.of(dialogCtx).pop(ctrl.text.trim()),
                child: const Text('Зберегти'),
              ),
            ],
          ),
        );
        if (newTitle != null && newTitle.isNotEmpty) {
          await ref.read(chatThreadsProvider.notifier).renameThread(thread.id, newTitle);
        }
      }
      return;
    }
    if (value == 'delete') {
      final state = ref.read(chatThreadsProvider).value ?? ChatThreadsState.empty;
      final thread = state.activeThread;
      if (thread != null) {
        final confirmed = await showDialog<bool>(
          context: context,
          builder: (dialogCtx) => AlertDialog(
            title: const Text('Видалити чат?'),
            content: Text('Ви впевнені, що хочете видалити "${thread.title}"?'),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(dialogCtx).pop(false),
                child: const Text('Скасувати'),
              ),
              FilledButton(
                style: FilledButton.styleFrom(backgroundColor: Theme.of(context).colorScheme.error),
                onPressed: () => Navigator.of(dialogCtx).pop(true),
                child: const Text('Видалити'),
              ),
            ],
          ),
        );
        if (confirmed == true) {
          await ref.read(chatThreadsProvider.notifier).deleteThread(thread.id);
        }
      }
      return;
    }
    if (value == 'compare') {
      ref.read(chatCompareRequestCounterProvider.notifier).state++;
      if (mounted && widget.mode != AppMode.chat) {
        context.go(AppMode.chat.route);
      }
      return;
    }
    if (value == 'jump') {
      ref.read(chatTimelineJumpRequestCounterProvider.notifier).state++;
      if (mounted && widget.mode != AppMode.chat) {
        context.go(AppMode.chat.route);
      }
    }
  }

  Future<void> _pinActiveChatToHome() async {
    final state = ref.read(chatThreadsProvider).value ?? ChatThreadsState.empty;
    final thread = state.activeThread;
    if (thread == null ||
        (thread.messages.isEmpty && thread.preview.trim().isEmpty)) {
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Open a chat with messages first.')),
      );
      return;
    }
    final ok = await ref
        .read(assistantIntegrationServiceProvider)
        .createPinnedChatShortcut(threadId: thread.id, title: thread.title);
    if (!mounted) {
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          ok
              ? 'Chat shortcut pin request sent.'
              : 'Unable to pin shortcut on this device.',
        ),
      ),
    );
  }

  List<AppMessage> _historyForCurrentMode(WidgetRef ref) {
    switch (widget.mode) {
      case AppMode.chat:
        return ref.watch(chatMessageStoreProvider).value ?? const [];
      case AppMode.work:
        return ref.watch(workMessageStoreProvider).value ?? const [];
      case AppMode.code:
        return ref.watch(codeMessageStoreProvider).value ?? const [];
      case AppMode.learn:
        return ref.watch(learnMessageStoreProvider).value ?? const [];
      case AppMode.alexander:
        return ref.watch(alexanderMessageStoreProvider).value ?? const [];
      default:
        return const [];
    }
  }

  String _selectedModelLabel() {
    final selectedId = ref.read(selectedModelProvider);
    final profiles = ref.read(modelProfilesProvider);
    final selected = AiModelProfile.byId(selectedId, profiles: profiles);
    return selected.displayName;
  }

  String _selectedModeModelLabel() {
    if (widget.mode == AppMode.images) {
      final value = ref.read(selectedImageModelProvider).trim();
      if (value.isEmpty) {
        return 'Image';
      }
      return '${value.substring(0, 1).toUpperCase()}${value.substring(1)}';
    }
    return _selectedModelLabel();
  }

  Future<void> _openModelPickerMenu(BuildContext context) async {
    final selectedId = ref.read(selectedModelProvider);
    final profiles = ref.read(modelProfilesProvider);

    await ModelPickerSheet.show(
      context,
      selectedId: selectedId,
      profiles: profiles,
      onSelected: (picked) {
        if (picked.trim().isEmpty) return;
        ref.read(selectedModelProvider.notifier).state = picked;
        ref.read(parityStorageProvider).setAiMode(picked);
      },
    );
  }

  Future<void> _openImageModelPickerMenu(BuildContext context) async {
    final selectedId = ref.read(selectedImageModelProvider);
    final options = ref.read(imageModeOptionsProvider);
    final top = MediaQuery.paddingOf(context).top + kToolbarHeight;

    final picked = await showMenu<String>(
      context: context,
      position: RelativeRect.fromLTRB(14, top, 14, 14),
      items: options
          .map(
            (option) => PopupMenuItem<String>(
              value: option,
              child: Row(
                children: [
                  Icon(
                    option == selectedId
                        ? CupertinoIcons.checkmark_circle_fill
                        : CupertinoIcons.circle,
                    size: 18,
                  ),
                  const SizedBox(width: 10),
                  Flexible(
                    child: Text(
                      option.isEmpty
                          ? option
                          : '${option.substring(0, 1).toUpperCase()}${option.substring(1)}',
                    ),
                  ),
                ],
              ),
            ),
          )
          .toList(growable: false),
    );
    if (picked == null || picked.trim().isEmpty) {
      return;
    }
    ref.read(selectedImageModelProvider.notifier).state = picked;
    await ref.read(parityStorageProvider).setImageMode(picked);
  }
}

class _HistoryRail extends StatelessWidget {
  const _HistoryRail({required this.mode, required this.records});

  final AppMode mode;
  final List<AppMessage> records;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 10, 10, 14),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(
                    CupertinoIcons.clock,
                    size: 18,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                  const SizedBox(width: 6),
                  Text('${mode.title} history'),
                ],
              ),
              const SizedBox(height: 10),
              Expanded(
                child: ListView.separated(
                  itemCount: records.length.clamp(0, 28),
                  separatorBuilder: (_, _) => const SizedBox(height: 8),
                  itemBuilder: (context, index) {
                    final item = records.reversed.toList(
                      growable: false,
                    )[index];
                    return Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(24),
                        color: Theme.of(context)
                            .colorScheme
                            .surfaceContainerHighest
                            .withValues(alpha: 0.32),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            item.role.toUpperCase(),
                            style: Theme.of(context).textTheme.labelSmall,
                          ),
                          const SizedBox(height: 4),
                          Text(
                            item.content,
                            maxLines: 3,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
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
  }
}

class _MobileModeDrawer extends StatelessWidget {
  const _MobileModeDrawer({
    required this.currentMode,
    required this.chatThreads,
    required this.activeThreadId,
    required this.pinnedThreadIds,
    required this.foldersState,
    required this.appLanguage,
    required this.panelMode,
    required this.onNavigate,
    required this.onClose,
    required this.onNewChat,
    required this.onTemporaryChat,
    required this.temporaryChatActive,
    required this.onOpenThread,
    required this.onTogglePinnedThread,
    required this.onDeleteThread,
    this.onRenameThread,
    required this.onCreateProjectFolder,
    required this.onAssignThreadToFolder,
    required this.onRemoveThreadFromFolder,
    required this.onDeleteProjectFolder,
    required this.onPinThreadToHome,
  });

  final AppMode currentMode;
  final List<ChatThread> chatThreads;
  final String activeThreadId;
  final Set<String> pinnedThreadIds;
  final ChatFoldersState foldersState;
  final String appLanguage;
  final String panelMode;
  final ValueChanged<AppMode> onNavigate;
  final void Function() onClose;
  final void Function() onNewChat;
  final void Function() onTemporaryChat;
  final bool temporaryChatActive;
  final Future<void> Function(String threadId) onOpenThread;
  final Future<void> Function(String threadId) onTogglePinnedThread;
  final Future<void> Function(String threadId) onDeleteThread;
  final Future<void> Function(String threadId, String newTitle)? onRenameThread;
  final Future<void> Function(String folderName, String icon)
  onCreateProjectFolder;
  final Future<void> Function(String threadId, String folderId)
  onAssignThreadToFolder;
  final Future<void> Function(String threadId) onRemoveThreadFromFolder;
  final Future<void> Function(String folderId) onDeleteProjectFolder;
  final Future<void> Function(String threadId, String title) onPinThreadToHome;

  @override
  Widget build(BuildContext context) {
    final t = (String key) => AppStrings.of(key, appLanguage);

    Future<void> showRenameDialog(BuildContext ctx, ChatThread thread) async {
      final controller = TextEditingController(text: thread.title);
      final confirmed = await showDialog<bool>(
        context: ctx,
        builder: (dialogCtx) => AlertDialog(
          title: Text(t('sidebar_rename_chat')),
          content: TextField(
            controller: controller,
            autofocus: true,
            decoration: InputDecoration(hintText: t('sidebar_rename_hint')),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogCtx).pop(false),
              child: Text(t('common_cancel')),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogCtx).pop(true),
              child: Text(t('common_save')),
            ),
          ],
        ),
      );
      if (confirmed == true && controller.text.trim().isNotEmpty) {
        await onRenameThread?.call(thread.id, controller.text.trim());
      }
    }

    final sortedThreads = [...chatThreads]
      ..sort((a, b) {
        final aPinned = pinnedThreadIds.contains(a.id);
        final bPinned = pinnedThreadIds.contains(b.id);
        if (aPinned != bPinned) {
          return aPinned ? -1 : 1;
        }
        return b.updatedAt.compareTo(a.updatedAt);
      });
    final unassignedThreads = sortedThreads
        .where(
          (thread) => !foldersState.messageFolderById.containsKey(thread.id),
        )
        .toList(growable: false);
    final width = MediaQuery.sizeOf(context).width;
    final drawerWidth = panelMode == 'overlay' ? width * .86 : width;
    return Drawer(
      width: drawerWidth,
      shape: const RoundedRectangleBorder(),
      child: Builder(
        builder: (context) {
          final scheme = Theme.of(context).colorScheme;
          return DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  scheme.surface,
                  scheme.surface,
                  scheme.primaryContainer.withValues(alpha: .30),
                ],
                stops: const [0, .64, 1],
              ),
            ),
            child: SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(18, 8, 18, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        ClipOval(
                          child: Image.asset(
                            'assets/branding/logo_square.png',
                            width: 36,
                            height: 36,
                            fit: BoxFit.cover,
                          ),
                        ),
                        const SizedBox(width: 12),
                        const Expanded(
                          child: Text(
                            'OleksandrAi',
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontSize: 22),
                          ),
                        ),
                        IconButton(
                          tooltip: t('common_close'),
                          onPressed: onClose,
                          icon: const Icon(Icons.close_rounded, size: 24),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        for (final m in const [
                          (AppMode.chat, 'sidebar_chat', CupertinoIcons.chat_bubble_2),
                          (AppMode.work, 'sidebar_work', CupertinoIcons.briefcase),
                          (AppMode.learn, 'Learn', CupertinoIcons.book),
                        ])
                          Expanded(
                            child: Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 3),
                              child: InkWell(
                                borderRadius: BorderRadius.circular(16),
                                onTap: () => onNavigate(m.$1),
                                child: Container(
                                  height: 38,
                                  padding: const EdgeInsets.symmetric(horizontal: 6),
                                  decoration: BoxDecoration(
                                    color: currentMode == m.$1
                                        ? scheme.primaryContainer
                                        : scheme.surfaceContainerHigh.withValues(alpha: 0.7),
                                    borderRadius: BorderRadius.circular(16),
                                    border: Border.all(
                                      color: currentMode == m.$1
                                          ? scheme.primary.withValues(alpha: 0.5)
                                          : scheme.outlineVariant.withValues(alpha: 0.35),
                                    ),
                                  ),
                                  child: Row(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      Icon(
                                        m.$3,
                                        size: 16,
                                        color: currentMode == m.$1
                                            ? scheme.primary
                                            : scheme.onSurfaceVariant,
                                      ),
                                      const SizedBox(width: 5),
                                      Flexible(
                                        child: Text(
                                          m.$2 == 'Learn' ? 'Learn' : t(m.$2),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontSize: 12,
                                            fontWeight: FontWeight.w600,
                                            color: currentMode == m.$1
                                                ? scheme.primary
                                                : scheme.onSurface,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    InkWell(
                      borderRadius: BorderRadius.circular(20),
                      onTap: () => onNavigate(AppMode.code),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                        decoration: BoxDecoration(
                          color: currentMode == AppMode.code
                              ? scheme.primaryContainer
                              : scheme.surfaceContainerHigh.withValues(alpha: 0.72),
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(
                            color: currentMode == AppMode.code
                                ? scheme.primary.withValues(alpha: 0.55)
                                : scheme.outlineVariant.withValues(alpha: 0.4),
                          ),
                        ),
                        child: Row(
                          children: [
                            Container(
                              width: 34,
                              height: 34,
                              decoration: BoxDecoration(
                                color: scheme.primary.withValues(alpha: 0.14),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Icon(
                                CupertinoIcons.chevron_left_slash_chevron_right,
                                size: 18,
                                color: scheme.primary,
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    t('sidebar_code_studio'),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 14,
                                      fontWeight: FontWeight.w700,
                                      color: currentMode == AppMode.code
                                          ? scheme.primary
                                          : scheme.onSurface,
                                    ),
                                  ),
                                  Text(
                                    t('sidebar_code_studio_sub'),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 11,
                                      color: scheme.onSurfaceVariant,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Icon(
                              Icons.chevron_right_rounded,
                              size: 18,
                              color: scheme.onSurfaceVariant,
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    _ToolsDrawerMenu(
                      onNavigate: onNavigate,
                      currentMode: currentMode,
                      appLanguage: appLanguage,
                    ),
                    const SizedBox(height: 4),
                    _WorkspaceDrawerMenu(
                      onNavigate: onNavigate,
                      currentMode: currentMode,
                      appLanguage: appLanguage,
                    ),
                    const SizedBox(height: 6),
                    _DrawerHistoryFoldersSwitch(
                      onHistory: () => onNavigate(AppMode.history),
                      onFolders: () => _showCreateFolderDialog(context),
                      appLanguage: appLanguage,
                    ),
                    const SizedBox(height: 10),
                    Expanded(
                      child: ListView(
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  t('sidebar_saved_folders'),
                                  style: Theme.of(context).textTheme.titleSmall,
                                ),
                              ),
                              IconButton(
                                tooltip: t('sidebar_create_project'),
                                onPressed: () =>
                                    _showCreateFolderDialog(context),
                                icon: const Icon(
                                  CupertinoIcons.folder_badge_plus,
                                ),
                              ),
                            ],
                          ),
                          if (foldersState.folders.isEmpty)
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 6),
                              child: Text(t('sidebar_no_folders')),
                            )
                          else
                            ...foldersState.folders.map(
                              (folder) => _ProjectFolderTile(
                                folder: folder,
                                threads: sortedThreads
                                    .where(
                                      (thread) =>
                                          foldersState.messageFolderById[thread
                                              .id] ==
                                          folder.id,
                                    )
                                    .toList(growable: false),
                                activeThreadId: activeThreadId,
                                pinnedThreadIds: pinnedThreadIds,
                                onOpenThread: onOpenThread,
                                onTogglePinnedThread: onTogglePinnedThread,
                                onRemoveThreadFromFolder:
                                    onRemoveThreadFromFolder,
                                onDeleteFolder: () =>
                                    onDeleteProjectFolder(folder.id),
                                onPinThreadToHome: onPinThreadToHome,
                              ),
                            ),
                          const SizedBox(height: 10),
                          const Divider(height: 1),
                          const SizedBox(height: 10),
                          Text(
                            t('sidebar_chat_history'),
                            style: Theme.of(context).textTheme.titleSmall,
                          ),
                          const SizedBox(height: 6),
                          if (unassignedThreads.isEmpty)
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 6),
                              child: Text(t('sidebar_no_chats')),
                            )
                          else ...[
                            if (currentMode == AppMode.work)
                              Container(
                                margin: const EdgeInsets.only(bottom: 8),
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                decoration: BoxDecoration(
                                  color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.1),
                                  borderRadius: BorderRadius.circular(14),
                                  border: Border.all(color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.25)),
                                ),
                                child: Row(
                                  children: [
                                    Icon(CupertinoIcons.briefcase_fill, size: 16, color: Theme.of(context).colorScheme.primary),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Text(
                                        t('sidebar_work_projects'),
                                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                                      ),
                                    ),
                                    TextButton(
                                      style: TextButton.styleFrom(visualDensity: VisualDensity.compact, padding: EdgeInsets.zero),
                                      onPressed: () {
                                        Navigator.of(context).pop();
                                        context.go('/history');
                                      },
                                      child: Text(t('sidebar_full_history'), style: const TextStyle(fontSize: 11)),
                                    ),
                                  ],
                                ),
                              ),
                            ...unassignedThreads.map(
                              (thread) => _ThreadTile(
                                thread: thread,
                                active: thread.id == activeThreadId,
                                pinned: pinnedThreadIds.contains(thread.id),
                                onOpen: () => onOpenThread(thread.id),
                                onTogglePinned: () =>
                                    onTogglePinnedThread(thread.id),
                                onDelete: () => onDeleteThread(thread.id),
                                onRename: () => showRenameDialog(context, thread),
                                onAddToFolder: () => _showAssignFolderSheet(
                                  context: context,
                                  threadId: thread.id,
                                ),
                                onPinHome: () =>
                                    onPinThreadToHome(thread.id, thread.title),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: 10),
                    Consumer(
                      builder: (context, ref, _) {
                        final user = ref.watch(authUserProvider);
                        final cs = Theme.of(context).colorScheme;
                        final dark = Theme.of(context).brightness == Brightness.dark;
                        final grad = dark
                            ? const [Color(0xFF1E3A5F), Color(0xFF263238)]
                            : [cs.primary, Color.lerp(cs.primary, cs.tertiary, .55)!];
                        final isWork = currentMode == AppMode.work;
                        return Row(
                          children: [
                            SizedBox.square(
                              dimension: 40,
                              child: IconButton.filledTonal(
                                padding: EdgeInsets.zero,
                                tooltip: t('sidebar_settings'),
                                onPressed: () => onNavigate(AppMode.settings),
                                icon: const Icon(Icons.settings_rounded, size: 20),
                              ),
                            ),
                            const SizedBox(width: 8),
                            if (user != null)
                              InkWell(
                                customBorder: const CircleBorder(),
                                onTap: () => onNavigate(AppMode.settings),
                                child: CircleAvatar(
                                  radius: 20,
                                  backgroundImage: (user.photoUrl ?? '').isNotEmpty
                                      ? NetworkImage(user.photoUrl!)
                                      : null,
                                  child: (user.photoUrl ?? '').isNotEmpty
                                      ? null
                                      : Text(user.initial),
                                ),
                              )
                            else
                              FilledButton.tonal(
                                style: FilledButton.styleFrom(
                                  minimumSize: const Size(0, 40),
                                  padding: const EdgeInsets.symmetric(horizontal: 12),
                                  shape: const StadiumBorder(),
                                ),
                                onPressed: () {
                                  Navigator.of(context).pop();
                                  context.push('/auth');
                                },
                                child: Text(
                                  t('sidebar_sign_in'),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Material(
                                color: Colors.transparent,
                                child: Ink(
                                  height: 40,
                                  decoration: BoxDecoration(
                                    gradient: LinearGradient(colors: grad),
                                    borderRadius: BorderRadius.circular(999),
                                  ),
                                  child: InkWell(
                                    borderRadius: BorderRadius.circular(999),
                                    onTap: onNewChat,
                                    child: Row(
                                      mainAxisAlignment: MainAxisAlignment.center,
                                      children: [
                                        const Icon(Icons.edit_square, size: 18, color: Colors.white),
                                        const SizedBox(width: 6),
                                        Flexible(
                                          child: Text(
                                            t(isWork ? 'sidebar_new_project' : 'sidebar_new_chat'),
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(
                                              color: Colors.white,
                                              fontWeight: FontWeight.w600,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        );
                      },
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Future<void> _showCreateFolderDialog(BuildContext context) async {
    final controller = TextEditingController();
    final payload = await showDialog<Map<String, String>>(
      context: context,
      builder: (dialogContext) {
        var selectedIcon = 'folder';
        return StatefulBuilder(
          builder: (dialogContext, setDialogState) => AlertDialog(
            title: Text(AppStrings.of('sidebar_create_project', appLanguage)),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: controller,
                  autofocus: true,
                  decoration: InputDecoration(hintText: AppStrings.of('sidebar_project_name_hint', appLanguage)),
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  initialValue: selectedIcon,
                  decoration: InputDecoration(labelText: AppStrings.of('sidebar_folder_icon', appLanguage)),
                  items: _folderIconOptions.entries
                      .map(
                        (entry) => DropdownMenuItem<String>(
                          value: entry.key,
                          child: Row(
                            children: [
                              Icon(entry.value, size: 18),
                              const SizedBox(width: 8),
                              Text(entry.key),
                            ],
                          ),
                        ),
                      )
                      .toList(growable: false),
                  onChanged: (value) {
                    if (value != null) {
                      setDialogState(() => selectedIcon = value);
                    }
                  },
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(dialogContext).pop(),
                child: Text(AppStrings.of('common_cancel', appLanguage)),
              ),
              FilledButton(
                onPressed: () => Navigator.of(
                  dialogContext,
                ).pop({'name': controller.text.trim(), 'icon': selectedIcon}),
                child: Text(AppStrings.of('common_create', appLanguage)),
              ),
            ],
          ),
        );
      },
    );
    controller.dispose();
    final safeName = (payload?['name'] ?? '').trim();
    final icon = (payload?['icon'] ?? 'folder').trim();
    if (safeName.isEmpty) {
      return;
    }
    await onCreateProjectFolder(safeName, icon);
  }

  Future<void> _showAssignFolderSheet({
    required BuildContext context,
    required String threadId,
  }) async {
    final folderId = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) {
        return SafeArea(
          child: ListView(
            shrinkWrap: true,
            children: [
              const ListTile(title: Text('Add to project')),
              ...foldersState.folders.map(
                (folder) => ListTile(
                  leading: Icon(_folderIconData(folder.icon)),
                  title: Text(folder.name),
                  onTap: () => Navigator.of(sheetContext).pop(folder.id),
                ),
              ),
              ListTile(
                leading: const Icon(CupertinoIcons.folder_badge_plus),
                title: const Text('Create new project'),
                onTap: () => Navigator.of(sheetContext).pop('__create__'),
              ),
            ],
          ),
        );
      },
    );

    if (folderId == null || folderId.isEmpty) {
      return;
    }
    if (folderId == '__create__') {
      await _showCreateFolderDialog(context);
      return;
    }
    await onAssignThreadToFolder(threadId, folderId);
  }
}

class _ThreadTile extends StatelessWidget {
  const _ThreadTile({
    required this.thread,
    required this.active,
    required this.pinned,
    required this.onOpen,
    required this.onTogglePinned,
    required this.onDelete,
    required this.onAddToFolder,
    required this.onPinHome,
    this.onRename,
  });

  final ChatThread thread;
  final bool active;
  final bool pinned;
  final Future<void> Function() onOpen;
  final Future<void> Function() onTogglePinned;
  final Future<void> Function() onDelete;
  final Future<void> Function() onAddToFolder;
  final Future<void> Function() onPinHome;
  final Future<void> Function()? onRename;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final tileColor = active
        ? scheme.primaryContainer.withValues(alpha: 0.95)
        : (isDark
            ? scheme.surfaceContainerHighest.withValues(alpha: 0.9)
            : scheme.surfaceContainerHighest.withValues(alpha: 0.85));
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3, horizontal: 6),
      child: ListTile(
        dense: true,
        contentPadding: const EdgeInsets.only(left: 12, right: 6),
        leading: pinned
            ? Icon(
                CupertinoIcons.pin_fill,
                size: 18,
                color: scheme.primary,
              )
            : AppSvgIcons.icon(
                AppSvgIcons.sidebarMessageCircleSvg,
                size: 18,
                color: active ? scheme.primary : scheme.onSurface,
              ),
        title: Text(
          thread.title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            color: scheme.onSurface,
            fontWeight: FontWeight.w700,
            fontSize: 14,
          ),
        ),
        subtitle: Text(
          thread.preview.isEmpty ? 'No messages yet' : thread.preview,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            color: active ? scheme.onSurfaceVariant : scheme.onSurfaceVariant.withValues(alpha: 0.9),
            fontSize: 12,
          ),
        ),
        tileColor: tileColor,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(26),
          side: BorderSide(
            color: active ? scheme.primary.withValues(alpha: 0.5) : scheme.outlineVariant.withValues(alpha: 0.4),
            width: 1,
          ),
        ),
        onTap: () {
          onOpen();
        },
        trailing: PopupMenuButton<String>(
          iconColor: scheme.onSurfaceVariant,
          onSelected: (value) {
            if (value == 'rename') {
              onRename?.call();
              return;
            }
            if (value == 'pin') {
              onTogglePinned();
              return;
            }
            if (value == 'folder') {
              onAddToFolder();
              return;
            }
            if (value == 'pin_home') {
              onPinHome();
              return;
            }
            if (value == 'delete') {
              onDelete();
            }
          },
          itemBuilder: (_) => [
            const PopupMenuItem(value: 'rename', child: Text('Перейменувати')),
            PopupMenuItem(value: 'pin', child: Text(pinned ? 'Unpin' : 'Pin')),
            const PopupMenuItem(value: 'folder', child: Text('Add to project')),
            const PopupMenuItem(
              value: 'pin_home',
              child: Text('Pin to home screen'),
            ),
            const PopupMenuItem(value: 'delete', child: Text('Delete chat')),
          ],
        ),
      ),
    );
  }
}

class _ProjectFolderTile extends StatelessWidget {
  const _ProjectFolderTile({
    required this.folder,
    required this.threads,
    required this.activeThreadId,
    required this.pinnedThreadIds,
    required this.onOpenThread,
    required this.onTogglePinnedThread,
    required this.onRemoveThreadFromFolder,
    required this.onDeleteFolder,
    required this.onPinThreadToHome,
  });

  final ChatFolder folder;
  final List<ChatThread> threads;
  final String activeThreadId;
  final Set<String> pinnedThreadIds;
  final Future<void> Function(String threadId) onOpenThread;
  final Future<void> Function(String threadId) onTogglePinnedThread;
  final Future<void> Function(String threadId) onRemoveThreadFromFolder;
  final Future<void> Function() onDeleteFolder;
  final Future<void> Function(String threadId, String title) onPinThreadToHome;

  @override
  Widget build(BuildContext context) {
    return ExpansionTile(
      tilePadding: const EdgeInsets.symmetric(horizontal: 4),
      childrenPadding: const EdgeInsets.only(left: 10, right: 4),
      leading: Icon(_folderIconData(folder.icon), size: 18),
      title: Text(folder.name),
      subtitle: Text('${threads.length} chats'),
      trailing: IconButton(
        tooltip: 'Delete project',
        onPressed: () {
          onDeleteFolder();
        },
        icon: const Icon(CupertinoIcons.delete, size: 18),
      ),
      children: [
        if (threads.isEmpty)
          const ListTile(dense: true, title: Text('No chats in project'))
        else
          ...threads.map(
            (thread) {
              final scheme = Theme.of(context).colorScheme;
              final active = thread.id == activeThreadId;
              final tileColor = active
                  ? scheme.primaryContainer.withValues(alpha: 0.85)
                  : scheme.surfaceContainerHigh.withValues(alpha: 0.65);
              return Padding(
                padding: const EdgeInsets.symmetric(vertical: 3, horizontal: 4),
                child: ListTile(
                  dense: true,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 10),
                  tileColor: tileColor,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                    side: BorderSide(
                      color: active ? scheme.primary.withValues(alpha: 0.35) : scheme.outlineVariant.withValues(alpha: 0.3),
                      width: 1,
                    ),
                  ),
                  leading: pinnedThreadIds.contains(thread.id)
                      ? Icon(
                          CupertinoIcons.pin_fill,
                          size: 16,
                          color: scheme.primary,
                        )
                      : AppSvgIcons.icon(
                          AppSvgIcons.sidebarMessageCircleSvg,
                          size: 16,
                          color: active ? scheme.primary : scheme.onSurfaceVariant,
                        ),
                  title: Text(
                    thread.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: scheme.onSurface,
                      fontWeight: FontWeight.w600,
                      fontSize: 13,
                    ),
                  ),
                  subtitle: Text(
                    thread.preview.isEmpty ? 'No messages yet' : thread.preview,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: active ? scheme.onSurfaceVariant : scheme.onSurfaceVariant.withValues(alpha: 0.8),
                      fontSize: 11,
                    ),
                  ),
                  onTap: () {
                    onOpenThread(thread.id);
                  },
                  trailing: PopupMenuButton<String>(
                    iconColor: scheme.onSurfaceVariant,
                    onSelected: (value) {
                      if (value == 'pin') {
                        onTogglePinnedThread(thread.id);
                        return;
                      }
                      if (value == 'remove') {
                        onRemoveThreadFromFolder(thread.id);
                        return;
                      }
                      if (value == 'pin_home') {
                        onPinThreadToHome(thread.id, thread.title);
                      }
                    },
                    itemBuilder: (_) => [
                      PopupMenuItem(
                        value: 'pin',
                        child: Text(
                          pinnedThreadIds.contains(thread.id) ? 'Unpin' : 'Pin',
                        ),
                      ),
                      const PopupMenuItem(
                        value: 'remove',
                        child: Text('Remove from project'),
                      ),
                      const PopupMenuItem(
                        value: 'pin_home',
                        child: Text('Pin to home screen'),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
      ],
    );
  }
}

class _DrawerItem extends StatelessWidget {
  const _DrawerItem({
    required this.icon,
    required this.label,
    required this.onTap,
    required this.active,
    this.activeIcon,
  });

  final IconData icon;
  final IconData? activeIcon;
  final String label;
  final void Function() onTap;
  final bool active;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: ListTile(
        onTap: onTap,
        minTileHeight: 50,
        contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(26)),
        tileColor: active
            ? scheme.primaryContainer.withValues(alpha: 0.72)
            : null,
        leading: _ExpressiveModeGlyph(
          icon: active ? (activeIcon ?? icon) : icon,
          active: active,
          size: 19,
        ),
        title: Text(
          label,
          style: Theme.of(context).textTheme.bodyLarge?.copyWith(
            fontSize: 16,
            color: active ? scheme.onSurface : scheme.onSurfaceVariant,
          ),
        ),
      ),
    );
  }
}

class _ToolsDrawerMenu extends StatelessWidget {
  const _ToolsDrawerMenu({
    required this.onNavigate,
    required this.currentMode,
    this.appLanguage = 'uk',
  });

  final ValueChanged<AppMode> onNavigate;
  final AppMode currentMode;
  final String appLanguage;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    const modes = <AppMode>[AppMode.images, AppMode.search, AppMode.translator];
    return _DrawerExpandableMenu(
      customIcon: AppSvgIcons.icon(AppSvgIcons.toolCaseSvg, size: 20, color: scheme.onSurfaceVariant),
      icon: CupertinoIcons.square_grid_2x2,
      label: AppStrings.of('sidebar_tools', appLanguage),
      active: modes.contains(currentMode),
      children: [
        _DrawerSubItem(
          customIcon: AppSvgIcons.icon(AppSvgIcons.studioImageSvg, size: 18, color: currentMode == AppMode.images ? scheme.primary : scheme.onSurfaceVariant),
          icon: AppMode.images.icon,
          label: AppMode.images.title,
          active: currentMode == AppMode.images,
          onTap: () => onNavigate(AppMode.images),
        ),
        _DrawerSubItem(
          customIcon: AppSvgIcons.icon(AppSvgIcons.searchGlobeSvg, size: 18, color: currentMode == AppMode.search ? scheme.primary : scheme.onSurfaceVariant),
          icon: AppMode.search.icon,
          label: AppMode.search.title,
          active: currentMode == AppMode.search,
          onTap: () => onNavigate(AppMode.search),
        ),
        _DrawerSubItem(
          customIcon: AppSvgIcons.icon(AppSvgIcons.translateSvg, size: 18, color: currentMode == AppMode.translator ? scheme.primary : scheme.onSurfaceVariant),
          icon: AppMode.translator.icon,
          label: AppStrings.of('tr_title', appLanguage),
          active: currentMode == AppMode.translator,
          onTap: () => onNavigate(AppMode.translator),
        ),
      ],
    );
  }
}

class _WorkspaceDrawerMenu extends StatelessWidget {
  const _WorkspaceDrawerMenu({
    required this.onNavigate,
    required this.currentMode,
    this.appLanguage = 'uk',
  });

  final ValueChanged<AppMode> onNavigate;
  final AppMode currentMode;
  final String appLanguage;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    const modes = <AppMode>[AppMode.alexander, AppMode.test];
    return _DrawerExpandableMenu(
      customIcon: AppSvgIcons.icon(
        AppSvgIcons.workspaceSvg,
        size: 20,
        color: modes.contains(currentMode) ? scheme.primary : scheme.onSurfaceVariant,
      ),
      icon: CupertinoIcons.square_stack_3d_up,
      label: "Oleksandr's",
      active: modes.contains(currentMode),
      children: [
        _DrawerSubItem(
          customIcon: AppSvgIcons.icon(AppSvgIcons.connectorsSvg, size: 18, color: currentMode == AppMode.alexander ? scheme.primary : scheme.onSurfaceVariant),
          icon: CupertinoIcons.link_circle,
          label: AppStrings.of('sidebar_oleksandr_test', appLanguage),
          active: currentMode == AppMode.alexander,
          onTap: () => onNavigate(AppMode.alexander),
        ),
        _DrawerSubItem(
          customIcon: AppSvgIcons.icon(AppSvgIcons.testChecklistSvg, size: 18, color: currentMode == AppMode.test ? scheme.primary : scheme.onSurfaceVariant),
          icon: CupertinoIcons.checkmark_seal,
          label: AppStrings.of('test_brand', appLanguage),
          active: currentMode == AppMode.test,
          onTap: () => onNavigate(AppMode.test),
        ),
      ],
    );
  }
}

class _DrawerExpandableMenu extends StatelessWidget {
  const _DrawerExpandableMenu({
    this.icon,
    this.customIcon,
    required this.label,
    required this.active,
    required this.children,
  });

  final IconData? icon;
  final Widget? customIcon;
  final String label;
  final bool active;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Theme(
        data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
          initiallyExpanded: active,
          tilePadding: const EdgeInsets.symmetric(horizontal: 10),
          childrenPadding: const EdgeInsets.only(left: 10, right: 4, bottom: 4),
          collapsedShape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(26),
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(26),
          ),
          backgroundColor: active
              ? scheme.primaryContainer.withValues(alpha: .58)
              : null,
          collapsedBackgroundColor: active
              ? scheme.primaryContainer.withValues(alpha: .58)
              : null,
          leading: customIcon ?? _ExpressiveModeGlyph(icon: icon ?? CupertinoIcons.circle, active: active, size: 19),
          title: Text(
            label,
            style: Theme.of(context).textTheme.bodyLarge?.copyWith(
              fontSize: 16,
              color: active ? scheme.onSurface : scheme.onSurfaceVariant,
            ),
          ),
          trailing: const Icon(CupertinoIcons.chevron_down, size: 16),
          children: children,
        ),
      ),
    );
  }
}

class _DrawerSubItem extends StatelessWidget {
  const _DrawerSubItem({
    this.icon,
    this.customIcon,
    required this.label,
    required this.active,
    required this.onTap,
  });

  final IconData? icon;
  final Widget? customIcon;
  final String label;
  final bool active;
  final void Function() onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ListTile(
      dense: true,
      minTileHeight: 42,
      contentPadding: const EdgeInsets.symmetric(horizontal: 10),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
      selected: active,
      selectedTileColor: scheme.onSurface.withValues(alpha: .08),
      leading: customIcon ?? Icon(icon ?? CupertinoIcons.circle, size: 18),
      title: Text(
        label,
        style: TextStyle(
          color: active ? scheme.onSurface : scheme.onSurfaceVariant,
        ),
      ),
      onTap: onTap,
    );
  }
}

class _DrawerHistoryFoldersSwitch extends StatelessWidget {
  const _DrawerHistoryFoldersSwitch({
    required this.onHistory,
    required this.onFolders,
    this.appLanguage = 'uk',
  });

  final void Function() onHistory;
  final void Function() onFolders;
  final String appLanguage;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHigh.withValues(alpha: 0.78),
        borderRadius: BorderRadius.circular(26),
        border: Border.all(
          color: scheme.outlineVariant.withValues(alpha: 0.36),
        ),
      ),
      child: Row(
        children: [
          Expanded(
            child: TextButton.icon(
              onPressed: onHistory,
              icon: const Icon(CupertinoIcons.clock, size: 18),
              label: Text(
                AppStrings.of('sidebar_history', appLanguage),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ),
          Container(
            width: 1,
            height: 38,
            color: scheme.outlineVariant.withValues(alpha: 0.55),
          ),
          Expanded(
            child: TextButton.icon(
              onPressed: onFolders,
              icon: const Icon(CupertinoIcons.folder, size: 18),
              label: Text(
                AppStrings.of('sidebar_folders', appLanguage),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ExpressiveModeGlyph extends StatelessWidget {
  const _ExpressiveModeGlyph({
    required this.icon,
    required this.active,
    this.size = 20,
  });

  final IconData icon;
  final bool active;
  final double size;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final inactiveColor = scheme.onSurfaceVariant.withValues(alpha: 0.92);
    final iconWidget = Icon(
      icon,
      size: size,
      color: active ? Colors.white : inactiveColor,
    );

    return AnimatedContainer(
      duration: const Duration(milliseconds: 180),
      curve: Curves.easeOutCubic,
      width: 38,
      height: 38,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: active
            ? null
            : scheme.surfaceContainerHigh.withValues(alpha: 0.7),
        gradient: active
            ? const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [Colors.blue, Colors.green, Colors.amber, Colors.red],
              )
            : null,
        boxShadow: active
            ? [
                BoxShadow(
                  color: Colors.blue.shade500.withValues(alpha: 0.22),
                  blurRadius: 16,
                ),
              ]
            : null,
      ),
      child: Center(child: iconWidget),
    );
  }
}

class _PremiumModeGlyph extends StatelessWidget {
  const _PremiumModeGlyph({required this.icon, required this.active});

  final IconData icon;
  final bool active;

  @override
  Widget build(BuildContext context) {
    const size = 20.0;
    final scheme = Theme.of(context).colorScheme;
    final color = active ? scheme.primary : scheme.onSurfaceVariant;
    final borderColor = active
        ? scheme.primary.withValues(alpha: 0.4)
        : scheme.outlineVariant.withValues(alpha: 0.55);
    return AnimatedContainer(
      duration: const Duration(milliseconds: 180),
      curve: Curves.easeOutCubic,
      width: size + 14,
      height: size + 14,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: active
            ? scheme.primaryContainer.withValues(alpha: 0.9)
            : scheme.surfaceContainerHighest.withValues(alpha: 0.45),
        border: Border.all(color: borderColor),
        boxShadow: active
            ? [
                BoxShadow(
                  color: scheme.primary.withValues(alpha: 0.14),
                  blurRadius: 10,
                  spreadRadius: 1,
                ),
              ]
            : null,
      ),
      child: Icon(icon, size: size, color: color),
    );
  }
}

class _LogoBadge extends StatelessWidget {
  const _LogoBadge({required this.compact});

  final bool compact;

  @override
  Widget build(BuildContext context) {
    final icon = ClipRRect(
      borderRadius: BorderRadius.circular(16),
      child: Container(
        width: 36,
        height: 36,
        color: Colors.white,
        child: Image.asset(
          'assets/branding/logo_square.png',
          fit: BoxFit.cover,
        ),
      ),
    );

    if (compact) {
      return icon;
    }

    return Row(
      children: [
        icon,
        const SizedBox(width: 10),
        const Flexible(
          child: Text('OleksandrAi', overflow: TextOverflow.ellipsis),
        ),
      ],
    );
  }
}

class _TemporaryChatGlyph extends StatelessWidget {
  const _TemporaryChatGlyph({required this.active, this.size = 26});

  final bool active;
  final double size;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return AppSvgIcons.icon(
      AppSvgIcons.temporaryChatSvg,
      size: size,
      color: active ? scheme.primary : scheme.onSurfaceVariant,
    );
  }
}

class _SidebarModeSwitcher extends StatelessWidget {
  const _SidebarModeSwitcher({
    required this.currentMode,
    required this.appLanguage,
    required this.onNavigate,
  });

  final AppMode currentMode;
  final String appLanguage;
  final ValueChanged<AppMode> onNavigate;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final t = (String key) => AppStrings.of(key, appLanguage);

    final items = [
      (
        mode: AppMode.chat,
        label: t('sidebar_chat'),
        iconWidget: AppSvgIcons.icon(
          AppSvgIcons.sidebarMessageCircleSvg,
          size: 16,
          color: currentMode == AppMode.chat
              ? scheme.primary
              : scheme.onSurfaceVariant,
        ),
      ),
      (
        mode: AppMode.code,
        label: t('sidebar_code'),
        iconWidget: AppSvgIcons.icon(
          AppSvgIcons.terminalCodeSvg,
          size: 16,
          color: currentMode == AppMode.code
              ? scheme.primary
              : scheme.onSurfaceVariant,
        ),
      ),
      (
        mode: AppMode.work,
        label: t('sidebar_work'),
        iconWidget: Icon(
          currentMode == AppMode.work
              ? CupertinoIcons.briefcase_fill
              : CupertinoIcons.briefcase,
          size: 16,
          color: currentMode == AppMode.work
              ? scheme.primary
              : scheme.onSurfaceVariant,
        ),
      ),
      (
        mode: AppMode.learn,
        label: 'Learn',
        iconWidget: Icon(
          currentMode == AppMode.learn
              ? CupertinoIcons.book_fill
              : CupertinoIcons.book,
          size: 16,
          color: currentMode == AppMode.learn
              ? scheme.primary
              : scheme.onSurfaceVariant,
        ),
      ),
    ];

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: isDark
            ? scheme.surfaceContainerHighest.withValues(alpha: 0.55)
            : scheme.surfaceContainerHigh.withValues(alpha: 0.75),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        children: items.map((item) {
          final active = currentMode == item.mode;
          return Expanded(
            child: InkWell(
              borderRadius: BorderRadius.circular(999),
              onTap: () => onNavigate(item.mode),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                curve: Curves.easeOutCubic,
                padding: const EdgeInsets.symmetric(vertical: 7),
                decoration: BoxDecoration(
                  color: active
                      ? (isDark
                          ? scheme.surfaceContainerHighest
                          : scheme.surface)
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    item.iconWidget,
                    const SizedBox(width: 4),
                    Flexible(
                      child: Text(
                        item.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: active ? FontWeight.w700 : FontWeight.w500,
                          color: active ? scheme.onSurface : scheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        }).toList(growable: false),
      ),
    );
  }
}

class _CompactModeCycleButton extends StatelessWidget {
  const _CompactModeCycleButton({
    required this.currentMode,
    required this.onNavigate,
  });

  final AppMode currentMode;
  final ValueChanged<AppMode> onNavigate;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    const primaryModes = [AppMode.chat, AppMode.work, AppMode.code, AppMode.learn];
    final currentIndex = primaryModes.indexOf(currentMode);
    final active = currentIndex >= 0;

    void cycleNext() {
      final nextIndex =
          ((currentIndex >= 0 ? currentIndex : 0) + 1) % primaryModes.length;
      onNavigate(primaryModes[nextIndex]);
    }

    Widget currentIcon() {
      switch (currentMode) {
        case AppMode.code:
          return AppSvgIcons.icon(
            AppSvgIcons.terminalCodeSvg,
            size: 20,
            color: scheme.primary,
          );
        case AppMode.work:
          return Icon(
            CupertinoIcons.briefcase_fill,
            size: 20,
            color: scheme.primary,
          );
        case AppMode.learn:
          return Icon(
            CupertinoIcons.book_fill,
            size: 20,
            color: scheme.primary,
          );
        default:
          return AppSvgIcons.icon(
            AppSvgIcons.sidebarMessageCircleSvg,
            size: 20,
            color: active ? scheme.primary : scheme.onSurfaceVariant,
          );
      }
    }

    return Tooltip(
      message: 'Switch mode (${currentMode.title})',
      child: InkWell(
        borderRadius: BorderRadius.circular(999),
        onTap: cycleNext,
        child: Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: active
                ? scheme.primaryContainer.withValues(alpha: 0.8)
                : scheme.surfaceContainerHigh,
          ),
          child: Center(child: currentIcon()),
        ),
      ),
    );
  }
}
