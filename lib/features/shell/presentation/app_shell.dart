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
import '../../../core/services/update_service.dart';
import '../../../shared/models/app_message.dart';
import '../../../shared/models/chat_folders_state.dart';
import '../../../shared/models/chat_thread.dart';
import '../../../shared/providers/app_bootstrap_provider.dart';
import '../../../shared/providers/chat_folders_provider.dart';
import '../../../shared/providers/message_store_provider.dart';
import '../../../shared/providers/chat_threads_provider.dart';
import '../../../shared/providers/work_threads_provider.dart';
import '../../../shared/widgets/mode_switch_popup.dart';
import '../../../shared/widgets/model_picker_sheet.dart';
import '../../../shared/widgets/oa_icons.dart';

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
  bool _updateChecked = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _checkForUpdatesSilently();
    });
  }

  Future<void> _checkForUpdatesSilently() async {
    if (_updateChecked || !mounted) return;
    _updateChecked = true;
    try {
      final info = await ref.read(updateServiceProvider).checkForUpdate();
      if (info != null && info.hasApkAsset && mounted) {
        ref.read(latestUpdateInfoProvider.notifier).state = info;
      }
    } catch (_) {
      // Non-intrusive background update check; ignore network errors silently.
    }
  }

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
                    icon: OaIcons.icon(
                      railExtended ? OaIcons.collapse : OaIcons.expand,
                      size: 20,
                      color: Theme.of(context).colorScheme.onSurface,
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
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final solidBg = isDark ? const Color(0xFF09090B) : const Color(0xFFFFFFFF);
    final borderCol = isDark ? const Color(0xFF27272A) : const Color(0xFFE4E4E7);
    final fg = isDark ? const Color(0xFFFAFAFA) : const Color(0xFF09090B);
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
      toolbarHeight: 52,
      titleSpacing: 4,
      backgroundColor: solidBg,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      shape: Border(bottom: BorderSide(color: borderCol, width: 0.7)),
      leadingWidth: 48,
      leading: Builder(
        builder: (barContext) => IconButton(
          tooltip: t('top_menu'),
          padding: EdgeInsets.zero,
          onPressed: () => Scaffold.of(barContext).openDrawer(),
          icon: OaIcons.icon(OaIcons.menu, size: 22, color: fg),
        ),
      ),
      title: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: () => ModeSwitchPopup.show(
          context,
          currentMode: widget.mode,
          language: lang,
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
          child: Row(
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
              Flexible(
                child: Text(
                  'OleksandrAi',
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 16,
                    color: fg,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 3),
              OaIcons.icon(OaIcons.chevronDown, size: 14, color: scheme.onSurfaceVariant),
            ],
          ),
        ),
      ),
      actions: [
        if (widget.mode != AppMode.chat)
          IconButton(
            tooltip: t('top_back_to_chat'),
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints.tightFor(width: 38, height: 38),
            onPressed: () => context.go(AppMode.chat.route),
            icon: OaIcons.icon(OaIcons.backToChat, size: 19, color: fg),
          ),
        IconButton(
          tooltip: t('top_guide'),
          padding: EdgeInsets.zero,
          constraints: const BoxConstraints.tightFor(width: 38, height: 38),
          onPressed: () => context.push('/guide'),
          icon: OaIcons.icon(OaIcons.guide, size: 19, color: fg),
        ),
        if (widget.mode == AppMode.chat)
          IconButton(
            tooltip: t('top_widgets'),
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints.tightFor(width: 38, height: 38),
            onPressed: () => context.go(AppMode.widgets.route),
            icon: OaIcons.icon(OaIcons.widgets, size: 20, color: fg),
          ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 2),
          child: Center(
            child: activeChatHasMessages
                ? IconButton(
                    tooltip: t('sidebar_new_chat'),
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints.tightFor(width: 38, height: 38),
                    onPressed: () => _handleNewChat(context),
                    icon: OaIcons.icon(OaIcons.newChat, size: 19, color: fg),
                  )
                : Container(
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(
                      color: temporaryActive ? fg : Colors.transparent,
                      shape: BoxShape.circle,
                    ),
                    child: IconButton(
                      tooltip: t('sidebar_temporary_chat'),
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints.tightFor(width: 34, height: 34),
                      onPressed: _startTemporaryChatFromTopBar,
                      icon: OaIcons.icon(
                        OaIcons.tempChat,
                        size: 18,
                        color: temporaryActive ? solidBg : fg,
                      ),
                    ),
                  ),
          ),
        ),
        if (activeChatHasMessages)
          IconButton(
            tooltip: t('sidebar_chat'),
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints.tightFor(width: 38, height: 38),
            onPressed: () => _showActiveChatActionsSheet(context, lang: lang),
            icon: OaIcons.icon(OaIcons.more, size: 20, color: fg),
          ),
        const SizedBox(width: 4),
      ],
    );
  }

  Future<void> _showActiveChatActionsSheet(
    BuildContext context, {
    required String lang,
  }) async {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final sheetBg = isDark ? const Color(0xFF09090B) : const Color(0xFFFFFFFF);
    final border = isDark ? const Color(0xFF27272A) : const Color(0xFFE4E4E7);
    final fg = isDark ? const Color(0xFFFAFAFA) : const Color(0xFF09090B);
    final muted = isDark ? const Color(0xFFA1A1AA) : const Color(0xFF52525B);
    final danger = Theme.of(context).colorScheme.error;
    final t = (String key) => AppStrings.of(key, lang);
    final activeTitle =
        (ref.read(chatThreadsProvider).value?.activeThread?.title ?? '').trim();

    Widget actionTile({
      required String svg,
      required String label,
      required String action,
      required Color color,
    }) {
      return Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () => Navigator.of(context).pop(action),
          child: Container(
            constraints: const BoxConstraints(minHeight: 48),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
            child: Row(
              children: [
                OaIcons.icon(svg, size: 19, color: color),
                const SizedBox(width: 14),
                Expanded(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w500,
                      color: color,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    final selected = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: sheetBg,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (sheetCtx) => SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 36,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 12),
                  decoration: BoxDecoration(
                    color: muted.withValues(alpha: 0.35),
                    borderRadius: BorderRadius.circular(999),
                  ),
                ),
              ),
              if (activeTitle.isNotEmpty) ...[
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
                  child: Text(
                    activeTitle,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 15.5,
                      fontWeight: FontWeight.w700,
                      color: fg,
                    ),
                  ),
                ),
                Divider(height: 1, color: border),
                const SizedBox(height: 6),
              ],
              actionTile(
                svg: OaIcons.pin,
                label: switch (lang) {
                  'uk' => 'Додати на екран',
                  'sk' => 'Pridať na plochu',
                  _ => 'Pin to home',
                },
                action: 'pin_home',
                color: fg,
              ),
              actionTile(
                svg: OaIcons.rename,
                label: t('sidebar_rename_chat'),
                action: 'rename',
                color: fg,
              ),
              actionTile(
                svg: OaIcons.spark,
                label: switch (lang) {
                  'uk' => 'Порівняти дві моделі',
                  'sk' => 'Porovnať dva modely',
                  _ => 'Compare two models',
                },
                action: 'compare',
                color: fg,
              ),
              actionTile(
                svg: OaIcons.trash,
                label: t('common_delete'),
                action: 'delete',
                color: danger,
              ),
            ],
          ),
        ),
      ),
    );
    if (selected != null && mounted) {
      await _handleChatMoreAction(selected);
    }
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
      AppMode.work,
      AppMode.translator,
      AppMode.alexander,
      AppMode.history,
      AppMode.settings,
    ];
    final modelLabel = _selectedModelLabel();
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final solidBg = isDark ? const Color(0xFF09090B) : const Color(0xFFFFFFFF);
    final borderCol = isDark ? const Color(0xFF27272A) : const Color(0xFFE4E4E7);

    return AppBar(
      toolbarHeight: 52,
      backgroundColor: solidBg,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      shape: Border(bottom: BorderSide(color: borderCol, width: 0.7)),
      titleSpacing: 14,
      title: Row(
        children: [
          ClipOval(
            child: Image.asset(
              'assets/branding/logo_square.png',
              width: 26,
              height: 26,
              fit: BoxFit.cover,
            ),
          ),
          const SizedBox(width: 10),
          const Text('OleksandrAi', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
          if (widget.mode == AppMode.chat ||
              widget.mode == AppMode.learn) ...[
            const SizedBox(width: 12),
            OutlinedButton.icon(
              onPressed: () => _openModelPickerMenu(context),
              icon: OaIcons.icon(OaIcons.spark, size: 15, color: Theme.of(context).colorScheme.onSurface),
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
          icon: OaIcons.icon(OaIcons.newChat, size: 19, color: Theme.of(context).colorScheme.onSurface),
        ),
        IconButton(
          tooltip: 'App Guide',
          onPressed: () => context.push('/guide'),
          icon: OaIcons.icon(OaIcons.guide, size: 19, color: Theme.of(context).colorScheme.onSurface),
        ),
        IconButton(
          tooltip: 'Widgets',
          onPressed: () => context.go(AppMode.widgets.route),
          icon: OaIcons.icon(
            OaIcons.widgets,
            size: 20,
            color: widget.mode == AppMode.widgets
                ? Theme.of(context).colorScheme.primary
                : Theme.of(context).colorScheme.onSurface,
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
          icon: OaIcons.icon(
            OaIcons.spark,
            size: 19,
            color: assistantMode
                ? Theme.of(context).colorScheme.onSurface
                : Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
        IconButton(
          tooltip: 'Toggle theme',
          onPressed: () => ref.read(themeModeProvider.notifier).toggle(),
          icon: OaIcons.icon(
            Theme.of(context).brightness == Brightness.dark
                ? OaIcons.sun
                : OaIcons.moon,
            size: 19,
            color: Theme.of(context).colorScheme.onSurface,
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
    final isTemporary =
        ref.read(chatSessionModeProvider) == ChatSessionMode.temporary;
    if (isTemporary && widget.mode == AppMode.chat) {
      ref.read(chatSessionModeProvider.notifier).state =
          ChatSessionMode.persistent;
      ref.read(temporaryMessagesProvider.notifier).state = const [];
      return;
    }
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
    final lang = ref.read(appLanguageProvider);

    await ModelPickerSheet.show(
      context,
      selectedId: selectedId,
      profiles: profiles,
      language: lang,
      mode: widget.mode,
      onSelected: (picked) {
        if (picked.trim().isEmpty) return;
        ref.read(selectedModelProvider.notifier).state = picked;
        ref.read(parityStorageProvider).setAiMode(picked);
      },
      onThinkingLevelChanged: (level) {
        ref.read(selectedUltraPowerProvider.notifier).state = level;
        ref.read(parityStorageProvider).setUltraPowerLevel(level);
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

class _MobileModeDrawer extends StatefulWidget {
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
  State<_MobileModeDrawer> createState() => _MobileModeDrawerState();
}

class _MobileModeDrawerState extends State<_MobileModeDrawer> {
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';

  AppMode get currentMode => widget.currentMode;
  List<ChatThread> get chatThreads => widget.chatThreads;
  String get activeThreadId => widget.activeThreadId;
  Set<String> get pinnedThreadIds => widget.pinnedThreadIds;
  ChatFoldersState get foldersState => widget.foldersState;
  String get appLanguage => widget.appLanguage;
  String get panelMode => widget.panelMode;
  ValueChanged<AppMode> get onNavigate => widget.onNavigate;
  void Function() get onClose => widget.onClose;
  void Function() get onNewChat => widget.onNewChat;
  void Function() get onTemporaryChat => widget.onTemporaryChat;
  bool get temporaryChatActive => widget.temporaryChatActive;
  Future<void> Function(String threadId) get onOpenThread => widget.onOpenThread;
  Future<void> Function(String threadId) get onTogglePinnedThread =>
      widget.onTogglePinnedThread;
  Future<void> Function(String threadId) get onDeleteThread =>
      widget.onDeleteThread;
  Future<void> Function(String threadId, String newTitle)? get onRenameThread =>
      widget.onRenameThread;
  Future<void> Function(String folderName, String icon)
  get onCreateProjectFolder => widget.onCreateProjectFolder;
  Future<void> Function(String threadId, String folderId)
  get onAssignThreadToFolder => widget.onAssignThreadToFolder;
  Future<void> Function(String threadId) get onRemoveThreadFromFolder =>
      widget.onRemoveThreadFromFolder;
  Future<void> Function(String folderId) get onDeleteProjectFolder =>
      widget.onDeleteProjectFolder;
  Future<void> Function(String threadId, String title) get onPinThreadToHome =>
      widget.onPinThreadToHome;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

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

    final query = _searchQuery.trim().toLowerCase();
    bool matchesThread(ChatThread thread) {
      if (query.isEmpty) return true;
      return thread.title.toLowerCase().contains(query) ||
          thread.preview.toLowerCase().contains(query);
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
    final filteredThreads = sortedThreads.where(matchesThread).toList(growable: false);
    final unassignedThreads = filteredThreads
        .where(
          (thread) => !foldersState.messageFolderById.containsKey(thread.id),
        )
        .toList(growable: false);
    final visibleFolders = foldersState.folders
        .where((folder) {
          if (query.isEmpty) return true;
          if (folder.name.toLowerCase().contains(query)) return true;
          return filteredThreads.any(
            (thread) => foldersState.messageFolderById[thread.id] == folder.id,
          );
        })
        .toList(growable: false);
    final width = MediaQuery.sizeOf(context).width;
    final drawerWidth = panelMode == 'overlay' ? width * .86 : width;
    return Drawer(
      width: drawerWidth,
      shape: const RoundedRectangleBorder(),
      child: Builder(
        builder: (context) {
          final scheme = Theme.of(context).colorScheme;
          final isDark = Theme.of(context).brightness == Brightness.dark;
          final drawerBg = isDark ? const Color(0xFF09090B) : const Color(0xFFFFFFFF);
          final borderCol = isDark ? const Color(0xFF27272A) : const Color(0xFFE4E4E7);
          final fg = isDark ? const Color(0xFFFAFAFA) : const Color(0xFF09090B);
          final chipBg = isDark ? const Color(0xFF18181B) : const Color(0xFFF4F4F5);
          return DecoratedBox(
            decoration: BoxDecoration(
              color: drawerBg,
              border: Border(right: BorderSide(color: borderCol)),
            ),
            child: SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        ClipOval(
                          child: Image.asset(
                            'assets/branding/logo_square.png',
                            width: 30,
                            height: 30,
                            fit: BoxFit.cover,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            'OleksandrAi',
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 19,
                              fontWeight: FontWeight.w700,
                              color: fg,
                            ),
                          ),
                        ),
                        IconButton(
                          tooltip: t('common_close'),
                          onPressed: onClose,
                          icon: OaIcons.icon(OaIcons.close, size: 20, color: fg),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    // Top quick-action section: ONLY History and Folders
                    _DrawerHistoryFoldersSwitch(
                      onHistory: () => onNavigate(AppMode.history),
                      onFolders: () => _showCreateFolderDialog(context),
                      appLanguage: appLanguage,
                    ),
                    const SizedBox(height: 8),
                    // Non-intrusive update banner if available
                    Consumer(
                      builder: (ctx, ref, _) {
                        final updateInfo = ref.watch(latestUpdateInfoProvider);
                        if (updateInfo == null) return const SizedBox.shrink();
                        final updateLabel = switch (appLanguage) {
                          'uk' => 'Оновлення v${updateInfo.displayVersion}',
                          'sk' => 'Aktualizácia v${updateInfo.displayVersion}',
                          _ => 'Update v${updateInfo.displayVersion}',
                        };
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: Material(
                            color: chipBg,
                            borderRadius: BorderRadius.circular(12),
                            child: InkWell(
                              borderRadius: BorderRadius.circular(12),
                              onTap: () {
                                Navigator.of(ctx).pop();
                                showUpdateAvailableSheet(
                                  ctx,
                                  updateInfo,
                                  language: appLanguage,
                                );
                              },
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(color: fg.withValues(alpha: 0.25)),
                                ),
                                child: Row(
                                  children: [
                                    OaIcons.icon(OaIcons.update, size: 17, color: fg),
                                    const SizedBox(width: 9),
                                    Expanded(
                                      child: Text(
                                        updateLabel,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: 13,
                                          fontWeight: FontWeight.w600,
                                          color: fg,
                                        ),
                                      ),
                                    ),
                                    OaIcons.icon(OaIcons.chevronRight, size: 15, color: scheme.onSurfaceVariant),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                    // Clean kept items: Translator & Connectors (Temp Chat & App Guide removed from sidebar)
                    _CleanSidebarRow(
                      svg: OaIcons.translator,
                      label: 'Translator',
                      active: currentMode == AppMode.translator,
                      onTap: () => onNavigate(AppMode.translator),
                    ),
                    _CleanSidebarRow(
                      svg: OaIcons.connectors,
                      label: 'Connectors',
                      active: currentMode == AppMode.alexander,
                      onTap: () => onNavigate(AppMode.alexander),
                    ),
                    const SizedBox(height: 8),
                    // Borderless pill search input live-filtering chats & folders
                    Container(
                      height: 42,
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      decoration: BoxDecoration(
                        color: chipBg,
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(color: borderCol),
                      ),
                      child: Row(
                        children: [
                          OaIcons.icon(
                            OaIcons.search,
                            size: 16,
                            color: scheme.onSurfaceVariant,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: TextField(
                              controller: _searchController,
                              onChanged: (value) =>
                                  setState(() => _searchQuery = value),
                              style: TextStyle(fontSize: 15, color: fg),
                              cursorColor: fg,
                              decoration: InputDecoration(
                                border: InputBorder.none,
                                enabledBorder: InputBorder.none,
                                focusedBorder: InputBorder.none,
                                disabledBorder: InputBorder.none,
                                filled: false,
                                isDense: true,
                                contentPadding: EdgeInsets.zero,
                                hintText: switch (appLanguage) {
                                  'uk' => 'Пошук чатів і папок...',
                                  'sk' => 'Hľadať chaty a priečinky...',
                                  _ => 'Search chats & folders...',
                                },
                                hintStyle: TextStyle(
                                  fontSize: 14,
                                  color: scheme.onSurfaceVariant,
                                ),
                              ),
                            ),
                          ),
                          if (_searchQuery.isNotEmpty)
                            InkWell(
                              customBorder: const CircleBorder(),
                              onTap: () {
                                _searchController.clear();
                                setState(() => _searchQuery = '');
                              },
                              child: Padding(
                                padding: const EdgeInsets.all(4),
                                child: OaIcons.icon(
                                  OaIcons.close,
                                  size: 15,
                                  color: scheme.onSurfaceVariant,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 8),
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
                                icon: OaIcons.icon(
                                  OaIcons.createFolder,
                                  size: 19,
                                  color: fg,
                                ),
                              ),
                            ],
                          ),
                          if (visibleFolders.isEmpty)
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 6),
                              child: Text(t('sidebar_no_folders')),
                            )
                          else
                            ...visibleFolders.map(
                              (folder) => _ProjectFolderTile(
                                folder: folder,
                                appLanguage: appLanguage,
                                threads: (query.isNotEmpty &&
                                            folder.name.toLowerCase().contains(query)
                                        ? sortedThreads
                                        : filteredThreads)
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
                                onRenameThread: (thread) =>
                                    showRenameDialog(context, thread),
                                onDeleteThread: onDeleteThread,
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
                                appLanguage: appLanguage,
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
                        final dark = Theme.of(context).brightness == Brightness.dark;
                        final bottomBg = dark ? const Color(0xFF18181B) : const Color(0xFFF4F4F5);
                        final bottomBorder = dark ? const Color(0xFF27272A) : const Color(0xFFE4E4E7);
                        final bottomFg = dark ? const Color(0xFFFAFAFA) : const Color(0xFF09090B);
                        final bottomInv = dark ? const Color(0xFF09090B) : const Color(0xFFFFFFFF);
                        final newChatLabel = t(
                          currentMode == AppMode.work
                              ? 'sidebar_new_project'
                              : 'sidebar_new_chat',
                        );
                        return Container(
                          padding: const EdgeInsets.only(top: 10),
                          decoration: BoxDecoration(
                            border: Border(top: BorderSide(color: bottomBorder)),
                          ),
                          child: Row(
                            children: [
                              // Bottom-left: Profile icon/avatar → /settings
                              Tooltip(
                                message: user?.displayName ?? t('sidebar_settings'),
                                child: InkWell(
                                  customBorder: const CircleBorder(),
                                  onTap: () => onNavigate(AppMode.settings),
                                  child: Container(
                                    width: 44,
                                    height: 44,
                                    decoration: BoxDecoration(
                                      color: currentMode == AppMode.settings ? bottomFg : bottomBg,
                                      shape: BoxShape.circle,
                                      border: Border.all(color: bottomBorder),
                                    ),
                                    child: user != null
                                        ? ClipOval(
                                            child: (user.photoUrl ?? '').isNotEmpty
                                                ? Image.network(
                                                    user.photoUrl!,
                                                    width: 44,
                                                    height: 44,
                                                    fit: BoxFit.cover,
                                                    errorBuilder: (_, _, _) => Center(
                                                      child: Text(
                                                        user.initial,
                                                        style: TextStyle(
                                                          fontSize: 13,
                                                          fontWeight: FontWeight.w700,
                                                          color: currentMode == AppMode.settings
                                                              ? bottomInv
                                                              : bottomFg,
                                                        ),
                                                      ),
                                                    ),
                                                  )
                                                : Center(
                                                    child: Text(
                                                      user.initial,
                                                      style: TextStyle(
                                                        fontSize: 13,
                                                        fontWeight: FontWeight.w700,
                                                        color: currentMode == AppMode.settings
                                                            ? bottomInv
                                                            : bottomFg,
                                                      ),
                                                    ),
                                                  ),
                                          )
                                        : Center(
                                            child: OaIcons.icon(
                                              OaIcons.userProfile,
                                              size: 20,
                                              color: currentMode == AppMode.settings
                                                  ? bottomInv
                                                  : bottomFg,
                                            ),
                                          ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              // Bottom-center: New Chat pill button
                              Expanded(
                                child: Material(
                                  color: bottomFg,
                                  borderRadius: BorderRadius.circular(999),
                                  child: InkWell(
                                    borderRadius: BorderRadius.circular(999),
                                    onTap: onNewChat,
                                    child: Container(
                                      height: 44,
                                      padding: const EdgeInsets.symmetric(horizontal: 14),
                                      child: Row(
                                        mainAxisAlignment: MainAxisAlignment.center,
                                        children: [
                                          OaIcons.icon(
                                            OaIcons.newChat,
                                            size: 18,
                                            color: bottomInv,
                                          ),
                                          const SizedBox(width: 7),
                                          Flexible(
                                            child: Text(
                                              newChatLabel,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(
                                                color: bottomInv,
                                                fontSize: 13.5,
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
                              const SizedBox(width: 8),
                              // Bottom-right: Settings icon button
                              Tooltip(
                                message: t('sidebar_settings'),
                                child: Material(
                                  color: currentMode == AppMode.settings ? bottomFg : bottomBg,
                                  shape: const CircleBorder(),
                                  child: InkWell(
                                    customBorder: const CircleBorder(),
                                    onTap: () => onNavigate(AppMode.settings),
                                    child: Container(
                                      width: 44,
                                      height: 44,
                                      decoration: BoxDecoration(
                                        shape: BoxShape.circle,
                                        border: Border.all(color: bottomBorder),
                                      ),
                                      child: Center(
                                        child: OaIcons.icon(
                                          OaIcons.settings,
                                          size: 19,
                                          color: currentMode == AppMode.settings
                                              ? bottomInv
                                              : bottomFg,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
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

Future<void> _showThreadActionsSheet(
  BuildContext context, {
  required ChatThread thread,
  required bool pinned,
  required String appLanguage,
  required Future<void> Function() onTogglePinned,
  Future<void> Function()? onMoveToFolder,
  Future<void> Function()? onRemoveFromFolder,
  Future<void> Function()? onRename,
  Future<void> Function()? onDelete,
}) {
  final isDark = Theme.of(context).brightness == Brightness.dark;
  final sheetBg = isDark ? const Color(0xFF09090B) : const Color(0xFFFFFFFF);
  final border = isDark ? const Color(0xFF27272A) : const Color(0xFFE4E4E7);
  final fg = isDark ? const Color(0xFFFAFAFA) : const Color(0xFF09090B);
  final muted = isDark ? const Color(0xFFA1A1AA) : const Color(0xFF52525B);
  final danger = Theme.of(context).colorScheme.error;

  String label(String key) {
    const map = <String, Map<String, String>>{
      'pin': {'uk': 'Закріпити', 'en': 'Pin', 'sk': 'Pripnúť'},
      'unpin': {'uk': 'Відкріпити', 'en': 'Unpin', 'sk': 'Odopnúť'},
      'move': {'uk': 'Перемістити в папку', 'en': 'Move to folder', 'sk': 'Presunúť do priečinka'},
      'remove': {'uk': 'Прибрати з папки', 'en': 'Remove from folder', 'sk': 'Odobrať z priečinka'},
      'rename': {'uk': 'Перейменувати', 'en': 'Rename', 'sk': 'Premenovať'},
      'delete': {'uk': 'Видалити', 'en': 'Delete', 'sk': 'Odstrániť'},
    };
    return map[key]?[appLanguage] ?? map[key]?['en'] ?? key;
  }

  Widget actionTile({
    required String svg,
    required String text,
    required Color color,
    required Future<void> Function() onTap,
  }) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () {
          Navigator.of(context).pop();
          onTap();
        },
        child: Container(
          constraints: const BoxConstraints(minHeight: 48),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
          child: Row(
            children: [
              OaIcons.icon(svg, size: 19, color: color),
              const SizedBox(width: 14),
              Expanded(
                child: Text(
                  text,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w500,
                    color: color,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  return showModalBottomSheet<void>(
    context: context,
    backgroundColor: sheetBg,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
    ),
    builder: (sheetCtx) => SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 36,
                height: 4,
                margin: const EdgeInsets.only(bottom: 12),
                decoration: BoxDecoration(
                  color: muted.withValues(alpha: 0.35),
                  borderRadius: BorderRadius.circular(999),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
              child: Text(
                thread.title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 15.5,
                  fontWeight: FontWeight.w700,
                  color: fg,
                ),
              ),
            ),
            Divider(height: 1, color: border),
            const SizedBox(height: 6),
            actionTile(
              svg: OaIcons.pin,
              text: label(pinned ? 'unpin' : 'pin'),
              color: fg,
              onTap: onTogglePinned,
            ),
            if (onMoveToFolder != null)
              actionTile(
                svg: OaIcons.folder,
                text: label('move'),
                color: fg,
                onTap: onMoveToFolder,
              ),
            if (onRemoveFromFolder != null)
              actionTile(
                svg: OaIcons.folder,
                text: label('remove'),
                color: fg,
                onTap: onRemoveFromFolder,
              ),
            if (onRename != null)
              actionTile(
                svg: OaIcons.rename,
                text: label('rename'),
                color: fg,
                onTap: onRename,
              ),
            if (onDelete != null)
              actionTile(
                svg: OaIcons.trash,
                text: label('delete'),
                color: danger,
                onTap: onDelete,
              ),
          ],
        ),
      ),
    ),
  );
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
    this.appLanguage = 'uk',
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
  final String appLanguage;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final fg = isDark ? const Color(0xFFFAFAFA) : const Color(0xFF09090B);
    final muted = isDark ? const Color(0xFFA1A1AA) : const Color(0xFF52525B);
    final border = isDark ? const Color(0xFF27272A) : const Color(0xFFE4E4E7);
    final tileColor = active
        ? (isDark ? const Color(0xFF18181B) : const Color(0xFFF4F4F5))
        : Colors.transparent;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2, horizontal: 2),
      child: Material(
        color: tileColor,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          constraints: const BoxConstraints(minHeight: 50),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: active ? fg.withValues(alpha: 0.22) : border.withValues(alpha: 0.5),
            ),
          ),
          child: Row(
            children: [
              Expanded(
                child: InkWell(
                  borderRadius: const BorderRadius.horizontal(left: Radius.circular(14)),
                  onTap: () => onOpen(),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
                    child: Row(
                      children: [
                        OaIcons.icon(
                          pinned ? OaIcons.pin : OaIcons.chatBubble,
                          size: 16,
                          color: pinned || active ? fg : muted,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                thread.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: fg,
                                  fontWeight: active ? FontWeight.w700 : FontWeight.w600,
                                  fontSize: 13.5,
                                ),
                              ),
                              const SizedBox(height: 1),
                              Text(
                                thread.preview.isEmpty ? 'No messages yet' : thread.preview,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(color: muted, fontSize: 11.5),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              Material(
                color: Colors.transparent,
                child: InkWell(
                  customBorder: const CircleBorder(),
                  onTap: () => _showThreadActionsSheet(
                    context,
                    thread: thread,
                    pinned: pinned,
                    appLanguage: appLanguage,
                    onTogglePinned: onTogglePinned,
                    onMoveToFolder: onAddToFolder,
                    onRename: onRename,
                    onDelete: onDelete,
                  ),
                  child: SizedBox(
                    width: 40,
                    height: 40,
                    child: Center(
                      child: OaIcons.icon(OaIcons.more, size: 19, color: muted),
                    ),
                  ),
                ),
              ),
            ],
          ),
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
    this.onRenameThread,
    this.onDeleteThread,
    this.appLanguage = 'uk',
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
  final Future<void> Function(ChatThread thread)? onRenameThread;
  final Future<void> Function(String threadId)? onDeleteThread;
  final String appLanguage;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final fg = isDark ? const Color(0xFFFAFAFA) : const Color(0xFF09090B);
    final muted = isDark ? const Color(0xFFA1A1AA) : const Color(0xFF52525B);
    final border = isDark ? const Color(0xFF27272A) : const Color(0xFFE4E4E7);

    return ExpansionTile(
      tilePadding: const EdgeInsets.symmetric(horizontal: 4),
      childrenPadding: const EdgeInsets.only(left: 10, right: 2),
      leading: OaIcons.icon(OaIcons.folder, size: 18, color: fg),
      title: Text(folder.name, maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: Text('${threads.length} chats', style: TextStyle(fontSize: 11.5, color: muted)),
      trailing: IconButton(
        tooltip: 'Delete project',
        onPressed: () => onDeleteFolder(),
        icon: OaIcons.icon(OaIcons.trash, size: 17, color: muted),
      ),
      children: [
        if (threads.isEmpty)
          const ListTile(dense: true, title: Text('No chats in project'))
        else
          ...threads.map(
            (thread) {
              final active = thread.id == activeThreadId;
              final pinned = pinnedThreadIds.contains(thread.id);
              final tileColor = active
                  ? (isDark ? const Color(0xFF18181B) : const Color(0xFFF4F4F5))
                  : Colors.transparent;
              return Padding(
                padding: const EdgeInsets.symmetric(vertical: 2, horizontal: 2),
                child: Material(
                  color: tileColor,
                  borderRadius: BorderRadius.circular(12),
                  child: Container(
                    constraints: const BoxConstraints(minHeight: 46),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: active ? fg.withValues(alpha: 0.22) : border.withValues(alpha: 0.45),
                      ),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: InkWell(
                            borderRadius: const BorderRadius.horizontal(left: Radius.circular(12)),
                            onTap: () => onOpenThread(thread.id),
                            child: Padding(
                              padding: const EdgeInsets.fromLTRB(10, 7, 4, 7),
                              child: Row(
                                children: [
                                  OaIcons.icon(
                                    pinned ? OaIcons.pin : OaIcons.chatBubble,
                                    size: 15,
                                    color: pinned || active ? fg : muted,
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Column(
                                      mainAxisSize: MainAxisSize.min,
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          thread.title,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            color: fg,
                                            fontWeight: active ? FontWeight.w700 : FontWeight.w600,
                                            fontSize: 13,
                                          ),
                                        ),
                                        Text(
                                          thread.preview.isEmpty ? 'No messages yet' : thread.preview,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(color: muted, fontSize: 11),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                        Material(
                          color: Colors.transparent,
                          child: InkWell(
                            customBorder: const CircleBorder(),
                            onTap: () => _showThreadActionsSheet(
                              context,
                              thread: thread,
                              pinned: pinned,
                              appLanguage: appLanguage,
                              onTogglePinned: () => onTogglePinnedThread(thread.id),
                              onRemoveFromFolder: () => onRemoveThreadFromFolder(thread.id),
                              onRename: onRenameThread != null
                                  ? () => onRenameThread!(thread)
                                  : null,
                              onDelete: onDeleteThread != null
                                  ? () => onDeleteThread!(thread.id)
                                  : null,
                            ),
                            child: SizedBox(
                              width: 40,
                              height: 40,
                              child: Center(
                                child: OaIcons.icon(OaIcons.more, size: 18, color: muted),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
      ],
    );
  }
}

class _CleanSidebarRow extends StatelessWidget {
  const _CleanSidebarRow({
    required this.svg,
    required this.label,
    required this.active,
    required this.onTap,
  });

  final String svg;
  final String label;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final fg = isDark ? const Color(0xFFFAFAFA) : const Color(0xFF09090B);
    final muted = isDark ? const Color(0xFFA1A1AA) : const Color(0xFF52525B);
    final activeBg = isDark ? const Color(0xFF18181B) : const Color(0xFFF4F4F5);
    return Padding(
      padding: const EdgeInsets.only(bottom: 2),
      child: Material(
        color: active ? activeBg : Colors.transparent,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: onTap,
          child: Container(
            constraints: const BoxConstraints(minHeight: 44),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            child: Row(
              children: [
                OaIcons.icon(svg, size: 19, color: active ? fg : muted),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 14.5,
                      fontWeight: active ? FontWeight.w700 : FontWeight.w500,
                      color: active ? fg : muted,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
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
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final fg = isDark ? const Color(0xFFFAFAFA) : const Color(0xFF09090B);
    final bg = isDark ? const Color(0xFF18181B) : const Color(0xFFF4F4F5);
    final border = isDark ? const Color(0xFF27272A) : const Color(0xFFE4E4E7);
    return Container(
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: border),
      ),
      child: Row(
        children: [
          Expanded(
            child: InkWell(
              borderRadius: const BorderRadius.horizontal(left: Radius.circular(14)),
              onTap: onHistory,
              child: Container(
                height: 42,
                padding: const EdgeInsets.symmetric(horizontal: 10),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    OaIcons.icon(OaIcons.history, size: 17, color: fg),
                    const SizedBox(width: 7),
                    Flexible(
                      child: Text(
                        AppStrings.of('sidebar_history', appLanguage),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                          color: fg,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          Container(width: 1, height: 24, color: border),
          Expanded(
            child: InkWell(
              borderRadius: const BorderRadius.horizontal(right: Radius.circular(14)),
              onTap: onFolders,
              child: Container(
                height: 42,
                padding: const EdgeInsets.symmetric(horizontal: 10),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    OaIcons.icon(OaIcons.folder, size: 17, color: fg),
                    const SizedBox(width: 7),
                    Flexible(
                      child: Text(
                        AppStrings.of('sidebar_folders', appLanguage),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                          color: fg,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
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

