import 'dart:convert';

import 'package:dio/dio.dart';

import '../interfaces/ai_provider_client.dart';
import '../models/ai_model_profile.dart';
import '../routing/mode_router.dart';
import 'retrying_http_client.dart';

class UnifiedAiProviderClient implements AiProviderClient {
  UnifiedAiProviderClient({
    required this.httpClient,
    required this.modeRouter,
    required this.getApiKey,
    required this.getEndpoint,
  });

  final RetryingHttpClient httpClient;
  final ModeRouter modeRouter;
  final String Function(String provider) getApiKey;
  final String Function(String endpointKey) getEndpoint;

  @override
  Future<String> sendChat({
    required List<Map<String, String>> history,
    required String prompt,
    required AiModelProfile profile,
    String ultraPowerLevel = 'ultra',
    String? systemPrompt,
    String? imageBase64,
    CancelToken? cancelToken,
    void Function(String chunk)? onChunk,
  }) async {
    final route = modeRouter.resolveChatRoute(
      profile.id,
      ChatRouteContext(ultraPowerLevel: ultraPowerLevel),
    );

    if (route.provider == RouteProvider.gemini) {
      final response = await _sendGemini(
        prompt: prompt,
        modelName: route.model,
        systemPrompt: systemPrompt,
        cancelToken: cancelToken,
      );
      if (onChunk != null && response.isNotEmpty) {
        onChunk(response);
      }
      return response;
    }

    final mergedPrompt = (imageBase64 != null && imageBase64.isNotEmpty)
        ? '$prompt\n\n[image_base64]\n$imageBase64'
        : prompt;

    return _sendOpenAiCompat(
      endpointKey: route.endpointKey,
      providerKey: route.providerKey,
      prompt: mergedPrompt,
      history: history,
      modelName: route.model,
      temperature: route.temperature,
      maxTokens: route.maxTokens,
      reasoningEffort: route.reasoningEffort,
      cancelToken: cancelToken,
      onChunk: onChunk,
      extraHeaders: route.provider == RouteProvider.openrouter
          ? const {
              'HTTP-Referer': 'https://oleksandrai.netlify.app/',
              'X-OpenRouter-Title': 'OleksandrAi',
            }
          : const {},
    );
  }

  @override
  Future<String> generateImage({
    required String prompt,
    String imageModel = 'fast',
    String aspectRatio = '1:1',
    String? style,
    AiModelProfile? profile,
  }) async {
    final route = modeRouter.resolveImageRoute(
      imageModel,
      preferHypereal: imageModel == 'ultra',
    );

    final renderedPrompt = (style == null || style.isEmpty)
        ? prompt
        : '$prompt, style: $style';

    final providers = <RouteProvider>[
      route.primaryProvider,
      ...route.fallbackProviders,
    ];

    for (final provider in providers) {
      try {
        if (provider == RouteProvider.siliconflow) {
          final url = await _generateSiliconFlow(
            prompt: renderedPrompt,
            model: route.model,
            aspectRatio: aspectRatio,
          );
          if (url.isNotEmpty) {
            return url;
          }
        } else if (provider == RouteProvider.hypereal) {
          final url = await _generateHypereal(
            prompt: renderedPrompt,
            model: route.model,
            aspectRatio: aspectRatio,
          );
          if (url.isNotEmpty) {
            return url;
          }
        }
      } catch (_) {
        // Try next fallback provider.
      }
    }

    throw Exception(
      'Image generation failed for the configured providers. '
      'Set up Image Studio providers (SiliconFlow or Hypereal) in API settings.',
    );
  }

  @override
  Future<List<Map<String, dynamic>>> search({
    required String query,
    required String engine,
    String mode = 'web',
  }) async {
    final route = modeRouter.resolveSearchRoute(mode);

    if (route.aiSearchMode) {
      final answer = await _sendOpenAiCompat(
        endpointKey: route.endpointKey,
        providerKey: 'pollinations',
        prompt: query,
        history: const [],
        modelName: route.model ?? 'sonar-reasoning',
        temperature: 0.4,
        maxTokens: 4096,
      );
      return [
        {
          'title': 'AI Search Summary',
          'snippet': answer,
          'link': 'https://www.google.com/search?q=${_encode(query)}',
        },
      ];
    }

    final key = getApiKey('searchapi');

    final response = await httpClient.get(
      _endpointOrFallback(
        'searchApi',
        'https://www.searchapi.io/api/v1/search',
      ),
      queryParameters: {
        'engine': engine,
        'q': query,
        if (key.isNotEmpty) 'api_key': key,
      },
    );

    if ((response.statusCode ?? 500) < 200 ||
        (response.statusCode ?? 500) >= 300) {
      return [
        {
          'title': 'Search fallback',
          'link': 'https://www.google.com/search?q=${_encode(query)}',
          'snippet': 'SearchAPI request failed: ${response.statusCode}',
        },
      ];
    }

    final body = _map(response.data);
    final organic = body['organic_results'];
    if (organic is List) {
      return organic.whereType<Map<String, dynamic>>().toList();
    }

    return const [];
  }

  @override
  Future<String> translate({
    required String text,
    required String from,
    required String to,
  }) async {
    final translationProfile = AiModelProfile.byId('pro-3');
    final prompt =
        'Translate text from $from to $to. Return only translated text.\n\n$text';
    return sendChat(
      history: const [],
      prompt: prompt,
      profile: translationProfile,
      systemPrompt:
          'You are a translator. Preserve meaning and tone. Return only the translation.',
    );
  }

  @override
  Future<String> generateVideo({
    required String prompt,
    required String provider,
  }) async {
    final providerNormalized = provider.toLowerCase();
    if (providerNormalized == 'heygen') {
      final apiKey = getApiKey('heygen');
      if (apiKey.isEmpty) {
        return 'HeyGen API key is empty';
      }

      final response = await httpClient.postJson(
        '${_endpointOrFallback('heygenBase', 'https://api.heygen.com/v3')}/video/generate',
        headers: {'X-Api-Key': apiKey},
        body: {
          'title': 'OleksandrAi video',
          'test': true,
          'video_inputs': [
            {
              'character': {
                'type': 'avatar',
                'avatar_id': 'Daisy-inskirt-20220818',
              },
              'voice': {
                'type': 'text',
                'input_text': prompt,
                'voice_id': '2d5b0e6cf36f460aa7fc47e3eee4ba54',
              },
            },
          ],
        },
      );

      if ((response.statusCode ?? 500) >= 200 &&
          (response.statusCode ?? 500) < 300) {
        return _stringData(response.data);
      }
      return 'HeyGen request failed: ${response.statusCode}';
    }

    return 'Provider not implemented: $provider';
  }

  Future<String> _sendGemini({
    required String prompt,
    required String modelName,
    String? systemPrompt,
    CancelToken? cancelToken,
  }) async {
    final key = getApiKey('gemini');
    if (key.isEmpty) {
      throw Exception('Gemini API key is empty');
    }

    var endpoint = getEndpoint('geminiGenerateContent');
    if (endpoint.isEmpty) {
      final base = _endpointOrFallback(
        'geminiBase',
        'https://generativelanguage.googleapis.com/v1beta/models',
      );
      endpoint = '$base/$modelName:generateContent?key=$key';
    } else {
      endpoint = endpoint
          .replaceAll('{model}', modelName)
          .replaceAll('{key}', key);
    }

    final response = await httpClient.postJson(
      endpoint,
      headers: const {},
      cancelToken: cancelToken,
      body: {
        'contents': [
          {
            'parts': [
              if (systemPrompt != null && systemPrompt.isNotEmpty)
                {'text': 'System: $systemPrompt'},
              {'text': prompt},
            ],
          },
        ],
      },
    );

    if ((response.statusCode ?? 500) < 200 ||
        (response.statusCode ?? 500) >= 300) {
      throw Exception(
        'Gemini failed (${response.statusCode}): ${_stringData(response.data)}',
      );
    }

    final decoded = _map(response.data);
    final candidates = decoded['candidates'];
    if (candidates is List && candidates.isNotEmpty) {
      final first = candidates.first;
      if (first is Map<String, dynamic>) {
        final content = first['content'];
        if (content is Map<String, dynamic>) {
          final parts = content['parts'];
          if (parts is List && parts.isNotEmpty) {
            final part = parts.first;
            if (part is Map<String, dynamic>) {
              return (part['text'] ?? '').toString();
            }
          }
        }
      }
    }

    return 'No response from model.';
  }

  Future<String> _sendOpenAiCompat({
    required String endpointKey,
    required String providerKey,
    required String prompt,
    required List<Map<String, String>> history,
    required String modelName,
    required double temperature,
    required int maxTokens,
    String? reasoningEffort,
    CancelToken? cancelToken,
    void Function(String chunk)? onChunk,
    Map<String, String> extraHeaders = const {},
  }) async {
    final apiKey = getApiKey(providerKey);
    final endpoint = _resolveOpenAiCompatEndpoint(endpointKey);

    final messages = <Map<String, String>>[
      ...history,
      {'role': 'user', 'content': prompt},
    ];

    final body = <String, dynamic>{
      'model': modelName,
      'messages': messages,
      'temperature': temperature,
      'max_tokens': maxTokens,
    };
    if (reasoningEffort != null) {
      body['reasoning_effort'] = reasoningEffort;
    }

    final wantStream = onChunk != null;
    if (wantStream) {
      body['stream'] = true;
    }

    final authHeader = apiKey.isEmpty
        ? null
        : <String, String>{'Authorization': 'Bearer $apiKey'};

    final headers = {...?authHeader, ...extraHeaders};

    if (wantStream) {
      try {
        final streamResponse = await httpClient.postJsonStream(
          endpoint,
          headers: headers,
          body: body,
          cancelToken: cancelToken,
        );

        if ((streamResponse.statusCode ?? 500) < 200 ||
            (streamResponse.statusCode ?? 500) >= 300) {
          throw Exception(
            'Provider request failed (${streamResponse.statusCode})',
          );
        }

        final bodyStream = streamResponse.data;
        if (bodyStream == null) {
          return 'No response from provider.';
        }

        final buffered = StringBuffer();
        var lineBuffer = '';

        await for (final chunk in bodyStream.stream) {
          final text = utf8.decode(chunk, allowMalformed: true);
          lineBuffer += text;
          final lines = lineBuffer.split('\n');
          lineBuffer = lines.removeLast();

          for (final raw in lines) {
            final line = raw.trim();
            if (!line.startsWith('data:')) {
              continue;
            }
            final payload = line.substring(5).trim();
            if (payload == '[DONE]') {
              final value = buffered.toString();
              if (value.isEmpty) {
                return 'No response from provider.';
              }
              return value;
            }

            final piece = _readStreamingDelta(payload);
            if (piece.isNotEmpty) {
              buffered.write(piece);
              onChunk(piece);
            }
          }
        }

        final value = buffered.toString();
        if (value.isNotEmpty) {
          return value;
        }
      } on DioException catch (error) {
        if (error.type == DioExceptionType.cancel) {
          rethrow;
        }
      } catch (_) {
        // Stream fallback below.
      }
    }

    final response = await httpClient.postJson(
      endpoint,
      headers: headers,
      body: body,
      cancelToken: cancelToken,
    );

    if ((response.statusCode ?? 500) < 200 ||
        (response.statusCode ?? 500) >= 300) {
      throw Exception(
        'Provider request failed (${response.statusCode}): ${_stringData(response.data)}',
      );
    }

    final decoded = _map(response.data);
    final choices = decoded['choices'];
    if (choices is List &&
        choices.isNotEmpty &&
        choices.first is Map<String, dynamic>) {
      final message = (choices.first as Map<String, dynamic>)['message'];
      if (message is Map<String, dynamic>) {
        return (message['content'] ?? '').toString();
      }
    }

    return 'No response from provider.';
  }

  Future<String> _generateSiliconFlow({
    required String prompt,
    required String model,
    required String aspectRatio,
  }) async {
    final key = getApiKey('siliconflow');
    if (key.isEmpty) {
      return '';
    }
    final endpoint = _endpointOrFallback(
      'siliconFlowImage',
      _endpointOrFallback(
        'siliconflowImage',
        'https://api.siliconflow.com/v1/images/generations',
      ),
    );

    final response = await httpClient.postJson(
      endpoint,
      headers: {'Authorization': 'Bearer $key'},
      body: {'model': model, 'prompt': prompt, 'image_size': aspectRatio},
    );

    if ((response.statusCode ?? 500) < 200 ||
        (response.statusCode ?? 500) >= 300) {
      return '';
    }

    final decoded = _map(response.data);
    final data = decoded['data'];
    if (data is List && data.isNotEmpty && data.first is Map<String, dynamic>) {
      return ((data.first as Map<String, dynamic>)['url'] ?? '').toString();
    }
    return '';
  }

  Future<String> _generateHypereal({
    required String prompt,
    required String model,
    required String aspectRatio,
  }) async {
    final key = getApiKey('hypereal');
    if (key.isEmpty) {
      return '';
    }

    final response = await httpClient.postJson(
      _endpointOrFallback(
        'hyperealImage',
        'https://api.hypereal.cloud/api/v1/images/generate',
      ),
      headers: {'Authorization': 'Bearer $key'},
      body: {'model': model, 'prompt': prompt, 'aspect_ratio': aspectRatio},
    );

    if ((response.statusCode ?? 500) < 200 ||
        (response.statusCode ?? 500) >= 300) {
      return '';
    }

    final decoded = _map(response.data);
    final data = decoded['data'];
    if (data is Map<String, dynamic>) {
      final image = data['url'] ?? data['image_url'] ?? data['imageUrl'];
      return (image ?? '').toString();
    }
    if (data is List && data.isNotEmpty) {
      final first = data.first;
      if (first is Map<String, dynamic>) {
        final image = first['url'] ?? first['image_url'] ?? first['imageUrl'];
        return (image ?? '').toString();
      }
    }
    final image = decoded['url'] ?? decoded['image_url'] ?? decoded['imageUrl'];
    return (image ?? '').toString();
  }

  String _readStreamingDelta(String payload) {
    try {
      final decoded = jsonDecode(payload);
      if (decoded is! Map<String, dynamic>) {
        return '';
      }

      final choices = decoded['choices'];
      if (choices is! List || choices.isEmpty) {
        return '';
      }

      final first = choices.first;
      if (first is! Map<String, dynamic>) {
        return '';
      }

      final delta = first['delta'];
      if (delta is Map<String, dynamic>) {
        final direct = delta['content'];
        if (direct is String) {
          return direct;
        }
      }

      final message = first['message'];
      if (message is Map<String, dynamic>) {
        final direct = message['content'];
        if (direct is String) {
          return direct;
        }
      }
    } catch (_) {
      return '';
    }
    return '';
  }

  String _resolveOpenAiCompatEndpoint(String endpointKey) {
    final direct = getEndpoint(endpointKey);
    if (direct.isNotEmpty) {
      return direct;
    }

    switch (endpointKey) {
      case 'groqChat':
        return _endpointOrFallback(
          'groq',
          'https://api.groq.com/openai/v1/chat/completions',
        );
      case 'pollinationsChat':
        return _endpointOrFallback(
          'pollinations',
          'https://gen.pollinations.ai/v1/chat/completions',
        );
      case 'openRouterChat':
        return _endpointOrFallback(
          'openrouter',
          'https://openrouter.ai/api/v1/chat/completions',
        );
      default:
        return _endpointOrFallback(
          'openai',
          'https://api.openai.com/v1/chat/completions',
        );
    }
  }

  String _endpointOrFallback(String key, String fallback) {
    final value = getEndpoint(key);
    if (value.isEmpty) {
      return fallback;
    }
    return value;
  }

  static Map<String, dynamic> _map(dynamic data) {
    if (data is Map<String, dynamic>) {
      return data;
    }

    if (data is String && data.isNotEmpty) {
      final decoded = jsonDecode(data);
      if (decoded is Map<String, dynamic>) {
        return decoded;
      }
    }

    return <String, dynamic>{};
  }

  static String _stringData(dynamic data) {
    if (data is String) {
      return data;
    }
    return jsonEncode(data);
  }

  static String _encode(String value) {
    return value
        .replaceAll('%', '%25')
        .replaceAll(' ', '%20')
        .replaceAll('\n', '%0A')
        .replaceAll('"', '%22')
        .replaceAll('#', '%23')
        .replaceAll('&', '%26')
        .replaceAll('?', '%3F')
        .replaceAll('+', '%2B')
        .replaceAll('/', '%2F');
  }
}
