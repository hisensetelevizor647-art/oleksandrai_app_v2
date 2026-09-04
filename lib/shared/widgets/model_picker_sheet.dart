import 'dart:ui' show ImageFilter;
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../../../core/models/ai_model_profile.dart';

class ModelPickerSheet extends StatefulWidget {
  const ModelPickerSheet({
    super.key,
    required this.selectedId,
    required this.profiles,
    required this.onSelected,
  });

  final String selectedId;
  final List<AiModelProfile> profiles;
  final ValueChanged<String> onSelected;

  static Future<void> show(
    BuildContext context, {
    required String selectedId,
    required List<AiModelProfile> profiles,
    required ValueChanged<String> onSelected,
  }) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => ModelPickerSheet(
        selectedId: selectedId,
        profiles: profiles,
        onSelected: onSelected,
      ),
    );
  }

  @override
  State<ModelPickerSheet> createState() => _ModelPickerSheetState();
}

class _ModelPickerSheetState extends State<ModelPickerSheet> {
  late bool _expandOld30;
  late bool _expandOldest;

  // Group identifiers
  static const _top40Ids = ['ultra-4', 'pro-4', 'fast-4', 'thinking-4', 'jules-4', 'design-1-3'];
  static const _old30Ids = ['pro-3', 'fast-3', 'thinking-3', 'ultra-3', 'jules', 'design-1-2'];
  static const _oldestIds = ['pro', 'flash', 'thinking'];

  @override
  void initState() {
    super.initState();
    // Auto-expand if the active model belongs to that section
    _expandOld30 = _old30Ids.contains(widget.selectedId);
    _expandOldest = _oldestIds.contains(widget.selectedId);
  }

  AiModelProfile? _findProfile(String id) {
    for (final p in widget.profiles) {
      if (p.id == id) return p;
    }
    // Fallback if not found in custom profiles list
    for (final p in AiModelProfile.fallbackProfiles) {
      if (p.id == id) return p;
    }
    return null;
  }

  Widget _buildModelItem(BuildContext context, AiModelProfile profile) {
    final isSelected = profile.id == widget.selectedId;
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () {
          widget.onSelected(profile.id);
          Navigator.of(context).pop();
        },
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
          decoration: BoxDecoration(
            color: isSelected
                ? (isDark
                    ? Colors.white.withValues(alpha: 0.12)
                    : Colors.black.withValues(alpha: 0.07))
                : Colors.transparent,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: isSelected
                  ? (isDark
                      ? Colors.white.withValues(alpha: 0.5)
                      : Colors.black.withValues(alpha: 0.5))
                  : Colors.transparent,
              width: 1,
            ),
          ),
          child: Row(
            children: [
              Icon(
                isSelected ? CupertinoIcons.checkmark_circle_fill : CupertinoIcons.circle,
                size: 20,
                color: isSelected
                    ? (isDark ? Colors.white : Colors.black)
                    : scheme.onSurfaceVariant.withValues(alpha: 0.5),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  profile.displayName,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                    color: scheme.onSurface,
                  ),
                ),
              ),
              if (profile.id == 'jules-4' || profile.id == 'ultra-4')
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  decoration: BoxDecoration(
                    color: scheme.primaryContainer.withValues(alpha: 0.5),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    profile.id == 'jules-4' ? 'Agent' : 'Ultra',
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                      color: scheme.primary,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    // Top 4.0 models and design 1.3
    final topProfiles = _top40Ids
        .map(_findProfile)
        .whereType<AiModelProfile>()
        .toList();

    // Old 3.0 models and design 1.2
    final old30Profiles = _old30Ids
        .map(_findProfile)
        .whereType<AiModelProfile>()
        .toList();

    // Oldest models
    final oldestProfiles = _oldestIds
        .map(_findProfile)
        .whereType<AiModelProfile>()
        .toList();

    return Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.85,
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
              // Header Drag handle
              Container(
                width: 40,
                height: 4,
                margin: const EdgeInsets.only(top: 10, bottom: 6),
                decoration: BoxDecoration(
                  color: scheme.onSurfaceVariant.withValues(alpha: 0.3),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),

              // Title Row
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 4, 12, 8),
                child: Row(
                  children: [
                    const Icon(CupertinoIcons.sparkles, size: 20),
                    const SizedBox(width: 8),
                    Text(
                      'Вибір моделі ШІ',
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.bold,
                          ),
                    ),
                    const Spacer(),
                    IconButton(
                      icon: const Icon(CupertinoIcons.xmark, size: 18),
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                  ],
                ),
              ),
              const Divider(height: 1),

              // Scrollable list of models
              Flexible(
                child: ListView(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  shrinkWrap: true,
                  children: [
                    // 1. All 4.0 models and design 1.3
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 6, 16, 6),
                      child: Text(
                        'Моделі 4.0 та Design',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: scheme.onSurfaceVariant,
                          letterSpacing: 0.5,
                        ),
                      ),
                    ),
                    ...topProfiles.map((p) => _buildModelItem(context, p)),

                    const SizedBox(height: 8),
                    const Divider(height: 1, indent: 16, endIndent: 16),
                    const SizedBox(height: 4),

                    // 2. Old 3.0 models (collapsible/expandable)
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(14),
                        onTap: () => setState(() => _expandOld30 = !_expandOld30),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                          decoration: BoxDecoration(
                            color: scheme.surfaceContainerHighest.withValues(alpha: 0.4),
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: Row(
                            children: [
                              Icon(
                                _expandOld30
                                    ? CupertinoIcons.chevron_down
                                    : CupertinoIcons.chevron_forward,
                                size: 16,
                                color: scheme.onSurfaceVariant,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  'Old 3.0 models',
                                  style: TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w600,
                                    color: scheme.onSurface,
                                  ),
                                ),
                              ),
                              Text(
                                '${old30Profiles.length} моделей',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: scheme.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    if (_expandOld30) ...[
                      const SizedBox(height: 4),
                      ...old30Profiles.map((p) => _buildModelItem(context, p)),
                    ],

                    const SizedBox(height: 4),

                    // 3. Oldest models (collapsible/expandable)
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(14),
                        onTap: () => setState(() => _expandOldest = !_expandOldest),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                          decoration: BoxDecoration(
                            color: scheme.surfaceContainerHighest.withValues(alpha: 0.4),
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: Row(
                            children: [
                              Icon(
                                _expandOldest
                                    ? CupertinoIcons.chevron_down
                                    : CupertinoIcons.chevron_forward,
                                size: 16,
                                color: scheme.onSurfaceVariant,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  'Oldest models',
                                  style: TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w600,
                                    color: scheme.onSurface,
                                  ),
                                ),
                              ),
                              Text(
                                '${oldestProfiles.length} моделей',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: scheme.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    if (_expandOldest) ...[
                      const SizedBox(height: 4),
                      ...oldestProfiles.map((p) => _buildModelItem(context, p)),
                    ],

                    const SizedBox(height: 12),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
