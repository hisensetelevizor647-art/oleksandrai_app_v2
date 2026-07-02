import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

class LearnSummaryWidget extends StatelessWidget {
  const LearnSummaryWidget({
    super.key,
    required this.title,
    required this.topics,
    required this.progress,
    this.onVoiceSummary,
    this.showVoiceButton = true,
  });

  final String title;
  final List<LearnTopic> topics;
  final double progress; // 0.0 to 1.0
  final VoidCallback? onVoiceSummary;
  final bool showVoiceButton;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.all(12),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    title,
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                  ),
                ),
                if (showVoiceButton && onVoiceSummary != null)
                  IconButton.filled(
                    onPressed: onVoiceSummary,
                    icon: const Icon(CupertinoIcons.speaker_2_fill),
                    tooltip: 'Голосова зводка',
                  ),
              ],
            ),
            const SizedBox(height: 16),
            
            // Progress bar
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'Загальний прогрес',
                      style: Theme.of(context).textTheme.bodyMedium,
                    ),
                    Text(
                      '${(progress * 100).round()}%',
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                            fontWeight: FontWeight.bold,
                          ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: LinearProgressIndicator(
                    value: progress,
                    backgroundColor: Theme.of(context).colorScheme.surfaceContainerHighest,
                    valueColor: AlwaysStoppedAnimation<Color>(
                      _getProgressColor(progress),
                    ),
                    minHeight: 8,
                  ),
                ),
              ],
            ),
            
            const SizedBox(height: 20),
            
            // Topics with progress bars
            Text(
              'Теми та відповідність',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
            ),
            const SizedBox(height: 12),
            
            ...topics.map((topic) => _TopicProgressItem(topic: topic)),
            
            const SizedBox(height: 16),
            
            // Statistics
            _buildStatistics(context),
          ],
        ),
      ),
    );
  }

  Widget _buildStatistics(BuildContext context) {
    final completedTopics = topics.where((t) => t.progress >= 1.0).length;
    final inProgressTopics = topics.where((t) => t.progress > 0 && t.progress < 1.0).length;
    final notStartedTopics = topics.where((t) => t.progress == 0).length;

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceAround,
        children: [
          _StatItem(
            icon: CupertinoIcons.checkmark_circle_fill,
            color: Colors.green,
            label: 'Завершено',
            value: completedTopics.toString(),
          ),
          _StatItem(
            icon: CupertinoIcons.play_circle_fill,
            color: Colors.orange,
            label: 'В процесі',
            value: inProgressTopics.toString(),
          ),
          _StatItem(
            icon: CupertinoIcons.circle,
            color: Colors.grey,
            label: 'Не почато',
            value: notStartedTopics.toString(),
          ),
        ],
      ),
    );
  }

  Color _getProgressColor(double progress) {
    if (progress >= 0.8) return Colors.green;
    if (progress >= 0.5) return Colors.blue;
    if (progress >= 0.3) return Colors.orange;
    return Colors.red;
  }
}

class _TopicProgressItem extends StatelessWidget {
  const _TopicProgressItem({required this.topic});

  final LearnTopic topic;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  topic.name,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w500,
                      ),
                ),
              ),
              Text(
                '${(topic.progress * 100).round()}%',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: _getProgressColor(topic.progress),
                      fontWeight: FontWeight.bold,
                    ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: topic.progress,
              backgroundColor: Theme.of(context).colorScheme.surfaceContainerHighest,
              valueColor: AlwaysStoppedAnimation<Color>(
                _getProgressColor(topic.progress),
              ),
              minHeight: 4,
            ),
          ),
          if (topic.description != null && topic.description!.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              topic.description!,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
            ),
          ],
        ],
      ),
    );
  }

  Color _getProgressColor(double progress) {
    if (progress >= 1.0) return Colors.green;
    if (progress >= 0.5) return Colors.blue;
    if (progress >= 0.3) return Colors.orange;
    return Colors.red;
  }
}

class _StatItem extends StatelessWidget {
  const _StatItem({
    required this.icon,
    required this.color,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final Color color;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Icon(icon, color: color, size: 24),
        const SizedBox(height: 4),
        Text(
          value,
          style: Theme.of(context).textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.bold,
              ),
        ),
        Text(
          label,
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
        ),
      ],
    );
  }
}

class LearnTopic {
  final String name;
  final double progress; // 0.0 to 1.0
  final String? description;
  final List<String>? subtopics;

  LearnTopic({
    required this.name,
    required this.progress,
    this.description,
    this.subtopics,
  });

  LearnTopic copyWith({
    String? name,
    double? progress,
    String? description,
    List<String>? subtopics,
  }) {
    return LearnTopic(
      name: name ?? this.name,
      progress: progress ?? this.progress,
      description: description ?? this.description,
      subtopics: subtopics ?? this.subtopics,
    );
  }
}