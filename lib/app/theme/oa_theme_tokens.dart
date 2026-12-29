import 'package:flutter/material.dart';

@immutable
class OaThemeTokens extends ThemeExtension<OaThemeTokens> {
  const OaThemeTokens({
    required this.sidebarCollapsedWidth,
    required this.sidebarExpandedWidth,
    required this.roundedRadius,
    required this.pillRadius,
    required this.surfaceMuted,
    required this.surfaceStrong,
    this.headerSurface = 0xFFFFFFFF,
    this.pageSurface = 0xFFFFFFFF,
    this.subtleBorder = 0xFFE4E4E7,
  });

  final double sidebarCollapsedWidth;
  final double sidebarExpandedWidth;
  final double roundedRadius;
  final double pillRadius;
  final int surfaceMuted;
  final int surfaceStrong;
  final int headerSurface;
  final int pageSurface;
  final int subtleBorder;

  Color get headerColor => Color(headerSurface);
  Color get pageColor => Color(pageSurface);
  Color get borderColor => Color(subtleBorder);

  @override
  OaThemeTokens copyWith({
    double? sidebarCollapsedWidth,
    double? sidebarExpandedWidth,
    double? roundedRadius,
    double? pillRadius,
    int? surfaceMuted,
    int? surfaceStrong,
    int? headerSurface,
    int? pageSurface,
    int? subtleBorder,
  }) {
    return OaThemeTokens(
      sidebarCollapsedWidth:
          sidebarCollapsedWidth ?? this.sidebarCollapsedWidth,
      sidebarExpandedWidth: sidebarExpandedWidth ?? this.sidebarExpandedWidth,
      roundedRadius: roundedRadius ?? this.roundedRadius,
      pillRadius: pillRadius ?? this.pillRadius,
      surfaceMuted: surfaceMuted ?? this.surfaceMuted,
      surfaceStrong: surfaceStrong ?? this.surfaceStrong,
      headerSurface: headerSurface ?? this.headerSurface,
      pageSurface: pageSurface ?? this.pageSurface,
      subtleBorder: subtleBorder ?? this.subtleBorder,
    );
  }

  @override
  OaThemeTokens lerp(ThemeExtension<OaThemeTokens>? other, double t) {
    if (other is! OaThemeTokens) {
      return this;
    }

    return OaThemeTokens(
      sidebarCollapsedWidth: lerpDouble(
        sidebarCollapsedWidth,
        other.sidebarCollapsedWidth,
        t,
      ),
      sidebarExpandedWidth: lerpDouble(
        sidebarExpandedWidth,
        other.sidebarExpandedWidth,
        t,
      ),
      roundedRadius: lerpDouble(roundedRadius, other.roundedRadius, t),
      pillRadius: lerpDouble(pillRadius, other.pillRadius, t),
      surfaceMuted: t < 0.5 ? surfaceMuted : other.surfaceMuted,
      surfaceStrong: t < 0.5 ? surfaceStrong : other.surfaceStrong,
      headerSurface: t < 0.5 ? headerSurface : other.headerSurface,
      pageSurface: t < 0.5 ? pageSurface : other.pageSurface,
      subtleBorder: t < 0.5 ? subtleBorder : other.subtleBorder,
    );
  }

  static double lerpDouble(double a, double b, double t) => a + (b - a) * t;
}
