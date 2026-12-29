import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../../core/localization/app_strings.dart';
import '../../../shared/providers/app_bootstrap_provider.dart';

/// Fullscreen animated 10-slide interactive App Guide for OleksandrAi.
///
/// Can be opened via route `/guide` or [AppGuideScreen.show].
class AppGuideScreen extends ConsumerStatefulWidget {
  const AppGuideScreen({super.key, this.initialPage = 0});

  final int initialPage;

  static Future<void> show(BuildContext context, {int initialPage = 0}) {
    return Navigator.of(context, rootNavigator: true).push<void>(
      MaterialPageRoute<void>(
        fullscreenDialog: true,
        builder: (_) => AppGuideScreen(initialPage: initialPage),
      ),
    );
  }

  @override
  ConsumerState<AppGuideScreen> createState() => _AppGuideScreenState();
}

class _AppGuideScreenState extends ConsumerState<AppGuideScreen>
    with TickerProviderStateMixin {
  static const int _slideCount = 10;

  late final PageController _pageController;
  late final AnimationController _ambientController;
  late int _currentPage;

  @override
  void initState() {
    super.initState();
    _currentPage = widget.initialPage.clamp(0, _slideCount - 1);
    _pageController = PageController(initialPage: _currentPage);
    _ambientController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 5200),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final disableAnimations = MediaQuery.of(context).disableAnimations;
    if (disableAnimations) {
      if (_ambientController.isAnimating) {
        _ambientController.stop();
      }
      _ambientController.value = 0.62;
    } else if (!_ambientController.isAnimating) {
      _ambientController.repeat();
    }
  }

  @override
  void dispose() {
    _pageController.dispose();
    _ambientController.dispose();
    super.dispose();
  }

  void _goToPage(int index, {required bool disableAnimations}) {
    final target = index.clamp(0, _slideCount - 1);
    if (disableAnimations) {
      _pageController.jumpToPage(target);
      setState(() => _currentPage = target);
      return;
    }
    _pageController.animateToPage(
      target,
      duration: const Duration(milliseconds: 360),
      curve: Curves.easeOutCubic,
    );
  }

  void _close() {
    if (Navigator.of(context).canPop()) {
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final language = ref.watch(appLanguageProvider);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final disableAnimations = MediaQuery.of(context).disableAnimations;

    final bg = isDark ? const Color(0xFF09090B) : const Color(0xFFFFFFFF);
    final surface = isDark ? const Color(0xFF131316) : const Color(0xFFF6F6F8);
    final surfaceAlt =
        isDark ? const Color(0xFF1B1B20) : const Color(0xFFFFFFFF);
    final border = isDark ? const Color(0xFF27272A) : const Color(0xFFE4E4E7);
    final fg = isDark ? const Color(0xFFFAFAFA) : const Color(0xFF09090B);
    final muted = isDark ? const Color(0xFFA1A1AA) : const Color(0xFF52525B);

    final slides = _buildSlides(language);
    final isLast = _currentPage == slides.length - 1;
    final activeSlide = slides[_currentPage];

    return Scaffold(
      backgroundColor: bg,
      body: SafeArea(
        child: Column(
          children: [
            _GuideTopBar(
              currentIndex: _currentPage,
              totalCount: slides.length,
              language: language,
              isDark: isDark,
              fg: fg,
              muted: muted,
              border: border,
              surface: surface,
              accent: activeSlide.accent(isDark),
              onSkip: _close,
            ),
            Expanded(
              child: PageView.builder(
                controller: _pageController,
                itemCount: slides.length,
                physics: disableAnimations
                    ? const ClampingScrollPhysics()
                    : const BouncingScrollPhysics(),
                onPageChanged: (index) {
                  setState(() => _currentPage = index);
                },
                itemBuilder: (context, index) {
                  final slide = slides[index];
                  return _GuideSlideView(
                    slide: slide,
                    index: index,
                    total: slides.length,
                    language: language,
                    isDark: isDark,
                    disableAnimations: disableAnimations,
                    animation: _ambientController,
                    bg: bg,
                    surface: surface,
                    surfaceAlt: surfaceAlt,
                    border: border,
                    fg: fg,
                    muted: muted,
                  );
                },
              ),
            ),
            _GuideBottomBar(
              currentIndex: _currentPage,
              totalCount: slides.length,
              isLast: isLast,
              language: language,
              isDark: isDark,
              disableAnimations: disableAnimations,
              fg: fg,
              muted: muted,
              border: border,
              accent: activeSlide.accent(isDark),
              onSelectDot: (i) =>
                  _goToPage(i, disableAnimations: disableAnimations),
              onBack: _currentPage > 0
                  ? () => _goToPage(
                        _currentPage - 1,
                        disableAnimations: disableAnimations,
                      )
                  : null,
              onNext: isLast
                  ? _close
                  : () => _goToPage(
                        _currentPage + 1,
                        disableAnimations: disableAnimations,
                      ),
            ),
          ],
        ),
      ),
    );
  }
}

class _GuideTopBar extends StatelessWidget {
  const _GuideTopBar({
    required this.currentIndex,
    required this.totalCount,
    required this.language,
    required this.isDark,
    required this.fg,
    required this.muted,
    required this.border,
    required this.surface,
    required this.accent,
    required this.onSkip,
  });

  final int currentIndex;
  final int totalCount;
  final String language;
  final bool isDark;
  final Color fg;
  final Color muted;
  final Color border;
  final Color surface;
  final Color accent;
  final VoidCallback onSkip;

  @override
  Widget build(BuildContext context) {
    final skipLabel = AppStrings.of('skip', language);
    final counterText = '${currentIndex + 1} / $totalCount';

    return Container(
      padding: const EdgeInsets.fromLTRB(16, 10, 12, 10),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF09090B) : const Color(0xFFFFFFFF),
        border: Border(bottom: BorderSide(color: border, width: 1)),
      ),
      child: Row(
        children: [
          Container(
            width: 30,
            height: 30,
            decoration: BoxDecoration(
              color: fg,
              borderRadius: BorderRadius.circular(9),
            ),
            alignment: Alignment.center,
            child: _GuideIcon(
              svg: _GuideSvgs.spark,
              size: 16,
              color: isDark ? const Color(0xFF09090B) : const Color(0xFFFFFFFF),
            ),
          ),
          const SizedBox(width: 10),
          Flexible(
            child: Text(
              'OleksandrAi',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: fg,
                fontSize: 16,
                fontWeight: FontWeight.w700,
                letterSpacing: -0.3,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: accent.withValues(alpha: isDark ? 0.16 : 0.10),
              borderRadius: BorderRadius.circular(999),
              border: Border.all(
                color: accent.withValues(alpha: isDark ? 0.35 : 0.22),
              ),
            ),
            child: Text(
              counterText,
              style: TextStyle(
                color: accent,
                fontSize: 12,
                fontWeight: FontWeight.w700,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
          const Spacer(),
          TextButton(
            onPressed: onSkip,
            style: TextButton.styleFrom(
              foregroundColor: muted,
              minimumSize: const Size(44, 40),
              padding: const EdgeInsets.symmetric(horizontal: 12),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            child: Text(
              skipLabel,
              style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600),
            ),
          ),
          const SizedBox(width: 2),
          Semantics(
            button: true,
            label: AppStrings.of('common_close', language),
            child: InkWell(
              onTap: onSkip,
              borderRadius: BorderRadius.circular(12),
              child: Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: surface,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: border),
                ),
                alignment: Alignment.center,
                child: _GuideIcon(svg: _GuideSvgs.close, size: 17, color: fg),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _GuideBottomBar extends StatelessWidget {
  const _GuideBottomBar({
    required this.currentIndex,
    required this.totalCount,
    required this.isLast,
    required this.language,
    required this.isDark,
    required this.disableAnimations,
    required this.fg,
    required this.muted,
    required this.border,
    required this.accent,
    required this.onSelectDot,
    required this.onBack,
    required this.onNext,
  });

  final int currentIndex;
  final int totalCount;
  final bool isLast;
  final String language;
  final bool isDark;
  final bool disableAnimations;
  final Color fg;
  final Color muted;
  final Color border;
  final Color accent;
  final ValueChanged<int> onSelectDot;
  final VoidCallback? onBack;
  final VoidCallback onNext;

  @override
  Widget build(BuildContext context) {
    final backLabel = AppStrings.of('back', language);
    final nextLabel = AppStrings.of(isLast ? 'done' : 'next', language);
    final onPrimary = isDark ? const Color(0xFF09090B) : const Color(0xFFFFFFFF);
    final dotDuration =
        disableAnimations ? Duration.zero : const Duration(milliseconds: 240);

    return Container(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF09090B) : const Color(0xFFFFFFFF),
        border: Border(top: BorderSide(color: border, width: 1)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: List.generate(totalCount, (index) {
                final active = index == currentIndex;
                return GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => onSelectDot(index),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 3.5,
                      vertical: 4,
                    ),
                    child: AnimatedContainer(
                      duration: dotDuration,
                      curve: Curves.easeOutCubic,
                      width: active ? 24 : 7,
                      height: 7,
                      decoration: BoxDecoration(
                        color: active
                            ? accent
                            : muted.withValues(alpha: isDark ? 0.34 : 0.25),
                        borderRadius: BorderRadius.circular(999),
                      ),
                    ),
                  ),
                );
              }),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: SizedBox(
                  height: 48,
                  child: OutlinedButton(
                    onPressed: onBack,
                    style: OutlinedButton.styleFrom(
                      foregroundColor: fg,
                      disabledForegroundColor: muted.withValues(alpha: 0.45),
                      side: BorderSide(
                        color: onBack == null
                            ? border.withValues(alpha: 0.5)
                            : border,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        _GuideIcon(
                          svg: _GuideSvgs.chevronLeft,
                          size: 16,
                          color: onBack == null
                              ? muted.withValues(alpha: 0.45)
                              : fg,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          backLabel,
                          style: const TextStyle(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                flex: 2,
                child: SizedBox(
                  height: 48,
                  child: FilledButton(
                    onPressed: onNext,
                    style: FilledButton.styleFrom(
                      backgroundColor: fg,
                      foregroundColor: onPrimary,
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          nextLabel,
                          style: const TextStyle(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(width: 8),
                        _GuideIcon(
                          svg: isLast
                              ? _GuideSvgs.check
                              : _GuideSvgs.chevronRight,
                          size: 16,
                          color: onPrimary,
                        ),
                      ],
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
}

class _GuideSlideView extends StatelessWidget {
  const _GuideSlideView({
    required this.slide,
    required this.index,
    required this.total,
    required this.language,
    required this.isDark,
    required this.disableAnimations,
    required this.animation,
    required this.bg,
    required this.surface,
    required this.surfaceAlt,
    required this.border,
    required this.fg,
    required this.muted,
  });

  final _GuideSlideData slide;
  final int index;
  final int total;
  final String language;
  final bool isDark;
  final bool disableAnimations;
  final Animation<double> animation;
  final Color bg;
  final Color surface;
  final Color surfaceAlt;
  final Color border;
  final Color fg;
  final Color muted;

  @override
  Widget build(BuildContext context) {
    final accent = slide.accent(isDark);

    return LayoutBuilder(
      builder: (context, constraints) {
        final isWide = constraints.maxWidth >= 760;
        final illustration = _IllustrationCard(
          slide: slide,
          isDark: isDark,
          disableAnimations: disableAnimations,
          animation: animation,
          accent: accent,
          surface: surface,
          border: border,
          height: isWide ? 290 : 210,
        );

        final headerAndDesc = _HeaderBlock(
          slide: slide,
          index: index,
          total: total,
          isDark: isDark,
          accent: accent,
          fg: fg,
          muted: muted,
          border: border,
          surface: surface,
        );

        final detailsBlock = _DetailsBlock(
          slide: slide,
          language: language,
          isDark: isDark,
          accent: accent,
          fg: fg,
          muted: muted,
          border: border,
          surface: surface,
          surfaceAlt: surfaceAlt,
        );

        if (isWide) {
          return SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 24),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 960),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      flex: 5,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          illustration,
                          const SizedBox(height: 18),
                          _ExampleCard(
                            slide: slide,
                            language: language,
                            isDark: isDark,
                            accent: accent,
                            fg: fg,
                            muted: muted,
                            border: border,
                            surface: surface,
                            surfaceAlt: surfaceAlt,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 28),
                    Expanded(
                      flex: 6,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          headerAndDesc,
                          const SizedBox(height: 18),
                          detailsBlock,
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        }

        return SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  illustration,
                  const SizedBox(height: 18),
                  headerAndDesc,
                  const SizedBox(height: 16),
                  _ExampleCard(
                    slide: slide,
                    language: language,
                    isDark: isDark,
                    accent: accent,
                    fg: fg,
                    muted: muted,
                    border: border,
                    surface: surface,
                    surfaceAlt: surfaceAlt,
                  ),
                  const SizedBox(height: 16),
                  detailsBlock,
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _IllustrationCard extends StatelessWidget {
  const _IllustrationCard({
    required this.slide,
    required this.isDark,
    required this.disableAnimations,
    required this.animation,
    required this.accent,
    required this.surface,
    required this.border,
    required this.height,
  });

  final _GuideSlideData slide;
  final bool isDark;
  final bool disableAnimations;
  final Animation<double> animation;
  final Color accent;
  final Color surface;
  final Color border;
  final double height;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      height: height,
      decoration: BoxDecoration(
        color: surface,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: border),
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        children: [
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: RadialGradient(
                  center: const Alignment(0.0, -0.3),
                  radius: 1.05,
                  colors: [
                    accent.withValues(alpha: isDark ? 0.16 : 0.10),
                    Colors.transparent,
                  ],
                ),
              ),
            ),
          ),
          Positioned.fill(
            child: AnimatedBuilder(
              animation: animation,
              builder: (context, _) {
                final t = disableAnimations ? 0.62 : animation.value;
                return CustomPaint(
                  painter: _SlideIllustrationPainter(
                    kind: slide.kind,
                    t: t,
                    isDark: isDark,
                    accent: accent,
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _HeaderBlock extends StatelessWidget {
  const _HeaderBlock({
    required this.slide,
    required this.index,
    required this.total,
    required this.isDark,
    required this.accent,
    required this.fg,
    required this.muted,
    required this.border,
    required this.surface,
  });

  final _GuideSlideData slide;
  final int index;
  final int total;
  final bool isDark;
  final Color accent;
  final Color fg;
  final Color muted;
  final Color border;
  final Color surface;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                color: accent.withValues(alpha: isDark ? 0.18 : 0.12),
                borderRadius: BorderRadius.circular(10),
              ),
              alignment: Alignment.center,
              child: _GuideIcon(svg: slide.iconSvg, size: 18, color: accent),
            ),
            const SizedBox(width: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: surface,
                borderRadius: BorderRadius.circular(999),
                border: Border.all(color: border),
              ),
              child: Text(
                '${(index + 1).toString().padLeft(2, '0')} · ${slide.category}',
                style: TextStyle(
                  color: muted,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.2,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Text(
          slide.title,
          style: TextStyle(
            color: fg,
            fontSize: 23,
            height: 1.18,
            fontWeight: FontWeight.w800,
            letterSpacing: -0.5,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          slide.description,
          style: TextStyle(
            color: muted,
            fontSize: 14.5,
            height: 1.48,
            fontWeight: FontWeight.w400,
          ),
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: slide.badges
              .map(
                (label) => Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: accent.withValues(alpha: isDark ? 0.14 : 0.08),
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(
                      color: accent.withValues(alpha: isDark ? 0.30 : 0.18),
                    ),
                  ),
                  child: Text(
                    label,
                    style: TextStyle(
                      color: isDark ? fg : accent,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              )
              .toList(growable: false),
        ),
      ],
    );
  }
}

class _ExampleCard extends StatelessWidget {
  const _ExampleCard({
    required this.slide,
    required this.language,
    required this.isDark,
    required this.accent,
    required this.fg,
    required this.muted,
    required this.border,
    required this.surface,
    required this.surfaceAlt,
  });

  final _GuideSlideData slide;
  final String language;
  final bool isDark;
  final Color accent;
  final Color fg;
  final Color muted;
  final Color border;
  final Color surface;
  final Color surfaceAlt;

  @override
  Widget build(BuildContext context) {
    final promptHeading = AppStrings.of('examplePrompt', language);
    final resultHeading = AppStrings.of('expectedResult', language);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              _GuideIcon(svg: _GuideSvgs.chat, size: 14, color: accent),
              const SizedBox(width: 6),
              Text(
                promptHeading.toUpperCase(),
                style: TextStyle(
                  color: accent,
                  fontSize: 10.5,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.7,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: surfaceAlt,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: border),
            ),
            child: Text(
              slide.examplePrompt,
              style: TextStyle(
                color: fg,
                fontSize: 13.5,
                height: 1.4,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Row(
              children: [
                Expanded(child: Divider(color: border, height: 1)),
                Container(
                  margin: const EdgeInsets.symmetric(horizontal: 10),
                  width: 24,
                  height: 24,
                  decoration: BoxDecoration(
                    color: accent.withValues(alpha: isDark ? 0.18 : 0.12),
                    shape: BoxShape.circle,
                  ),
                  alignment: Alignment.center,
                  child: _GuideIcon(
                    svg: _GuideSvgs.arrowDown,
                    size: 13,
                    color: accent,
                  ),
                ),
                Expanded(child: Divider(color: border, height: 1)),
              ],
            ),
          ),
          Row(
            children: [
              _GuideIcon(svg: _GuideSvgs.checkCircle, size: 14, color: muted),
              const SizedBox(width: 6),
              Text(
                resultHeading.toUpperCase(),
                style: TextStyle(
                  color: muted,
                  fontSize: 10.5,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.7,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            slide.expectedResult,
            style: TextStyle(
              color: fg.withValues(alpha: 0.90),
              fontSize: 13.5,
              height: 1.45,
              fontWeight: FontWeight.w400,
            ),
          ),
        ],
      ),
    );
  }
}

class _DetailsBlock extends StatelessWidget {
  const _DetailsBlock({
    required this.slide,
    required this.language,
    required this.isDark,
    required this.accent,
    required this.fg,
    required this.muted,
    required this.border,
    required this.surface,
    required this.surfaceAlt,
  });

  final _GuideSlideData slide;
  final String language;
  final bool isDark;
  final Color accent;
  final Color fg;
  final Color muted;
  final Color border;
  final Color surface;
  final Color surfaceAlt;

  @override
  Widget build(BuildContext context) {
    final stepsHeading = AppStrings.of('steps', language);
    final proTipHeading = AppStrings.of('proTip', language);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: surfaceAlt,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                stepsHeading.toUpperCase(),
                style: TextStyle(
                  color: muted,
                  fontSize: 10.5,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.7,
                ),
              ),
              const SizedBox(height: 10),
              for (var i = 0; i < slide.steps.length; i++) ...[
                if (i > 0) const SizedBox(height: 10),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 22,
                      height: 22,
                      margin: const EdgeInsets.only(top: 1),
                      decoration: BoxDecoration(
                        color: fg,
                        borderRadius: BorderRadius.circular(7),
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        '${i + 1}',
                        style: TextStyle(
                          color: isDark
                              ? const Color(0xFF09090B)
                              : const Color(0xFFFFFFFF),
                          fontSize: 11.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        slide.steps[i],
                        style: TextStyle(
                          color: fg,
                          fontSize: 13.5,
                          height: 1.42,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 12),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: accent.withValues(alpha: isDark ? 0.12 : 0.07),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: accent.withValues(alpha: isDark ? 0.28 : 0.20),
            ),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 28,
                height: 28,
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: isDark ? 0.22 : 0.14),
                  borderRadius: BorderRadius.circular(9),
                ),
                alignment: Alignment.center,
                child: _GuideIcon(svg: _GuideSvgs.bulb, size: 15, color: accent),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      proTipHeading,
                      style: TextStyle(
                        color: accent,
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      slide.proTip,
                      style: TextStyle(
                        color: fg.withValues(alpha: 0.90),
                        fontSize: 13,
                        height: 1.42,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _GuideIcon extends StatelessWidget {
  const _GuideIcon({
    required this.svg,
    required this.size,
    required this.color,
  });

  final String svg;
  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return SvgPicture.string(
      svg,
      width: size,
      height: size,
      colorFilter: ColorFilter.mode(color, BlendMode.srcIn),
    );
  }
}

enum _SlideKind {
  promptBar,
  plusMenu,
  research,
  photoStudio,
  codeEditor,
  workMode,
  oleksandrTest,
  learnMode,
  translatorVoice,
  connectorsSync,
}

class _GuideSlideData {
  const _GuideSlideData({
    required this.kind,
    required this.iconSvg,
    required this.lightAccent,
    required this.darkAccent,
    required this.category,
    required this.title,
    required this.description,
    required this.badges,
    required this.steps,
    required this.examplePrompt,
    required this.expectedResult,
    required this.proTip,
  });

  final _SlideKind kind;
  final String iconSvg;
  final Color lightAccent;
  final Color darkAccent;
  final String category;
  final String title;
  final String description;
  final List<String> badges;
  final List<String> steps;
  final String examplePrompt;
  final String expectedResult;
  final String proTip;

  Color accent(bool isDark) => isDark ? darkAccent : lightAccent;
}

class _GuideSvgs {
  static const String spark =
      '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round">'
      '<path d="M12 3l1.9 5.3L19 10.2l-5.1 1.9L12 17.5l-1.9-5.4L5 10.2l5.1-1.9L12 3z"/>'
      '<path d="M19 3v3M20.5 4.5h-3"/>'
      '</svg>';

  static const String plus =
      '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round">'
      '<rect x="3" y="3" width="18" height="18" rx="5"/>'
      '<path d="M12 8v8M8 12h8"/>'
      '</svg>';

  static const String search =
      '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round">'
      '<circle cx="11" cy="11" r="7"/>'
      '<path d="M20 20l-3.8-3.8"/>'
      '<path d="M11 8v6M8 11h6"/>'
      '</svg>';

  static const String image =
      '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round">'
      '<rect x="3" y="4" width="18" height="16" rx="3"/>'
      '<circle cx="8.5" cy="9.5" r="1.5"/>'
      '<path d="M21 16l-5-5L5 20"/>'
      '</svg>';

  static const String code =
      '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round">'
      '<path d="M8 7l-5 5 5 5M16 7l5 5-5 5M13.5 5l-3 14"/>'
      '</svg>';

  static const String work =
      '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round">'
      '<rect x="3" y="4" width="18" height="16" rx="3"/>'
      '<path d="M9 4v16M9 10h12"/>'
      '</svg>';

  static const String test =
      '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round">'
      '<rect x="4" y="3" width="16" height="18" rx="3"/>'
      '<path d="M8 9l1.8 1.8L13 7.5M15 9h1M8 15h8"/>'
      '</svg>';

  static const String learn =
      '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round">'
      '<path d="M4 19.5V5.5A2.5 2.5 0 0 1 6.5 3H20v16H6.5A2.5 2.5 0 0 0 4 21.5"/>'
      '<path d="M8 7h8M8 11h5"/>'
      '</svg>';

  static const String translate =
      '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round">'
      '<path d="M4 6h10M9 4v2M6 6c0 4 2.5 7 6.5 9"/>'
      '<path d="M12.5 6C12 10 9 13.5 4.5 16"/>'
      '<path d="M13 20l4-9 4 9M14.6 17h4.8"/>'
      '</svg>';

  static const String sync =
      '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round">'
      '<path d="M7 18a4 4 0 0 1-.8-7.9A5.5 5.5 0 0 1 17 8.5a3.8 3.8 0 0 1 1 7.4"/>'
      '<path d="M9.5 16.5L12 14l2.5 2.5M12 14v6"/>'
      '</svg>';

  static const String close =
      '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round">'
      '<path d="M6 6l12 12M18 6L6 18"/>'
      '</svg>';

  static const String chevronLeft =
      '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round">'
      '<path d="M15 6l-6 6 6 6"/>'
      '</svg>';

  static const String chevronRight =
      '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round">'
      '<path d="M9 6l6 6-6 6"/>'
      '</svg>';

  static const String check =
      '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.4" stroke-linecap="round" stroke-linejoin="round">'
      '<path d="M5 12.5l4.5 4.5L19 7"/>'
      '</svg>';

  static const String checkCircle =
      '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round">'
      '<circle cx="12" cy="12" r="9"/>'
      '<path d="M8.5 12.2l2.4 2.4 4.8-4.9"/>'
      '</svg>';

  static const String chat =
      '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round">'
      '<path d="M4 5.5A2.5 2.5 0 0 1 6.5 3h11A2.5 2.5 0 0 1 20 5.5v8a2.5 2.5 0 0 1-2.5 2.5H10l-4.5 4v-4H6.5A2.5 2.5 0 0 1 4 13.5v-8z"/>'
      '</svg>';

  static const String arrowDown =
      '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round">'
      '<path d="M12 5v14M7 14l5 5 5-5"/>'
      '</svg>';

  static const String bulb =
      '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round">'
      '<path d="M9 18h6M10 21h4"/>'
      '<path d="M12 3a6 6 0 0 0-3.8 10.6c.7.6 1.2 1.5 1.3 2.4h5c.1-.9.6-1.8 1.3-2.4A6 6 0 0 0 12 3z"/>'
      '</svg>';
}

List<_GuideSlideData> _buildSlides(String lang) {
  final isUk = lang == 'uk';
  final isSk = lang == 'sk';
  String tr(String en, String uk, String sk) => isUk ? uk : (isSk ? sk : en);

  return <_GuideSlideData>[
    // 1. Unified PromptBar, model selector & 4.0 ultra (Minimal -> XHigh)
    _GuideSlideData(
      kind: _SlideKind.promptBar,
      iconSvg: _GuideSvgs.spark,
      lightAccent: const Color(0xFF18181B),
      darkAccent: const Color(0xFFE4E4E7),
      category: tr('Core', 'Основи', 'Základy'),
      title: tr(
        'Unified PromptBar & 4.0 ultra',
        'Єдина PromptBar і 4.0 ultra',
        'Jednotný PromptBar a 4.0 ultra',
      ),
      description: tr(
        'Write, attach, pick a model, and tune reasoning effort from Minimal to XHigh in one steady PromptBar across every mode.',
        'Пишіть, додавайте вкладення, обирайте модель і керуйте глибиною мислення від Minimal до XHigh в одній стабільній PromptBar у всіх режимах.',
        'Píšte, prikladajte prílohy, vyberte model a nastavte hĺbku uvažovania od Minimal po XHigh v jednom stabilnom PromptBar v každom režime.',
      ),
      badges: const ['4.0 ultra', '4.0 pro', '4.0 fast', 'Minimal → XHigh'],
      steps: [
        tr(
          'Tap the model chip to switch between 4.0 ultra, 4.0 pro, 4.0 fast, 4.0 thinking, 4.0 Agent, and design 1.3.',
          'Натисніть на назву моделі, щоб перемкнутися між 4.0 ultra, 4.0 pro, 4.0 fast, 4.0 thinking, 4.0 Agent та design 1.3.',
          'Klepnite na názov modelu a prepínajte medzi 4.0 ultra, 4.0 pro, 4.0 fast, 4.0 thinking, 4.0 Agent a design 1.3.',
        ),
        tr(
          'When 4.0 ultra is active, slide between Min, Low, Med, High, and XHigh to balance speed and depth.',
          'Коли обрано 4.0 ultra, рухайте повзунок між Min, Low, Med, High та XHigh для балансу швидкості та глибини.',
          'Keď je aktívny 4.0 ultra, posúvajte medzi Min, Low, Med, High a XHigh pre vyváženie rýchlosti a hĺbky.',
        ),
        tr(
          'Your selected model and thinking level are saved automatically and synced across devices.',
          'Обрана модель і рівень мислення зберігаються автоматично та синхронізуються між пристроями.',
          'Vybraný model a úroveň uvažovania sa automaticky ukladajú a synchronizujú naprieč zariadeniami.',
        ),
      ],
      examplePrompt: tr(
        'Compare three backend architectures for a real-time notes app and recommend the leanest option.',
        'Порівняй три архітектури бекенду для додатка нотаток у реальному часі та порекомендуй найефективнішу.',
        'Porovnaj tri architektúry backendu pre aplikáciu na poznámky v reálnom čase a odporuč najefektívnejšiu.',
      ),
      expectedResult: tr(
        'A structured comparison table with trade-offs, latency notes, and a clear architecture recommendation tailored to your depth setting.',
        'Структурована таблиця порівняння з плюсами, мінусами, оцінкою затримок і чіткою рекомендацією відповідно до обраного рівня мислення.',
        'Štruktúrovaná porovnávacia tabuľka s výhodami, nevýhodami, latenciou a jasným odporúčaním podľa zvolenej úrovne uvažovania.',
      ),
      proTip: tr(
        'Use Minimal or Low for quick drafts and rewrites, High for everyday work, and XHigh for complex math, code, or system design.',
        'Обирайте Minimal або Low для швидких чернеток, High — для щоденних задач, а XHigh — для складної математики, коду й архітектури.',
        'Pre rýchle koncepty použite Minimal alebo Low, pre bežnú prácu High a pre zložitú matematiku, kód či architektúru XHigh.',
      ),
    ),

    // 2. Compact + menu, Link, Connectors & More
    _GuideSlideData(
      kind: _SlideKind.plusMenu,
      iconSvg: _GuideSvgs.plus,
      lightAccent: const Color(0xFF2563EB),
      darkAccent: const Color(0xFF60A5FA),
      category: tr('Shortcuts', 'Швидкі дії', 'Skratky'),
      title: tr(
        'Compact + Menu, Link & More',
        'Компактне меню +, Посилання і Більше',
        'Kompaktné menu +, Odkaz a Viac',
      ),
      description: tr(
        'The sidebar stays clean while every attachment, Link reader, Connectors shortcut, and specialized mode lives one tap away inside the + menu.',
        'Бічна панель залишається чистою, а всі вкладення, читання посилань, Connectors та спеціальні режими доступні в один дотик у меню +.',
        'Bočný panel zostáva čistý, zatiaľ čo všetky prílohy, čítanie odkazov, Connectors a špecializované režimy sú na jedno klepnutie v menu +.',
      ),
      badges: [
        tr('Camera / Files', 'Камера / Файли', 'Kamera / Súbory'),
        tr('Link Reader', 'Читач посилань', 'Čítačka odkazov'),
        'Connectors',
        tr('More', 'Більше', 'Viac'),
      ],
      steps: [
        tr(
          'Tap + inside PromptBar to access Camera, Gallery, Files, Link, and Connectors right at the top.',
          'Натисніть + у PromptBar, щоб миттєво відкрити Камеру, Галерею, Файли, Посилання та Connectors угорі меню.',
          'Klepnite na + v PromptBar a hneď navrchu získate Kameru, Galériu, Súbory, Odkaz a Connectors.',
        ),
        tr(
          'Paste a URL in Link (or directly in your prompt) to extract clean readable article text automatically.',
          'Вставте URL у «Посилання» (або просто в повідомлення), щоб автоматично витягти чистий текст сторінки.',
          'Vložte URL do položky Odkaz (alebo priamo do správy) a aplikácia automaticky vytiahne čistý text stránky.',
        ),
        tr(
          'Tap More to reveal Deep Research, Photo Studio, Oleksandrtest, and Learn Mode without leaving your flow.',
          'Натисніть «Більше», щоб відкрити Deep Research, Photo Studio, Oleksandrtest і Learn Mode без зайвої навігації.',
          'Klepnite na Viac pre zobrazenie Deep Research, Photo Studio, Oleksandrtest a Learn Mode bez prerušenia práce.',
        ),
      ],
      examplePrompt: tr(
        'Summarize the key takeaways from this attached link and list 3 action items for my team.',
        'Зроби стислий підсумок ключових ідей із доданого посилання та випиши 3 конкретні кроки для команди.',
        'Zhrň kľúčové myšlienky z priloženého odkazu a vypíš 3 konkrétne kroky pre môj tím.',
      ),
      expectedResult: tr(
        'An attached link chip previews the page, then OleksandrAi delivers a focused summary with crisp bullet points.',
        'Чіп посилання показує додану сторінку, а OleksandrAi видає структурований підсумок і чіткий список дій.',
        'Čip odkazu zobrazí pripojenú stránku a OleksandrAi pripraví prehľadné zhrnutie s jasným zoznamom krokov.',
      ),
      proTip: tr(
        'You can remove an active mode pill at any time with a single tap on its close icon to jump back to standard chat.',
        'Активний режим можна будь-коли вимкнути одним дотиком на хрестик біля його значка, повернувшись до звичайного чату.',
        'Aktívny režim môžete kedykoľvek ukončiť jedným klepnutím na krížik pri jeho štítku a vrátiť sa do bežného chatu.',
      ),
    ),

    // 3. Fast Research & Deep Research
    _GuideSlideData(
      kind: _SlideKind.research,
      iconSvg: _GuideSvgs.search,
      lightAccent: const Color(0xFF0D9488),
      darkAccent: const Color(0xFF2DD4BF),
      category: tr('Research', 'Дослідження', 'Výskum'),
      title: 'Fast Research & Deep Research',
      description: tr(
        'Choose quick web lookups with Fast Research or launch multi-source structured investigations with Deep Research.',
        'Обирайте миттєві відповіді з мережі у Fast Research або запускайте глибокі звіти з багатьох джерел у Deep Research.',
        'Vyberte si rýchle odpovede z webu cez Fast Research alebo spustite hĺbkové správy z viacerých zdrojov v Deep Research.',
      ),
      badges: ['Fast Research', 'Deep Research', '4.0 ultra', '4.0 pro'],
      steps: [
        tr(
          'Select Fast Research directly in the + menu for rapid verified answers and links.',
          'Оберіть Fast Research прямо в меню + для швидких перевірених відповідей із посиланнями.',
          'Vyberte Fast Research priamo v menu + pre rýchle overené odpovede s odkazmi.',
        ),
        tr(
          'Expand More to open Deep Research when you need broader coverage, comparisons, and synthesized reports.',
          'Розгорніть «Більше», щоб відкрити Deep Research для масштабних досліджень, порівнянь і зведених звітів.',
          'Rozbaľte Viac a otvorte Deep Research pre podrobné porovnania, analýzy a súhrnné správy.',
        ),
        tr(
          'Ask follow-up questions in the same thread to drill deeper into any cited source.',
          'Ставте уточнювальні запитання в тому ж чаті, щоб заглибитися в будь-яке знайдене джерело.',
          'Kladiete doplňujúce otázky v tom istom vlákne a preskúmate akýkoľvek citovaný zdroj podrobnejšie.',
        ),
      ],
      examplePrompt: tr(
        'Deep Research: compare flagship battery technologies expected in smartphones over the next two years.',
        'Deep Research: порівняй провідні технології акумуляторів для смартфонів на найближчі два роки.',
        'Deep Research: porovnaj kľúčové technológie batérií pre smartfóny na najbližšie dva roky.',
      ),
      expectedResult: tr(
        'A cited synthesis breaking down energy density, charging speed, longevity, and commercial timelines.',
        'Звіт із джерелами, де розібрано щільність енергії, швидкість зарядки, ресурс і строки впровадження.',
        'Prehľadná správa so zdrojmi, ktorá rozoberá energetickú hustotu, rýchlosť nabíjania, životnosť a nasadenie.',
      ),
      proTip: tr(
        'Pair Deep Research with High or XHigh thinking in 4.0 ultra for stronger cross-checking across conflicting claims.',
        'Поєднуйте Deep Research із рівнем мислення High або XHigh у 4.0 ultra для точнішого зіставлення фактів.',
        'Spojte Deep Research s úrovňou uvažovania High alebo XHigh v 4.0 ultra pre presnejšie porovnávanie faktov.',
      ),
    ),

    // 4. Photo Studio & inline image generation (Image Fast / Image Pro)
    _GuideSlideData(
      kind: _SlideKind.photoStudio,
      iconSvg: _GuideSvgs.image,
      lightAccent: const Color(0xFF7C3AED),
      darkAccent: const Color(0xFFA78BFA),
      category: tr('Visuals', 'Візуал', 'Vizuál'),
      title: 'Photo Studio & Image Pro',
      description: tr(
        'Generate visuals inline inside chat or switch to Photo Studio with focused Image Fast and Image Pro models plus clean aspect ratio pills.',
        'Створюйте зображення прямо в чаті або переходьте в Photo Studio зі зручними моделями Image Fast та Image Pro і перемикачем пропорцій.',
        'Generujte obrázky priamo v chate alebo prejdite do Photo Studio s modelmi Image Fast a Image Pro a výberom pomeru strán.',
      ),
      badges: ['Photo Studio', 'Image Fast', 'Image Pro', '1:1 · 16:9 · 9:16'],
      steps: [
        tr(
          'Use the photo generation button in the + menu for quick inline images without leaving your conversation.',
          'Скористайтеся кнопкою «Генерація фото» у меню + для швидкого створення зображень прямо в діалозі.',
          'Použite tlačidlo Generovanie fotiek v menu + pre rýchle obrázky priamo v rozhovore.',
        ),
        tr(
          'Open Photo Studio for dedicated generation with aspect ratio pills anchored neatly above PromptBar.',
          'Відкрийте Photo Studio для повноцінної роботи з вибором співвідношення сторін прямо над PromptBar.',
          'Otvorte Photo Studio pre cielenú tvorbu s tlačidlami pomeru strán ukotvenými priamo nad PromptBar.',
        ),
        tr(
          'Pick Image Fast for rapid concepts or Image Pro for richer lighting, composition, and crisp detail.',
          'Оберіть Image Fast для швидких ідей або Image Pro для кращого світла, композиції та високої деталізації.',
          'Vyberte Image Fast pre rýchle návrhy alebo Image Pro pre lepšie svetlo, kompozíciu a detaily.',
        ),
      ],
      examplePrompt: tr(
        'Minimalist studio photo of a matte ceramic coffee cup on travertine stone, soft morning window light, 4:5.',
        'Мінімалістичне студійне фото матової керамічної чашки на травертині, м’яке ранкове світло з вікна, 4:5.',
        'Minimalistická štúdiová fotka matnej keramickej šálky na travertíne, mäkké ranné svetlo z okna, 4:5.',
      ),
      expectedResult: tr(
        'A crisp editorial-ready image rendered in your chosen aspect ratio, ready to inspect, iterate, or share.',
        'Чітке зображення в обраному форматі, готове до перегляду, правок або швидкого збереження.',
        'Ostrý obrázok vo zvolenom formáte pripravený na zobrazenie, úpravy alebo zdieľanie.',
      ),
      proTip: tr(
        'Iterate on composition using Image Fast first, then rerun the winning prompt with Image Pro for final quality.',
        'Спершу протестуйте композицію через Image Fast, а потім повторіть вдалий запит на Image Pro для фінальної якості.',
        'Najprv otestujte kompozíciu cez Image Fast a potom najlepší prompt zopakujte v Image Pro pre finálnu kvalitu.',
      ),
    ),

    // 5. Code Editor with interactive preview
    _GuideSlideData(
      kind: _SlideKind.codeEditor,
      iconSvg: _GuideSvgs.code,
      lightAccent: const Color(0xFF059669),
      darkAccent: const Color(0xFF34D399),
      category: tr('Engineering', 'Розробка', 'Vývoj'),
      title: tr(
        'Code Editor & Live Preview',
        'Редактор коду та живе прев’ю',
        'Editor kódu a živý náhľad',
      ),
      description: tr(
        'Write HTML, CSS, JavaScript, Python, and app UI with syntax highlighting, clean Chat/Code switching, and live interactive preview.',
        'Пишіть HTML, CSS, JavaScript, Python та інтерфейси з підсвіткою синтаксису, зручним перемиканням Чат/Код і живим прев’ю.',
        'Píšte HTML, CSS, JavaScript, Python a rozhrania so zvýrazňovaním syntaxe, prepínaním Chat/Kód a živým náhľadom.',
      ),
      badges: ['4.0 pro', 'design 1.3', 'HTML / JS / Python'],
      steps: [
        tr(
          'Open the Code Editor from the + menu and describe the component, script, or web app you want to build.',
          'Відкрийте Редактор коду з меню + та опишіть компонент, скрипт чи вебдодаток, який потрібно створити.',
          'Otvorte Editor kódu z menu + a opíšte komponent, skript alebo webovú aplikáciu, ktorú chcete vytvoriť.',
        ),
        tr(
          'Switch between Chat and Code views cleanly—your project history drawer never collides with the toggle.',
          'Зручно перемикайтеся між чатом і кодом — панель історії проєктів не перекриває перемикач.',
          'Pohodlne prepínajte medzi chatom a kódom — história projektov nikdy neprekrýva prepínač.',
        ),
        tr(
          'Use interactive preview to test layouts immediately and save your projects to Cloud Firestore.',
          'Перевіряйте верстку одразу в живому прев’ю та синхронізуйте проєкти через Cloud Firestore.',
          'Overujte rozloženie priamo v živom náhľade a synchronizujte projekty cez Cloud Firestore.',
        ),
      ],
      examplePrompt: tr(
        'Build a responsive Pomodoro timer in a single HTML file with dark mode and keyboard shortcuts.',
        'Створи адаптивний таймер Pomodoro в одному HTML-файлі з темною темою та гарячими клавішами.',
        'Vytvor responzívny Pomodoro časovač v jednom HTML súbore s tmavým režimom a klávesovými skratkami.',
      ),
      expectedResult: tr(
        'Clean, runnable HTML/CSS/JS code ready to inspect in the editor and test right inside the interactive preview.',
        'Чистий робочий HTML/CSS/JS-код, готовий до перегляду в редакторі та миттєвого тестування у прев’ю.',
        'Čistý funkčný HTML/CSS/JS kód pripravený na kontrolu v editore a okamžitý test v náhľade.',
      ),
      proTip: tr(
        'Try design 1.3 in the Code Editor model picker when you want extra polish on modern UI layout and spacing.',
        'Спробуйте модель design 1.3 у виборі моделей Редактора коду для ще акуратнішої сучасної верстки та відступів.',
        'Vyskúšajte model design 1.3 vo výbere modelov Editora kódu pre ešte čistejší moderný dizajn a rozostupy.',
      ),
    ),

    // 6. Work (documents, canvas, interactive apps)
    _GuideSlideData(
      kind: _SlideKind.workMode,
      iconSvg: _GuideSvgs.work,
      lightAccent: const Color(0xFFD97706),
      darkAccent: const Color(0xFFFBBF24),
      category: 'Work',
      title: tr(
        'Work: Canvas & Interactive Apps',
        'Work: Полотно та програми',
        'Work: Plátno a aplikácie',
      ),
      description: tr(
        'Move beyond plain chat. Draft structured documents on Canvas, run tasks with an agent, and launch Interactive Apps inside Work.',
        'Виходьте за межі звичайного чату. Редагуйте документи на Полотні, запускайте дії агентом і відкривайте інтерактивні програми у Work.',
        'Posuňte sa ďalej než bežný chat. Tvorte dokumenty na Plátne, spúšťajte úlohy s agentom a otvárajte interaktívne aplikácie vo Work.',
      ),
      badges: [
        'Work',
        tr('Canvas', 'Полотно', 'Plátno'),
        tr('Interactive Apps', 'Інтерактивні програми', 'Interaktívne aplikácie'),
        '4.0 Agent',
      ],
      steps: [
        tr(
          'Use the bottom tabs on mobile to glide smoothly between Chat, Canvas, and Interactive Apps.',
          'На мобільному використовуйте нижні вкладки для плавного переходу між чатом, Полотном і програмами.',
          'Na mobile používajte spodné karty pre plynulý prechod medzi chatom, Plátnom a aplikáciami.',
        ),
        tr(
          'Scroll the Canvas action bar to run edits with the agent, copy text, or export clean documents.',
          'Користуйтеся панеллю дій Полотна, щоб запускати правки агентом, копіювати текст або експортувати документ.',
          'Využite lištu akcií Plátna na úpravy cez agenta, kopírovanie textu alebo export dokumentu.',
        ),
        tr(
          'Keep your Work projects organized—everything syncs automatically to Cloud Firestore when signed in.',
          'Упорядковуйте робочі проєкти — усе автоматично синхронізується з Cloud Firestore після входу.',
          'Udržujte pracovné projekty prehľadné — po prihlásení sa všetko automaticky synchronizuje s Cloud Firestore.',
        ),
      ],
      examplePrompt: tr(
        'Draft a crisp 1-page product launch brief in Canvas with timeline, KPIs, and launch checklist.',
        'Підготуй стислий бриф запуску продукту на 1 сторінку на Полотні з графіком, KPI та чек-лістом.',
        'Priprav stručný 1-stranový brief k spusteniu produktu na Plátne s časovým plánom, KPI a kontrolným zoznamom.',
      ),
      expectedResult: tr(
        'A polished editable document on Canvas that you can refine iteratively, run with an agent, copy, or export.',
        'Готовий редагований документ на Полотні, який можна доопрацьовувати, копіювати або експортувати.',
        'Prepracovaný upraviteľný dokument na Plátne, ktorý môžete postupne vylepšovať, kopírovať alebo exportovať.',
      ),
      proTip: tr(
        'Interactive Apps live exclusively inside Work so your standard Chat workspace stays fast and distraction-free.',
        'Інтерактивні програми доступні саме у Work, щоб звичайний чат залишався максимально швидким і легким.',
        'Interaktívne aplikácie sú dostupné výhradne vo Work, aby bežný chat zostal rýchly a prehľadný.',
      ),
    ),

    // 7. Oleksandrtest (tests, quizzes, flashcards, fill-in-the-blank)
    _GuideSlideData(
      kind: _SlideKind.oleksandrTest,
      iconSvg: _GuideSvgs.test,
      lightAccent: const Color(0xFFE11D48),
      darkAccent: const Color(0xFFFB7185),
      category: tr('Practice', 'Практика', 'Prax'),
      title: 'Oleksandrtest',
      description: tr(
        'Turn any topic, note, or photo into interactive quizzes, matching cards, flashcards, and fill-in-the-blank exercises.',
        'Перетворюйте будь-яку тему, конспект або фото на інтерактивні тести, картки відповідності, флеш-картки та завдання на вписування.',
        'Premeňte akúkoľvek tému, poznámky alebo fotku na interaktívne kvízy, párovanie, kartičky a cvičenia na dopĺňanie.',
      ),
      badges: [
        tr('Quiz', 'Вікторина', 'Kvíz'),
        tr('Flashcards', 'Флеш-картки', 'Kartičky'),
        tr('Fill in the blank', 'Вписування', 'Dopĺňanie'),
        'OCR',
      ],
      steps: [
        tr(
          'Open Oleksandrtest from More inside the + menu.',
          'Відкрийте Oleksandrtest у розділі «Більше» меню +.',
          'Otvorte Oleksandrtest v časti Viac v menu +.',
        ),
        tr(
          'Pick the test format and question count using the quick pill buttons right above PromptBar.',
          'Оберіть формат тесту та кількість запитань за допомогою зручних кнопок-таблеток прямо над PromptBar.',
          'Vyberte formát testu a počet otázok pomocou prehľadných tlačidiel priamo nad PromptBar.',
        ),
        tr(
          'Attach a textbook photo or type a topic, track your score, and revisit saved or favorite tests on any device.',
          'Додайте фото підручника або введіть тему, відстежуйте бали та відкривайте збережені тести на будь-якому пристрої.',
          'Priložte fotku učebnice alebo zadajte tému, sledujte skóre a vracajte sa k uloženým testom na každom zariadení.',
        ),
      ],
      examplePrompt: tr(
        'Create 10 flashcards covering key dates and causes of the Renaissance in Europe.',
        'Створи 10 флеш-карток із ключовими датами та причинами Відродження в Європі.',
        'Vytvor 10 kartičiek s kľúčovými dátumami a príčinami renesancie v Európe.',
      ),
      expectedResult: tr(
        'An interactive flip-card deck with concise questions, clear answers, score tracking, and instant save/favorite controls.',
        'Інтерактивний набір карток із короткими питаннями, чіткими відповідями, підрахунком балів і збереженням у вибране.',
        'Interaktívna sada kartičiek so stručnými otázkami, jasnými odpoveďami, sledovaním skóre a ukladaním do obľúbených.',
      ),
      proTip: tr(
        'The format and question count pills stay visible while you type so you can tweak them right before hitting send.',
        'Кнопки формату й кількості запитань залишаються видимими під час набору тексту — змінюйте їх просто перед відправленням.',
        'Tlačidlá formátu a počtu otázok zostávajú viditeľné aj pri písaní, takže ich upravíte tesne pred odoslaním.',
      ),
    ),

    // 8. Learn Mode (notebooks, sources, study studio)
    _GuideSlideData(
      kind: _SlideKind.learnMode,
      iconSvg: _GuideSvgs.learn,
      lightAccent: const Color(0xFF4F46E5),
      darkAccent: const Color(0xFF818CF8),
      category: 'Learn Mode',
      title: tr(
        'Learn Mode: Notebooks & Studio',
        'Learn Mode: Нотатки та студія',
        'Learn Mode: Zápisníky a štúdio',
      ),
      description: tr(
        'Organize study notebooks with multiple sources, ask grounded questions in Chat, and build study summaries in Studio.',
        'Збирайте навчальні блокноти з кількома джерелами, ставте запитання по матеріалах у чаті та створюйте конспекти у студії.',
        'Usporiadajte študijné zápisníky s viacerými zdrojmi, pýtajte sa priamo na materiály v chate a tvorte súhrny v štúdiu.',
      ),
      badges: [
        'Learn Mode',
        tr('Files', 'Файли', 'Súbory'),
        tr('Chat', 'Чат', 'Chat'),
        tr('Studio', 'Студія', 'Štúdio'),
      ],
      steps: [
        tr(
          'Launch Learn Mode from More in the + menu and create a notebook for your course or topic.',
          'Запустіть Learn Mode через «Більше» в меню + і створіть блокнот для потрібного курсу або теми.',
          'Spustite Learn Mode cez Viac v menu + a vytvorte zápisník pre svoj kurz alebo tému.',
        ),
        tr(
          'Add source files or notes under Files; collapse the sources panel anytime for a wider reading view.',
          'Додавайте матеріали на вкладці «Файли» та згортайте панель джерел, коли потрібно більше місця для читання.',
          'Pridávajte podklady v karte Súbory a kedykoľvek zbaľte panel zdrojov pre širší priestor na čítanie.',
        ),
        tr(
          'Switch between Files, Chat, and Studio to turn raw material into clean guides, outlines, and flashcards.',
          'Перемикайтеся між Файлами, Чатом і Студією, щоб перетворювати джерела на зручні конспекти, плани та картки.',
          'Prepínajte medzi Súbormi, Chatom a Štúdiom a premeňte zdroje na prehľadné poznámky, osnovy a kartičky.',
        ),
      ],
      examplePrompt: tr(
        'From my attached lecture notes, create a concise exam cheat sheet highlighting definitions and formulas.',
        'На основі прикріплених лекцій зроби стислу шпаргалку до іспиту з визначеннями та формулами.',
        'Z priložených poznámok z prednášok vytvor stručný ťahák na skúšku s definíciami a vzorcami.',
      ),
      expectedResult: tr(
        'A focused study guide grounded strictly in your notebook sources, saved right alongside your files.',
        'Чіткий навчальний конспект, побудований на ваших джерелах і збережений прямо в блокноті.',
        'Prehľadný študijný návod založený výlučne na vašich zdrojoch a uložený priamo v zápisníku.',
      ),
      proTip: tr(
        'Keep separate notebooks per subject so every Chat and Studio output stays tightly focused on the right sources.',
        'Створюйте окремий блокнот для кожного предмета, щоб відповіді та конспекти завжди спиралися лише на потрібні джерела.',
        'Vytvorte si samostatný zápisník pre každý predmet, aby odpovede a súhrny vždy vychádzali zo správnych zdrojov.',
      ),
    ),

    // 9. Translator & voice mode
    _GuideSlideData(
      kind: _SlideKind.translatorVoice,
      iconSvg: _GuideSvgs.translate,
      lightAccent: const Color(0xFF0284C7),
      darkAccent: const Color(0xFF38BDF8),
      category: tr('Languages & Voice', 'Мови та голос', 'Jazyky a hlas'),
      title: tr(
        'Translator & Live Voice Mode',
        'Translator і голосовий режим',
        'Translator a hlasový režim',
      ),
      description: tr(
        'Translate text, clipboard screenshots, and camera photos with 4.0 ultra at Minimal speed, or jump into natural live voice conversations.',
        'Перекладайте текст, скриншоти з буфера й фото за допомогою 4.0 ultra на швидкості Minimal або переходьте до живого голосового діалогу.',
        'Prekladajte text, snímky zo schránky a fotky cez 4.0 ultra pri rýchlosti Minimal alebo začnite živý hlasový rozhovor.',
      ),
      badges: ['Translator', 'OCR', '4.0 ultra', tr('Live Voice', 'Живий голос', 'Živý hlas')],
      steps: [
        tr(
          'Open Translator directly from the sidebar to translate text or paste/capture a photo for instant OCR.',
          'Відкрийте Translator із бічної панелі для перекладу тексту або вставки/зйомки фото з OCR.',
          'Otvorte Translator priamo z bočného panela na preklad textu alebo vloženie/odfotenie obrázka s OCR.',
        ),
        tr(
          'Tap Listen to hear natural pronunciation, or swap source and target languages with one tap.',
          'Натисніть «Озвучити» для прослуховування вимови або поміняйте мови місцями одним дотиком.',
          'Klepnite na Prečítať pre výslovnosť alebo si jedným klepnutím vymeňte zdrojový a cieľový jazyk.',
        ),
        tr(
          'Launch Live Voice mode from the mic/voice icon to speak hands-free with camera or screen context.',
          'Увімкніть живий голосовий режим, щоб спілкуватися без рук, додаючи камеру чи екран.',
          'Spustite živý hlasový režim a rozprávajte sa bez používania rúk s možnosťou zdieľať kameru či obrazovku.',
        ),
      ],
      examplePrompt: tr(
        'Translate this street menu photo from Slovak into natural Ukrainian and explain any unfamiliar dishes.',
        'Переклади це фото меню зі словацької природною українською та коротко поясни незнайомі страви.',
        'Prelož túto fotku menu z ukrajinčiny do prirodzenej slovenčiny a stručne vysvetli neznáme jedlá.',
      ),
      expectedResult: tr(
        'Fast, accurate OCR translation with natural phrasing and clear dish notes—ready to read or play aloud.',
        'Швидкий і точний OCR-переклад із природними формулюваннями та поясненнями, готовий до озвучення.',
        'Rýchly a presný OCR preklad s prirodzeným znením a vysvetleniami, pripravený aj na prečítanie nahlas.',
      ),
      proTip: tr(
        'Use the clipboard image paste button in Translator to translate screenshots in seconds without saving them first.',
        'Використовуйте вставку з буфера в Translator, щоб перекладати скриншоти за секунди без збереження в галерею.',
        'Využite vloženie zo schránky v Translator na bleskový preklad snímok obrazovky bez ich ukladania.',
      ),
    ),

    // 10. Connectors (MCP) + Cloud Firestore real-time sync across all devices
    _GuideSlideData(
      kind: _SlideKind.connectorsSync,
      iconSvg: _GuideSvgs.sync,
      lightAccent: const Color(0xFF0891B2),
      darkAccent: const Color(0xFF22D3EE),
      category: tr('Connected', 'Синхронізація', 'Prepojenie'),
      title: tr(
        'Connectors & Cloud Firestore Sync',
        'Connectors і синхронізація Cloud Firestore',
        'Connectors a synchronizácia Cloud Firestore',
      ),
      description: tr(
        'Connect external tools with MCP Connectors and keep your chats, projects, notebooks, tests, and settings synced in real time with Cloud Firestore.',
        'Підключайте зовнішні інструменти через MCP Connectors і тримайте чати, проєкти, блокноти, тести та налаштування в синхроні через Cloud Firestore.',
        'Pripojte externé nástroje cez MCP Connectors a majte chaty, projekty, zápisníky, testy aj nastavenia synchronizované v reálnom čase cez Cloud Firestore.',
      ),
      badges: ['Connectors', 'MCP', 'Cloud Firestore', tr('Real-time', 'У реальному часі', 'V reálnom čase')],
      steps: [
        tr(
          'Open Connectors from the sidebar or + menu to enable MCP servers, configure tokens, and run health checks.',
          'Відкрийте Connectors із бічної панелі або меню +, щоб увімкнути MCP-сервери, додати токени й перевірити з’єднання.',
          'Otvorte Connectors z bočného panela alebo menu +, aktivujte MCP servery, zadajte tokeny a overte spojenie.',
        ),
        tr(
          'Sign in with Google in Settings to activate live Cloud Firestore sync across phone, tablet, and web.',
          'Увійдіть через Google у налаштуваннях, щоб активувати живу синхронізацію Cloud Firestore на всіх пристроях.',
          'Prihláste sa cez Google v nastaveniach a aktivujte živú synchronizáciu Cloud Firestore na všetkých zariadeniach.',
        ),
        tr(
          'Check the Cloud Firestore status card and GitHub release updater (Public or Beta) anytime in Settings.',
          'Перевіряйте статус Cloud Firestore та оновлення (Public або Beta) будь-коли в налаштуваннях.',
          'Stav Cloud Firestore a aktualizácie (Public alebo Beta) môžete kedykoľvek skontrolovať v nastaveniach.',
        ),
      ],
      examplePrompt: tr(
        'Switch to my active connector, fetch open project tasks, and organize them into priorities for this week.',
        'Використай активний конектор, отримай відкриті задачі проєкту та впорядкуй їх за пріоритетом на цей тиждень.',
        'Použi aktívny konektor, načítaj otvorené úlohy projektu a zoraď ich podľa priority na tento týždeň.',
      ),
      expectedResult: tr(
        'Tool-backed answers inside your chat, with your updated threads, settings, MCP state, and saved tests mirrored everywhere via Cloud Firestore.',
        'Відповіді з реальних підключених сервісів, а чати, налаштування, стан MCP і збережені тести одразу доступні на всіх пристроях через Cloud Firestore.',
        'Odpovede založené na pripojených nástrojoch, pričom chaty, nastavenia, stav MCP a uložené testy sa okamžite zrkadlia cez Cloud Firestore.',
      ),
      proTip: tr(
        'You can switch between Public and Beta update channels in Settings to test new OleksandrAi 4.0 builds early.',
        'У налаштуваннях можна перемикатися між каналами оновлень Public і Beta, щоб першими тестувати нові збірки OleksandrAi 4.0.',
        'V nastaveniach môžete prepínať medzi kanálmi aktualizácií Public a Beta a skúšať nové verzie OleksandrAi 4.0 ako prví.',
      ),
    ),
  ];
}

class _SlideIllustrationPainter extends CustomPainter {
  _SlideIllustrationPainter({
    required this.kind,
    required this.t,
    required this.isDark,
    required this.accent,
  });

  final _SlideKind kind;
  final double t;
  final bool isDark;
  final Color accent;

  Color get _card => isDark ? const Color(0xFF1C1C21) : const Color(0xFFFFFFFF);
  Color get _cardAlt =>
      isDark ? const Color(0xFF25252B) : const Color(0xFFF0F0F4);
  Color get _stroke =>
      isDark ? const Color(0xFF34343B) : const Color(0xFFDCDCE2);
  Color get _ink => isDark ? const Color(0xFFF4F4F5) : const Color(0xFF18181B);
  Color get _muted => isDark ? const Color(0xFF71717A) : const Color(0xFFA1A1AA);

  double get _wave => 0.5 + 0.5 * math.sin(t * math.pi * 2);
  double get _wave2 => 0.5 + 0.5 * math.cos(t * math.pi * 2);

  @override
  void paint(Canvas canvas, Size size) {
    _drawGridDots(canvas, size);
    switch (kind) {
      case _SlideKind.promptBar:
        _paintPromptBar(canvas, size);
      case _SlideKind.plusMenu:
        _paintPlusMenu(canvas, size);
      case _SlideKind.research:
        _paintResearch(canvas, size);
      case _SlideKind.photoStudio:
        _paintPhotoStudio(canvas, size);
      case _SlideKind.codeEditor:
        _paintCodeEditor(canvas, size);
      case _SlideKind.workMode:
        _paintWorkMode(canvas, size);
      case _SlideKind.oleksandrTest:
        _paintTests(canvas, size);
      case _SlideKind.learnMode:
        _paintLearnMode(canvas, size);
      case _SlideKind.translatorVoice:
        _paintTranslatorVoice(canvas, size);
      case _SlideKind.connectorsSync:
        _paintConnectorsSync(canvas, size);
    }
  }

  void _drawGridDots(Canvas canvas, Size size) {
    final p = Paint()
      ..color = (isDark ? Colors.white : Colors.black).withValues(alpha: 0.045);
    const step = 22.0;
    for (var y = 14.0; y < size.height; y += step) {
      for (var x = 14.0; x < size.width; x += step) {
        canvas.drawCircle(Offset(x, y), 1.1, p);
      }
    }
  }

  void _drawCard(
    Canvas canvas,
    Rect rect, {
    double radius = 14,
    Color? fill,
    Color? border,
    double borderWidth = 1.2,
  }) {
    final rrect = RRect.fromRectAndRadius(rect, Radius.circular(radius));
    canvas.drawRRect(rrect, Paint()..color = fill ?? _card);
    canvas.drawRRect(
      rrect,
      Paint()
        ..color = border ?? _stroke
        ..style = PaintingStyle.stroke
        ..strokeWidth = borderWidth,
    );
  }

  void _drawPill(Canvas canvas, Offset center, double w, double h, Color color) {
    final rect = Rect.fromCenter(center: center, width: w, height: h);
    canvas.drawRRect(
      RRect.fromRectAndRadius(rect, Radius.circular(h / 2)),
      Paint()..color = color,
    );
  }

  void _paintPromptBar(Canvas canvas, Size size) {
    final cx = size.width / 2;
    final cy = size.height / 2;
    final cardW = math.min(size.width * 0.84, 320.0);

    // Floating model chip row
    final chipY = cy - 46 - _wave * 3;
    _drawCard(
      canvas,
      Rect.fromCenter(center: Offset(cx, chipY), width: 148, height: 30),
      radius: 999,
      border: accent.withValues(alpha: 0.55),
    );
    canvas.drawCircle(
      Offset(cx - 54, chipY),
      5,
      Paint()..color = accent.withValues(alpha: 0.75 + _wave * 0.25),
    );
    _drawPill(canvas, Offset(cx - 10, chipY), 64, 7, _ink);
    _drawPill(canvas, Offset(cx + 46, chipY), 22, 14, accent.withValues(alpha: 0.16));

    // Thinking slider 5 steps (Min..XHigh)
    final sliderY = cy - 4;
    final sliderW = cardW * 0.78;
    final startX = cx - sliderW / 2;
    canvas.drawLine(
      Offset(startX, sliderY),
      Offset(startX + sliderW, sliderY),
      Paint()
        ..color = _stroke
        ..strokeWidth = 4
        ..strokeCap = StrokeCap.round,
    );
    final activeIdx = 1.0 + _wave * 3.0; // smoothly glides Low -> XHigh
    final activeX = startX + sliderW * (activeIdx / 4.0);
    canvas.drawLine(
      Offset(startX, sliderY),
      Offset(activeX, sliderY),
      Paint()
        ..color = accent
        ..strokeWidth = 4
        ..strokeCap = StrokeCap.round,
    );
    for (var i = 0; i < 5; i++) {
      final dx = startX + sliderW * (i / 4.0);
      canvas.drawCircle(
        Offset(dx, sliderY),
        4.5,
        Paint()..color = dx <= activeX ? accent : _card,
      );
      canvas.drawCircle(
        Offset(dx, sliderY),
        4.5,
        Paint()
          ..color = dx <= activeX ? accent : _stroke
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5,
      );
    }
    canvas.drawCircle(Offset(activeX, sliderY), 9.5, Paint()..color = _card);
    canvas.drawCircle(
      Offset(activeX, sliderY),
      9.5,
      Paint()
        ..color = accent
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.6,
    );

    // Unified PromptBar wireframe
    final barRect = Rect.fromCenter(
      center: Offset(cx, cy + 44),
      width: cardW,
      height: 52,
    );
    _drawCard(canvas, barRect, radius: 18);
    canvas.drawCircle(
      Offset(barRect.left + 24, barRect.center.dy),
      13,
      Paint()..color = _cardAlt,
    );
    final plusPaint = Paint()
      ..color = _ink
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(
      Offset(barRect.left + 19, barRect.center.dy),
      Offset(barRect.left + 29, barRect.center.dy),
      plusPaint,
    );
    canvas.drawLine(
      Offset(barRect.left + 24, barRect.center.dy - 5),
      Offset(barRect.left + 24, barRect.center.dy + 5),
      plusPaint,
    );
    _drawPill(
      canvas,
      Offset(barRect.left + 98, barRect.center.dy),
      cardW * 0.34,
      8,
      _muted.withValues(alpha: 0.45),
    );
    canvas.drawCircle(
      Offset(barRect.right - 26, barRect.center.dy),
      14,
      Paint()..color = accent,
    );
    final sendIcon = Path()
      ..moveTo(barRect.right - 26, barRect.center.dy - 6)
      ..lineTo(barRect.right - 31, barRect.center.dy)
      ..moveTo(barRect.right - 26, barRect.center.dy - 6)
      ..lineTo(barRect.right - 21, barRect.center.dy)
      ..moveTo(barRect.right - 26, barRect.center.dy - 6)
      ..lineTo(barRect.right - 26, barRect.center.dy + 6);
    canvas.drawPath(
      sendIcon,
      Paint()
        ..color = isDark ? const Color(0xFF09090B) : Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
  }

  void _paintPlusMenu(Canvas canvas, Size size) {
    final cx = size.width / 2;
    final cy = size.height / 2;
    final sheetW = math.min(size.width * 0.78, 280.0);
    final sheetRect = Rect.fromCenter(
      center: Offset(cx, cy),
      width: sheetW,
      height: 152,
    );
    _drawCard(canvas, sheetRect, radius: 18);

    // Drag handle
    _drawPill(canvas, Offset(cx, sheetRect.top + 12), 34, 4, _stroke);

    // Top row: 5 action tiles (Camera, Gallery, Files, Link, Connectors)
    final tileW = (sheetW - 36 - 24) / 5;
    for (var i = 0; i < 5; i++) {
      final isHighlighted = i >= 3;
      final tx = sheetRect.left + 18 + i * (tileW + 6);
      final lift = isHighlighted ? _wave * 3 : 0.0;
      final r = Rect.fromLTWH(tx, sheetRect.top + 28 - lift, tileW, 38);
      _drawCard(
        canvas,
        r,
        radius: 10,
        fill: isHighlighted
            ? accent.withValues(alpha: isDark ? 0.22 : 0.12)
            : _cardAlt,
        border: isHighlighted ? accent.withValues(alpha: 0.65) : _stroke,
      );
      canvas.drawCircle(
        r.center,
        6,
        Paint()..color = isHighlighted ? accent : _muted.withValues(alpha: 0.6),
      );
    }

    // Modes rows
    for (var row = 0; row < 2; row++) {
      final ry = sheetRect.top + 80 + row * 30;
      final rowRect = Rect.fromLTWH(sheetRect.left + 18, ry, sheetW - 36, 22);
      _drawCard(canvas, rowRect, radius: 8, fill: _cardAlt, border: _stroke);
      canvas.drawCircle(
        Offset(rowRect.left + 14, rowRect.center.dy),
        4.5,
        Paint()..color = row == 0 ? accent : _muted,
      );
      _drawPill(
        canvas,
        Offset(rowRect.left + 66, rowRect.center.dy),
        row == 0 ? 78 : 54,
        6,
        _ink.withValues(alpha: 0.72),
      );
      if (row == 1) {
        _drawPill(
          canvas,
          Offset(rowRect.right - 22, rowRect.center.dy),
          18,
          6,
          accent.withValues(alpha: 0.45 + _wave2 * 0.4),
        );
      }
    }
  }

  void _paintResearch(Canvas canvas, Size size) {
    final cx = size.width / 2;
    final cy = size.height / 2;

    // Orbit rings
    canvas.drawCircle(
      Offset(cx, cy),
      66 + _wave * 4,
      Paint()
        ..color = accent.withValues(alpha: 0.16)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4,
    );
    canvas.drawCircle(
      Offset(cx, cy),
      44,
      Paint()
        ..color = accent.withValues(alpha: 0.25)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2,
    );

    // Floating source cards
    final nodes = <Offset>[
      Offset(cx - 88, cy - 34 + _wave * 5),
      Offset(cx + 88, cy - 30 - _wave2 * 5),
      Offset(cx - 78, cy + 40 - _wave2 * 4),
      Offset(cx + 80, cy + 36 + _wave * 4),
    ];
    for (final n in nodes) {
      canvas.drawLine(
        Offset(cx, cy),
        n,
        Paint()
          ..color = accent.withValues(alpha: 0.35)
          ..strokeWidth = 1.4,
      );
      _drawCard(
        canvas,
        Rect.fromCenter(center: n, width: 64, height: 34),
        radius: 10,
      );
      _drawPill(canvas, Offset(n.dx, n.dy - 6), 38, 5, accent.withValues(alpha: 0.55));
      _drawPill(canvas, Offset(n.dx - 4, n.dy + 6), 30, 4, _muted.withValues(alpha: 0.45));
    }

    // Central magnifying glass node
    canvas.drawCircle(Offset(cx, cy), 28, Paint()..color = _card);
    canvas.drawCircle(
      Offset(cx, cy),
      28,
      Paint()
        ..color = accent
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.2,
    );
    final lensCenter = Offset(cx - 2, cy - 2);
    canvas.drawCircle(
      lensCenter,
      10,
      Paint()
        ..color = accent
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.4,
    );
    canvas.drawLine(
      lensCenter + const Offset(7.5, 7.5),
      lensCenter + const Offset(13.5, 13.5),
      Paint()
        ..color = accent
        ..strokeWidth = 2.8
        ..strokeCap = StrokeCap.round,
    );
  }

  void _paintPhotoStudio(Canvas canvas, Size size) {
    final cx = size.width / 2;
    final cy = size.height / 2;

    // Back tilted frame
    canvas.save();
    canvas.translate(cx - 42, cy + 2);
    canvas.rotate(-0.10 + _wave * 0.03);
    _drawCard(
      canvas,
      Rect.fromCenter(center: Offset.zero, width: 106, height: 120),
      radius: 16,
      fill: _cardAlt,
    );
    canvas.restore();

    // Main generated image frame
    final frameRect = Rect.fromCenter(
      center: Offset(cx + 6, cy - 10),
      width: 146,
      height: 112,
    );
    _drawCard(canvas, frameRect, radius: 16, border: accent.withValues(alpha: 0.65));

    // Inner stylized landscape
    final inner = frameRect.deflate(10);
    canvas.save();
    canvas.clipRRect(RRect.fromRectAndRadius(inner, const Radius.circular(10)));
    canvas.drawRect(
      inner,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            accent.withValues(alpha: isDark ? 0.36 : 0.24),
            accent.withValues(alpha: isDark ? 0.12 : 0.07),
          ],
        ).createShader(inner),
    );
    canvas.drawCircle(
      Offset(inner.left + 28, inner.top + 26 + _wave * 3),
      12,
      Paint()..color = accent.withValues(alpha: 0.72),
    );
    final hill1 = Path()
      ..moveTo(inner.left, inner.bottom)
      ..lineTo(inner.left + inner.width * 0.36, inner.bottom - 44)
      ..lineTo(inner.left + inner.width * 0.72, inner.bottom)
      ..close();
    final hill2 = Path()
      ..moveTo(inner.left + inner.width * 0.42, inner.bottom)
      ..lineTo(inner.left + inner.width * 0.78, inner.bottom - 52)
      ..lineTo(inner.right, inner.bottom)
      ..close();
    canvas.drawPath(hill1, Paint()..color = _ink.withValues(alpha: 0.24));
    canvas.drawPath(hill2, Paint()..color = accent.withValues(alpha: 0.48));
    canvas.restore();

    // Aspect ratio pills below
    final ratios = [36.0, 46.0, 34.0];
    var x = cx - 64;
    final y = cy + 66;
    for (var i = 0; i < ratios.length; i++) {
      final active = i == 1;
      _drawPill(
        canvas,
        Offset(x + ratios[i] / 2, y),
        ratios[i],
        18,
        active ? accent : _cardAlt,
      );
      x += ratios[i] + 10;
    }
  }

  void _paintCodeEditor(Canvas canvas, Size size) {
    final cx = size.width / 2;
    final cy = size.height / 2;
    final w = math.min(size.width * 0.84, 320.0);
    final rect = Rect.fromCenter(center: Offset(cx, cy), width: w, height: 146);
    _drawCard(canvas, rect, radius: 16);

    // Top bar inside window
    canvas.drawLine(
      Offset(rect.left, rect.top + 30),
      Offset(rect.right, rect.top + 30),
      Paint()..color = _stroke,
    );
    for (var i = 0; i < 3; i++) {
      canvas.drawCircle(
        Offset(rect.left + 16 + i * 12, rect.top + 15),
        3.5,
        Paint()..color = i == 0 ? accent : _muted.withValues(alpha: 0.45),
      );
    }
    _drawPill(
      canvas,
      Offset(rect.right - 46, rect.top + 15),
      56,
      14,
      accent.withValues(alpha: 0.16),
    );

    // Left: code lines
    final splitX = rect.left + rect.width * 0.54;
    canvas.drawLine(
      Offset(splitX, rect.top + 30),
      Offset(splitX, rect.bottom),
      Paint()..color = _stroke,
    );
    final widths = [0.60, 0.80, 0.52, 0.72, 0.45];
    final codeAreaW = splitX - rect.left - 28;
    for (var i = 0; i < widths.length; i++) {
      final ly = rect.top + 50 + i * 18;
      final isAccentLine = i == 1 || i == 3;
      final pulse = i == 4 ? (0.4 + _wave * 0.6) : 1.0;
      _drawPill(
        canvas,
        Offset(rect.left + 16 + (codeAreaW * widths[i]) / 2, ly),
        codeAreaW * widths[i],
        7,
        (isAccentLine ? accent : _muted).withValues(alpha: 0.55 * pulse),
      );
    }

    // Right: live interactive preview pane
    final previewRect = Rect.fromLTRB(
      splitX + 12,
      rect.top + 44,
      rect.right - 12,
      rect.bottom - 14,
    );
    _drawCard(canvas, previewRect, radius: 10, fill: _cardAlt);
    _drawPill(
      canvas,
      Offset(previewRect.center.dx, previewRect.top + 18),
      previewRect.width * 0.62,
      8,
      _ink.withValues(alpha: 0.75),
    );
    final btnW = previewRect.width * (0.46 + _wave * 0.10);
    _drawPill(
      canvas,
      Offset(previewRect.center.dx, previewRect.bottom - 22),
      btnW,
      18,
      accent,
    );
  }

  void _paintWorkMode(Canvas canvas, Size size) {
    final cx = size.width / 2;
    final cy = size.height / 2;
    final w = math.min(size.width * 0.84, 320.0);

    // Canvas document sheet
    final docRect = Rect.fromCenter(
      center: Offset(cx - 12, cy - 12),
      width: w * 0.76,
      height: 118,
    );
    _drawCard(canvas, docRect, radius: 16);
    _drawPill(
      canvas,
      Offset(docRect.left + 58, docRect.top + 22),
      84,
      9,
      _ink.withValues(alpha: 0.82),
    );
    for (var i = 0; i < 3; i++) {
      final lw = docRect.width * (i == 2 ? 0.52 : 0.76);
      _drawPill(
        canvas,
        Offset(docRect.left + 16 + lw / 2, docRect.top + 46 + i * 16),
        lw,
        6,
        _muted.withValues(alpha: 0.45),
      );
    }

    // Floating Interactive App widget card
    final appRect = Rect.fromCenter(
      center: Offset(cx + w * 0.25, cy - 10 + _wave * 4),
      width: 96,
      height: 76,
    );
    _drawCard(canvas, appRect, radius: 14, border: accent.withValues(alpha: 0.7));
    for (var i = 0; i < 3; i++) {
      final bh = 18.0 + (i == 1 ? 24.0 : (i == 2 ? 12.0 : 8.0)) * (0.7 + _wave * 0.3);
      final bx = appRect.left + 18 + i * 24;
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(bx, appRect.bottom - 14 - bh, 14, bh),
          const Radius.circular(4),
        ),
        Paint()..color = i == 1 ? accent : accent.withValues(alpha: 0.42),
      );
    }

    // Bottom Chat / Canvas / Apps switcher pill
    final navRect = Rect.fromCenter(
      center: Offset(cx, cy + 62),
      width: math.min(w * 0.84, 240),
      height: 30,
    );
    _drawCard(canvas, navRect, radius: 999, fill: _cardAlt);
    final segW = (navRect.width - 8) / 3;
    final activeSeg = (t * 3).floor() % 3;
    _drawPill(
      canvas,
      Offset(navRect.left + 4 + segW * activeSeg + segW / 2, navRect.center.dy),
      segW,
      22,
      accent,
    );
  }

  void _paintTests(Canvas canvas, Size size) {
    final cx = size.width / 2;
    final cy = size.height / 2;

    // Back stacked card
    canvas.save();
    canvas.translate(cx - 8, cy - 4);
    canvas.rotate(-0.07);
    _drawCard(
      canvas,
      Rect.fromCenter(center: Offset.zero, width: 176, height: 112),
      radius: 16,
      fill: _cardAlt,
    );
    canvas.restore();

    // Front quiz card
    final card = Rect.fromCenter(
      center: Offset(cx + 4, cy - 8 - _wave * 3),
      width: 192,
      height: 112,
    );
    _drawCard(canvas, card, radius: 16, border: accent.withValues(alpha: 0.55));
    _drawPill(
      canvas,
      Offset(card.left + 64, card.top + 22),
      96,
      8,
      _ink.withValues(alpha: 0.82),
    );
    for (var i = 0; i < 3; i++) {
      final rowY = card.top + 48 + i * 22;
      final selected = i == 1;
      canvas.drawCircle(
        Offset(card.left + 22, rowY),
        6.5,
        Paint()..color = selected ? accent : _cardAlt,
      );
      _drawPill(
        canvas,
        Offset(card.left + 86, rowY),
        selected ? 98 : 80,
        7,
        selected ? accent.withValues(alpha: 0.65) : _muted.withValues(alpha: 0.4),
      );
    }

    // Score badge
    _drawCard(
      canvas,
      Rect.fromCenter(center: Offset(card.right - 6, card.top + 2), width: 54, height: 26),
      radius: 999,
      fill: accent,
      border: accent,
    );
    _drawPill(
      canvas,
      Offset(card.right - 6, card.top + 2),
      26,
      6,
      isDark ? const Color(0xFF09090B) : Colors.white,
    );

    // Format pills anchored at bottom
    for (var i = 0; i < 3; i++) {
      final px = cx - 64 + i * 64;
      _drawPill(
        canvas,
        Offset(px, cy + 68),
        52,
        18,
        i == 0 ? accent.withValues(alpha: 0.22) : _cardAlt,
      );
    }
  }

  void _paintLearnMode(Canvas canvas, Size size) {
    final cx = size.width / 2;
    final cy = size.height / 2;
    final w = math.min(size.width * 0.84, 320.0);
    final frame = Rect.fromCenter(center: Offset(cx, cy), width: w, height: 140);
    _drawCard(canvas, frame, radius: 16);

    // Collapsible sources column
    final srcW = frame.width * (0.28 + _wave * 0.04);
    final srcRect = Rect.fromLTWH(frame.left + 10, frame.top + 10, srcW, frame.height - 20);
    _drawCard(canvas, srcRect, radius: 11, fill: _cardAlt);
    for (var i = 0; i < 3; i++) {
      final sy = srcRect.top + 20 + i * 28;
      _drawCard(
        canvas,
        Rect.fromLTWH(srcRect.left + 8, sy, srcRect.width - 16, 18),
        radius: 6,
        border: i == 0 ? accent.withValues(alpha: 0.7) : _stroke,
      );
    }

    // Main study studio area
    final bodyX = srcRect.right + 12;
    final bodyW = frame.right - 12 - bodyX;
    _drawPill(
      canvas,
      Offset(bodyX + bodyW * 0.42, frame.top + 26),
      bodyW * 0.76,
      10,
      _ink.withValues(alpha: 0.80),
    );
    _drawPill(
      canvas,
      Offset(bodyX + bodyW * 0.48, frame.top + 48),
      bodyW * 0.88,
      6,
      _muted.withValues(alpha: 0.45),
    );
    _drawPill(
      canvas,
      Offset(bodyX + bodyW * 0.36, frame.top + 64),
      bodyW * 0.64,
      6,
      _muted.withValues(alpha: 0.45),
    );

    // Studio summary cards
    final boxW = (bodyW - 10) / 2;
    for (var i = 0; i < 2; i++) {
      final b = Rect.fromLTWH(
        bodyX + i * (boxW + 10),
        frame.bottom - 52,
        boxW,
        38,
      );
      _drawCard(
        canvas,
        b,
        radius: 10,
        fill: i == 0 ? accent.withValues(alpha: isDark ? 0.22 : 0.12) : _cardAlt,
        border: i == 0 ? accent.withValues(alpha: 0.6) : _stroke,
      );
    }
  }

  void _paintTranslatorVoice(Canvas canvas, Size size) {
    final cx = size.width / 2;
    final cy = size.height / 2;

    // Left language card
    final leftRect = Rect.fromCenter(center: Offset(cx - 76, cy - 18), width: 108, height: 74);
    _drawCard(canvas, leftRect, radius: 14);
    _drawPill(canvas, Offset(leftRect.left + 30, leftRect.top + 20), 34, 14, _cardAlt);
    _drawPill(canvas, Offset(leftRect.center.dx, leftRect.center.dy + 6), 72, 6, _ink.withValues(alpha: 0.65));
    _drawPill(canvas, Offset(leftRect.center.dx - 10, leftRect.center.dy + 20), 52, 6, _muted.withValues(alpha: 0.45));

    // Right language card
    final rightRect = Rect.fromCenter(center: Offset(cx + 76, cy - 18), width: 108, height: 74);
    _drawCard(canvas, rightRect, radius: 14, border: accent.withValues(alpha: 0.65));
    _drawPill(canvas, Offset(rightRect.left + 30, rightRect.top + 20), 34, 14, accent.withValues(alpha: 0.18));
    _drawPill(canvas, Offset(rightRect.center.dx, rightRect.center.dy + 6), 72, 6, accent.withValues(alpha: 0.75));
    _drawPill(canvas, Offset(rightRect.center.dx - 8, rightRect.center.dy + 20), 56, 6, _muted.withValues(alpha: 0.45));

    // Swap circle
    canvas.drawCircle(Offset(cx, cy - 18), 16, Paint()..color = accent);
    canvas.drawLine(
      Offset(cx - 6, cy - 21),
      Offset(cx + 6, cy - 21),
      Paint()
        ..color = isDark ? const Color(0xFF09090B) : Colors.white
        ..strokeWidth = 2
        ..strokeCap = StrokeCap.round,
    );
    canvas.drawLine(
      Offset(cx - 6, cy - 15),
      Offset(cx + 6, cy - 15),
      Paint()
        ..color = isDark ? const Color(0xFF09090B) : Colors.white
        ..strokeWidth = 2
        ..strokeCap = StrokeCap.round,
    );

    // Voice waveform pill below
    final waveRect = Rect.fromCenter(center: Offset(cx, cy + 50), width: 176, height: 38);
    _drawCard(canvas, waveRect, radius: 999);
    const bars = 11;
    for (var i = 0; i < bars; i++) {
      final phase = (t * math.pi * 2) + i * 0.55;
      final h = 6.0 + 16.0 * (0.5 + 0.5 * math.sin(phase));
      final bx = waveRect.center.dx + (i - (bars - 1) / 2) * 11;
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(center: Offset(bx, waveRect.center.dy), width: 4, height: h),
          const Radius.circular(999),
        ),
        Paint()..color = accent.withValues(alpha: 0.45 + 0.55 * (h / 22.0)),
      );
    }
  }

  void _paintConnectorsSync(Canvas canvas, Size size) {
    final cx = size.width / 2;
    final cy = size.height / 2;

    // 3 device cards around cloud hub
    final devices = <Offset>[
      Offset(cx - 94, cy + 32),
      Offset(cx + 94, cy + 32),
      Offset(cx, cy - 58),
    ];
    final labels = <Size>[
      const Size(44, 62), // phone
      const Size(68, 48), // tablet / web
      const Size(94, 30), // MCP connectors pill
    ];

    for (var i = 0; i < devices.length; i++) {
      final d = devices[i];
      canvas.drawLine(
        Offset(cx, cy + 4),
        d,
        Paint()
          ..color = accent.withValues(alpha: 0.45)
          ..strokeWidth = 1.6,
      );
      // Animated sync pulse dot traveling along line
      final pFrac = (t + i * 0.33) % 1.0;
      final dotPos = Offset.lerp(d, Offset(cx, cy + 4), pFrac)!;
      canvas.drawCircle(dotPos, 3.2, Paint()..color = accent);

      _drawCard(
        canvas,
        Rect.fromCenter(
          center: d,
          width: labels[i].width,
          height: labels[i].height,
        ),
        radius: i == 2 ? 999 : 10,
      );
      _drawPill(
        canvas,
        d,
        labels[i].width * 0.56,
        6,
        i == 2 ? accent.withValues(alpha: 0.65) : _muted.withValues(alpha: 0.5),
      );
    }

    // Center Cloud Firestore hub
    canvas.drawCircle(
      Offset(cx, cy + 8),
      32 + _wave * 4,
      Paint()..color = accent.withValues(alpha: 0.14),
    );
    canvas.drawCircle(Offset(cx, cy + 8), 26, Paint()..color = _card);
    canvas.drawCircle(
      Offset(cx, cy + 8),
      26,
      Paint()
        ..color = accent
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.2,
    );
    // Stylized cloud glyph
    final cloud = Path()
      ..moveTo(cx - 10, cy + 14)
      ..lineTo(cx + 10, cy + 14)
      ..arcToPoint(
        Offset(cx + 9, cy + 3),
        radius: const Radius.circular(5.5),
        clockwise: false,
      )
      ..arcToPoint(
        Offset(cx - 6, cy + 2),
        radius: const Radius.circular(7.5),
        clockwise: false,
      )
      ..arcToPoint(
        Offset(cx - 10, cy + 14),
        radius: const Radius.circular(6),
        clockwise: false,
      )
      ..close();
    canvas.drawPath(cloud, Paint()..color = accent.withValues(alpha: 0.85));
  }

  @override
  bool shouldRepaint(covariant _SlideIllustrationPainter oldDelegate) {
    return oldDelegate.t != t ||
        oldDelegate.kind != kind ||
        oldDelegate.isDark != isDark ||
        oldDelegate.accent != accent;
  }
}
