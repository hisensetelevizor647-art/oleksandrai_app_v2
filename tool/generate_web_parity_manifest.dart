import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

const webFiles = <String>[
  'index.html',
  'code.html',
  'learn.html',
  'voice.html',
  'alexander.html',
  'widgets.html',
  'auth.js',
  'jules-client.js',
  'styles.css',
  'temp.js',
  'temp-chat.html',
];

void main(List<String> args) {
  final projectRoot = Directory.current.path;
  final defaultWebRoot = p.normalize(p.join(projectRoot, '..', '..'));
  final webRoot = args.isNotEmpty ? p.normalize(args.first) : defaultWebRoot;

  final fileContents = <String, String>{};
  for (final relative in webFiles) {
    final fullPath = p.join(webRoot, relative);
    final file = File(fullPath);
    if (file.existsSync()) {
      fileContents[relative] = file.readAsStringSync();
    }
  }

  if (fileContents.isEmpty) {
    final existingManifest = File(
      p.join(projectRoot, 'assets', 'parity', 'web_parity_manifest.json'),
    );
    if (existingManifest.existsSync()) {
      stdout.writeln(
        'No source files found at $webRoot. Keeping existing parity manifest.',
      );
      return;
    }

    stderr.writeln(
      'No source files found and no existing parity manifest. Web root: $webRoot',
    );
    exitCode = 1;
    return;
  }

  final concatenated = fileContents.values.join('\n');
  final constants = _extractConstMap(concatenated);
  final openRouterKey = _extractOpenRouterKey(concatenated);
  final openRouterDesignModel = _extractConstValue(
    concatenated,
    'OPENROUTER_DESIGN_MODEL',
  );
  final siliconFlowFast =
      _extractConstValue(concatenated, 'SILICONFLOW_IMAGE_MODEL_FAST') ??
      'black-forest-labs/FLUX.1-schnell';
  final siliconFlowPro =
      _extractConstValue(concatenated, 'SILICONFLOW_IMAGE_MODEL_PRO') ??
      'black-forest-labs/FLUX.1-dev';
  final siliconFlowUltra =
      _extractConstValue(concatenated, 'SILICONFLOW_IMAGE_MODEL_ULTRA') ??
      'nano-banana-t2i';
  final storageKeys = _extractStorageKeys(concatenated);
  final modes = _extractDataModes(concatenated);
  final imageModels = _extractImageModels(concatenated);
  final endpoints = _extractEndpoints(concatenated);
  final chatProfiles = _extractChatProfiles(fileContents['index.html'] ?? '');
  final openRouterPowerMap =
      _extractOpenRouterPowerMap(fileContents['index.html'] ?? '');
  final uiTokens = _extractUiTokens(fileContents['styles.css'] ?? '');

  final providers = <String, dynamic>{
    'openai': constants['OPENAI_API_KEY'] ?? '',
    'gemini': constants['GEMINI_API_KEY'] ?? '',
    'groq': constants['GROQ_API_KEY'] ?? '',
    'pollinations': constants['POLLINATIONS_API_KEY'] ?? '',
    'openrouter':
        constants['OPENROUTER_API_KEY'] ??
        constants['OPENROUTER_KEY'] ??
        openRouterKey ??
        '',
    'siliconflow': constants['SILICONFLOW_API_KEY'] ?? '',
    'hypereal': constants['HYPEREAL_API_KEY'] ?? '',
    'searchapi': constants['SEARCH_API_KEY'] ?? '',
    'nvidia': constants['NVIDIA_API_KEY'] ?? '',
    'json2video': constants['JSON2VIDEO_API_KEY'] ?? '',
    'heygenDefaults':
        _extractArrayItems(fileContents['index.html'] ?? '', 'HEYGEN_DEFAULT_API_KEYS'),
    'firebase': {
      'apiKey': _extractFirebaseField(fileContents['auth.js'] ?? '', 'apiKey'),
      'authDomain':
          _extractFirebaseField(fileContents['auth.js'] ?? '', 'authDomain'),
      'projectId':
          _extractFirebaseField(fileContents['auth.js'] ?? '', 'projectId'),
      'storageBucket':
          _extractFirebaseField(fileContents['auth.js'] ?? '', 'storageBucket'),
      'messagingSenderId': _extractFirebaseField(
        fileContents['auth.js'] ?? '',
        'messagingSenderId',
      ),
      'appId': _extractFirebaseField(fileContents['auth.js'] ?? '', 'appId'),
    },
  };

  final modeRouting = <String, dynamic>{
    'chatModes': modes,
    'imageModes': imageModels,
    'imageModelMap': {
      'fast': siliconFlowFast,
      'pro': siliconFlowPro,
      'ultra': siliconFlowUltra,
    },
    'openRouterPower': openRouterPowerMap,
    'openRouterDesignModel':
        openRouterDesignModel ?? 'nousresearch/hermes-3-llama-3.1-405b:free',
    'groqModelRouting': {
      'pro-3': 'meta-llama/llama-4-scout-17b-16e-instruct',
      'fast-3': 'qwen/qwen3-32b',
      'thinking-3': 'openai/gpt-oss-120b',
      'jules': 'meta-llama/llama-4-scout-17b-16e-instruct',
    },
    'pollinationsModelRouting': {
      'pro': 'kimi',
      'flash': 'deepseek',
      'thinking': 'openai',
      'search': 'sonar-reasoning',
    },
    'legacyModeMap': {
      'pro': 'pro-3',
      'flash': 'fast-3',
      'thinking': 'thinking-3',
    },
  };

  final manifest = <String, dynamic>{
    'generatedAt': DateTime.now().toUtc().toIso8601String(),
    'webRoot': webRoot,
    'providers': providers,
    'endpoints': endpoints,
    'modelProfiles': chatProfiles,
    'modeRouting': modeRouting,
    'storageKeys': storageKeys,
    'uiTokens': uiTokens,
    'featureFlags': {
      'videoGenEnabledDefaultTrue': true,
      'auraEnabledDefaultFalse': false,
      'privacyPolicyVersion':
          constants['PRIVACY_POLICY_VERSION'] ?? '2026-03-privacy-v1',
      'usageFreeLimit': 10,
    },
  };

  final outPath = p.join(
    projectRoot,
    'assets',
    'parity',
    'web_parity_manifest.json',
  );
  final outFile = File(outPath);
  outFile.parent.createSync(recursive: true);
  outFile.writeAsStringSync(const JsonEncoder.withIndent('  ').convert(manifest));

  stdout.writeln('Generated manifest: $outPath');
  stdout.writeln(
    'Storage keys: ${storageKeys.length}, modes: ${modes.length}, profiles: ${chatProfiles.length}',
  );
}

Map<String, String> _extractConstMap(String input) {
  final regex = RegExp(r'''const\s+([A-Z0-9_]+)\s*=\s*([^;]+);''');
  final map = <String, String>{};
  for (final m in regex.allMatches(input)) {
    final name = m.group(1)!;
    var rawValue = m.group(2)!.trim();
    if (rawValue.startsWith("'") && rawValue.endsWith("'")) {
      rawValue = rawValue.substring(1, rawValue.length - 1);
    } else if (rawValue.startsWith('"') && rawValue.endsWith('"')) {
      rawValue = rawValue.substring(1, rawValue.length - 1);
    }
    map.putIfAbsent(name, () => rawValue);
  }
  return map;
}

List<String> _extractStorageKeys(String input) {
  final regex = RegExp(
    r'''localStorage\.(?:getItem|setItem|removeItem)\((?:"([^"]+)"|'([^']+)')''',
  );
  final keys = <String>{};
  for (final m in regex.allMatches(input)) {
    final key = m.group(1) ?? m.group(2);
    if (key != null && key.isNotEmpty) {
      keys.add(key);
    }
  }
  final list = keys.toList();
  list.sort();
  return list;
}

List<String> _extractDataModes(String input) {
  final regex = RegExp(r'''data-mode="([^"]+)"''');
  final modes = <String>{};
  for (final m in regex.allMatches(input)) {
    final mode = m.group(1);
    if (mode != null && mode.isNotEmpty) {
      modes.add(mode);
    }
  }
  final list = modes.toList();
  list.sort();
  return list;
}

List<String> _extractImageModels(String input) {
  final regex = RegExp(r'''data-image-model="([^"]+)"''');
  final items = <String>{};
  for (final m in regex.allMatches(input)) {
    final item = m.group(1);
    if (item != null && item.isNotEmpty) {
      items.add(item);
    }
  }
  final list = items.toList();
  list.sort();
  return list;
}

Map<String, String> _extractEndpoints(String input) {
  final regex = RegExp(r'''https://[^"'\s)<>`]+''');
  final all = <String>{};
  for (final m in regex.allMatches(input)) {
    var url = m.group(0);
    if (url != null && url.isNotEmpty) {
      if (url.contains('\${')) {
        continue;
      }
      url = url
          .replaceAll('`', '')
          .replaceAll("',", '')
          .replaceAll('",', '')
          .replaceAll(',`', '')
          .trim();
      all.add(url);
    }
  }

  final normalized = <String, String>{
    'groqChat': _pick(all, 'api.groq.com/openai/v1/chat/completions'),
    'groqTranscribe': _pick(all, 'api.groq.com/openai/v1/audio/transcriptions'),
    'pollinationsChat': _pick(all, 'gen.pollinations.ai/v1/chat/completions'),
    'pollinationsText': _pick(all, 'text.pollinations.ai'),
    'geminiGenerateContent':
        'https://generativelanguage.googleapis.com/v1beta/models/{model}:generateContent?key={key}',
    'openRouterChat': _pick(all, 'openrouter.ai/api/v1/chat/completions'),
    'nvidiaChat': _pick(all, 'integrate.api.nvidia.com/v1/chat/completions'),
    'searchApi': _pick(all, 'www.searchapi.io/api/v1/search'),
    'siliconFlowImage': _pick(all, 'api.siliconflow.com/v1/images/generations'),
    'hyperealImage': _pick(all, 'api.hypereal.cloud/api/v1/images/generate'),
    'json2videoV2': _pick(all, 'api.json2video.com/v2/movies'),
    'json2videoV1': _pick(all, 'api.json2video.com/v1/movies'),
    'heygenBase': _pick(all, 'api.heygen.com/v3'),
    'julesBase': _pick(all, 'jules.googleapis.com/v1alpha'),
    'stitchMcp': _pick(all, 'stitch.googleapis.com/mcp'),
    'openMeteo': 'https://api.open-meteo.com/v1/forecast',
    'nominatimSearch': 'https://nominatim.openstreetmap.org/search',
    'nominatimReverse': 'https://nominatim.openstreetmap.org/reverse',
    'rss2json': 'https://api.rss2json.com/v1/api.json',
  };

  normalized.removeWhere((_, value) => value.isEmpty);
  return normalized;
}

String _pick(Set<String> all, String contains) {
  for (final url in all) {
    if (url.contains(contains)) {
      return url;
    }
  }
  return '';
}

Map<String, dynamic> _extractChatProfiles(String input) {
  final blockRegex = RegExp(
    r'''CHAT_MODEL_PROFILES\s*=\s*Object\.freeze\(\{([\s\S]*?)\}\);''',
    multiLine: true,
  );
  final block = blockRegex.firstMatch(input)?.group(1) ?? '';
  final entryRegex = RegExp(
    r''''([^']+)'\s*:\s*\{\s*model:\s*'([^']+)'\s*,\s*temperature:\s*([0-9.]+)\s*,\s*maxTokens:\s*(\d+)\s*\}''',
  );

  final map = <String, dynamic>{};
  for (final m in entryRegex.allMatches(block)) {
    final id = m.group(1)!;
    map[id] = {
      'model': m.group(2)!,
      'temperature': double.tryParse(m.group(3) ?? '0.7') ?? 0.7,
      'maxTokens': int.tryParse(m.group(4) ?? '4096') ?? 4096,
    };
  }
  return map;
}

Map<String, String> _extractOpenRouterPowerMap(String input) {
  final blockRegex = RegExp(
    r'''OPENROUTER_MODELS_BY_POWER\s*=\s*Object\.freeze\(\{([\s\S]*?)\}\);''',
    multiLine: true,
  );
  final block = blockRegex.firstMatch(input)?.group(1) ?? '';
  final entryRegex = RegExp(r"(ultra|high|medium|low)\s*:\s*'([^']+)'");
  final map = <String, String>{};
  for (final m in entryRegex.allMatches(block)) {
    map[m.group(1)!] = m.group(2)!;
  }
  return map;
}

Map<String, String> _extractUiTokens(String styles) {
  final rootRegex = RegExp(r''':root\s*\{([\s\S]*?)\}''', multiLine: true);
  final root = rootRegex.firstMatch(styles)?.group(1) ?? '';
  final varRegex = RegExp(r'''--([a-zA-Z0-9-]+)\s*:\s*([^;]+);''');
  final map = <String, String>{};
  for (final m in varRegex.allMatches(root)) {
    map[m.group(1)!] = m.group(2)!.trim();
  }
  return map;
}

List<String> _extractArrayItems(String input, String constName) {
  final regex = RegExp('$constName\\s*=\\s*\\[([\\s\\S]*?)\\];', multiLine: true);
  final block = regex.firstMatch(input)?.group(1) ?? '';
  final itemRegex = RegExp(r''''([^']+)'|"([^"]+)"''');
  final items = <String>[];
  for (final m in itemRegex.allMatches(block)) {
    final item = m.group(1) ?? m.group(2);
    if (item != null && item.isNotEmpty) {
      items.add(item);
    }
  }
  return items;
}

String _extractFirebaseField(String authJs, String field) {
  final regex = RegExp('$field\\s*:\\s*"([^"]*)"');
  return regex.firstMatch(authJs)?.group(1) ?? '';
}

String? _extractConstValue(String input, String name) {
  final regex = RegExp('$name\\s*=\\s*[\'"]([^\'"]+)[\'"]');
  return regex.firstMatch(input)?.group(1);
}

String? _extractOpenRouterKey(String input) {
  final regex = RegExp(
    r'''getOpenRouterApiKey\s*=\s*\(\)\s*=>\s*['"]([^'"]+)['"]''',
    multiLine: true,
  );
  return regex.firstMatch(input)?.group(1);
}
