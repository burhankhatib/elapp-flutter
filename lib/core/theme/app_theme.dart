import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:google_fonts/google_fonts.dart';

import 'app_tokens.dart';

class AppTheme {
  const AppTheme._();

  static ThemeData light({required bool isArabic}) =>
      _build(tokens: ElAppColors.light, isArabic: isArabic);

  static ThemeData dark({required bool isArabic}) =>
      _build(tokens: ElAppColors.dark, isArabic: isArabic);

  static ThemeData _build({
    required ElAppColors tokens,
    required bool isArabic,
  }) {
    final brightness = tokens.isDark ? Brightness.dark : Brightness.light;
    final baseScheme = ColorScheme(
      brightness: brightness,
      primary: tokens.primaryCyan,
      onPrimary: tokens.primaryForeground,
      secondary: tokens.brandGradientVia,
      onSecondary: Colors.white,
      tertiary: tokens.brandGradientEnd,
      onTertiary: Colors.white,
      error: tokens.danger,
      onError: Colors.white,
      surface: tokens.card,
      onSurface: tokens.foreground,
      onSurfaceVariant: tokens.mutedForeground,
      outline: tokens.border,
      outlineVariant: tokens.border.withValues(alpha: 0.65),
      surfaceContainerLowest: tokens.background,
      surfaceContainerLow: tokens.surfaceLow,
      surfaceContainer: tokens.surfaceContainer,
      surfaceContainerHigh: tokens.surfaceHigh,
      surfaceContainerHighest: tokens.surfaceHigh,
    );

    final baseTextTheme = ThemeData(brightness: brightness).textTheme;
    TextTheme textTheme;
    try {
      textTheme = isArabic
          ? GoogleFonts.notoNaskhArabicTextTheme(baseTextTheme)
          : GoogleFonts.plusJakartaSansTextTheme(baseTextTheme);
    } catch (_) {
      textTheme = baseTextTheme;
    }

    textTheme = textTheme.apply(
      bodyColor: tokens.foreground,
      displayColor: tokens.foreground,
    );

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: baseScheme,
      scaffoldBackgroundColor: tokens.background,
      canvasColor: tokens.background,
      dividerColor: tokens.border,
      splashFactory: InkSparkle.splashFactory,
      cupertinoOverrideTheme: CupertinoThemeData(
        brightness: brightness,
        primaryColor: tokens.primaryCyan,
        scaffoldBackgroundColor: tokens.background,
        barBackgroundColor: tokens.glassBackground,
      ),
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: {
          TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
          TargetPlatform.macOS: CupertinoPageTransitionsBuilder(),
          TargetPlatform.android: FadeForwardsPageTransitionsBuilder(),
        },
      ),
      textTheme: textTheme,
      appBarTheme: AppBarTheme(
        elevation: 0,
        scrolledUnderElevation: 0,
        backgroundColor: tokens.background.withValues(alpha: 0.88),
        foregroundColor: tokens.foreground,
        surfaceTintColor: Colors.transparent,
        centerTitle: false,
        titleTextStyle: textTheme.titleMedium?.copyWith(
          fontWeight: FontWeight.w700,
          color: tokens.foreground,
          fontSize: 17,
        ),
      ),
      cardTheme: CardThemeData(
        color: tokens.card,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(color: tokens.border),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: tokens.surfaceLow,
        hintStyle: TextStyle(color: tokens.mutedForeground, fontSize: 14.5),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 14,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide(color: tokens.border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide(color: tokens.border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide(color: tokens.primaryCyan, width: 1.5),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide(color: tokens.danger),
        ),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: tokens.card,
        surfaceTintColor: Colors.transparent,
        modalBackgroundColor: tokens.card,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: tokens.surfaceLow,
        selectedColor: tokens.primaryCyan.withValues(alpha: 0.16),
        side: BorderSide(color: tokens.border),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
        ),
        labelStyle: TextStyle(
          color: tokens.foreground,
          fontSize: 13,
          fontWeight: FontWeight.w600,
        ),
      ),
      extensions: [tokens],
    );
  }
}
