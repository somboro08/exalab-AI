import 'package:flutter/material.dart';

class AppColors {
  AppColors._();

  // === Vert Principal & Dérivés ===
  static const Color primary = Color(0xFF2D6A4F);
  static const Color primaryMid = Color(0xFF40916C);
  static const Color primaryLight = Color(0xFF52B788);
  static const Color primaryLighter = Color(0xFFB7E4C7);
  static const Color primarySurface = Color(0xFFD8F3DC);
  static const Color primaryBg = Color(0xFFF0FAF3);

  // === Gris ===
  static const Color grey900 = Color(0xFF1B1B1B);
  static const Color grey800 = Color(0xFF2C2C2C);
  static const Color grey700 = Color(0xFF3D3D3D);
  static const Color grey500 = Color(0xFF757575);
  static const Color grey400 = Color(0xFF9E9E9E);
  static const Color grey300 = Color(0xFFBDBDBD);
  static const Color grey200 = Color(0xFFE0E0E0);
  static const Color grey100 = Color(0xFFF5F5F5);
  static const Color grey50 = Color(0xFFFAFAFA);

  // === Blanc & Dérivés ===
  static const Color white = Color(0xFFFFFFFF);
  static const Color offWhite = Color(0xFFFAFAFA);
  static const Color cream = Color(0xFFF7F9F7);

  // === Sémantique ===
  static const Color success = Color(0xFF2D6A4F);
  static const Color error = Color(0xFFD62839);
  static const Color warning = Color(0xFFF4A261);
  static const Color info = Color(0xFF457B9D);

  // === Surface ===
  static const Color surface = white;
  static const Color surfaceVariant = grey50;
  static const Color border = grey200;
  static const Color divider = Color(0xFFEEEEEE);

  // === Text ===
  static const Color textPrimary = grey900;
  static const Color textSecondary = grey500;
  static const Color textDisabled = grey300;
  static const Color textOnPrimary = white;
}
