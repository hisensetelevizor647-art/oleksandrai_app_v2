import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme/oa_theme_tokens.dart';
import '../../../core/enums/app_mode.dart';
import '../../../shared/models/app_message.dart';
import '../../../shared/providers/app_bootstrap_provider.dart';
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
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final isDesktop = width >= 980;
    final isTablet = width >= 740 && width < 980;

    if (!isDesktop && !isTablet) {
      return Scaffold(
        appBar: _buildTopBar(context, compactTitle: true),
        drawer: _MobileModeDrawer(
          currentMode: widget.mode,
          onNavigate: (mode) {
            Navigator.of(context).pop();
            context.go(mode.route);
          },
        ),
        body: widget.child,
      );
    }

    final history = _historyForCurrentMode(ref);
    final showHistoryRail = widget.mode != AppMode.history && history.isNotEmpty;
    final tokens = Theme.of(context).extension<OaThemeTokens>();
    final sidePadding = railExtended ? 12.0 : 8.0;
    final trailingWidth = showHistoryRail ? 290.0 : 0.0;

    return Scaffold(
      appBar: _buildTopBar(context),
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
                    onPressed: () => setState(() => railExtended = !railExtended),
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
            color: Theme.of(context).colorScheme.outlineVariant.withValues(alpha: 0.55),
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
              color: Theme.of(context).colorScheme.outlineVariant.withValues(alpha: 0.55),
            ),
            SizedBox(
              width: trailingWidth,
              child: _HistoryRail(
                mode: widget.mode,
                records: history,
              ),
            ),
          ],
        ],
      ),
    );
  }

  PreferredSizeWidget _buildTopBar(
    BuildContext context, {
    bool compactTitle = false,
  }) {
    final user = ref.watch(authUserProvider).value;
    final compactMode = ref.watch(compactModeProvider);
    final assistantMode = ref.watch(assistantModeProvider);
    final modeItems = AppModeX.shellModes;

    return AppBar(
      titleSpacing: 14,
      title: Row(
        children: [
          if (compactTitle) const _LogoBadge(compact: true),
          if (compactTitle) const SizedBox(width: 8),
          Flexible(
            child: Text(
              compactTitle
                  ? 'OleksandrAi ${widget.mode.title}'
                  : 'OleksandrAi v2',
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
      actions: [
        if (!compactTitle)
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
            compactMode ? Icons.view_stream_rounded : Icons.view_agenda_outlined,
          ),
        ),
        IconButton(
          tooltip: assistantMode ? 'Disable assistant mode' : 'Enable assistant mode',
          onPressed: () =>
              ref.read(assistantModeProvider.notifier).state = !assistantMode,
          icon: Icon(
            assistantMode
                ? Icons.smart_toy_rounded
                : Icons.smart_toy_outlined,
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
              (user?.displayName?.trim().isNotEmpty == true)
                  ? user!.displayName!.trim().substring(0, 1).toUpperCase()
                  : 'OA',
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
                  Icon(Icons.history_rounded, size: 18, color: Theme.of(context).colorScheme.primary),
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
                    final item = records.reversed.toList(growable: false)[index];
                    return Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(12),
                        color: Theme.of(context).colorScheme.surfaceContainerHighest.withValues(alpha: 0.32),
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
    required this.onNavigate,
  });

  final AppMode currentMode;
  final ValueChanged<AppMode> onNavigate;

  @override
  Widget build(BuildContext context) {
    return NavigationDrawer(
      selectedIndex: AppModeX.shellModes.indexOf(currentMode),
      onDestinationSelected: (index) =>
          onNavigate(AppModeX.shellModes[index]),
      children: [
        const SizedBox(height: 12),
        const Padding(
          padding: EdgeInsets.symmetric(horizontal: 14),
          child: _LogoBadge(compact: false),
        ),
        const SizedBox(height: 8),
        ...AppModeX.shellModes.map(
          (mode) => NavigationDrawerDestination(
            icon: Icon(mode.icon),
            label: Text(mode.title),
          ),
        ),
      ],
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
          child: Text(
            'OleksandrAi',
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );
  }
}
