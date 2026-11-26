import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:speech_to_text/speech_to_text.dart';

import '../../../core/constants/web_storage_keys.dart';
import '../../../core/enums/app_mode.dart';
import '../../../core/localization/app_strings.dart';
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
  bool _isFullScreen = true;
  final List<({bool isUser, String text})> _sessionLog = [];
  final ScrollController _logScrollController = ScrollController();
  dynamic _assistantIntegration;

  @override
  void initState() {
    super.initState();
    _assistantIntegration = ref.read(assistantIntegrationServiceProvider);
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
    _logScrollController.dispose();
    super.dispose();
  }

  void _scrollLogToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_logScrollController.hasClients) {
        return;
      }
      _logScrollController.animateTo(
        _logScrollController.position.maxScrollExtent,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOut,
      );
    });
  }

  void _closeVoice() {
    tts.stop();
    speech.stop();
    if (Navigator.of(context).canPop()) {
      Navigator.of(context).pop();
    } else {
      context.go(AppMode.chat.route);
    }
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
    await _assistantIntegration?.clearLiveStatus(source: 'voice_screen');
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
    final trimmed = text.trim();
    if (trimmed.isEmpty) {
      return;
    }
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
      _sessionLog.add((isUser: true, text: trimmed));
      transcript = '';
      loading = true;
      response = '';
    });
    _scrollLogToBottom();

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
          '$trimmed\n\nVoice settings:\nsubtitles=$subtitlesEnabled\nscreen_analysis=$screenAnalysisEnabled\ncamera_attached=$cameraAttached';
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

      setState(() {
        response = reply;
        _sessionLog.add((isUser: false, text: reply));
      });
      _scrollLogToBottom();
      if (!muted) {
        await tts.speak(reply);
      }
    } catch (error) {
      final errMsg = 'Voice request failed: $error';
      setState(() {
        response = errMsg;
        _sessionLog.add((isUser: false, text: errMsg));
      });
      _scrollLogToBottom();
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
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final screenHeight = MediaQuery.sizeOf(context).height;
    final lang = ref.watch(appLanguageProvider);
    final t = (String key) => AppStrings.of(key, lang);
    final speaking = !muted && response.isNotEmpty && !loading && !listening;

    final statusLabel = loading
        ? t('voice_status_thinking')
        : (listening
            ? t('voice_status_listening')
            : (speaking ? t('voice_status_speaking') : t('voice_status_standby')));
    final statusColor = loading
        ? const Color(0xFFF59E0B)
        : (listening
            ? const Color(0xFF1A73E8)
            : (speaking ? const Color(0xFF1E8E3E) : const Color(0xFF10B981)));

    final hasMediaPreview = (cameraAttached && cameraImageBase64 != null) ||
        (screenshotAttached && screenshotImageBase64 != null);
    final activePreviewBase64 = cameraAttached && cameraImageBase64 != null
        ? cameraImageBase64
        : screenshotImageBase64;

    Widget mainContent = Column(
      children: [
        // Gemini Live Header: Brand + Live status badge + Subtitles + Mute + Fullscreen
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 10, 4),
          child: Row(
            children: [
              Flexible(
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: statusColor.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: statusColor.withValues(alpha: 0.45)),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 7,
                        height: 7,
                        decoration: BoxDecoration(
                          color: statusColor,
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 5),
                      Flexible(
                        child: Text(
                          statusLabel,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: isDark ? Colors.white : statusColor,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  t('voice_live_title'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
                ),
              ),
              IconButton(
                tooltip: 'Subtitles',
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints.tightFor(width: 32, height: 32),
                onPressed: () => setState(() => subtitlesEnabled = !subtitlesEnabled),
                icon: Icon(
                  subtitlesEnabled ? Icons.subtitles_rounded : Icons.subtitles_off_rounded,
                  size: 19,
                  color: isDark ? Colors.white : scheme.onSurface,
                ),
              ),
              IconButton(
                tooltip: 'Mute audio',
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints.tightFor(width: 32, height: 32),
                onPressed: () {
                  setState(() => muted = !muted);
                  if (muted) tts.stop();
                },
                icon: Icon(
                  muted ? Icons.volume_off_rounded : Icons.volume_up_rounded,
                  size: 19,
                  color: isDark ? Colors.white : scheme.onSurface,
                ),
              ),
              IconButton(
                tooltip: _isFullScreen ? 'Exit fullscreen' : 'Fullscreen',
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints.tightFor(width: 32, height: 32),
                onPressed: () => setState(() => _isFullScreen = !_isFullScreen),
                icon: Icon(
                  _isFullScreen ? Icons.fullscreen_exit_rounded : Icons.fullscreen_rounded,
                  size: 20,
                  color: isDark ? Colors.white : scheme.onSurface,
                ),
              ),
            ],
          ),
        ),

        // Center Live Visualizer + 16:9 Camera/Screen Feed + Transcript Log
        Expanded(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (hasMediaPreview && activePreviewBase64 != null)
                  Container(
                    height: _isFullScreen ? 180 : 120,
                    width: double.infinity,
                    margin: const EdgeInsets.only(bottom: 10),
                    decoration: BoxDecoration(
                      color: Colors.black,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: scheme.primary.withValues(alpha: 0.6), width: 1.5),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        Image.memory(
                          base64Decode(activePreviewBase64),
                          fit: BoxFit.cover,
                        ),
                        Positioned(
                          left: 8,
                          top: 8,
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                            decoration: BoxDecoration(
                              color: Colors.black87,
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Text(
                              t('voice_ai_sees'),
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ),
                        Positioned(
                          right: 8,
                          top: 8,
                          child: InkWell(
                            onTap: () => setState(() {
                              cameraAttached = false;
                              cameraImageBase64 = null;
                              screenshotAttached = false;
                              screenshotImageBase64 = null;
                            }),
                            child: Container(
                              width: 24,
                              height: 24,
                              decoration: const BoxDecoration(
                                color: Colors.black87,
                                shape: BoxShape.circle,
                              ),
                              child: const Icon(Icons.close_rounded, size: 15, color: Colors.white),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),

                // Live Gemini Orb + Equalizer Wave
                _VoiceBubbleWidget(
                  listening: listening,
                  loading: loading,
                  speaking: speaking,
                  onTap: loading
                      ? () {
                          tts.stop();
                          setState(() => loading = false);
                        }
                      : _toggleMic,
                ),
                const SizedBox(height: 10),
                if (loading)
                  const UkrainianDualCubeSpinner(size: 28)
                else
                  _LiveEqualizerBars(active: listening || speaking, color: statusColor),

                // Chat log area (Gemini Live style bubbles)
                if (subtitlesEnabled) ...[
                  const SizedBox(height: 10),
                  Expanded(
                    child: (_sessionLog.isEmpty && transcript.isEmpty)
                        ? Center(
                            child: Text(
                              t('voice_tap_hint'),
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 13,
                                color: isDark ? Colors.white70 : scheme.onSurfaceVariant,
                              ),
                            ),
                          )
                        : ListView(
                            controller: _logScrollController,
                            padding: const EdgeInsets.symmetric(vertical: 4),
                            children: [
                              for (final entry in _sessionLog)
                                Align(
                                  alignment: entry.isUser
                                      ? Alignment.centerRight
                                      : Alignment.centerLeft,
                                  child: Container(
                                    margin: EdgeInsets.only(
                                      bottom: 8,
                                      left: entry.isUser ? 32 : 0,
                                      right: entry.isUser ? 0 : 24,
                                    ),
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 13,
                                      vertical: 9,
                                    ),
                                    decoration: BoxDecoration(
                                      color: entry.isUser
                                          ? (isDark
                                              ? Colors.white.withValues(alpha: 0.14)
                                              : scheme.primaryContainer.withValues(alpha: 0.6))
                                          : (isDark
                                              ? const Color(0xFF232329)
                                              : scheme.surfaceContainerHigh),
                                      borderRadius: BorderRadius.circular(16),
                                    ),
                                    child: Text(
                                      entry.text,
                                      style: TextStyle(
                                        fontSize: 13.5,
                                        color: isDark ? Colors.white : scheme.onSurface,
                                      ),
                                    ),
                                  ),
                                ),
                              if (transcript.isNotEmpty)
                                Align(
                                  alignment: Alignment.centerRight,
                                  child: Container(
                                    margin: const EdgeInsets.only(bottom: 6, left: 32),
                                    padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 9),
                                    decoration: BoxDecoration(
                                      color: isDark
                                          ? Colors.white.withValues(alpha: 0.10)
                                          : scheme.primaryContainer.withValues(alpha: 0.45),
                                      borderRadius: BorderRadius.circular(16),
                                    ),
                                    child: Text(
                                      transcript,
                                      style: TextStyle(
                                        fontSize: 13.5,
                                        fontStyle: FontStyle.italic,
                                        color: isDark ? Colors.white70 : scheme.onSurface,
                                      ),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                  ),
                ],
              ],
            ),
          ),
        ),

        if (showTextPanel)
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 0, 14, 8),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: promptController,
                    style: TextStyle(color: isDark ? Colors.white : scheme.onSurface),
                    decoration: InputDecoration(
                      hintText: t('voice_prompt_hint'),
                      isDense: true,
                      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(999)),
                    ),
                    onSubmitted: (_) {
                      final p = promptController.text.trim();
                      if (p.isNotEmpty) {
                        promptController.clear();
                        _requestReply(p);
                      }
                    },
                  ),
                ),
                const SizedBox(width: 8),
                IconButton.filled(
                  onPressed: () {
                    final p = promptController.text.trim();
                    if (p.isNotEmpty) {
                      promptController.clear();
                      _requestReply(p);
                    }
                  },
                  icon: AppSvgIcons.icon(
                    AppSvgIcons.arrowUpSendSvg,
                    size: 18,
                    color: scheme.onPrimary,
                  ),
                ),
              ],
            ),
          ),

        // Gemini Live Floating Control Dock
        SafeArea(
          top: false,
          child: Container(
            margin: const EdgeInsets.fromLTRB(14, 2, 14, 10),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: BoxDecoration(
              color: isDark ? const Color(0xFF1C1C22) : scheme.surfaceContainerHigh,
              borderRadius: BorderRadius.circular(999),
              border: Border.all(
                color: isDark
                    ? Colors.white.withValues(alpha: 0.14)
                    : scheme.outlineVariant.withValues(alpha: 0.45),
              ),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                // Mic toggle
                _LiveDockButton(
                  tooltip: listening ? 'Stop mic' : 'Mic',
                  active: listening,
                  activeColor: const Color(0xFF1A73E8),
                  isDark: isDark,
                  onTap: loading
                      ? () {
                          tts.stop();
                          setState(() => loading = false);
                        }
                      : _toggleMic,
                  icon: loading
                      ? Icons.stop_rounded
                      : (listening ? Icons.mic_rounded : Icons.mic_none_rounded),
                ),
                // Camera toggle
                _LiveDockButton(
                  tooltip: t('voice_camera_btn'),
                  active: cameraAttached,
                  activeColor: scheme.primary,
                  isDark: isDark,
                  onTap: _toggleCamera,
                  icon: cameraAttached ? Icons.videocam_rounded : Icons.videocam_outlined,
                ),
                // Share Screen / Screenshot
                _LiveDockButton(
                  tooltip: t('voice_screen_btn'),
                  active: screenshotAttached,
                  activeColor: scheme.primary,
                  isDark: isDark,
                  onTap: _captureScreenForAnalysis,
                  icon: Icons.screen_share_outlined,
                ),
                // Keyboard toggle
                _LiveDockButton(
                  tooltip: t('voice_keyboard_btn'),
                  active: showTextPanel,
                  activeColor: scheme.primary,
                  isDark: isDark,
                  onTap: () => setState(() => showTextPanel = !showTextPanel),
                  icon: Icons.keyboard_outlined,
                ),
                // Red Call End / Disconnect button
                Tooltip(
                  message: t('voice_end_btn'),
                  child: InkWell(
                    customBorder: const CircleBorder(),
                    onTap: _closeVoice,
                    child: Container(
                      width: 44,
                      height: 44,
                      decoration: const BoxDecoration(
                        color: Color(0xFFEA4335),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(Icons.call_end_rounded, size: 21, color: Colors.white),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );

    if (_isFullScreen) {
      return Scaffold(
        backgroundColor: isDark ? const Color(0xFF0E0E12) : scheme.surface,
        body: SafeArea(child: mainContent),
      );
    }

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: Column(
        children: [
          Expanded(
            child: GestureDetector(
              onTap: _closeVoice,
              child: Container(color: Colors.black54),
            ),
          ),
          Container(
            height: screenHeight * 0.62,
            decoration: BoxDecoration(
              color: isDark ? const Color(0xFF141418) : scheme.surface,
              borderRadius: const BorderRadius.vertical(top: Radius.circular(26)),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: .28),
                  blurRadius: 14,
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

class _LiveDockButton extends StatelessWidget {
  const _LiveDockButton({
    required this.tooltip,
    required this.active,
    required this.activeColor,
    required this.isDark,
    required this.onTap,
    required this.icon,
  });

  final String tooltip;
  final bool active;
  final Color activeColor;
  final bool isDark;
  final VoidCallback onTap;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final bg = active
        ? activeColor
        : (isDark ? Colors.white.withValues(alpha: 0.12) : Colors.black.withValues(alpha: 0.07));
    final fg = active ? Colors.white : (isDark ? Colors.white : const Color(0xFF18181B));
    return Tooltip(
      message: tooltip,
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(color: bg, shape: BoxShape.circle),
          child: Icon(icon, size: 21, color: fg),
        ),
      ),
    );
  }
}

class _LiveEqualizerBars extends StatefulWidget {
  const _LiveEqualizerBars({required this.active, required this.color});
  final bool active;
  final Color color;

  @override
  State<_LiveEqualizerBars> createState() => _LiveEqualizerBarsState();
}

class _LiveEqualizerBarsState extends State<_LiveEqualizerBars>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 700),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _ctrl,
      builder: (context, _) {
        final t = widget.active ? _ctrl.value : 0.15;
        final heights = [
          8 + 10 * t,
          10 + 16 * (1 - t),
          12 + 18 * t,
          10 + 14 * (1 - t),
          8 + 10 * t,
        ];
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: heights
              .map(
                (h) => Container(
                  width: 4,
                  height: h,
                  margin: const EdgeInsets.symmetric(horizontal: 2.5),
                  decoration: BoxDecoration(
                    color: widget.color.withValues(alpha: widget.active ? 0.9 : 0.4),
                    borderRadius: BorderRadius.circular(99),
                  ),
                ),
              )
              .toList(growable: false),
        );
      },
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
