import 'package:flutter/material.dart';

import 'oa_theme_tokens.dart';

const List<int> oaAccentOptions = <int>[
  0xFF000000,
  0xFF1565C0,
  0xFF2E7D32,
  0xFF6A1B9A,
  0xFFEF6C00,
  0xFF00897B,
];

oaAccentColorFromValue(int value) {
  switch (value) {
    case 0xFF1565C0:
      return Colors.indigoAccent.shade700;
    case 0xFF2E7D32:
      return Colors.teal.shade700;
    case 0xFF6A1B9A:
      return Colors.deepPurpleAccent.shade700;
    case 0xFFEF6C00:
      return Colors.amber.shade900;
    case 0xFF00897B:
      return Colors.cyan.shade800;
    case 0xFF000000:
    default:
      return Colors.black;
  }
}

const List<String> oaGradientPresets = <String>[
  'aurora',
  'sunset',
  'ocean',
  'midnight',
];

BoxDecoration buildGradientDecoration(String preset, Brightness brightness) {
  final isDark = brightness == Brightness.dark;
  final colors = switch (preset) {
    'sunset' => isDark
        ? const [Color(0xFF1F1224), Color(0xFF2D162C), Color(0xFF141824)]
        : const [Color(0xFFFFEFE6), Color(0xFFFCE3EC), Color(0xFFEAF0FF)],
    'ocean' => isDark
        ? const [Color(0xFF0B192C), Color(0xFF11293E), Color(0xFF0A141E)]
        : const [Color(0xFFE3F4FD), Color(0xFFDFF6F0), Color(0xFFEEF2FF)],
    'midnight' => isDark
        ? const [Color(0xFF0B1020), Color(0xFF161D36), Color(0xFF090D16)]
        : const [Color(0xFFE9ECFF), Color(0xFFF1E8FF), Color(0xFFE4F1FF)],
    _ => isDark
        ? const [Color(0xFF0E1726), Color(0xFF16243B), Color(0xFF101826)]
        : const [Color(0xFFE8F1FF), Color(0xFFF2ECFF), Color(0xFFE9FBF6)],
  };
  return BoxDecoration(
    gradient: LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: colors,
    ),
  );
}

ThemeData buildLightTheme({seedColor, bool gradientEnabled = false}) {
  return _buildTheme(
    brightness: Brightness.light,
    accentColor: seedColor ?? oaAccentColorFromValue(0xFF000000),
    gradientEnabled: gradientEnabled,
  );
}

ThemeData buildDarkTheme({seedColor, bool gradientEnabled = false}) {
  return _buildTheme(
    brightness: Brightness.dark,
    accentColor: seedColor ?? oaAccentColorFromValue(0xFF000000),
    gradientEnabled: gradientEnabled,
  );
}

ThemeData _buildTheme({
  required Brightness brightness,
  required accentColor,
  bool gradientEnabled = false,
}) {
  final isDark = brightness == Brightness.dark;
  const baseRadius = 24.0;
  final colorScheme = isDark
      ? _darkColorScheme(accentColor)
      : _lightColorScheme(accentColor);

  final border = BorderSide(color: colorScheme.outlineVariant);
  final strongBorder = BorderSide(color: colorScheme.outline);
  final buttonShape = RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(baseRadius),
  );
  final cardShape = RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(baseRadius),
    side: border,
  );
  final inputBorder = OutlineInputBorder(
    borderRadius: BorderRadius.circular(baseRadius),
    borderSide: border,
  );
  final focusedInputBorder = OutlineInputBorder(
    borderRadius: BorderRadius.circular(baseRadius),
    borderSide: BorderSide(color: colorScheme.primary, width: 1.4),
  );
  final textTheme =
      (isDark ? Typography.whiteMountainView : Typography.blackMountainView)
          .apply(
            bodyColor: colorScheme.onSurface,
            displayColor: colorScheme.onSurface,
          );

  return ThemeData(
    useMaterial3: false,
    brightness: brightness,
    colorScheme: colorScheme,
    textTheme: textTheme,
    visualDensity: VisualDensity.standard,
    iconTheme: IconThemeData(
      size: 20,
      fill: 1,
      weight: 520,
      grade: 40,
      opticalSize: 24,
      color: colorScheme.onSurfaceVariant,
    ),
    primaryIconTheme: IconThemeData(
      size: 20,
      fill: 1,
      weight: 560,
      grade: 60,
      opticalSize: 24,
      color: colorScheme.onPrimary,
    ),
    scaffoldBackgroundColor: gradientEnabled ? Colors.transparent : colorScheme.surface,
    canvasColor: colorScheme.surface,
    cardColor: gradientEnabled
        ? colorScheme.surfaceContainerLowest.withValues(alpha: 0.90)
        : colorScheme.surfaceContainerLowest,
    applyElevationOverlayColor: false,
    splashFactory: NoSplash.splashFactory,
    splashColor: Colors.transparent,
    highlightColor: Colors.transparent,
    hoverColor: colorScheme.onSurface.withValues(alpha: 0.04),
    focusColor: colorScheme.primary.withValues(alpha: 0.12),
    appBarTheme: AppBarTheme(
      centerTitle: false,
      elevation: 0,
      scrolledUnderElevation: 0,
      backgroundColor: colorScheme.surfaceContainerLowest,
      foregroundColor: colorScheme.onSurface,
      surfaceTintColor: Colors.transparent,
      titleTextStyle: textTheme.titleMedium?.copyWith(
        color: colorScheme.onSurface,
      ),
    ),
    cardTheme: CardThemeData(
      elevation: 0,
      margin: EdgeInsets.zero,
      color: gradientEnabled
          ? colorScheme.surfaceContainerLowest.withValues(alpha: 0.90)
          : colorScheme.surfaceContainerLowest,
      surfaceTintColor: Colors.transparent,
      shape: cardShape,
    ),
    drawerTheme: DrawerThemeData(
      backgroundColor: colorScheme.surfaceContainerLowest,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(baseRadius),
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: colorScheme.surfaceContainerLowest,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      shape: cardShape,
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: colorScheme.surfaceContainerLowest,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      modalElevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(baseRadius),
        side: border,
      ),
      dragHandleColor: colorScheme.outline,
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: colorScheme.surfaceContainerLowest,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(baseRadius),
        side: border,
      ),
    ),
    navigationRailTheme: NavigationRailThemeData(
      minWidth: 76,
      minExtendedWidth: 286,
      selectedLabelTextStyle: TextStyle(color: colorScheme.primary),
      unselectedLabelTextStyle: TextStyle(color: colorScheme.onSurfaceVariant),
      backgroundColor: colorScheme.surfaceContainerLowest,
      indicatorColor: colorScheme.primaryContainer,
      indicatorShape: buttonShape,
      selectedIconTheme: IconThemeData(color: colorScheme.primary),
      unselectedIconTheme: IconThemeData(color: colorScheme.onSurfaceVariant),
    ),
    navigationDrawerTheme: NavigationDrawerThemeData(
      backgroundColor: colorScheme.surfaceContainerLowest,
      indicatorColor: colorScheme.primaryContainer,
      indicatorShape: buttonShape,
      tileHeight: 48,
      labelTextStyle: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.selected)) {
          return TextStyle(color: colorScheme.primary);
        }
        return TextStyle(color: colorScheme.onSurfaceVariant);
      }),
    ),
    listTileTheme: ListTileThemeData(
      shape: buttonShape,
      iconColor: colorScheme.onSurfaceVariant,
      textColor: colorScheme.onSurface,
      selectedColor: colorScheme.primary,
      selectedTileColor: colorScheme.primaryContainer,
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: colorScheme.surfaceContainerLowest,
      hintStyle: TextStyle(color: colorScheme.onSurfaceVariant),
      labelStyle: TextStyle(color: colorScheme.onSurfaceVariant),
      floatingLabelStyle: TextStyle(color: colorScheme.primary),
      border: inputBorder,
      enabledBorder: inputBorder,
      focusedBorder: focusedInputBorder,
      errorBorder: inputBorder.copyWith(
        borderSide: BorderSide(color: colorScheme.error),
      ),
      focusedErrorBorder: focusedInputBorder.copyWith(
        borderSide: BorderSide(color: colorScheme.error, width: 1.5),
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 13, vertical: 13),
      isDense: true,
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        elevation: 0,
        backgroundColor: colorScheme.primary,
        foregroundColor: colorScheme.onPrimary,
        disabledBackgroundColor: colorScheme.surfaceContainerHighest,
        disabledForegroundColor: colorScheme.onSurfaceVariant,
        shape: buttonShape,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        elevation: 0,
        foregroundColor: colorScheme.onSurface,
        backgroundColor: colorScheme.surfaceContainerLowest,
        disabledForegroundColor: colorScheme.onSurfaceVariant,
        shape: buttonShape,
        side: strongBorder,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: colorScheme.primary,
        shape: buttonShape,
      ),
    ),
    iconButtonTheme: IconButtonThemeData(
      style: ButtonStyle(
        shape: WidgetStatePropertyAll(buttonShape),
        foregroundColor: WidgetStatePropertyAll(colorScheme.onSurface),
        overlayColor: WidgetStatePropertyAll(
          colorScheme.primary.withValues(alpha: 0.08),
        ),
      ),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: ButtonStyle(
        backgroundColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return colorScheme.primary;
          }
          return colorScheme.surfaceContainerLowest;
        }),
        foregroundColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return colorScheme.onPrimary;
          }
          return colorScheme.onSurface;
        }),
        shape: WidgetStatePropertyAll(buttonShape),
        side: WidgetStatePropertyAll(strongBorder),
      ),
    ),
    chipTheme: ChipThemeData(
      color: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.selected)) {
          return colorScheme.primary;
        }
        if (states.contains(WidgetState.disabled)) {
          return colorScheme.surfaceContainerHigh;
        }
        return colorScheme.surfaceContainerLowest;
      }),
      backgroundColor: colorScheme.surfaceContainerLowest,
      disabledColor: colorScheme.surfaceContainerHigh,
      selectedColor: colorScheme.primary,
      secondarySelectedColor: colorScheme.primary,
      surfaceTintColor: Colors.transparent,
      checkmarkColor: colorScheme.onPrimary,
      labelStyle: TextStyle(color: colorScheme.onSurface),
      secondaryLabelStyle: TextStyle(color: colorScheme.onPrimary),
      brightness: brightness,
      side: border,
      shape: buttonShape,
      elevation: 0,
      pressElevation: 0,
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
    ),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: colorScheme.inverseSurface,
      contentTextStyle: TextStyle(color: colorScheme.onInverseSurface),
      behavior: SnackBarBehavior.floating,
      elevation: 0,
      shape: buttonShape,
    ),
    dividerTheme: DividerThemeData(color: colorScheme.outlineVariant),
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      elevation: 0,
      highlightElevation: 0,
      backgroundColor: colorScheme.primary,
      foregroundColor: colorScheme.onPrimary,
      shape: buttonShape,
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(
      color: colorScheme.primary,
      circularTrackColor: colorScheme.surfaceContainerHighest,
      linearTrackColor: colorScheme.surfaceContainerHighest,
    ),
    extensions: <ThemeExtension<dynamic>>[
      OaThemeTokens(
        sidebarCollapsedWidth: 76,
        sidebarExpandedWidth: 286,
        roundedRadius: baseRadius,
        pillRadius: baseRadius,
        surfaceMuted: isDark ? 0xFF18181B : 0xFFF4F4F5,
        surfaceStrong: isDark ? 0xFF27272A : 0xFFE4E4E7,
        headerSurface: isDark ? 0xFF09090B : 0xFFFFFFFF,
        pageSurface: isDark ? 0xFF09090B : 0xFFFFFFFF,
        subtleBorder: isDark ? 0xFF27272A : 0xFFE4E4E7,
      ),
    ],
  );
}

ColorScheme _lightColorScheme(accentColor) {
  final primary = _accentForBrightness(accentColor, Brightness.light);
  return ColorScheme.light(
    primary: primary,
    onPrimary: _onAccent(primary),
    primaryContainer: Colors.grey.shade200,
    onPrimaryContainer: Colors.black,
    secondary: Colors.grey.shade900,
    onSecondary: Colors.white,
    secondaryContainer: Colors.grey.shade200,
    onSecondaryContainer: Colors.black,
    tertiary: Colors.cyan.shade800,
    onTertiary: Colors.white,
    tertiaryContainer: Colors.cyan.shade50,
    onTertiaryContainer: Colors.cyan.shade900,
    error: Colors.red.shade800,
    onError: Colors.white,
    errorContainer: Colors.red.shade50,
    onErrorContainer: Colors.red.shade900,
    surface: const Color(0xFFFFFFFF),
    onSurface: const Color(0xFF09090B),
    surfaceDim: const Color(0xFFF4F4F5),
    surfaceBright: const Color(0xFFFFFFFF),
    surfaceContainerLowest: const Color(0xFFFFFFFF),
    surfaceContainerLow: const Color(0xFFFFFFFF),
    surfaceContainer: const Color(0xFFFFFFFF),
    surfaceContainerHigh: const Color(0xFFF4F4F5),
    surfaceContainerHighest: const Color(0xFFE4E4E7),
    onSurfaceVariant: const Color(0xFF52525B),
    outline: const Color(0xFF71717A),
    outlineVariant: const Color(0xFFE4E4E7),
    shadow: Colors.black,
    scrim: Colors.black,
    inverseSurface: Colors.grey.shade900,
    onInverseSurface: Colors.white,
    inversePrimary: primary,
    surfaceTint: Colors.transparent,
  );
}

ColorScheme _darkColorScheme(accentColor) {
  final primary = _accentForBrightness(accentColor, Brightness.dark);
  return ColorScheme.dark(
    primary: primary,
    onPrimary: _onAccent(primary),
    primaryContainer: Colors.grey.shade800,
    onPrimaryContainer: Colors.white,
    secondary: Colors.grey.shade200,
    onSecondary: Colors.black,
    secondaryContainer: Colors.grey.shade800,
    onSecondaryContainer: Colors.white,
    tertiary: Colors.cyan.shade200,
    onTertiary: Colors.cyan.shade900,
    tertiaryContainer: Colors.cyan.shade900,
    onTertiaryContainer: Colors.cyan.shade50,
    error: Colors.red.shade300,
    onError: Colors.black,
    errorContainer: Colors.red.shade900,
    onErrorContainer: Colors.red.shade50,
    surface: const Color(0xFF09090B),
    onSurface: const Color(0xFFFAFAFA),
    surfaceDim: const Color(0xFF09090B),
    surfaceBright: const Color(0xFF27272A),
    surfaceContainerLowest: const Color(0xFF09090B),
    surfaceContainerLow: const Color(0xFF111114),
    surfaceContainer: const Color(0xFF141418),
    surfaceContainerHigh: const Color(0xFF18181B),
    surfaceContainerHighest: const Color(0xFF27272A),
    onSurfaceVariant: const Color(0xFFA1A1AA),
    outline: const Color(0xFF52525B),
    outlineVariant: const Color(0xFF27272A),
    shadow: Colors.black,
    scrim: Colors.black,
    inverseSurface: Colors.white,
    onInverseSurface: Colors.black,
    inversePrimary: primary,
    surfaceTint: Colors.transparent,
  );
}

_accentForBrightness(accent, Brightness brightness) {
  if (brightness == Brightness.light) {
    return _isNearWhite(accent) ? Colors.black : accent;
  }
  return _isNearBlack(accent) ? Colors.white : accent;
}

_onAccent(accent) {
  return ThemeData.estimateBrightnessForColor(accent) == Brightness.dark
      ? Colors.white
      : Colors.black;
}

bool _isNearBlack(color) => color.computeLuminance() < 0.04;

bool _isNearWhite(color) => color.computeLuminance() > 0.92;
