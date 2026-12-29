import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class FetchedUrlContent {
  const FetchedUrlContent({
    required this.url,
    required this.title,
    required this.content,
    required this.source,
    this.truncated = false,
  });

  final String url;
  final String title;
  final String content;

  /// `'direct'` or `'jina'`.
  final String source;
  final bool truncated;

  Map<String, dynamic> toJson() => {
    'url': url,
    'title': title,
    'content': content,
    'source': source,
    'truncated': truncated,
  };
}

class UrlFetchException implements Exception {
  const UrlFetchException(this.url, this.message);

  final String url;
  final String message;

  @override
  String toString() => 'UrlFetchException($url): $message';
}

/// Fetches readable page text from URLs with automatic `r.jina.ai` fallback.
class UrlContentFetcher {
  UrlContentFetcher({Dio? dio})
    : _dio =
          dio ??
          Dio(
            BaseOptions(
              connectTimeout: const Duration(seconds: 10),
              receiveTimeout: const Duration(seconds: 15),
              sendTimeout: const Duration(seconds: 10),
              followRedirects: true,
              maxRedirects: 5,
            ),
          );

  final Dio _dio;

  static const int defaultMaxChars = 12000;
  static const int defaultMaxUrls = 3;

  static final RegExp urlRegex = RegExp(
    r'https?://[^\s<>"{}|\\^`\[\]]+',
    caseSensitive: false,
  );

  /// Extracts unique HTTP(S) URLs from arbitrary prompt text.
  static List<String> extractUrls(String text, {int maxUrls = 5}) {
    if (text.trim().isEmpty) {
      return const [];
    }
    final seen = <String>{};
    final results = <String>[];
    for (final match in urlRegex.allMatches(text)) {
      var candidate = match.group(0) ?? '';
      candidate = _stripTrailingPunctuation(candidate);
      final normalized = normalizeUrl(candidate);
      if (normalized != null && seen.add(normalized)) {
        results.add(normalized);
        if (results.length >= maxUrls) {
          break;
        }
      }
    }
    return results;
  }

  /// Normalizes a user-provided URL string, prepending `https://` when omitted.
  static String? normalizeUrl(String raw) {
    var trimmed = raw.trim();
    if (trimmed.isEmpty) {
      return null;
    }
    if (!trimmed.startsWith('http://') && !trimmed.startsWith('https://')) {
      if (trimmed.contains(' ') || !trimmed.contains('.')) {
        return null;
      }
      trimmed = 'https://$trimmed';
    }
    final uri = Uri.tryParse(trimmed);
    if (uri == null ||
        (uri.scheme != 'http' && uri.scheme != 'https') ||
        uri.host.isEmpty ||
        !uri.host.contains('.')) {
      return null;
    }
    return uri.toString();
  }

  /// Fetches page text directly (HTML stripped), falling back to `r.jina.ai`.
  Future<FetchedUrlContent> fetch(
    String rawUrl, {
    int maxChars = defaultMaxChars,
    CancelToken? cancelToken,
  }) async {
    final normalized = normalizeUrl(rawUrl);
    if (normalized == null) {
      throw UrlFetchException(rawUrl, 'Invalid URL');
    }

    Object? directError;
    try {
      final direct = await _fetchDirect(
        normalized,
        maxChars: maxChars,
        cancelToken: cancelToken,
      );
      if (direct != null && direct.content.trim().length >= 120) {
        return direct;
      }
    } catch (e) {
      if (e is DioException && e.type == DioExceptionType.cancel) {
        rethrow;
      }
      directError = e;
    }

    try {
      final jina = await _fetchViaJina(
        normalized,
        maxChars: maxChars,
        cancelToken: cancelToken,
      );
      if (jina != null && jina.content.trim().isNotEmpty) {
        return jina;
      }
    } catch (e) {
      if (e is DioException && e.type == DioExceptionType.cancel) {
        rethrow;
      }
      throw UrlFetchException(
        normalized,
        'Unable to read URL content (direct: $directError, reader: $e)',
      );
    }

    throw UrlFetchException(normalized, 'Page returned empty readable text');
  }

  /// Best-effort fetch for multiple URLs; skips failures silently.
  Future<List<FetchedUrlContent>> fetchAll(
    Iterable<String> rawUrls, {
    int maxUrls = defaultMaxUrls,
    int maxCharsPerUrl = 8000,
    CancelToken? cancelToken,
  }) async {
    final unique = <String>[];
    final seen = <String>{};
    for (final raw in rawUrls) {
      final normalized = normalizeUrl(raw);
      if (normalized != null && seen.add(normalized)) {
        unique.add(normalized);
        if (unique.length >= maxUrls) {
          break;
        }
      }
    }
    if (unique.isEmpty) {
      return const [];
    }

    final fetched = await Future.wait(
      unique.map((url) async {
        try {
          return await fetch(
            url,
            maxChars: maxCharsPerUrl,
            cancelToken: cancelToken,
          );
        } catch (e) {
          if (e is DioException && e.type == DioExceptionType.cancel) {
            rethrow;
          }
          return null;
        }
      }),
    );

    return fetched.whereType<FetchedUrlContent>().toList(growable: false);
  }

  /// Formats fetched URL items into a compact context block for prompts.
  static String formatForPrompt(List<FetchedUrlContent> items) {
    if (items.isEmpty) {
      return '';
    }
    final buffer = StringBuffer();
    for (var i = 0; i < items.length; i++) {
      final item = items[i];
      buffer.writeln('[Source ${i + 1}: ${item.title.isNotEmpty ? item.title : item.url}]');
      buffer.writeln('URL: ${item.url}');
      buffer.writeln(item.content.trim());
      if (item.truncated) {
        buffer.writeln('...(content truncated)...');
      }
      if (i + 1 < items.length) {
        buffer.writeln();
      }
    }
    return buffer.toString().trim();
  }

  Future<FetchedUrlContent?> _fetchDirect(
    String url, {
    required int maxChars,
    CancelToken? cancelToken,
  }) async {
    final response = await _dio.get<String>(
      url,
      cancelToken: cancelToken,
      options: Options(
        responseType: ResponseType.plain,
        receiveTimeout: const Duration(seconds: 10),
        headers: const {
          'User-Agent':
              'Mozilla/5.0 (Linux; Android 14) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0 Mobile Safari/537.36',
          'Accept':
              'text/html,application/xhtml+xml,text/plain,text/markdown,application/json;q=0.9,*/*;q=0.8',
          'Accept-Language': 'uk,en;q=0.9,sk;q=0.8',
        },
        validateStatus: (status) => status != null && status >= 200 && status < 400,
      ),
    );

    final raw = response.data ?? '';
    if (raw.trim().isEmpty) {
      return null;
    }

    final contentType =
        (response.headers.value('content-type') ?? '').toLowerCase();
    final isHtml = contentType.contains('html') ||
        RegExp(r'<\s*(?:!doctype|html|head|body|article|main)\b',
                caseSensitive: false)
            .hasMatch(raw);

    String title = _hostFallbackTitle(url);
    String extracted;

    if (isHtml) {
      title = _extractHtmlTitle(raw) ?? title;
      extracted = stripHtml(raw);
    } else if (contentType.contains('json')) {
      try {
        final decoded = jsonDecode(raw);
        extracted = const JsonEncoder.withIndent('  ').convert(decoded);
      } catch (_) {
        extracted = raw.trim();
      }
    } else {
      extracted = raw.trim();
    }

    final (truncatedText, wasTruncated) = _truncate(extracted, maxChars);
    return FetchedUrlContent(
      url: url,
      title: title,
      content: truncatedText,
      source: 'direct',
      truncated: wasTruncated,
    );
  }

  Future<FetchedUrlContent?> _fetchViaJina(
    String url, {
    required int maxChars,
    CancelToken? cancelToken,
  }) async {
    final jinaUrl = 'https://r.jina.ai/$url';
    final response = await _dio.get<String>(
      jinaUrl,
      cancelToken: cancelToken,
      options: Options(
        responseType: ResponseType.plain,
        receiveTimeout: const Duration(seconds: 15),
        headers: const {
          'Accept': 'text/plain',
          'X-Return-Format': 'markdown',
        },
        validateStatus: (status) => status != null && status >= 200 && status < 300,
      ),
    );

    final raw = (response.data ?? '').trim();
    if (raw.isEmpty) {
      return null;
    }

    var title = _hostFallbackTitle(url);
    final titleMatch = RegExp(r'^Title:\s*(.+)$', multiLine: true).firstMatch(raw);
    if (titleMatch != null) {
      final candidate = (titleMatch.group(1) ?? '').trim();
      if (candidate.isNotEmpty) {
        title = candidate;
      }
    }

    final bodyIndex = raw.indexOf('Markdown Content:');
    final cleaned = bodyIndex >= 0
        ? raw.substring(bodyIndex + 'Markdown Content:'.length).trim()
        : raw;

    final (truncatedText, wasTruncated) = _truncate(cleaned, maxChars);
    return FetchedUrlContent(
      url: url,
      title: title,
      content: truncatedText,
      source: 'jina',
      truncated: wasTruncated,
    );
  }

  static String? _extractHtmlTitle(String html) {
    final match = RegExp(
      r'<title[^>]*>([\s\S]*?)</title>',
      caseSensitive: false,
    ).firstMatch(html);
    if (match == null) {
      return null;
    }
    final decoded = _decodeHtmlEntities(match.group(1) ?? '')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    return decoded.isEmpty ? null : decoded;
  }

  static String stripHtml(String html) {
    var text = html;
    // Remove non-content elements.
    text = text.replaceAll(RegExp(r'<!--[\s\S]*?-->'), ' ');
    text = text.replaceAll(
      RegExp(r'<(script|style|noscript|svg|iframe|template)[^>]*>[\s\S]*?</\1>',
          caseSensitive: false),
      ' ',
    );
    // Preserve readable line breaks for block elements.
    text = text.replaceAll(
      RegExp(r'<br\s*/?>', caseSensitive: false),
      '\n',
    );
    text = text.replaceAll(
      RegExp(
        r'</?(p|div|section|article|main|header|footer|aside|nav|h[1-6]|li|ul|ol|tr|blockquote|pre|hr)[^>]*>',
        caseSensitive: false,
      ),
      '\n',
    );
    // Strip remaining tags.
    text = text.replaceAll(RegExp(r'<[^>]+>'), ' ');
    text = _decodeHtmlEntities(text);
    // Normalize whitespace line by line.
    final lines = text
        .split('\n')
        .map((line) => line.replaceAll(RegExp(r'[\t \r\f\v]+'), ' ').trim())
        .where((line) => line.isNotEmpty)
        .toList(growable: false);
    return lines.join('\n');
  }

  static String _decodeHtmlEntities(String input) {
    var out = input
        .replaceAll('&nbsp;', ' ')
        .replaceAll('&amp;', '&')
        .replaceAll('&lt;', '<')
        .replaceAll('&gt;', '>')
        .replaceAll('&quot;', '"')
        .replaceAll('&#39;', "'")
        .replaceAll('&apos;', "'")
        .replaceAll('&mdash;', '—')
        .replaceAll('&ndash;', '–')
        .replaceAll('&hellip;', '...');

    out = out.replaceAllMapped(RegExp(r'&#x([0-9a-fA-F]+);'), (match) {
      final code = int.tryParse(match.group(1) ?? '', radix: 16);
      if (code == null || code < 0 || code > 0x10FFFF) {
        return match.group(0) ?? '';
      }
      return String.fromCharCode(code);
    });
    out = out.replaceAllMapped(RegExp(r'&#([0-9]+);'), (match) {
      final code = int.tryParse(match.group(1) ?? '');
      if (code == null || code < 0 || code > 0x10FFFF) {
        return match.group(0) ?? '';
      }
      return String.fromCharCode(code);
    });
    return out;
  }

  static String _stripTrailingPunctuation(String raw) {
    var value = raw;
    while (value.isNotEmpty && '.,;:!?)]}>"\''.contains(value[value.length - 1])) {
      value = value.substring(0, value.length - 1);
    }
    return value;
  }

  static String _hostFallbackTitle(String url) {
    final uri = Uri.tryParse(url);
    return (uri?.host.isNotEmpty == true) ? uri!.host : url;
  }

  static (String, bool) _truncate(String text, int maxChars) {
    if (text.length <= maxChars) {
      return (text, false);
    }
    final slice = text.substring(0, maxChars);
    final lastNewline = slice.lastIndexOf('\n');
    final lastSpace = slice.lastIndexOf(' ');
    final cut = lastNewline > maxChars * 0.75
        ? lastNewline
        : (lastSpace > maxChars * 0.8 ? lastSpace : maxChars);
    return (slice.substring(0, cut).trimRight(), true);
  }
}

final urlContentFetcherProvider = Provider<UrlContentFetcher>(
  (ref) => UrlContentFetcher(),
);
