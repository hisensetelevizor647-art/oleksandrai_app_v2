import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:speech_to_text/speech_to_text.dart';

import '../../../core/constants/api_defaults.dart';
import '../../../core/constants/web_storage_keys.dart';
import '../../../core/enums/app_mode.dart';
import '../../../core/models/ai_model_profile.dart';
import '../../../core/prompts/company_prompts.dart';
import '../../../core/services/gemini_live_service.dart';
import '../../../shared/providers/app_bootstrap_provider.dart';
import '../../../shared/widgets/oa_icons.dart';

enum _OrbState {
  connecting,
  listening,
  thinking,
  speaking,
  muted,
}

class VoiceScreen extends ConsumerStatefulWidget {
  const VoiceScreen({super.key, this.halfScreen = false});

  /// When true, renders as a compact ~50%-height floating bottom sheet overlay.
  final bool halfScreen;

  @override
  ConsumerState<VoiceScreen> createState() => _VoiceScreenState();
}

class _VoiceScreenState extends ConsumerState<VoiceScreen>
    with SingleTickerProviderStateMixin {
  final GeminiLiveService _liveService = GeminiLiveService();
  final NativeLiveAudioBridge _audioBridge = NativeLiveAudioBridge();
  final SpeechToText _speech = SpeechToText();
  final FlutterTts _tts = FlutterTts();
  final TextEditingController _textController = TextEditingController();
  final ImagePicker _imagePicker = ImagePicker();

  late final AnimationController _orbController;

  StreamSubscription<GeminiLiveEvent>? _liveSub;
  StreamSubscription<({String pcmBase64, double level})>? _micSub;
  Timer? _aiDecayTimer;
  Timer? _fallbackWaveTimer;

  _OrbState _orbState = _OrbState.connecting;
  bool _usingLiveWs = false;
  bool _muted = false;
  bool _subtitlesEnabled = true;
  bool _voiceInterruptEnabled = true;
  bool _showTextPanel = false;
  bool _connecting = true;
  bool _fallbackBusy = false;
  bool _fallbackListening = false;
  bool _ttsSpeaking = false;
  bool _micStarting = false;
  int _bargeInStreak = 0;
  String _selectedVoice = 'Puck';

  String _liveUserSubtitle = '';
  String _liveAiSubtitle = '';
  final List<({bool isUser, String text})> _sessionLog = [];

  double _micLevel = 0.0;
  double _aiAudioLevel = 0.0;
  double _dragYaw = 0.0;
  double _dragPitch = 0.0;

  String? _cameraImageBase64;
  String? _screenshotImageBase64;
  bool _screenshotCapturing = false;

  String _t(String uk, String en, String sk) {
    final lang = ref.read(appLanguageProvider);
    return switch (lang) {
      'uk' => uk,
      'sk' => sk,
      _ => en,
    };
  }

  @override
  void initState() {
    super.initState();
    _orbController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 12),
    )..repeat();

    _configureTts();
    _listenLiveEvents();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _startSession();
    });
  }

  void _configureTts() {
    _tts.setSpeechRate(0.48);
    _tts.setPitch(1.0);
    _tts.setStartHandler(() {
      if (!mounted) return;
      setState(() {
        _ttsSpeaking = true;
        _orbState = _OrbState.speaking;
      });
      _startFallbackWave();
    });
    _tts.setCompletionHandler(() {
      _stopFallbackWave();
      if (!mounted) return;
      setState(() {
        _ttsSpeaking = false;
        _aiAudioLevel = 0.0;
        _orbState = _muted ? _OrbState.muted : _OrbState.listening;
      });
    });
    _tts.setCancelHandler(() {
      _stopFallbackWave();
      if (!mounted) return;
      setState(() {
        _ttsSpeaking = false;
        _aiAudioLevel = 0.0;
      });
    });
    _tts.setErrorHandler((_) {
      _stopFallbackWave();
      if (!mounted) return;
      setState(() {
        _ttsSpeaking = false;
        _aiAudioLevel = 0.0;
      });
    });
  }

  void _startFallbackWave() {
    _fallbackWaveTimer?.cancel();
    var tick = 0;
    _fallbackWaveTimer = Timer.periodic(const Duration(milliseconds: 65), (_) {
      if (!mounted || !_ttsSpeaking) return;
      tick++;
      final wave = 0.35 + 0.35 * math.sin(tick * 0.45).abs() +
          0.18 * math.cos(tick * 0.91).abs();
      setState(() {
        _aiAudioLevel = wave.clamp(0.0, 1.0);
      });
    });
  }

  void _stopFallbackWave() {
    _fallbackWaveTimer?.cancel();
    _fallbackWaveTimer = null;
  }

  void _listenLiveEvents() {
    _liveSub = _liveService.events.listen((event) async {
      if (!mounted) return;
      switch (event.type) {
        case GeminiLiveEventType.setupComplete:
          setState(() {
            _usingLiveWs = true;
            _connecting = false;
            _orbState = _muted ? _OrbState.muted : _OrbState.listening;
          });
          // Mic is started once from _startSession after connect() resolves
          // to avoid double concurrent EventChannel subscriptions.
          break;
        case GeminiLiveEventType.audio:
          if (_muted) return;
          final level = await _audioBridge.playPcm(event.data);
          if (!mounted) return;
          setState(() {
            _orbState = _OrbState.speaking;
            _aiAudioLevel = math.max(level, 0.24);
          });
          _scheduleAiLevelDecay();
          break;
        case GeminiLiveEventType.inputTranscription:
          if (event.data.trim().isNotEmpty) {
            setState(() {
              _liveUserSubtitle = event.finished
                  ? event.data.trim()
                  : '$_liveUserSubtitle${event.data}'.trimLeft();
            });
          }
          if (event.finished && _liveUserSubtitle.trim().isNotEmpty) {
            final finalUser = _liveUserSubtitle.trim();
            setState(() {
              _sessionLog.add((isUser: true, text: finalUser));
              _liveAiSubtitle = '';
              _orbState = _OrbState.thinking;
            });
          }
          break;
        case GeminiLiveEventType.outputTranscription:
        case GeminiLiveEventType.text:
          if (event.data.isNotEmpty) {
            setState(() {
              _liveAiSubtitle = '$_liveAiSubtitle${event.data}'.trimLeft();
              if (_orbState != _OrbState.speaking) {
                _orbState = _OrbState.speaking;
              }
            });
          }
          if (event.finished && _liveAiSubtitle.trim().isNotEmpty) {
            final finalAi = _liveAiSubtitle.trim();
            setState(() {
              _sessionLog.add((isUser: false, text: finalAi));
            });
          }
          break;
        case GeminiLiveEventType.interrupted:
          if (!_voiceInterruptEnabled) return;
          await _audioBridge.stopPlayback();
          if (!mounted) return;
          setState(() {
            _aiAudioLevel = 0.0;
            _bargeInStreak = 0;
            _orbState = _muted ? _OrbState.muted : _OrbState.listening;
          });
          break;
        case GeminiLiveEventType.turnComplete:
          if (_liveAiSubtitle.trim().isNotEmpty) {
            final last = _sessionLog.isNotEmpty ? _sessionLog.last : null;
            if (last == null ||
                last.isUser ||
                last.text != _liveAiSubtitle.trim()) {
              _sessionLog.add((isUser: false, text: _liveAiSubtitle.trim()));
            }
          }
          if (!mounted) return;
          setState(() {
            _aiAudioLevel = 0.0;
            _liveUserSubtitle = '';
            _orbState = _muted ? _OrbState.muted : _OrbState.listening;
          });
          break;
        case GeminiLiveEventType.error:
        case GeminiLiveEventType.closed:
          if (_usingLiveWs) {
            setState(() {
              _usingLiveWs = false;
              _aiAudioLevel = 0.0;
              if (!_connecting) {
                _orbState = _muted ? _OrbState.muted : _OrbState.listening;
              }
            });
            await _stopNativeMic();
          }
          break;
      }
    });
  }

  void _scheduleAiLevelDecay() {
    _aiDecayTimer?.cancel();
    _aiDecayTimer = Timer(const Duration(milliseconds: 240), () {
      if (!mounted) return;
      setState(() {
        _aiAudioLevel *= 0.45;
        if (_aiAudioLevel < 0.05) {
          _aiAudioLevel = 0.0;
          if (_orbState == _OrbState.speaking) {
            _orbState = _muted ? _OrbState.muted : _OrbState.listening;
          }
        }
      });
    });
  }

  Future<void> _startSession() async {
    setState(() {
      _connecting = true;
      _orbState = _OrbState.connecting;
    });

    final micPerm = await Permission.microphone.request();
    String geminiKey = '';
    try {
      final cached = ref.read(apiSettingsProvider).value;
      final apiSettings = cached ?? await ref.read(apiSettingsProvider.future);
      geminiKey = (apiSettings?.keys['gemini'] ?? '').trim();
    } catch (_) {
      geminiKey = '';
    }
    if (geminiKey.isEmpty) {
      geminiKey = (ApiDefaults.keys['gemini'] ?? '').trim();
    }
    final customInstruction = await ref
        .read(appStorageProvider)
        .getString(WebStorageKeys.customSystemPrompt);
    final systemPrompt = CompanyPrompts.compose(
      basePrompt:
          'You are OleksandrAi in real-time voice mode. Reply concisely, naturally, and warmly in the user language.',
      userInstruction: customInstruction,
    );

    bool connected = false;
    if (geminiKey.isNotEmpty) {
      connected = await _liveService.connect(
        apiKey: geminiKey,
        voiceName: _selectedVoice,
        systemInstruction: systemPrompt,
      );
    }

    if (!mounted) return;

    if (connected) {
      setState(() {
        _usingLiveWs = true;
        _connecting = false;
        _muted = !micPerm.isGranted;
        _orbState = _muted ? _OrbState.muted : _OrbState.listening;
      });
      if (!_muted) {
        await _startNativeMic();
      }
    } else {
      // Automatic fallback to 4.0 ultra + STT/TTS
      setState(() {
        _usingLiveWs = false;
        _connecting = false;
        _orbState = _muted ? _OrbState.muted : _OrbState.listening;
      });
      if (micPerm.isGranted && !_muted) {
        unawaited(_startFallbackStt());
      }
    }
  }

  Future<void> _startNativeMic() async {
    if (_micStarting || _muted) return;
    _micStarting = true;
    try {
      await _micSub?.cancel();
      _micSub = null;
      // Subscribe to EventChannel FIRST so Android registers liveAudioMicSink
      // before startMic() begins pushing PCM frames.
      _micSub = _audioBridge.micStream().listen((chunk) {
        if (_muted || !mounted) return;
        _liveService.sendAudioPcm(chunk.pcmBase64);
        final smooth = _micLevel * 0.45 + chunk.level * 0.55;
        if (_orbState == _OrbState.speaking && _voiceInterruptEnabled) {
          if (chunk.level > 0.22) {
            _bargeInStreak++;
            if (_bargeInStreak >= 2) {
              _bargeInStreak = 0;
              unawaited(_interruptSpeech());
            }
          } else {
            _bargeInStreak = 0;
          }
        } else {
          _bargeInStreak = 0;
        }
        if ((smooth - _micLevel).abs() > 0.015) {
          setState(() => _micLevel = smooth);
        }
      });
      await Future<void>.delayed(const Duration(milliseconds: 40));
      if (_muted || !mounted) {
        await _micSub?.cancel();
        _micSub = null;
        return;
      }
      final started = await _audioBridge.startMic();
      if (!started && mounted) {
        await _micSub?.cancel();
        _micSub = null;
      }
    } finally {
      _micStarting = false;
    }
  }

  Future<void> _stopNativeMic() async {
    await _micSub?.cancel();
    _micSub = null;
    await _audioBridge.stopMic();
    if (mounted) {
      setState(() => _micLevel = 0.0);
    }
  }

  Future<void> _startFallbackStt() async {
    if (_muted || _fallbackBusy || _ttsSpeaking || _fallbackListening) return;
    final available = await _speech.initialize(
      onStatus: (status) {
        if (!mounted) return;
        if (status == 'done' || status == 'notListening') {
          setState(() {
            _fallbackListening = false;
            _micLevel = 0.0;
          });
        }
      },
      onError: (_) {
        if (!mounted) return;
        setState(() {
          _fallbackListening = false;
          _micLevel = 0.0;
        });
      },
    );
    if (!available || !mounted) return;

    final lang = ref.read(appLanguageProvider);
    final locale = switch (lang) {
      'uk' => 'uk_UA',
      'sk' => 'sk_SK',
      _ => 'en_US',
    };

    setState(() {
      _fallbackListening = true;
      _orbState = _OrbState.listening;
    });

    await _speech.listen(
      localeId: locale,
      listenOptions: ListenOptionsHelper.dictation(),
      onSoundLevelChange: (db) {
        if (!mounted) return;
        final normalized = ((db + 2.0) / 12.0).clamp(0.0, 1.0);
        setState(() => _micLevel = normalized);
      },
      onResult: (result) {
        if (!mounted) return;
        final words = result.recognizedWords.trim();
        setState(() => _liveUserSubtitle = words);
        if (result.finalResult && words.isNotEmpty) {
          unawaited(_sendFallbackPrompt(words));
        }
      },
    );
  }

  String _normalizeForSpeech(String raw, String lang) {
    var out = raw;
    if (lang == 'uk') {
      out = out.replaceAll(
        RegExp(r'OleksandrAi', caseSensitive: false),
        'Олександр Ей Ай',
      );
      out = out.replaceAll(
        RegExp(r'Oleksandrtest', caseSensitive: false),
        'Олександр тест',
      );
    } else if (lang == 'sk') {
      out = out.replaceAll(
        RegExp(r'OleksandrAi', caseSensitive: false),
        'Oleksandr Ej Aj',
      );
      out = out.replaceAll(
        RegExp(r'Oleksandrtest', caseSensitive: false),
        'Oleksandr test',
      );
    } else {
      out = out.replaceAll(
        RegExp(r'OleksandrAi', caseSensitive: false),
        'Oleksandr A I',
      );
      out = out.replaceAll(
        RegExp(r'Oleksandrtest', caseSensitive: false),
        'Oleksandr test',
      );
    }
    return out;
  }

  Future<void> _sendFallbackPrompt(String text) async {
    final trimmed = text.trim();
    if (trimmed.isEmpty || _fallbackBusy) return;
    await _speech.stop();
    await _tts.stop();

    setState(() {
      _fallbackListening = false;
      _fallbackBusy = true;
      _micLevel = 0.0;
      _orbState = _OrbState.thinking;
      _liveUserSubtitle = trimmed;
      _liveAiSubtitle = '';
      _sessionLog.add((isUser: true, text: trimmed));
    });

    try {
      final profile = AiModelProfile.byId(
        'ultra-4',
        profiles: ref.read(modelProfilesProvider),
      );
      final custom = await ref
          .read(appStorageProvider)
          .getString(WebStorageKeys.customSystemPrompt);
      final imagePayload = _screenshotImageBase64 ?? _cameraImageBase64;
      final reply = await ref.read(aiProviderClientProvider).sendChat(
            history: _sessionLog
                .take(_sessionLog.length - 1)
                .map((e) => {
                      'role': e.isUser ? 'user' : 'assistant',
                      'content': e.text,
                    })
                .toList(growable: false),
            prompt: trimmed,
            profile: profile,
            ultraPowerLevel: ref.read(selectedUltraPowerProvider),
            imageBase64: imagePayload,
            systemPrompt: CompanyPrompts.compose(
              basePrompt:
                  'Keep responses concise, natural, and conversational in voice mode.',
              userInstruction: custom,
            ),
          );
      if (!mounted) return;
      setState(() {
        _liveAiSubtitle = reply;
        _sessionLog.add((isUser: false, text: reply));
        _fallbackBusy = false;
      });

      final lang = ref.read(appLanguageProvider);
      await _tts.setLanguage(switch (lang) {
        'uk' => 'uk-UA',
        'sk' => 'sk-SK',
        _ => 'en-US',
      });
      if (!_muted) {
        await _tts.speak(_normalizeForSpeech(reply, lang));
      } else {
        setState(() => _orbState = _OrbState.muted);
      }
    } catch (error) {
      if (!mounted) return;
      final msg = error.toString().replaceAll(
            RegExp(r'gemini[-_\s]?helium', caseSensitive: false),
            '4.0 ultra',
          );
      setState(() {
        _fallbackBusy = false;
        _liveAiSubtitle = msg;
        _sessionLog.add((isUser: false, text: msg));
        _orbState = _muted ? _OrbState.muted : _OrbState.listening;
      });
    }
  }

  Future<void> _sendTextMessage() async {
    final text = _textController.text.trim();
    if (text.isEmpty) return;
    _textController.clear();
    FocusScope.of(context).unfocus();

    if (_usingLiveWs && _liveService.isConnected) {
      await _audioBridge.stopPlayback();
      setState(() {
        _liveUserSubtitle = text;
        _liveAiSubtitle = '';
        _sessionLog.add((isUser: true, text: text));
        _orbState = _OrbState.thinking;
      });
      _liveService.sendText(text);
    } else {
      await _sendFallbackPrompt(text);
    }
  }

  Future<void> _toggleMute() async {
    final next = !_muted;
    setState(() {
      _muted = next;
      _orbState = next ? _OrbState.muted : _OrbState.listening;
      if (next) {
        _micLevel = 0.0;
        _aiAudioLevel = 0.0;
      }
    });
    if (next) {
      await _stopNativeMic();
      await _audioBridge.stopPlayback();
      await _speech.stop();
      await _tts.stop();
    } else {
      if (_usingLiveWs && _liveService.isConnected) {
        await _startNativeMic();
      } else {
        await _startFallbackStt();
      }
    }
  }

  Future<void> _interruptSpeech() async {
    await _audioBridge.stopPlayback();
    await _tts.stop();
    _stopFallbackWave();
    if (!mounted) return;
    setState(() {
      _aiAudioLevel = 0.0;
      _ttsSpeaking = false;
      _orbState = _muted ? _OrbState.muted : _OrbState.listening;
    });
  }

  Future<void> _pickVoice() async {
    final chosen = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  _t('Голос', 'Voice', 'Hlas'),
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
            ...GeminiLiveService.availableVoices.map(
              (voice) => ListTile(
                leading: OaIcons.icon(
                  OaIcons.voice,
                  size: 19,
                  color: Theme.of(ctx).colorScheme.onSurface,
                ),
                title: Text(voice),
                trailing: voice == _selectedVoice
                    ? OaIcons.icon(
                        OaIcons.check,
                        size: 18,
                        color: Theme.of(ctx).colorScheme.primary,
                      )
                    : null,
                onTap: () => Navigator.of(ctx).pop(voice),
              ),
            ),
          ],
        ),
      ),
    );
    if (chosen != null && chosen != _selectedVoice) {
      setState(() => _selectedVoice = chosen);
      if (_usingLiveWs) {
        await _startSession();
      }
    }
  }

  Future<void> _openAttachMenu() async {
    final action = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: OaIcons.icon(
                OaIcons.camera,
                size: 20,
                color: Theme.of(ctx).colorScheme.onSurface,
              ),
              title: Text(_t('Камера', 'Camera', 'Kamera')),
              onTap: () => Navigator.of(ctx).pop('camera'),
            ),
            ListTile(
              leading: OaIcons.icon(
                OaIcons.files,
                size: 20,
                color: Theme.of(ctx).colorScheme.onSurface,
              ),
              title: Text(_t('Знімок екрана', 'Screen capture', 'Snímka obrazovky')),
              onTap: () => Navigator.of(ctx).pop('screenshot'),
            ),
          ],
        ),
      ),
    );
    if (action == 'camera') {
      final picked = await _imagePicker.pickImage(
        source: ImageSource.camera,
        imageQuality: 80,
        maxWidth: 1280,
      );
      if (picked != null) {
        final bytes = await picked.readAsBytes();
        final b64 = base64Encode(bytes);
        if (!mounted) return;
        setState(() => _cameraImageBase64 = b64);
        if (_usingLiveWs && _liveService.isConnected) {
          _liveService.sendImage(b64);
        }
      }
    } else if (action == 'screenshot') {
      await _captureScreenshot();
    }
  }

  Future<void> _captureScreenshot() async {
    if (_screenshotCapturing) return;
    setState(() => _screenshotCapturing = true);
    try {
      final capture = await ref
          .read(assistantIntegrationServiceProvider)
          .captureScreenshotFlow();
      final path = (capture?['path'] ?? '').toString();
      if (capture?['captured'] == true && path.isNotEmpty) {
        final file = File(path);
        if (await file.exists()) {
          final b64 = base64Encode(await file.readAsBytes());
          if (!mounted) return;
          setState(() => _screenshotImageBase64 = b64);
          if (_usingLiveWs && _liveService.isConnected) {
            _liveService.sendImage(b64);
          }
        }
      }
    } catch (_) {
    } finally {
      if (mounted) {
        setState(() => _screenshotCapturing = false);
      }
    }
  }

  void _openTranscriptSheet() {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: isDark ? const Color(0xFF111114) : Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.65,
        minChildSize: 0.35,
        maxChildSize: 0.92,
        builder: (ctx, scroll) => Column(
          children: [
            const SizedBox(height: 10),
            Container(
              width: 36,
              height: 4,
              decoration: BoxDecoration(
                color: isDark ? Colors.white24 : Colors.black26,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 12, 18, 8),
              child: Row(
                children: [
                  Text(
                    _t('Транскрипт', 'Transcript', 'Prepis'),
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const Spacer(),
                  IconButton(
                    icon: OaIcons.icon(
                      OaIcons.close,
                      size: 18,
                      color: Theme.of(ctx).colorScheme.onSurface,
                    ),
                    onPressed: () => Navigator.of(ctx).pop(),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            Expanded(
              child: _sessionLog.isEmpty
                  ? Center(
                      child: Text(
                        _t(
                          'Ще немає повідомлень',
                          'No messages yet',
                          'Zatiaľ žiadne správy',
                        ),
                        style: TextStyle(
                          color: Theme.of(ctx).colorScheme.onSurfaceVariant,
                        ),
                      ),
                    )
                  : ListView.separated(
                      controller: scroll,
                      padding: const EdgeInsets.all(16),
                      itemCount: _sessionLog.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 10),
                      itemBuilder: (ctx, i) {
                        final item = _sessionLog[i];
                        return Align(
                          alignment: item.isUser
                              ? Alignment.centerRight
                              : Alignment.centerLeft,
                          child: Container(
                            constraints: BoxConstraints(
                              maxWidth: MediaQuery.sizeOf(ctx).width * 0.78,
                            ),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 10,
                            ),
                            decoration: BoxDecoration(
                              color: item.isUser
                                  ? (isDark
                                      ? const Color(0xFF27272A)
                                      : const Color(0xFFF4F4F5))
                                  : Colors.transparent,
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(
                                color: isDark
                                    ? Colors.white12
                                    : Colors.black.withValues(alpha: 0.08),
                              ),
                            ),
                            child: Text(
                              item.text,
                              style: const TextStyle(fontSize: 15, height: 1.4),
                            ),
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }

  void _closeVoice() {
    unawaited(_stopNativeMic());
    unawaited(_audioBridge.stopPlayback());
    unawaited(_liveService.disconnect());
    unawaited(_speech.stop());
    unawaited(_tts.stop());
    if (Navigator.of(context).canPop()) {
      Navigator.of(context).pop();
    } else {
      context.go(AppMode.chat.route);
    }
  }

  @override
  void dispose() {
    _aiDecayTimer?.cancel();
    _stopFallbackWave();
    _orbController.dispose();
    unawaited(_micSub?.cancel());
    unawaited(_liveSub?.cancel());
    unawaited(_audioBridge.stopMic());
    unawaited(_audioBridge.stopPlayback());
    unawaited(_liveService.dispose());
    unawaited(_speech.stop());
    unawaited(_tts.stop());
    _textController.dispose();
    super.dispose();
  }

  String _statusLabel() {
    return switch (_orbState) {
      _OrbState.connecting => _t('Підключення...', 'Connecting...', 'Pripája sa...'),
      _OrbState.listening => _t('Слухаю', 'Listening', 'Počúvam'),
      _OrbState.thinking => _t('Думаю...', 'Thinking...', 'Premýšľam...'),
      _OrbState.speaking => _t('Говорю', 'Speaking', 'Hovorím'),
      _OrbState.muted => _t('Мікрофон вимк.', 'Muted', 'Stlmené'),
    };
  }

  Color _stateAccent(bool isDark) {
    return switch (_orbState) {
      _OrbState.connecting => isDark ? const Color(0xFFA1A1AA) : const Color(0xFF52525B),
      _OrbState.listening => const Color(0xFF2563EB),
      _OrbState.thinking => const Color(0xFFD97706),
      _OrbState.speaking => const Color(0xFF059669),
      _OrbState.muted => isDark ? const Color(0xFF71717A) : const Color(0xFF71717A),
    };
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final pageBg = isDark ? const Color(0xFF09090B) : Colors.white;
    final fg = isDark ? const Color(0xFFFAFAFA) : const Color(0xFF09090B);
    final fgMuted = isDark ? const Color(0xFFA1A1AA) : const Color(0xFF52525B);
    final cardBg = isDark ? const Color(0xFF141418) : const Color(0xFFF4F4F5);
    final border = isDark ? const Color(0xFF27272A) : const Color(0xFFE4E4E7);
    final disableAnimations = MediaQuery.of(context).disableAnimations;
    final accent = _stateAccent(isDark);

    final activePreview = _cameraImageBase64 ?? _screenshotImageBase64;
    final isAiActive = _orbState == _OrbState.speaking || _orbState == _OrbState.thinking;

    final voiceContent = SafeArea(
      top: !widget.halfScreen,
      child: Column(
        children: [
            // Clean Header
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
              child: Row(
                children: [
                  _VoiceHeaderBtn(
                    svg: OaIcons.close,
                    tooltip: _t('Закрити', 'Close', 'Zavrieť'),
                    color: fg,
                    bg: cardBg,
                    onTap: _closeVoice,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Center(
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 11,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: cardBg,
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(color: border),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              width: 7,
                              height: 7,
                              decoration: BoxDecoration(
                                color: accent,
                                shape: BoxShape.circle,
                              ),
                            ),
                            const SizedBox(width: 6),
                            Flexible(
                              child: Text(
                                _usingLiveWs
                                    ? _statusLabel()
                                    : '${_statusLabel()} · 4.0 ultra',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: fg,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  InkWell(
                    borderRadius: BorderRadius.circular(999),
                    onTap: () => setState(
                      () => _voiceInterruptEnabled = !_voiceInterruptEnabled,
                    ),
                    child: Container(
                      height: 36,
                      padding: const EdgeInsets.symmetric(horizontal: 9),
                      decoration: BoxDecoration(
                        color: _voiceInterruptEnabled
                            ? (isDark ? Colors.white : const Color(0xFF09090B))
                            : cardBg,
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(color: border),
                      ),
                      child: Tooltip(
                        message: _t(
                          'Голосове переривання',
                          'Voice interrupt',
                          'Hlasové prerušenie',
                        ),
                        child: Center(
                          child: OaIcons.icon(
                            OaIcons.bargeIn,
                            size: 16,
                            color: _voiceInterruptEnabled
                                ? (isDark ? Colors.black : Colors.white)
                                : fgMuted,
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  InkWell(
                    borderRadius: BorderRadius.circular(999),
                    onTap: _pickVoice,
                    child: Container(
                      height: 36,
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      decoration: BoxDecoration(
                        color: cardBg,
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(color: border),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            _selectedVoice,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: fg,
                            ),
                          ),
                          const SizedBox(width: 2),
                          OaIcons.icon(
                            OaIcons.chevronDown,
                            size: 12,
                            color: fgMuted,
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  _VoiceHeaderBtn(
                    svg: OaIcons.history,
                    tooltip: _t('Транскрипт', 'Transcript', 'Prepis'),
                    color: fg,
                    bg: cardBg,
                    onTap: _openTranscriptSheet,
                  ),
                ],
              ),
            ),

            // Centerpiece: Interactive 3D Dot-Sphere
            Expanded(
              child: GestureDetector(
                onPanUpdate: (details) {
                  if (disableAnimations) return;
                  setState(() {
                    _dragYaw += details.delta.dx * 0.01;
                    _dragPitch = (_dragPitch + details.delta.dy * 0.008)
                        .clamp(-0.9, 0.9);
                  });
                },
                onTap: () {
                  if (isAiActive) {
                    unawaited(_interruptSpeech());
                  } else {
                    unawaited(_toggleMute());
                  }
                },
                child: Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      if (activePreview != null)
                        Container(
                          width: 96,
                          height: 96,
                          margin: const EdgeInsets.only(bottom: 12),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(18),
                            border: Border.all(color: accent, width: 1.5),
                          ),
                          clipBehavior: Clip.antiAlias,
                          child: Stack(
                            fit: StackFit.expand,
                            children: [
                              Image.memory(
                                base64Decode(activePreview),
                                fit: BoxFit.cover,
                              ),
                              Positioned(
                                right: 4,
                                top: 4,
                                child: InkWell(
                                  onTap: () => setState(() {
                                    _cameraImageBase64 = null;
                                    _screenshotImageBase64 = null;
                                  }),
                                  child: Container(
                                    width: 22,
                                    height: 22,
                                    decoration: const BoxDecoration(
                                      color: Colors.black87,
                                      shape: BoxShape.circle,
                                    ),
                                    child: Center(
                                      child: OaIcons.icon(
                                        OaIcons.close,
                                        size: 12,
                                        color: Colors.white,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      SizedBox(
                        width: math.min(
                          MediaQuery.sizeOf(context).width * 0.74,
                          280.0,
                        ),
                        height: math.min(
                          MediaQuery.sizeOf(context).width * 0.74,
                          280.0,
                        ),
                        child: CustomPaint(
                          painter: _DotSpherePainter(
                            repaint: _orbController,
                            animation: _orbController,
                            disableAnimations: disableAnimations,
                            yawOffset: _dragYaw,
                            pitchOffset: _dragPitch,
                            micLevel: _micLevel,
                            aiLevel: _aiAudioLevel,
                            state: _orbState,
                            isDark: isDark,
                            accent: accent,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),

            // Live Subtitles above bottom panel
            if (_subtitlesEnabled &&
                (_liveUserSubtitle.isNotEmpty || _liveAiSubtitle.isNotEmpty))
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 11,
                  ),
                  decoration: BoxDecoration(
                    color: cardBg,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: border),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (_liveUserSubtitle.isNotEmpty)
                        Text(
                          _liveUserSubtitle,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 13,
                            color: fgMuted,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      if (_liveUserSubtitle.isNotEmpty &&
                          _liveAiSubtitle.isNotEmpty)
                        const SizedBox(height: 5),
                      if (_liveAiSubtitle.isNotEmpty)
                        Text(
                          _liveAiSubtitle,
                          maxLines: 3,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 15,
                            color: fg,
                            fontWeight: FontWeight.w600,
                            height: 1.32,
                          ),
                        ),
                    ],
                  ),
                ),
              ),

            // Bottom Panel for BOTH Text & Voice
            Container(
              color: pageBg,
              padding: const EdgeInsets.fromLTRB(12, 4, 12, 10),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (_showTextPanel) ...[
                    Container(
                      padding: const EdgeInsets.fromLTRB(14, 10, 6, 10),
                      decoration: BoxDecoration(
                        color: isDark ? const Color(0xFF18181B) : const Color(0xFFF7F7F9),
                        borderRadius: BorderRadius.circular(28),
                        border: Border.all(
                          color: isDark ? Colors.white12 : Colors.black.withValues(alpha: 0.06),
                        ),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: TextField(
                              controller: _textController,
                              style: TextStyle(fontSize: 16, color: fg),
                              textInputAction: TextInputAction.send,
                              onSubmitted: (_) => _sendTextMessage(),
                              decoration: InputDecoration(
                                hintText: _t(
                                  'Напишіть або говоріть...',
                                  'Type or speak...',
                                  'Napíšte alebo hovorte...',
                                ),
                                hintStyle: TextStyle(fontSize: 16, color: fgMuted),
                                border: InputBorder.none,
                                enabledBorder: InputBorder.none,
                                focusedBorder: InputBorder.none,
                                disabledBorder: InputBorder.none,
                                filled: false,
                                isDense: true,
                                contentPadding: EdgeInsets.zero,
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          _VoiceHeaderBtn(
                            svg: OaIcons.send,
                            tooltip: _t('Надіслати', 'Send', 'Odoslať'),
                            color: isDark ? Colors.black : Colors.white,
                            bg: isDark ? Colors.white : const Color(0xFF09090B),
                            onTap: _sendTextMessage,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 10),
                  ],
                  Row(
                    children: [
                      Expanded(
                        child: _ActionPillBtn(
                          svg: OaIcons.plus,
                          label: _t('Медіа', 'Media', 'Médiá'),
                          fg: fg,
                          bg: cardBg,
                          onTap: _openAttachMenu,
                        ),
                      ),
                      Expanded(
                        child: _ActionPillBtn(
                          svg: _showTextPanel ? OaIcons.close : OaIcons.keyboard,
                          label: _t('Текст', 'Text', 'Text'),
                          fg: _showTextPanel
                              ? (isDark ? Colors.black : Colors.white)
                              : fg,
                          bg: _showTextPanel
                              ? (isDark ? Colors.white : const Color(0xFF09090B))
                              : cardBg,
                          onTap: () => setState(() => _showTextPanel = !_showTextPanel),
                        ),
                      ),
                      Expanded(
                        child: _ActionPillBtn(
                          svg: _muted ? OaIcons.micMuted : OaIcons.mic,
                          label: _muted
                              ? _t('Увімкн.', 'Unmute', 'Zapnúť')
                              : _t('Мікрофон', 'Mic', 'Mikrofón'),
                          fg: _muted ? Colors.white : (isDark ? Colors.black : Colors.white),
                          bg: _muted
                              ? const Color(0xFFDC2626)
                              : (isDark ? Colors.white : const Color(0xFF09090B)),
                          onTap: _toggleMute,
                        ),
                      ),
                      Expanded(
                        child: isAiActive
                            ? _ActionPillBtn(
                                svg: OaIcons.stop,
                                label: _t('Стоп', 'Stop', 'Stop'),
                                fg: Colors.white,
                                bg: const Color(0xFFD97706),
                                onTap: _interruptSpeech,
                              )
                            : _ActionPillBtn(
                                svg: OaIcons.captions,
                                label: _subtitlesEnabled
                                    ? _t('Субт.', 'CC On', 'Titul.')
                                    : _t('Без CC', 'CC Off', 'Bez tit.'),
                                fg: fg,
                                bg: cardBg,
                                onTap: () => setState(
                                  () => _subtitlesEnabled = !_subtitlesEnabled,
                                ),
                              ),
                      ),
                      Expanded(
                        child: _ActionPillBtn(
                          svg: OaIcons.close,
                          label: _t('Вийти', 'End', 'Koniec'),
                          fg: const Color(0xFFDC2626),
                          bg: const Color(0xFFDC2626).withValues(alpha: 0.12),
                          onTap: _closeVoice,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      );

    if (widget.halfScreen) {
      return Material(
        color: Colors.black.withValues(alpha: 0.42),
        child: Align(
          alignment: Alignment.bottomCenter,
          child: Container(
            height: MediaQuery.sizeOf(context).height * 0.52,
            width: double.infinity,
            decoration: BoxDecoration(
              color: pageBg,
              borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
              border: Border.all(color: border),
            ),
            clipBehavior: Clip.antiAlias,
            child: voiceContent,
          ),
        ),
      );
    }

    return Scaffold(
      backgroundColor: pageBg,
      body: voiceContent,
    );
  }
}

class ListenOptionsHelper {
  static SpeechListenOptions dictation() {
    return SpeechListenOptions(listenMode: ListenMode.dictation);
  }
}

class _VoiceHeaderBtn extends StatelessWidget {
  const _VoiceHeaderBtn({
    required this.svg,
    required this.tooltip,
    required this.color,
    required this.bg,
    required this.onTap,
  });

  final String svg;
  final String tooltip;
  final Color color;
  final Color bg;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: bg,
        shape: const CircleBorder(),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: SizedBox(
            width: 36,
            height: 36,
            child: Center(
              child: OaIcons.icon(svg, size: 17, color: color),
            ),
          ),
        ),
      ),
    );
  }
}

class _ActionPillBtn extends StatelessWidget {
  const _ActionPillBtn({
    required this.svg,
    required this.label,
    required this.fg,
    required this.bg,
    required this.onTap,
  });

  final String svg;
  final String label;
  final Color fg;
  final Color bg;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final labelColor = Theme.of(context).colorScheme.onSurfaceVariant;
    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                color: bg,
                shape: BoxShape.circle,
              ),
              child: Center(
                child: OaIcons.icon(svg, size: 20, color: fg),
              ),
            ),
            const SizedBox(height: 4),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: labelColor,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Interactive 3D Fibonacci Dot-Sphere with genuine spherical harmonic morphing
/// reacting smoothly to live mic & AI audio levels.
class _DotSpherePainter extends CustomPainter {
  _DotSpherePainter({
    required Listenable repaint,
    required this.animation,
    required this.disableAnimations,
    required this.yawOffset,
    required this.pitchOffset,
    required this.micLevel,
    required this.aiLevel,
    required this.state,
    required this.isDark,
    required this.accent,
  }) : super(repaint: repaint);

  static const int _dotCount = 240;
  static final double _goldenAngle = math.pi * (3 - math.sqrt(5));

  final Animation<double> animation;
  final bool disableAnimations;
  final double yawOffset;
  final double pitchOffset;
  final double micLevel;
  final double aiLevel;
  final _OrbState state;
  final bool isDark;
  final Color accent;

  @override
  void paint(Canvas canvas, Size size) {
    final t = disableAnimations ? 0.0 : animation.value * 2 * math.pi;
    final cx = size.width / 2;
    final cy = size.height / 2;
    final baseRadius = math.min(size.width, size.height) * 0.33;

    final energy = switch (state) {
      _OrbState.speaking =>
        math.max(aiLevel, 0.42 + 0.18 * math.sin(t * 6.0).abs()),
      _OrbState.listening =>
        math.max(micLevel, 0.12 + 0.06 * math.sin(t * 2.2).abs()),
      _OrbState.thinking => 0.36 + 0.10 * math.sin(t * 3.5).abs(),
      _OrbState.connecting => 0.18 + 0.08 * math.sin(t * 2.8).abs(),
      _OrbState.muted => 0.02,
    };

    final activeColor = state == _OrbState.speaking
        ? Color.lerp(accent, const Color(0xFF06B6D4), 0.35 + 0.35 * math.sin(t * 1.8).abs()) ?? accent
        : accent;

    // Soft ambient radial glow (NO outer stroke rings — pure floating dot-sphere)
    final glowRadius = baseRadius * (1.42 + energy * 0.34);
    final glowPaint = Paint()
      ..shader = RadialGradient(
        colors: [
          activeColor.withValues(alpha: (isDark ? 0.28 : 0.18) + energy * 0.24),
          activeColor.withValues(alpha: 0.0),
        ],
      ).createShader(Rect.fromCircle(center: Offset(cx, cy), radius: glowRadius));
    canvas.drawCircle(Offset(cx, cy), glowRadius, glowPaint);

    final speedFactor = state == _OrbState.thinking
        ? 2.2
        : (state == _OrbState.speaking ? 1.65 : 1.0);
    final yaw = t * speedFactor + yawOffset;
    final pitch = math.sin(t * 0.5) * 0.25 + pitchOffset;

    final cosY = math.cos(yaw);
    final sinY = math.sin(yaw);
    final cosX = math.cos(pitch);
    final sinX = math.sin(pitch);

    final projected = <({double x, double y, double z, double r, double alpha})>[];

    for (var i = 0; i < _dotCount; i++) {
      final y0 = 1 - (i / (_dotCount - 1)) * 2;
      final phi = math.acos(y0.clamp(-1.0, 1.0));
      final ringRadius = math.sin(phi);
      final theta = _goldenAngle * i;

      var x = math.cos(theta) * ringRadius;
      var y = y0;
      var z = math.sin(theta) * ringRadius;

      // Expressive 3D spherical harmonic morphing & flowing wave crests
      final disp = switch (state) {
        _OrbState.speaking => 1.0 +
            (0.18 * math.sin(3 * theta + t * 3.1) * math.cos(2 * phi - t * 2.4) +
                    0.12 * math.sin(5 * phi + t * 4.1) +
                    0.07 * math.cos(4 * theta - 3 * phi + t * 2.9)) *
                energy,
        _OrbState.thinking => 1.0 +
            0.13 * math.sin(2 * theta - t * 4.0 + phi * 3.0) * energy,
        _OrbState.listening => 1.0 +
            (0.09 * math.sin(4 * theta + t * 2.2) * math.sin(3 * phi)) * energy,
        _OrbState.connecting => 1.0 + 0.06 * math.sin(t * 4.0 + i * 0.12),
        _OrbState.muted => 1.0,
      };

      x *= disp;
      y *= disp;
      z *= disp;

      final x1 = x * cosY - z * sinY;
      final z1 = x * sinY + z * cosY;
      final y2 = y * cosX - z1 * sinX;
      final z2 = y * sinX + z1 * cosX;

      final perspective = 2.6 / (2.6 - z2 * 0.85);
      final px = cx + x1 * baseRadius * perspective;
      final py = cy + y2 * baseRadius * perspective;

      final depth = ((z2 + 1.25) / 2.5).clamp(0.0, 1.0);
      final wavePulse = state == _OrbState.speaking
          ? (1.0 + 0.25 * math.sin(theta * 2.0 + phi * 3.0 + t * 4.5).abs() * energy)
          : 1.0;
      final dotRadius = (1.1 + depth * 2.8) * (1.0 + energy * 0.26) * wavePulse;
      final alpha = (0.16 + depth * 0.84).clamp(0.0, 1.0);

      projected.add((x: px, y: py, z: z2, r: dotRadius, alpha: alpha));
    }

    projected.sort((a, b) => a.z.compareTo(b.z));

    final paint = Paint()..style = PaintingStyle.fill;
    for (final dot in projected) {
      paint.color = activeColor.withValues(alpha: dot.alpha);
      canvas.drawCircle(Offset(dot.x, dot.y), dot.r, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _DotSpherePainter old) {
    return old.yawOffset != yawOffset ||
        old.pitchOffset != pitchOffset ||
        old.micLevel != micLevel ||
        old.aiLevel != aiLevel ||
        old.state != state ||
        old.isDark != isDark ||
        old.accent != accent ||
        old.disableAnimations != disableAnimations;
  }
}
