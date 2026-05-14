import 'dart:async';
import 'dart:convert';
import 'dart:math';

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
  Future<void> _queueTail = Future<void>.value();

  Future<Response<dynamic>> postJson(
    String url, {
    required Map<String, String> headers,
    required Map<String, dynamic> body,
    CancelToken? cancelToken,
  }) async {
    return _runQueued(() {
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
    });
  }

  Future<Response<ResponseBody>> postJsonStream(
    String url, {
    required Map<String, String> headers,
    required Map<String, dynamic> body,
    CancelToken? cancelToken,
  }) async {
    return _runQueued(() {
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
    });
  }

  Future<Response<dynamic>> get(
    String url, {
    Map<String, String> headers = const {},
    Map<String, dynamic> queryParameters = const {},
    CancelToken? cancelToken,
  }) async {
    return _runQueued(() {
      return _withRetry(() {
        return dio.get<dynamic>(
          url,
          cancelToken: cancelToken,
          queryParameters: queryParameters,
          options: Options(headers: headers),
        );
      });
    });
  }

  Future<T> _runQueued<T>(Future<T> Function() action) {
    final completer = Completer<T>();
    _queueTail = _queueTail.catchError((_) {}).then((_) async {
      try {
        final result = await action();
        if (!completer.isCompleted) {
          completer.complete(result);
        }
      } catch (error, stackTrace) {
        if (!completer.isCompleted) {
          completer.completeError(error, stackTrace);
        }
      }
    });
    return completer.future;
  }

  Future<Response<T>> _withRetry<T>(
    Future<Response<T>> Function() request,
  ) async {
    Object? lastError;

    for (var attempt = 1; attempt <= maxAttempts; attempt++) {
      try {
        final response = await request();
        if (!_shouldRetryStatusCode(response.statusCode)) {
          return response;
        }
        lastError = Exception('Server status ${response.statusCode}');
      } catch (error) {
        if (error is DioException && error.type == DioExceptionType.cancel) {
          rethrow;
        }
        if (error is DioException && !_shouldRetryDioError(error)) {
          rethrow;
        }
        lastError = error;
      }

      if (attempt == maxAttempts) {
        break;
      }

      final baseBackoff = initialBackoffMs * pow(2, attempt - 1).toInt();
      final jitter = Random().nextInt(220);
      await Future<void>.delayed(Duration(milliseconds: baseBackoff + jitter));
    }

    throw Exception('Request failed: $lastError');
  }

  bool _shouldRetryStatusCode(int? statusCode) {
    if (statusCode == null) {
      return true;
    }
    if (statusCode == 408 || statusCode == 425 || statusCode == 429) {
      return true;
    }
    return statusCode >= 500;
  }

  bool _shouldRetryDioError(DioException error) {
    switch (error.type) {
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.sendTimeout:
      case DioExceptionType.receiveTimeout:
      case DioExceptionType.connectionError:
      case DioExceptionType.unknown:
        return true;
      case DioExceptionType.badResponse:
        return _shouldRetryStatusCode(error.response?.statusCode);
      case DioExceptionType.badCertificate:
      case DioExceptionType.cancel:
        return false;
    }
  }
}
