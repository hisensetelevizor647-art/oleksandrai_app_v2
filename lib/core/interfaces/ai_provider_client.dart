import 'package:dio/dio.dart';

import '../models/ai_model_profile.dart';

abstract interface class CancellableAiRequest {
  Future<String> start();
  void cancel();
  void onChunk(String chunk);
  void onDone(String fullText);
}

abstract interface class AiProviderClient {
  Future<String> sendChat({
    required List<Map<String, String>> history,
    required String prompt,
    required AiModelProfile profile,
    String ultraPowerLevel = 'ultra',
    String? systemPrompt,
    String? imageBase64,
    CancelToken? cancelToken,
    void Function(String chunk)? onChunk,
  });

  Future<String> generateImage({
    required String prompt,
    String imageModel = 'fast',
    String aspectRatio = '1:1',
    String? style,
    AiModelProfile? profile,
  });

  Future<List<Map<String, dynamic>>> search({
    required String query,
    required String engine,
    String mode = 'web',
  });

  Future<String> translate({
    required String text,
    required String from,
    required String to,
  });

  Future<String> translateWithImages({
    required String text,
    required String from,
    required String to,
    List<({String base64Data, String mimeType})> images = const [],
  });

  Future<String> generateVideo({
    required String prompt,
    required String provider,
  });
}
