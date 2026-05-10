import 'dart:convert';

import 'package:dio/dio.dart';

import 'retrying_http_client.dart';

class McpConnectorSnapshot {
  const McpConnectorSnapshot({
    required this.serverName,
    required this.protocolVersion,
    required this.tools,
    required this.resources,
    required this.resourceContents,
    required this.prompts,
  });

  final String serverName;
  final String protocolVersion;
  final List<Map<String, dynamic>> tools;
  final List<Map<String, dynamic>> resources;
  final List<Map<String, String>> resourceContents;
  final List<Map<String, dynamic>> prompts;

  String toPromptContext() {
    final buffer = StringBuffer();
    buffer.writeln('MCP server: $serverName');
    buffer.writeln('Protocol: $protocolVersion');

    if (tools.isNotEmpty) {
      buffer.writeln('Available tools:');
      for (final tool in tools.take(24)) {
        final name = (tool['name'] ?? '').toString();
        final description = (tool['description'] ?? '').toString().trim();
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

class McpConnectorClient {
  McpConnectorClient({required this.httpClient});

  final RetryingHttpClient httpClient;

  Future<McpConnectorSnapshot> fetchSnapshot({
    required String endpoint,
    required String accessToken,
    CancelToken? cancelToken,
  }) async {
    if (accessToken.trim().isEmpty) {
      throw Exception('Connector token is missing');
    }

    final initializeResponse = await _postRpc(
      endpoint: endpoint,
      accessToken: accessToken,
      body: {
        'jsonrpc': '2.0',
        'id': 1,
        'method': 'initialize',
        'params': {
          'protocolVersion': '2025-03-26',
          'capabilities': {},
          'clientInfo': {'name': 'oleksandrai_app_v2', 'version': '1.0.2'},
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
    final serverName = serverInfo is Map<String, dynamic>
        ? (serverInfo['name'] ?? 'MCP').toString()
        : 'MCP';
    final protocolVersion = (initResult['protocolVersion'] ?? '2025-03-26')
        .toString();
    final sessionId =
        initializeResponse.headers.value('mcp-session-id') ??
        initializeResponse.headers.value('Mcp-Session-Id') ??
        initializeResponse.headers.value('MCP-Session-Id');

    await _postRpc(
      endpoint: endpoint,
      accessToken: accessToken,
      sessionId: sessionId,
      protocolVersion: protocolVersion,
      body: {'jsonrpc': '2.0', 'method': 'notifications/initialized'},
      cancelToken: cancelToken,
    );

    final toolsResponse = await _postRpc(
      endpoint: endpoint,
      accessToken: accessToken,
      sessionId: sessionId,
      protocolVersion: protocolVersion,
      body: {'jsonrpc': '2.0', 'id': 2, 'method': 'tools/list'},
      cancelToken: cancelToken,
    );
    final resourcesResponse = await _postRpc(
      endpoint: endpoint,
      accessToken: accessToken,
      sessionId: sessionId,
      protocolVersion: protocolVersion,
      body: {'jsonrpc': '2.0', 'id': 3, 'method': 'resources/list'},
      cancelToken: cancelToken,
    );
    final promptsResponse = await _postRpc(
      endpoint: endpoint,
      accessToken: accessToken,
      sessionId: sessionId,
      protocolVersion: protocolVersion,
      body: {'jsonrpc': '2.0', 'id': 4, 'method': 'prompts/list'},
      cancelToken: cancelToken,
    );
    final tools = _readList(toolsResponse.data, key: 'tools');
    final resources = _readList(resourcesResponse.data, key: 'resources');
    final prompts = _readList(promptsResponse.data, key: 'prompts');
    final resourceContents = await _readResourceContents(
      endpoint: endpoint,
      accessToken: accessToken,
      sessionId: sessionId,
      protocolVersion: protocolVersion,
      resources: resources,
      cancelToken: cancelToken,
    );

    return McpConnectorSnapshot(
      serverName: serverName,
      protocolVersion: protocolVersion,
      tools: tools,
      resources: resources,
      resourceContents: resourceContents,
      prompts: prompts,
    );
  }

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
        throw Exception('Unauthorized connector token (401).');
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
      return value.whereType<Map<String, dynamic>>().toList(growable: false);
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
      if (uri.isEmpty) {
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
            'id': 5,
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
      if (item is! Map<String, dynamic>) {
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
    if (raw is String && raw.trim().isNotEmpty) {
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) {
        return decoded;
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
