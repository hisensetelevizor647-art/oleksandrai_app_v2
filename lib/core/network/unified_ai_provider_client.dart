import '../models/thinking_budget.dart';
import 'dart:convert';

import 'package:dio/dio.dart';

import '../interfaces/ai_provider_client.dart';
import '../models/ai_model_profile.dart';
import '../prompts/company_prompts.dart';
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
    final mergedPrompt = (imageBase64 != null && imageBase64.isNotEmpty)
        ? '$prompt\n\n[image_base64]\n$imageBase64'
        : prompt;
    final candidateRoutes = _buildCandidateChatRoutes(
      preferredMode: profile.id,
      ultraPowerLevel: ultraPowerLevel,
    );
    final effectiveSystemPrompt = CompanyPrompts.compose(
      basePrompt: systemPrompt,
    );

    Object? lastError;
    for (final route in candidateRoutes) {
      var emittedChunk = false;
      try {
        if (route.provider == RouteProvider.gemini) {
          final isHeliumStream = route.model == 'gemini-helium';
          final response = await _sendGemini(
            prompt: isHeliumStream ? prompt : mergedPrompt,
            history: history,
            imageBase64: imageBase64,
            modelName: route.model,
            systemPrompt: effectiveSystemPrompt,
            thinkingLevel: route.reasoningEffort,
            cancelToken: cancelToken,
            onChunk: onChunk == null
                ? null
                : (chunk) {
                    emittedChunk = true;
                    onChunk(chunk);
                  },
          );
          if (!isHeliumStream && onChunk != null && response.isNotEmpty) {
            emittedChunk = true;
            onChunk(response);
          }
          return response;
        }

        final response = await _sendOpenAiCompat(
          endpointKey: route.endpointKey,
          providerKey: route.providerKey,
          prompt: mergedPrompt,
          history: history,
          modelName: route.model,
          temperature: route.temperature,
          maxTokens: route.maxTokens,
          reasoningEffort: route.reasoningEffort,
          systemPrompt: effectiveSystemPrompt,
          cancelToken: cancelToken,
          onChunk: onChunk == null
              ? null
              : (chunk) {
                  emittedChunk = true;
                  onChunk(chunk);
                },
          extraHeaders: route.provider == RouteProvider.openrouter
              ? const {
                  'HTTP-Referer': 'https://oleksandrai.netlify.app/',
                  'X-OpenRouter-Title': 'OleksandrAi',
                }
              : const {},
        );
        return response;
      } catch (error) {
        if (error is DioException && error.type == DioExceptionType.cancel) {
          rethrow;
        }
        if (emittedChunk) {
          rethrow;
        }
        lastError = error;
      }
    }

    throw Exception(
      'Chat request failed across providers: ${_sanitizeErrorMessage(lastError)}',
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

    // Try Firecrawl search first if API key is provided
    final firecrawlKey = getApiKey('firecrawl');
    if (firecrawlKey.isNotEmpty) {
      try {
        final response = await httpClient.postJson(
          'https://api.firecrawl.dev/v1/search',
          headers: {
            'Authorization': 'Bearer $firecrawlKey',
          },
          body: {
            'query': query,
            'limit': 5,
            'scrapeOptions': {
              'formats': ['markdown'],
            },
          },
        );

        if ((response.statusCode ?? 500) >= 200 &&
            (response.statusCode ?? 500) < 300) {
          final data = _map(response.data);
          final rawData = data['data'];
          if (rawData is List && rawData.isNotEmpty) {
            return rawData.map((item) {
              final map = _map(item);
              return {
                'title': (map['title'] ?? map['metadata']?['title'] ?? 'Fast Research').toString(),
                'link': (map['url'] ?? map['metadata']?['sourceURL'] ?? '').toString(),
                'snippet': (map['markdown'] ?? map['description'] ?? map['metadata']?['description'] ?? '').toString(),
              };
            }).toList(growable: false);
          }
        }
      } catch (_) {
        // Fallback to SearchAPI / zero-key live web search.
      }
    }

    // Secondary: SearchAPI when configured.
    final searchApiKey = getApiKey('searchapi');
    if (searchApiKey.isNotEmpty) {
      try {
        final response = await httpClient.get(
          _endpointOrFallback(
            'searchApi',
            'https://www.searchapi.io/api/v1/search',
          ),
          queryParameters: {
            'engine': engine,
            'q': query,
            'api_key': searchApiKey,
          },
        );
        if ((response.statusCode ?? 500) >= 200 &&
            (response.statusCode ?? 500) < 300) {
          final body = _map(response.data);
          final organic = body['organic_results'];
          if (organic is List && organic.isNotEmpty) {
            return organic.whereType<Map<String, dynamic>>().toList();
          }
        }
      } catch (_) {
        // Fallback to zero-key live web search below.
      }
    }

    // Zero-key live web fallback 1: DuckDuckGo HTML search.
    final ddgHtmlResults = await _searchDuckDuckGoHtml(query);
    if (ddgHtmlResults.isNotEmpty) {
      return ddgHtmlResults;
    }

    // Zero-key live web fallback 2: DuckDuckGo Instant Answer API.
    final ddgInstantResults = await _searchDuckDuckGoInstant(query);
    if (ddgInstantResults.isNotEmpty) {
      return ddgInstantResults;
    }

    // Zero-key live web fallback 3: Wikipedia OpenSearch.
    final wikiResults = await _searchWikipedia(query);
    if (wikiResults.isNotEmpty) {
      return wikiResults;
    }

    return [
      {
        'title': 'Search fallback',
        'link': 'https://www.google.com/search?q=${_encode(query)}',
        'snippet': 'Search request completed for $query',
      },
    ];
  }

  Future<List<Map<String, dynamic>>> _searchDuckDuckGoHtml(String query) async {
    try {
      final response = await httpClient.dio.get<String>(
        'https://html.duckduckgo.com/html/',
        queryParameters: {'q': query},
        options: Options(
          responseType: ResponseType.plain,
          receiveTimeout: const Duration(seconds: 10),
          headers: const {
            'User-Agent':
                'Mozilla/5.0 (Linux; Android 14) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0 Mobile Safari/537.36',
            'Accept': 'text/html,application/xhtml+xml',
          },
        ),
      );
      final html = response.data ?? '';
      if (html.isEmpty) {
        return const [];
      }
      final results = <Map<String, dynamic>>[];
      final linkRegex = RegExp(
        r'<a[^>]*class="result__a"[^>]*href="([^"]+)"[^>]*>([\s\S]*?)</a>',
        caseSensitive: false,
      );
      final snippetRegex = RegExp(
        r'<a[^>]*class="result__snippet"[^>]*>([\s\S]*?)</a>|<div[^>]*class="result__snippet"[^>]*>([\s\S]*?)</div>',
        caseSensitive: false,
      );
      final links = linkRegex.allMatches(html).toList(growable: false);
      final snippets = snippetRegex.allMatches(html).toList(growable: false);
      for (var i = 0; i < links.length && results.length < 5; i++) {
        var href = _decodeHtmlEntities(links[i].group(1) ?? '');
        final uddgMatch = RegExp(r'[?&]uddg=([^&]+)').firstMatch(href);
        if (uddgMatch != null) {
          href = Uri.decodeComponent(uddgMatch.group(1) ?? href);
        }
        if (href.startsWith('//')) {
          href = 'https:$href';
        }
        final title = _stripInlineHtml(links[i].group(2) ?? '');
        final snippet = i < snippets.length
            ? _stripInlineHtml(
                snippets[i].group(1) ?? snippets[i].group(2) ?? '',
              )
            : '';
        if (title.isEmpty || href.isEmpty) {
          continue;
        }
        results.add({
          'title': title,
          'link': href,
          'snippet': snippet,
        });
      }
      return results;
    } catch (_) {
      return const [];
    }
  }

  Future<List<Map<String, dynamic>>> _searchDuckDuckGoInstant(
    String query,
  ) async {
    try {
      final response = await httpClient.get(
        'https://api.duckduckgo.com/',
        queryParameters: {
          'q': query,
          'format': 'json',
          'no_html': '1',
          'skip_disambig': '1',
        },
      );
      if ((response.statusCode ?? 500) < 200 ||
          (response.statusCode ?? 500) >= 300) {
        return const [];
      }
      final data = _map(response.data);
      final results = <Map<String, dynamic>>[];
      final abstractText = (data['AbstractText'] ?? '').toString().trim();
      final abstractUrl = (data['AbstractURL'] ?? '').toString().trim();
      final heading = (data['Heading'] ?? query).toString().trim();
      if (abstractText.isNotEmpty) {
        results.add({
          'title': heading.isEmpty ? query : heading,
          'link': abstractUrl.isNotEmpty
              ? abstractUrl
              : 'https://duckduckgo.com/?q=${_encode(query)}',
          'snippet': abstractText,
        });
      }
      final related = data['RelatedTopics'];
      if (related is List) {
        for (final item in related) {
          if (results.length >= 5) break;
          if (item is Map) {
            final text = (item['Text'] ?? '').toString().trim();
            final url = (item['FirstURL'] ?? '').toString().trim();
            if (text.isNotEmpty && url.isNotEmpty) {
              results.add({
                'title': text.split(' - ').first,
                'link': url,
                'snippet': text,
              });
            }
          }
        }
      }
      return results;
    } catch (_) {
      return const [];
    }
  }

  Future<List<Map<String, dynamic>>> _searchWikipedia(String query) async {
    final isCyrillic = RegExp(r'[\u0400-\u04FF]').hasMatch(query);
    final lang = isCyrillic ? 'uk' : 'en';
    try {
      final response = await httpClient.get(
        'https://$lang.wikipedia.org/w/api.php',
        queryParameters: {
          'action': 'query',
          'list': 'search',
          'srsearch': query,
          'srlimit': 4,
          'format': 'json',
          'utf8': 1,
        },
        headers: const {'User-Agent': 'OleksandrAi-Android/4.0.7'},
      );
      if ((response.statusCode ?? 500) < 200 ||
          (response.statusCode ?? 500) >= 300) {
        return const [];
      }
      final data = _map(response.data);
      final queryMap = data['query'];
      final searchList = queryMap is Map ? queryMap['search'] : null;
      if (searchList is! List) {
        return const [];
      }
      return searchList
          .whereType<Map>()
          .map((item) {
            final title = (item['title'] ?? '').toString().trim();
            final snippet = _stripInlineHtml((item['snippet'] ?? '').toString());
            final encodedTitle = Uri.encodeComponent(title.replaceAll(' ', '_'));
            return <String, dynamic>{
              'title': title,
              'link': 'https://$lang.wikipedia.org/wiki/$encodedTitle',
              'snippet': snippet,
            };
          })
          .where((e) => (e['title'] as String).isNotEmpty)
          .toList(growable: false);
    } catch (_) {
      return const [];
    }
  }

  static String _stripInlineHtml(String input) {
    return _decodeHtmlEntities(input.replaceAll(RegExp(r'<[^>]+>'), ' '))
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }

  static String _decodeHtmlEntities(String input) {
    return input
        .replaceAll('&amp;', '&')
        .replaceAll('&lt;', '<')
        .replaceAll('&gt;', '>')
        .replaceAll('&quot;', '"')
        .replaceAll('&#39;', "'")
        .replaceAll('&#x27;', "'")
        .replaceAll('&nbsp;', ' ');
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
  Future<String> translateWithImages({
    required String text,
    required String from,
    required String to,
    List<({String base64Data, String mimeType})> images = const [],
  }) async {
    if (images.isEmpty) {
      return translate(text: text, from: from, to: to);
    }

    final key = getApiKey('gemini');
    if (key.isEmpty) {
      throw Exception('Gemini API key is empty');
    }

    final targetLang = switch (to) {
      'uk' => 'Ukrainian (uk)',
      'sk' => 'Slovak (sk)',
      'en' => 'English (en)',
      'de' => 'German (de)',
      'pl' => 'Polish (pl)',
      'fr' => 'French (fr)',
      'es' => 'Spanish (es)',
      _ => to,
    };
    final sourceHint = from == 'auto' ? 'auto-detected source language' : from;
    final instruction =
        'Perform OCR on the attached image(s)${text.trim().isNotEmpty ? " and read the provided text" : ""}, '
        'then translate all extracted text from $sourceHint strictly into $targetLang. '
        'Return ONLY the final translation in $targetLang without explanations, commentary, markdown wrappers, or source text.'
        '${text.trim().isNotEmpty ? "\n\nAdditional text:\n${text.trim()}" : ""}';

    final parts = <Map<String, dynamic>>[
      {'text': instruction},
      ...images.map(
        (img) => {
          'inline_data': {
            'mime_type': img.mimeType,
            'data': img.base64Data,
          },
        },
      ),
    ];

    final base = _endpointOrFallback(
      'geminiBase',
      'https://generativelanguage.googleapis.com/v1beta/models',
    );
    const visionModels = <String>[
      'gemini-helium',
      'gemini-2.5-flash',
      'gemini-2.0-flash',
      'gemini-2.5-pro',
    ];

    Object? lastError;
    for (final model in visionModels) {
      try {
        final isHelium = model == 'gemini-helium';
        final endpoint = '$base/$model:generateContent?key=$key';
        final generationConfig = isHelium
            ? <String, dynamic>{
                'thinkingConfig': {'thinkingLevel': 'MINIMAL'},
              }
            : <String, dynamic>{
                'temperature': 0.2,
                'maxOutputTokens': 8192,
                'thinking_config': {'thinking_budget': 0},
              };
        final response = await httpClient.postJson(
          endpoint,
          headers: const {},
          body: {
            'contents': [
              {'parts': parts},
            ],
            'generationConfig': generationConfig,
          },
        );
        final status = response.statusCode ?? 500;
        if (status >= 200 && status < 300) {
          final decoded = _map(response.data);
          final textOut = _extractGeminiNonThoughtText(decoded).trim();
          if (textOut.isNotEmpty) {
            return textOut;
          }
        }
        lastError = Exception(
          '${isHelium ? "4.0 ultra" : "Vision"} status $status',
        );
      } catch (e) {
        lastError = e;
      }
    }
    throw Exception(
      'Multimodal translate failed: ${_sanitizeErrorMessage(lastError)}',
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

  List<ChatRoute> _buildCandidateChatRoutes({
    required String preferredMode,
    required String ultraPowerLevel,
  }) {
    final modeCandidates = _candidateModes(preferredMode);
    final routes = <ChatRoute>[];
    final seen = <String>{};
    for (final mode in modeCandidates) {
      final route = modeRouter.resolveChatRoute(
        mode,
        ChatRouteContext(ultraPowerLevel: ultraPowerLevel),
      );
      final key = '${route.provider}:${route.endpointKey}:${route.model}';
      if (seen.add(key)) {
        routes.add(route);
      }
    }
    return routes;
  }

  List<String> _candidateModes(String preferredMode) {
    const fallbackByMode = <String, List<String>>{
      'ultra-4': <String>['pro-4', 'fast-4', 'thinking-4', 'ultra-3'],
      'pro-4': <String>['fast-4', 'thinking-4', 'jules-4', 'design-1-3', 'pro-3'],
      'fast-4': <String>['pro-4', 'thinking-4', 'fast-3'],
      'thinking-4': <String>['pro-4', 'fast-4', 'ultra-4', 'thinking-3'],
      'jules-4': <String>['ultra-4', 'pro-4', 'fast-4', 'jules'],
      'design-1-3': <String>['pro-4', 'fast-4', 'design-1-2'],
      'pro-3': <String>['fast-3', 'thinking-3', 'ultra-3'],
      'fast-3': <String>['pro-3', 'thinking-3'],
      'thinking-3': <String>['pro-3', 'fast-3', 'ultra-3'],
      'ultra-3': <String>['pro-3', 'thinking-3', 'fast-3'],
      'design-1-2': <String>['pro-3', 'fast-3'],
      'pro': <String>['flash', 'thinking', 'pro-3'],
      'flash': <String>['pro', 'thinking', 'fast-3'],
      'thinking': <String>['pro', 'flash', 'thinking-3'],
      'gemini': <String>['ultra-4', 'pro-3', 'fast-3'],
      'jules': <String>['jules-4', 'pro-3', 'fast-3'],
    };
    final normalized = preferredMode.trim();
    final candidates = <String>[normalized];
    candidates.addAll(fallbackByMode[normalized] ?? const <String>[]);
    if (!candidates.contains('pro-4')) {
      candidates.add('pro-4');
    }
    return candidates;
  }

  Future<String> _sendGemini({
    required String prompt,
    required String modelName,
    List<Map<String, String>> history = const [],
    String? imageBase64,
    String? systemPrompt,
    String? thinkingLevel,
    CancelToken? cancelToken,
    void Function(String chunk)? onChunk,
  }) async {
    final key = getApiKey('gemini');
    if (key.isEmpty) {
      throw Exception('Gemini API key is empty');
    }

    final base = _endpointOrFallback(
      'geminiBase',
      'https://generativelanguage.googleapis.com/v1beta/models',
    );

    if (modelName == 'gemini-helium') {
      return _sendGeminiHeliumStream(
        key: key,
        base: base,
        prompt: prompt,
        history: history,
        imageBase64: imageBase64,
        systemPrompt: systemPrompt,
        thinkingLevel: thinkingLevel,
        cancelToken: cancelToken,
        onChunk: onChunk,
      );
    }

    var endpoint = getEndpoint('geminiGenerateContent');
    if (endpoint.isEmpty) {
      endpoint = '$base/$modelName:generateContent?key=$key';
    } else {
      endpoint = endpoint
          .replaceAll('{model}', modelName)
          .replaceAll('{key}', key);
    }

    final generationConfig = <String, dynamic>{
      'temperature': 0.7,
      'maxOutputTokens': 16384,
    };
    if (modelName.contains('3.7') && thinkingLevel == 'medium') {
      generationConfig['thinking_config'] = {'thinking_budget': ThinkingBudget.value};
    } else if (thinkingLevel != null && thinkingLevel.isNotEmpty && thinkingLevel != 'low') {
      final normalizedLevel = thinkingLevel.toLowerCase();
      generationConfig['thinking_config'] = {
        'thinking_level': normalizedLevel == 'ultra' ? 'high' : normalizedLevel,
      };
    }

    final isAgentModel = modelName == 'gemini-2.5-pro';
    final effectiveSystemPrompt = isAgentModel
        ? '${systemPrompt ?? ''}\n\nSTRICT INSTRUCTION: Act as an autonomous agent. Do NOT use first-person pronouns (no "I", "me", "my", "я", "мене", "мій"). Provide direct execution results, structured scorecard tables, prioritized fixes, and exact code.'
            .trim()
        : systemPrompt;

    dynamic response;
    try {
      response = await httpClient.postJson(
        endpoint,
        headers: const {},
        cancelToken: cancelToken,
        body: {
          if (effectiveSystemPrompt != null && effectiveSystemPrompt.isNotEmpty)
            'systemInstruction': {
              'parts': [
                {'text': effectiveSystemPrompt},
              ],
            },
          'contents': [
            {
              'parts': [
                {'text': prompt},
              ],
            },
          ],
          'generationConfig': generationConfig,
        },
      );
    } catch (e) {
      if (isAgentModel &&
          !(e is DioException && e.type == DioExceptionType.cancel)) {
        final fallbackEndpoint = '$base/gemini-2.5-flash:generateContent?key=$key';
        response = await httpClient.postJson(
          fallbackEndpoint,
          headers: const {},
          cancelToken: cancelToken,
          body: {
            if (effectiveSystemPrompt != null && effectiveSystemPrompt.isNotEmpty)
              'systemInstruction': {
                'parts': [
                  {'text': effectiveSystemPrompt},
                ],
              },
            'contents': [
              {
                'parts': [
                  {'text': prompt},
                ],
              },
            ],
            'generationConfig': generationConfig,
          },
        );
      } else {
        rethrow;
      }
    }

    if ((response.statusCode ?? 500) < 200 ||
        (response.statusCode ?? 500) >= 300) {
      if (isAgentModel) {
        final fallbackEndpoint = '$base/gemini-2.5-flash:generateContent?key=$key';
        response = await httpClient.postJson(
          fallbackEndpoint,
          headers: const {},
          cancelToken: cancelToken,
          body: {
            if (effectiveSystemPrompt != null && effectiveSystemPrompt.isNotEmpty)
              'systemInstruction': {
                'parts': [
                  {'text': effectiveSystemPrompt},
                ],
              },
            'contents': [
              {
                'parts': [
                  {'text': prompt},
                ],
              },
            ],
            'generationConfig': generationConfig,
          },
        );
      }
      if ((response.statusCode ?? 500) < 200 ||
          (response.statusCode ?? 500) >= 300) {
        throw Exception(
          'Gemini failed (${response.statusCode}): ${_sanitizeErrorMessage(_stringData(response.data))}',
        );
      }
    }

    final decoded = _map(response.data);
    final rawText = _extractGeminiNonThoughtText(decoded);
    if (rawText.isNotEmpty) {
      if (isAgentModel) {
        return rawText
            .replaceAll(RegExp(r'\b[Яя]\s+(?:вважаю|думаю|зробив|проаналізував|написав|підготував|можу)\s+'), '')
            .replaceAll(RegExp(r'^(?:Я|I)\s+'), '');
      }
      return rawText;
    }

    return 'No response from model.';
  }

  Future<String> _sendGeminiHeliumStream({
    required String key,
    required String base,
    required String prompt,
    required List<Map<String, String>> history,
    String? imageBase64,
    String? systemPrompt,
    String? thinkingLevel,
    CancelToken? cancelToken,
    void Function(String chunk)? onChunk,
  }) async {
    final resolvedLevel = _resolveUltraThinkingApiLevel(thinkingLevel);
    final contents = _buildGeminiContents(
      history: history,
      prompt: prompt,
      imageBase64: imageBase64,
    );

    const streamCandidates = <String>[
      'gemini-helium',
      'gemini-4-helium',
      'gemini-2.5-flash',
    ];

    Object? lastError;
    for (final candidateModel in streamCandidates) {
      var candidateEmitted = false;
      try {
        final result = await _streamSingleGeminiModel(
          model: candidateModel,
          key: key,
          base: base,
          contents: contents,
          systemPrompt: systemPrompt,
          thinkingLevel: resolvedLevel,
          cancelToken: cancelToken,
          onChunk: onChunk == null
              ? null
              : (chunk) {
                  candidateEmitted = true;
                  onChunk(chunk);
                },
        );
        return result;
      } catch (e) {
        if (e is DioException && e.type == DioExceptionType.cancel) {
          rethrow;
        }
        if (candidateEmitted) {
          rethrow;
        }
        lastError = e;
        if (!_shouldFallbackGeminiStreamError(e)) {
          rethrow;
        }
      }
    }

    throw Exception(
      '4.0 ultra request failed: ${_sanitizeErrorMessage(lastError)}',
    );
  }

  Future<String> _streamSingleGeminiModel({
    required String model,
    required String key,
    required String base,
    required List<Map<String, dynamic>> contents,
    required String thinkingLevel,
    String? systemPrompt,
    CancelToken? cancelToken,
    void Function(String chunk)? onChunk,
  }) async {
    var endpoint = getEndpoint('geminiStreamGenerateContent');
    if (endpoint.isEmpty) {
      endpoint = '$base/$model:streamGenerateContent?alt=sse&key=$key';
    } else {
      endpoint = endpoint
          .replaceAll('{model}', model)
          .replaceAll('{key}', key);
    }

    final isHeliumVariant = model == 'gemini-helium' || model == 'gemini-4-helium';
    final generationConfig = isHeliumVariant
        ? <String, dynamic>{
            'thinkingConfig': {
              'thinkingLevel': thinkingLevel,
            },
          }
        : <String, dynamic>{
            'maxOutputTokens': 16384,
          };

    final body = <String, dynamic>{
      if (systemPrompt != null && systemPrompt.isNotEmpty)
        'systemInstruction': {
          'parts': [
            {'text': systemPrompt},
          ],
        },
      'contents': contents,
      'generationConfig': generationConfig,
    };

    final streamResponse = await httpClient.postJsonStream(
      endpoint,
      headers: const {'Accept': 'text/event-stream'},
      body: body,
      cancelToken: cancelToken,
    );

    final status = streamResponse.statusCode ?? 500;
    if (status < 200 || status >= 300) {
      throw Exception('4.0 ultra request failed ($status)');
    }

    final bodyStream = streamResponse.data;
    if (bodyStream == null) {
      throw Exception('4.0 ultra returned empty stream');
    }

    final buffered = StringBuffer();
    var lineBuffer = '';

    void processSseLine(String rawLine) {
      final line = rawLine.trim();
      if (!line.startsWith('data:')) {
        return;
      }
      final payload = line.substring(5).trim();
      if (payload.isEmpty || payload == '[DONE]') {
        return;
      }
      try {
        final decoded = jsonDecode(payload);
        if (decoded is! Map) {
          return;
        }
        final piece = _extractGeminiNonThoughtText(
          decoded.map((k, v) => MapEntry(k.toString(), v)),
        );
        if (piece.isNotEmpty) {
          buffered.write(piece);
          onChunk?.call(piece);
        }
      } catch (_) {
        // Ignore malformed/partial SSE event payloads.
      }
    }

    await for (final chunk in bodyStream.stream) {
      lineBuffer += utf8.decode(chunk, allowMalformed: true);
      final lines = lineBuffer.split('\n');
      lineBuffer = lines.removeLast();
      for (final raw in lines) {
        processSseLine(raw);
      }
    }
    if (lineBuffer.trim().isNotEmpty) {
      processSseLine(lineBuffer);
    }

    final result = buffered.toString();
    if (result.trim().isEmpty) {
      throw Exception('4.0 ultra returned empty response');
    }
    return result;
  }

  static bool _shouldFallbackGeminiStreamError(Object error) {
    if (error is DioException) {
      final code = error.response?.statusCode;
      if (code == null) {
        return true;
      }
      return code == 404 || code == 408 || code == 429 || code >= 500;
    }
    final msg = error.toString();
    return msg.contains('404') ||
        msg.contains('429') ||
        msg.contains('500') ||
        msg.contains('502') ||
        msg.contains('503') ||
        msg.contains('504') ||
        msg.contains('empty');
  }

  String _resolveUltraThinkingApiLevel(String? raw) {
    final cleaned = (raw ?? '').trim().toLowerCase();
    const explicitLevels = <String>{
      'minimal',
      'min',
      'off',
      'none',
      'low',
      'medium',
      'med',
      'default',
      'high',
      'xhigh',
      'super',
      'max',
    };
    if (explicitLevels.contains(cleaned)) {
      return ThinkingBudget.normalize(cleaned).toUpperCase();
    }
    return ThinkingBudget.apiValue;
  }

  List<Map<String, dynamic>> _buildGeminiContents({
    required List<Map<String, String>> history,
    required String prompt,
    String? imageBase64,
  }) {
    final contents = <Map<String, dynamic>>[];
    for (final entry in history) {
      final rawRole = (entry['role'] ?? '').trim().toLowerCase();
      final text = (entry['content'] ?? '').trim();
      if (text.isEmpty || rawRole == 'system') {
        continue;
      }
      final role = (rawRole == 'assistant' || rawRole == 'model')
          ? 'model'
          : 'user';
      contents.add({
        'role': role,
        'parts': [
          {'text': text},
        ],
      });
    }

    final userParts = <Map<String, dynamic>>[
      {'text': prompt},
    ];
    if (imageBase64 != null && imageBase64.trim().isNotEmpty) {
      final parsed = _parseInlineImage(imageBase64.trim());
      userParts.add({
        'inline_data': {
          'mime_type': parsed.mimeType,
          'data': parsed.data,
        },
      });
    }
    contents.add({
      'role': 'user',
      'parts': userParts,
    });
    return contents;
  }

  ({String mimeType, String data}) _parseInlineImage(String raw) {
    final dataUrlMatch =
        RegExp(r'^data:([^;]+);base64,(.+)$', dotAll: true).firstMatch(raw);
    if (dataUrlMatch != null) {
      return (
        mimeType: (dataUrlMatch.group(1) ?? 'image/jpeg').trim(),
        data: (dataUrlMatch.group(2) ?? '').replaceAll(RegExp(r'\s+'), ''),
      );
    }
    return (
      mimeType: 'image/jpeg',
      data: raw.replaceAll(RegExp(r'\s+'), ''),
    );
  }

  String _extractGeminiNonThoughtText(Map<String, dynamic> decoded) {
    final candidates = decoded['candidates'];
    if (candidates is! List || candidates.isEmpty) {
      return '';
    }
    final first = candidates.first;
    if (first is! Map) {
      return '';
    }
    final content = first['content'];
    if (content is! Map) {
      return '';
    }
    final parts = content['parts'];
    if (parts is! List || parts.isEmpty) {
      return '';
    }
    final out = StringBuffer();
    for (final rawPart in parts) {
      if (rawPart is! Map) {
        continue;
      }
      if (rawPart['thought'] == true) {
        continue;
      }
      final text = rawPart['text'];
      if (text is String && text.isNotEmpty) {
        out.write(text);
      }
    }
    return out.toString();
  }

  static String _sanitizeErrorMessage(Object? error) {
    final raw = (error ?? 'Unknown error').toString();
    return raw.replaceAll(
      RegExp(r'gemini-(?:4-)?helium', caseSensitive: false),
      '4.0 ultra',
    );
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
    String? systemPrompt,
    CancelToken? cancelToken,
    void Function(String chunk)? onChunk,
    Map<String, String> extraHeaders = const {},
  }) async {
    final apiKey = getApiKey(providerKey);
    final endpoint = _resolveOpenAiCompatEndpoint(endpointKey);
    final effectiveSystemPrompt = CompanyPrompts.compose(
      basePrompt: systemPrompt,
    );

    final messages = <Map<String, String>>[
      if (effectiveSystemPrompt.isNotEmpty)
        {'role': 'system', 'content': effectiveSystemPrompt},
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
      body: {
        'model': model,
        'prompt': prompt,
        'image_size': _normalizeSiliconFlowImageSize(aspectRatio),
      },
    );

    if ((response.statusCode ?? 500) < 200 ||
        (response.statusCode ?? 500) >= 300) {
      return '';
    }

    final decoded = _map(response.data);
    return _extractImageReference(decoded);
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
      body: {
        'model': model,
        'prompt': prompt,
        'aspect_ratio': _normalizeHyperealAspectRatio(aspectRatio),
      },
    );

    if ((response.statusCode ?? 500) < 200 ||
        (response.statusCode ?? 500) >= 300) {
      return '';
    }

    final decoded = _map(response.data);
    return _extractImageReference(decoded);
  }

  String _normalizeSiliconFlowImageSize(String aspectRatio) {
    final normalized = aspectRatio.trim().toLowerCase();
    switch (normalized) {
      case '1:1':
        return '1024x1024';
      case '16:9':
        return '1216x684';
      case '9:16':
        return '684x1216';
      case '4:3':
        return '1152x864';
      case '3:4':
        return '864x1152';
      default:
        if (RegExp(r'^\d{2,5}x\d{2,5}$').hasMatch(normalized)) {
          return normalized;
        }
        return '1024x1024';
    }
  }

  String _normalizeHyperealAspectRatio(String aspectRatio) {
    final normalized = aspectRatio.trim().toLowerCase();
    if (normalized.contains(':')) {
      return normalized;
    }
    switch (normalized) {
      case '1024x1024':
        return '1:1';
      case '1216x684':
        return '16:9';
      case '684x1216':
        return '9:16';
      case '1152x864':
        return '4:3';
      case '864x1152':
        return '3:4';
      default:
        return '1:1';
    }
  }

  String _extractImageReference(dynamic payload, {int depth = 0}) {
    if (payload == null || depth > 6) {
      return '';
    }

    if (payload is String) {
      final trimmed = payload.trim();
      if (trimmed.isEmpty) {
        return '';
      }
      if (trimmed.startsWith('http://') || trimmed.startsWith('https://')) {
        return trimmed;
      }
      final compact = trimmed.replaceAll(RegExp(r'\s+'), '');
      if (_looksLikeBase64(compact)) {
        return 'data:image/png;base64,$compact';
      }
      return '';
    }

    if (payload is List) {
      for (final item in payload.take(6)) {
        final resolved = _extractImageReference(item, depth: depth + 1);
        if (resolved.isNotEmpty) {
          return resolved;
        }
      }
      return '';
    }

    if (payload is Map<String, dynamic>) {
      const urlKeys = <String>[
        'url',
        'image_url',
        'imageUrl',
        'output_url',
        'src',
      ];
      const nestedKeys = <String>[
        'data',
        'images',
        'image',
        'result',
        'results',
        'output',
        'outputs',
      ];
      const base64Keys = <String>[
        'b64_json',
        'base64',
        'image_base64',
        'imageBase64',
      ];

      for (final key in urlKeys) {
        if (!payload.containsKey(key)) {
          continue;
        }
        final resolved = _extractImageReference(payload[key], depth: depth + 1);
        if (resolved.isNotEmpty) {
          return resolved;
        }
      }

      for (final key in base64Keys) {
        if (!payload.containsKey(key)) {
          continue;
        }
        final raw = (payload[key] ?? '').toString().trim();
        if (raw.isEmpty) {
          continue;
        }
        final compact = raw.replaceAll(RegExp(r'\s+'), '');
        if (_looksLikeBase64(compact)) {
          return 'data:image/png;base64,$compact';
        }
      }

      for (final key in nestedKeys) {
        if (!payload.containsKey(key)) {
          continue;
        }
        final resolved = _extractImageReference(payload[key], depth: depth + 1);
        if (resolved.isNotEmpty) {
          return resolved;
        }
      }
    }

    if (payload is Map) {
      final casted = payload.map((k, v) => MapEntry(k.toString(), v));
      return _extractImageReference(casted, depth: depth + 1);
    }

    return '';
  }

  bool _looksLikeBase64(String value) {
    if (value.length < 64 || value.length % 4 != 0) {
      return false;
    }
    return RegExp(r'^[A-Za-z0-9+/=]+$').hasMatch(value);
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
