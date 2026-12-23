import 'package:flutter/material.dart';

/// Design tokens shared by the theme and custom widgets.
abstract final class AppColors {
  static const brand = Color(0xFF7B68EE);
  static const brandDeep = Color(0xFF5B47E0);
  static const violet = Color(0xFFA855F7);
  static const pink = Color(0xFFEC4899);
  static const sky = Color(0xFF38BDF8);
  static const mint = Color(0xFF34D399);
  static const amber = Color(0xFFFBBF24);
  static const coral = Color(0xFFFB7185);

  // Light surfaces
  static const canvasLight = Color(0xFFF6F6FB);
  static const cardLight = Colors.white;
  static const lineLight = Color(0xFFE8E8F0);
  static const inkLight = Color(0xFF1C1B2E);
  static const mutedLight = Color(0xFF6B6A80);

  // Dark surfaces
  static const canvasDark = Color(0xFF0E0F1A);
  static const cardDark = Color(0xFF171827);
  static const raisedDark = Color(0xFF1F2033);
  static const lineDark = Color(0xFF2A2B40);
  static const inkDark = Color(0xFFF1F0FA);
  static const mutedDark = Color(0xFF9A99B3);

  /// The signature gradient: logo, primary buttons, hero banners.
  static const brandGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFF6D5BF0), Color(0xFF9B5CF6), Color(0xFFE356B0)],
  );

  static const sunsetGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFFFF8A65), Color(0xFFEC4899)],
  );

  static const oceanGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFF38BDF8), Color(0xFF6366F1)],
  );

  static const mintGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFF34D399), Color(0xFF0EA5E9)],
  );

  /// Colourful accents for spaces, lists and avatars (picked deterministically from an id).
  static const accents = [
    Color(0xFF7B68EE),
    Color(0xFFEC4899),
    Color(0xFF0EA5E9),
    Color(0xFF10B981),
    Color(0xFFF59E0B),
    Color(0xFFA855F7),
    Color(0xFF14B8A6),
    Color(0xFFF43F5E),
  ];

  static Color accentFor(String seed) => accents[seed.codeUnits.fold<int>(0, (a, b) => a + b) % accents.length];

  static LinearGradient gradientFor(String seed) {
    final c = accentFor(seed);
    final hsl = HSLColor.fromColor(c);
    return LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: [c, hsl.withHue((hsl.hue + 28) % 360).withLightness((hsl.lightness + 0.06).clamp(0, 1)).toColor()],
    );
  }
}

abstract final class AppRadii {
  static const sm = 8.0;
  static const md = 12.0;
  static const lg = 16.0;
  static const xl = 22.0;
  static const pill = 999.0;
}

abstract final class AppMotion {
  static const fast = Duration(milliseconds: 150);
  static const medium = Duration(milliseconds: 260);
  static const slow = Duration(milliseconds: 420);
  static const emphasized = Curves.easeOutCubic;
  static const spring = Curves.easeOutBack;
}

extension AppThemeX on BuildContext {
  ThemeData get theme => Theme.of(this);
  ColorScheme get colors => Theme.of(this).colorScheme;
  TextTheme get text => Theme.of(this).textTheme;
  bool get isDark => Theme.of(this).brightness == Brightness.dark;

  /// Softer than outlineVariant; used for hairlines and card borders.
  Color get hairline => isDark ? AppColors.lineDark : AppColors.lineLight;
  Color get muted => isDark ? AppColors.mutedDark : AppColors.mutedLight;
  Color get canvas => isDark ? AppColors.canvasDark : AppColors.canvasLight;
  Color get card => isDark ? AppColors.cardDark : AppColors.cardLight;

  /// Whether the user asked the OS to reduce motion.
  bool get reduceMotion => MediaQuery.maybeDisableAnimationsOf(this) ?? false;
}

/// Soft, layered shadows that read well on both themes.
List<BoxShadow> softShadow(BuildContext context, {double strength = 1}) {
  if (context.isDark) {
    return [BoxShadow(color: Colors.black.withValues(alpha: 0.35 * strength), blurRadius: 18 * strength, offset: Offset(0, 6 * strength))];
  }
  return [
    BoxShadow(color: const Color(0xFF2B2160).withValues(alpha: 0.05 * strength), blurRadius: 2, offset: const Offset(0, 1)),
    BoxShadow(color: const Color(0xFF2B2160).withValues(alpha: 0.07 * strength), blurRadius: 20 * strength, offset: Offset(0, 8 * strength)),
  ];
}
