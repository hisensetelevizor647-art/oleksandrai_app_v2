import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:image_picker/image_picker.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:speech_to_text/speech_to_text.dart';

import '../../../core/constants/web_storage_keys.dart';
import '../../../core/models/ai_model_profile.dart';
import '../../../core/prompts/company_prompts.dart';
import '../../../shared/providers/app_bootstrap_provider.dart';
import '../../../shared/widgets/neural_spark_icon.dart';

class VoiceScreen extends ConsumerStatefulWidget {
  const VoiceScreen({super.key});

  @override
  ConsumerState<VoiceScreen> createState() => _VoiceScreenState();
}

class _VoiceScreenState extends ConsumerState<VoiceScreen> {
  final speech = SpeechToText();
  final tts = FlutterTts();
  final promptController = TextEditingController();
  final imagePicker = ImagePicker();

  String transcript = '';
  String response = '';
  bool listening = false;
  bool loading = false;
  bool subtitlesEnabled = true;
  bool interruptEnabled = true;
  bool muted = false;
  bool showTextPanel = false;
  bool cameraAttached = false;
  bool screenshotAttached = false;
  bool screenshotCapturing = false;
  bool screenAnalysisEnabled = false;
  String? cameraImageBase64;
  String? screenshotPath;
  String? screenshotImageBase64;
  bool notificationPermissionGranted = false;
  bool _isFullScreen = false;

  @override
  void initState() {
    super.initState();
    tts.setSpeechRate(0.46);
    tts.setPitch(1.0);
    tts.setStartHandler(() {
      unawaited(
        _updateLiveStatus(
          mode: 'ai_speaking',
          title: 'OleksandrAi',
          subtitle: 'AI voice response',
          showChronometer: false,
        ),
      );
    });
    tts.setCompletionHandler(() {
      unawaited(_clearLiveStatus());
    });
    tts.setCancelHandler(() {
      unawaited(_clearLiveStatus());
    });
    tts.setErrorHandler((_) {
      unawaited(_clearLiveStatus());
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _consumeVoiceIntent();
    });
  }

  Future<void> _consumeVoiceIntent() async {
    final service = ref.read(assistantIntegrationServiceProvider);
    final payload = await service.readPendingIntentPayload();
    if (payload == null) {
      return;
    }
    final startScreenshot = payload['startScreenshot'] == true;
    if (startScreenshot) {
      await service.clearPendingIntentPayload();
      await _captureScreenForAnalysis();
    }
  }

  @override
  void dispose() {
    speech.stop();
    tts.stop();
    unawaited(_clearLiveStatus());
    promptController.dispose();
    super.dispose();
  }

  Future<bool> _ensureNotificationPermission() async {
    if (notificationPermissionGranted) {
      return true;
    }
    final status = await Permission.notification.request();
    notificationPermissionGranted = status.isGranted;
    return notificationPermissionGranted;
  }

  Future<void> _updateLiveStatus({
    required String mode,
    required String title,
    String? subtitle,
    bool showChronometer = false,
  }) async {
    final canNotify = await _ensureNotificationPermission();
    if (!canNotify) {
      return;
    }
    await ref
        .read(assistantIntegrationServiceProvider)
        .updateLiveStatus(
          source: 'voice_screen',
          mode: mode,
          title: title,
          subtitle: subtitle,
          showChronometer: showChronometer,
        );
  }

  Future<void> _clearLiveStatus() async {
    await ref
        .read(assistantIntegrationServiceProvider)
        .clearLiveStatus(source: 'voice_screen');
  }

  Future<void> _toggleMic() async {
    if (listening) {
      await speech.stop();
      setState(() => listening = false);
      await _clearLiveStatus();
      return;
    }

    final status = await Permission.microphone.request();
    if (!status.isGranted) {
      return;
    }

    final available = await speech.initialize(
      onStatus: (status) {
        if (!mounted) {
          return;
        }
        if (status == 'done' || status == 'notListening') {
          if (listening) {
            setState(() => listening = false);
          }
          unawaited(_clearLiveStatus());
        }
      },
      onError: (_) {
        if (!mounted) {
          return;
        }
        if (listening) {
          setState(() => listening = false);
        }
        unawaited(_clearLiveStatus());
      },
    );
    if (!available) {
      return;
    }

    setState(() {
      transcript = '';
      listening = true;
    });
    await _updateLiveStatus(
      mode: 'voice_recording',
      title: 'OleksandrAi',
      subtitle: 'Listening for your voice prompt',
      showChronometer: true,
    );

    speech.listen(
      localeId: 'uk_UA',
      onResult: (result) {
        setState(() {
          transcript = result.recognizedWords;
          listening = !result.finalResult;
        });

        if (result.finalResult) {
          unawaited(_clearLiveStatus());
        }
        if (result.finalResult && transcript.trim().isNotEmpty) {
          _requestReply(transcript.trim());
        }
      },
    );
  }

  Future<String?> _pickCameraSource() {
    return showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            const ListTile(title: Text('Camera source')),
            ListTile(
              leading: const Icon(CupertinoIcons.camera),
              title: const Text('System camera'),
              onTap: () => Navigator.of(context).pop('system'),
            ),
            ListTile(
              leading: const Icon(Icons.center_focus_strong_rounded),
              title: const Text('App camera'),
              onTap: () => Navigator.of(context).pop('app'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _openAppCamera() async {
    var useFrontCamera = false;
    final capture = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setSheetState) => FractionallySizedBox(
            heightFactor: .5,
            child: SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(18, 8, 18, 18),
                child: Column(
                  children: [
                    Expanded(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: Theme.of(context).colorScheme.surfaceContainerHighest,
                          borderRadius: BorderRadius.circular(24),
                        ),
                        child: Center(
                          child: Icon(
                            useFrontCamera
                                ? Icons.photo_camera_front_rounded
                                : Icons.center_focus_strong_rounded,
                            size: 48,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        IconButton.filledTonal(
                          tooltip: 'Flip camera',
                          onPressed: () => setSheetState(
                            () => useFrontCamera = !useFrontCamera,
                          ),
                          icon: const Icon(Icons.flip_camera_android_rounded),
                        ),
                        const Spacer(),
                        IconButton.filled(
                          tooltip: 'Take photo',
                          iconSize: 30,
                          onPressed: () => Navigator.of(context).pop(true),
                          icon: const Icon(CupertinoIcons.circle),
                        ),
                        const Spacer(),
                        const SizedBox(width: 48),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
    if (capture == true) {
      final result = await imagePicker.pickImage(
        source: ImageSource.camera,
        preferredCameraDevice: useFrontCamera ? CameraDevice.front : CameraDevice.rear,
      );
      if (result != null) {
        final bytes = await result.readAsBytes();
        setState(() {
          cameraAttached = true;
          cameraImageBase64 = base64Encode(bytes);
        });
      }
    }
  }

  Future<void> _toggleCamera() async {
    if (cameraAttached) {
      setState(() {
        cameraAttached = false;
        cameraImageBase64 = null;
      });
      return;
    }
    final source = await _pickCameraSource();
    if (source == 'system') {
      final result = await imagePicker.pickImage(source: ImageSource.camera);
      if (result != null) {
        final bytes = await result.readAsBytes();
        setState(() {
          cameraAttached = true;
          cameraImageBase64 = base64Encode(bytes);
        });
      }
    } else if (source == 'app') {
      await _openAppCamera();
    }
  }

  Future<void> _captureScreenForAnalysis() async {
    if (screenshotCapturing) {
      return;
    }
    setState(() => screenshotCapturing = true);
    try {
      final service = ref.read(assistantIntegrationServiceProvider);
      final capture = await service.captureScreenshotFlow();
      if (capture == null) {
        throw Exception('No capture result');
      }
      final captured = capture['captured'] == true;
      final cancelled = capture['cancelled'] == true;
      final path = (capture['path'] ?? '').toString();
      final error = (capture['error'] ?? '').toString();

      if (!captured || path.isEmpty) {
        if (cancelled) {
          if (!mounted) {
            return;
          }
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Screen capture cancelled.')),
          );
          return;
        }
        throw Exception(error.isEmpty ? 'Screen capture failed' : error);
      }

      final file = File(path);
      if (!await file.exists()) {
        throw Exception('Screenshot file not found');
      }
      final bytes = await file.readAsBytes();
      setState(() {
        screenshotPath = path;
        screenshotAttached = true;
        screenAnalysisEnabled = true;
        screenshotImageBase64 = base64Encode(bytes);
      });
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Screenshot captured for analysis.')),
      );
    } catch (error) {
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Capture failed: $error')));
    } finally {
      if (mounted) {
        setState(() => screenshotCapturing = false);
      }
    }
  }

  Future<void> _requestReply(String text) async {
    if (loading && !interruptEnabled) {
      return;
    }

    if (loading && interruptEnabled) {
      await tts.stop();
      setState(() {
        loading = false;
        response = '$response\n\n[interrupted by user]';
      });
    }

    setState(() {
      loading = true;
      response = '';
    });

    try {
      final model = AiModelProfile.byId(
        'fast-4',
        profiles: ref.read(modelProfilesProvider),
      );
      final imagePayload = screenshotImageBase64 ?? cameraImageBase64;
      final custom = await ref
          .read(appStorageProvider)
          .getString(WebStorageKeys.customSystemPrompt);
      final prompt =
          '$text\n\nVoice settings:\nsubtitles=$subtitlesEnabled\nscreen_analysis=$screenAnalysisEnabled\ncamera_attached=$cameraAttached';
      final reply = await ref
          .read(aiProviderClientProvider)
          .sendChat(
            history: const [],
            prompt: prompt,
            profile: model,
            ultraPowerLevel: 'fast',
            systemPrompt: CompanyPrompts.compose(
              basePrompt:
                  'Keep responses concise, natural, and conversational in voice mode.',
              userInstruction: custom,
            ),
            imageBase64: imagePayload,
          );

      setState(() => response = reply);
      if (!muted) {
        await tts.speak(reply);
      }
    } catch (error) {
      setState(() => response = 'Voice request failed: $error');
    } finally {
      if (mounted) {
        setState(() => loading = false);
      }
    }
  }

  Future<void> _openPromptEditor() async {
    await showDialog<void>(
      context: context,
      builder: (context) {
        return Dialog.fullscreen(
          child: Scaffold(
            appBar: AppBar(
              title: const Text('Prompt editor'),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text('Done'),
                ),
              ],
            ),
            body: SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: TextField(
                  controller: promptController,
                  minLines: 14,
                  maxLines: null,
                  autofocus: true,
                  decoration: const InputDecoration(
                    hintText: 'Type prompt in voice mode...',
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildTextPromptPanel() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
      child: ValueListenableBuilder<TextEditingValue>(
        valueListenable: promptController,
        builder: (context, value, _) {
          final maxLines = _promptMaxLines(context, value.text);
          final showFullscreen = value.text.trim().length >= 300;

          return Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (showFullscreen)
                Align(
                  alignment: Alignment.centerRight,
                  child: IconButton(
                    tooltip: 'Open full-screen editor',
                    onPressed: _openPromptEditor,
                    icon: const Icon(
                      CupertinoIcons.arrow_up_left_arrow_down_right,
                    ),
                  ),
                ),
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Expanded(
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                        maxHeight: MediaQuery.sizeOf(context).height * 0.5,
                      ),
                      child: TextField(
                        controller: promptController,
                        minLines: 1,
                        maxLines: null,
                        decoration: const InputDecoration(
                          hintText: 'Type prompt in voice mode...',
                        ),
                        onSubmitted: (_) =>
                            _requestReply(promptController.text.trim()),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.filled(
                    onPressed: () =>
                        _requestReply(promptController.text.trim()),
                    icon: const Icon(Icons.send_rounded),
                  ),
                ],
              ),
            ],
          );
        },
      ),
    );
  }

  Future<void> _showAttachmentMenu() async {
    final action = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            const ListTile(title: Text('Додати до голосового помічника')),
            ListTile(
              leading: const Icon(Icons.screenshot_monitor_rounded),
              title: const Text('Знімок екрана (Скріншот)'),
              onTap: () => Navigator.of(context).pop('screenshot'),
            ),
            ListTile(
              leading: const Icon(Icons.photo_camera_rounded),
              title: const Text('Камера'),
              onTap: () => Navigator.of(context).pop('camera'),
            ),
          ],
        ),
      ),
    );
    if (action == 'screenshot') {
      await _captureScreenForAnalysis();
    } else if (action == 'camera') {
      await _toggleCamera();
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final screenHeight = MediaQuery.sizeOf(context).height;

    Widget mainContent = Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
          child: Row(
            children: [
              IconButton(
                tooltip: 'Subtitles',
                onPressed: () =>
                    setState(() => subtitlesEnabled = !subtitlesEnabled),
                icon: Icon(
                  subtitlesEnabled
                      ? Icons.subtitles_rounded
                      : Icons.subtitles_off_rounded,
                ),
              ),
              IconButton(
                tooltip: 'Text prompt panel',
                onPressed: () =>
                    setState(() => showTextPanel = !showTextPanel),
                icon: const Icon(Icons.keyboard_rounded),
              ),
              IconButton(
                tooltip: 'Interrupt agent and speak',
                onPressed: () =>
                    setState(() => interruptEnabled = !interruptEnabled),
                icon: Icon(
                  interruptEnabled
                      ? Icons.graphic_eq_rounded
                      : Icons.graphic_eq,
                ),
              ),
              IconButton(
                tooltip: 'Mute voice output',
                onPressed: () => setState(() => muted = !muted),
                icon: Icon(
                  muted ? Icons.volume_off_rounded : Icons.volume_up_rounded,
                ),
              ),
              const Spacer(),
              IconButton(
                tooltip: _isFullScreen ? 'Exit fullscreen' : 'Fullscreen',
                onPressed: () => setState(() => _isFullScreen = !_isFullScreen),
                icon: Icon(
                  _isFullScreen
                      ? Icons.fullscreen_exit_rounded
                      : Icons.fullscreen_rounded,
                ),
              ),
            ],
          ),
        ),
        if (showTextPanel) _buildTextPromptPanel(),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Stack(
              alignment: Alignment.center,
              children: [
                // Center pulsing voice bubble
                Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    _VoiceBubbleWidget(
                      listening: listening,
                      loading: loading,
                      speaking: !muted && response.isNotEmpty && !loading,
                      onTap: loading
                          ? () {
                              tts.stop();
                              setState(() => loading = false);
                            }
                          : _toggleMic,
                    ),
                    const SizedBox(height: 16),
                    if (loading) ...[
                      const UkrainianDualCubeSpinner(size: 32),
                      const SizedBox(height: 8),
                      Text(
                        '4.0 Fast думає...',
                        style: TextStyle(
                          color: scheme.primary,
                          fontWeight: FontWeight.w600,
                          fontSize: 13,
                        ),
                      ),
                    ] else ...[
                      Text(
                        listening
                            ? 'Слухаю вас...'
                            : (response.isNotEmpty ? 'Відповідь готова' : 'Натисніть для розмови'),
                        style: TextStyle(
                          color: listening ? scheme.primary : scheme.onSurfaceVariant,
                          fontWeight: FontWeight.w600,
                          fontSize: 14,
                        ),
                      ),
                    ],
                    if (subtitlesEnabled && (transcript.isNotEmpty || response.isNotEmpty))
                      Padding(
                        padding: const EdgeInsets.only(top: 10),
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxHeight: 90),
                          child: SingleChildScrollView(
                            child: Text(
                              transcript.isNotEmpty ? transcript : response,
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: scheme.onSurface,
                                fontSize: 13,
                                fontStyle: transcript.isNotEmpty ? FontStyle.italic : FontStyle.normal,
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
                // Mini Camera preview overlay when camera is attached
                if (cameraAttached && cameraImageBase64 != null)
                  Positioned(
                    top: 0,
                    right: 0,
                    child: Stack(
                      children: [
                        Container(
                          width: 84,
                          height: 112,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(color: scheme.primary, width: 2),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.3),
                                blurRadius: 8,
                              ),
                            ],
                          ),
                          clipBehavior: Clip.antiAlias,
                          child: Image.memory(
                            base64Decode(cameraImageBase64!),
                            fit: BoxFit.cover,
                          ),
                        ),
                        Positioned(
                          top: 4,
                          right: 4,
                          child: GestureDetector(
                            onTap: () => setState(() {
                              cameraAttached = false;
                              cameraImageBase64 = null;
                            }),
                            child: Container(
                              padding: const EdgeInsets.all(3),
                              decoration: const BoxDecoration(
                                color: Colors.black87,
                                shape: BoxShape.circle,
                              ),
                              child: const Icon(Icons.close_rounded, size: 14, color: Colors.white),
                            ),
                          ),
                        ),
                        Positioned(
                          bottom: 4,
                          left: 6,
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                            decoration: BoxDecoration(
                              color: Colors.black54,
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: const Text('ШІ бачить', style: TextStyle(color: Colors.white, fontSize: 9)),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
            child: Row(
              children: [
                IconButton.filledTonal(
                  tooltip: 'Додати (Скріншот / Камера)',
                  onPressed: _showAttachmentMenu,
                  icon: const Icon(CupertinoIcons.plus),
                ),
                const SizedBox(width: 8),
                IconButton.filledTonal(
                  tooltip: cameraAttached ? 'Вимкнути камеру' : 'Увімкнути камеру',
                  onPressed: _toggleCamera,
                  icon: Icon(cameraAttached ? Icons.videocam_off_rounded : Icons.videocam_rounded),
                ),
                const SizedBox(width: 8),
                IconButton.filledTonal(
                  tooltip: 'Закрити голосовий режим',
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.close_rounded),
                ),
                const Spacer(),
                IconButton.filled(
                  tooltip: loading
                      ? 'Зупинити генерацію'
                      : (listening
                          ? 'Зупинити мікрофон'
                          : (promptController.text.trim().isNotEmpty
                              ? 'Надіслати'
                              : 'Мікрофон')),
                  onPressed: loading
                      ? () {
                          tts.stop();
                          setState(() => loading = false);
                        }
                      : (listening
                          ? _toggleMic
                          : (promptController.text.trim().isNotEmpty
                              ? () {
                                  final p = promptController.text.trim();
                                  promptController.clear();
                                  _requestReply(p);
                                }
                              : _toggleMic)),
                  icon: Icon(
                    loading
                        ? Icons.stop_rounded
                        : (listening
                            ? Icons.stop_rounded
                            : (promptController.text.trim().isNotEmpty
                                ? Icons.send_rounded
                                : Icons.mic_rounded)),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );

    if (_isFullScreen) {
      return Scaffold(body: SafeArea(child: mainContent));
    }

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: Column(
        children: [
          Expanded(
            child: GestureDetector(
              onTap: () => Navigator.of(context).pop(),
              child: Container(color: Colors.black54),
            ),
          ),
          Container(
            height: screenHeight * 0.5,
            decoration: BoxDecoration(
              color: scheme.surface,
              borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: .2),
                  blurRadius: 10,
                  spreadRadius: 2,
                ),
              ],
            ),
            child: SafeArea(top: false, child: mainContent),
          ),
        ],
      ),
    );
  }
}

int _promptMaxLines(BuildContext context, String value) {
  final maxAllowed = ((MediaQuery.sizeOf(context).height * .5) / 24)
      .floor()
      .clamp(1, 22)
      .toInt();
  final calculated = 1 + (value.trim().length ~/ 64);
  if (calculated < 1) {
    return 1;
  }
  if (calculated > maxAllowed) {
    return maxAllowed;
  }
  return calculated;
}

class _VoiceBubbleWidget extends StatefulWidget {
  const _VoiceBubbleWidget({
    required this.listening,
    required this.loading,
    required this.speaking,
    required this.onTap,
  });

  final bool listening;
  final bool loading;
  final bool speaking;
  final VoidCallback onTap;

  @override
  State<_VoiceBubbleWidget> createState() => _VoiceBubbleWidgetState();
}

class _VoiceBubbleWidgetState extends State<_VoiceBubbleWidget>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulseController;
  late final Animation<double> _pulseAnimation;

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    )..repeat(reverse: true);
    _pulseAnimation = Tween<double>(begin: 0.92, end: 1.15).animate(
      CurvedAnimation(parent: _pulseController, curve: Curves.easeInOutSine),
    );
  }

  @override
  void dispose() {
    _pulseController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isSpecialActive = widget.listening || widget.speaking || widget.loading;

    return AnimatedBuilder(
      animation: _pulseAnimation,
      builder: (context, child) {
        final scale = isSpecialActive ? _pulseAnimation.value : 1.0;
        final glowColor = widget.listening
            ? scheme.primary
            : (widget.speaking
                ? Colors.cyanAccent
                : (widget.loading ? const Color(0xFFFED500) : scheme.primary));

        return GestureDetector(
          onTap: widget.onTap,
          child: Transform.scale(
            scale: scale,
            child: Container(
              width: 86,
              height: 86,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: [
                    glowColor.withValues(alpha: 0.9),
                    glowColor.withValues(alpha: 0.45),
                    glowColor.withValues(alpha: 0.1),
                  ],
                  stops: const [0.35, 0.7, 1.0],
                ),
                boxShadow: [
                  BoxShadow(
                    color: glowColor.withValues(alpha: isSpecialActive ? 0.6 : 0.2),
                    blurRadius: isSpecialActive ? 24 : 8,
                    spreadRadius: isSpecialActive ? 8 : 2,
                  ),
                ],
              ),
              child: Center(
                child: Container(
                  width: 52,
                  height: 52,
                  decoration: BoxDecoration(
                    color: scheme.surface,
                    shape: BoxShape.circle,
                  ),
                  child: Center(
                    child: Icon(
                      widget.loading
                          ? Icons.auto_awesome
                          : (widget.listening
                              ? Icons.mic_rounded
                              : (widget.speaking ? Icons.volume_up_rounded : Icons.graphic_eq_rounded)),
                      size: 26,
                      color: glowColor,
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
