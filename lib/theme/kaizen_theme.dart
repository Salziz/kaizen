import 'package:flutter/material.dart';

/// Kaizen's colours and type (design direction B: dark and bold).
abstract final class KColors {
  static const background = Color(0xFF0B0C0F);
  static const surface = Color(0xFF17191F);
  static const surfaceHigh = Color(0xFF1E2128);
  static const border = Color(0xFF2A2D35);
  static const divider = Color(0xFF23262D);
  static const text = Color(0xFFF4F4F5);
  static const muted = Color(0xFFA1A1AA);
  static const faint = Color(0xFF71717A);

  /// The one accent. Anything sitting on it uses [onAccent].
  static const accent = Color(0xFFC6F432);
  static const onAccent = Color(0xFF0B0C0F);
  static const accentDeep = Color(0xFF3F4A12);
  static const accentTint = Color(0xFF1F2A0A);

  // Category tints: background, foreground.
  static const aiBg = Color(0xFF232A4A), aiFg = Color(0xFFA5B4FC);
  static const dataBg = Color(0xFF16301F), dataFg = Color(0xFF86EFAC);
  static const hostBg = Color(0xFF3A2A10), hostFg = Color(0xFFFCD34D);
  static const moneyBg = Color(0xFF3B1830), moneyFg = Color(0xFFF9A8D4);
  static const msgBg = Color(0xFF0F2D3A), msgFg = Color(0xFF7DD3FC);
  static const otherBg = Color(0xFF26272D), otherFg = Color(0xFFD4D4D8);

  static const warningBg = Color(0xFF2B1A0E);
  static const warningBorder = Color(0xFF7C3A12);
  static const warningFg = Color(0xFFFDBA74);
  static const danger = Color(0xFFF87171);
}

abstract final class KFonts {
  static const display = 'SpaceGrotesk';
  static const body = 'Inter';
}

ThemeData buildKaizenTheme() {
  final scheme =
      ColorScheme.fromSeed(
        seedColor: KColors.accent,
        brightness: Brightness.dark,
      ).copyWith(
        primary: KColors.accent,
        onPrimary: KColors.onAccent,
        secondary: KColors.accent,
        onSecondary: KColors.onAccent,
        surface: KColors.surface,
        onSurface: KColors.text,
        outline: KColors.border,
        error: KColors.danger,
      );
  final base = ThemeData(
    colorScheme: scheme,
    useMaterial3: true,
    fontFamily: KFonts.body,
    scaffoldBackgroundColor: KColors.background,
  );
  TextStyle? display(TextStyle? s) =>
      s?.copyWith(fontFamily: KFonts.display, fontWeight: FontWeight.w700);
  final t = base.textTheme;
  return base.copyWith(
    textTheme: t.copyWith(
      displayLarge: display(t.displayLarge),
      displayMedium: display(t.displayMedium),
      displaySmall: display(t.displaySmall),
      headlineLarge: display(t.headlineLarge),
      headlineMedium: display(t.headlineMedium),
      headlineSmall: display(t.headlineSmall),
      titleLarge: display(t.titleLarge),
    ),
    appBarTheme: const AppBarTheme(
      backgroundColor: KColors.background,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
    ),
    elevatedButtonTheme: ElevatedButtonThemeData(
      style: ElevatedButton.styleFrom(
        backgroundColor: KColors.accent,
        foregroundColor: KColors.onAccent,
        textStyle: const TextStyle(fontWeight: FontWeight.w600),
        shape: const StadiumBorder(),
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: KColors.surface,
      indicatorColor: KColors.accent,
      surfaceTintColor: Colors.transparent,
      iconTheme: WidgetStateProperty.resolveWith(
        (states) => IconThemeData(
          color: states.contains(WidgetState.selected)
              ? KColors.onAccent
              : KColors.muted,
        ),
      ),
      labelTextStyle: WidgetStateProperty.resolveWith(
        (states) => TextStyle(
          fontSize: 12,
          fontWeight: states.contains(WidgetState.selected)
              ? FontWeight.w600
              : FontWeight.w500,
          color: states.contains(WidgetState.selected)
              ? KColors.text
              : KColors.muted,
        ),
      ),
    ),
  );
}
