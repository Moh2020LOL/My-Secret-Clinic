import 'package:flutter/material.dart';

import 'motion.dart';

const clinicTeal = Color(0xFF0E7C86);

/// Classic Medical: أبيض هادئ أو أسود، تركواز، بطاقات ناعمة بلا ظلال ثقيلة.
ThemeData buildTheme(Brightness brightness) {
  final dark = brightness == Brightness.dark;
  final card = dark ? const Color(0xFF14191B) : Colors.white;
  final page = dark ? const Color(0xFF070909) : const Color(0xFFF2F6F6);
  final line = dark ? const Color(0xFF232B2E) : const Color(0xFFE4ECEC);
  final scheme =
      ColorScheme.fromSeed(
        seedColor: clinicTeal,
        brightness: brightness,
      ).copyWith(
        primary: dark ? const Color(0xFF4FD1C5) : clinicTeal,
        onPrimary: dark ? const Color(0xFF00201E) : Colors.white,
        surface: page,
        surfaceContainerLow: card,
        outlineVariant: line,
      );
  final round = BorderRadius.circular(14);
  OutlineInputBorder border(Color c) => OutlineInputBorder(
    borderRadius: round,
    borderSide: BorderSide(color: c),
  );
  return ThemeData(
    colorScheme: scheme,
    fontFamily: 'NotoArabic',
    fontFamilyFallback: const ['NotoLatin'],
    scaffoldBackgroundColor: page,
    appBarTheme: AppBarTheme(
      backgroundColor: page,
      surfaceTintColor: Colors.transparent,
      centerTitle: false,
    ),
    cardTheme: CardThemeData(
      color: card,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(24),
        side: BorderSide(color: line),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: card,
      border: border(line),
      enabledBorder: border(line),
      focusedBorder: border(scheme.primary),
    ),
    navigationRailTheme: NavigationRailThemeData(backgroundColor: card),
    navigationBarTheme: NavigationBarThemeData(backgroundColor: card),
    dividerTheme: DividerThemeData(color: line),
    visualDensity: VisualDensity.comfortable,
    pageTransitionsTheme: PageTransitionsTheme(
      builders: {
        for (final p in TargetPlatform.values) p: const SoftPageTransitions(),
      },
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 16),
        shape: const StadiumBorder(),
      ),
    ),
    floatingActionButtonTheme: const FloatingActionButtonThemeData(
      shape: StadiumBorder(),
    ),
  );
}
