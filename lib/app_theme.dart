import 'package:flutter/material.dart';

import 'models/side.dart';

class AppColors {
  const AppColors._();

  static const background = Color(0xFF0D0B1E);
  static const surface = Color(0xFF1A1733);
  static const left = Color(0xFFFF4D6D);
  static const right = Color(0xFF4DA3FF);
  static const gold = Color(0xFFFFD600);

  static Color of(Side side) => side == Side.left ? left : right;
}

ThemeData buildAppTheme() {
  final base = ThemeData(
    brightness: Brightness.dark,
    useMaterial3: true,
    colorScheme: ColorScheme.fromSeed(
      seedColor: AppColors.left,
      brightness: Brightness.dark,
      surface: AppColors.surface,
    ),
    scaffoldBackgroundColor: AppColors.background,
  );
  return base.copyWith(
    inputDecorationTheme: const InputDecorationTheme(
      filled: true,
      border: OutlineInputBorder(),
    ),
  );
}

/// アーケード風の文字（英数字は Bungee、日本語は端末のフォントにフォールバック）。
TextStyle arcadeText({
  double size = 24,
  Color color = Colors.white,
  double outline = 2,
  bool italic = true,
  double letterSpacing = 1,
}) =>
    TextStyle(
      fontFamily: 'Bungee',
      fontSize: size,
      fontWeight: FontWeight.w900,
      fontStyle: italic ? FontStyle.italic : FontStyle.normal,
      color: color,
      letterSpacing: letterSpacing,
      height: 1.1,
      shadows: outline > 0 ? outlineShadows(width: outline) : null,
    );

/// 文字に黒いフチをつける（格ゲー風テロップ用）。
List<Shadow> outlineShadows({Color color = Colors.black, double width = 2}) => [
      for (final dx in [-width, 0.0, width])
        for (final dy in [-width, 0.0, width])
          if (dx != 0 || dy != 0) Shadow(color: color, offset: Offset(dx, dy)),
    ];
