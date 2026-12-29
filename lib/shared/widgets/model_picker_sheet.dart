import 'package:flutter/material.dart';

import '../../core/enums/app_mode.dart';
import '../../core/models/ai_model_profile.dart';
import '../../core/models/thinking_budget.dart';
import 'oa_icons.dart';

const _pickerTexts = <String, Map<String, String>>{
  'title': {'uk': 'Моделі', 'en': 'Models', 'sk': 'Modely'},
  'title_images': {'uk': 'Photo Studio', 'en': 'Photo Studio', 'sk': 'Photo Studio'},
  'title_code': {'uk': 'Моделі для коду', 'en': 'Code models', 'sk': 'Modely pre kód'},
  'title_search': {'uk': 'Deep Research', 'en': 'Deep Research', 'sk': 'Deep Research'},
  'old': {'uk': 'Старі моделі', 'en': 'Older models', 'sk': 'Staršie modely'},
  'thinking': {'uk': 'Рівень мислення', 'en': 'Thinking effort', 'sk': 'Úroveň uvažovania'},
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
  'design-1-2': {'uk': 'Рання дизайн-модель', 'en': 'Earlier design model', 'sk': 'Starší dizajn model'},
  'pro': {'uk': 'Базова Pro-модель', 'en': 'Base Pro model', 'sk': 'Základný Pro model'},
  'flash': {'uk': 'Базова швидка модель', 'en': 'Base fast model', 'sk': 'Základný rýchly model'},
  'thinking': {'uk': 'Базове мислення', 'en': 'Base reasoning', 'sk': 'Základné uvažovanie'},
  'image_fast': {'uk': 'Швидка генерація зображень', 'en': 'Fast image generation', 'sk': 'Rýchle generovanie obrázkov'},
  'image_pro': {'uk': 'Висока якість і деталізація', 'en': 'High quality and detail', 'sk': 'Vysoká kvalita a detail'},
};

const _canonicalDisplayNames = <String, String>{
  'ultra-4': '4.0 ultra',
  'pro-4': '4.0 pro',
  'fast-4': '4.0 fast',
  'thinking-4': '4.0 thinking',
  'jules-4': '4.0 Agent',
  'design-1-3': 'design 1.3',
};

String _tr(String key, String lang) =>
    _pickerTexts[key]?[lang] ?? _pickerTexts[key]?['en'] ?? key;

/// Returns a safe, user-facing model label that never exposes internal IDs.
String safeModelDisplayName(AiModelProfile profile) {
  final canonical = _canonicalDisplayNames[profile.id];
  if (canonical != null) return canonical;
  final raw = profile.displayName.trim();
  if (raw.toLowerCase().contains('helium')) return '4.0 ultra';
  return raw;
}

class ModelPickerSheet extends StatefulWidget {
  const ModelPickerSheet({
    super.key,
    required this.selectedId,
    required this.profiles,
    required this.onSelected,
    this.language = 'uk',
    this.mode = AppMode.chat,
    this.onThinkingLevelChanged,
  });

  final String selectedId;
  final List<AiModelProfile> profiles;
  final ValueChanged<String> onSelected;
  final String language;
  final AppMode mode;
  final ValueChanged<String>? onThinkingLevelChanged;

  static Future<void> show(
    BuildContext context, {
    required String selectedId,
    required List<AiModelProfile> profiles,
    required ValueChanged<String> onSelected,
    String language = 'uk',
    AppMode mode = AppMode.chat,
    ValueChanged<String>? onThinkingLevelChanged,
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
        mode: mode,
        onThinkingLevelChanged: onThinkingLevelChanged,
      ),
    );
  }

  @override
  State<ModelPickerSheet> createState() => _ModelPickerSheetState();
}

class _ModelPickerSheetState extends State<ModelPickerSheet> {
  static const _chatActiveIds = [
    'ultra-4',
    'pro-4',
    'fast-4',
    'thinking-4',
    'jules-4',
    'design-1-3',
  ];
  static const _codeActiveIds = [
    'pro-4',
    'ultra-4',
    'thinking-4',
    'design-1-3',
    'fast-4',
  ];
  static const _searchActiveIds = [
    'ultra-4',
    'pro-4',
    'thinking-4',
    'fast-4',
  ];
  static const _oldIds = [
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
  static const double _cardHeight = 56;

  late String _selected = widget.selectedId;
  late bool _oldExpanded = _oldIds.contains(widget.selectedId);

  AiModelProfile? _find(String id) {
    for (final p in widget.profiles) {
      if (p.id == id) return p;
    }
    for (final p in AiModelProfile.fallbackProfiles) {
      if (p.id == id) return p;
    }
    return null;
  }

  bool _isImageFastSelected() {
    final s = _selected.trim().toLowerCase();
    return s == 'fast' || s == 'image-fast' || s == 'image_fast';
  }

  bool _isImageProSelected() {
    final s = _selected.trim().toLowerCase();
    return s == 'pro' || s == 'image-pro' || s == 'image_pro' || s == 'ultra';
  }

  Widget _tile({
    required BuildContext context,
    required String title,
    String? subtitle,
    required bool selected,
    required VoidCallback onTap,
    String? badge,
    String? leadingSvg,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final fg = isDark ? const Color(0xFFFAFAFA) : const Color(0xFF09090B);
    final muted = isDark ? const Color(0xFFA1A1AA) : const Color(0xFF52525B);
    final selectedBg = isDark ? const Color(0xFF18181B) : const Color(0xFFF4F4F5);
    final border = selected
        ? (isDark ? const Color(0xFFFAFAFA).withValues(alpha: 0.45) : const Color(0xFF09090B).withValues(alpha: 0.45))
        : Colors.transparent;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
      child: Material(
        color: selected ? selectedBg : Colors.transparent,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: onTap,
          child: Container(
            constraints: const BoxConstraints(minHeight: _cardHeight),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: border),
            ),
            child: Row(
              children: [
                if (leadingSvg != null) ...[
                  Container(
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(
                      color: selected ? fg : selectedBg,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Center(
                      child: OaIcons.icon(
                        leadingSvg,
                        size: 17,
                        color: selected
                            ? (isDark ? const Color(0xFF09090B) : const Color(0xFFFFFFFF))
                            : fg,
                      ),
                    ),
                  ),
                  const SizedBox(width: 11),
                ],
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 14.5,
                                fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                                color: fg,
                              ),
                            ),
                          ),
                          if (badge != null) ...[
                            const SizedBox(width: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                              decoration: BoxDecoration(
                                color: isDark ? const Color(0xFF27272A) : const Color(0xFFE4E4E7),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                badge,
                                style: TextStyle(
                                  fontSize: 9.5,
                                  fontWeight: FontWeight.w700,
                                  color: fg,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                      if (subtitle != null)
                        Text(
                          subtitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 11.5, color: muted),
                        ),
                    ],
                  ),
                ),
                if (selected) OaIcons.icon(OaIcons.check, size: 19, color: fg),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _modelCard(BuildContext context, AiModelProfile p) {
    final desc = _modelDescriptions[p.id]?[widget.language];
    final svg = switch (p.id) {
      'ultra-4' => OaIcons.thinking,
      'thinking-4' || 'thinking-3' || 'thinking' => OaIcons.thinking,
      'jules-4' || 'jules' => OaIcons.codeEditor,
      'design-1-3' || 'design-1-2' => OaIcons.canvas,
      _ => OaIcons.spark,
    };
    return _tile(
      context: context,
      title: safeModelDisplayName(p),
      subtitle: desc,
      badge: p.id == 'design-1-3' ? 'new' : null,
      leadingSvg: svg,
      selected: p.id == _selected,
      onTap: () {
        setState(() => _selected = p.id);
        widget.onSelected(p.id);
      },
    );
  }

  Widget _thinkingSlider(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final fg = isDark ? const Color(0xFFFAFAFA) : const Color(0xFF09090B);
    final muted = isDark ? const Color(0xFFA1A1AA) : const Color(0xFF52525B);
    final border = isDark ? const Color(0xFF27272A) : const Color(0xFFE4E4E7);
    final surface = isDark ? const Color(0xFF18181B) : const Color(0xFFF4F4F5);
    final lang = widget.language;
    final shortLabels = ThinkingBudget.shortLabels;
    final fullLabels = ThinkingBudget.fullLabels;
    final safeIdx = ThinkingBudget.index.clamp(0, shortLabels.length - 1);

    void updateIndex(int next) {
      final clamped = next.clamp(0, shortLabels.length - 1);
      setState(() => ThinkingBudget.index = clamped);
      widget.onThinkingLevelChanged?.call(ThinkingBudget.level);
    }

    return Container(
      margin: const EdgeInsets.fromLTRB(12, 4, 12, 12),
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 10),
      decoration: BoxDecoration(
        color: surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              OaIcons.icon(OaIcons.thinking, size: 16, color: fg),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  _tr('thinking', lang),
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: muted,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: fg,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  fullLabels[safeIdx],
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: isDark ? const Color(0xFF09090B) : const Color(0xFFFFFFFF),
                  ),
                ),
              ),
            ],
          ),
          SliderTheme(
            data: SliderTheme.of(context).copyWith(
              trackHeight: 3,
              activeTrackColor: fg,
              inactiveTrackColor: border,
              thumbColor: fg,
              overlayColor: fg.withValues(alpha: 0.1),
            ),
            child: Slider(
              min: 0,
              max: 4,
              divisions: 4,
              value: safeIdx.toDouble(),
              onChanged: (v) => updateIndex(v.round()),
            ),
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              for (var i = 0; i < shortLabels.length; i++)
                InkWell(
                  borderRadius: BorderRadius.circular(8),
                  onTap: () => updateIndex(i),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                    child: Text(
                      shortLabels[i],
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: i == safeIdx ? FontWeight.w700 : FontWeight.w500,
                        color: i == safeIdx ? fg : muted,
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

  String _sheetTitle() {
    switch (widget.mode) {
      case AppMode.images:
        return _tr('title_images', widget.language);
      case AppMode.code:
        return _tr('title_code', widget.language);
      case AppMode.search:
        return _tr('title_search', widget.language);
      default:
        return _tr('title', widget.language);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final sheetBg = isDark ? const Color(0xFF09090B) : const Color(0xFFFFFFFF);
    final border = isDark ? const Color(0xFF27272A) : const Color(0xFFE4E4E7);
    final fg = isDark ? const Color(0xFFFAFAFA) : const Color(0xFF09090B);
    final muted = isDark ? const Color(0xFFA1A1AA) : const Color(0xFF52525B);
    final lang = widget.language;

    final isImagesMode = widget.mode == AppMode.images;
    final activeIds = switch (widget.mode) {
      AppMode.code => _codeActiveIds,
      AppMode.search => _searchActiveIds,
      _ => _chatActiveIds,
    };
    final showOlderSection = !isImagesMode &&
        widget.mode != AppMode.code &&
        widget.mode != AppMode.search;
    final activeProfiles = isImagesMode
        ? const <AiModelProfile>[]
        : activeIds.map(_find).whereType<AiModelProfile>().toList(growable: false);
    final oldProfiles = showOlderSection
        ? _oldIds.map(_find).whereType<AiModelProfile>().toList(growable: false)
        : const <AiModelProfile>[];

    final showUltraSlider = !isImagesMode && _selected == 'ultra-4';

    return Container(
      constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.85),
      decoration: BoxDecoration(
        color: sheetBg,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        border: Border.all(color: border),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 10),
            Container(
              width: 36,
              height: 4,
              decoration: BoxDecoration(
                color: muted.withValues(alpha: 0.35),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 12, 18, 10),
              child: Row(
                children: [
                  Text(
                    _sheetTitle(),
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: fg,
                    ),
                  ),
                  const Spacer(),
                  if (!isImagesMode)
                    Text(
                      '${activeProfiles.length + oldProfiles.length}',
                      style: TextStyle(fontSize: 12, color: muted),
                    )
                  else
                    Text(
                      '2',
                      style: TextStyle(fontSize: 12, color: muted),
                    ),
                ],
              ),
            ),
            Divider(height: 1, color: border),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                padding: const EdgeInsets.symmetric(vertical: 8),
                children: [
                  if (isImagesMode) ...[
                    _tile(
                      context: context,
                      title: 'Image Fast',
                      subtitle: _modelDescriptions['image_fast']?[lang],
                      leadingSvg: OaIcons.spark,
                      selected: _isImageFastSelected(),
                      onTap: () {
                        setState(() => _selected = 'fast');
                        widget.onSelected('fast');
                      },
                    ),
                    _tile(
                      context: context,
                      title: 'Image Pro',
                      subtitle: _modelDescriptions['image_pro']?[lang],
                      leadingSvg: OaIcons.photoStudio,
                      selected: _isImageProSelected(),
                      onTap: () {
                        setState(() => _selected = 'pro');
                        widget.onSelected('pro');
                      },
                    ),
                  ] else ...[
                    ...activeProfiles.map((p) => _modelCard(context, p)),
                    if (showOlderSection && oldProfiles.isNotEmpty) ...[
                      Padding(
                        padding: const EdgeInsets.fromLTRB(12, 6, 12, 2),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(12),
                          onTap: () => setState(() => _oldExpanded = !_oldExpanded),
                          child: Container(
                            constraints: const BoxConstraints(minHeight: 42),
                            padding: const EdgeInsets.symmetric(horizontal: 10),
                            child: Row(
                              children: [
                                Text(
                                  _tr('old', lang),
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                    color: muted,
                                  ),
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  '(${oldProfiles.length})',
                                  style: TextStyle(fontSize: 11.5, color: muted),
                                ),
                                const Spacer(),
                                AnimatedRotation(
                                  turns: _oldExpanded ? 0.5 : 0,
                                  duration: const Duration(milliseconds: 180),
                                  child: OaIcons.icon(
                                    OaIcons.chevronDown,
                                    size: 16,
                                    color: muted,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      AnimatedCrossFade(
                        firstChild: const SizedBox.shrink(),
                        secondChild: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: oldProfiles.map((p) => _modelCard(context, p)).toList(growable: false),
                        ),
                        crossFadeState: _oldExpanded
                            ? CrossFadeState.showSecond
                            : CrossFadeState.showFirst,
                        duration: const Duration(milliseconds: 200),
                      ),
                    ],
                  ],
                ],
              ),
            ),
            if (showUltraSlider) _thinkingSlider(context) else const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }
}
