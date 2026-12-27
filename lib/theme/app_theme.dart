import 'package:flutter/material.dart';

class AppTheme {
  static const grey50 = Color.fromARGB(255, 250, 250, 250);
  static const grey100 = Color.fromARGB(255, 230, 230, 230);
  static const grey200 = Color.fromARGB( 255, 202, 202, 202,); // bereits verwendet
  static const grey300 = Color.fromARGB(255, 180, 180, 180);
  static const grey400 = Color.fromARGB( 255, 161, 161, 161,); // bereits verwendet
  static const grey500 = Color.fromARGB(255, 128, 128, 128);
  static const grey600 = Color.fromARGB( 255, 100, 100, 100,); // bereits verwendet
  static const grey700 = Color.fromARGB(255, 75, 75, 75); // bereits verwendet
  static const grey800 = Color.fromARGB(255, 65, 65, 65); // bereits verwendet
  static const grey900 = Color.fromARGB(255, 50, 50, 60); // bereits verwendet
  static ThemeData light = ThemeData(
    useMaterial3: true,
    colorScheme: const ColorScheme(
      brightness: Brightness.light,

      primary: Color.fromARGB(255, 75, 176, 80),
      onPrimary: Colors.white,

      secondary: Color(0xFF4CAF50),
      onSecondary: Colors.white,

      surface: Colors.white,
      onSurface: Colors.black,

      error: Colors.red,
      onError: Colors.white,
    ),

    chipTheme: ChipThemeData(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      side: BorderSide.none,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      labelStyle: const TextStyle(
        fontWeight: FontWeight.w600,
        color: Color(0xFF2D3135),
        fontSize: 13,
      ),
      secondaryLabelStyle: const TextStyle(
        fontWeight: FontWeight.w700,
        color: Color(0xFF246B29),
        fontSize: 13,
      ),
      backgroundColor: const Color(0xFFECEEF1),
      disabledColor: const Color(0xFFF4F5F7),
      selectedColor: const Color(0xFF4BB050).withValues(alpha: 0.20),
      checkmarkColor: Colors.white,
    ),

    inputDecorationTheme: InputDecorationTheme(
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(7),
        borderSide: BorderSide(color: Color.fromARGB(255, 161, 161, 161)),
      ),

      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(7),
        borderSide: BorderSide(color: Color.fromARGB(255, 200, 200, 200)),
      ),

      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(7),
        borderSide: BorderSide(
          color: Color.fromARGB(255, 75, 176, 80),
          width: 2,
        ),
      ),

      labelStyle: TextStyle(color: Colors.black),

      floatingLabelStyle: TextStyle(color: Color.fromARGB(255, 75, 176, 80)),

      contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 10),
    ),
  );

  static ThemeData dark = ThemeData(
    useMaterial3: true,
    colorScheme: const ColorScheme(
      brightness: Brightness.dark,

      primary: Colors.green,
      // primary: Color.fromARGB(255, 54, 238, 244),
      onPrimary: Colors.black,

      secondary: Color(0xFF4CAF50),
      onSecondary: Colors.white,

      surface: Color.fromARGB(255, 25, 25, 35),
      onSurface: Colors.white,

      error: Colors.red,
      onError: Colors.black,
    ),

    chipTheme: ChipThemeData(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      side: BorderSide.none,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      labelStyle: const TextStyle(
        fontWeight: FontWeight.w600,
        color: Color(0xFFD8D8E4),
        fontSize: 13,
      ),
      secondaryLabelStyle: const TextStyle(
        fontWeight: FontWeight.w700,
        color: Color(0xFF8CE691),
        fontSize: 13,
      ),
      backgroundColor: const Color(0xFF252532),
      disabledColor: const Color(0xFF1E1E2A),
      selectedColor: const Color(0xFF4CAF50).withValues(alpha: 0.26),
      checkmarkColor: Colors.white,
    ),

    inputDecorationTheme: InputDecorationTheme(
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(7),
        borderSide: BorderSide(color: Color.fromARGB(255, 0, 0, 0)),
      ),

      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(7),
        borderSide: BorderSide(color: Color.fromARGB(255, 100, 100, 100)),
      ),

      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(7),
        borderSide: BorderSide(
          color: Color.fromARGB(255, 75, 176, 80), // 👈 dein primary
          width: 2,
        ),
      ),

      labelStyle: TextStyle(color: Colors.grey),

      floatingLabelStyle: TextStyle(color: Color.fromARGB(255, 75, 176, 80)),

      contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 10),
    ),
  );
}
