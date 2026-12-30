import 'package:flutter/material.dart';

import 'oa_icons.dart';

/// Represents a URL attached to the prompt (either explicit via Link dialog or auto-detected).
class PromptLinkAttachment {
  const PromptLinkAttachment({
    required this.url,
    this.title,
    this.content,
    this.isLoading = false,
    this.error,
  });

  final String url;
  final String? title;
  final String? content;
  final bool isLoading;
  final String? error;

  String get displayLabel {
    final t = (title ?? '').trim();
    if (t.isNotEmpty) return t;
    final uri = Uri.tryParse(url);
    if (uri != null && uri.host.isNotEmpty) {
      final path = uri.path.length > 18 ? '${uri.path.substring(0, 18)}…' : uri.path;
      return '${uri.host}$path';
    }
    return url.length > 32 ? '${url.substring(0, 32)}…' : url;
  }

  PromptLinkAttachment copyWith({
    String? url,
    String? title,
    String? content,
    bool? isLoading,
    String? error,
    bool clearError = false,
  }) {
    return PromptLinkAttachment(
      url: url ?? this.url,
      title: title ?? this.title,
      content: content ?? this.content,
      isLoading: isLoading ?? this.isLoading,
      error: clearError ? null : (error ?? this.error),
    );
  }
}

/// Inline trilingual lookup for PromptBar & `+` bottom sheet labels.
/// Keeps mandatory brand/mode names strictly untranslated across uk/en/sk.
class _PromptTexts {
  static const Map<String, Map<String, String>> _map = {
    'add_attachment': {'uk': 'Додати', 'en': 'Add', 'sk': 'Pridať'},
    'camera': {'uk': 'Камера', 'en': 'Camera', 'sk': 'Kamera'},
    'gallery': {'uk': 'Галерея', 'en': 'Gallery', 'sk': 'Galéria'},
    'files': {'uk': 'Файли', 'en': 'Files', 'sk': 'Súbory'},
    'link': {'uk': 'Посилання', 'en': 'Link', 'sk': 'Odkaz'},
    'connectors': {'uk': 'Connectors', 'en': 'Connectors', 'sk': 'Connectors'},
    'modes_label': {'uk': 'Режими', 'en': 'Modes', 'sk': 'Režimy'},
    'fast_research': {'uk': 'Fast Research', 'en': 'Fast Research', 'sk': 'Fast Research'},
    'photo_gen': {'uk': 'Генерація фото', 'en': 'Photo Generation', 'sk': 'Generovanie fotiek'},
    'code_editor': {'uk': 'Редактор коду', 'en': 'Code Editor', 'sk': 'Editor kódu'},
    'more': {'uk': '... Більше', 'en': '... More', 'sk': '... Viac'},
    'less': {'uk': 'Менше', 'en': 'Less', 'sk': 'Menej'},
    'deep_research': {'uk': 'Deep Research', 'en': 'Deep Research', 'sk': 'Deep Research'},
    'photo_studio': {'uk': 'Photo Studio', 'en': 'Photo Studio', 'sk': 'Photo Studio'},
    'tests': {'uk': 'Oleksandrtest', 'en': 'Oleksandrtest', 'sk': 'Oleksandrtest'},
    'learn_mode': {'uk': 'Learn Mode', 'en': 'Learn Mode', 'sk': 'Learn Mode'},
    'link_dialog_title': {'uk': 'Додати посилання', 'en': 'Add link', 'sk': 'Pridať odkaz'},
    'link_hint': {'uk': 'https://example.com/article', 'en': 'https://example.com/article', 'sk': 'https://example.com/article'},
    'cancel': {'uk': 'Скасувати', 'en': 'Cancel', 'sk': 'Zrušiť'},
    'add': {'uk': 'Додати', 'en': 'Add', 'sk': 'Pridať'},
    'mic': {'uk': 'Мікрофон', 'en': 'Microphone', 'sk': 'Mikrofón'},
    'stop_mic': {'uk': 'Зупинити мікрофон', 'en': 'Stop microphone', 'sk': 'Zastaviť mikrofón'},
    'send': {'uk': 'Надіслати', 'en': 'Send', 'sk': 'Odoslať'},
    'stop': {'uk': 'Зупинити', 'en': 'Stop', 'sk': 'Zastaviť'},
    'refine': {'uk': 'Покращити запит', 'en': 'Improve prompt', 'sk': 'Vylepšiť prompt'},
    'voice_mode': {'uk': 'Голосовий режим', 'en': 'Voice mode', 'sk': 'Hlasový režim'},
    'exit_mode': {'uk': 'Вимкнути режим', 'en': 'Exit mode', 'sk': 'Ukončiť režim'},
    'link_loading': {'uk': 'Завантаження...', 'en': 'Fetching...', 'sk': 'Načítava sa...'},
    'link_failed': {'uk': 'Помилка посилання', 'en': 'Link error', 'sk': 'Chyba odkazu'},
    'clear_link': {'uk': 'Видалити посилання', 'en': 'Remove link', 'sk': 'Odstrániť odkaz'},
    'invalid_url': {'uk': 'Введіть коректне посилання (http/https)', 'en': 'Enter a valid http/https URL', 'sk': 'Zadajte platnú URL adresu (http/https)'},
  };

  static String of(String key, String lang) =>
      _map[key]?[lang] ?? _map[key]?['en'] ?? key;
}

/// Actions emitted by [PromptPlusBottomSheet].
enum PromptPlusAction {
  camera,
  gallery,
  files,
  link,
  connectors,
  fastResearch,
  photoGeneration,
  codeEditor,
  deepResearch,
  photoStudio,
  tests,
  learnMode,
}

/// Compact, modern `+` bottom sheet with minimum 44px touch targets.
class PromptPlusBottomSheet extends StatefulWidget {
  const PromptPlusBottomSheet({
    super.key,
    required this.language,
    this.searchModeEnabled = false,
    this.imageModeEnabled = false,
    this.showPhotoGeneration = true,
    this.hasActiveConnector = false,
  });

  final String language;
  final bool searchModeEnabled;
  final bool imageModeEnabled;
  final bool showPhotoGeneration;
  final bool hasActiveConnector;

  static Future<PromptPlusAction?> show(
    BuildContext context, {
    String language = 'uk',
    bool searchModeEnabled = false,
    bool imageModeEnabled = false,
    bool showPhotoGeneration = true,
    bool hasActiveConnector = false,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return showModalBottomSheet<PromptPlusAction>(
      context: context,
      isScrollControlled: true,
      backgroundColor: isDark ? const Color(0xFF111114) : const Color(0xFFFFFFFF),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => PromptPlusBottomSheet(
        language: language,
        searchModeEnabled: searchModeEnabled,
        imageModeEnabled: imageModeEnabled,
        showPhotoGeneration: showPhotoGeneration,
        hasActiveConnector: hasActiveConnector,
      ),
    );
  }

  @override
  State<PromptPlusBottomSheet> createState() => _PromptPlusBottomSheetState();
}

class _PromptPlusBottomSheetState extends State<PromptPlusBottomSheet> {
  bool _moreExpanded = false;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final lang = widget.language;
    final t = (String k) => _PromptTexts.of(k, lang);
    final surfaceTile = isDark ? const Color(0xFF18181B) : const Color(0xFFF4F4F5);
    final borderSubtle = isDark ? const Color(0xFF27272A) : const Color(0xFFE4E4E7);

    Widget topQuickTile({
      required String svg,
      required String label,
      required PromptPlusAction action,
      bool active = false,
    }) {
      final fg = active
          ? (isDark ? const Color(0xFF09090B) : const Color(0xFFFFFFFF))
          : scheme.onSurface;
      final bg = active
          ? (isDark ? const Color(0xFFFFFFFF) : const Color(0xFF09090B))
          : surfaceTile;
      return Expanded(
        child: Material(
          color: bg,
          borderRadius: BorderRadius.circular(14),
          child: InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: () => Navigator.of(context).pop(action),
            child: Container(
              constraints: const BoxConstraints(minHeight: 60),
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: active ? Colors.transparent : borderSubtle,
                ),
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                mainAxisSize: MainAxisSize.min,
                children: [
                  OaIcons.icon(svg, size: 20, color: fg),
                  const SizedBox(height: 5),
                  Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: fg,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    Widget actionRow({
      required String svg,
      required String label,
      required PromptPlusAction action,
      bool active = false,
    }) {
      return Material(
        color: active
            ? (isDark ? const Color(0xFF27272A) : const Color(0xFFE4E4E7))
            : Colors.transparent,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () => Navigator.of(context).pop(action),
          child: Container(
            constraints: const BoxConstraints(minHeight: 46),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            child: Row(
              children: [
                Container(
                  width: 32,
                  height: 32,
                  decoration: BoxDecoration(
                    color: active
                        ? (isDark ? const Color(0xFFFFFFFF) : const Color(0xFF09090B))
                        : surfaceTile,
                    borderRadius: BorderRadius.circular(9),
                  ),
                  child: Center(
                    child: OaIcons.icon(
                      svg,
                      size: 18,
                      color: active
                          ? (isDark ? const Color(0xFF09090B) : const Color(0xFFFFFFFF))
                          : scheme.onSurface,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 14.5,
                      fontWeight: active ? FontWeight.w700 : FontWeight.w500,
                      color: scheme.onSurface,
                    ),
                  ),
                ),
                if (active)
                  OaIcons.icon(OaIcons.check, size: 18, color: scheme.onSurface)
                else
                  OaIcons.icon(OaIcons.chevronRight, size: 16, color: scheme.onSurfaceVariant),
              ],
            ),
          ),
        ),
      );
    }

    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(14, 10, 14, 14),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 36,
                height: 4,
                margin: const EdgeInsets.only(bottom: 14),
                decoration: BoxDecoration(
                  color: scheme.onSurfaceVariant.withValues(alpha: 0.28),
                  borderRadius: BorderRadius.circular(999),
                ),
              ),
            ),
            // ── Top section: Camera, Gallery, Files, Link, Connectors ──
            Row(
              children: [
                topQuickTile(svg: OaIcons.camera, label: t('camera'), action: PromptPlusAction.camera),
                const SizedBox(width: 6),
                topQuickTile(svg: OaIcons.gallery, label: t('gallery'), action: PromptPlusAction.gallery),
                const SizedBox(width: 6),
                topQuickTile(svg: OaIcons.files, label: t('files'), action: PromptPlusAction.files),
              ],
            ),
            const SizedBox(height: 6),
            Row(
              children: [
                topQuickTile(svg: OaIcons.link, label: t('link'), action: PromptPlusAction.link),
                const SizedBox(width: 6),
                topQuickTile(
                  svg: OaIcons.connectors,
                  label: t('connectors'),
                  action: PromptPlusAction.connectors,
                  active: widget.hasActiveConnector,
                ),
              ],
            ),
            const SizedBox(height: 12),
            Divider(height: 1, color: borderSubtle),
            const SizedBox(height: 10),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
              child: Text(
                t('modes_label'),
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.3,
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ),
            const SizedBox(height: 4),
            // ── Primary Modes ──
            actionRow(
              svg: OaIcons.fastResearch,
              label: t('fast_research'),
              action: PromptPlusAction.fastResearch,
              active: widget.searchModeEnabled,
            ),
            if (widget.showPhotoGeneration)
              actionRow(
                svg: OaIcons.photoStudio,
                label: t('photo_gen'),
                action: PromptPlusAction.photoGeneration,
                active: widget.imageModeEnabled,
              ),
            actionRow(
              svg: OaIcons.codeEditor,
              label: t('code_editor'),
              action: PromptPlusAction.codeEditor,
            ),
            // ── Expandable "... More" section ──
            Material(
              color: Colors.transparent,
              borderRadius: BorderRadius.circular(12),
              child: InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: () => setState(() => _moreExpanded = !_moreExpanded),
                child: Container(
                  constraints: const BoxConstraints(minHeight: 44),
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  child: Row(
                    children: [
                      Container(
                        width: 32,
                        height: 32,
                        decoration: BoxDecoration(
                          color: surfaceTile,
                          borderRadius: BorderRadius.circular(9),
                        ),
                        child: Center(
                          child: OaIcons.icon(OaIcons.more, size: 18, color: scheme.onSurfaceVariant),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          _moreExpanded ? t('less') : t('more'),
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                      AnimatedRotation(
                        turns: _moreExpanded ? 0.5 : 0,
                        duration: const Duration(milliseconds: 180),
                        child: OaIcons.icon(
                          OaIcons.chevronDown,
                          size: 16,
                          color: scheme.onSurfaceVariant,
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
                children: [
                  actionRow(
                    svg: OaIcons.deepResearch,
                    label: t('deep_research'),
                    action: PromptPlusAction.deepResearch,
                  ),
                  actionRow(
                    svg: OaIcons.photoStudio,
                    label: t('photo_studio'),
                    action: PromptPlusAction.photoStudio,
                  ),
                  actionRow(
                    svg: OaIcons.tests,
                    label: t('tests'),
                    action: PromptPlusAction.tests,
                  ),
                  actionRow(
                    svg: OaIcons.learnMode,
                    label: t('learn_mode'),
                    action: PromptPlusAction.learnMode,
                  ),
                ],
              ),
              crossFadeState:
                  _moreExpanded ? CrossFadeState.showSecond : CrossFadeState.showFirst,
              duration: const Duration(milliseconds: 200),
            ),
          ],
        ),
      ),
    );
  }
}

/// Clean URL input dialog returning a normalized `http(s)` URL string, or null if cancelled.
Future<String?> showPromptLinkDialog(
  BuildContext context, {
  String language = 'uk',
}) async {
  final controller = TextEditingController();
  String? errorText;
  final lang = language;
  final t = (String k) => _PromptTexts.of(k, lang);

  final result = await showDialog<String>(
    context: context,
    builder: (dialogCtx) {
      return StatefulBuilder(
        builder: (ctx, setDialogState) {
          void submit() {
            var raw = controller.text.trim();
            if (raw.isEmpty) {
              setDialogState(() => errorText = t('invalid_url'));
              return;
            }
            if (!raw.startsWith('http://') && !raw.startsWith('https://')) {
              raw = 'https://$raw';
            }
            final uri = Uri.tryParse(raw);
            if (uri == null || !uri.hasAuthority || !uri.host.contains('.')) {
              setDialogState(() => errorText = t('invalid_url'));
              return;
            }
            Navigator.of(dialogCtx).pop(uri.toString());
          }

          return AlertDialog(
            title: Row(
              children: [
                OaIcons.icon(OaIcons.link, size: 20, color: Theme.of(ctx).colorScheme.onSurface),
                const SizedBox(width: 8),
                Text(t('link_dialog_title'), style: const TextStyle(fontSize: 17)),
              ],
            ),
            content: TextField(
              controller: controller,
              autofocus: true,
              keyboardType: TextInputType.url,
              textInputAction: TextInputAction.done,
              style: const TextStyle(fontSize: 16),
              decoration: InputDecoration(
                hintText: t('link_hint'),
                errorText: errorText,
              ),
              onChanged: (_) {
                if (errorText != null) {
                  setDialogState(() => errorText = null);
                }
              },
              onSubmitted: (_) => submit(),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(dialogCtx).pop(),
                child: Text(t('cancel')),
              ),
              FilledButton(
                onPressed: submit,
                child: Text(t('add')),
              ),
            ],
          );
        },
      );
    },
  );
  controller.dispose();
  return result;
}

/// Unified, zero-jump PromptBar shared across Chat, Work, Code Editor, Photo Studio,
/// Oleksandrtest, Deep Research, and Learn Mode.
class UnifiedPromptBar extends StatelessWidget {
  const UnifiedPromptBar({
    super.key,
    required this.controller,
    this.focusNode,
    required this.hintText,
    this.onSubmit,
    this.onStop,
    this.isGenerating = false,
    this.onPlusPressed,
    this.onMicPressed,
    this.isMicListening = false,
    this.micTimerText,
    this.onVoiceModePressed,
    this.onRefinePressed,
    this.isRefining = false,
    this.modelLabel,
    this.onModelTap,
    this.activeModeLabel,
    this.activeModeIconSvg,
    this.onClearMode,
    this.topControls,
    this.attachmentsWidget,
    this.linkAttachments = const <PromptLinkAttachment>[],
    this.onRemoveLink,
    this.onTapLink,
    this.footerNote,
    this.footerOnTap,
    this.isDarkPanel = false,
    this.language = 'uk',
    this.maxInputHeight = 160,
    this.includeSafeArea = true,
  });

  final TextEditingController controller;
  final FocusNode? focusNode;
  final String hintText;
  final VoidCallback? onSubmit;
  final VoidCallback? onStop;
  final bool isGenerating;
  final VoidCallback? onPlusPressed;
  final VoidCallback? onMicPressed;
  final bool isMicListening;
  final String? micTimerText;
  final VoidCallback? onVoiceModePressed;
  final VoidCallback? onRefinePressed;
  final bool isRefining;
  final String? modelLabel;
  final VoidCallback? onModelTap;
  final String? activeModeLabel;
  final String? activeModeIconSvg;
  final VoidCallback? onClearMode;
  final Widget? topControls;
  final Widget? attachmentsWidget;
  final List<PromptLinkAttachment> linkAttachments;
  final ValueChanged<int>? onRemoveLink;
  final ValueChanged<PromptLinkAttachment>? onTapLink;
  final String? footerNote;
  final VoidCallback? footerOnTap;
  final bool isDarkPanel;
  final String language;
  final double maxInputHeight;
  final bool includeSafeArea;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final systemDark = Theme.of(context).brightness == Brightness.dark;
    final dark = isDarkPanel || systemDark;
    // Outer area and bottom SafeArea always follow the app theme so temporary chat
    // highlights ONLY the rounded PromptBar card itself — never the area below it.
    final outerBg = systemDark ? const Color(0xFF09090B) : const Color(0xFFFFFFFF);
    final outerFgMuted = systemDark ? const Color(0xFFA1A1AA) : const Color(0xFF52525B);
    final cardBg = isDarkPanel
        ? const Color(0xFF18181B)
        : (systemDark ? const Color(0xFF18181B) : const Color(0xFFF7F7F9));
    final borderColor = isDarkPanel
        ? Colors.white.withValues(alpha: 0.14)
        : (systemDark ? const Color(0xFF27272A) : const Color(0xFFE4E4E7));
    final cardShadows = systemDark || isDarkPanel
        ? <BoxShadow>[
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.34),
              blurRadius: 18,
              offset: const Offset(0, 6),
            ),
          ]
        : <BoxShadow>[
            BoxShadow(
              color: const Color(0xFF09090B).withValues(alpha: 0.06),
              blurRadius: 20,
              offset: const Offset(0, 6),
            ),
            BoxShadow(
              color: const Color(0xFF09090B).withValues(alpha: 0.03),
              blurRadius: 4,
              offset: const Offset(0, 1),
            ),
          ];
    final fg = dark ? const Color(0xFFFAFAFA) : const Color(0xFF09090B);
    final fgMuted = dark ? const Color(0xFFA1A1AA) : const Color(0xFF52525B);
    final chipBg = dark
        ? Colors.white.withValues(alpha: 0.09)
        : const Color(0xFFFFFFFF);
    final t = (String k) => _PromptTexts.of(k, language);

    final hasText = controller.text.trim().isNotEmpty;

    final body = Container(
      color: outerBg,
      padding: const EdgeInsets.fromLTRB(12, 6, 12, 8),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (topControls != null) ...[
            topControls!,
            const SizedBox(height: 6),
          ],
          Container(
            decoration: BoxDecoration(
              color: cardBg,
              borderRadius: BorderRadius.circular(28),
              border: Border.all(color: borderColor, width: 1),
              boxShadow: cardShadows,
            ),
            padding: const EdgeInsets.fromLTRB(14, 12, 10, 10),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (activeModeLabel != null && activeModeLabel!.isNotEmpty) ...[
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Container(
                      margin: const EdgeInsets.only(bottom: 6, left: 2),
                      padding: const EdgeInsets.fromLTRB(10, 4, 4, 4),
                      decoration: BoxDecoration(
                        color: chipBg,
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(color: borderColor),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (activeModeIconSvg != null) ...[
                            OaIcons.icon(activeModeIconSvg!, size: 14, color: fg),
                            const SizedBox(width: 5),
                          ],
                          Text(
                            activeModeLabel!,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: fg,
                            ),
                          ),
                          if (onClearMode != null) ...[
                            const SizedBox(width: 4),
                            InkWell(
                              borderRadius: BorderRadius.circular(999),
                              onTap: onClearMode,
                              child: Padding(
                                padding: const EdgeInsets.all(2),
                                child: Tooltip(
                                  message: t('exit_mode'),
                                  child: OaIcons.icon(OaIcons.close, size: 14, color: fgMuted),
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ],
                if (linkAttachments.isNotEmpty) ...[
                  SizedBox(
                    height: 36,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      itemCount: linkAttachments.length,
                      separatorBuilder: (_, _) => const SizedBox(width: 6),
                      itemBuilder: (ctx, i) {
                        final link = linkAttachments[i];
                        final hasErr = link.error != null && link.error!.isNotEmpty;
                        return Material(
                          color: hasErr
                              ? scheme.errorContainer.withValues(alpha: 0.65)
                              : chipBg,
                          borderRadius: BorderRadius.circular(999),
                          child: InkWell(
                            borderRadius: BorderRadius.circular(999),
                            onTap: onTapLink != null ? () => onTapLink!(link) : null,
                            child: Container(
                              padding: const EdgeInsets.fromLTRB(9, 4, 4, 4),
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(999),
                                border: Border.all(
                                  color: hasErr ? scheme.error.withValues(alpha: 0.5) : borderColor,
                                ),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  if (link.isLoading)
                                    SizedBox(
                                      width: 13,
                                      height: 13,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 1.8,
                                        color: fgMuted,
                                      ),
                                    )
                                  else
                                    OaIcons.icon(
                                      OaIcons.link,
                                      size: 13,
                                      color: hasErr ? scheme.error : fg,
                                    ),
                                  const SizedBox(width: 5),
                                  ConstrainedBox(
                                    constraints: const BoxConstraints(maxWidth: 165),
                                    child: Text(
                                      link.isLoading
                                          ? t('link_loading')
                                          : (hasErr ? t('link_failed') : link.displayLabel),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w500,
                                        color: hasErr ? scheme.error : fg,
                                      ),
                                    ),
                                  ),
                                  if (onRemoveLink != null) ...[
                                    const SizedBox(width: 3),
                                    InkWell(
                                      borderRadius: BorderRadius.circular(999),
                                      onTap: () => onRemoveLink!(i),
                                      child: Padding(
                                        padding: const EdgeInsets.all(2),
                                        child: OaIcons.icon(OaIcons.close, size: 13, color: fgMuted),
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                  const SizedBox(height: 6),
                ],
                if (attachmentsWidget != null) ...[
                  attachmentsWidget!,
                  const SizedBox(height: 6),
                ],
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 2),
                  child: ConstrainedBox(
                    constraints: BoxConstraints(maxHeight: maxInputHeight),
                    child: TextField(
                      controller: controller,
                      focusNode: focusNode,
                      minLines: 1,
                      maxLines: null,
                      cursorColor: fg,
                      style: TextStyle(
                        color: fg,
                        fontSize: 16,
                        height: 1.38,
                      ),
                      decoration: InputDecoration(
                        border: InputBorder.none,
                        enabledBorder: InputBorder.none,
                        focusedBorder: InputBorder.none,
                        disabledBorder: InputBorder.none,
                        errorBorder: InputBorder.none,
                        focusedErrorBorder: InputBorder.none,
                        filled: false,
                        isDense: true,
                        contentPadding: EdgeInsets.zero,
                        hintText: hintText,
                        hintStyle: TextStyle(
                          color: fgMuted.withValues(alpha: 0.72),
                          fontSize: 16,
                        ),
                      ),
                      textInputAction: TextInputAction.newline,
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    if (onPlusPressed != null)
                      _CircleIconBtn(
                        svg: OaIcons.plus,
                        tooltip: t('add_attachment'),
                        color: fg,
                        bg: chipBg,
                        onTap: isGenerating ? null : onPlusPressed,
                      ),
                    if (onRefinePressed != null) ...[
                      const SizedBox(width: 4),
                      _CircleIconBtn(
                        svg: OaIcons.spark,
                        tooltip: t('refine'),
                        color: fgMuted,
                        bg: Colors.transparent,
                        isLoading: isRefining,
                        onTap: (isGenerating || isRefining) ? null : onRefinePressed,
                      ),
                    ],
                    const Spacer(),
                    if (modelLabel != null && onModelTap != null) ...[
                      InkWell(
                        borderRadius: BorderRadius.circular(999),
                        onTap: isGenerating ? null : onModelTap,
                        child: Container(
                          height: 32,
                          padding: const EdgeInsets.symmetric(horizontal: 10),
                          decoration: BoxDecoration(
                            color: chipBg,
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(color: borderColor),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Flexible(
                                child: Text(
                                  modelLabel!,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    color: fg,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 3),
                              OaIcons.icon(OaIcons.chevronDown, size: 13, color: fgMuted),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                    ],
                    if (isMicListening && micTimerText != null) ...[
                      Container(
                        margin: const EdgeInsets.only(right: 6),
                        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                        decoration: BoxDecoration(
                          color: const Color(0xFFDC2626).withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(color: const Color(0xFFDC2626)),
                        ),
                        child: Text(
                          micTimerText!,
                          style: const TextStyle(
                            color: Color(0xFFDC2626),
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                    if (onMicPressed != null)
                      _CircleIconBtn(
                        svg: isMicListening ? OaIcons.stop : OaIcons.mic,
                        tooltip: isMicListening ? t('stop_mic') : t('mic'),
                        color: isMicListening ? Colors.white : fg,
                        bg: isMicListening ? const Color(0xFFDC2626) : chipBg,
                        onTap: isGenerating ? null : onMicPressed,
                      ),
                    const SizedBox(width: 6),
                    AnimatedSwitcher(
                      duration: const Duration(milliseconds: 160),
                      transitionBuilder: (child, anim) => ScaleTransition(
                        scale: anim,
                        child: FadeTransition(opacity: anim, child: child),
                      ),
                      child: (onVoiceModePressed != null &&
                              !hasText &&
                              !isGenerating &&
                              !isMicListening)
                          ? _CircleIconBtn(
                              key: const ValueKey('voice_btn'),
                              svg: OaIcons.voice,
                              tooltip: t('voice_mode'),
                              color: dark ? const Color(0xFF09090B) : const Color(0xFFFFFFFF),
                              bg: dark ? const Color(0xFFFFFFFF) : const Color(0xFF09090B),
                              onTap: onVoiceModePressed,
                            )
                          : _CircleIconBtn(
                              key: ValueKey(isGenerating ? 'stop_btn' : 'send_btn'),
                              svg: isGenerating ? OaIcons.stop : OaIcons.send,
                              tooltip: isGenerating ? t('stop') : t('send'),
                              color: (isGenerating || hasText)
                                  ? (dark ? const Color(0xFF09090B) : const Color(0xFFFFFFFF))
                                  : fgMuted,
                              bg: (isGenerating || hasText)
                                  ? (dark ? const Color(0xFFFFFFFF) : const Color(0xFF09090B))
                                  : chipBg,
                              onTap: isGenerating ? onStop : (hasText ? onSubmit : null),
                            ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          if (footerNote != null && footerNote!.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 5),
              child: Center(
                child: InkWell(
                  borderRadius: BorderRadius.circular(8),
                  onTap: footerOnTap,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                    child: Text(
                      footerNote!,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 11,
                        color: outerFgMuted.withValues(alpha: 0.72),
                        decoration: footerOnTap != null ? TextDecoration.underline : null,
                        decorationColor: outerFgMuted.withValues(alpha: 0.35),
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );

    if (!includeSafeArea) return body;
    return ColoredBox(
      color: outerBg,
      child: SafeArea(
        top: false,
        left: false,
        right: false,
        bottom: true,
        child: body,
      ),
    );
  }
}

class _CircleIconBtn extends StatelessWidget {
  const _CircleIconBtn({
    super.key,
    required this.svg,
    required this.tooltip,
    required this.color,
    required this.bg,
    this.onTap,
    this.isLoading = false,
  });

  final String svg;
  final String tooltip;
  final Color color;
  final Color bg;
  final VoidCallback? onTap;
  final bool isLoading;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: bg,
        shape: const CircleBorder(),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: SizedBox(
            width: 36,
            height: 36,
            child: Center(
              child: isLoading
                  ? SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2, color: color),
                    )
                  : OaIcons.icon(svg, size: 18, color: color),
            ),
          ),
        ),
      ),
    );
  }
}
