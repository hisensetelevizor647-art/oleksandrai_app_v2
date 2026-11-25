import 'dart:ui' show ImageFilter;
import 'package:flutter/material.dart';

import '../../core/models/ai_model_profile.dart';
import '../../core/models/thinking_budget.dart';

const _pickerTexts = <String, Map<String, String>>{
  'title': {'uk': 'Моделі', 'en': 'Models', 'sk': 'Modely'},
  'old': {'uk': 'Старі моделі', 'en': 'Older models', 'sk': 'Staršie modely'},
  'thinking': {'uk': 'Рівень мислення', 'en': 'Thinking effort', 'sk': 'Úroveň uvažovania'},
  'off': {'uk': 'Off', 'en': 'Off', 'sk': 'Off'},
  'low': {'uk': 'Low', 'en': 'Low', 'sk': 'Low'},
  'med': {'uk': 'Med', 'en': 'Medium', 'sk': 'Med'},
  'high': {'uk': 'High', 'en': 'High', 'sk': 'High'},
  'super': {'uk': 'Супер', 'en': 'Super', 'sk': 'Super'},
  'super_long': {'uk': 'Супер думання', 'en': 'Super thinking', 'sk': 'Super uvažovanie'},
};

const _modelDescriptions = <String, Map<String, String>>{
  'ultra-4': {'uk': 'Флагман, мислення', 'en': 'Flagship, thinking', 'sk': 'Vlajková, uvažovanie'},
  'pro-4': {'uk': 'Розумний, точний', 'en': 'Smart, precise', 'sk': 'Múdry, presný'},
  'fast-4': {'uk': 'Швидкі відповіді', 'en': 'Fast replies', 'sk': 'Rýchle odpovede'},
  'thinking-4': {'uk': 'Глибокі міркування', 'en': 'Deep reasoning', 'sk': 'Hlboké úvahy'},
  'jules-4': {'uk': 'Агент, код', 'en': 'Agent, code', 'sk': 'Agent, kód'},
  'design-1-3': {'uk': 'Дизайн, інтерфейси', 'en': 'Design, UI', 'sk': 'Dizajn, rozhrania'},
  'pro-3': {'uk': 'Класичний універсал', 'en': 'Classic all-rounder', 'sk': 'Klasický univerzál'},
  'fast-3': {'uk': 'Легка швидка модель', 'en': 'Light fast model', 'sk': 'Ľahký rýchly model'},
  'thinking-3': {'uk': 'Покрокова логіка', 'en': 'Step-by-step logic', 'sk': 'Kroková logika'},
  'ultra-3': {'uk': 'Попередній флагман', 'en': 'Previous flagship', 'sk': 'Predošlá vlajková'},
  'jules': {'uk': 'Кодинг-асистент', 'en': 'Coding assistant', 'sk': 'Kódovací asistent'},
  'design-1-2': {'uk': 'Ранній дизайн-модель', 'en': 'Earlier design model', 'sk': 'Starší dizajn model'},
  'pro': {'uk': 'Базова Pro-модель', 'en': 'Base Pro model', 'sk': 'Základný Pro model'},
  'flash': {'uk': 'Базова швидка модель', 'en': 'Base fast model', 'sk': 'Základný rýchly model'},
  'thinking': {'uk': 'Базове мислення', 'en': 'Base reasoning', 'sk': 'Základné uvažovanie'},
};

String _tr(String key, String lang) =>
    _pickerTexts[key]?[lang] ?? _pickerTexts[key]?['en'] ?? key;

class ModelPickerSheet extends StatefulWidget {
  const ModelPickerSheet({
    super.key,
    required this.selectedId,
    required this.profiles,
    required this.onSelected,
    this.language = 'uk',
  });

  final String selectedId;
  final List<AiModelProfile> profiles;
  final ValueChanged<String> onSelected;
  final String language;

  static Future<void> show(
    BuildContext context, {
    required String selectedId,
    required List<AiModelProfile> profiles,
    required ValueChanged<String> onSelected,
    String language = 'uk',
  }) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => ModelPickerSheet(
        selectedId: selectedId,
        profiles: profiles,
        onSelected: onSelected,
        language: language,
      ),
    );
  }

  @override
  State<ModelPickerSheet> createState() => _ModelPickerSheetState();
}

class _ModelPickerSheetState extends State<ModelPickerSheet> {
  static const _activeIds = ['ultra-4', 'pro-4', 'fast-4', 'thinking-4', 'jules-4', 'design-1-3'];
  static const _oldIds = [
    'pro-3', 'fast-3', 'thinking-3', 'ultra-3', 'jules', 'design-1-2', 'pro', 'flash', 'thinking',
  ];
  static const double _cardHeight = 50;

  late String _selected = widget.selectedId;

  AiModelProfile? _find(String id) {
    for (final p in widget.profiles) {
      if (p.id == id) return p;
    }
    for (final p in AiModelProfile.fallbackProfiles) {
      if (p.id == id) return p;
    }
    return null;
  }

  Widget _card(BuildContext context, AiModelProfile p) {
    final scheme = Theme.of(context).colorScheme;
    final selected = p.id == _selected;
    final desc = _modelDescriptions[p.id]?[widget.language];
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: SizedBox(
        height: _cardHeight,
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: () {
            setState(() => _selected = p.id);
            widget.onSelected(p.id);
          },
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: BoxDecoration(
              color: selected ? scheme.primary.withValues(alpha: 0.12) : Colors.transparent,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: selected ? scheme.primary.withValues(alpha: 0.5) : Colors.transparent,
              ),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              p.displayName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                              ),
                            ),
                          ),
                          if (p.id == 'design-1-3') ...[
                            const SizedBox(width: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                              decoration: BoxDecoration(
                                color: scheme.primaryContainer,
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                'new',
                                style: TextStyle(
                                  fontSize: 9,
                                  fontWeight: FontWeight.w700,
                                  color: scheme.onPrimaryContainer,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                      if (desc != null)
                        Text(
                          desc,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 11, color: scheme.onSurfaceVariant),
                        ),
                    ],
                  ),
                ),
                if (selected) Icon(Icons.check_rounded, size: 20, color: scheme.primary),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _slider(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final lang = widget.language;
    final labels = [
      _tr('off', lang),
      _tr('low', lang),
      _tr('med', lang),
      _tr('high', lang),
      _tr('super', lang),
    ];
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  _tr('thinking', lang),
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ),
              Text(
                ThinkingBudget.index == 4 ? _tr('super_long', lang) : labels[ThinkingBudget.index],
                style: TextStyle(fontSize: 12, color: scheme.primary, fontWeight: FontWeight.w700),
              ),
            ],
          ),
          SliderTheme(
            data: SliderTheme.of(context).copyWith(trackHeight: 3),
            child: Slider(
              min: 0,
              max: 4,
              divisions: 4,
              value: ThinkingBudget.index.toDouble(),
              onChanged: (v) => setState(() => ThinkingBudget.index = v.round()),
            ),
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              for (var i = 0; i < labels.length; i++)
                InkWell(
                  onTap: () => setState(() => ThinkingBudget.index = i),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 2),
                    child: Text(
                      labels[i],
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: i == ThinkingBudget.index ? FontWeight.w700 : FontWeight.w500,
                        color: i == ThinkingBudget.index ? scheme.primary : scheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final active = _activeIds.map(_find).whereType<AiModelProfile>().toList();
    final old = _oldIds.map(_find).whereType<AiModelProfile>().toList();
    final lang = widget.language;
    return Container(
      constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.85),
      margin: const EdgeInsets.fromLTRB(12, 0, 12, 16),
      decoration: BoxDecoration(
        color: scheme.surface.withValues(alpha: 0.96),
        borderRadius: BorderRadius.circular(26),
        border: Border.all(color: scheme.outlineVariant.withValues(alpha: 0.5)),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(26),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
          child: SafeArea(
            top: false,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(18, 16, 18, 8),
                  child: Row(
                    children: [
                      Text(
                        _tr('title', lang),
                        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                      ),
                      const Spacer(),
                      Text(
                        '${active.length + old.length}',
                        style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
                      ),
                    ],
                  ),
                ),
                SizedBox(
                  height: _cardHeight * 3 + 12,
                  child: ShaderMask(
                    shaderCallback: (rect) => const LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        Color(0x00FFFFFF),
                        Color(0xFFFFFFFF),
                        Color(0xFFFFFFFF),
                        Color(0x00FFFFFF),
                      ],
                      stops: [0, .06, .94, 1],
                    ).createShader(rect),
                    blendMode: BlendMode.dstIn,
                    child: ListView(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      children: [
                        ...active.map((p) => _card(context, p)),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(18, 10, 18, 4),
                          child: Text(
                            _tr('old', lang),
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                        ...old.map((p) => _card(context, p)),
                      ],
                    ),
                  ),
                ),
                if (_selected == 'ultra-4') _slider(context) else const SizedBox(height: 10),
              ],
            ),
          ),
        ),
      ),
    );
  }
}