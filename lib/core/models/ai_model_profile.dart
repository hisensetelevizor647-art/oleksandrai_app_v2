import '../parity/web_parity_manifest.dart';

enum AiProvider {
  openai,
  gemini,
  groq,
  pollinations,
  openrouter,
  siliconFlow,
  hypereal,
  heygen,
  nvidia,
}

class AiModelProfile {
  const AiModelProfile({
    required this.id,
    required this.displayName,
    required this.provider,
    required this.modelName,
    required this.temperature,
    required this.maxTokens,
    this.reasoningEffort,
  });

  final String id;
  final String displayName;
  final AiProvider provider;
  final String modelName;
  final double temperature;
  final int maxTokens;
  final String? reasoningEffort;

  static const fallbackProfiles = <AiModelProfile>[
    AiModelProfile(
      id: 'ultra-4',
      displayName: '4.0 ultra',
      provider: AiProvider.gemini,
      modelName: 'gemini-helium',
      temperature: 0.7,
      maxTokens: 16384,
      reasoningEffort: 'high',
    ),
    AiModelProfile(
      id: 'pro-4',
      displayName: '4.0 pro',
      provider: AiProvider.openrouter,
      modelName: 'google/gemma-4-31b-it:free',
      temperature: 0.6,
      maxTokens: 8192,
      reasoningEffort: 'default',
    ),
    AiModelProfile(
      id: 'fast-4',
      displayName: '4.0 fast',
      provider: AiProvider.openrouter,
      modelName: 'google/gemma-4-26b-a4b-it:free',
      temperature: 0.6,
      maxTokens: 8192,
    ),
    AiModelProfile(
      id: 'thinking-4',
      displayName: '4.0 thinking',
      provider: AiProvider.openrouter,
      modelName: 'nvidia/nemotron-3-nano-omni-30b-a3b-reasoning:free',
      temperature: 1,
      maxTokens: 16384,
      reasoningEffort: 'medium',
    ),
    AiModelProfile(
      id: 'jules-4',
      displayName: '4.0 Agent',
      provider: AiProvider.gemini,
      modelName: 'gemini-2.5-pro',
      temperature: 0.5,
      maxTokens: 16384,
      reasoningEffort: 'medium',
    ),
    AiModelProfile(
      id: 'design-1-3',
      displayName: 'design 1.3',
      provider: AiProvider.openrouter,
      modelName: 'z-ai/glm-5.3:free',
      temperature: 0.6,
      maxTokens: 8192,
    ),
    AiModelProfile(
      id: 'pro-3',
      displayName: '3.0 Pro',
      provider: AiProvider.groq,
      modelName: 'qwen/qwen3.6-27b',
      temperature: 0.6,
      maxTokens: 4096,
      reasoningEffort: 'default',
    ),
    AiModelProfile(
      id: 'fast-3',
      displayName: '3.0 Fast',
      provider: AiProvider.groq,
      modelName: 'qwen/qwen3-32b',
      temperature: 0.6,
      maxTokens: 4096,
    ),
    AiModelProfile(
      id: 'thinking-3',
      displayName: '3.0 Thinking',
      provider: AiProvider.groq,
      modelName: 'openai/gpt-oss-120b',
      temperature: 1,
      maxTokens: 8192,
      reasoningEffort: 'medium',
    ),
    AiModelProfile(
      id: 'ultra-3',
      displayName: '3.0 Ultra',
      provider: AiProvider.openrouter,
      modelName: 'openai/gpt-oss-120b:free',
      temperature: 0.7,
      maxTokens: 8192,
    ),
    AiModelProfile(
      id: 'jules',
      displayName: '3.0 Agent',
      provider: AiProvider.groq,
      modelName: 'qwen/qwen3.6-27b',
      temperature: 0.6,
      maxTokens: 4096,
      reasoningEffort: 'default',
    ),
    AiModelProfile(
      id: 'design-1-2',
      displayName: 'Design 1.2',
      provider: AiProvider.openrouter,
      modelName: 'nousresearch/hermes-3-llama-3.1-405b:free',
      temperature: 0.6,
      maxTokens: 8192,
    ),
    AiModelProfile(
      id: 'pro',
      displayName: 'Pro',
      provider: AiProvider.pollinations,
      modelName: 'kimi',
      temperature: 0.7,
      maxTokens: 4096,
    ),
    AiModelProfile(
      id: 'flash',
      displayName: 'Flash',
      provider: AiProvider.pollinations,
      modelName: 'deepseek',
      temperature: 0.5,
      maxTokens: 4096,
    ),
    AiModelProfile(
      id: 'thinking',
      displayName: 'Thinking',
      provider: AiProvider.pollinations,
      modelName: 'openai',
      temperature: 1,
      maxTokens: 4096,
    ),
  ];

  static List<AiModelProfile> fromManifest(WebParityManifest manifest) {
    final entries = manifest.modelProfiles.entries.toList()
      ..sort((a, b) => _modeOrder(a.key).compareTo(_modeOrder(b.key)));
    if (entries.isEmpty) {
      return fallbackProfiles;
    }

    return entries
        .map((entry) {
          final id = entry.key;
          final source = entry.value;
          return AiModelProfile(
            id: id,
            displayName: _displayName(id),
            provider: _providerForMode(id),
            modelName: source.model,
            temperature: source.temperature,
            maxTokens: source.maxTokens,
            reasoningEffort: id.contains('thinking') ? 'medium' : null,
          );
        })
        .toList(growable: false);
  }

  static AiModelProfile byId(String id, {List<AiModelProfile>? profiles}) {
    final source = profiles ?? fallbackProfiles;
    return source.firstWhere(
      (profile) => profile.id == id,
      orElse: () => source.first,
    );
  }

  static AiProvider _providerForMode(String mode) {
    switch (mode) {
      case 'ultra-4':
      case 'jules-4':
        return AiProvider.gemini;
      case 'pro-4':
      case 'fast-4':
      case 'thinking-4':
      case 'design-1-3':
      case 'ultra-3':
      case 'design-1-2':
        return AiProvider.openrouter;
      case 'pro-3':
      case 'fast-3':
      case 'thinking-3':
      case 'jules':
        return AiProvider.groq;
      case 'pro':
      case 'flash':
      case 'thinking':
        return AiProvider.pollinations;
      default:
        return AiProvider.openrouter;
    }
  }

  static String _displayName(String mode) {
    switch (mode) {
      case 'ultra-4':
        return '4.0 ultra';
      case 'pro-4':
        return '4.0 pro';
      case 'fast-4':
        return '4.0 fast';
      case 'thinking-4':
        return '4.0 thinking';
      case 'jules-4':
        return '4.0 Agent';
      case 'design-1-3':
        return 'design 1.3';
      case 'pro-3':
        return '3.0 Pro';
      case 'fast-3':
        return '3.0 Fast';
      case 'thinking-3':
        return '3.0 Thinking';
      case 'ultra-3':
        return '3.0 Ultra';
      case 'jules':
        return '3.0 Agent';
      case 'design-1-2':
        return 'Design 1.2';
      case 'pro':
        return 'Pro';
      case 'flash':
        return 'Flash';
      case 'thinking':
        return 'Thinking';
      default:
        return mode;
    }
  }

  static int _modeOrder(String mode) {
    const ordered = <String>[
      'ultra-4',
      'pro-4',
      'fast-4',
      'thinking-4',
      'jules-4',
      'design-1-3',
      'pro-3',
      'fast-3',
      'thinking-3',
      'ultra-3',
      'jules',
      'design-1-2',
      'pro',
      'flash',
      'thinking',
    ];
    final index = ordered.indexOf(mode);
    if (index == -1) {
      return 1000;
    }
    return index;
  }
}
