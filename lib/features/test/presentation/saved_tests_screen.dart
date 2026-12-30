import 'dart:async';
import 'dart:convert';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/constants/web_storage_keys.dart';
import '../../../core/services/firestore_sync_service.dart';
import '../../../shared/providers/app_bootstrap_provider.dart';
import '../../../shared/widgets/oa_icons.dart';

class SavedTestsScreen extends ConsumerStatefulWidget {
  const SavedTestsScreen({super.key});

  @override
  ConsumerState<SavedTestsScreen> createState() => _SavedTestsScreenState();
}

class _SavedTestsScreenState extends ConsumerState<SavedTestsScreen> {
  static const _testHistoryKey = 'oa_test_history_v1';
  static const _testFavoritesKey = CloudFirestoreSyncService.favoriteTestsStorageKey;
  StreamSubscription<Map<String, dynamic>>? _testsSyncSub;
  List<Map<String, dynamic>> savedTests = [];
  List<Map<String, dynamic>> favoriteTests = [];
  bool showFavoritesOnly = false;
  bool loading = true;

  String _t(String uk, String en, String sk) {
    final lang = ref.read(appLanguageProvider);
    return switch (lang) {
      'uk' => uk,
      'sk' => sk,
      _ => en,
    };
  }

  String _entryId(Map<String, dynamic> entry) =>
      (entry['id'] ?? entry['createdAt'] ?? '').toString();

  bool _isFavorite(Map<String, dynamic> entry) {
    final id = _entryId(entry);
    return favoriteTests.any((item) => _entryId(item) == id);
  }

  @override
  void initState() {
    super.initState();
    _loadSavedTests();
    _testsSyncSub = ref
        .read(firestoreSyncServiceProvider)
        .testsSyncStream
        .listen((_) {
          if (mounted) {
            unawaited(_loadSavedTests());
          }
        });
  }

  @override
  void dispose() {
    unawaited(_testsSyncSub?.cancel());
    super.dispose();
  }

  Future<void> _loadSavedTests() async {
    setState(() => loading = true);
    final storage = ref.read(appStorageProvider);
    final raw = await storage.getString(_testHistoryKey);
    final syncedRaw = await storage.getString(WebStorageKeys.savedTests);
    final favRaw = await storage.getString(_testFavoritesKey);
    final effectiveRaw = (syncedRaw != null && syncedRaw.isNotEmpty) ? syncedRaw : raw;
    final entries = effectiveRaw == null || effectiveRaw.isEmpty
        ? <dynamic>[]
        : (jsonDecode(effectiveRaw) as List<dynamic>);
    final favEntries = favRaw == null || favRaw.isEmpty
        ? <dynamic>[]
        : (jsonDecode(favRaw) as List<dynamic>);

    if (!mounted) return;
    setState(() {
      savedTests = entries.whereType<Map<String, dynamic>>().toList();
      favoriteTests = favEntries.whereType<Map<String, dynamic>>().toList();
      loading = false;
    });
  }

  Future<void> _toggleFavorite(Map<String, dynamic> test) async {
    final id = _entryId(test);
    final updated = List<Map<String, dynamic>>.from(favoriteTests);
    final existingIdx = updated.indexWhere((item) => _entryId(item) == id);
    if (existingIdx >= 0) {
      updated.removeAt(existingIdx);
    } else {
      updated.insert(0, test);
    }
    await ref.read(appStorageProvider).setString(_testFavoritesKey, jsonEncode(updated));
    unawaited(
      ref.read(firestoreSyncServiceProvider).syncTestsState(
            favoriteTests: updated,
          ),
    );
    if (!mounted) return;
    setState(() => favoriteTests = updated);
  }

  Future<void> _deleteTest(int index) async {
    final list = showFavoritesOnly ? favoriteTests : savedTests;
    final target = list[index];
    final targetId = _entryId(target);

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(_t('Видалити тест?', 'Delete test?', 'Odstrániť test?')),
        content: Text(_t(
          'Ви впевнені, що хочете видалити цей збережений тест?',
          'Are you sure you want to delete this saved test?',
          'Naozaj chcete odstrániť tento uložený test?',
        )),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(_t('Скасувати', 'Cancel', 'Zrušiť')),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(_t('Видалити', 'Delete', 'Odstrániť')),
          ),
        ],
      ),
    );

    if (confirmed != true) return;

    final storage = ref.read(appStorageProvider);
    final updatedSaved = savedTests.where((item) => _entryId(item) != targetId).toList();
    final updatedFav = favoriteTests.where((item) => _entryId(item) != targetId).toList();

    await storage.setString(_testHistoryKey, jsonEncode(updatedSaved));
    await storage.setString(_testFavoritesKey, jsonEncode(updatedFav));
    unawaited(
      ref.read(firestoreSyncServiceProvider).syncTestsState(
            savedTests: updatedSaved,
            favoriteTests: updatedFav,
          ),
    );
    await _loadSavedTests();

    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(_t('Тест видалено', 'Test deleted', 'Test odstránený'))),
    );
  }

  Future<void> _viewTestDetails(Map<String, dynamic> test) async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (context) => _TestDetailScreen(testData: test),
      ),
    );
    await _loadSavedTests(); // Refresh after potentially viewing/retaking
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final pageBg = isDark ? const Color(0xFF09090B) : Colors.white;
    final visibleTests = showFavoritesOnly ? favoriteTests : savedTests;

    return Scaffold(
      backgroundColor: pageBg,
      appBar: AppBar(
        backgroundColor: pageBg,
        surfaceTintColor: Colors.transparent,
        title: Text(_t('Збережені тести', 'Saved Tests', 'Uložené testy')),
        actions: [
          IconButton(
            onPressed: loading ? null : _loadSavedTests,
            icon: const Icon(CupertinoIcons.refresh),
            tooltip: _t('Оновити', 'Refresh', 'Obnoviť'),
          ),
        ],
      ),
      body: SafeArea(
        top: false,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
              child: Row(
                children: [
                  ChoiceChip(
                    label: Text('${_t('Усі', 'All', 'Všetky')} (${savedTests.length})'),
                    selected: !showFavoritesOnly,
                    onSelected: (_) => setState(() => showFavoritesOnly = false),
                  ),
                  const SizedBox(width: 8),
                  ChoiceChip(
                    label: Text('${_t('Обране', 'Favorites', 'Obľúbené')} (${favoriteTests.length})'),
                    selected: showFavoritesOnly,
                    onSelected: (_) => setState(() => showFavoritesOnly = true),
                  ),
                ],
              ),
            ),
            Expanded(
              child: loading
                  ? const Center(child: CircularProgressIndicator())
                  : visibleTests.isEmpty
                      ? _buildEmptyState()
                      : _buildTestsList(visibleTests),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              showFavoritesOnly ? CupertinoIcons.star : CupertinoIcons.bookmark,
              size: 64,
              color: Theme.of(context).colorScheme.outline,
            ),
            const SizedBox(height: 16),
            Text(
              showFavoritesOnly
                  ? _t('Немає обраних тестів', 'No favorite tests', 'Žiadne obľúbené testy')
                  : _t('Немає збережених тестів', 'No saved tests', 'Žiadne uložené testy'),
              style: Theme.of(context).textTheme.headlineSmall,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(
              _t(
                'Створіть та пройдіть тест, щоб зберегти його тут',
                'Create and complete a test to save it here',
                'Vytvorte a dokončite test, aby sa uložil tu',
              ),
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTestsList(List<Map<String, dynamic>> tests) {
    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 20),
      itemCount: tests.length,
      itemBuilder: (context, index) {
        final test = tests[index];
        return _TestCard(
          test: test,
          isFavorite: _isFavorite(test),
          onToggleFavorite: () => _toggleFavorite(test),
          onTap: () => _viewTestDetails(test),
          onDelete: () => _deleteTest(index),
        );
      },
    );
  }
}

class _TestCard extends StatelessWidget {
  const _TestCard({
    required this.test,
    required this.isFavorite,
    required this.onToggleFavorite,
    required this.onTap,
    required this.onDelete,
  });

  final Map<String, dynamic> test;
  final bool isFavorite;
  final VoidCallback onToggleFavorite;
  final VoidCallback onTap;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final score = test['score'] ?? 0;
    final total = test['total'] ?? 0;
    final answered = test['answered'] ?? 0;
    final createdAt = test['createdAt'] ?? '';
    
    final percentage = total > 0 ? (score / total * 100).round() : 0;
    final dateTime = DateTime.tryParse(createdAt);
    final formattedDate = dateTime != null
        ? '${dateTime.day}.${dateTime.month}.${dateTime.year} ${dateTime.hour}:${dateTime.minute.toString().padLeft(2, '0')}'
        : createdAt;

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(
                      color: _getScoreColor(percentage).withOpacity(0.1),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                        color: _getScoreColor(percentage),
                        width: 1,
                      ),
                    ),
                    child: Text(
                      '$score/$total',
                      style: TextStyle(
                        color: _getScoreColor(percentage),
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  const Spacer(),
                  Text(
                    '$percentage%',
                    style: TextStyle(
                      color: _getScoreColor(percentage),
                      fontWeight: FontWeight.bold,
                      fontSize: 18,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Icon(
                    _getScoreIcon(percentage),
                    color: _getScoreColor(percentage),
                  ),
                  IconButton(
                    icon: OaIcons.icon(
                      OaIcons.star,
                      size: 18,
                      color: isFavorite ? Colors.amber : Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                    onPressed: onToggleFavorite,
                    visualDensity: VisualDensity.compact,
                  ),
                  IconButton(
                    icon: OaIcons.icon(OaIcons.trash, size: 17, color: Theme.of(context).colorScheme.onSurfaceVariant),
                    onPressed: onDelete,
                    visualDensity: VisualDensity.compact,
                  ),
                ],
              ),
              const SizedBox(height: 12),
              LinearProgressIndicator(
                value: total > 0 ? score / total : 0,
                backgroundColor: Theme.of(context).colorScheme.surfaceContainerHighest,
                valueColor: AlwaysStoppedAnimation<Color>(_getScoreColor(percentage)),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Icon(
                    CupertinoIcons.checkmark_circle,
                    size: 16,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    'Відповілено: $answered/$total',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  const Spacer(),
                  Icon(
                    CupertinoIcons.clock,
                    size: 16,
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    formattedDate,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Color _getScoreColor(int percentage) {
    if (percentage >= 80) return Colors.green;
    if (percentage >= 60) return Colors.orange;
    return Colors.red;
  }

  IconData _getScoreIcon(int percentage) {
    if (percentage >= 80) return CupertinoIcons.checkmark_seal_fill;
    if (percentage >= 60) return CupertinoIcons.minus_circle_fill;
    return CupertinoIcons.xmark_circle_fill;
  }
}

class _TestDetailScreen extends StatefulWidget {
  const _TestDetailScreen({required this.testData});

  final Map<String, dynamic> testData;

  @override
  State<_TestDetailScreen> createState() => _TestDetailScreenState();
}

class _TestDetailScreenState extends State<_TestDetailScreen> {
  late List<Map<String, dynamic>> questions;
  late List<int?> userAnswers;
  late List<int?> currentAnswers;
  bool reviewMode = true;

  @override
  void initState() {
    super.initState();
    questions = (widget.testData['questions'] as List<dynamic>?)
            ?.whereType<Map<String, dynamic>>()
            .toList() ??
        [];
    
    // Start with empty answers for retaking
    currentAnswers = List<int?>.filled(questions.length, null);
  }

  void _startRetake() {
    setState(() {
      reviewMode = false;
      currentAnswers = List<int?>.filled(questions.length, null);
    });
  }

  int get _currentScore {
    var score = 0;
    for (var i = 0; i < questions.length; i++) {
      if (currentAnswers[i] == questions[i]['correctIndex']) {
        score++;
      }
    }
    return score;
  }

  @override
  Widget build(BuildContext context) {
    final originalScore = widget.testData['score'] ?? 0;
    final total = questions.length;

    return Scaffold(
      appBar: AppBar(
        title: Text(reviewMode ? 'Перегляд тесту' : 'Повторне проходження'),
        actions: [
          if (reviewMode)
            IconButton(
              onPressed: _startRetake,
              icon: const Icon(CupertinoIcons.refresh),
              tooltip: 'Пройти знову',
            ),
        ],
      ),
      body: Column(
        children: [
          if (reviewMode)
            Container(
              padding: const EdgeInsets.all(16),
              color: Theme.of(context).colorScheme.surfaceContainerLow,
              child: Row(
                children: [
                  Text(
                    'Результат: $originalScore/$total',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const Spacer(),
                  Text(
                    '${(originalScore / total * 100).round()}%',
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.bold,
                          color: _getScoreColor(originalScore, total),
                        ),
                  ),
                ],
              ),
            ),
          Expanded(
            child: ListView.builder(
              padding: const EdgeInsets.all(16),
              itemCount: questions.length,
              itemBuilder: (context, index) {
                return _QuestionCard(
                  question: questions[index],
                  index: index,
                  userAnswer: currentAnswers[index],
                  reviewMode: reviewMode,
                  originalAnswer: widget.testData['answers']?[index],
                  onAnswer: (answer) {
                    setState(() {
                      currentAnswers[index] = answer;
                    });
                  },
                );
              },
            ),
          ),
          if (!reviewMode)
            Container(
              padding: const EdgeInsets.all(16),
              color: Theme.of(context).colorScheme.surface,
              child: SafeArea(
                child: FilledButton(
                  onPressed: _currentScore > 0 || currentAnswers.any((a) => a != null)
                      ? _showResults
                      : null,
                  child: Text('Завершити (${currentAnswers.where((a) => a != null).length}/$total)'),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Future<void> _showResults() async {
    final score = _currentScore;
    final total = questions.length;
    
    await showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Результати'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              '$score/$total',
              style: Theme.of(context).textTheme.displayLarge?.copyWith(
                    fontWeight: FontWeight.bold,
                    color: _getScoreColor(score, total),
                  ),
            ),
            Text(
              '${(score / total * 100).round()}%',
              style: Theme.of(context).textTheme.headlineMedium,
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Закрити'),
          ),
          TextButton(
            onPressed: () {
              Navigator.of(context).pop();
              setState(() => reviewMode = true);
            },
            child: const Text('Переглянути відповіді'),
          ),
        ],
      ),
    );
  }

  Color _getScoreColor(int score, int total) {
    final percentage = total > 0 ? score / total * 100 : 0;
    if (percentage >= 80) return Colors.green;
    if (percentage >= 60) return Colors.orange;
    return Colors.red;
  }
}

class _QuestionCard extends StatelessWidget {
  const _QuestionCard({
    required this.question,
    required this.index,
    required this.userAnswer,
    required this.reviewMode,
    this.originalAnswer,
    required this.onAnswer,
  });

  final Map<String, dynamic> question;
  final int index;
  final int? userAnswer;
  final bool reviewMode;
  final int? originalAnswer;
  final void Function(int?) onAnswer;

  @override
  Widget build(BuildContext context) {
    final options = (question['options'] as List<dynamic>?)?.cast<String>() ?? [];
    final correctIndex = question['correctIndex'] as int? ?? 0;
    
    final showCorrect = reviewMode;
    final isCorrect = userAnswer == correctIndex;

    return Card(
      margin: const EdgeInsets.only(bottom: 16),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 28,
                  height: 28,
                  decoration: BoxDecoration(
                    color: reviewMode
                        ? (isCorrect ? Colors.green : Colors.red)
                        : Theme.of(context).colorScheme.primaryContainer,
                    shape: BoxShape.circle,
                  ),
                  child: Center(
                    child: Text(
                      '${index + 1}',
                      style: TextStyle(
                        color: reviewMode
                            ? Colors.white
                            : Theme.of(context).colorScheme.onPrimaryContainer,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    question['question'] ?? '',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            ...options.asMap().entries.map((entry) {
              final optIndex = entry.key;
              final optText = entry.value;
              final isSelected = userAnswer == optIndex;
              final isCorrectOption = optIndex == correctIndex;
              
              Color? bgColor;
              Color? textColor;
              
              if (reviewMode) {
                if (isCorrectOption) {
                  bgColor = Colors.green.withOpacity(0.2);
                  textColor = Colors.green;
                } else if (isSelected && !isCorrectOption) {
                  bgColor = Colors.red.withOpacity(0.2);
                  textColor = Colors.red;
                }
              } else if (isSelected) {
                bgColor = Theme.of(context).colorScheme.primaryContainer;
                textColor = Theme.of(context).colorScheme.onPrimaryContainer;
              }

              return InkWell(
                onTap: reviewMode ? null : () => onAnswer(optIndex),
                borderRadius: BorderRadius.circular(8),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  margin: const EdgeInsets.only(bottom: 8),
                  decoration: BoxDecoration(
                    color: bgColor,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: isSelected || isCorrectOption
                          ? (reviewMode ? (isCorrectOption ? Colors.green : Colors.red) : Theme.of(context).colorScheme.primary)
                          : Theme.of(context).colorScheme.outlineVariant,
                      width: isSelected || isCorrectOption ? 2 : 1,
                    ),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        reviewMode
                            ? (isCorrectOption ? CupertinoIcons.checkmark_circle_fill : CupertinoIcons.circle)
                            : (isSelected ? CupertinoIcons.checkmark_circle_fill : CupertinoIcons.circle),
                        color: textColor ?? Theme.of(context).colorScheme.onSurfaceVariant,
                        size: 20,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          optText,
                          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                                color: textColor,
                              ),
                        ),
                      ),
                    ],
                  ),
                ),
              );
            }),
          ],
        ),
      ),
    );
  }
}