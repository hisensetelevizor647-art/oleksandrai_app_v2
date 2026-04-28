import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:image_picker/image_picker.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:speech_to_text/speech_to_text.dart';

import '../../../core/models/ai_model_profile.dart';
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
  bool screenAnalysisEnabled = false;

  @override
  void initState() {
    super.initState();
    tts.setSpeechRate(0.46);
    tts.setPitch(1.0);
  }

  @override
  void dispose() {
    speech.stop();
    tts.stop();
    promptController.dispose();
    super.dispose();
  }

  Future<void> _toggleMic() async {
    if (listening) {
      await speech.stop();
      setState(() => listening = false);
      return;
    }

    final status = await Permission.microphone.request();
    if (!status.isGranted) {
      return;
    }

    final available = await speech.initialize();
    if (!available) {
      return;
    }

    setState(() {
      transcript = '';
      listening = true;
    });

    speech.listen(
      localeId: 'uk_UA',
      onResult: (result) {
        setState(() {
          transcript = result.recognizedWords;
          listening = !result.finalResult;
        });

        if (result.finalResult && transcript.trim().isNotEmpty) {
          _requestReply(transcript.trim());
        }
      },
    );
  }

  Future<void> _toggleCamera() async {
    if (cameraAttached) {
      setState(() => cameraAttached = false);
      return;
    }
    final result = await imagePicker.pickImage(source: ImageSource.camera);
    if (result == null) {
      return;
    }
    setState(() => cameraAttached = true);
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
      final prompt =
          '$text\n\nVoice settings:\nsubtitles=$subtitlesEnabled\nscreen_analysis=$screenAnalysisEnabled\ncamera_attached=$cameraAttached';
      final reply = await ref
          .read(aiProviderClientProvider)
          .sendChat(
            history: const [],
            prompt: prompt,
            profile: model,
            ultraPowerLevel: ref.read(selectedUltraPowerProvider),
            systemPrompt:
                'You are voice mode assistant. Keep responses concise and conversational.',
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
                        ? Icons.record_voice_over_rounded
                        : Icons.record_voice_over_outlined,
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
          if (showTextPanel)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: promptController,
                      decoration: const InputDecoration(
                        hintText: 'Type prompt in voice mode...',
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
            ),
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
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => Navigator.of(context).pop(),
                      icon: const Icon(Icons.close_rounded),
                      label: const Text('Close voice'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => setState(
                        () => screenAnalysisEnabled = !screenAnalysisEnabled,
                      ),
                      icon: Icon(
                        screenAnalysisEnabled
                            ? Icons.screen_share_rounded
                            : Icons.screen_share_outlined,
                      ),
                      label: const Text('Analyze screen'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: _toggleMic,
                      icon: Icon(
                        listening ? Icons.stop_rounded : Icons.mic_rounded,
                      ),
                      label: Text(listening ? 'Stop mic' : 'Mic'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _toggleCamera,
                      icon: Icon(
                        cameraAttached
                            ? Icons.photo_camera_rounded
                            : Icons.photo_camera_outlined,
                      ),
                      label: Text(cameraAttached ? 'Remove cam' : 'Camera'),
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
