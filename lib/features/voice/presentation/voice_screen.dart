import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_tts/flutter_tts.dart';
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

  String transcript = '';
  String response = '';

  bool listening = false;
  bool loading = false;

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

  Future<void> _requestReply(String text) async {
    if (loading) {
      return;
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
      final reply = await ref
          .read(aiProviderClientProvider)
          .sendChat(
            history: const [],
            prompt: text,
            profile: model,
            ultraPowerLevel: ref.read(selectedUltraPowerProvider),
            systemPrompt:
                'You are voice mode assistant. Keep responses concise and conversational.',
          );

      setState(() => response = reply);
      await tts.speak(reply);
    } catch (error) {
      setState(() => response = 'Voice request failed: $error');
    } finally {
      setState(() => loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 820),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Card(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.record_voice_over_rounded, size: 48),
                  const SizedBox(height: 12),
                  Text(
                    listening ? 'Listening...' : 'Voice mode ready',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 12),
                  Text(
                    transcript.isEmpty
                        ? 'Tap microphone and speak.'
                        : transcript,
                  ),
                  const SizedBox(height: 16),
                  FilledButton.icon(
                    onPressed: _toggleMic,
                    icon: Icon(
                      listening ? Icons.stop_rounded : Icons.mic_rounded,
                    ),
                    label: Text(listening ? 'Stop' : 'Start Voice Input'),
                  ),
                  const SizedBox(height: 14),
                  if (loading)
                    const CircularProgressIndicator()
                  else
                    SelectableText(response),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
