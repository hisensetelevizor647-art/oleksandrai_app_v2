import 'dart:io';
import 'dart:ui' show ImageFilter;
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../../../core/localization/app_strings.dart';
import '../../../core/utils/canvas_exporter.dart';
import '../../../shared/models/app_message.dart';
import '../../../shared/providers/app_bootstrap_provider.dart';
import '../../../shared/providers/message_store_provider.dart';
import '../../../shared/providers/work_threads_provider.dart';
import '../../../shared/widgets/ai_conversation_screen.dart';
import '../../../shared/widgets/oa_icons.dart';
import '../../../shared/widgets/rich_markdown_text.dart';
import 'mcp_app_host_widget.dart';

enum WorkTab {
  chat,
  history,
  canvas,
}

class WorkConnectorItem {
  final String id;
  final String name;
  final String description;
  final IconData icon;

  const WorkConnectorItem({
    required this.id,
    required this.name,
    required this.description,
    required this.icon,
  });
}

const _allWorkConnectors = <WorkConnectorItem>[
  WorkConnectorItem(
    id: 'files',
    name: 'Локальні файли та документи',
    description: 'Читання, парсинг та аналіз локальних директорій',
    icon: CupertinoIcons.folder_fill,
  ),
  WorkConnectorItem(
    id: 'terminal',
    name: 'Термінал та CLI команди',
    description: 'Виконання безпечних системних інструкцій та скриптів',
    icon: Icons.terminal_rounded,
  ),
  WorkConnectorItem(
    id: 'web_search',
    name: 'Пошук в інтернеті',
    description: 'Отримання актуальних даних та документації в реальному часі',
    icon: CupertinoIcons.globe,
  ),
  WorkConnectorItem(
    id: 'github',
    name: 'GitHub репозиторій',
    description: 'Синхронізація гілок, створення комітів та робота з PR',
    icon: CupertinoIcons.chevron_left_slash_chevron_right,
  ),
  WorkConnectorItem(
    id: 'mcp',
    name: 'MCP Server (Protocol)',
    description: 'Підключення сторонніх інструментів через протокол MCP',
    icon: CupertinoIcons.layers_alt_fill,
  ),
  WorkConnectorItem(
    id: 'database',
    name: 'База даних / SQL',
    description: 'Аналіз структури таблиць та виконання SQL запитів',
    icon: CupertinoIcons.circle_grid_hex_fill,
  ),
  WorkConnectorItem(
    id: 'figma',
    name: 'Figma & Design UI',
    description: 'Імпорт макетів дизайну та UI компонентів',
    icon: CupertinoIcons.paintbrush_fill,
  ),
  WorkConnectorItem(
    id: 'cloud_drive',
    name: 'Google Drive / Хмара',
    description: 'Синхронізація файлів та збереження звітів',
    icon: CupertinoIcons.cloud_fill,
  ),
];

class WorkScreen extends ConsumerStatefulWidget {
  const WorkScreen({super.key});

  @override
  ConsumerState<WorkScreen> createState() => _WorkScreenState();
}

class _WorkScreenState extends ConsumerState<WorkScreen> {
  WorkTab activeTab = WorkTab.chat;

  static const String _chatBubbleSvg =
      '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M2.992 16.342a2 2 0 0 1 .094 1.167l-1.065 3.29a1 1 0 0 0 1.236 1.168l3.413-.998a2 2 0 0 1 1.099.092 10 10 0 1 0-4.777-4.719"/></svg>';

  // Canvas State
  final canvasTextController = TextEditingController(
    text: '# Робочий документ OleksandrAi\n\n'
        'Тут зберігаються та редагуються результати роботи ШІ та Агента 4.0.\n\n'
        '## Ключові тези\n'
        '- Редагуйте цей текст у будь-який момент.\n'
        '- Експортуйте результат у формати DOCX, TXT, MD, HTML або ZIP.\n'
        '- Завантажуйте виділені блоки коду в окремі файли.\n\n'
        '```python\n'
        'def process_data(items):\n'
        '    """Обробка даних у безпечному потоковому режимі."""\n'
        '    return [item.strip() for item in items if item]\n'
        '```\n',
  );

  // Connectors State
  Set<String> _enabledConnectors = {'files', 'terminal', 'web_search', 'github'};

  @override
  void initState() {
    super.initState();
    _loadConnectors();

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

  Future<void> _loadConnectors() async {
    try {
      final storage = ref.read(appStorageProvider);
      final saved = await storage.getStringList('oa_work_connectors');
      if (saved.isNotEmpty && mounted) {
        setState(() => _enabledConnectors = saved.toSet());
      }
    } catch (_) {}
  }

  Future<void> _saveConnectors(Set<String> connectors) async {
    setState(() => _enabledConnectors = connectors);
    try {
      final storage = ref.read(appStorageProvider);
      await storage.setStringList('oa_work_connectors', connectors.toList());
    } catch (_) {}
  }

  @override
  void dispose() {
    canvasTextController.dispose();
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

  void _openConnectorsDialog(BuildContext context) {
    final tempEnabled = Set<String>.from(_enabledConnectors);

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) {
          final scheme = Theme.of(ctx).colorScheme;
          final isDark = Theme.of(ctx).brightness == Brightness.dark;

          return Container(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.sizeOf(ctx).height * 0.8,
            ),
            margin: const EdgeInsets.fromLTRB(12, 0, 12, 16),
            decoration: BoxDecoration(
              color: isDark
                  ? scheme.surface.withValues(alpha: 0.94)
                  : scheme.surface.withValues(alpha: 0.96),
              borderRadius: BorderRadius.circular(28),
              border: Border.all(
                color: isDark
                    ? Colors.white.withValues(alpha: 0.18)
                    : Colors.black.withValues(alpha: 0.12),
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: isDark ? 0.5 : 0.15),
                  blurRadius: 32,
                  offset: const Offset(0, 10),
                ),
              ],
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(28),
              child: BackdropFilter(
                filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 40,
                      height: 4,
                      margin: const EdgeInsets.only(top: 10, bottom: 6),
                      decoration: BoxDecoration(
                        color: scheme.onSurfaceVariant.withValues(alpha: 0.3),
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(18, 4, 14, 8),
                      child: Row(
                        children: [
                          OaIcons.icon(OaIcons.link, size: 20, color: scheme.onSurface),
                          const SizedBox(width: 8),
                          Text(
                            'Конектори для роботи Work',
                            style: Theme.of(ctx).textTheme.titleMedium?.copyWith(
                                  fontWeight: FontWeight.bold,
                                ),
                          ),
                          const Spacer(),
                          IconButton(
                            icon: OaIcons.icon(OaIcons.close, size: 18, color: scheme.onSurface),
                            onPressed: () => Navigator.of(ctx).pop(),
                          ),
                        ],
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 2),
                      child: Text(
                        'Оберіть галочками інструменти та сервіси, які підключаються для виконання завдань у Work:',
                        style: TextStyle(fontSize: 13, color: scheme.onSurfaceVariant),
                      ),
                    ),
                    const SizedBox(height: 8),
                    const Divider(height: 1),
                    Flexible(
                      child: ListView.builder(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        shrinkWrap: true,
                        itemCount: _allWorkConnectors.length,
                        itemBuilder: (ctx, index) {
                          final item = _allWorkConnectors[index];
                          final isChecked = tempEnabled.contains(item.id);

                          return CheckboxListTile(
                            value: isChecked,
                            activeColor: scheme.primary,
                            title: Text(
                              item.name,
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: isChecked ? FontWeight.bold : FontWeight.w500,
                              ),
                            ),
                            subtitle: Text(
                              item.description,
                              style: TextStyle(fontSize: 11.5, color: scheme.onSurfaceVariant),
                            ),
                            secondary: Container(
                              padding: const EdgeInsets.all(8),
                              decoration: BoxDecoration(
                                color: isChecked
                                    ? scheme.primaryContainer.withValues(alpha: 0.5)
                                    : scheme.surfaceContainerHighest.withValues(alpha: 0.4),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Icon(
                                item.icon,
                                size: 18,
                                color: isChecked ? scheme.primary : scheme.onSurfaceVariant,
                              ),
                            ),
                            onChanged: (val) {
                              setSheetState(() {
                                if (val == true) {
                                  tempEnabled.add(item.id);
                                } else {
                                  tempEnabled.remove(item.id);
                                }
                              });
                            },
                          );
                        },
                      ),
                    ),
                    const Divider(height: 1),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
                      child: Row(
                        children: [
                          Text(
                            'Обрано: ${tempEnabled.length} з ${_allWorkConnectors.length}',
                            style: TextStyle(fontSize: 13, color: scheme.onSurfaceVariant),
                          ),
                          const Spacer(),
                          FilledButton(
                            onPressed: () {
                              _saveConnectors(tempEnabled);
                              Navigator.of(ctx).pop();
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text('Підключено ${tempEnabled.length} конекторів для Work'),
                                ),
                              );
                            },
                            child: const Text('Зберегти'),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  void _showRenameDialog(BuildContext context, String threadId, String currentTitle) {
    final controller = TextEditingController(text: currentTitle);

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Перейменувати проект'),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: const InputDecoration(
            labelText: 'Назва проекту',
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Скасувати'),
          ),
          FilledButton(
            onPressed: () {
              final newTitle = controller.text.trim();
              if (newTitle.isNotEmpty) {
                ref.read(workThreadsProvider.notifier).renameThread(threadId, newTitle);
              }
              Navigator.of(ctx).pop();
            },
            child: const Text('Зберегти'),
          ),
        ],
      ),
    );
  }

  void _showDownloadFormatDialog(BuildContext context, String text, List<ExtractedCodeBlock> codeBlocks) {
    final scheme = Theme.of(context).colorScheme;
    final hasCode = codeBlocks.isNotEmpty || text.contains('<html') || text.contains('```');

    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        margin: const EdgeInsets.fromLTRB(12, 0, 12, 20),
        decoration: BoxDecoration(
          color: Theme.of(ctx).colorScheme.surface,
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: scheme.outlineVariant.withValues(alpha: 0.3)),
        ),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  OaIcons.icon(OaIcons.export, size: 20, color: scheme.onSurface),
                  const SizedBox(width: 8),
                  Text(
                    'Оберіть формат завантаження',
                    style: Theme.of(ctx).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              ListTile(
                leading: OaIcons.icon(OaIcons.canvas, size: 20, color: Colors.blue),
                title: const Text('Microsoft Word (.docx)'),
                subtitle: const Text('Повний документ із заголовками та форматуванням'),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                onTap: () async {
                  Navigator.of(ctx).pop();
                  final res = await CanvasExporter.exportDocx(text: text);
                  if (!context.mounted) return;
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text(res.message ?? 'DOCX збережено')),
                  );
                },
              ),
              ListTile(
                leading: OaIcons.icon(OaIcons.codeEditor, size: 20, color: Colors.purple),
                title: const Text('Markdown (.md)'),
                subtitle: const Text('Структурований текстовий документ Markdown'),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                onTap: () async {
                  Navigator.of(ctx).pop();
                  final res = await CanvasExporter.exportMarkdown(text: text);
                  if (!context.mounted) return;
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text(res.message ?? 'MD збережено')),
                  );
                },
              ),
              ListTile(
                leading: OaIcons.icon(OaIcons.files, size: 20, color: Colors.orange),
                title: const Text('Текстовий файл (.txt)'),
                subtitle: const Text('Простий текст без форматування'),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                onTap: () async {
                  Navigator.of(ctx).pop();
                  final res = await CanvasExporter.exportTxt(text: text);
                  if (!context.mounted) return;
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text(res.message ?? 'TXT збережено')),
                  );
                },
              ),
              if (hasCode) ...[
                ListTile(
                  leading: OaIcons.icon(OaIcons.fastResearch, size: 20, color: Colors.teal),
                  title: const Text('Веб-сторінка HTML (.html)'),
                  subtitle: const Text('Готова сторінка для відкриття у будь-якому браузері'),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  onTap: () async {
                    Navigator.of(ctx).pop();
                    final html = CanvasExporter.buildPreviewHtml(text: text, codeBlocks: codeBlocks);
                    final res = await CanvasExporter.exportHtml(htmlContent: html);
                    if (!context.mounted) return;
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text(res.message ?? 'HTML збережено')),
                    );
                  },
                ),
                ListTile(
                  leading: OaIcons.icon(OaIcons.folder, size: 20, color: Colors.amber),
                  title: const Text('Архів проекту ZIP (.zip)'),
                  subtitle: Text('Архів з усіма файлами коду проекту (${codeBlocks.length} блоків)'),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  onTap: () async {
                    Navigator.of(ctx).pop();
                    final res = await CanvasExporter.exportZip(blocks: codeBlocks, markdownText: text);
                    if (!context.mounted) return;
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text(res.message ?? 'ZIP збережено')),
                    );
                  },
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  void _showCodePreviewModal(BuildContext context, String text, List<ExtractedCodeBlock> codeBlocks) {
    final html = CanvasExporter.buildPreviewHtml(text: text, codeBlocks: codeBlocks);
    McpAppHostWidget.openFullscreen(
      context,
      title: 'Canvas Interactive App',
      htmlContent: html,
      onMessage: (msg) async {
        Navigator.of(context).pop();
        await ref.read(workMessageStoreProvider.notifier).add(
              AppMessage(
                id: DateTime.now().microsecondsSinceEpoch.toString(),
                role: 'user',
                content: msg,
                timestamp: DateTime.now(),
              ),
            );
        if (mounted) {
          setState(() => activeTab = WorkTab.chat);
        }
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final language = ref.watch(appLanguageProvider);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final pageBg = isDark ? const Color(0xFF09090B) : Colors.white;
    ref.watch(workThreadsProvider);

    return Scaffold(
      backgroundColor: pageBg,
      extendBody: false,
      body: SafeArea(
        bottom: false,
        child: IndexedStack(
          index: activeTab.index,
          children: [
            // Tab 1: Chat
            _buildChatTab(language),
            // Tab 2: Interactive Apps & Projects
            _buildHistoryTab(),
            // Tab 3: Canvas
            _buildCanvasTab(),
          ],
        ),
      ),
      bottomNavigationBar: _buildIos26BottomBar(),
    );
  }

  Widget _buildChatTab(String language) {
    final isWide = MediaQuery.sizeOf(context).width >= 740;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final pageBg = isDark ? const Color(0xFF09090B) : Colors.white;
    return ColoredBox(
      color: pageBg,
      child: Column(
        children: [
          if (isWide)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              color: pageBg,
              child: Row(
                children: [
                  OaIcons.icon(OaIcons.work, size: 16, color: Theme.of(context).colorScheme.primary),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Work (${_enabledConnectors.length} connectors)',
                      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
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
                  'You are OleksandrAi Work assistant with unified Agent 4.0 architecture and Model Context Protocol (MCP) tools. '
                  'Analyze payment processing pipelines, debug race conditions, design robust algorithms, manage connectors, and assist in deep technical work without filler phrases.',
              emptyHint: AppStrings.of('work_greeting', language),
              enableTemporaryChat: false,
              enableLearnShortcut: false,
              allowImageGenerationInChat: true,
              customGreeting: AppStrings.of('work_greeting', language),
            ),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Tab 2: Історія проектів Work (Replaces Agent 4.0 tab)
  // ---------------------------------------------------------------------------
  Widget _buildHistoryTab() {
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final threadsAsync = ref.watch(workThreadsProvider);
    final threadsState = threadsAsync.value;
    final threads = threadsState?.threads ?? const [];
    final activeThreadId = threadsState?.activeThreadId;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
      children: [
        // Header
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: isDark ? scheme.surfaceContainerHigh.withValues(alpha: 0.6) : scheme.surfaceContainerLow,
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: scheme.outlineVariant.withValues(alpha: 0.3)),
          ),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: isDark ? Colors.white.withValues(alpha: 0.12) : Colors.black.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: OaIcons.icon(OaIcons.history, size: 22, color: scheme.onSurface),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Історія та проекти Work',
                      style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                    ),
                    Text(
                      '${threads.length} збережених робочих сесій',
                      style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
                    ),
                  ],
                ),
              ),
              OutlinedButton.icon(
                onPressed: () => context.go('/history'),
                icon: OaIcons.icon(OaIcons.linkExternal, size: 15, color: scheme.primary),
                label: const Text('Велика історія', style: TextStyle(fontSize: 12)),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),

        // New Project Button
        FilledButton.tonalIcon(
          onPressed: () {
            ref.read(workThreadsProvider.notifier).startNewThread();
            setState(() => activeTab = WorkTab.chat);
          },
          icon: OaIcons.icon(OaIcons.plus, size: 18, color: scheme.onSecondaryContainer),
          label: const Text('Новий робочий проект'),
        ),
        const SizedBox(height: 16),

        // Interactive Apps (SEP-1865 MCP App Host)
        Row(
          children: [
            OaIcons.icon(OaIcons.mcpApp, size: 18, color: scheme.primary),
            const SizedBox(width: 8),
            Text(
              switch (ref.watch(appLanguageProvider)) {
                'uk' => 'Інтерактивні додатки',
                'sk' => 'Interaktívne aplikácie',
                _ => 'Interactive Apps',
              },
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
            ),
          ],
        ),
        const SizedBox(height: 10),
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: builtInInteractiveApps.length,
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 2,
            mainAxisSpacing: 10,
            crossAxisSpacing: 10,
            childAspectRatio: 1.32,
          ),
          itemBuilder: (ctx, i) {
            final app = builtInInteractiveApps[i];
            final lang = ref.watch(appLanguageProvider);
            return InkWell(
              borderRadius: BorderRadius.circular(18),
              onTap: () {
                McpAppHostWidget.openFullscreen(
                  context,
                  title: app.titleFor(lang),
                  htmlContent: app.html,
                  onMessage: (text) async {
                    Navigator.of(context).pop();
                    await ref.read(workMessageStoreProvider.notifier).add(
                          AppMessage(
                            id: DateTime.now().microsecondsSinceEpoch.toString(),
                            role: 'user',
                            content: text,
                            timestamp: DateTime.now(),
                          ),
                        );
                    if (mounted) {
                      setState(() => activeTab = WorkTab.chat);
                    }
                  },
                );
              },
              child: Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: isDark ? const Color(0xFF121215) : Colors.white,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(
                    color: isDark ? Colors.white12 : Colors.black12,
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 34,
                      height: 34,
                      decoration: BoxDecoration(
                        color: app.accentColor.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Center(
                        child: OaIcons.icon(
                          OaIcons.mcpApp,
                          size: 17,
                          color: app.accentColor,
                        ),
                      ),
                    ),
                    const Spacer(),
                    Text(
                      app.titleFor(lang),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      app.subtitleFor(lang),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
        const SizedBox(height: 16),

        // Threads list
        if (threads.isEmpty)
          Container(
            padding: const EdgeInsets.symmetric(vertical: 36, horizontal: 16),
            alignment: Alignment.center,
            child: Column(
              children: [
                Icon(CupertinoIcons.tray, size: 40, color: scheme.onSurfaceVariant.withValues(alpha: 0.5)),
                const SizedBox(height: 10),
                Text(
                  'Немає збережених проектів Work',
                  style: TextStyle(color: scheme.onSurfaceVariant),
                ),
              ],
            ),
          )
        else
          ...threads.map((t) {
            final isActive = t.id == activeThreadId;

            return Card(
              elevation: 0,
              margin: const EdgeInsets.only(bottom: 8),
              color: isActive
                  ? (isDark ? Colors.white.withValues(alpha: 0.1) : Colors.black.withValues(alpha: 0.05))
                  : scheme.surfaceContainerLowest,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
                side: BorderSide(
                  color: isActive
                      ? (isDark ? Colors.white.withValues(alpha: 0.5) : Colors.black.withValues(alpha: 0.4))
                      : scheme.outlineVariant.withValues(alpha: 0.3),
                  width: isActive ? 1.4 : 1,
                ),
              ),
              child: ListTile(
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                onTap: () {
                  ref.read(workThreadsProvider.notifier).activateThread(t.id);
                  setState(() => activeTab = WorkTab.chat);
                },
                leading: Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: isActive
                        ? (isDark ? Colors.white : Colors.black)
                        : scheme.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Center(
                    child: OaIcons.icon(
                      OaIcons.work,
                      size: 18,
                      color: isActive ? (isDark ? Colors.black : Colors.white) : scheme.onSurface,
                    ),
                  ),
                ),
                title: Text(
                  t.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontWeight: isActive ? FontWeight.bold : FontWeight.w500),
                ),
                subtitle: Text(
                  '${t.messages.length} повід. • ${_formatDate(t.updatedAt)}',
                  style: TextStyle(fontSize: 11.5, color: scheme.onSurfaceVariant),
                ),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      icon: OaIcons.icon(OaIcons.newChat, size: 17, color: scheme.onSurface),
                      tooltip: 'Перейменувати',
                      onPressed: () => _showRenameDialog(context, t.id, t.title),
                    ),
                    IconButton(
                      icon: OaIcons.icon(OaIcons.trash, size: 17, color: scheme.onSurface),
                      tooltip: 'Видалити',
                      onPressed: () {
                        ref.read(workThreadsProvider.notifier).deleteThread(t.id);
                      },
                    ),
                  ],
                ),
              ),
            );
          }),

        const SizedBox(height: 16),

        // Connectors status card at the bottom
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          decoration: BoxDecoration(
            color: isDark ? scheme.surfaceContainerHighest.withValues(alpha: 0.5) : scheme.surfaceContainerLow,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: scheme.outlineVariant.withValues(alpha: 0.3)),
          ),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: isDark ? Colors.white.withValues(alpha: 0.1) : Colors.black.withValues(alpha: 0.07),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: OaIcons.icon(OaIcons.link, size: 20, color: scheme.onSurface),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Конектори для роботи Work',
                      style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                    ),
                    Text(
                      '${_enabledConnectors.length} з ${_allWorkConnectors.length} підключено',
                      style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
                    ),
                  ],
                ),
              ),
              FilledButton.tonalIcon(
                onPressed: () => _openConnectorsDialog(context),
                icon: const Icon(CupertinoIcons.slider_horizontal_3, size: 15),
                label: const Text('Вибір'),
              ),
            ],
          ),
        ),
      ],
    );
  }

  String _formatDate(DateTime dt) {
    return '${dt.day.toString().padLeft(2, '0')}.${dt.month.toString().padLeft(2, '0')} ${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';
  }

  // ---------------------------------------------------------------------------
  // Tab 3: Канвас
  // ---------------------------------------------------------------------------
  Widget _buildCanvasTab() {
    final scheme = Theme.of(context).colorScheme;
    final text = canvasTextController.text;
    final codeBlocks = CanvasExporter.extractCodeBlocks(text);
    final hasCode = codeBlocks.isNotEmpty || text.contains('<html') || text.contains('```');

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
              child: OaIcons.icon(OaIcons.canvas, color: scheme.primary, size: 22),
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

        // Action Buttons Row: Run with agent, Copy, Export, Preview, Share (scrollable on 360px)
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              FilledButton.icon(
                onPressed: () async {
                  final trimmed = text.trim();
                  if (trimmed.isEmpty) return;
                  await ref.read(workMessageStoreProvider.notifier).add(
                        AppMessage(
                          id: DateTime.now().microsecondsSinceEpoch.toString(),
                          role: 'user',
                          content: 'Опрацюй цей документ з Canvas:\n\n$trimmed',
                          timestamp: DateTime.now(),
                        ),
                      );
                  if (!mounted) return;
                  setState(() => activeTab = WorkTab.chat);
                },
                icon: OaIcons.icon(OaIcons.spark, size: 15, color: scheme.onPrimary),
                label: Text(
                  switch (ref.watch(appLanguageProvider)) {
                    'uk' => 'Запустити з агентом',
                    'sk' => 'Spustiť s agentom',
                    _ => 'Run with agent',
                  },
                  maxLines: 1,
                  softWrap: false,
                ),
              ),
              const SizedBox(width: 8),
              FilledButton.tonalIcon(
                onPressed: () async {
                  await Clipboard.setData(ClipboardData(text: text));
                  if (!context.mounted) return;
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Вміст скопійовано у буфер')),
                  );
                },
                icon: OaIcons.icon(OaIcons.copy, size: 15, color: scheme.onSecondaryContainer),
                label: Text(
                  switch (ref.watch(appLanguageProvider)) {
                    'uk' => 'Копіювати',
                    'sk' => 'Kopírovať',
                    _ => 'Copy',
                  },
                  maxLines: 1,
                  softWrap: false,
                ),
              ),
              const SizedBox(width: 8),
              OutlinedButton.icon(
                onPressed: () => _showDownloadFormatDialog(context, text, codeBlocks),
                icon: OaIcons.icon(OaIcons.export, size: 15, color: scheme.primary),
                label: Text(
                  switch (ref.watch(appLanguageProvider)) {
                    'uk' => 'Експорт',
                    'sk' => 'Exportovať',
                    _ => 'Export',
                  },
                  maxLines: 1,
                  softWrap: false,
                ),
              ),
              if (hasCode) ...[
                const SizedBox(width: 8),
                OutlinedButton.icon(
                  onPressed: () => _showCodePreviewModal(context, text, codeBlocks),
                  icon: const Icon(CupertinoIcons.eye_fill, size: 15),
                  label: Text(
                    switch (ref.watch(appLanguageProvider)) {
                      'uk' => 'Прев’ю',
                      'sk' => 'Náhľad',
                      _ => 'Preview',
                    },
                    maxLines: 1,
                    softWrap: false,
                  ),
                ),
              ],
              const SizedBox(width: 8),
              IconButton(
                tooltip: 'Share',
                onPressed: () => CanvasExporter.shareContent(text: text),
                icon: OaIcons.icon(OaIcons.share, size: 18, color: scheme.onSurface),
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
                    OaIcons.icon(OaIcons.codeEditor, color: scheme.primary, size: 18),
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
                              style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: scheme.onPrimaryContainer),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              '${cb.code.split('\n').length} рядків • .${cb.fileExtension}',
                              style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
                            ),
                          ),
                          OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                              minimumSize: Size.zero,
                            ),
                            onPressed: () async {
                              final res = await CanvasExporter.exportCode(code: cb.code, language: cb.language);
                              if (!context.mounted) return;
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(content: Text(res.message ?? 'Код завантажено')),
                              );
                            },
                            icon: OaIcons.icon(OaIcons.export, size: 13, color: scheme.primary),
                            label: const Text('Завантажити', style: TextStyle(fontSize: 11)),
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
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
            side: BorderSide(color: scheme.outlineVariant.withValues(alpha: 0.3)),
          ),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: TextField(
              controller: canvasTextController,
              maxLines: null,
              keyboardType: TextInputType.multiline,
              style: const TextStyle(fontSize: 14, height: 1.5),
              decoration: const InputDecoration(
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                disabledBorder: InputBorder.none,
                filled: false,
                hintText: 'Введіть текст або вставте код для роботи у канвасі...',
              ),
              onChanged: (_) => setState(() {}),
            ),
          ),
        ),
        if (text.trim().isNotEmpty) ...[
          const SizedBox(height: 14),
          Card(
            elevation: 0,
            color: Theme.of(context).brightness == Brightness.dark
                ? const Color(0xFF121215)
                : Colors.white,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
              side: BorderSide(
                color: Theme.of(context).brightness == Brightness.dark
                    ? Colors.white12
                    : Colors.black12,
              ),
            ),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      OaIcons.icon(OaIcons.canvas, size: 16, color: scheme.primary),
                      const SizedBox(width: 6),
                      Text(
                        switch (ref.watch(appLanguageProvider)) {
                          'uk' => 'Форматований перегляд',
                          'sk' => 'Formátovaný náhľad',
                          _ => 'Formatted preview',
                        },
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: scheme.primary,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  RichMarkdownText(
                    data: text,
                    language: ref.watch(appLanguageProvider),
                  ),
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // Docked Solid Bottom Tab Switcher (Chat / Canvas / Interactive Apps)
  // ---------------------------------------------------------------------------
  Widget _buildIos26BottomBar() {
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final barBg = isDark ? const Color(0xFF09090B) : Colors.white;
    final lang = ref.watch(appLanguageProvider);
    String tr(String uk, String en, String sk) => switch (lang) {
          'uk' => uk,
          'sk' => sk,
          _ => en,
        };

    final tabs = [
      (
        tab: WorkTab.chat,
        label: tr('Чат', 'Chat', 'Čet'),
        svg: _chatBubbleSvg,
      ),
      (
        tab: WorkTab.canvas,
        label: tr('Полотно', 'Canvas', 'Plátno'),
        svg: OaIcons.canvas,
      ),
      (
        tab: WorkTab.history,
        label: tr('Інтерактивні', 'Interactive Apps', 'Interaktívne'),
        svg: OaIcons.mcpApp,
      ),
    ];

    return Container(
      decoration: BoxDecoration(
        color: barBg,
        border: Border(
          top: BorderSide(
            color: isDark ? Colors.white10 : Colors.black.withValues(alpha: 0.08),
          ),
        ),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 6, 12, 8),
          child: Container(
            height: 48,
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: isDark ? const Color(0xFF18181B) : const Color(0xFFF4F4F5),
              borderRadius: BorderRadius.circular(999),
              border: Border.all(
                color: isDark ? Colors.white12 : Colors.black.withValues(alpha: 0.06),
              ),
            ),
            child: Row(
              children: tabs.map((item) {
                final active = activeTab == item.tab;
                final activeBg = isDark ? Colors.white : const Color(0xFF18181B);
                final activeFg = isDark ? Colors.black : Colors.white;
                return Expanded(
                  child: InkWell(
                    borderRadius: BorderRadius.circular(999),
                    onTap: () => setState(() => activeTab = item.tab),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 180),
                      curve: Curves.easeOutCubic,
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      decoration: BoxDecoration(
                        color: active ? activeBg : Colors.transparent,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Center(
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            OaIcons.icon(
                              item.svg,
                              size: 16,
                              color: active ? activeFg : scheme.onSurfaceVariant,
                            ),
                            const SizedBox(width: 4),
                            Flexible(
                              child: Text(
                                item.label,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w700,
                                  color: active ? activeFg : scheme.onSurfaceVariant,
                                ),
                              ),
                            ),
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
    );
  }
}

// ---------------------------------------------------------------------------
// Interactive Code Preview Modal (WebView with fallback)
// ---------------------------------------------------------------------------
class _CodePreviewModal extends StatefulWidget {
  const _CodePreviewModal({required this.htmlContent});
  final String htmlContent;

  @override
  State<_CodePreviewModal> createState() => _CodePreviewModalState();
}

class _CodePreviewModalState extends State<_CodePreviewModal> {
  WebViewController? _webViewController;
  bool _canUseWebView = false;

  @override
  void initState() {
    super.initState();
    if (Platform.isAndroid || Platform.isIOS) {
      _canUseWebView = true;
      _webViewController = WebViewController()
        ..setJavaScriptMode(JavaScriptMode.unrestricted)
        ..loadHtmlString(widget.htmlContent);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Container(
      height: MediaQuery.sizeOf(context).height * 0.88,
      margin: const EdgeInsets.fromLTRB(10, 0, 10, 16),
      decoration: BoxDecoration(
        color: isDark ? scheme.surface : Colors.white,
        borderRadius: BorderRadius.circular(28),
        border: Border.all(color: scheme.outlineVariant.withValues(alpha: 0.3)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.3),
            blurRadius: 30,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(28),
        child: Column(
          children: [
            // Top Drag Bar
            Container(
              width: 40,
              height: 4,
              margin: const EdgeInsets.only(top: 10, bottom: 6),
              decoration: BoxDecoration(
                color: scheme.onSurfaceVariant.withValues(alpha: 0.3),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            // Header
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Row(
                children: [
                  const Icon(CupertinoIcons.eye_fill, size: 20),
                  const SizedBox(width: 8),
                  const Text(
                    'Передперегляд коду',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                  ),
                  const Spacer(),
                  IconButton(
                    icon: OaIcons.icon(OaIcons.close, size: 18, color: scheme.onSurface),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),

            // Body: WebView or formatted preview
            Expanded(
              child: _canUseWebView && _webViewController != null
                  ? WebViewWidget(controller: _webViewController!)
                  : SingleChildScrollView(
                      padding: const EdgeInsets.all(16),
                      child: SelectableText(
                        widget.htmlContent,
                        style: const TextStyle(fontFamily: 'monospace', fontSize: 13),
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
