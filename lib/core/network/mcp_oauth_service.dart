import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../shared/providers/app_bootstrap_provider.dart';
import '../constants/web_storage_keys.dart';
import '../interfaces/app_storage.dart';
import '../services/firestore_sync_service.dart';

class McpOAuthDiscoveryResult {
  const McpOAuthDiscoveryResult({
    required this.resource,
    required this.authorizationServer,
    required this.authorizationEndpoint,
    required this.tokenEndpoint,
    this.registrationEndpoint,
    this.scopesSupported = const [],
  });

  final String resource;
  final String authorizationServer;
  final String authorizationEndpoint;
  final String tokenEndpoint;
  final String? registrationEndpoint;
  final List<String> scopesSupported;
}

class McpOAuthTokenResult {
  const McpOAuthTokenResult({
    required this.connectorId,
    required this.endpoint,
    required this.accessToken,
    this.refreshToken,
    this.tokenType = 'Bearer',
    this.expiresIn,
    this.scope,
  });

  final String connectorId;
  final String endpoint;
  final String accessToken;
  final String? refreshToken;
  final String tokenType;
  final int? expiresIn;
  final String? scope;
}

class McpOAuthPendingAuth {
  const McpOAuthPendingAuth({
    required this.connectorId,
    required this.endpoint,
    required this.tokenEndpoint,
    required this.clientId,
    required this.codeVerifier,
    required this.state,
    required this.resource,
    required this.redirectUri,
    required this.createdAtMs,
    this.scopes = const [],
  });

  final String connectorId;
  final String endpoint;
  final String tokenEndpoint;
  final String clientId;
  final String codeVerifier;
  final String state;
  final String resource;
  final String redirectUri;
  final int createdAtMs;
  final List<String> scopes;

  Map<String, dynamic> toJson() => {
    'connectorId': connectorId,
    'endpoint': endpoint,
    'tokenEndpoint': tokenEndpoint,
    'clientId': clientId,
    'codeVerifier': codeVerifier,
    'state': state,
    'resource': resource,
    'redirectUri': redirectUri,
    'createdAtMs': createdAtMs,
    'scopes': scopes,
  };

  factory McpOAuthPendingAuth.fromJson(Map<String, dynamic> json) {
    final scopesRaw = json['scopes'];
    return McpOAuthPendingAuth(
      connectorId: (json['connectorId'] ?? '').toString(),
      endpoint: (json['endpoint'] ?? '').toString(),
      tokenEndpoint: (json['tokenEndpoint'] ?? '').toString(),
      clientId: (json['clientId'] ?? '').toString(),
      codeVerifier: (json['codeVerifier'] ?? '').toString(),
      state: (json['state'] ?? '').toString(),
      resource: (json['resource'] ?? '').toString(),
      redirectUri: (json['redirectUri'] ?? McpOAuthService.defaultRedirectUri)
          .toString(),
      createdAtMs: (json['createdAtMs'] as num?)?.toInt() ?? 0,
      scopes: scopesRaw is List
          ? scopesRaw.map((e) => e.toString()).toList(growable: false)
          : const [],
    );
  }
}

/// Official MCP Authorization Spec client (OAuth 2.1 + PKCE S256 + RFC 9728 / 8414 / 7591 / 8707).
class McpOAuthService {
  McpOAuthService({
    required this.storage,
    Dio? dio,
    this.onMcpUpdated,
  }) : _dio =
           dio ??
           Dio(
             BaseOptions(
               connectTimeout: const Duration(seconds: 12),
               receiveTimeout: const Duration(seconds: 15),
               sendTimeout: const Duration(seconds: 12),
             ),
           );

  static const String defaultRedirectUri = 'oleksandrai://oauth';
  static const String pendingAuthStorageKey = 'oa_mcp_oauth_pending_v1';
  static const String tokenMetaStorageKey = 'oa_mcp_oauth_tokens_meta_v1';

  final AppStorage storage;
  final Dio _dio;
  final void Function()? onMcpUpdated;

  /// Discovers OAuth endpoints via RFC 9728 Protected Resource Metadata + RFC 8414 / OIDC metadata.
  Future<McpOAuthDiscoveryResult> discover(
    String endpoint, {
    String? wwwAuthenticateHeader,
  }) async {
    final uri = Uri.tryParse(endpoint.trim());
    if (uri == null || !uri.hasScheme || uri.host.isEmpty) {
      throw Exception('Invalid MCP endpoint URL: $endpoint');
    }

    final origin = _originOf(uri);
    final pathSuffix = uri.path == '/' ? '' : uri.path.replaceAll(RegExp(r'/+$'), '');

    // 1. Check WWW-Authenticate header for resource_metadata (RFC 9728).
    final prmCandidates = <String>[];
    final headerMetadataUrl = _extractResourceMetadataUrl(wwwAuthenticateHeader);
    if (headerMetadataUrl != null && headerMetadataUrl.isNotEmpty) {
      prmCandidates.add(headerMetadataUrl);
    }
    if (pathSuffix.isNotEmpty) {
      prmCandidates.add('$origin/.well-known/oauth-protected-resource$pathSuffix');
    }
    prmCandidates.add('$origin/.well-known/oauth-protected-resource');

    Map<String, dynamic>? protectedResourceMeta;
    for (final candidate in prmCandidates) {
      protectedResourceMeta = await _tryGetJson(candidate);
      if (protectedResourceMeta != null) {
        break;
      }
    }

    final authServersRaw = protectedResourceMeta?['authorization_servers'];
    final authServer = (authServersRaw is List && authServersRaw.isNotEmpty)
        ? authServersRaw.first.toString().replaceAll(RegExp(r'/+$'), '')
        : origin;
    final resource = (protectedResourceMeta?['resource'] ?? endpoint).toString();
    final scopesSupported = _readStringList(
      protectedResourceMeta?['scopes_supported'],
    );

    // 2. Discover Authorization Server metadata (RFC 8414 + OIDC fallback).
    final authUri = Uri.tryParse(authServer) ?? uri;
    final authOrigin = _originOf(authUri);
    final authPath = authUri.path == '/' ? '' : authUri.path.replaceAll(RegExp(r'/+$'), '');

    final asCandidates = <String>[
      if (authPath.isNotEmpty)
        '$authOrigin/.well-known/oauth-authorization-server$authPath',
      '$authOrigin/.well-known/oauth-authorization-server',
      if (authPath.isNotEmpty)
        '$authOrigin/.well-known/openid-configuration$authPath',
      '$authOrigin/.well-known/openid-configuration',
    ];

    Map<String, dynamic>? authMeta;
    for (final candidate in asCandidates) {
      authMeta = await _tryGetJson(candidate);
      if (authMeta != null &&
          authMeta['authorization_endpoint'] != null &&
          authMeta['token_endpoint'] != null) {
        break;
      }
    }

    final authorizationEndpoint =
        (authMeta?['authorization_endpoint'] ?? '').toString().trim();
    final tokenEndpoint = (authMeta?['token_endpoint'] ?? '').toString().trim();
    if (authorizationEndpoint.isEmpty || tokenEndpoint.isEmpty) {
      throw Exception(
        'OAuth 2.1 metadata not advertised by this MCP server. Use a manual Bearer token instead.',
      );
    }

    final registrationEndpoint =
        authMeta?['registration_endpoint']?.toString().trim();
    final combinedScopes = scopesSupported.isNotEmpty
        ? scopesSupported
        : _readStringList(authMeta?['scopes_supported']);

    return McpOAuthDiscoveryResult(
      resource: resource,
      authorizationServer: authServer,
      authorizationEndpoint: authorizationEndpoint,
      tokenEndpoint: tokenEndpoint,
      registrationEndpoint:
          (registrationEndpoint != null && registrationEndpoint.isNotEmpty)
              ? registrationEndpoint
              : null,
      scopesSupported: combinedScopes,
    );
  }

  /// RFC 7591 Dynamic Client Registration for public native mobile clients.
  Future<String> registerClient({
    required String registrationEndpoint,
    String redirectUri = defaultRedirectUri,
    String clientName = 'OleksandrAi Android',
  }) async {
    final response = await _dio.post<dynamic>(
      registrationEndpoint,
      data: jsonEncode({
        'client_name': clientName,
        'redirect_uris': [redirectUri],
        'grant_types': ['authorization_code', 'refresh_token'],
        'response_types': ['code'],
        'token_endpoint_auth_method': 'none',
      }),
      options: Options(
        headers: const {'Content-Type': 'application/json'},
      ),
    );
    final data = _asMap(response.data);
    final clientId = (data?['client_id'] ?? '').toString().trim();
    if (clientId.isEmpty) {
      throw Exception('Dynamic client registration did not return client_id');
    }
    return clientId;
  }

  /// Starts OAuth 2.1 PKCE (`S256`) authorization and persists pending verifier/state.
  Future<Uri> startAuthorization(
    String endpoint, {
    required String connectorId,
    List<String>? scopes,
    String? staticClientId,
    String? wwwAuthenticateHeader,
    String redirectUri = defaultRedirectUri,
  }) async {
    final discovery = await discover(
      endpoint,
      wwwAuthenticateHeader: wwwAuthenticateHeader,
    );

    var clientId = (staticClientId ?? '').trim();
    if (clientId.isEmpty) {
      final regEndpoint = discovery.registrationEndpoint;
      if (regEndpoint == null || regEndpoint.isEmpty) {
        throw Exception(
          'Server does not support Dynamic Client Registration (RFC 7591). Provide a client_id or Bearer token.',
        );
      }
      clientId = await registerClient(
        registrationEndpoint: regEndpoint,
        redirectUri: redirectUri,
      );
    }

    final codeVerifier = generateCodeVerifier();
    final codeChallenge = buildS256CodeChallenge(codeVerifier);
    final state = generateRandomUrlSafe(24);
    final effectiveScopes = (scopes != null && scopes.isNotEmpty)
        ? scopes
        : discovery.scopesSupported;

    final pending = McpOAuthPendingAuth(
      connectorId: connectorId,
      endpoint: endpoint,
      tokenEndpoint: discovery.tokenEndpoint,
      clientId: clientId,
      codeVerifier: codeVerifier,
      state: state,
      resource: discovery.resource,
      redirectUri: redirectUri,
      scopes: effectiveScopes,
      createdAtMs: DateTime.now().millisecondsSinceEpoch,
    );
    await storage.setString(pendingAuthStorageKey, jsonEncode(pending.toJson()));

    final authUri = Uri.parse(discovery.authorizationEndpoint);
    final queryParams = <String, String>{
      ...authUri.queryParameters,
      'response_type': 'code',
      'client_id': clientId,
      'redirect_uri': redirectUri,
      'state': state,
      'code_challenge': codeChallenge,
      'code_challenge_method': 'S256',
      'resource': discovery.resource,
      if (effectiveScopes.isNotEmpty) 'scope': effectiveScopes.join(' '),
    };
    return authUri.replace(queryParameters: queryParams);
  }

  /// Exchanges the `oleksandrai://oauth?code=...&state=...` callback for tokens and stores them.
  Future<McpOAuthTokenResult> completeAuthorizationCallback(
    Uri callbackUri,
  ) async {
    final error = callbackUri.queryParameters['error'];
    if (error != null && error.isNotEmpty) {
      final desc = callbackUri.queryParameters['error_description'] ?? error;
      throw Exception('OAuth authorization failed: $desc');
    }

    final code = (callbackUri.queryParameters['code'] ?? '').trim();
    final state = (callbackUri.queryParameters['state'] ?? '').trim();
    if (code.isEmpty) {
      throw Exception('OAuth callback missing authorization code');
    }

    final pendingRaw = await storage.getString(pendingAuthStorageKey);
    if (pendingRaw == null || pendingRaw.trim().isEmpty) {
      throw Exception('No pending MCP OAuth session found');
    }
    final pendingMap = _asMap(pendingRaw);
    if (pendingMap == null) {
      throw Exception('Pending MCP OAuth session is invalid');
    }
    final pending = McpOAuthPendingAuth.fromJson(pendingMap);
    if (state.isEmpty || state != pending.state) {
      throw Exception('OAuth state mismatch (possible CSRF)');
    }

    final response = await _dio.post<dynamic>(
      pending.tokenEndpoint,
      data: {
        'grant_type': 'authorization_code',
        'code': code,
        'redirect_uri': pending.redirectUri,
        'client_id': pending.clientId,
        'code_verifier': pending.codeVerifier,
        'resource': pending.resource,
      },
      options: Options(
        contentType: Headers.formUrlEncodedContentType,
        headers: const {'Accept': 'application/json'},
      ),
    );

    final tokenData = _asMap(response.data);
    final accessToken = (tokenData?['access_token'] ?? '').toString().trim();
    if (accessToken.isEmpty) {
      throw Exception('Token endpoint did not return access_token');
    }

    final result = McpOAuthTokenResult(
      connectorId: pending.connectorId,
      endpoint: pending.endpoint,
      accessToken: accessToken,
      refreshToken: tokenData?['refresh_token']?.toString(),
      tokenType: (tokenData?['token_type'] ?? 'Bearer').toString(),
      expiresIn: (tokenData?['expires_in'] as num?)?.toInt(),
      scope: tokenData?['scope']?.toString(),
    );

    await _saveTokenResult(result, clientId: pending.clientId, tokenEndpoint: pending.tokenEndpoint, resource: pending.resource);
    await storage.remove(pendingAuthStorageKey);
    onMcpUpdated?.call();
    return result;
  }

  Future<McpOAuthTokenResult?> refreshAccessToken(String connectorId) async {
    final metaAll = _asMap(await storage.getString(tokenMetaStorageKey));
    final entry = _asMap(metaAll?[connectorId]);
    final refreshToken = (entry?['refreshToken'] ?? '').toString().trim();
    final tokenEndpoint = (entry?['tokenEndpoint'] ?? '').toString().trim();
    final clientId = (entry?['clientId'] ?? '').toString().trim();
    final resource = (entry?['resource'] ?? '').toString().trim();
    final endpoint = (entry?['endpoint'] ?? '').toString().trim();
    if (refreshToken.isEmpty || tokenEndpoint.isEmpty || clientId.isEmpty) {
      return null;
    }

    final response = await _dio.post<dynamic>(
      tokenEndpoint,
      data: {
        'grant_type': 'refresh_token',
        'refresh_token': refreshToken,
        'client_id': clientId,
        if (resource.isNotEmpty) 'resource': resource,
      },
      options: Options(
        contentType: Headers.formUrlEncodedContentType,
        headers: const {'Accept': 'application/json'},
      ),
    );
    final data = _asMap(response.data);
    final accessToken = (data?['access_token'] ?? '').toString().trim();
    if (accessToken.isEmpty) {
      return null;
    }

    final result = McpOAuthTokenResult(
      connectorId: connectorId,
      endpoint: endpoint,
      accessToken: accessToken,
      refreshToken: (data?['refresh_token'] ?? refreshToken).toString(),
      tokenType: (data?['token_type'] ?? 'Bearer').toString(),
      expiresIn: (data?['expires_in'] as num?)?.toInt(),
      scope: data?['scope']?.toString(),
    );
    await _saveTokenResult(
      result,
      clientId: clientId,
      tokenEndpoint: tokenEndpoint,
      resource: resource,
    );
    onMcpUpdated?.call();
    return result;
  }

  static String generateCodeVerifier([int length = 64]) {
    return generateRandomUrlSafe(length.clamp(43, 128));
  }

  static String buildS256CodeChallenge(String codeVerifier) {
    final digest = sha256.convert(ascii.encode(codeVerifier));
    return base64UrlEncode(digest.bytes).replaceAll('=', '');
  }

  static String generateRandomUrlSafe(int length) {
    const chars =
        'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~';
    final rnd = Random.secure();
    return List.generate(length, (_) => chars[rnd.nextInt(chars.length)]).join();
  }

  Future<void> _saveTokenResult(
    McpOAuthTokenResult result, {
    required String clientId,
    required String tokenEndpoint,
    required String resource,
  }) async {
    final tokensRaw = await storage.getString(WebStorageKeys.oaMcpConnectorTokensV1);
    final tokensMap = Map<String, dynamic>.from(_asMap(tokensRaw) ?? const {});
    tokensMap[result.connectorId] = result.accessToken;
    await storage.setString(
      WebStorageKeys.oaMcpConnectorTokensV1,
      jsonEncode(tokensMap),
    );

    final metaRaw = await storage.getString(tokenMetaStorageKey);
    final metaMap = Map<String, dynamic>.from(_asMap(metaRaw) ?? const {});
    metaMap[result.connectorId] = {
      'endpoint': result.endpoint,
      'clientId': clientId,
      'tokenEndpoint': tokenEndpoint,
      'resource': resource,
      if (result.refreshToken != null) 'refreshToken': result.refreshToken,
      'tokenType': result.tokenType,
      if (result.expiresIn != null)
        'expiresAtMs':
            DateTime.now().millisecondsSinceEpoch + result.expiresIn! * 1000,
      if (result.scope != null) 'scope': result.scope,
      'updatedAtMs': DateTime.now().millisecondsSinceEpoch,
    };
    await storage.setString(tokenMetaStorageKey, jsonEncode(metaMap));
  }

  Future<Map<String, dynamic>?> _tryGetJson(String url) async {
    try {
      final response = await _dio.get<dynamic>(
        url,
        options: Options(
          headers: const {'Accept': 'application/json'},
          validateStatus: (status) =>
              status != null && status >= 200 && status < 300,
        ),
      );
      return _asMap(response.data);
    } catch (_) {
      return null;
    }
  }

  static String? _extractResourceMetadataUrl(String? header) {
    if (header == null || header.trim().isEmpty) {
      return null;
    }
    final match = RegExp(
      r'resource_metadata\s*=\s*"([^"]+)"',
      caseSensitive: false,
    ).firstMatch(header);
    return match?.group(1)?.trim();
  }

  static String _originOf(Uri uri) {
    final hasNonDefaultPort =
        uri.hasPort &&
        !((uri.scheme == 'https' && uri.port == 443) ||
            (uri.scheme == 'http' && uri.port == 80));
    return '${uri.scheme}://${uri.host}${hasNonDefaultPort ? ':${uri.port}' : ''}';
  }

  static List<String> _readStringList(dynamic value) {
    if (value is List) {
      return value
          .map((e) => e.toString().trim())
          .where((e) => e.isNotEmpty)
          .toList(growable: false);
    }
    return const [];
  }

  static Map<String, dynamic>? _asMap(dynamic raw) {
    if (raw is Map<String, dynamic>) {
      return raw;
    }
    if (raw is Map) {
      return raw.map((k, v) => MapEntry(k.toString(), v));
    }
    if (raw is String && raw.trim().isNotEmpty) {
      try {
        final decoded = jsonDecode(raw);
        if (decoded is Map) {
          return decoded.map((k, v) => MapEntry(k.toString(), v));
        }
      } catch (_) {}
    }
    return null;
  }
}

final mcpOAuthServiceProvider = Provider<McpOAuthService>((ref) {
  return McpOAuthService(
    storage: ref.read(appStorageProvider),
    onMcpUpdated: () => ref.read(firestoreSyncServiceProvider).scheduleSyncMcp(),
  );
});
