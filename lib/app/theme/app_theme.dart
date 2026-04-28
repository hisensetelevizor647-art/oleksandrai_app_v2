import 'package:flutter/material.dart';

import 'oa_theme_tokens.dart';

ThemeData buildLightTheme({ColorScheme? dynamicScheme, Color? seedColor}) {
  return _buildTheme(
    brightness: Brightness.light,
    dynamicScheme: dynamicScheme,
    seedColor: seedColor,
  );
}

ThemeData buildDarkTheme({ColorScheme? dynamicScheme, Color? seedColor}) {
  return _buildTheme(
    brightness: Brightness.dark,
    dynamicScheme: dynamicScheme,
    seedColor: seedColor,
  );
}

ThemeData _buildTheme({
  required Brightness brightness,
  ColorScheme? dynamicScheme,
  Color? seedColor,
}) {
  final fallbackScheme = ColorScheme.fromSeed(
    seedColor: seedColor ?? Colors.black,
    brightness: brightness,
    dynamicSchemeVariant: DynamicSchemeVariant.tonalSpot,
  );
  final colorScheme = dynamicScheme == null
      ? fallbackScheme
      : ColorScheme.fromSeed(
          seedColor: seedColor ?? dynamicScheme.primary,
          brightness: brightness,
        );
  final isDark = brightness == Brightness.dark;
  const baseRadius = 16.0;

  final inputBorder = OutlineInputBorder(
    borderRadius: BorderRadius.circular(baseRadius),
    borderSide: BorderSide(color: colorScheme.outlineVariant),
  );
  final focusedInputBorder = OutlineInputBorder(
    borderRadius: BorderRadius.circular(baseRadius),
    borderSide: BorderSide(color: colorScheme.primary, width: 1.4),
  );

  return ThemeData(
    useMaterial3: true,
    brightness: brightness,
    colorScheme: colorScheme,
    visualDensity: VisualDensity.standard,
    scaffoldBackgroundColor: colorScheme.surface,
    appBarTheme: AppBarTheme(
      centerTitle: false,
      elevation: 0,
      scrolledUnderElevation: 1,
      backgroundColor: colorScheme.surface,
      surfaceTintColor: colorScheme.surfaceTint,
      titleTextStyle: TextStyle(
        color: colorScheme.onSurface,
        fontSize: 19,
        letterSpacing: 0.15,
      ),
    ),
    cardTheme: CardThemeData(
      elevation: 0,
      margin: EdgeInsets.zero,
      color: colorScheme.surfaceContainerLow,
      surfaceTintColor: colorScheme.surfaceTint,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(
          color: colorScheme.outlineVariant.withValues(alpha: 0.7),
        ),
      ),
    ),
    drawerTheme: DrawerThemeData(
      backgroundColor: colorScheme.surfaceContainerLow,
      surfaceTintColor: colorScheme.surfaceTint,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
    ),
    navigationRailTheme: NavigationRailThemeData(
      minWidth: 76,
      minExtendedWidth: 286,
      selectedLabelTextStyle: TextStyle(
        color: colorScheme.onSecondaryContainer,
      ),
      unselectedLabelTextStyle: TextStyle(color: colorScheme.onSurfaceVariant),
      backgroundColor: colorScheme.surfaceContainerLow,
      indicatorColor: colorScheme.secondaryContainer,
      selectedIconTheme: IconThemeData(color: colorScheme.onSecondaryContainer),
      unselectedIconTheme: IconThemeData(color: colorScheme.onSurfaceVariant),
    ),
    navigationDrawerTheme: NavigationDrawerThemeData(
      backgroundColor: colorScheme.surfaceContainerLow,
      indicatorColor: colorScheme.secondaryContainer,
      tileHeight: 52,
      labelTextStyle: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.selected)) {
          return TextStyle(color: colorScheme.onSecondaryContainer);
        }
        return TextStyle(color: colorScheme.onSurfaceVariant);
      }),
    ),
    listTileTheme: ListTileThemeData(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      iconColor: colorScheme.onSurfaceVariant,
      textColor: colorScheme.onSurface,
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: colorScheme.surfaceContainerHighest.withValues(alpha: 0.35),
      hintStyle: TextStyle(color: colorScheme.onSurfaceVariant),
      border: inputBorder,
      enabledBorder: inputBorder,
      focusedBorder: focusedInputBorder,
      errorBorder: inputBorder.copyWith(
        borderSide: BorderSide(color: colorScheme.error),
      ),
      focusedErrorBorder: focusedInputBorder.copyWith(
        borderSide: BorderSide(color: colorScheme.error, width: 1.5),
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      isDense: true,
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        side: BorderSide(color: colorScheme.outlineVariant),
      ),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: ButtonStyle(
        shape: WidgetStatePropertyAll(
          RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        ),
        side: WidgetStatePropertyAll(
          BorderSide(color: colorScheme.outlineVariant),
        ),
      ),
    ),
    chipTheme: ChipThemeData.fromDefaults(
      secondaryColor: colorScheme.secondaryContainer,
      brightness: brightness,
      labelStyle: TextStyle(color: colorScheme.onSurface),
    ),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: colorScheme.inverseSurface,
      contentTextStyle: TextStyle(color: colorScheme.onInverseSurface),
      behavior: SnackBarBehavior.floating,
    ),
    dividerTheme: DividerThemeData(
      color: colorScheme.outlineVariant.withValues(alpha: 0.55),
    ),
    extensions: <ThemeExtension<dynamic>>[
      OaThemeTokens(
        sidebarCollapsedWidth: 76,
        sidebarExpandedWidth: 286,
        roundedRadius: baseRadius,
        pillRadius: 999,
        surfaceMuted: isDark ? 0xFF1E232B : 0xFFF0F2F8,
        surfaceStrong: isDark ? 0xFF2A2F38 : 0xFFE7EAF3,
      ),
    ],
  );
}
