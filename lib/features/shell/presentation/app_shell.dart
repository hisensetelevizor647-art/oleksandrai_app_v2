import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme/oa_theme_tokens.dart';
import '../../../core/enums/app_mode.dart';
import '../../../shared/providers/app_bootstrap_provider.dart';

class AppShell extends ConsumerStatefulWidget {
  const AppShell({super.key, required this.mode, required this.child});

  final AppMode mode;
  final Widget child;

  @override
  ConsumerState<AppShell> createState() => _AppShellState();
}

class _AppShellState extends ConsumerState<AppShell> {
  bool expanded = true;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<OaThemeTokens>()!;
    final width = MediaQuery.sizeOf(context).width;
    final isDesktop = width >= 980;

    if (!isDesktop) {
      return Scaffold(
        appBar: _buildAppBar(context),
        drawer: Drawer(
          child: _SidebarContent(
            expanded: true,
            current: widget.mode,
            onNavigate: (mode) {
              Navigator.of(context).pop();
              context.go(mode.route);
            },
          ),
        ),
        body: widget.child,
      );
    }

    final sidebarWidth = expanded
        ? tokens.sidebarExpandedWidth
        : tokens.sidebarCollapsedWidth;

    return Scaffold(
      appBar: _buildAppBar(context),
      body: Row(
        children: [
          AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            curve: Curves.easeOut,
            width: sidebarWidth,
            decoration: BoxDecoration(
              color: Theme.of(context).cardColor,
              border: Border(
                right: BorderSide(
                  color: Theme.of(context).dividerColor.withValues(alpha: 0.25),
                ),
              ),
            ),
            child: _SidebarContent(
              expanded: expanded,
              current: widget.mode,
              onToggle: () => setState(() => expanded = !expanded),
              onNavigate: (mode) => context.go(mode.route),
            ),
          ),
          Expanded(child: widget.child),
        ],
      ),
    );
  }

  PreferredSizeWidget _buildAppBar(BuildContext context) {
    final user = ref.watch(authUserProvider).value;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return AppBar(
      titleSpacing: 16,
      title: Row(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: Image.asset(
              'assets/branding/ai-open-icon.png',
              width: 28,
              height: 28,
              fit: BoxFit.contain,
            ),
          ),
          const SizedBox(width: 10),
          Text('OleksandrAi ${widget.mode.title}'),
        ],
      ),
      actions: [
        IconButton(
          onPressed: () => ref.read(themeModeProvider.notifier).toggle(),
          tooltip: 'Toggle theme',
          icon: Icon(
            isDark ? Icons.light_mode_outlined : Icons.dark_mode_outlined,
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(right: 12),
          child: CircleAvatar(
            radius: 16,
            backgroundColor: Theme.of(
              context,
            ).colorScheme.primary.withValues(alpha: 0.12),
            child: Text(
              (user?.displayName?.trim().isNotEmpty == true)
                  ? user!.displayName!.trim().substring(0, 1).toUpperCase()
                  : 'OA',
              style: TextStyle(
                fontSize: 11,
                color: Theme.of(context).colorScheme.primary,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _SidebarContent extends StatelessWidget {
  const _SidebarContent({
    required this.expanded,
    required this.current,
    required this.onNavigate,
    this.onToggle,
  });

  final bool expanded;
  final AppMode current;
  final void Function(AppMode mode) onNavigate;
  final void Function()? onToggle;

  @override
  Widget build(BuildContext context) {
    final modes = AppModeX.shellModes;
    final colorScheme = Theme.of(context).colorScheme;

    return Column(
      children: [
        const SizedBox(height: 10),
        if (onToggle != null)
          Align(
            alignment: expanded ? Alignment.centerRight : Alignment.center,
            child: IconButton(
              tooltip: expanded ? 'Collapse' : 'Expand',
              onPressed: onToggle,
              icon: Stack(
                alignment: Alignment.center,
                children: [
                  if (expanded)
                    const Icon(Icons.keyboard_double_arrow_left_rounded)
                  else ...[
                    ClipOval(
                      child: Container(
                        width: 26,
                        height: 26,
                        color: Colors.white,
                        child: Image.asset(
                          'assets/branding/ai-open-icon.png',
                          fit: BoxFit.contain,
                        ),
                      ),
                    ),
                    const Positioned.fill(
                      child: Align(
                        alignment: Alignment.center,
                        child: Icon(Icons.circle_outlined, size: 26),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        if (expanded)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
            child: Row(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: Container(
                    width: 34,
                    height: 34,
                    color: Colors.white,
                    child: Image.asset(
                      'assets/branding/ai-open-icon.png',
                      fit: BoxFit.contain,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Text('OleksandrAi', style: TextStyle(color: colorScheme.onSurface)),
              ],
            ),
          ),
        Expanded(
          child: ListView.separated(
            itemCount: modes.length,
            separatorBuilder: (_, _) => const SizedBox(height: 4),
            padding: EdgeInsets.symmetric(
              horizontal: expanded ? 10 : 6,
              vertical: 8,
            ),
            itemBuilder: (context, index) {
              final mode = modes[index];
              final active = mode == current;
              return Tooltip(
                message: mode.title,
                child: ListTile(
                  dense: true,
                  selected: active,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  selectedTileColor: colorScheme.primary.withValues(alpha: 0.1),
                  contentPadding: EdgeInsets.symmetric(
                    horizontal: expanded ? 12 : 0,
                  ),
                  leading: Icon(mode.icon, size: 20),
                  title: expanded ? Text(mode.title) : null,
                  onTap: () => onNavigate(mode),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}
