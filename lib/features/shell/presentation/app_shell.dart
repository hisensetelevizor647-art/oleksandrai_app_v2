import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme/oa_theme_tokens.dart';
import '../../../core/enums/app_mode.dart';
import '../../../core/enums/chat_session_mode.dart';
import '../../../shared/models/app_message.dart';
import '../../../shared/providers/app_bootstrap_provider.dart';
import '../../../shared/providers/chat_folders_provider.dart';
import '../../../shared/providers/message_store_provider.dart';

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

    if (!isDesktop && !isTablet) {
      final sessionMode = ref.watch(chatSessionModeProvider);
      final foldersState = ref.watch(chatFoldersProvider).value;
      return Scaffold(
        appBar: _buildMobileTopBar(context),
        drawer: _MobileModeDrawer(
          currentMode: widget.mode,
          sessionMode: sessionMode,
          chatHistoryLane:
              ref.watch(chatMessageStoreProvider).value ?? const [],
          pinnedMessageIds: foldersState?.pinnedMessageIds ?? const <String>{},
          onNavigate: (mode) {
            Navigator.of(context).pop();
            context.go(mode.route);
          },
          onClose: () => Navigator.of(context).pop(),
          onNewChat: () async {
            Navigator.of(context).pop();
            await _handleNewChat(context);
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
              selectedIndex: AppModeX.shellModes.indexOf(widget.mode),
              onDestinationSelected: (index) {
                context.go(AppModeX.shellModes[index].route);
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
              destinations: AppModeX.shellModes
                  .map(
                    (mode) => NavigationRailDestination(
                      icon: Icon(mode.icon),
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
    return AppBar(
      titleSpacing: 8,
      title: const Text('OleksandrAi', overflow: TextOverflow.ellipsis),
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
          icon: const Icon(Icons.add_comment_outlined),
        ),
        IconButton(
          tooltip: 'Widgets',
          onPressed: () => context.go(AppMode.widgets.route),
          icon: const Icon(Icons.widgets_outlined),
        ),
        const SizedBox(width: 4),
      ],
    );
  }

  PreferredSizeWidget _buildDesktopTopBar(BuildContext context) {
    final user = ref.watch(authUserProvider);
    final compactMode = ref.watch(compactModeProvider);
    final assistantMode = ref.watch(assistantModeProvider);
    final modeItems = AppModeX.shellModes;

    return AppBar(
      titleSpacing: 14,
      title: const Text('OleksandrAi v2'),
      actions: [
        PopupMenuButton<AppMode>(
          tooltip: 'Switch mode',
          initialValue: widget.mode,
          onSelected: (mode) => context.go(mode.route),
          itemBuilder: (context) => modeItems
              .map(
                (mode) => PopupMenuItem(
                  value: mode,
                  child: Row(
                    children: [
                      Icon(mode.icon, size: 18),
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
              avatar: Icon(widget.mode.icon, size: 18),
              label: Text(widget.mode.title),
            ),
          ),
        ),
        IconButton(
          tooltip: compactMode ? 'Disable compact mode' : 'Enable compact mode',
          onPressed: () =>
              ref.read(compactModeProvider.notifier).state = !compactMode,
          icon: Icon(
            compactMode
                ? Icons.view_stream_rounded
                : Icons.view_agenda_outlined,
          ),
        ),
        IconButton(
          tooltip: assistantMode
              ? 'Disable assistant mode'
              : 'Enable assistant mode',
          onPressed: () =>
              ref.read(assistantModeProvider.notifier).state = !assistantMode,
          icon: Icon(
            assistantMode ? Icons.smart_toy_rounded : Icons.smart_toy_outlined,
          ),
        ),
        IconButton(
          tooltip: 'Toggle theme',
          onPressed: () => ref.read(themeModeProvider.notifier).toggle(),
          icon: Icon(
            Theme.of(context).brightness == Brightness.dark
                ? Icons.light_mode_outlined
                : Icons.dark_mode_outlined,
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
    if (sessionMode == ChatSessionMode.persistent) {
      await ref.read(chatMessageStoreProvider.notifier).clear();
    }
    ref.read(chatSessionModeProvider.notifier).state =
        ChatSessionMode.persistent;
    ref.read(chatResetCounterProvider.notifier).state++;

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
                        borderRadius: BorderRadius.circular(12),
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
    required this.chatHistoryLane,
    required this.pinnedMessageIds,
    required this.onNavigate,
    required this.onClose,
    required this.onNewChat,
    required this.onTemporaryChat,
  });

  final AppMode currentMode;
  final ChatSessionMode sessionMode;
  final List<AppMessage> chatHistoryLane;
  final Set<String> pinnedMessageIds;
  final ValueChanged<AppMode> onNavigate;
  final void Function() onClose;
  final void Function() onNewChat;
  final void Function() onTemporaryChat;

  @override
  Widget build(BuildContext context) {
    final sortedLane = [...chatHistoryLane]
      ..sort((a, b) {
        final aPinned = pinnedMessageIds.contains(a.id);
        final bPinned = pinnedMessageIds.contains(b.id);
        if (aPinned != bPinned) {
          return aPinned ? -1 : 1;
        }
        return b.timestamp.compareTo(a.timestamp);
      });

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
                  borderRadius: BorderRadius.circular(14),
                  color: Theme.of(context).colorScheme.primaryContainer,
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: TextButton.icon(
                        onPressed: onNewChat,
                        icon: const Icon(Icons.add_comment_outlined),
                        label: const Text('New chat'),
                      ),
                    ),
                    PopupMenuButton<String>(
                      tooltip: 'Chat mode',
                      icon: Icon(
                        sessionMode == ChatSessionMode.temporary
                            ? Icons.timer
                            : Icons.timer_outlined,
                      ),
                      onSelected: (value) {
                        if (value == 'new') {
                          onNewChat();
                          return;
                        }
                        onTemporaryChat();
                      },
                      itemBuilder: (context) => const [
                        PopupMenuItem(value: 'new', child: Text('New chat')),
                        PopupMenuItem(
                          value: 'temporary',
                          child: Text('Temporary chat'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              _DrawerItem(
                icon: Icons.auto_awesome_rounded,
                label: 'OleksandrTest',
                active: currentMode == AppMode.alexander,
                onTap: () => onNavigate(AppMode.alexander),
              ),
              _DrawerItem(
                icon: Icons.code_rounded,
                label: 'Code Studio',
                active: currentMode == AppMode.code,
                onTap: () => onNavigate(AppMode.code),
              ),
              _DrawerItem(
                icon: Icons.history_rounded,
                label: 'History',
                active: currentMode == AppMode.history,
                onTap: () => onNavigate(AppMode.history),
              ),
              const SizedBox(height: 10),
              Row(
                mainAxisAlignment: MainAxisAlignment.start,
                children: [
                  _MiniModeIcon(
                    icon: AppMode.search.icon,
                    active: currentMode == AppMode.search,
                    onTap: () => onNavigate(AppMode.search),
                  ),
                  const SizedBox(width: 8),
                  _MiniModeIcon(
                    icon: AppMode.translator.icon,
                    active: currentMode == AppMode.translator,
                    onTap: () => onNavigate(AppMode.translator),
                  ),
                  const SizedBox(width: 8),
                  _MiniModeIcon(
                    icon: AppMode.images.icon,
                    active: currentMode == AppMode.images,
                    onTap: () => onNavigate(AppMode.images),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(10),
                  child: SizedBox(
                    height: 48,
                    child: chatHistoryLane.isEmpty
                        ? const Align(
                            alignment: Alignment.centerLeft,
                            child: Text('Main chat history is empty'),
                          )
                        : ListView.separated(
                            scrollDirection: Axis.horizontal,
                            itemCount: sortedLane.length.clamp(0, 20),
                            separatorBuilder: (_, _) =>
                                const SizedBox(width: 8),
                            itemBuilder: (context, index) {
                              final message = sortedLane[index];
                              final pinned = pinnedMessageIds.contains(
                                message.id,
                              );
                              return Container(
                                width: 170,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 8,
                                ),
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(12),
                                  color: Theme.of(context)
                                      .colorScheme
                                      .surfaceContainerHighest
                                      .withValues(alpha: 0.35),
                                ),
                                child: Row(
                                  children: [
                                    if (pinned) ...[
                                      Icon(
                                        Icons.push_pin_rounded,
                                        size: 14,
                                        color: Theme.of(
                                          context,
                                        ).colorScheme.primary,
                                      ),
                                      const SizedBox(width: 4),
                                    ],
                                    Expanded(
                                      child: Text(
                                        message.content,
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                        style: Theme.of(
                                          context,
                                        ).textTheme.bodySmall,
                                      ),
                                    ),
                                  ],
                                ),
                              );
                            },
                          ),
                  ),
                ),
              ),
              const Spacer(),
              _DrawerItem(
                icon: Icons.settings_outlined,
                label: 'Settings',
                active: currentMode == AppMode.settings,
                onTap: () => onNavigate(AppMode.settings),
              ),
            ],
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
  });

  final IconData icon;
  final String label;
  final void Function() onTap;
  final bool active;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: ListTile(
        onTap: onTap,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        tileColor: active
            ? Theme.of(
                context,
              ).colorScheme.secondaryContainer.withValues(alpha: 0.55)
            : null,
        leading: Icon(icon),
        title: Text(label),
      ),
    );
  }
}

class _MiniModeIcon extends StatelessWidget {
  const _MiniModeIcon({
    required this.icon,
    required this.active,
    required this.onTap,
  });

  final IconData icon;
  final bool active;
  final void Function() onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: onTap,
      child: Ink(
        width: 44,
        height: 40,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(14),
          color: active
              ? Theme.of(
                  context,
                ).colorScheme.secondaryContainer.withValues(alpha: 0.6)
              : Theme.of(
                  context,
                ).colorScheme.surfaceContainerHighest.withValues(alpha: 0.3),
        ),
        child: Icon(icon, size: 20),
      ),
    );
  }
}

class _LogoBadge extends StatelessWidget {
  const _LogoBadge({required this.compact});

  final bool compact;

  @override
  Widget build(BuildContext context) {
    final icon = ClipRRect(
      borderRadius: BorderRadius.circular(14),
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
