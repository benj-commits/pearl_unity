import 'package:material_ui/material_ui.dart';

/// Shared Pearl Unity visual system.
///
/// Uganda's black, yellow and red are the primary brand colours. White and
/// warm neutral surfaces keep the interface calm and readable; heritage blue
/// is reserved for occasional supporting accents.
class PearlTheme {
  static const black = Color(0xFF111111);
  static const yellow = Color(0xFFF2C230);
  static const red = Color(0xFFD92732);
  static const white = Color(0xFFFFFFFF);
  static const surface = Color(0xFFF5F3EC);
  static const muted = Color(0xFF737373);
  static const border = Color(0xFFE9E6DF);
  static const heritageBlue = Color(0xFF244C91);\n  static const landscapeGreen = Color(0xFF2F684B);\n  static const greenSoft = Color(0xFFEAF1E8);\n  static const cream = Color(0xFFFFF9E9);
  static const goldSoft = Color(0xFFFFF2C2);
  static const redSoft = Color(0xFFFCEBED);

  static ThemeData get light {
    final scheme = ColorScheme.fromSeed(
      seedColor: yellow,
      brightness: Brightness.light,
      primary: black,
      onPrimary: white,
      secondary: yellow,
      onSecondary: black,
      error: red,
      surface: white,
    );

    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      scaffoldBackgroundColor: surface,
      appBarTheme: const AppBarTheme(
        backgroundColor: surface,
        foregroundColor: black,
        centerTitle: false,
        elevation: 0,
        scrolledUnderElevation: 0,
        titleTextStyle: TextStyle(
          color: black,
          fontSize: 21,
          fontWeight: FontWeight.w800,
          letterSpacing: -0.4,
        ),
      ),
      textTheme: const TextTheme(
        headlineLarge: TextStyle(color: black, fontWeight: FontWeight.w800, letterSpacing: -1.1),
        headlineMedium: TextStyle(color: black, fontWeight: FontWeight.w800, letterSpacing: -0.7),
        titleLarge: TextStyle(color: black, fontWeight: FontWeight.w800, letterSpacing: -0.3),
        titleMedium: TextStyle(color: black, fontWeight: FontWeight.w700),
        bodyLarge: TextStyle(color: black, height: 1.45),
        bodyMedium: TextStyle(color: Color(0xFF555555), height: 1.4),
        bodySmall: TextStyle(color: muted, height: 1.35),
      ),
      cardTheme: CardThemeData(
        color: white,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(22),
          side: const BorderSide(color: border),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: white,
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: yellow, width: 2),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: black,
          foregroundColor: white,
          minimumSize: const Size(0, 50),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          textStyle: const TextStyle(fontWeight: FontWeight.w800),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: black,
          minimumSize: const Size(0, 48),
          side: const BorderSide(color: border),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: black,
        contentTextStyle: const TextStyle(color: white),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
    );
  }
}
