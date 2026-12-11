import 'package:flutter/material.dart';

/// Colours and shared styles. Change [brand] to Kreedum's brand colour and the
/// whole app follows (Material 3 generates the rest of the palette from it).
class AppTheme {
  static const Color brand = Color(0xFF1B4F9C);

  // Attendance status colours, used by the calendar dots and badges.
  static const Color present = Color(0xFF3B8D2F);
  static const Color late = Color(0xFFE59A1C);
  static const Color halfDay = Color(0xFFF2C94C);
  static const Color absent = Color(0xFFD64545);
  static const Color leave = Color(0xFF3B82D6);
  static const Color off = Color(0xFFB4B2A9);

  static ThemeData light() {
    final scheme = ColorScheme.fromSeed(seedColor: brand);
    return ThemeData(
      colorScheme: scheme,
      useMaterial3: true,
      scaffoldBackgroundColor: const Color(0xFFF7F7F5),
      appBarTheme: const AppBarTheme(centerTitle: false, scrolledUnderElevation: 0),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: Colors.white,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          // Not full-width by default (full width inside a dialog crashes).
          // Screens that want a full-width button put it in a stretched Column.
          minimumSize: const Size(64, 50),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ),
      ),
      cardTheme: CardThemeData(
        elevation: 0,
        color: Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(color: Colors.black.withValues(alpha: 0.06)),
        ),
      ),
    );
  }
}
