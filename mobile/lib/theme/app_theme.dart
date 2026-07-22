import 'package:flutter/material.dart';

/// Dear Society brand theme (amber + charcoal).
class Brand {
  static const amber = Color(0xFFF5A623);
  static const amberDark = Color(0xFFE4930C);
  static const charcoal = Color(0xFF1C1C22);
  static const ink = Color(0xFF1D1D22);
  static const bg = Color(0xFFEEF0F3);
  static const muted = Color(0xFF7A8090);
  static const green = Color(0xFF1FA463);

  static ThemeData theme() {
    final base = ThemeData(useMaterial3: true, scaffoldBackgroundColor: bg);
    return base.copyWith(
      colorScheme: ColorScheme.fromSeed(
        seedColor: amber,
        primary: amber,
        surface: Colors.white,
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: Colors.white,
        foregroundColor: ink,
        elevation: 0,
        centerTitle: false,
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: amber,
          foregroundColor: const Color(0xFF3A2A06),
          elevation: 0,
          padding: const EdgeInsets.symmetric(vertical: 14),
          textStyle: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: Colors.white,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: Color(0xFFE0E3E8)),
        ),
      ),
    );
  }
}
