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

  final uiElements = _extractUiElementLogicRecords(fileContents);
  final stateTransitions = _buildStateTransitions(
    modes: modes,
    imageModes: imageModels,
    storageKeys: storageKeys,
  );
  final actionHandlers = _buildActionHandlers(uiElements);
  final modeBehavior = _buildModeBehavior(
    modes: modes,
    imageModes: imageModels,
    uiElements: uiElements,
  );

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
    'heygenDefaults': _extractArrayItems(
      fileContents['index.html'] ?? '',
      'HEYGEN_DEFAULT_API_KEYS',
    ),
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
    'uiElements': uiElements,
    'stateTransitions': stateTransitions,
    'actionHandlers': actionHandlers,
    'modeBehavior': modeBehavior,
  };

  final outManifestPath = p.join(
    projectRoot,
    'assets',
    'parity',
    'web_parity_manifest.json',
  );
  final outMatrixPath = p.join(
    projectRoot,
    'assets',
    'parity',
    'ui_logic_matrix.json',
  );
  final outManifestFile = File(outManifestPath);
  outManifestFile.parent.createSync(recursive: true);
  outManifestFile.writeAsStringSync(
    const JsonEncoder.withIndent('  ').convert(manifest),
  );

  final matrixPayload = <String, dynamic>{
    'generatedAt': DateTime.now().toUtc().toIso8601String(),
    'webRoot': webRoot,
    'records': uiElements,
    'summary': {
      'records': uiElements.length,
      'uniqueActions': actionHandlers.values
          .expand((list) => list)
          .toSet()
          .length,
      'storageKeys': storageKeys.length,
      'modes': modes.length,
      'imageModes': imageModels.length,
    },
  };
  final outMatrixFile = File(outMatrixPath);
  outMatrixFile.parent.createSync(recursive: true);
  outMatrixFile.writeAsStringSync(
    const JsonEncoder.withIndent('  ').convert(matrixPayload),
  );

  stdout.writeln('Generated manifest: $outManifestPath');
  stdout.writeln('Generated matrix:   $outMatrixPath');
  stdout.writeln(
    'Storage keys: ${storageKeys.length}, modes: ${modes.length}, profiles: ${chatProfiles.length}, records: ${uiElements.length}',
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
  final list = keys.toList()..sort();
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
  final list = modes.toList()..sort();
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
  final list = items.toList()..sort();
  return list;
}

Map<String, String> _extractEndpoints(String input) {
  final regex = RegExp(r'''https://[^"'\s)<>`]+''');
  final all = <String>{};
  for (final m in regex.allMatches(input)) {
    var url = m.group(0);
    if (url != null && url.isNotEmpty) {
      if (url.contains(r'${')) {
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

List<Map<String, dynamic>> _extractUiElementLogicRecords(
  Map<String, String> fileContents,
) {
  final records = <Map<String, dynamic>>[];
  final seen = <String>{};

  for (final entry in fileContents.entries) {
    final page = entry.key;
    final content = entry.value;
    final storageKeysForPage = _extractStorageKeys(content);
    final apiCallsForPage = _extractFetchTargets(content);

    final lines = const LineSplitter().convert(content);
    for (var i = 0; i < lines.length; i++) {
      final line = lines[i].trim();
      if (!line.contains('onclick=')) {
        continue;
      }
      final selector = _extractSelectorFromHtmlLine(line, i);
      final action = _extractInlineAction(line);
      if (selector.isEmpty || action.isEmpty) {
        continue;
      }
      final key = '$page|$selector|$action';
      if (seen.contains(key)) {
        continue;
      }
      seen.add(key);
      records.add({
        'page': page,
        'selector': selector,
        'action': action,
        'stateBefore': _inferStateBefore(action),
        'stateAfter': _inferStateAfter(action),
        'storageKeys': storageKeysForPage.take(6).toList(growable: false),
        'apiCalls': apiCallsForPage.take(6).toList(growable: false),
        'flutterTarget': _inferFlutterTarget(selector, action, page),
        'edgeCases': _inferEdgeCases(action),
      });
    }

    for (final listener in _extractEventListeners(content)) {
      final selector = listener.$1;
      final action = listener.$2;
      final key = '$page|$selector|$action';
      if (seen.contains(key)) {
        continue;
      }
      seen.add(key);
      records.add({
        'page': page,
        'selector': selector,
        'action': action,
        'stateBefore': _inferStateBefore(action),
        'stateAfter': _inferStateAfter(action),
        'storageKeys': storageKeysForPage.take(6).toList(growable: false),
        'apiCalls': apiCallsForPage.take(6).toList(growable: false),
        'flutterTarget': _inferFlutterTarget(selector, action, page),
        'edgeCases': _inferEdgeCases(action),
      });
    }

    for (final match
        in RegExp(r'''data-mode="([^"]+)"''').allMatches(content)) {
      final mode = match.group(1)!;
      final selector = '[data-mode="$mode"]';
      final action = 'setMode:$mode';
      final key = '$page|$selector|$action';
      if (seen.contains(key)) {
        continue;
      }
      seen.add(key);
      records.add({
        'page': page,
        'selector': selector,
        'action': action,
        'stateBefore': 'mode != $mode',
        'stateAfter': 'mode == $mode',
        'storageKeys': ['aiMode'],
        'apiCalls': <String>[],
        'flutterTarget': _inferFlutterTarget(selector, action, page),
        'edgeCases': const <String>['mode unavailable'],
      });
    }
  }

  records.sort((a, b) {
    final pageA = (a['page'] ?? '').toString();
    final pageB = (b['page'] ?? '').toString();
    final cmp = pageA.compareTo(pageB);
    if (cmp != 0) {
      return cmp;
    }
    return (a['selector'] ?? '').toString().compareTo(
          (b['selector'] ?? '').toString(),
        );
  });
  return records;
}

Map<String, List<String>> _buildStateTransitions({
  required List<String> modes,
  required List<String> imageModes,
  required List<String> storageKeys,
}) {
  final transitions = <String, List<String>>{
    'aiMode': modes,
    'imageModel': imageModes,
    'theme': const ['light', 'dark', 'system'],
    'ultraPower': const ['ultra', 'high', 'medium', 'low'],
    'assistantMode': const ['false', 'true'],
    'compactMode': const ['false', 'true'],
    'showSubtitles': const ['false', 'true'],
    'interruptionEnabled': const ['false', 'true'],
    'onboardingCompleted': const ['false', 'true'],
    'privacyPolicyAccepted': const ['false', 'true'],
  };

  for (final key in storageKeys) {
    transitions.putIfAbsent(key, () => const <String>['unknown']);
  }

  return transitions;
}

Map<String, List<String>> _buildActionHandlers(List<Map<String, dynamic>> records) {
  final grouped = <String, Set<String>>{};
  for (final record in records) {
    final page = (record['page'] ?? '').toString();
    final action = (record['action'] ?? '').toString();
    if (page.isEmpty || action.isEmpty) {
      continue;
    }
    grouped.putIfAbsent(page, () => <String>{}).add(action);
  }

  final out = <String, List<String>>{};
  for (final entry in grouped.entries) {
    final list = entry.value.toList()..sort();
    out[entry.key] = list;
  }
  return out;
}

Map<String, dynamic> _buildModeBehavior({
  required List<String> modes,
  required List<String> imageModes,
  required List<Map<String, dynamic>> uiElements,
}) {
  final byMode = <String, dynamic>{};
  for (final mode in modes) {
    final modeRecords = uiElements
        .where((record) => (record['action'] ?? '').toString().contains(mode))
        .length;
    byMode[mode] = {
      'uiRecords': modeRecords,
      'entry': 'persist-selection',
      'exit': 'save-state',
      'fallback': 'pro-3',
    };
  }

  return {
    'chatModes': modes,
    'imageModes': imageModes,
    'modes': byMode,
  };
}

List<String> _extractFetchTargets(String content) {
  final urls = <String>{};
  final regex = RegExp(
    r'''fetch\(\s*(?:"([^"]+)"|'([^']+)'|`([^`]+)`)''',
    multiLine: true,
  );
  for (final m in regex.allMatches(content)) {
    final candidate = m.group(1) ?? m.group(2) ?? m.group(3);
    if (candidate == null || candidate.isEmpty) {
      continue;
    }
    if (candidate.startsWith('http')) {
      urls.add(candidate);
    }
  }
  final list = urls.toList()..sort();
  return list;
}

String _extractSelectorFromHtmlLine(String line, int index) {
  final id = RegExp(r'''id="([^"]+)"''').firstMatch(line)?.group(1);
  if (id != null && id.isNotEmpty) {
    return '#$id';
  }
  final dataMode = RegExp(r'''data-mode="([^"]+)"''').firstMatch(line)?.group(1);
  if (dataMode != null && dataMode.isNotEmpty) {
    return '[data-mode="$dataMode"]';
  }
  final cssClass =
      RegExp(r'''class="([^"]+)"''').firstMatch(line)?.group(1)?.split(' ').first;
  if (cssClass != null && cssClass.isNotEmpty) {
    return '.${cssClass.trim()}';
  }
  return 'inline:$index';
}

String _extractInlineAction(String line) {
  final onclick = RegExp(r'''onclick="([^"]+)"''').firstMatch(line)?.group(1);
  if (onclick == null || onclick.isEmpty) {
    return '';
  }
  final normalized = onclick.trim();
  final fn = RegExp(r'''([A-Za-z0-9_]+)\s*\(''').firstMatch(normalized)?.group(1);
  return fn ?? normalized;
}

List<(String, String)> _extractEventListeners(String content) {
  final listeners = <(String, String)>[];

  final idRegex = RegExp(
    r'''getElementById\(\s*['"]([^'"]+)['"]\s*\)\.addEventListener\(\s*['"]([^'"]+)['"]''',
    multiLine: true,
  );
  for (final m in idRegex.allMatches(content)) {
    listeners.add(('#${m.group(1)!}', m.group(2)!));
  }

  final qsRegex = RegExp(
    r'''querySelector\(\s*['"]([^'"]+)['"]\s*\)\.addEventListener\(\s*['"]([^'"]+)['"]''',
    multiLine: true,
  );
  for (final m in qsRegex.allMatches(content)) {
    listeners.add((m.group(1)!, m.group(2)!));
  }

  return listeners;
}

String _inferStateBefore(String action) {
  if (action.toLowerCase().contains('toggle')) {
    return 'flag=false';
  }
  if (action.toLowerCase().contains('setmode') ||
      action.toLowerCase().contains('setaimode')) {
    return 'current mode differs';
  }
  if (action.toLowerCase().contains('signin')) {
    return 'user unauthenticated';
  }
  if (action.toLowerCase().contains('signout')) {
    return 'user authenticated';
  }
  return 'ready';
}

String _inferStateAfter(String action) {
  if (action.toLowerCase().contains('toggle')) {
    return 'flag=true';
  }
  if (action.toLowerCase().contains('setmode') ||
      action.toLowerCase().contains('setaimode')) {
    return 'mode switched';
  }
  if (action.toLowerCase().contains('signin')) {
    return 'user authenticated';
  }
  if (action.toLowerCase().contains('signout')) {
    return 'user unauthenticated';
  }
  if (action.toLowerCase().contains('send')) {
    return 'message dispatched';
  }
  return 'updated';
}

List<String> _inferEdgeCases(String action) {
  if (action.toLowerCase().contains('send')) {
    return const ['empty prompt', 'rate limit', 'network error'];
  }
  if (action.toLowerCase().contains('signin') ||
      action.toLowerCase().contains('signup')) {
    return const ['invalid credentials', 'provider popup blocked'];
  }
  if (action.toLowerCase().contains('generate')) {
    return const ['provider timeout', 'unsafe prompt', 'quota exceeded'];
  }
  return const ['unexpected state'];
}

String _inferFlutterTarget(String selector, String action, String page) {
  final source = '$selector $action $page'.toLowerCase();
  if (source.contains('voice')) {
    return 'VoiceScreen';
  }
  if (source.contains('code')) {
    return 'CodeScreen';
  }
  if (source.contains('learn')) {
    return 'LearnScreen';
  }
  if (source.contains('alexander')) {
    return 'AlexanderScreen';
  }
  if (source.contains('widget') || source.contains('weather') || source.contains('news')) {
    return 'WidgetsScreen';
  }
  if (source.contains('translate')) {
    return 'TranslatorScreen';
  }
  if (source.contains('search')) {
    return 'SearchScreen';
  }
  if (source.contains('image') || source.contains('style')) {
    return 'ImagesScreen';
  }
  if (source.contains('sign') || source.contains('auth')) {
    return 'AuthScreen';
  }
  if (source.contains('history')) {
    return 'HistoryScreen';
  }
  if (source.contains('settings') || source.contains('theme')) {
    return 'SettingsScreen';
  }
  return 'AppShell/ChatScreen';
}
