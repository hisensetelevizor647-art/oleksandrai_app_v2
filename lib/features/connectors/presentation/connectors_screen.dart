import 'package:dio/dio.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../../core/connectors/mcp_connector_health.dart';
import '../../../core/connectors/mcp_connectors.dart';
import '../../../core/network/mcp_oauth_service.dart';
import '../../../core/services/firestore_sync_service.dart';
import '../../../core/utils/external_link_launcher.dart';
import '../../../shared/providers/app_bootstrap_provider.dart';
import '../../../shared/widgets/oa_icons.dart';

enum _ConnectorStatusFilter {
  all,
  connected,
  attention,
  tokenMissing,
  expired,
  error,
  unknown,
}

extension _ConnectorStatusFilterX on _ConnectorStatusFilter {
  String get label {
    switch (this) {
      case _ConnectorStatusFilter.all:
        return 'All';
      case _ConnectorStatusFilter.connected:
        return 'Connected';
      case _ConnectorStatusFilter.attention:
        return 'Attention';
      case _ConnectorStatusFilter.tokenMissing:
        return 'Token missing';
      case _ConnectorStatusFilter.expired:
        return 'Expired';
      case _ConnectorStatusFilter.error:
        return 'Error';
      case _ConnectorStatusFilter.unknown:
        return 'Unknown';
    }
  }
}

class ConnectorsScreen extends ConsumerStatefulWidget {
  const ConnectorsScreen({super.key});

  @override
  ConsumerState<ConnectorsScreen> createState() => _ConnectorsScreenState();
}

class _ConnectorsScreenState extends ConsumerState<ConnectorsScreen> {
  final Map<String, TextEditingController> tokenControllers =
      <String, TextEditingController>{};
  final Map<String, bool> testingByConnector = <String, bool>{};
  final TextEditingController searchController = TextEditingController();

  Map<String, McpConnectorHealthRecord> healthByConnector =
      const <String, McpConnectorHealthRecord>{};
  McpConnectorCategory? selectedCategory;
  _ConnectorStatusFilter selectedStatusFilter = _ConnectorStatusFilter.all;

  bool loading = true;
  bool refreshingAll = false;
  String? statusMessage;

  @override
  void initState() {
    super.initState();
    _loadHubData();
  }

  @override
  void dispose() {
    for (final controller in tokenControllers.values) {
      controller.dispose();
    }
    searchController.dispose();
    super.dispose();
  }

  Future<void> _loadHubData() async {
    final savedTokens = await readMcpConnectorTokens(ref);
    final savedHealth = await readMcpConnectorHealthMap(ref);

    for (final connector in mcpConnectorDefinitions) {
      tokenControllers.putIfAbsent(
        connector.id,
        () => TextEditingController(text: savedTokens[connector.id] ?? ''),
      );
      testingByConnector.putIfAbsent(connector.id, () => false);
    }

    if (!mounted) {
      return;
    }
    setState(() {
      healthByConnector = savedHealth;
      loading = false;
    });
  }

  Future<void> _refreshHealthState() async {
    final savedHealth = await readMcpConnectorHealthMap(ref);
    if (!mounted) {
      return;
    }
    setState(() => healthByConnector = savedHealth);
  }

  McpConnectorHealthRecord _effectiveHealth(McpConnectorDefinition connector) {
    final token = (tokenControllers[connector.id]?.text ?? '').trim();
    final current = healthByConnector[connector.id];

    if (token.isEmpty) {
      return McpConnectorHealthRecord(
        state: McpConnectorHealthState.tokenMissing,
        checkedAt: current?.checkedAt ?? DateTime.now(),
        message: current?.message.isNotEmpty == true
            ? current!.message
            : 'Token is required',
      );
    }

    if (current == null ||
        current.state == McpConnectorHealthState.tokenMissing) {
      return McpConnectorHealthRecord(
        state: McpConnectorHealthState.unknown,
        checkedAt: DateTime.now(),
        message: 'Token saved. Run test to verify connectivity.',
      );
    }

    return current;
  }

  bool _matchesSearch(McpConnectorDefinition connector, String query) {
    if (query.isEmpty) {
      return true;
    }
    final text =
        '${connector.name} ${connector.description} ${connector.endpoint}'
            .toLowerCase();
    return text.contains(query);
  }

  bool _matchesStatus(McpConnectorHealthRecord health) {
    switch (selectedStatusFilter) {
      case _ConnectorStatusFilter.all:
        return true;
      case _ConnectorStatusFilter.connected:
        return health.state == McpConnectorHealthState.connected;
      case _ConnectorStatusFilter.attention:
        return health.state != McpConnectorHealthState.connected;
      case _ConnectorStatusFilter.tokenMissing:
        return health.state == McpConnectorHealthState.tokenMissing;
      case _ConnectorStatusFilter.expired:
        return health.state == McpConnectorHealthState.expired;
      case _ConnectorStatusFilter.error:
        return health.state == McpConnectorHealthState.error;
      case _ConnectorStatusFilter.unknown:
        return health.state == McpConnectorHealthState.unknown;
    }
  }

  List<McpConnectorDefinition> _filteredConnectors() {
    final query = searchController.text.trim().toLowerCase();
    return mcpConnectorDefinitions
        .where((connector) {
          if (selectedCategory != null &&
              connector.category != selectedCategory) {
            return false;
          }
          if (!_matchesSearch(connector, query)) {
            return false;
          }
          final health = _effectiveHealth(connector);
          if (!_matchesStatus(health)) {
            return false;
          }
          return true;
        })
        .toList(growable: false);
  }

  Map<McpConnectorCategory, List<McpConnectorDefinition>> _groupByCategory(
    List<McpConnectorDefinition> list,
  ) {
    final grouped = <McpConnectorCategory, List<McpConnectorDefinition>>{};
    for (final connector in list) {
      final bucket = grouped.putIfAbsent(
        connector.category,
        () => <McpConnectorDefinition>[],
      );
      bucket.add(connector);
    }
    return grouped;
  }

  Future<void> _saveToken(McpConnectorDefinition connector) async {
    final token = tokenControllers[connector.id]?.text ?? '';
    await setMcpConnectorToken(ref, connectorId: connector.id, token: token);
    await _refreshHealthState();
    ref.read(firestoreSyncServiceProvider).scheduleSyncMcp();
    if (!mounted) {
      return;
    }
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text('${connector.name}: token saved')));
  }

  McpConnectorHealthState _healthStateFromError(String message) {
    final raw = message.toLowerCase();
    if (raw.contains('401') ||
        raw.contains('unauthorized') ||
        raw.contains('forbidden') ||
        raw.contains('token')) {
      return McpConnectorHealthState.expired;
    }
    return McpConnectorHealthState.error;
  }

  Future<bool> _testConnection(
    McpConnectorDefinition connector, {
    bool showFeedback = true,
  }) async {
    final token = (tokenControllers[connector.id]?.text ?? '').trim();
    if (token.isEmpty) {
      await setMcpConnectorHealth(
        ref,
        connectorId: connector.id,
        state: McpConnectorHealthState.tokenMissing,
        message: 'Token is required',
      );
      await _refreshHealthState();
      if (!mounted || !showFeedback) {
        return false;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('${connector.name}: token is required')),
      );
      return false;
    }

    setState(() {
      testingByConnector[connector.id] = true;
      statusMessage = null;
    });

    try {
      final snapshot = await ref
          .read(mcpConnectorClientProvider)
          .fetchSnapshot(
            endpoint: connector.endpoint,
            accessToken: token,
            cancelToken: CancelToken(),
          );

      final summary =
          'Tools ${snapshot.tools.length}, resources ${snapshot.resources.length}, prompts ${snapshot.prompts.length}';
      await setMcpConnectorHealth(
        ref,
        connectorId: connector.id,
        state: McpConnectorHealthState.connected,
        message: summary,
      );
      await _refreshHealthState();
      ref.read(firestoreSyncServiceProvider).scheduleSyncMcp();

      if (!mounted) {
        return true;
      }
      setState(() {
        statusMessage = '${connector.name}: connected. $summary.';
      });
      if (showFeedback) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('${connector.name}: connection successful')),
        );
      }
      return true;
    } catch (error) {
      final message = error.toString();
      await setMcpConnectorHealth(
        ref,
        connectorId: connector.id,
        state: _healthStateFromError(message),
        message: message,
      );
      await _refreshHealthState();
      if (!mounted) {
        return false;
      }
      setState(() => statusMessage = '${connector.name}: $error');
      if (showFeedback) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('${connector.name}: $error')));
      }
      return false;
    } finally {
      if (mounted) {
        setState(() => testingByConnector[connector.id] = false);
      }
    }
  }

  Future<void> _activate(McpConnectorDefinition connector) async {
    final token = (tokenControllers[connector.id]?.text ?? '').trim();
    if (token.isEmpty) {
      if (!mounted) {
        return;
      }
      final openAuthNow = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: Text('${connector.name}: token not found'),
          content: const Text(
            'Token is required for connector usage. Open authorization website now?',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('Authorize'),
            ),
          ],
        ),
      );
      if (openAuthNow == true) {
        await _openAuthorizationWebsite(connector, askConfirm: false);
      }
      return;
    }

    await setActiveMcpConnector(ref, connector.id);
    ref.read(firestoreSyncServiceProvider).scheduleSyncMcp();
    if (!mounted) {
      return;
    }
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text('${connector.name} is active')));
  }

  Future<void> _reconnect(McpConnectorDefinition connector) async {
    final token = (tokenControllers[connector.id]?.text ?? '').trim();
    if (token.isEmpty) {
      await _openAuthorizationWebsite(connector, askConfirm: false);
      return;
    }

    final ok = await _testConnection(connector, showFeedback: true);
    if (!ok || !mounted) {
      return;
    }
    await setActiveMcpConnector(ref, connector.id);
    if (!mounted) {
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('${connector.name}: reconnected and active')),
    );
  }

  Future<void> _refreshAllStatuses() async {
    if (refreshingAll) {
      return;
    }
    setState(() => refreshingAll = true);
    for (final connector in mcpConnectorDefinitions) {
      final token = (tokenControllers[connector.id]?.text ?? '').trim();
      if (token.isEmpty) {
        await setMcpConnectorHealth(
          ref,
          connectorId: connector.id,
          state: McpConnectorHealthState.tokenMissing,
          message: 'Token is required',
        );
        continue;
      }
      await _testConnection(connector, showFeedback: false);
    }
    await _refreshHealthState();
    if (!mounted) {
      return;
    }
    setState(() => refreshingAll = false);
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('Connector health refreshed')));
  }

  Future<void> _launchExternal(String url) async {
    try {
      await openExternalLink(url);
    } catch (error) {
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('In-app browser failed: $error')));
    }
  }

  Future<void> _openAuthorizationWebsite(
    McpConnectorDefinition connector, {
    bool askConfirm = true,
  }) async {
    if (askConfirm) {
      final shouldOpen = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: Text('Authorize ${connector.name}?'),
          content: Text(
            'Authorization will open inside the app through Chrome Custom Tabs. Redirect URI:\n${connectorRedirectUri(connector.id)}',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('Authorize'),
            ),
          ],
        ),
      );

      if (!mounted || shouldOpen != true) {
        return;
      }
    }
    try {
      final authUri = await ref
          .read(mcpOAuthServiceProvider)
          .startAuthorization(
            connector.endpoint,
            connectorId: connector.id,
          );
      await _launchExternal(authUri.toString());
    } catch (_) {
      await _launchExternal(resolveConnectorAuthorizationUrl(connector));
    }
    if (!mounted) {
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text(
          'Complete OAuth 2.1 PKCE in browser to connect automatically, or paste a token below.',
        ),
      ),
    );
  }

  Future<void> _deactivate() async {
    await setActiveMcpConnector(ref, null);
    ref.read(firestoreSyncServiceProvider).scheduleSyncMcp();
    if (!mounted) {
      return;
    }
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('Connector deactivated')));
  }

  int _countByState(
    List<McpConnectorDefinition> connectors,
    bool Function(McpConnectorHealthRecord health) predicate,
  ) {
    var count = 0;
    for (final connector in connectors) {
      if (predicate(_effectiveHealth(connector))) {
        count += 1;
      }
    }
    return count;
  }

  @override
  Widget build(BuildContext context) {
    final activeConnectorId = ref.watch(activeMcpConnectorIdProvider);
    final active = findMcpConnectorById(activeConnectorId);

    if (loading) {
      return const Center(child: CircularProgressIndicator());
    }

    final filtered = _filteredConnectors();
    final grouped = _groupByCategory(filtered);
    final totalConnectors = mcpConnectorDefinitions.length;
    final connectedCount = _countByState(
      mcpConnectorDefinitions,
      (health) => health.state == McpConnectorHealthState.connected,
    );
    final attentionCount = _countByState(
      mcpConnectorDefinitions,
      (health) => health.state != McpConnectorHealthState.connected,
    );
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final pageBg = isDark ? const Color(0xFF09090B) : Colors.white;

    return ColoredBox(
      color: pageBg,
      child: SafeArea(
        top: false,
        child: ListView(
          padding: const EdgeInsets.all(14),
          children: [
            Card(
              color: isDark ? const Color(0xFF121215) : Colors.white,
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(20),
                side: BorderSide(color: isDark ? Colors.white12 : Colors.black12),
              ),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        OaIcons.icon(
                          OaIcons.connectors,
                          size: 20,
                          color: Theme.of(context).colorScheme.onSurface,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Connectors',
                            style: Theme.of(context).textTheme.titleLarge?.copyWith(
                                  fontWeight: FontWeight.w700,
                                ),
                          ),
                        ),
                    FilledButton.tonalIcon(
                      onPressed: refreshingAll ? null : _refreshAllStatuses,
                      icon: refreshingAll
                          ? const SizedBox(
                              width: 14,
                              height: 14,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(CupertinoIcons.arrow_clockwise),
                      label: const Text('Refresh'),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  'OAuth opens inside the app through Chrome Custom Tabs. Redirect base: $mcpOAuthRedirectBase',
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: searchController,
                  style: const TextStyle(fontSize: 16),
                  onChanged: (_) => setState(() {}),
                  decoration: InputDecoration(
                    labelText: 'Search connectors',
                    hintText: 'name, endpoint, description',
                    prefixIcon: Padding(
                      padding: const EdgeInsets.all(12),
                      child: OaIcons.icon(
                        OaIcons.search,
                        size: 18,
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Сортувати за:',
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                            fontWeight: FontWeight.bold,
                          ),
                    ),
                    const SizedBox(height: 8),
                    PopupMenuButton<String>(
                      tooltip: 'Connector category',
                      onSelected: (value) => setState(() {
                        selectedCategory = value == '__all__'
                            ? null
                            : McpConnectorCategory.values.firstWhere(
                                (category) => category.name == value,
                                orElse: () =>
                                    McpConnectorCategory.engineeringCloud,
                              );
                      }),
                      itemBuilder: (context) => [
                        const PopupMenuItem<String>(
                          value: '__all__',
                          child: Text('All categories'),
                        ),
                        ...McpConnectorCategory.values.map((category) {
                          final count = mcpConnectorDefinitions
                              .where((c) => c.category == category)
                              .length;
                          return PopupMenuItem<String>(
                            value: category.name,
                            child: Row(
                              children: [
                                Icon(category.icon, size: 16),
                                const SizedBox(width: 8),
                                Text('${category.label} ($count)'),
                              ],
                            ),
                          );
                        }),
                      ],
                      child: _SortMenuChip(
                        icon: selectedCategory?.icon ?? CupertinoIcons.square_grid_2x2,
                        label: selectedCategory?.label ?? 'All categories',
                      ),
                    ),
                    const SizedBox(height: 8),
                    PopupMenuButton<_ConnectorStatusFilter>(
                      tooltip: 'Connector status',
                      initialValue: selectedStatusFilter,
                      onSelected: (filter) =>
                          setState(() => selectedStatusFilter = filter),
                      itemBuilder: (context) => _ConnectorStatusFilter.values
                          .map(
                            (filter) =>
                                PopupMenuItem<_ConnectorStatusFilter>(
                                  value: filter,
                                  child: Text(filter.label),
                                ),
                          )
                          .toList(growable: false),
                      child: _SortMenuChip(
                        icon: CupertinoIcons.slider_horizontal_3,
                        label: selectedStatusFilter.label,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    Chip(
                      label: Text('Shown: ${filtered.length}/$totalConnectors'),
                    ),
                    Chip(label: Text('Connected: $connectedCount')),
                    Chip(label: Text('Attention: $attentionCount')),
                  ],
                ),
                const SizedBox(height: 8),
                if (active != null)
                  Row(
                    children: [
                      Expanded(
                        child: Row(
                          children: [
                            _ConnectorBrandIcon(
                              connector: active,
                              size: 18,
                              containerSize: 24,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text('Active connector: ${active.name}'),
                            ),
                          ],
                        ),
                      ),
                      TextButton(
                        onPressed: _deactivate,
                        child: const Text('Deactivate'),
                      ),
                    ],
                  )
                else
                  const Text('Active connector: none'),
                if (statusMessage != null) ...[
                  const SizedBox(height: 8),
                  Text(statusMessage!),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        if (grouped.isEmpty)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Text(
                'No connectors match your filters.',
                style: Theme.of(context).textTheme.bodyMedium,
              ),
            ),
          ),
        ...grouped.entries.map((entry) {
          final category = entry.key;
          final connectors = entry.value;
          return Card(
            margin: const EdgeInsets.only(bottom: 12),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(category.icon, size: 18),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          category.label,
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                      ),
                      Chip(
                        visualDensity: VisualDensity.compact,
                        label: Text('${connectors.length}'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  ...connectors.map((connector) {
                    final controller = tokenControllers[connector.id]!;
                    final isTesting = testingByConnector[connector.id] ?? false;
                    final isActive = activeConnectorId == connector.id;
                    final health = _effectiveHealth(connector);
                    return _ConnectorCard(
                      connector: connector,
                      tokenController: controller,
                      health: health,
                      isTesting: isTesting,
                      isActive: isActive,
                      onSaveToken: () => _saveToken(connector),
                      onAuthorizeWebsite: () =>
                          _openAuthorizationWebsite(connector),
                      onOpenEndpoint: () => _launchExternal(connector.endpoint),
                      onTestConnection: () => _testConnection(connector),
                      onActivate: () => _activate(connector),
                      onReconnect: () => _reconnect(connector),
                    );
                  }),
                ],
              ),
            ),
          );
        }),
      ],
    ),
      ),
    );
  }
}

class _SortMenuChip extends StatelessWidget {
  const _SortMenuChip({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      height: 44,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest.withValues(alpha: .55),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: Row(
        children: [
          Icon(icon, size: 17),
          const SizedBox(width: 8),
          Expanded(
            child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
          ),
          const SizedBox(width: 4),
          OaIcons.icon(OaIcons.chevronDown, size: 13, color: scheme.onSurfaceVariant),
        ],
      ),
    );
  }
}

class _ConnectorBrandIcon extends StatelessWidget {
  const _ConnectorBrandIcon({
    required this.connector,
    this.size = 20,
    this.containerSize,
  });

  final McpConnectorDefinition connector;
  final double size;
  final double? containerSize;

  @override
  Widget build(BuildContext context) {
    final asset = connector.brandAsset;
    final icon = asset == null
        ? Icon(connector.icon, size: size)
        : SvgPicture.asset(
            asset,
            width: size,
            height: size,
            fit: BoxFit.contain,
          );

    final boxSize = containerSize ?? size;
    return SizedBox(
      width: boxSize,
      height: boxSize,
      child: Center(child: icon),
    );
  }
}

class _ConnectorCard extends StatelessWidget {
  const _ConnectorCard({
    required this.connector,
    required this.tokenController,
    required this.health,
    required this.isTesting,
    required this.isActive,
    required this.onAuthorizeWebsite,
    required this.onOpenEndpoint,
    required this.onSaveToken,
    required this.onTestConnection,
    required this.onActivate,
    required this.onReconnect,
  });

  final McpConnectorDefinition connector;
  final TextEditingController tokenController;
  final McpConnectorHealthRecord health;
  final bool isTesting;
  final bool isActive;
  final void Function() onAuthorizeWebsite;
  final void Function() onOpenEndpoint;
  final void Function() onSaveToken;
  final void Function() onTestConnection;
  final void Function() onActivate;
  final void Function() onReconnect;

  IconData _statusIcon() {
    switch (health.state) {
      case McpConnectorHealthState.connected:
        return CupertinoIcons.checkmark_circle_fill;
      case McpConnectorHealthState.tokenMissing:
        return CupertinoIcons.exclamationmark_shield;
      case McpConnectorHealthState.expired:
        return CupertinoIcons.clock;
      case McpConnectorHealthState.error:
        return CupertinoIcons.exclamationmark_circle_fill;
      case McpConnectorHealthState.unknown:
        return CupertinoIcons.question_circle;
    }
  }

  Color _statusColor(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    switch (health.state) {
      case McpConnectorHealthState.connected:
        return Colors.green.shade700;
      case McpConnectorHealthState.tokenMissing:
        return scheme.onSurfaceVariant;
      case McpConnectorHealthState.expired:
        return Colors.amber.shade800;
      case McpConnectorHealthState.error:
        return scheme.error;
      case McpConnectorHealthState.unknown:
        return scheme.primary;
    }
  }

  @override
  Widget build(BuildContext context) {
    final statusColor = _statusColor(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: Theme.of(context).colorScheme.outlineVariant,
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  CircleAvatar(
                    radius: 16,
                    backgroundColor: Theme.of(
                      context,
                    ).colorScheme.primaryContainer.withValues(alpha: 0.6),
                    child: _ConnectorBrandIcon(connector: connector, size: 18),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      connector.name,
                      style: Theme.of(context).textTheme.titleSmall,
                    ),
                  ),
                  if (isActive)
                    const Chip(
                      avatar: Icon(
                        CupertinoIcons.checkmark_circle_fill,
                        size: 16,
                      ),
                      label: Text('Active'),
                      visualDensity: VisualDensity.compact,
                    ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Icon(_statusIcon(), size: 16, color: statusColor),
                  const SizedBox(width: 6),
                  Text(
                    health.state.label,
                    style: Theme.of(
                      context,
                    ).textTheme.labelMedium?.copyWith(color: statusColor),
                  ),
                ],
              ),
              if (health.message.trim().isNotEmpty) ...[
                const SizedBox(height: 4),
                Text(
                  health.message.trim(),
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
              const SizedBox(height: 8),
              Text(connector.description),
              const SizedBox(height: 6),
              SelectableText(
                connector.endpoint,
                style: Theme.of(context).textTheme.bodySmall,
              ),
              const SizedBox(height: 4),
              SelectableText(
                'Redirect URI: ${connectorRedirectUri(connector.id)}',
                style: Theme.of(context).textTheme.bodySmall,
              ),
              const SizedBox(height: 8),
              TextField(
                controller: tokenController,
                obscureText: true,
                enableSuggestions: false,
                autocorrect: false,
                style: const TextStyle(fontSize: 16),
                decoration: const InputDecoration(
                  labelText: 'Bearer token or OAuth code',
                  hintText: 'Paste connector token after browser auth',
                ),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  FilledButton.tonalIcon(
                    onPressed: onReconnect,
                    icon: const Icon(CupertinoIcons.arrow_2_circlepath),
                    label: const Text('Reconnect'),
                  ),
                  FilledButton.tonalIcon(
                    onPressed: onAuthorizeWebsite,
                    icon: OaIcons.icon(
                      OaIcons.key,
                      size: 16,
                      color: Theme.of(context).colorScheme.onSecondaryContainer,
                    ),
                    label: const Text('Connect via OAuth 2.0'),
                  ),
                  OutlinedButton.icon(
                    onPressed: onOpenEndpoint,
                    icon: OaIcons.icon(OaIcons.linkExternal, size: 17, color: Theme.of(context).colorScheme.primary),
                    label: const Text('Open MCP'),
                  ),
                  OutlinedButton.icon(
                    onPressed: () async {
                      await Clipboard.setData(
                        ClipboardData(text: connector.endpoint),
                      );
                      if (!context.mounted) {
                        return;
                      }
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text('Copied: ${connector.endpoint}'),
                        ),
                      );
                    },
                    icon: OaIcons.icon(OaIcons.copy, size: 16, color: Theme.of(context).colorScheme.primary),
                    label: const Text('Copy URL'),
                  ),
                  OutlinedButton.icon(
                    onPressed: onSaveToken,
                    icon: OaIcons.icon(OaIcons.export, size: 16, color: Theme.of(context).colorScheme.primary),
                    label: const Text('Save token'),
                  ),
                  FilledButton.icon(
                    onPressed: isTesting ? null : onTestConnection,
                    icon: isTesting
                        ? const SizedBox(
                            width: 14,
                            height: 14,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : OaIcons.icon(OaIcons.link, size: 16, color: Theme.of(context).colorScheme.onPrimary),
                    label: const Text('Test'),
                  ),
                  FilledButton.tonalIcon(
                    onPressed: onActivate,
                    icon: OaIcons.icon(OaIcons.spark, size: 16, color: Theme.of(context).colorScheme.onSecondaryContainer),
                    label: const Text('Use in chat'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
