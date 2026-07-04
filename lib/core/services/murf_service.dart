import 'dart:convert';
import 'dart:io';
// import 'dart:typed_data'; // not required: return raw List<int> to avoid typed_data issues on some analyzers

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import '../constants/api_defaults.dart';

class MurfService {
  final Dio _dio;
  String? _customApiKey;

  MurfService({Dio? dio}) : _dio = dio ?? Dio(BaseOptions(
    connectTimeout: const Duration(seconds: 30),
    receiveTimeout: const Duration(seconds: 30),
  ));

  void setCustomApiKey(String key) {
    _customApiKey = key;
  }

  String get _apiKey {
    return _customApiKey ?? ApiDefaults.keys['murf'] ?? '';
  }

  /// Generate speech from text using Murf.ai streaming API
  Future<List<int>> generateSpeech({
    required String text,
    String voiceId = 'en-US-natalie',
    String model = 'falcon-2',
    String locale = 'en-US',
    String format = 'MP3',
    int sampleRate = 24000,
    int? pitch,
    int? rate,
    String? style,
  }) async {
    try {
      final response = await _dio.post(
        ApiDefaults.endpoints['murfSpeech']!,
        options: Options(
          headers: {
            'api-key': _apiKey,
            'Content-Type': 'application/json',
          },
          responseType: ResponseType.bytes,
        ),
        data: {
          'text': text,
          'voiceId': voiceId,
          'model': model,
          'locale': locale,
          'format': format,
          'sampleRate': sampleRate,
          if (pitch != null) 'pitch': pitch,
          if (rate != null) 'rate': rate,
          if (style != null) 'style': style,
        },
      );

      if (response.data is List<int>) {
        return response.data as List<int>;
      } else if (response.data is List<dynamic>) {
        return (response.data as List<dynamic>).cast<int>().toList();
      } else {
        throw Exception('Unexpected response format');
      }
    } on DioException catch (e) {
      debugPrint('Murf.ai API error: ${e.message}');
      if (e.response != null) {
        debugPrint('Response data: ${e.response?.data}');
      }
      rethrow;
    }
  }

  /// Get available voices from Murf.ai
  Future<List<MurfVoice>> getVoices() async {
    try {
      final response = await _dio.get(
        ApiDefaults.endpoints['murfVoices']!,
        options: Options(
          headers: {
            'api-key': _apiKey,
          },
        ),
      );

      if (response.statusCode == 200) {
        final data = response.data;
        if (data is Map<String, dynamic>) {
          final voices = data['voices'] as List<dynamic>?;
          if (voices != null) {
            return voices
                .whereType<Map<String, dynamic>>()
                .map((json) => MurfVoice.fromJson(json))
                .toList();
          }
        }
      }
      return [];
    } on DioException catch (e) {
      debugPrint('Failed to fetch voices: ${e.message}');
      rethrow;
    }
  }

  /// Get voices filtered by language
  Future<List<MurfVoice>> getVoicesByLanguage(String languageCode) async {
    final allVoices = await getVoices();
    return allVoices
        .where((voice) => voice.language.toLowerCase().startsWith(languageCode.toLowerCase()))
        .toList();
  }
}

class MurfVoice {
  final String id;
  final String name;
  final String language;
  final String gender;
  final List<String>? styles;
  final bool? multilingual;

  MurfVoice({
    required this.id,
    required this.name,
    required this.language,
    required this.gender,
    this.styles,
    this.multilingual,
  });

  factory MurfVoice.fromJson(Map<String, dynamic> json) {
    return MurfVoice(
      id: json['voiceId'] ?? json['id'] ?? '',
      name: json['displayName'] ?? json['name'] ?? '',
      language: json['language'] ?? json['locale'] ?? '',
      gender: json['gender'] ?? 'unknown',
      styles: json['styles'] != null 
          ? (json['styles'] as List<dynamic>).cast<String>() 
          : null,
      multilingual: json['multilingual'],
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'voiceId': id,
      'displayName': name,
      'language': language,
      'gender': gender,
      'styles': styles,
      'multilingual': multilingual,
    };
  }

  @override
  String toString() {
    return 'MurfVoice(id: $id, name: $name, language: $language, gender: $gender)';
  }
}