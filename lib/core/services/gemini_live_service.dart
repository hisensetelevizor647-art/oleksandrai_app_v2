import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';

enum GeminiLiveConnectionState {
  disconnected,
  connecting,
  listening,
  thinking,
  speaking,
  error,
}

enum GeminiLiveEventType {
  setupComplete,
  audio,
  text,
  inputTranscription,
  outputTranscription,
  interrupted,
  turnComplete,
  error,
  closed,
}

class GeminiLiveEvent {
  const GeminiLiveEvent({
    required this.type,
    this.data = '',
    this.finished = false,
  });

  final GeminiLiveEventType type;
  final String data;
  final bool finished;
}

class NativeLiveAudioBridge {
  static const MethodChannel _method = MethodChannel(
    'ai.oleksandrai.app/live_audio',
  );
  static const EventChannel _micEvents = EventChannel(
    'ai.oleksandrai.app/live_audio_mic',
  );

  Stream<({String pcmBase64, double level})> micStream() {
    return _micEvents.receiveBroadcastStream().map((event) {
      if (event is Map) {
        final pcm = (event['pcm'] ?? '').toString();
        final rawLevel = event['level'];
        final level = rawLevel is num ? rawLevel.toDouble().clamp(0.0, 1.0) : 0.0;
        return (pcmBase64: pcm, level: level);
      }
      return (pcmBase64: '', level: 0.0);
    }).where((chunk) => chunk.pcmBase64.isNotEmpty);
  }

  Future<bool> startMic() async {
    try {
      final ok = await _method.invokeMethod<bool>('startMic');
      return ok ?? false;
    } catch (_) {
      return false;
    }
  }

  Future<void> stopMic() async {
    try {
      await _method.invokeMethod<void>('stopMic');
    } catch (_) {}
  }

  Future<double> playPcm(String base64Pcm) async {
    if (base64Pcm.isEmpty) return 0.0;
    try {
      final level = await _method.invokeMethod<num>(
        'playPcm',
        {'pcm': base64Pcm},
      );
      return (level ?? 0.0).toDouble().clamp(0.0, 1.0);
    } catch (_) {
      return 0.0;
    }
  }

  Future<void> stopPlayback() async {
    try {
      await _method.invokeMethod<void>('stopPlayback');
    } catch (_) {}
  }
}

class GeminiLiveService {
  GeminiLiveService();

  static const List<String> availableVoices = <String>[
    'Puck',
    'Kore',
    'Charon',
    'Fenrir',
    'Aoede',
  ];

  static const List<String> _candidateModels = <String>[
    'models/gemini-2.5-flash-native-audio-latest',
    'models/gemini-2.5-flash-native-audio-preview-12-2025',
    'models/gemini-3.1-flash-live-preview',
  ];

  static const List<String> _candidateApiVersions = <String>[
    'v1beta',
    'v1alpha',
  ];

  WebSocket? _socket;
  StreamSubscription<dynamic>? _socketSub;
  final StreamController<GeminiLiveEvent> _eventController =
      StreamController<GeminiLiveEvent>.broadcast();

  bool _isConnected = false;
  bool _setupComplete = false;
  bool _disposed = false;
  Completer<bool>? _setupCompleter;

  Stream<GeminiLiveEvent> get events => _eventController.stream;
  bool get isConnected => _isConnected && _setupComplete;

  Future<bool> connect({
    required String apiKey,
    String voiceName = 'Puck',
    String systemInstruction = '',
  }) async {
    final cleanKey = apiKey.trim();
    if (cleanKey.isEmpty) {
      _emit(
        const GeminiLiveEvent(
          type: GeminiLiveEventType.error,
          data: 'API key is missing',
        ),
      );
      return false;
    }

    await disconnect();

    for (final version in _candidateApiVersions) {
      for (final modelUri in _candidateModels) {
        if (_disposed) return false;
        final ok = await _tryConnect(
          apiKey: cleanKey,
          apiVersion: version,
          modelUri: modelUri,
          voiceName: availableVoices.contains(voiceName) ? voiceName : 'Puck',
          systemInstruction: systemInstruction,
        );
        if (ok) {
          return true;
        }
      }
    }

    return false;
  }

  Future<bool> _tryConnect({
    required String apiKey,
    required String apiVersion,
    required String modelUri,
    required String voiceName,
    required String systemInstruction,
  }) async {
    await _closeSocketOnly();
    final url =
        'wss://generativelanguage.googleapis.com/ws/google.ai.generativelanguage.$apiVersion.GenerativeService.BidiGenerateContent?key=$apiKey';

    try {
      final ws = await WebSocket.connect(url).timeout(
        const Duration(seconds: 6),
      );
      if (_disposed) {
        await ws.close();
        return false;
      }

      _socket = ws;
      _isConnected = true;
      _setupComplete = false;
      _setupCompleter = Completer<bool>();

      _socketSub = ws.listen(
        _handleRawMessage,
        onError: (Object error) {
          _isConnected = false;
          _setupComplete = false;
          _completeSetup(false);
          _emit(
            GeminiLiveEvent(
              type: GeminiLiveEventType.error,
              data: _sanitizeError(error.toString()),
            ),
          );
        },
        onDone: () {
          _isConnected = false;
          _setupComplete = false;
          _completeSetup(false);
          _emit(const GeminiLiveEvent(type: GeminiLiveEventType.closed));
        },
        cancelOnError: true,
      );

      final setupMessage = <String, dynamic>{
        'setup': <String, dynamic>{
          'model': modelUri,
          'generationConfig': <String, dynamic>{
            'responseModalities': <String>['AUDIO'],
            'speechConfig': <String, dynamic>{
              'voiceConfig': <String, dynamic>{
                'prebuiltVoiceConfig': <String, dynamic>{
                  'voiceName': voiceName,
                },
              },
            },
          },
          'systemInstruction': <String, dynamic>{
            'parts': <Map<String, dynamic>>[
              <String, dynamic>{
                'text': '${systemInstruction.trim().isNotEmpty ? systemInstruction.trim() : "You are OleksandrAi in real-time voice mode. Keep answers concise, natural, warm, and conversational."}\n\n'
                    'Pronunciation rules (ALWAYS follow when speaking):\n'
                    '- Pronounce "OleksandrAi" naturally as "Олександр Ей Ай" (in Ukrainian/Slovak) or "Oleksandr A-I" (in English) — never spell it letter-by-letter.\n'
                    '- Pronounce "Oleksandrtest" smoothly as "Олександр тест" (Ukrainian) / "Oleksandr test" (English/Slovak).\n'
                    '- Read "PromptBar", "Fast Research", "Deep Research", "Photo Studio", "Learn Mode", "Work", "Connectors", "Translator", and "Cloud Firestore" naturally as fluent spoken words.',
              },
            ],
          },
          'inputAudioTranscription': <String, dynamic>{},
          'outputAudioTranscription': <String, dynamic>{},
        },
      };

      _sendJson(setupMessage);

      final setupOk = await _setupCompleter!.future.timeout(
        const Duration(seconds: 6),
        onTimeout: () => false,
      );
      if (!setupOk) {
        await _closeSocketOnly();
        return false;
      }
      return true;
    } catch (error) {
      await _closeSocketOnly();
      return false;
    }
  }

  void _completeSetup(bool value) {
    final c = _setupCompleter;
    if (c != null && !c.isCompleted) {
      c.complete(value);
    }
  }

  void _handleRawMessage(dynamic raw) {
    try {
      String text;
      if (raw is String) {
        text = raw;
      } else if (raw is List<int>) {
        text = utf8.decode(raw, allowMalformed: true);
      } else {
        return;
      }
      final decoded = jsonDecode(text);
      if (decoded is! Map<String, dynamic>) {
        return;
      }

      if (decoded.containsKey('setupComplete')) {
        _setupComplete = true;
        _completeSetup(true);
        _emit(const GeminiLiveEvent(type: GeminiLiveEventType.setupComplete));
        return;
      }

      final serverContent = decoded['serverContent'];
      if (serverContent is! Map<String, dynamic>) {
        return;
      }

      final modelTurn = serverContent['modelTurn'];
      if (modelTurn is Map<String, dynamic>) {
        final parts = modelTurn['parts'];
        if (parts is List) {
          for (final part in parts) {
            if (part is! Map<String, dynamic>) continue;
            if (part['thought'] == true) continue;
            final inlineData = part['inlineData'];
            if (inlineData is Map<String, dynamic>) {
              final data = (inlineData['data'] ?? '').toString();
              if (data.isNotEmpty) {
                _emit(
                  GeminiLiveEvent(
                    type: GeminiLiveEventType.audio,
                    data: data,
                  ),
                );
              }
            } else if (part['text'] is String) {
              final t = part['text'] as String;
              if (t.isNotEmpty) {
                _emit(
                  GeminiLiveEvent(
                    type: GeminiLiveEventType.text,
                    data: t,
                  ),
                );
              }
            }
          }
        }
      }

      final inputTx = serverContent['inputTranscription'];
      if (inputTx is Map<String, dynamic>) {
        final t = (inputTx['text'] ?? '').toString();
        final finished = inputTx['finished'] == true;
        if (t.isNotEmpty || finished) {
          _emit(
            GeminiLiveEvent(
              type: GeminiLiveEventType.inputTranscription,
              data: t,
              finished: finished,
            ),
          );
        }
      }

      final outputTx = serverContent['outputTranscription'];
      if (outputTx is Map<String, dynamic>) {
        final t = (outputTx['text'] ?? '').toString();
        final finished = outputTx['finished'] == true;
        if (t.isNotEmpty || finished) {
          _emit(
            GeminiLiveEvent(
              type: GeminiLiveEventType.outputTranscription,
              data: t,
              finished: finished,
            ),
          );
        }
      }

      if (serverContent['interrupted'] == true) {
        _emit(const GeminiLiveEvent(type: GeminiLiveEventType.interrupted));
      }

      if (serverContent['turnComplete'] == true) {
        _emit(
          const GeminiLiveEvent(
            type: GeminiLiveEventType.turnComplete,
            finished: true,
          ),
        );
      }
    } catch (error) {
      _emit(
        GeminiLiveEvent(
          type: GeminiLiveEventType.error,
          data: _sanitizeError(error.toString()),
        ),
      );
    }
  }

  void sendAudioPcm(String base64Pcm) {
    if (!isConnected || base64Pcm.isEmpty) return;
    _sendJson(<String, dynamic>{
      'realtimeInput': <String, dynamic>{
        'audio': <String, dynamic>{
          'mimeType': 'audio/pcm;rate=16000',
          'data': base64Pcm,
        },
      },
    });
  }

  void sendText(String text) {
    final trimmed = text.trim();
    if (!isConnected || trimmed.isEmpty) return;
    _sendJson(<String, dynamic>{
      'realtimeInput': <String, dynamic>{
        'text': trimmed,
      },
    });
  }

  void sendImage(String base64Image, {String mimeType = 'image/jpeg'}) {
    if (!isConnected || base64Image.isEmpty) return;
    _sendJson(<String, dynamic>{
      'realtimeInput': <String, dynamic>{
        'video': <String, dynamic>{
          'mimeType': mimeType,
          'data': base64Image,
        },
      },
    });
  }

  void _sendJson(Map<String, dynamic> payload) {
    final ws = _socket;
    if (ws == null || ws.readyState != WebSocket.open) return;
    try {
      ws.add(jsonEncode(payload));
    } catch (_) {}
  }

  void _emit(GeminiLiveEvent event) {
    if (!_disposed && !_eventController.isClosed) {
      _eventController.add(event);
    }
  }

  String _sanitizeError(String raw) {
    return raw.replaceAll(
      RegExp(r'gemini[-_\s]?helium', caseSensitive: false),
      '4.0 ultra',
    );
  }

  Future<void> _closeSocketOnly() async {
    _isConnected = false;
    _setupComplete = false;
    _completeSetup(false);
    final sub = _socketSub;
    _socketSub = null;
    await sub?.cancel();
    final ws = _socket;
    _socket = null;
    if (ws != null) {
      try {
        await ws.close();
      } catch (_) {}
    }
  }

  Future<void> disconnect() async {
    await _closeSocketOnly();
  }

  Future<void> dispose() async {
    _disposed = true;
    await _closeSocketOnly();
    await _eventController.close();
  }
}
