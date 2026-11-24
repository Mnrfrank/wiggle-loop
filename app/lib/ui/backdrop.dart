// ===== F-1/F-6: BACKDROPS =====
// Candy sky + hills for the campaign screens, and a calm paper backdrop for Zen.
import 'dart:math' as math;
import 'dart:ui';

import 'package:flame/components.dart';

import '../game/wiggle_game.dart';
import '../meta/board_theme.dart' show Scenery;
import 'kit.dart' show BakedLayer;
import 'theme.dart';

// ---- candy sky, drifting clouds, rolling hills ----------------------------
// Paints the whole visible area (it bleeds past the design rect on tall or wide
// screens, so there are never letterbox bars).
class Backdrop extends PositionComponent with HasGameReference<WiggleGame> {
  Backdrop() : super(size: Vector2(kDesignW, kDesignH));

  static const double _bleed = 1200; // hills/sky extend this far past the design rect
  late final Paint _sky = Paint()
    ..shader = Gradient.linear(const Offset(0, -300), const Offset(0, 1700), [Palette.skyTop, Palette.skyBottom]);
  final Paint _cloud = Paint()..color = Palette.cloud.withValues(alpha: 0.92);
  final Paint _hillBack = Paint()..color = Palette.hillBack;
  final Paint _hillFront = Paint()..color = Palette.hillFront;
  final Paint _hillShade = Paint()..color = Palette.hillShade;
  late final Path _back = _hill(1560, 110, 0.006, 0.8);
  late final Path _front = _hill(1680, 80, 0.009, 2.1);
  double _t = 0;

  static Path _hill(double base, double amp, double freq, double phase) {
    final p = Path()..moveTo(-_bleed, kDesignH + _bleed);
    for (double x = -_bleed; x <= kDesignW + _bleed; x += 20) {
      p.lineTo(x, base - amp * (0.6 + 0.4 * math.sin(x * freq + phase)) - 30 * math.sin(x * freq * 2.7));
    }
    return p
      ..lineTo(kDesignW + _bleed, kDesignH + _bleed)
      ..close();
  }

  @override
  void update(double dt) => _t += dt;

  void _drawCloud(Canvas c, double x, double y, double s) {
    c.drawCircle(Offset(x, y), 46 * s, _cloud);
    c.drawCircle(Offset(x + 52 * s, y - 22 * s), 58 * s, _cloud);
    c.drawCircle(Offset(x + 112 * s, y), 44 * s, _cloud);
    c.drawRRect(RRect.fromLTRBR(x - 40 * s, y - 10 * s, x + 150 * s, y + 44 * s, Radius.circular(28 * s)), _cloud);
  }

  // sky + hills never move: baked once into a screen-resolution bitmap (shared
  // by every scene); only the clouds drift over it (they never reach the hills)
  static final BakedLayer _baked = BakedLayer();

  /// E-9: free the full-screen bitmap while no game screen shows it (the map
  /// and menus have their own sky); the next level bakes it again.
  static void release() {
    _baked.invalidate();
    _bakedTheme = -1;
  }
  static int _bakedTheme = -1;

  // G-3 studio scenery: a soft lit wall and a green wavy base, like a toy on a shelf
  late final Paint _wall = Paint()
    ..shader = Gradient.linear(const Offset(0, -300), const Offset(0, 1700), [const Color(0xFFF1F1F3), const Color(0xFFDDDFE4)]);
  late final Path _base = _hill(1790, 34, 0.011, 0.4); // behind the dock, clear of the hints
  final Paint _baseFill = Paint()..color = const Color(0xFF55B04A);
  final Paint _baseLip = Paint()..color = const Color(0xFF3D8F36);

  bool get _studio => game.boardTheme.scenery == Scenery.studio;
  bool get _night => game.boardTheme.scenery == Scenery.night;
  bool get _salon => game.boardTheme.scenery == Scenery.salon;

  // ===== M-1: SALON =====
  // a warm, dim room for the Real look: a lamp-lit wall fading to dark
  // panelling at the edges, a soft floor shadow under the board; baked once
  late final Paint _salonWall = Paint()
    ..shader = Gradient.radial(const Offset(540, 820), 1300, [const Color(0xFF6B4E39), const Color(0xFF3A281D), const Color(0xFF1C130E)], [0, 0.55, 1]);
  late final Paint _salonFloor = Paint()
    ..shader = Gradient.radial(const Offset(540, 1020), 760, [const Color(0x59000000), const Color(0x00000000)]);

  void _paintSalon(Canvas c) {
    c.drawRect(game.visibleDesign, _salonWall);
    c.drawRect(game.visibleDesign, _salonFloor);
  }

  // ===== L-1: CLASSIC NIGHT =====
  // the v1 web build's navy night (index.html paintBackground) with a few
  // faint fixed stars; baked once like the other sceneries, nothing moves
  late final Paint _nightSky = Paint()
    ..shader = Gradient.linear(const Offset(0, 0), const Offset(0, 1920), [const Color(0xFF131A3A), const Color(0xFF0A0E1F)]);
  static final List<(double, double, double)> _stars = () {
    var s = 20251124;
    double r() => (s = (s * 1103515245 + 12345) & 0x7fffffff) / 0x7fffffff;
    return [for (var i = 0; i < 70; i++) (r() * 1500 - 210, r() * 2300 - 190, 1.2 + r() * 2.4)];
  }();

  void _paintNight(Canvas c) {
    c.drawRect(game.visibleDesign, _nightSky);
    final p = Paint();
    for (final (x, y, rad) in _stars) {
      p.color = Palette.white.withValues(alpha: 0.12 + rad * 0.06);
      c.drawCircle(Offset(x, y), rad, p);
    }
  }

  void _paintStatic(Canvas c) {
    if (_night) return _paintNight(c);
    if (_salon) return _paintSalon(c);
    if (_studio) {
      c.drawRect(game.visibleDesign, _wall);
      c.save();
      c.translate(0, 26);
      c.drawPath(_base, _baseLip);
      c.restore();
      c.drawPath(_base, _baseFill);
      return;
    }
    c.drawRect(game.visibleDesign, _sky);
    c.drawPath(_back, _hillBack);
    c.save();
    c.translate(0, 18);
    c.drawPath(_front, _hillShade);
    c.restore();
    c.drawPath(_front, _hillFront);
  }

  @override
  void render(Canvas canvas) {
    final v = game.visibleDesign;
    if (_bakedTheme != game.themeVersion) {
      _bakedTheme = game.themeVersion;
      _baked.invalidate();
    }
    _baked.draw(canvas, v, game.pixelScale, _paintStatic);
    if (_studio || _night || _salon) return; // no clouds indoors or at night
    final w = v.width + 400;
    _drawCloud(canvas, v.left + (120 + _t * 14) % w - 200, 120, 1.0);
    _drawCloud(canvas, v.left + (700 + _t * 9) % w - 200, 560, 0.75);
    _drawCloud(canvas, v.left + (380 + _t * 6) % w - 200, 1250, 0.6);
  }
}
