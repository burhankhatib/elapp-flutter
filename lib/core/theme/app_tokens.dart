import 'package:material_ui/material_ui.dart';

/// Semantic brand, surface, glass, and gradient tokens ported from EL App's `app/globals.css`.
@immutable
class ElAppColors extends ThemeExtension<ElAppColors> {
  const ElAppColors({
    required this.isDark,
    required this.background,
    required this.foreground,
    required this.card,
    required this.surfaceLow,
    required this.surfaceContainer,
    required this.surfaceHigh,
    required this.muted,
    required this.mutedForeground,
    required this.border,
    required this.primaryCyan,
    required this.primaryForeground,
    required this.brandGradientStart,
    required this.brandGradientVia,
    required this.brandGradientEnd,
    required this.glassBackground,
    required this.glassBorder,
    required this.userBubble,
    required this.userBubbleForeground,
    required this.aiBubble,
    required this.danger,
    required this.success,
    required this.warning,
  });

  final bool isDark;
  final Color background;
  final Color foreground;
  final Color card;
  final Color surfaceLow;
  final Color surfaceContainer;
  final Color surfaceHigh;
  final Color muted;
  final Color mutedForeground;
  final Color border;
  final Color primaryCyan;
  final Color primaryForeground;
  final Color brandGradientStart;
  final Color brandGradientVia;
  final Color brandGradientEnd;
  final Color glassBackground;
  final Color glassBorder;
  final Color userBubble;
  final Color userBubbleForeground;
  final Color aiBubble;
  final Color danger;
  final Color success;
  final Color warning;

  LinearGradient get brandGradient => LinearGradient(
        colors: [brandGradientStart, brandGradientVia, brandGradientEnd],
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
      );

  LinearGradient get subtleHeroGlow => LinearGradient(
        colors: [
          primaryCyan.withValues(alpha: isDark ? 0.14 : 0.09),
          brandGradientVia.withValues(alpha: isDark ? 0.10 : 0.06),
          Colors.transparent,
        ],
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
      );

  static const ElAppColors light = ElAppColors(
    isDark: false,
    background: Color(0xFFFAFAFA),
    foreground: Color(0xFF09090B),
    card: Color(0xFFFFFFFF),
    surfaceLow: Color(0xFFF2F4F8),
    surfaceContainer: Color(0xFFECEEF3),
    surfaceHigh: Color(0xFFE6E8EE),
    muted: Color(0xFFF4F4F5),
    mutedForeground: Color(0xFF52525B),
    border: Color(0xFFE4E4E7),
    primaryCyan: Color(0xFF0891B2),
    primaryForeground: Color(0xFFFFFFFF),
    brandGradientStart: Color(0xFF0891B2),
    brandGradientVia: Color(0xFF4F46E5),
    brandGradientEnd: Color(0xFF7C3AED),
    glassBackground: Color(0xE0FFFFFF),
    glassBorder: Color(0x14000000),
    userBubble: Color(0xFF0891B2),
    userBubbleForeground: Color(0xFFFFFFFF),
    aiBubble: Color(0xFFFFFFFF),
    danger: Color(0xFFDC2626),
    success: Color(0xFF059669),
    warning: Color(0xFFD97706),
  );

  static const ElAppColors dark = ElAppColors(
    isDark: true,
    background: Color(0xFF09090B),
    foreground: Color(0xFFFAFAFA),
    card: Color(0xFF12141A),
    surfaceLow: Color(0xFF161920),
    surfaceContainer: Color(0xFF1B1F27),
    surfaceHigh: Color(0xFF252A34),
    muted: Color(0xFF18181B),
    mutedForeground: Color(0xFFA1A1AA),
    border: Color(0xFF27272A),
    primaryCyan: Color(0xFF22D3EE),
    primaryForeground: Color(0xFF09090B),
    brandGradientStart: Color(0xFF22D3EE),
    brandGradientVia: Color(0xFF818CF8),
    brandGradientEnd: Color(0xFFA855F7),
    glassBackground: Color(0xB80E1015),
    glassBorder: Color(0x16FFFFFF),
    userBubble: Color(0xFF0891B2),
    userBubbleForeground: Color(0xFFFFFFFF),
    aiBubble: Color(0xFF14171F),
    danger: Color(0xFFEF4444),
    success: Color(0xFF10B981),
    warning: Color(0xFFF59E0B),
  );

  @override
  ElAppColors copyWith({
    bool? isDark,
    Color? background,
    Color? foreground,
    Color? card,
    Color? surfaceLow,
    Color? surfaceContainer,
    Color? surfaceHigh,
    Color? muted,
    Color? mutedForeground,
    Color? border,
    Color? primaryCyan,
    Color? primaryForeground,
    Color? brandGradientStart,
    Color? brandGradientVia,
    Color? brandGradientEnd,
    Color? glassBackground,
    Color? glassBorder,
    Color? userBubble,
    Color? userBubbleForeground,
    Color? aiBubble,
    Color? danger,
    Color? success,
    Color? warning,
  }) {
    return ElAppColors(
      isDark: isDark ?? this.isDark,
      background: background ?? this.background,
      foreground: foreground ?? this.foreground,
      card: card ?? this.card,
      surfaceLow: surfaceLow ?? this.surfaceLow,
      surfaceContainer: surfaceContainer ?? this.surfaceContainer,
      surfaceHigh: surfaceHigh ?? this.surfaceHigh,
      muted: muted ?? this.muted,
      mutedForeground: mutedForeground ?? this.mutedForeground,
      border: border ?? this.border,
      primaryCyan: primaryCyan ?? this.primaryCyan,
      primaryForeground: primaryForeground ?? this.primaryForeground,
      brandGradientStart: brandGradientStart ?? this.brandGradientStart,
      brandGradientVia: brandGradientVia ?? this.brandGradientVia,
      brandGradientEnd: brandGradientEnd ?? this.brandGradientEnd,
      glassBackground: glassBackground ?? this.glassBackground,
      glassBorder: glassBorder ?? this.glassBorder,
      userBubble: userBubble ?? this.userBubble,
      userBubbleForeground: userBubbleForeground ?? this.userBubbleForeground,
      aiBubble: aiBubble ?? this.aiBubble,
      danger: danger ?? this.danger,
      success: success ?? this.success,
      warning: warning ?? this.warning,
    );
  }

  @override
  ElAppColors lerp(ThemeExtension<ElAppColors>? other, double t) {
    if (other is! ElAppColors) return this;
    return ElAppColors(
      isDark: t >= 0.5 ? other.isDark : isDark,
      background: Color.lerp(background, other.background, t)!,
      foreground: Color.lerp(foreground, other.foreground, t)!,
      card: Color.lerp(card, other.card, t)!,
      surfaceLow: Color.lerp(surfaceLow, other.surfaceLow, t)!,
      surfaceContainer: Color.lerp(surfaceContainer, other.surfaceContainer, t)!,
      surfaceHigh: Color.lerp(surfaceHigh, other.surfaceHigh, t)!,
      muted: Color.lerp(muted, other.muted, t)!,
      mutedForeground: Color.lerp(mutedForeground, other.mutedForeground, t)!,
      border: Color.lerp(border, other.border, t)!,
      primaryCyan: Color.lerp(primaryCyan, other.primaryCyan, t)!,
      primaryForeground:
          Color.lerp(primaryForeground, other.primaryForeground, t)!,
      brandGradientStart:
          Color.lerp(brandGradientStart, other.brandGradientStart, t)!,
      brandGradientVia:
          Color.lerp(brandGradientVia, other.brandGradientVia, t)!,
      brandGradientEnd:
          Color.lerp(brandGradientEnd, other.brandGradientEnd, t)!,
      glassBackground: Color.lerp(glassBackground, other.glassBackground, t)!,
      glassBorder: Color.lerp(glassBorder, other.glassBorder, t)!,
      userBubble: Color.lerp(userBubble, other.userBubble, t)!,
      userBubbleForeground:
          Color.lerp(userBubbleForeground, other.userBubbleForeground, t)!,
      aiBubble: Color.lerp(aiBubble, other.aiBubble, t)!,
      danger: Color.lerp(danger, other.danger, t)!,
      success: Color.lerp(success, other.success, t)!,
      warning: Color.lerp(warning, other.warning, t)!,
    );
  }
}

extension ElAppThemeContext on BuildContext {
  ElAppColors get elColors =>
      Theme.of(this).extension<ElAppColors>() ?? ElAppColors.light;
}
