// ===== F-1: THEME — "Candy base + neon glow" =====
// Colour and type tokens for the whole app. Everything visual pulls from here so
// the F-6 redesign (and the Blender sprites of F-5) stay one coherent system.

import 'package:flutter/painting.dart';

import 'harmony.dart';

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
  static const tray = Color(0xFFB7A6EC);
  static const trayLip = Color(0xFF8B78CF);
  static const tileCream = Color(0xFFFFF6E6);
  static const tileLip = Color(0xFFE2C9A4);
  static const tileFixed = Color(0xFFDDF4E4);
  static const tileFixedLip = Color(0xFFA9D3B6);
  static const moss = Color(0xFFC9EBB4);
  static const mossLip = Color(0xFF93C77A);
  static const rock = Color(0xFF9AA0B4);
  static const wood = Color(0xFF7A5C3E);
  static const woodLight = Color(0xFFA27E57);
  static const critter = Color(0xFF8C9BE0);
  static const burrow = Color(0xFF4A3426);
  static const burrowRim = Color(0xFF9C7A55);
  static const flag = Color(0xFFFF6B8B);
  static const portal = Color(0xFFA35CF0);
  static const restPad = Color(0xFFFFB3D1);
  static const key = Color(0xFFF59E2E);
  static const trackOff = Color(0xFFC7C1E3);
  static const trackOffLip = Color(0xFF9D96C4);

  // neon track glow (connection state is also shown by glow + shape, never hue alone)
  static const neonCore = Color(0xFFE9FFFF);
  static const neonGlow = Color(0xFF3DF2FF);
  static const trackTube = Color(0xFF1C8FB0);
  static const trackLip = Color(0xFF136A86);

  // cartoon snake (default "Meadow" skin)
  static const snake = Color(0xFF8BE04E);
  static const snakeBelly = Color(0xFFD6F7A6);
  static const snakeShade = Color(0xFF55A82C);
  static const snakeHead = Color(0xFF9FEA6A);
  static const trail = Color(0xFF7EE787); // Meadow skin trail (skins arrive in F-6)

  // UI
  static const ink = Color(0xFF233046);
  static const inkSoft = Color(0xFF55627A);
  static const white = Color(0xFFFFFFFF);
  static const play = Color(0xFFFF8A3D);
  static const playLip = Color(0xFFD8601A);
  static const star = Color(0xFFFFC93C);
  static const starLip = Color(0xFFD99A12);
  static const banner = Color(0xFFFFFFFF);
  static const next = Color(0xFF3FD69B);
  static const nextLip = Color(0xFF22A873);
  static const hudBtn = Color(0xFFFFFFFF);
  static const hudBtnLip = Color(0xFFC9D8EE);

  // F-6 menus
  static const node = Color(0xFFFFFFFF);
  static const nodeDone = Color(0xFF3FD69B);
  static const nodeDoneLip = Color(0xFF22A873);
  static const nodeLocked = Color(0xFFCFC7EE);
  static const nodeLockedLip = Color(0xFFA79CD8);
  static const road = Color(0xFFFFF3DD);
  static const roadLip = Color(0xFFE4C9A2);
  static const card = Color(0xFFFFFFFF);
  static const cardLip = Color(0xFFD3DDF0);
  static const canvasPaper = Color(0xFFFBF6EC);
  static const ghost = Color(0xFFDCD4C6);
  static const paper = Color(0xFFF3EDE2);
  static const paperSun = Color(0xFFECE3D3);
  static const zenInk = Color(0xFF2C3440);
  static const zenAccent = Color(0xFFD9714F);
  static const overlay = Color(0x99233046);
}

abstract final class Fonts {
  static TextStyle display(double size, {Color color = Palette.white}) => TextStyle(
        fontFamily: 'Fredoka',
        fontSize: size,
        color: color,
        height: 1.0,
        fontVariations: const [FontVariation('wght', 650)],
      );

  static TextStyle body(double size, {Color? color, double weight = 700}) => TextStyle(
        fontFamily: 'Nunito',
        fontSize: size,
        color: color ?? harmony.ink, // G-2: text follows the board
        height: 1.15,
        fontVariations: [FontVariation('wght', weight)],
      );
}
