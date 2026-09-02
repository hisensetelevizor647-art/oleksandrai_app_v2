import 'dart:ui';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/localization/app_strings.dart';
import '../../../core/models/ai_model_profile.dart';
import '../../../core/utils/canvas_exporter.dart';
import '../../../shared/models/app_message.dart';
import '../../../shared/providers/app_bootstrap_provider.dart';
import '../../../shared/providers/message_store_provider.dart';
import '../../../shared/providers/work_threads_provider.dart';
import '../../../shared/widgets/ai_conversation_screen.dart';

enum WorkTab {
  chat,
  agent,
  canvas,
}

class WorkScreen extends ConsumerStatefulWidget {
  const WorkScreen({super.key});

  @override
  ConsumerState<WorkScreen> createState() => _WorkScreenState();
}

class _WorkScreenState extends ConsumerState<WorkScreen> {
  WorkTab activeTab = WorkTab.chat;

  // Canvas State
  final canvasTextController = TextEditingController(
    text: '# Робочий документ OleksandrAi\n\n'
        'Тут зберігаються та редагуються результати роботи ШІ та Агента 4.0.\n\n'
        '## Ключові тези\n'
        '- Ви можете редагувати цей текст у будь-який момент.\n'
        '- Експортуйте результат у формати DOCX, TXT або MD.\n'
        '- Завантажуйте виділені блоки коду в окремі файли.\n\n'
        '```python\n'
        'def process_data(items):\n'
        '    """Обробка даних у безпечному потоковому режимі."""\n'
        '    return [item.strip() for item in items if item]\n'
        '```\n',
  );

  // Agent State
  final agentTaskController = TextEditingController();
  String agentThinkingLevel = 'medium';
  bool agentRunning = false;
  String? agentOutput;
  List<String> agentLogs = [];

  @override
  void initState() {
    super.initState();
    ref.listenManual<AsyncValue<List<AppMessage>>>(workMessageStoreProvider, (
      _,
      next,
    ) async {
      final messages = next.value;
      if (messages == null) {
        return;
      }
      await ref
          .read(workThreadsProvider.notifier)
          .syncFromActiveMessages(messages);
    }, fireImmediately: true);
  }

  @override
  void dispose() {
    canvasTextController.dispose();
    agentTaskController.dispose();
    super.dispose();
  }

  void _sendToCanvas(String text) {
    setState(() {
      canvasTextController.text = text;
      activeTab = WorkTab.canvas;
    });
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Вміст відкрито у вкладці Канвас'),
        duration: Duration(seconds: 2),
      ),
    );
  }

  Future<void> _runAgentTask() async {
    final task = agentTaskController.text.trim();
    if (task.isEmpty || agentRunning) return;

    setState(() {
      agentRunning = true;
      agentOutput = null;
      agentLogs = [
        'Ініціалізація Агента 4.0 (antigravity-preview-05-2026)...',
        'Підключення до віддаленого середовища remote execution...',
      ];
    });

    try {
      await Future.delayed(const Duration(milliseconds: 600));
      if (!mounted) return;
      setState(() {
        agentLogs.add('Аналіз архітектури завдання та планування дій...');
      });

      final client = ref.read(aiProviderClientProvider);
      final agentProfile = AiModelProfile(
        id: 'jules-4',
        displayName: '4.0 Agent',
        provider: AiProvider.gemini,
        modelName: 'antigravity-preview-05-2026',
        temperature: 0.4,
        maxTokens: 16384,
        reasoningEffort: agentThinkingLevel,
      );

      final systemPrompt =
          'You are an autonomous AI Agent 4.0 executing tasks directly in a remote environment. '
          'STRICT RULE: DO NOT use first-person pronouns ("I", "me", "my", "я", "мене", "мій"). '
          'Deliver direct execution results, structured scorecard tables, prioritized fixes, and exact code.';

      final response = await client.sendChat(
        history: const [],
        prompt: task,
        profile: agentProfile,
        systemPrompt: systemPrompt,
        ultraPowerLevel: agentThinkingLevel,
      );

      if (!mounted) return;
      setState(() {
        agentLogs.add('Синтез структурованого звіту завершено.');
        agentOutput = response;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        agentLogs.add('Помилка виконання агента: $e');
        agentOutput = 'Помилка виконання завдання Агентом 4.0:\n$e';
      });
    } finally {
      if (mounted) {
        setState(() => agentRunning = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final language = ref.watch(appLanguageProvider);
    ref.watch(workThreadsProvider);

    return Scaffold(
      extendBody: true,
      body: SafeArea(
        bottom: false,
        child: IndexedStack(
          index: activeTab.index,
          children: [
            // Tab 1: Chat
            _buildChatTab(language),
            // Tab 2: Agent
            _buildAgentTab(),
            // Tab 3: Canvas
            _buildCanvasTab(),
          ],
        ),
      ),
      bottomNavigationBar: _buildIos26BottomBar(),
    );
  }

  Widget _buildChatTab(String language) {
    return Column(
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          color: Theme.of(context).colorScheme.surfaceContainerLowest.withValues(alpha: 0.6),
          child: Row(
            children: [
              Icon(CupertinoIcons.briefcase_fill, size: 16, color: Theme.of(context).colorScheme.primary),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  'Робочий простір з підтримкою MCP та інструментів',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                ),
              ),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                onPressed: () {
                  final msgs = ref.read(workMessageStoreProvider).value ?? [];
                  final lastAssistant = msgs.where((m) => m.role == 'assistant').lastOrNull;
                  if (lastAssistant != null && lastAssistant.content.isNotEmpty) {
                    _sendToCanvas(lastAssistant.content);
                  } else {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Немає останньої відповіді для відправки в Канвас')),
                    );
                  }
                },
                icon: const Icon(CupertinoIcons.arrow_right_to_line, size: 14),
                label: const Text('В Канвас', style: TextStyle(fontSize: 11)),
              ),
            ],
          ),
        ),
        Expanded(
          child: AiConversationScreen(
            title: AppStrings.of('work_title', language),
            storeProvider: workMessageStoreProvider,
            systemPrompt:
                'You are OleksandrAi Work assistant with deep Model Context Protocol (MCP) integration. '
                'Help users automate tasks, analyze data, manage tools, connect APIs, and coordinate work operations.',
            emptyHint: AppStrings.of('work_greeting', language),
            enableTemporaryChat: false,
            enableLearnShortcut: false,
            allowImageGenerationInChat: true,
            customGreeting: AppStrings.of('work_greeting', language),
          ),
        ),
        const SizedBox(height: 72), // padding for floating bar
      ],
    );
  }

  Widget _buildAgentTab() {
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final templates = [
      'Audit https://web.dev for performance, Core Web Vitals, and SEO. Query PageSpeed Insights API for Mobile/Desktop. Check site:web.dev search indexing. Format as side-by-side scorecard table with prioritized fixes.',
      'Analyze payment processing pipeline for race conditions during retry attempts and rewrite transaction locks safely.',
      'Write a three.js script that renders a realistic 3D black hole with accretion disk and gravitational lensing.',
    ];

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
      children: [
        // Header Card
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                scheme.primary.withValues(alpha: isDark ? 0.25 : 0.12),
                scheme.tertiary.withValues(alpha: isDark ? 0.2 : 0.08),
              ],
            ),
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: scheme.primary.withValues(alpha: 0.3)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      color: scheme.primary,
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(CupertinoIcons.bolt_fill, color: Colors.white, size: 20),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const Text(
                              'Агент 4.0',
                              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                            ),
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                              decoration: BoxDecoration(
                                color: scheme.primaryContainer,
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                'antigravity-preview-05-2026',
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.bold,
                                  color: scheme.onPrimaryContainer,
                                ),
                              ),
                            ),
                          ],
                        ),
                        Text(
                          'Автономне виконання в Remote Environment',
                          style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                'Агент самостійно виконує комплексні завдання, проводить технічні аудити, аналізує код на стан перегонів (race conditions) та формує детальні таблиці рішень без зайвих розмов.',
                style: TextStyle(fontSize: 13, color: scheme.onSurfaceVariant),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),

        // Task input
        Card(
          elevation: 0,
          color: scheme.surfaceContainerHigh.withValues(alpha: 0.6),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Завдання для Агента:', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
                const SizedBox(height: 8),
                TextField(
                  controller: agentTaskController,
                  maxLines: 4,
                  minLines: 2,
                  decoration: const InputDecoration(
                    hintText: 'Введіть технічне завдання для автономного агента...',
                    border: InputBorder.none,
                  ),
                ),
                const Divider(),
                Row(
                  children: [
                    const Text('Thinking level:', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                    const SizedBox(width: 8),
                    DropdownButton<String>(
                      value: agentThinkingLevel,
                      isDense: true,
                      underline: const SizedBox(),
                      items: const [
                        DropdownMenuItem(value: 'low', child: Text('Low (швидко)')),
                        DropdownMenuItem(value: 'medium', child: Text('Medium (баланс)')),
                        DropdownMenuItem(value: 'high', child: Text('High (глибоко)')),
                      ],
                      onChanged: (v) {
                        if (v != null) setState(() => agentThinkingLevel = v);
                      },
                    ),
                    const Spacer(),
                    FilledButton.icon(
                      onPressed: agentRunning ? null : _runAgentTask,
                      icon: agentRunning
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                            )
                          : const Icon(CupertinoIcons.play_fill, size: 16),
                      label: Text(agentRunning ? 'Виконується...' : 'Запустити'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 10),

        // Templates
        const Text('Швидкі сценарії агента:', style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold)),
        const SizedBox(height: 8),
        ...templates.map((tpl) => Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: ActionChip(
                backgroundColor: scheme.surfaceContainerHighest.withValues(alpha: 0.5),
                label: Text(tpl, maxLines: 1, overflow: TextOverflow.ellipsis),
                onPressed: () {
                  agentTaskController.text = tpl;
                },
              ),
            )),
        const SizedBox(height: 14),

        // Live logs if running
        if (agentLogs.isNotEmpty) ...[
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: isDark ? Colors.black45 : scheme.surfaceContainerLow,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: scheme.outlineVariant.withValues(alpha: 0.3)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(CupertinoIcons.terminal, size: 16, color: scheme.primary),
                    const SizedBox(width: 8),
                    const Text('Журнал роботи агента:', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                  ],
                ),
                const SizedBox(height: 8),
                ...agentLogs.map((log) => Padding(
                      padding: const EdgeInsets.symmetric(vertical: 2),
                      child: Text(
                        '→ $log',
                        style: TextStyle(
                          fontSize: 12,
                          fontFamily: 'monospace',
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    )),
              ],
            ),
          ),
          const SizedBox(height: 14),
        ],

        // Output Result Card
        if (agentOutput != null) ...[
          Card(
            elevation: 0,
            color: scheme.surfaceContainerLow,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(CupertinoIcons.checkmark_seal_fill, color: scheme.primary, size: 20),
                      const SizedBox(width: 8),
                      const Text(
                        'Результат Агента 4.0',
                        style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                      ),
                      const Spacer(),
                      FilledButton.tonalIcon(
                        onPressed: () => _sendToCanvas(agentOutput!),
                        icon: const Icon(CupertinoIcons.arrow_right_to_line, size: 15),
                        label: const Text('В Канвас'),
                      ),
                    ],
                  ),
                  const Divider(),
                  SelectableText(
                    agentOutput!,
                    style: const TextStyle(fontSize: 14, height: 1.5),
                  ),
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildCanvasTab() {
    final scheme = Theme.of(context).colorScheme;
    final text = canvasTextController.text;
    final codeBlocks = CanvasExporter.extractCodeBlocks(text);

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
      children: [
        // Canvas Header
        Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: scheme.primaryContainer,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(CupertinoIcons.doc_text_viewfinder, color: scheme.primary, size: 22),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Канвас документів та коду', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 17)),
                  Text('${text.length} символів • ${codeBlocks.length} блоків коду',
                      style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant)),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),

        // Export Actions Row
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              FilledButton.tonalIcon(
                onPressed: () async {
                  await Clipboard.setData(ClipboardData(text: text));
                  if (!context.mounted) return;
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Вміст скопійовано у буфер')),
                  );
                },
                icon: const Icon(CupertinoIcons.doc_on_doc, size: 16),
                label: const Text('Копіювати'),
              ),
              const SizedBox(width: 8),
              FilledButton.icon(
                onPressed: () async {
                  final res = await CanvasExporter.exportDocx(text: text);
                  if (!context.mounted) return;
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text(res.message ?? 'DOCX експортовано')),
                  );
                },
                icon: const Icon(CupertinoIcons.doc_fill, size: 16),
                label: const Text('Завантажити DOCX'),
              ),
              const SizedBox(width: 8),
              OutlinedButton.icon(
                onPressed: () async {
                  final res = await CanvasExporter.exportMarkdown(text: text);
                  if (!context.mounted) return;
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text(res.message ?? 'MD експортовано')),
                  );
                },
                icon: const Icon(CupertinoIcons.chevron_left_slash_chevron_right, size: 16),
                label: const Text('MD'),
              ),
              const SizedBox(width: 8),
              OutlinedButton.icon(
                onPressed: () async {
                  final res = await CanvasExporter.exportTxt(text: text);
                  if (!context.mounted) return;
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text(res.message ?? 'TXT збережено')),
                  );
                },
                icon: const Icon(CupertinoIcons.text_quote, size: 16),
                label: const Text('TXT'),
              ),
              const SizedBox(width: 8),
              IconButton(
                tooltip: 'Поділитись',
                onPressed: () => CanvasExporter.shareContent(text: text),
                icon: const Icon(CupertinoIcons.share),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        // Generated code downloads section if any code detected
        if (codeBlocks.isNotEmpty) ...[
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: scheme.surfaceContainerHigh.withValues(alpha: 0.6),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: scheme.primary.withValues(alpha: 0.3)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(CupertinoIcons.chevron_left_slash_chevron_right, color: scheme.primary, size: 18),
                    const SizedBox(width: 8),
                    const Text('Згенерований код готовий до завантаження:', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                  ],
                ),
                const SizedBox(height: 8),
                ...codeBlocks.map((cb) => Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                            decoration: BoxDecoration(
                              color: scheme.primaryContainer,
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              cb.language.toUpperCase(),
                              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11, color: scheme.onPrimaryContainer),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              cb.code.split('\n').first,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 12, fontFamily: 'monospace'),
                            ),
                          ),
                          FilledButton.tonal(
                            onPressed: () async {
                              final res = await CanvasExporter.exportCode(
                                code: cb.code,
                                language: cb.language,
                              );
                              if (!context.mounted) return;
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(content: Text(res.message ?? 'Код збережено')),
                              );
                            },
                            child: Text('Завантажити .${cb.fileExtension}'),
                          ),
                        ],
                      ),
                    )),
              ],
            ),
          ),
          const SizedBox(height: 12),
        ],

        // Canvas Text Editor
        Card(
          elevation: 0,
          color: scheme.surfaceContainerLow,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: TextField(
              controller: canvasTextController,
              maxLines: null,
              keyboardType: TextInputType.multiline,
              decoration: const InputDecoration(
                hintText: 'Редагуйте текст, вставляйте матеріали або пересилайте відповіді сюди...',
                border: InputBorder.none,
              ),
              style: const TextStyle(fontSize: 14, height: 1.5),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildIos26BottomBar() {
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final tabs = [
      (
        tab: WorkTab.chat,
        label: 'Чат',
        icon: CupertinoIcons.chat_bubble_2,
        activeIcon: CupertinoIcons.chat_bubble_2_fill,
      ),
      (
        tab: WorkTab.agent,
        label: 'Агент 4.0',
        icon: CupertinoIcons.bolt_horizontal_circle,
        activeIcon: CupertinoIcons.bolt_horizontal_circle_fill,
      ),
      (
        tab: WorkTab.canvas,
        label: 'Канвас',
        icon: CupertinoIcons.doc_plaintext,
        activeIcon: CupertinoIcons.doc_text_viewfinder,
      ),
    ];

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(999),
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 24, sigmaY: 24),
            child: Container(
              height: 62,
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
              decoration: BoxDecoration(
                color: isDark
                    ? scheme.surfaceContainerHighest.withValues(alpha: 0.68)
                    : scheme.surface.withValues(alpha: 0.82),
                borderRadius: BorderRadius.circular(999),
                border: Border.all(
                  color: scheme.outlineVariant.withValues(alpha: isDark ? 0.35 : 0.45),
                  width: 1,
                ),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: isDark ? 0.3 : 0.1),
                    blurRadius: 18,
                    offset: const Offset(0, 6),
                  ),
                ],
              ),
              child: Row(
                children: tabs.map((item) {
                  final active = activeTab == item.tab;
                  return Expanded(
                    child: InkWell(
                      borderRadius: BorderRadius.circular(999),
                      onTap: () => setState(() => activeTab = item.tab),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 200),
                        curve: Curves.easeOutCubic,
                        decoration: BoxDecoration(
                          color: active
                              ? (isDark
                                  ? scheme.primaryContainer.withValues(alpha: 0.75)
                                  : scheme.primary.withValues(alpha: 0.14))
                              : Colors.transparent,
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Center(
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                active ? item.activeIcon : item.icon,
                                size: 20,
                                color: active ? scheme.primary : scheme.onSurfaceVariant,
                              ),
                              if (active) ...[
                                const SizedBox(width: 6),
                                Text(
                                  item.label,
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w700,
                                    color: scheme.primary,
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                    ),
                  );
                }).toList(growable: false),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
