// ===== F-1: THEME — "Candy base + neon glow" =====
// Colour and type tokens for the whole app. Everything visual pulls from here so
// the F-6 redesign (and the Blender sprites of F-5) stay one coherent system.

import 'package:flutter/painting.dart';

/// The fixed design space every scene is laid out in (portrait, scale-to-fit).
const double kDesignW = 1080;
const double kDesignH = 1920;

abstract final class Palette {
  // candy sky + ground
  static const skyTop = Color(0xFF6FCBF2);
  static const skyBottom = Color(0xFFD9F4FF);
  static const hillBack = Color(0xFFA6E37A);
  static const hillFront = Color(0xFF7CCB5B);
  static const hillShade = Color(0xFF5FB043);
  static const cloud = Color(0xFFFFFFFF);

  // board pieces
  static const tileCream = Color(0xFFFFF6E6);
  static const tileLip = Color(0xFFE9D3B0);

  // neon track glow (connection state is also shown by glow + shape, never hue alone)
  static const neonCore = Color(0xFFE9FFFF);
  static const neonGlow = Color(0xFF3DF2FF);
  static const trackTube = Color(0xFF1C8FB0);
  static const trackLip = Color(0xFF136A86);

  // cartoon snake (default "Meadow" skin)
  static const snake = Color(0xFF8BE04E);
  static const snakeBelly = Color(0xFFD6F7A6);
  static const snakeShade = Color(0xFF55A82C);

  // UI
  static const ink = Color(0xFF233046);
  static const inkSoft = Color(0xFF55627A);
  static const white = Color(0xFFFFFFFF);
  static const play = Color(0xFFFF8A3D);
  static const playLip = Color(0xFFD8601A);
  static const star = Color(0xFFFFC93C);
}

abstract final class Fonts {
  static TextStyle display(double size, {Color color = Palette.white}) => TextStyle(
        fontFamily: 'Fredoka',
        fontSize: size,
        color: color,
        height: 1.0,
        fontVariations: const [FontVariation('wght', 650)],
      );

  static TextStyle body(double size, {Color color = Palette.ink, double weight = 700}) => TextStyle(
        fontFamily: 'Nunito',
        fontSize: size,
        color: color,
        height: 1.15,
        fontVariations: [FontVariation('wght', weight)],
      );
}
