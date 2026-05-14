import 'package:flutter/material.dart';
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

const _folderIconOptions = <String, IconData>{
  'folder': Icons.folder_rounded,
  'work': Icons.work_rounded,
  'school': Icons.school_rounded,
  'rocket': Icons.rocket_launch_rounded,
  'favorite': Icons.favorite_rounded,
  'code': Icons.code_rounded,
};

IconData _folderIconData(String iconKey) {
  return _folderIconOptions[iconKey] ?? Icons.folder_rounded;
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
    if ((payload['type'] ?? '').toString() != 'open_route') {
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
    context.go(route);
  }

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final isDesktop = width >= 980;
    final isTablet = width >= 740 && width < 980;
    const railModes = <AppMode>[
      AppMode.chat,
      AppMode.images,
      AppMode.search,
      AppMode.translator,
      AppMode.voice,
      AppMode.alexander,
      AppMode.history,
      AppMode.settings,
    ];

    if (!isDesktop && !isTablet) {
      final sessionMode = ref.watch(chatSessionModeProvider);
      final appLanguage = ref.watch(appLanguageProvider);
      final foldersState =
          ref.watch(chatFoldersProvider).value ?? ChatFoldersState.empty;
      final chatThreadsState =
          ref.watch(chatThreadsProvider).value ?? ChatThreadsState.empty;
      return Scaffold(
        appBar: _buildMobileTopBar(context),
        drawer: _MobileModeDrawer(
          currentMode: widget.mode,
          sessionMode: sessionMode,
          chatThreads: chatThreadsState.threads,
          activeThreadId: chatThreadsState.activeThreadId,
          pinnedThreadIds: foldersState.pinnedMessageIds,
          foldersState: foldersState,
          appLanguage: appLanguage,
          onNavigate: (mode) {
            Navigator.of(context).pop();
            context.go(mode.route);
          },
          onClose: () => Navigator.of(context).pop(),
          onNewChat: () async {
            Navigator.of(context).pop();
            await _handleNewChat(context);
          },
          onOpenThread: (threadId) async {
            Navigator.of(context).pop();
            await ref
                .read(chatThreadsProvider.notifier)
                .activateThread(threadId);
            if (!mounted) {
              return;
            }
            context.go(AppMode.chat.route);
          },
          onTogglePinnedThread: (threadId) async {
            await ref.read(chatFoldersProvider.notifier).togglePinned(threadId);
          },
          onDeleteThread: (threadId) async {
            await ref.read(chatThreadsProvider.notifier).deleteThread(threadId);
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
          onTemporaryChat: () {
            ref.read(chatSessionModeProvider.notifier).state =
                ChatSessionMode.temporary;
            ref.read(chatResetCounterProvider.notifier).state++;
            Navigator.of(context).pop();
            context.go(AppMode.chat.route);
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
                  IconButton(
                    tooltip: railExtended ? 'Collapse' : 'Expand',
                    onPressed: () =>
                        setState(() => railExtended = !railExtended),
                    icon: Icon(
                      railExtended
                          ? Icons.keyboard_double_arrow_left_rounded
                          : Icons.keyboard_double_arrow_right_rounded,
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
    final profile = ref.watch(authUserProvider);
    ref.watch(selectedModelProvider);
    ref.watch(modelProfilesProvider);
    final modelLabel = _selectedModelLabel();
    return AppBar(
      titleSpacing: 8,
      title: widget.mode == AppMode.chat
          ? InkWell(
              borderRadius: BorderRadius.circular(999),
              onTap: () => _openModelPickerSheet(context),
              child: Ink(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 7,
                ),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(999),
                  color: Theme.of(
                    context,
                  ).colorScheme.primaryContainer.withValues(alpha: 0.55),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.tune_rounded, size: 17),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(modelLabel, overflow: TextOverflow.ellipsis),
                    ),
                  ],
                ),
              ),
            )
          : const Text('OleksandrAi', overflow: TextOverflow.ellipsis),
      actions: [
        IconButton(
          tooltip: 'Account',
          onPressed: () => _openAccountSheet(context),
          icon: CircleAvatar(
            radius: 16,
            backgroundColor: Theme.of(
              context,
            ).colorScheme.secondaryContainer.withValues(alpha: 0.65),
            child: Text(
              profile?.initial ?? 'OA',
              style: TextStyle(
                fontSize: 11,
                color: Theme.of(context).colorScheme.onSecondaryContainer,
              ),
            ),
          ),
        ),
        IconButton(
          tooltip: 'New chat',
          onPressed: () => _handleNewChat(context),
          icon: const Icon(Icons.add_comment_rounded),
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
        const SizedBox(width: 4),
      ],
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
      AppMode.voice,
      AppMode.alexander,
      AppMode.history,
      AppMode.settings,
    ];
    final modelLabel = _selectedModelLabel();

    return AppBar(
      titleSpacing: 14,
      title: Row(
        children: [
          const Text('OleksandrAi v2'),
          if (widget.mode == AppMode.chat) ...[
            const SizedBox(width: 12),
            OutlinedButton.icon(
              onPressed: () => _openModelPickerSheet(context),
              icon: const Icon(Icons.tune_rounded, size: 16),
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
          icon: const Icon(Icons.add_comment_rounded),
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
            compactMode ? Icons.view_stream_rounded : Icons.view_agenda_rounded,
          ),
        ),
        IconButton(
          tooltip: assistantMode
              ? 'Disable assistant mode'
              : 'Enable assistant mode',
          onPressed: () =>
              ref.read(assistantModeProvider.notifier).state = !assistantMode,
          icon: Icon(assistantMode ? Icons.smart_toy_rounded : Icons.smart_toy),
        ),
        IconButton(
          tooltip: 'Toggle theme',
          onPressed: () => ref.read(themeModeProvider.notifier).toggle(),
          icon: Icon(
            Theme.of(context).brightness == Brightness.dark
                ? Icons.light_mode_rounded
                : Icons.dark_mode_rounded,
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(right: 10),
          child: CircleAvatar(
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
                        icon: const Icon(Icons.login_rounded),
                        label: const Text('Sign in'),
                      )
                    else
                      OutlinedButton.icon(
                        onPressed: () async {
                          Navigator.of(sheetContext).pop();
                          await ref.read(authRepositoryProvider).signOut();
                          await refreshAuthUser(ref);
                        },
                        icon: const Icon(Icons.logout_rounded),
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
    if (sessionMode == ChatSessionMode.temporary) {
      ref.read(chatSessionModeProvider.notifier).state =
          ChatSessionMode.persistent;
      ref.read(chatResetCounterProvider.notifier).state++;
      await ref.read(chatThreadsProvider.notifier).startNewThread();
    } else {
      await ref.read(chatThreadsProvider.notifier).startNewThread();
    }

    if (!mounted) {
      return;
    }
    if (widget.mode != AppMode.chat) {
      context.go(AppMode.chat.route);
    }
  }

  List<AppMessage> _historyForCurrentMode(WidgetRef ref) {
    switch (widget.mode) {
      case AppMode.chat:
        return ref.watch(chatMessageStoreProvider).value ?? const [];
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

  Future<void> _openModelPickerSheet(BuildContext context) async {
    final selectedId = ref.read(selectedModelProvider);
    final profiles = ref.read(modelProfilesProvider);

    final picked = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) {
        return SafeArea(
          child: ListView(
            shrinkWrap: true,
            children: [
              const ListTile(title: Text('Select model')),
              ...profiles.map(
                (profile) => ListTile(
                  leading: Icon(
                    profile.id == selectedId
                        ? Icons.check_circle_rounded
                        : Icons.circle,
                  ),
                  title: Text(profile.displayName),
                  subtitle: Text(profile.id),
                  onTap: () => Navigator.of(sheetContext).pop(profile.id),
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
    ref.read(selectedModelProvider.notifier).state = picked;
    ref.read(parityStorageProvider).setAiMode(picked);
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
                    Icons.history_rounded,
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
    required this.sessionMode,
    required this.chatThreads,
    required this.activeThreadId,
    required this.pinnedThreadIds,
    required this.foldersState,
    required this.appLanguage,
    required this.onNavigate,
    required this.onClose,
    required this.onNewChat,
    required this.onOpenThread,
    required this.onTogglePinnedThread,
    required this.onDeleteThread,
    required this.onCreateProjectFolder,
    required this.onAssignThreadToFolder,
    required this.onRemoveThreadFromFolder,
    required this.onDeleteProjectFolder,
    required this.onPinThreadToHome,
    required this.onTemporaryChat,
  });

  final AppMode currentMode;
  final ChatSessionMode sessionMode;
  final List<ChatThread> chatThreads;
  final String activeThreadId;
  final Set<String> pinnedThreadIds;
  final ChatFoldersState foldersState;
  final String appLanguage;
  final ValueChanged<AppMode> onNavigate;
  final void Function() onClose;
  final void Function() onNewChat;
  final Future<void> Function(String threadId) onOpenThread;
  final Future<void> Function(String threadId) onTogglePinnedThread;
  final Future<void> Function(String threadId) onDeleteThread;
  final Future<void> Function(String folderName, String icon)
  onCreateProjectFolder;
  final Future<void> Function(String threadId, String folderId)
  onAssignThreadToFolder;
  final Future<void> Function(String threadId) onRemoveThreadFromFolder;
  final Future<void> Function(String folderId) onDeleteProjectFolder;
  final Future<void> Function(String threadId, String title) onPinThreadToHome;
  final void Function() onTemporaryChat;

  @override
  Widget build(BuildContext context) {
    final t = (String key) => AppStrings.of(key, appLanguage);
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

    return Drawer(
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 6, 14, 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(child: _LogoBadge(compact: false)),
                  IconButton(
                    tooltip: 'Close panel',
                    onPressed: onClose,
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Container(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(24),
                  color: Theme.of(context).colorScheme.primaryContainer,
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: TextButton.icon(
                        onPressed: onNewChat,
                        icon: const Icon(Icons.add_comment_rounded),
                        label: Text(t('sidebar_new_chat')),
                      ),
                    ),
                    PopupMenuButton<String>(
                      tooltip: t('sidebar_chat_mode'),
                      icon: Icon(
                        sessionMode == ChatSessionMode.temporary
                            ? Icons.timer
                            : Icons.timer_rounded,
                      ),
                      onSelected: (value) {
                        if (value == 'new') {
                          onNewChat();
                          return;
                        }
                        onTemporaryChat();
                      },
                      itemBuilder: (context) => [
                        PopupMenuItem(
                          value: 'new',
                          child: Text(t('sidebar_new_chat')),
                        ),
                        PopupMenuItem(
                          value: 'temporary',
                          child: Text(t('sidebar_temporary_chat')),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              _DrawerItem(
                icon: AppMode.alexander.icon,
                activeIcon: AppMode.alexander.selectedIcon,
                label: AppMode.alexander.title,
                active: currentMode == AppMode.alexander,
                onTap: () => onNavigate(AppMode.alexander),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: _DrawerIconModeAction(
                      icon: AppMode.images.icon,
                      activeIcon: AppMode.images.selectedIcon,
                      tooltip: AppMode.images.title,
                      active: currentMode == AppMode.images,
                      onTap: () => onNavigate(AppMode.images),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _DrawerIconModeAction(
                      icon: AppMode.search.icon,
                      activeIcon: AppMode.search.selectedIcon,
                      tooltip: AppMode.search.title,
                      active: currentMode == AppMode.search,
                      onTap: () => onNavigate(AppMode.search),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _DrawerIconModeAction(
                      icon: AppMode.translator.icon,
                      activeIcon: AppMode.translator.selectedIcon,
                      tooltip: AppMode.translator.title,
                      active: currentMode == AppMode.translator,
                      onTap: () => onNavigate(AppMode.translator),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              _DrawerItem(
                icon: AppMode.voice.icon,
                activeIcon: AppMode.voice.selectedIcon,
                label: AppMode.voice.title,
                active: currentMode == AppMode.voice,
                onTap: () => onNavigate(AppMode.voice),
              ),
              const SizedBox(height: 10),
              _DrawerItem(
                icon: AppMode.history.icon,
                activeIcon: AppMode.history.selectedIcon,
                label: t('sidebar_history'),
                active: currentMode == AppMode.history,
                onTap: () => onNavigate(AppMode.history),
              ),
              const SizedBox(height: 10),
              _DrawerItem(
                icon: Icons.public_rounded,
                label: 'Oleksandrai Services',
                active: false,
                onTap: () {
                  Navigator.of(context).pop();
                  context.push(
                    '/browser?url=https%3A%2F%2Foleksandraiservice.netlify.app%2F',
                  );
                },
              ),
              const SizedBox(height: 10),
              Expanded(
                child: ListView(
                  children: [
                    Text(
                      'Folders',
                      style: Theme.of(context).textTheme.titleSmall,
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            'Saved folders',
                            style: Theme.of(context).textTheme.titleSmall,
                          ),
                        ),
                        IconButton(
                          tooltip: t('sidebar_create_project'),
                          onPressed: () => _showCreateFolderDialog(context),
                          icon: const Icon(Icons.create_new_folder),
                        ),
                      ],
                    ),
                    if (foldersState.folders.isEmpty)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        child: const Text('No folders yet'),
                      )
                    else
                      ...foldersState.folders.map(
                        (folder) => _ProjectFolderTile(
                          folder: folder,
                          threads: sortedThreads
                              .where(
                                (thread) =>
                                    foldersState.messageFolderById[thread.id] ==
                                    folder.id,
                              )
                              .toList(growable: false),
                          activeThreadId: activeThreadId,
                          pinnedThreadIds: pinnedThreadIds,
                          onOpenThread: onOpenThread,
                          onTogglePinnedThread: onTogglePinnedThread,
                          onRemoveThreadFromFolder: onRemoveThreadFromFolder,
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
                    else
                      ...unassignedThreads.map(
                        (thread) => _ThreadTile(
                          thread: thread,
                          active: thread.id == activeThreadId,
                          pinned: pinnedThreadIds.contains(thread.id),
                          onOpen: () => onOpenThread(thread.id),
                          onTogglePinned: () => onTogglePinnedThread(thread.id),
                          onDelete: () => onDeleteThread(thread.id),
                          onAddToFolder: () => _showAssignFolderSheet(
                            context: context,
                            threadId: thread.id,
                          ),
                          onPinHome: () =>
                              onPinThreadToHome(thread.id, thread.title),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              _DrawerItem(
                icon: AppMode.settings.icon,
                activeIcon: AppMode.settings.selectedIcon,
                label: t('sidebar_settings'),
                active: currentMode == AppMode.settings,
                onTap: () => onNavigate(AppMode.settings),
              ),
            ],
          ),
        ),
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
                  decoration: const InputDecoration(hintText: 'Project name'),
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  initialValue: selectedIcon,
                  decoration: const InputDecoration(labelText: 'Folder icon'),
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
                leading: const Icon(Icons.create_new_folder),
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
  });

  final ChatThread thread;
  final bool active;
  final bool pinned;
  final Future<void> Function() onOpen;
  final Future<void> Function() onTogglePinned;
  final Future<void> Function() onDelete;
  final Future<void> Function() onAddToFolder;
  final Future<void> Function() onPinHome;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      dense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 4),
      leading: pinned
          ? const Icon(Icons.push_pin_rounded, size: 18)
          : const Icon(Icons.chat_bubble_outline_rounded, size: 18),
      title: Text(thread.title, maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: Text(
        thread.preview.isEmpty ? 'No messages yet' : thread.preview,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      tileColor: active
          ? Theme.of(
              context,
            ).colorScheme.secondaryContainer.withValues(alpha: 0.45)
          : null,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      onTap: () {
        onOpen();
      },
      trailing: PopupMenuButton<String>(
        onSelected: (value) {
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
          PopupMenuItem(value: 'pin', child: Text(pinned ? 'Unpin' : 'Pin')),
          const PopupMenuItem(value: 'folder', child: Text('Add to project')),
          const PopupMenuItem(
            value: 'pin_home',
            child: Text('Pin to home screen'),
          ),
          const PopupMenuItem(value: 'delete', child: Text('Delete chat')),
        ],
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
        icon: const Icon(Icons.delete_outline_rounded, size: 18),
      ),
      children: [
        if (threads.isEmpty)
          const ListTile(dense: true, title: Text('No chats in project'))
        else
          ...threads.map(
            (thread) => ListTile(
              dense: true,
              contentPadding: const EdgeInsets.symmetric(horizontal: 2),
              leading: pinnedThreadIds.contains(thread.id)
                  ? const Icon(Icons.push_pin_rounded, size: 16)
                  : const Icon(Icons.chat_bubble_outline_rounded, size: 16),
              title: Text(
                thread.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              subtitle: Text(
                thread.preview.isEmpty ? 'No messages yet' : thread.preview,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              selected: thread.id == activeThreadId,
              onTap: () {
                onOpenThread(thread.id);
              },
              trailing: PopupMenuButton<String>(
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
          ),
      ],
    );
  }
}

class _DrawerIconModeAction extends StatelessWidget {
  const _DrawerIconModeAction({
    required this.icon,
    required this.activeIcon,
    required this.tooltip,
    required this.onTap,
    required this.active,
  });

  final IconData icon;
  final IconData activeIcon;
  final String tooltip;
  final void Function() onTap;
  final bool active;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Ink(
          height: 44,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            color: active
                ? Theme.of(
                    context,
                  ).colorScheme.primaryContainer.withValues(alpha: 0.75)
                : Theme.of(
                    context,
                  ).colorScheme.surfaceContainerHighest.withValues(alpha: 0.3),
            border: Border.all(
              color: active
                  ? Theme.of(
                      context,
                    ).colorScheme.primary.withValues(alpha: 0.45)
                  : Theme.of(
                      context,
                    ).colorScheme.outlineVariant.withValues(alpha: 0.4),
            ),
          ),
          child: Center(
            child: _PremiumModeGlyph(
              icon: active ? activeIcon : icon,
              active: active,
              size: 18,
            ),
          ),
        ),
      ),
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
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: ListTile(
        onTap: onTap,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        tileColor: active
            ? Theme.of(
                context,
              ).colorScheme.primaryContainer.withValues(alpha: 0.52)
            : null,
        leading: _PremiumModeGlyph(
          icon: active ? (activeIcon ?? icon) : icon,
          active: active,
          size: 18,
        ),
        title: Text(label),
      ),
    );
  }
}

class _PremiumModeGlyph extends StatelessWidget {
  const _PremiumModeGlyph({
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
          'assets/branding/ai-open-icon.png',
          fit: BoxFit.contain,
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
