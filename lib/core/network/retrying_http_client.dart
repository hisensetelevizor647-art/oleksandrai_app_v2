import 'dart:convert';

import 'package:dio/dio.dart';

class RetryingHttpClient {
  RetryingHttpClient({this.maxAttempts = 3, this.initialBackoffMs = 600})
    : dio = Dio(
        BaseOptions(
          connectTimeout: const Duration(seconds: 20),
          receiveTimeout: const Duration(seconds: 40),
          sendTimeout: const Duration(seconds: 30),
        ),
      );

  final int maxAttempts;
  final int initialBackoffMs;
  final Dio dio;

  Future<Response<dynamic>> postJson(
    String url, {
    required Map<String, String> headers,
    required Map<String, dynamic> body,
    CancelToken? cancelToken,
  }) async {
    return _withRetry(() {
      return dio.post<dynamic>(
        url,
        data: jsonEncode(body),
        cancelToken: cancelToken,
        options: Options(
          headers: {'Content-Type': 'application/json', ...headers},
        ),
      );
    });
  }

  Future<Response<ResponseBody>> postJsonStream(
    String url, {
    required Map<String, String> headers,
    required Map<String, dynamic> body,
    CancelToken? cancelToken,
  }) async {
    return _withRetry<ResponseBody>(() {
      return dio.post<ResponseBody>(
        url,
        data: jsonEncode(body),
        cancelToken: cancelToken,
        options: Options(
          responseType: ResponseType.stream,
          headers: {'Content-Type': 'application/json', ...headers},
        ),
      );
    });
  }

  Future<Response<dynamic>> get(
    String url, {
    Map<String, String> headers = const {},
    Map<String, dynamic> queryParameters = const {},
    CancelToken? cancelToken,
  }) async {
    return _withRetry(() {
      return dio.get<dynamic>(
        url,
        cancelToken: cancelToken,
        queryParameters: queryParameters,
        options: Options(headers: headers),
      );
    });
  }

  Future<Response<T>> _withRetry<T>(
    Future<Response<T>> Function() request,
  ) async {
    Object? lastError;

    for (var attempt = 1; attempt <= maxAttempts; attempt++) {
      try {
        final response = await request();
        if ((response.statusCode ?? 500) < 500) {
          return response;
        }

        if (attempt == maxAttempts) {
          return response;
        }
      } catch (error) {
        if (error is DioException && error.type == DioExceptionType.cancel) {
          rethrow;
        }
        lastError = error;
        if (attempt == maxAttempts) {
          rethrow;
        }
      }

      final backoff = initialBackoffMs * attempt;
      await Future<void>.delayed(Duration(milliseconds: backoff));
    }

    throw Exception('Request failed: $lastError');
  }
}
