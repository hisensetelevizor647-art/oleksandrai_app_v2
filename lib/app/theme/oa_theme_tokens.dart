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
  });

  final double sidebarCollapsedWidth;
  final double sidebarExpandedWidth;
  final double roundedRadius;
  final double pillRadius;
  final int surfaceMuted;
  final int surfaceStrong;

  @override
  OaThemeTokens copyWith({
    double? sidebarCollapsedWidth,
    double? sidebarExpandedWidth,
    double? roundedRadius,
    double? pillRadius,
    int? surfaceMuted,
    int? surfaceStrong,
  }) {
    return OaThemeTokens(
      sidebarCollapsedWidth:
          sidebarCollapsedWidth ?? this.sidebarCollapsedWidth,
      sidebarExpandedWidth: sidebarExpandedWidth ?? this.sidebarExpandedWidth,
      roundedRadius: roundedRadius ?? this.roundedRadius,
      pillRadius: pillRadius ?? this.pillRadius,
      surfaceMuted: surfaceMuted ?? this.surfaceMuted,
      surfaceStrong: surfaceStrong ?? this.surfaceStrong,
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
    );
  }

  static double lerpDouble(double a, double b, double t) => a + (b - a) * t;
}
