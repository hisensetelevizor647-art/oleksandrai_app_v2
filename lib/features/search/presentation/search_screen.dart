import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher_string.dart';

import '../../../shared/providers/app_bootstrap_provider.dart';

class SearchScreen extends ConsumerStatefulWidget {
  const SearchScreen({super.key});

  @override
  ConsumerState<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends ConsumerState<SearchScreen> {
  final queryController = TextEditingController();
  bool loading = false;
  List<Map<String, dynamic>> results = const [];

  @override
  void dispose() {
    queryController.dispose();
    super.dispose();
  }

  Future<void> _runSearch() async {
    final query = queryController.text.trim();
    if (query.isEmpty || loading) {
      return;
    }

    setState(() => loading = true);
    try {
      final engine = ref.read(selectedSearchEngineProvider);
      final safeEngine = switch (engine) {
        'google' || 'bing' || 'duckduckgo' => engine,
        _ => 'bing',
      };
      final mode = ref.read(selectedSearchModeProvider);
      final data = await ref
          .read(aiProviderClientProvider)
          .search(query: query, engine: safeEngine, mode: mode);
      setState(() => results = data);
    } catch (error) {
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Search failed: $error')));
    } finally {
      setState(() => loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    const engines = ['google', 'bing', 'duckduckgo'];
    final engine = ref.watch(selectedSearchEngineProvider);
    final searchMode = ref.watch(selectedSearchModeProvider);
    final safeEngine = engines.contains(engine) ? engine : 'bing';
    final safeMode = searchMode == 'ai' ? 'ai' : 'web';

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  controller: queryController,
                  decoration: const InputDecoration(
                    hintText: 'Search the web...',
                  ),
                  onSubmitted: (_) => _runSearch(),
                ),
              ),
              const SizedBox(width: 8),
              DropdownButton<String>(
                value: safeEngine,
                items: const [
                  DropdownMenuItem(value: 'google', child: Text('Google')),
                  DropdownMenuItem(value: 'bing', child: Text('Bing')),
                  DropdownMenuItem(
                    value: 'duckduckgo',
                    child: Text('DuckDuckGo'),
                  ),
                ],
                onChanged: (value) {
                  if (value != null) {
                    ref.read(selectedSearchEngineProvider.notifier).state =
                        value;
                    ref.read(parityStorageProvider).setSearchEngine(value);
                  }
                },
              ),
              const SizedBox(width: 8),
              SegmentedButton<String>(
                segments: const [
                  ButtonSegment(value: 'web', label: Text('Web')),
                  ButtonSegment(value: 'ai', label: Text('AI')),
                ],
                selected: {safeMode},
                onSelectionChanged: (selection) {
                  final value = selection.isEmpty ? null : selection.first;
                  if (value != null) {
                    ref.read(selectedSearchModeProvider.notifier).state = value;
                  }
                },
              ),
              const SizedBox(width: 8),
              FilledButton.icon(
                onPressed: loading ? null : _runSearch,
                icon: loading
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.search_rounded),
                label: const Text('Search'),
              ),
            ],
          ),
        ),
        const Divider(height: 1),
        Expanded(
          child: results.isEmpty
              ? const Center(child: Text('No results yet.'))
              : ListView.separated(
                  padding: const EdgeInsets.all(14),
                  itemCount: results.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 8),
                  itemBuilder: (context, index) {
                    final item = results[index];
                    final title = (item['title'] ?? item['name'] ?? 'Untitled')
                        .toString();
                    final link = (item['link'] ?? item['url'] ?? '').toString();
                    final snippet =
                        (item['snippet'] ?? item['description'] ?? '')
                            .toString();

                    return Card(
                      child: ListTile(
                        title: Text(title),
                        subtitle: Text(snippet),
                        trailing: const Icon(Icons.open_in_new_rounded),
                        onTap: link.isEmpty
                            ? null
                            : () => launchUrlString(
                                link,
                                mode: LaunchMode.externalApplication,
                              ),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }
}
