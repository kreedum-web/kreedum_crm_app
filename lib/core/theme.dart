import 'package:flutter/material.dart';

/// Colours and shared styles. [brand] is Kreedum's blue from kreedum.com
/// (its theme-color #2C62E0); Material 3 builds the rest of the palette from it.
class AppTheme {
  static const Color brand = Color(0xFF2C62E0);

  // Attendance status colours, used by the calendar dots and badges.
  static const Color present = Color(0xFF3B8D2F);
  static const Color late = Color(0xFFE59A1C);
  static const Color halfDay = Color(0xFFF2C94C);
  static const Color absent = Color(0xFFD64545);
  static const Color leave = Color(0xFF3B82D6);
  static const Color off = Color(0xFFB4B2A9);

  static ThemeData light() {
    // fidelity keeps the exact brand blue for buttons instead of a softened tone.
    final scheme = ColorScheme.fromSeed(seedColor: brand, dynamicSchemeVariant: DynamicSchemeVariant.fidelity)
        .copyWith(primary: brand, onPrimary: Colors.white);
    return ThemeData(
      colorScheme: scheme,
      useMaterial3: true,
      // Small messages at the bottom: swipe left or right to close them.
      snackBarTheme: const SnackBarThemeData(behavior: SnackBarBehavior.floating, dismissDirection: DismissDirection.horizontal),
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
