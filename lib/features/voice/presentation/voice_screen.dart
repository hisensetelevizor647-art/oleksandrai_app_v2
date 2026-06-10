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

  Future<void> _toggleCamera() async {
    if (cameraAttached) {
      setState(() {
        cameraAttached = false;
        cameraImageBase64 = null;
      });
      return;
    }
    final result = await imagePicker.pickImage(source: ImageSource.camera);
    if (result == null) {
      return;
    }
    final bytes = await result.readAsBytes();
    setState(() {
      cameraAttached = true;
      cameraImageBase64 = base64Encode(bytes);
    });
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
        ref.read(selectedModelProvider),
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
            ultraPowerLevel: ref.read(selectedUltraPowerProvider),
            systemPrompt: CompanyPrompts.compose(
              basePrompt:
                  'Keep responses concise and conversational in voice mode.',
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
          final showFullscreen = value.text.trim().length > 300;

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
                    child: AnimatedSize(
                      duration: const Duration(milliseconds: 180),
                      curve: Curves.easeOutCubic,
                      alignment: Alignment.bottomCenter,
                      child: TextField(
                        controller: promptController,
                        minLines: 1,
                        maxLines: maxLines,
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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(10, 8, 10, 4),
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
              ],
            ),
          ),
          if (showTextPanel) _buildTextPromptPanel(),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        listening ? 'Listening...' : 'Voice mode ready',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      const SizedBox(height: 8),
                      if (subtitlesEnabled)
                        Text(
                          transcript.isEmpty
                              ? 'Tap mic and speak. Subtitles will appear here.'
                              : transcript,
                        ),
                      const SizedBox(height: 10),
                      if (cameraAttached)
                        const ListTile(
                          leading: Icon(Icons.photo_camera_rounded),
                          title: Text('Camera photo attached for analysis'),
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                        ),
                      if (screenshotAttached)
                        ListTile(
                          leading: const Icon(Icons.screenshot_monitor_rounded),
                          title: const Text('Screenshot attached for analysis'),
                          subtitle: screenshotPath == null
                              ? null
                              : Text(
                                  screenshotPath!,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                        ),
                      if (loading)
                        const LinearProgressIndicator()
                      else
                        SelectableText(response),
                    ],
                  ),
                ),
              ),
            ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
              child: Row(
                children: [
                  IconButton.filledTonal(
                    tooltip: 'Close voice',
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close_rounded),
                  ),
                  const SizedBox(width: 8),
                  IconButton.filledTonal(
                    tooltip: 'Analyze screen',
                    onPressed: screenshotCapturing
                        ? null
                        : _captureScreenForAnalysis,
                    icon: Icon(
                      screenshotCapturing
                          ? Icons.hourglass_top_rounded
                          : screenAnalysisEnabled
                          ? Icons.screen_share_rounded
                          : Icons.screen_share,
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.filled(
                    tooltip: listening ? 'Stop mic' : 'Mic',
                    onPressed: _toggleMic,
                    icon: Icon(
                      listening ? Icons.stop_rounded : Icons.mic_rounded,
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.filledTonal(
                    tooltip: cameraAttached ? 'Remove camera photo' : 'Camera',
                    onPressed: _toggleCamera,
                    icon: Icon(
                      cameraAttached
                          ? Icons.photo_camera_rounded
                          : Icons.photo_camera,
                    ),
                  ),
                ],
              ),
            ),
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
