import 'dart:convert';

import 'package:dio/dio.dart';

import 'retrying_http_client.dart';

class McpResourceReadResult {
  const McpResourceReadResult({
    required this.uri,
    required this.mimeType,
    required this.text,
    this.blob,
  });

  final String uri;
  final String mimeType;
  final String text;
  final String? blob;

  bool get isMcpApp =>
      uri.startsWith('ui://') ||
      mimeType.toLowerCase().contains('mcp-app');

  String get html => text;
}

class McpConnectorSnapshot {
  const McpConnectorSnapshot({
    required this.serverName,
    required this.protocolVersion,
    required this.tools,
    required this.resources,
    required this.resourceContents,
    required this.prompts,
    this.sessionId,
  });

  final String serverName;
  final String protocolVersion;
  final List<Map<String, dynamic>> tools;
  final List<Map<String, dynamic>> resources;
  final List<Map<String, String>> resourceContents;
  final List<Map<String, dynamic>> prompts;
  final String? sessionId;

  /// All MCP Apps (`ui://` or `text/html;profile=mcp-app`) resources advertised by this server.
  List<Map<String, dynamic>> get uiResources {
    return resources
        .where((resource) {
          final uri = (resource['uri'] ?? '').toString().trim().toLowerCase();
          final mime =
              (resource['mimeType'] ?? '').toString().trim().toLowerCase();
          return uri.startsWith('ui://') || mime.contains('mcp-app');
        })
        .toList(growable: false);
  }

  /// Map of tool name -> `_meta.ui.resourceUri` (if advertised by `tools/list`).
  Map<String, String> get toolUiResourceUris {
    final map = <String, String>{};
    for (final tool in tools) {
      final name = (tool['name'] ?? '').toString().trim();
      final uri = McpConnectorClient.extractToolUiResourceUri(tool);
      if (name.isNotEmpty && uri != null && uri.isNotEmpty) {
        map[name] = uri;
      }
    }
    return map;
  }

  String toPromptContext() {
    final buffer = StringBuffer();
    buffer.writeln('MCP server: $serverName');
    buffer.writeln('Protocol: $protocolVersion');

    if (tools.isNotEmpty) {
      buffer.writeln('Available tools:');
      for (final tool in tools.take(24)) {
        final name = (tool['name'] ?? '').toString();
        final description = (tool['description'] ?? '').toString().trim();
        final uiUri = McpConnectorClient.extractToolUiResourceUri(tool);
        if (name.isEmpty) {
          continue;
        }
        final uiSuffix = (uiUri != null && uiUri.isNotEmpty)
            ? ' [ui: $uiUri]'
            : '';
        if (description.isEmpty) {
          buffer.writeln('- $name$uiSuffix');
        } else {
          buffer.writeln('- $name$uiSuffix: $description');
        }
      }
    } else {
      buffer.writeln('Available tools: none');
    }

    if (resources.isNotEmpty) {
      buffer.writeln('Available resources:');
      for (final resource in resources.take(16)) {
        final uri = (resource['uri'] ?? '').toString();
        final name = (resource['name'] ?? '').toString();
        if (uri.isEmpty && name.isEmpty) {
          continue;
        }
        buffer.writeln('- ${name.isEmpty ? uri : '$name ($uri)'}');
      }
    } else {
      buffer.writeln('Available resources: none');
    }

    if (resourceContents.isNotEmpty) {
      buffer.writeln('Resource content previews:');
      for (final preview in resourceContents.take(8)) {
        final name = (preview['name'] ?? '').trim();
        final uri = (preview['uri'] ?? '').trim();
        final text = (preview['preview'] ?? '').trim();
        final label = name.isEmpty
            ? (uri.isEmpty ? 'resource' : uri)
            : (uri.isEmpty ? name : '$name ($uri)');
        if (text.isEmpty) {
          buffer.writeln('- $label');
        } else {
          buffer.writeln('- $label: $text');
        }
      }
    } else {
      buffer.writeln('Resource content previews: none');
    }

    if (prompts.isNotEmpty) {
      buffer.writeln('Available prompts:');
      for (final prompt in prompts.take(16)) {
        final name = (prompt['name'] ?? '').toString();
        final description = (prompt['description'] ?? '').toString().trim();
        if (name.isEmpty) {
          continue;
        }
        if (description.isEmpty) {
          buffer.writeln('- $name');
        } else {
          buffer.writeln('- $name: $description');
        }
      }
    } else {
      buffer.writeln('Available prompts: none');
    }

    return buffer.toString().trim();
  }
}

class McpUnauthorizedException implements Exception {
  const McpUnauthorizedException(this.message, {this.wwwAuthenticate});

  final String message;
  final String? wwwAuthenticate;

  @override
  String toString() => message;
}

class McpConnectorClient {
  McpConnectorClient({required this.httpClient});

  final RetryingHttpClient httpClient;
  final Map<String, ({String? sessionId, String protocolVersion})> _sessions =
      <String, ({String? sessionId, String protocolVersion})>{};
  int _nextRpcId = 10;

  static String? extractToolUiResourceUri(Map<String, dynamic> tool) {
    final direct = tool['uiResourceUri']?.toString().trim();
    if (direct != null && direct.isNotEmpty) {
      return direct;
    }
    final meta = tool['_meta'];
    if (meta is Map) {
      final ui = meta['ui'];
      if (ui is Map) {
        final uri = ui['resourceUri']?.toString().trim();
        if (uri != null && uri.isNotEmpty) {
          return uri;
        }
      }
      final legacy = meta['ui/resourceUri']?.toString().trim();
      if (legacy != null && legacy.isNotEmpty) {
        return legacy;
      }
    }
    return null;
  }

  Future<McpConnectorSnapshot> fetchSnapshot({
    required String endpoint,
    required String accessToken,
    CancelToken? cancelToken,
  }) async {
    if (accessToken.trim().isEmpty) {
      throw const McpUnauthorizedException('Connector token is missing');
    }

    final init = await _initializeSession(
      endpoint: endpoint,
      accessToken: accessToken,
      cancelToken: cancelToken,
    );

    final toolsResponse = await _postRpc(
      endpoint: endpoint,
      accessToken: accessToken,
      sessionId: init.sessionId,
      protocolVersion: init.protocolVersion,
      body: {'jsonrpc': '2.0', 'id': _nextId(), 'method': 'tools/list'},
      cancelToken: cancelToken,
    );
    final resourcesResponse = await _postRpc(
      endpoint: endpoint,
      accessToken: accessToken,
      sessionId: init.sessionId,
      protocolVersion: init.protocolVersion,
      body: {'jsonrpc': '2.0', 'id': _nextId(), 'method': 'resources/list'},
      cancelToken: cancelToken,
    );
    final promptsResponse = await _postRpc(
      endpoint: endpoint,
      accessToken: accessToken,
      sessionId: init.sessionId,
      protocolVersion: init.protocolVersion,
      body: {'jsonrpc': '2.0', 'id': _nextId(), 'method': 'prompts/list'},
      cancelToken: cancelToken,
    );

    final rawTools = _readList(toolsResponse.data, key: 'tools');
    final tools = rawTools
        .map((tool) {
          final uiUri = extractToolUiResourceUri(tool);
          if (uiUri != null && uiUri.isNotEmpty) {
            return <String, dynamic>{...tool, 'uiResourceUri': uiUri};
          }
          return tool;
        })
        .toList(growable: false);
    final resources = _readList(resourcesResponse.data, key: 'resources');
    final prompts = _readList(promptsResponse.data, key: 'prompts');
    final resourceContents = await _readResourceContents(
      endpoint: endpoint,
      accessToken: accessToken,
      sessionId: init.sessionId,
      protocolVersion: init.protocolVersion,
      resources: resources,
      cancelToken: cancelToken,
    );

    return McpConnectorSnapshot(
      serverName: init.serverName,
      protocolVersion: init.protocolVersion,
      tools: tools,
      resources: resources,
      resourceContents: resourceContents,
      prompts: prompts,
      sessionId: init.sessionId,
    );
  }

  /// Invokes an MCP tool via JSON-RPC `tools/call`.
  Future<Map<String, dynamic>> callTool({
    required String endpoint,
    required String accessToken,
    required String name,
    Map<String, dynamic> arguments = const {},
    String? sessionId,
    String? protocolVersion,
    CancelToken? cancelToken,
  }) async {
    final session = await _ensureSession(
      endpoint: endpoint,
      accessToken: accessToken,
      sessionId: sessionId,
      protocolVersion: protocolVersion,
      cancelToken: cancelToken,
    );

    final response = await _postRpc(
      endpoint: endpoint,
      accessToken: accessToken,
      sessionId: session.sessionId,
      protocolVersion: session.protocolVersion,
      body: {
        'jsonrpc': '2.0',
        'id': _nextId(),
        'method': 'tools/call',
        'params': {
          'name': name,
          'arguments': arguments,
        },
      },
      cancelToken: cancelToken,
    );

    final decoded = _mapOrThrow(
      response.data,
      fallbackError: 'Invalid tools/call response',
    );
    if (decoded['error'] is Map) {
      final err = decoded['error'] as Map;
      throw Exception(
        'MCP tool error (${err['code'] ?? 'rpc'}): ${err['message'] ?? err}',
      );
    }
    final result = decoded['result'];
    if (result is Map<String, dynamic>) {
      return result;
    }
    if (result is Map) {
      return result.map((k, v) => MapEntry(k.toString(), v));
    }
    return <String, dynamic>{'content': result};
  }

  /// Reads an MCP resource (`resources/read`), including MCP Apps `ui://` HTML resources.
  Future<McpResourceReadResult> readResource({
    required String endpoint,
    required String accessToken,
    required String uri,
    String? sessionId,
    String? protocolVersion,
    CancelToken? cancelToken,
  }) async {
    final session = await _ensureSession(
      endpoint: endpoint,
      accessToken: accessToken,
      sessionId: sessionId,
      protocolVersion: protocolVersion,
      cancelToken: cancelToken,
    );

    final response = await _postRpc(
      endpoint: endpoint,
      accessToken: accessToken,
      sessionId: session.sessionId,
      protocolVersion: session.protocolVersion,
      body: {
        'jsonrpc': '2.0',
        'id': _nextId(),
        'method': 'resources/read',
        'params': {'uri': uri},
      },
      cancelToken: cancelToken,
    );

    final decoded = _mapOrThrow(
      response.data,
      fallbackError: 'Invalid resources/read response',
    );
    final result = _mapOrThrow(
      decoded['result'],
      fallbackError: 'resources/read result missing',
    );
    final contents = result['contents'];
    if (contents is List && contents.isNotEmpty) {
      final first = contents.first;
      if (first is Map) {
        final mapped = first.map((k, v) => MapEntry(k.toString(), v));
        final resolvedUri = (mapped['uri'] ?? uri).toString();
        final mimeType = (mapped['mimeType'] ??
                (resolvedUri.startsWith('ui://')
                    ? 'text/html;profile=mcp-app'
                    : 'text/plain'))
            .toString();
        final text = (mapped['text'] ?? '').toString();
        final blob = mapped['blob']?.toString();
        return McpResourceReadResult(
          uri: resolvedUri,
          mimeType: mimeType,
          text: text,
          blob: blob,
        );
      }
    }

    return McpResourceReadResult(
      uri: uri,
      mimeType: uri.startsWith('ui://') ? 'text/html;profile=mcp-app' : 'text/plain',
      text: '',
    );
  }

  Future<({String serverName, String protocolVersion, String? sessionId})>
  _initializeSession({
    required String endpoint,
    required String accessToken,
    CancelToken? cancelToken,
  }) async {
    final initializeResponse = await _postRpc(
      endpoint: endpoint,
      accessToken: accessToken,
      body: {
        'jsonrpc': '2.0',
        'id': 1,
        'method': 'initialize',
        'params': {
          'protocolVersion': '2025-03-26',
          'capabilities': {
            'experimental': {
              'io.modelcontextprotocol/ui': {
                'mimeTypes': ['text/html;profile=mcp-app'],
              },
            },
          },
          'clientInfo': {'name': 'oleksandrai_app_v2', 'version': '4.0.7'},
        },
      },
      cancelToken: cancelToken,
    );

    final initData = _mapOrThrow(
      initializeResponse.data,
      fallbackError: 'Invalid initialize response',
    );
    final initResult = _mapOrThrow(
      initData['result'],
      fallbackError: 'Initialize result is missing',
    );
    final serverInfo = initResult['serverInfo'];
    final serverName = serverInfo is Map
        ? (serverInfo['name'] ?? 'MCP').toString()
        : 'MCP';
    final protocolVersion = (initResult['protocolVersion'] ?? '2025-03-26')
        .toString();
    final sessionId =
        initializeResponse.headers.value('mcp-session-id') ??
        initializeResponse.headers.value('Mcp-Session-Id') ??
        initializeResponse.headers.value('MCP-Session-Id');

    _sessions[endpoint.trim()] = (
      sessionId: sessionId,
      protocolVersion: protocolVersion,
    );

    try {
      await _postRpc(
        endpoint: endpoint,
        accessToken: accessToken,
        sessionId: sessionId,
        protocolVersion: protocolVersion,
        body: {'jsonrpc': '2.0', 'method': 'notifications/initialized'},
        cancelToken: cancelToken,
      );
    } catch (_) {
      // Some stateless MCP endpoints ignore or return 204/400 on initialized notification.
    }

    return (
      serverName: serverName,
      protocolVersion: protocolVersion,
      sessionId: sessionId,
    );
  }

  Future<({String? sessionId, String protocolVersion})> _ensureSession({
    required String endpoint,
    required String accessToken,
    String? sessionId,
    String? protocolVersion,
    CancelToken? cancelToken,
  }) async {
    if (sessionId != null && protocolVersion != null) {
      return (sessionId: sessionId, protocolVersion: protocolVersion);
    }
    final cached = _sessions[endpoint.trim()];
    if (cached != null) {
      return cached;
    }
    final init = await _initializeSession(
      endpoint: endpoint,
      accessToken: accessToken,
      cancelToken: cancelToken,
    );
    return (sessionId: init.sessionId, protocolVersion: init.protocolVersion);
  }

  int _nextId() => _nextRpcId++;

  Future<Response<dynamic>> _postRpc({
    required String endpoint,
    required String accessToken,
    required Map<String, dynamic> body,
    String? sessionId,
    String? protocolVersion,
    CancelToken? cancelToken,
  }) async {
    final headers = <String, String>{
      'Authorization': 'Bearer ${accessToken.trim()}',
      'Accept': 'application/json, text/event-stream',
      if (sessionId != null && sessionId.trim().isNotEmpty)
        'MCP-Session-Id': sessionId.trim(),
      if (protocolVersion != null && protocolVersion.trim().isNotEmpty)
        'MCP-Protocol-Version': protocolVersion.trim(),
    };

    try {
      return await httpClient.postJson(
        endpoint,
        headers: headers,
        body: body,
        cancelToken: cancelToken,
      );
    } on DioException catch (error) {
      final status = error.response?.statusCode;
      final bodyText = _stringify(error.response?.data);
      if (status == 401) {
        final wwwAuth = error.response?.headers.value('www-authenticate') ??
            error.response?.headers.value('WWW-Authenticate');
        throw McpUnauthorizedException(
          'Unauthorized connector token (401).',
          wwwAuthenticate: wwwAuth,
        );
      }
      throw Exception(
        'MCP request failed (${status ?? 'unknown'}): ${bodyText.trim()}',
      );
    }
  }

  List<Map<String, dynamic>> _readList(dynamic raw, {required String key}) {
    final data = _mapOrThrow(raw, fallbackError: 'Invalid $key response');
    final result = _mapOrThrow(data['result'], fallbackError: '$key missing');
    final value = result[key];
    if (value is List) {
      return value
          .whereType<Map>()
          .map((e) => e.map((k, v) => MapEntry(k.toString(), v)))
          .toList(growable: false);
    }
    return const <Map<String, dynamic>>[];
  }

  Future<List<Map<String, String>>> _readResourceContents({
    required String endpoint,
    required String accessToken,
    required String? sessionId,
    required String? protocolVersion,
    required List<Map<String, dynamic>> resources,
    CancelToken? cancelToken,
  }) async {
    final previews = <Map<String, String>>[];
    for (final resource in resources.take(3)) {
      final uri = (resource['uri'] ?? '').toString().trim();
      if (uri.isEmpty || uri.startsWith('ui://')) {
        continue;
      }
      try {
        final response = await _postRpc(
          endpoint: endpoint,
          accessToken: accessToken,
          sessionId: sessionId,
          protocolVersion: protocolVersion,
          body: {
            'jsonrpc': '2.0',
            'id': _nextId(),
            'method': 'resources/read',
            'params': {'uri': uri},
          },
          cancelToken: cancelToken,
        );
        final preview = _extractResourcePreview(response.data);
        if (preview.isEmpty) {
          continue;
        }
        previews.add({
          'name': (resource['name'] ?? '').toString(),
          'uri': uri,
          'preview': _truncatePreview(preview),
        });
      } catch (_) {
        // Some MCP servers block read without additional scopes.
        continue;
      }
    }
    return previews;
  }

  String _extractResourcePreview(dynamic raw) {
    final data = _mapOrThrow(raw, fallbackError: 'Invalid resources/read');
    final result = _mapOrThrow(
      data['result'],
      fallbackError: 'resources/read result missing',
    );
    final contents = result['contents'];
    if (contents is! List) {
      return '';
    }
    final chunks = <String>[];
    for (final item in contents.take(2)) {
      if (item is! Map) {
        continue;
      }
      final text = (item['text'] ?? '').toString().trim();
      if (text.isNotEmpty) {
        chunks.add(text);
      }
    }
    return chunks.join('\n\n').trim();
  }

  String _truncatePreview(String text) {
    final normalized = text.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (normalized.length <= 320) {
      return normalized;
    }
    return '${normalized.substring(0, 320)}...';
  }

  Map<String, dynamic> _mapOrThrow(
    dynamic raw, {
    required String fallbackError,
  }) {
    if (raw is Map<String, dynamic>) {
      return raw;
    }
    if (raw is Map) {
      return raw.map((k, v) => MapEntry(k.toString(), v));
    }
    if (raw is String && raw.trim().isNotEmpty) {
      final trimmed = raw.trim();
      if (trimmed.startsWith('event:') || trimmed.startsWith('data:')) {
        for (final line in trimmed.split('\n')) {
          final l = line.trim();
          if (l.startsWith('data:')) {
            final payload = l.substring(5).trim();
            if (payload.isEmpty || payload == '[DONE]') continue;
            try {
              final decoded = jsonDecode(payload);
              if (decoded is Map) {
                return decoded.map((k, v) => MapEntry(k.toString(), v));
              }
            } catch (_) {}
          }
        }
      }
      final decoded = jsonDecode(trimmed);
      if (decoded is Map) {
        return decoded.map((k, v) => MapEntry(k.toString(), v));
      }
    }
    throw Exception(fallbackError);
  }

  String _stringify(dynamic value) {
    if (value == null) {
      return '';
    }
    if (value is String) {
      return value;
    }
    try {
      return jsonEncode(value);
    } catch (_) {
      return value.toString();
    }
  }
}
