import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/connectors/mcp_connectors.dart';
import '../../../core/utils/external_link_launcher.dart';
import '../../../shared/providers/app_bootstrap_provider.dart';

class ConnectorsScreen extends ConsumerStatefulWidget {
  const ConnectorsScreen({super.key});

  @override
  ConsumerState<ConnectorsScreen> createState() => _ConnectorsScreenState();
}

class _ConnectorsScreenState extends ConsumerState<ConnectorsScreen> {
  final Map<String, TextEditingController> tokenControllers =
      <String, TextEditingController>{};
  final Map<String, bool> testingByConnector = <String, bool>{};

  bool loadingTokens = true;
  String? statusMessage;

  @override
  void initState() {
    super.initState();
    _loadTokens();
  }

  @override
  void dispose() {
    for (final controller in tokenControllers.values) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<void> _loadTokens() async {
    final saved = await readMcpConnectorTokens(ref);
    for (final connector in mcpConnectorDefinitions) {
      tokenControllers[connector.id] = TextEditingController(
        text: saved[connector.id] ?? '',
      );
      testingByConnector[connector.id] = false;
    }
    if (!mounted) {
      return;
    }
    setState(() => loadingTokens = false);
  }

  Future<void> _saveToken(McpConnectorDefinition connector) async {
    final token = tokenControllers[connector.id]?.text ?? '';
    await setMcpConnectorToken(ref, connectorId: connector.id, token: token);
    if (!mounted) {
      return;
    }
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text('${connector.name}: token saved')));
  }

  Future<void> _testConnection(McpConnectorDefinition connector) async {
    final token = (tokenControllers[connector.id]?.text ?? '').trim();
    if (token.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('${connector.name}: token is required')),
      );
      return;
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
      if (!mounted) {
        return;
      }
      setState(() {
        statusMessage =
            '${connector.name}: connected. Tools ${snapshot.tools.length}, resources ${snapshot.resources.length}, prompts ${snapshot.prompts.length}.';
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('${connector.name}: connection successful')),
      );
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() => statusMessage = '${connector.name}: $error');
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('${connector.name}: $error')));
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
    if (!mounted) {
      return;
    }
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text('${connector.name} is active')));
  }

  Future<void> _launchExternal(String url) async {
    try {
      await openExternalLink(url);
    } catch (error) {
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('External browser failed: $error')),
      );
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
            'Authorization will open in your external browser. Redirect URI:\n${connectorRedirectUri(connector.id)}',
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
    await _launchExternal(resolveConnectorAuthorizationUrl(connector));
    if (!mounted) {
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text(
          'Complete OAuth in browser, then paste token/code in the connector field.',
        ),
      ),
    );
  }

  Future<void> _deactivate() async {
    await setActiveMcpConnector(ref, null);
    if (!mounted) {
      return;
    }
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('Connector deactivated')));
  }

  @override
  Widget build(BuildContext context) {
    final activeConnectorId = ref.watch(activeMcpConnectorIdProvider);
    final active = findMcpConnectorById(activeConnectorId);
    if (loadingTokens) {
      return const Center(child: CircularProgressIndicator());
    }

    final grouped = groupMcpConnectorsByCategory();
    return ListView(
      padding: const EdgeInsets.all(14),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Connectors',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 6),
                Text(
                  'OAuth opens in external browser. Redirect base: $mcpOAuthRedirectBase',
                ),
                const SizedBox(height: 8),
                if (active != null)
                  Row(
                    children: [
                      Expanded(
                        child: Row(
                          children: [
                            Icon(active.icon, size: 18),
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
                    return _ConnectorCard(
                      connector: connector,
                      tokenController: controller,
                      isTesting: isTesting,
                      isActive: isActive,
                      onSaveToken: () => _saveToken(connector),
                      onAuthorizeWebsite: () =>
                          _openAuthorizationWebsite(connector),
                      onOpenEndpoint: () => _launchExternal(connector.endpoint),
                      onTestConnection: () => _testConnection(connector),
                      onActivate: () => _activate(connector),
                    );
                  }),
                ],
              ),
            ),
          );
        }),
      ],
    );
  }
}

class _ConnectorCard extends StatelessWidget {
  const _ConnectorCard({
    required this.connector,
    required this.tokenController,
    required this.isTesting,
    required this.isActive,
    required this.onAuthorizeWebsite,
    required this.onOpenEndpoint,
    required this.onSaveToken,
    required this.onTestConnection,
    required this.onActivate,
  });

  final McpConnectorDefinition connector;
  final TextEditingController tokenController;
  final bool isTesting;
  final bool isActive;
  final void Function() onAuthorizeWebsite;
  final void Function() onOpenEndpoint;
  final void Function() onSaveToken;
  final void Function() onTestConnection;
  final void Function() onActivate;

  @override
  Widget build(BuildContext context) {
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
                    child: Icon(connector.icon, size: 18),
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
                      avatar: Icon(Icons.check_circle_rounded, size: 16),
                      label: Text('Active'),
                      visualDensity: VisualDensity.compact,
                    ),
                ],
              ),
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
                    onPressed: onAuthorizeWebsite,
                    icon: const Icon(Icons.open_in_new_rounded),
                    label: const Text('OAuth'),
                  ),
                  OutlinedButton.icon(
                    onPressed: onOpenEndpoint,
                    icon: const Icon(Icons.public_rounded),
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
                    icon: const Icon(Icons.copy_rounded),
                    label: const Text('Copy URL'),
                  ),
                  OutlinedButton.icon(
                    onPressed: onSaveToken,
                    icon: const Icon(Icons.save_rounded),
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
                        : const Icon(Icons.link_rounded),
                    label: const Text('Test'),
                  ),
                  FilledButton.tonalIcon(
                    onPressed: onActivate,
                    icon: const Icon(Icons.workspace_premium_rounded),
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
