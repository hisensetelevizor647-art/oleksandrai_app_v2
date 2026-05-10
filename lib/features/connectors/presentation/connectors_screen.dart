import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/connectors/mcp_connectors.dart';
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

  Future<void> _openAuthorizationWebsite(
    McpConnectorDefinition connector, {
    bool askConfirm = true,
  }) async {
    if (askConfirm) {
      final shouldOpen = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: Text('Authorize ${connector.name}?'),
          content: const Text(
            'Open connector authorization website now and continue after login/token creation?',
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
    if (!mounted) {
      return;
    }

    final encodedUrl = _encodeQueryValue(connector.authorizationUrl);
    context.push('/browser?url=$encodedUrl');
  }

  String _encodeQueryValue(String value) {
    final safe = RegExp(r'[A-Za-z0-9._~-]');
    final bytes = utf8.encode(value);
    final buffer = StringBuffer();
    for (final byte in bytes) {
      final char = String.fromCharCode(byte);
      if (safe.hasMatch(char)) {
        buffer.write(char);
      } else {
        buffer.write(
          '%${byte.toRadixString(16).toUpperCase().padLeft(2, '0')}',
        );
      }
    }
    return buffer.toString();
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
                const Text(
                  'Save MCP token, test connection, and choose active connector for chat mode.',
                ),
                const SizedBox(height: 8),
                if (active != null)
                  Row(
                    children: [
                      Expanded(child: Text('Active connector: ${active.name}')),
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
        ...mcpConnectorDefinitions.map((connector) {
          final controller = tokenControllers[connector.id]!;
          final isTesting = testingByConnector[connector.id] ?? false;
          final isActive = activeConnectorId == connector.id;
          return _ConnectorCard(
            connector: connector,
            tokenController: controller,
            isTesting: isTesting,
            isActive: isActive,
            onSaveToken: () => _saveToken(connector),
            onAuthorizeWebsite: () => _openAuthorizationWebsite(connector),
            onTestConnection: () => _testConnection(connector),
            onActivate: () => _activate(connector),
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
    required this.onSaveToken,
    required this.onTestConnection,
    required this.onActivate,
  });

  final McpConnectorDefinition connector;
  final TextEditingController tokenController;
  final bool isTesting;
  final bool isActive;
  final void Function() onAuthorizeWebsite;
  final void Function() onSaveToken;
  final void Function() onTestConnection;
  final void Function() onActivate;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    connector.name,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                if (isActive)
                  Chip(
                    avatar: const Icon(Icons.check_circle_rounded, size: 16),
                    label: const Text('Active'),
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
            const SizedBox(height: 8),
            TextField(
              controller: tokenController,
              obscureText: true,
              enableSuggestions: false,
              autocorrect: false,
              decoration: const InputDecoration(
                labelText: 'Bearer token',
                hintText: 'Paste connector OAuth token',
              ),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                FilledButton.tonalIcon(
                  onPressed: onAuthorizeWebsite,
                  icon: const Icon(Icons.login_rounded),
                  label: const Text('Authorize'),
                ),
                OutlinedButton.icon(
                  onPressed: () =>
                      context.push('/browser?url=${connector.encodedEndpoint}'),
                  icon: const Icon(Icons.open_in_browser_rounded),
                  label: const Text('Open MCP endpoint'),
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
                      SnackBar(content: Text('Copied: ${connector.endpoint}')),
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
                  icon: const Icon(Icons.bolt_rounded),
                  label: const Text('Use in chat'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
