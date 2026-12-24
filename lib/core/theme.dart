import 'package:flutter/material.dart';

ThemeData buildTheme() {
  final scheme = ColorScheme.fromSeed(seedColor: const Color(0xFF0F766E));
  return ThemeData(
    colorScheme: scheme,
    fontFamily: 'NotoArabic',
    fontFamilyFallback: const ['NotoLatin'],
    scaffoldBackgroundColor: const Color(0xFFF6F8F8),
    inputDecorationTheme: const InputDecorationTheme(
      border: OutlineInputBorder(),
      filled: true,
      fillColor: Colors.white,
    ),
    visualDensity: VisualDensity.comfortable,
  );
}
