// ===== F-1/F-6: BACKDROPS =====
// The scenery behind the board: one per world (U-1).
import 'dart:math' as math;
import 'dart:ui';

import 'package:flame/components.dart';

import '../game/wiggle_game.dart';
import '../meta/board_theme.dart' show GameWorld;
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

  // ===== U-1: THE WORLDS' SCENERY =====
  // Day: a high sun with soft rays over rolling hills, clouds drifting.
  // Night: a deep blue night, a haloed moon, fixed stars, dark hills and a
  // few fireflies drifting. Black & White: an ink-wash landscape on paper
  // (greys only; the whole screen is grey in that world anyway).
  // The sky, sun / moon, stars and hills are baked once into the screen
  // bitmap; only clouds / fireflies move (none under reduce effects / lowFx).
  GameWorld get _w => game.boardTheme.world;

  static final List<(double, double, double)> _stars = () {
    var s = 20251207;
    double r() => (s = (s * 1103515245 + 12345) & 0x7fffffff) / 0x7fffffff;
    return [for (var i = 0; i < 110; i++) (r() * 1500 - 210, r() * 1700 - 190, 1.0 + r() * 2.6)];
  }();

  late final Paint _nightSky = Paint()
    ..shader = Gradient.linear(const Offset(0, -300), const Offset(0, 1900), [const Color(0xFF070B1E), const Color(0xFF16204A), const Color(0xFF243063)], [0, 0.6, 1]);
  late final Paint _nightBack = Paint()..color = const Color(0xFF1A2347);
  late final Paint _nightFront = Paint()..color = const Color(0xFF0F1631);
  late final Paint _paper = Paint()
    ..shader = Gradient.linear(const Offset(0, -300), const Offset(0, 1900), [const Color(0xFFFAFAF8), const Color(0xFFE6E6E3)]);
  late final Paint _inkFar = Paint()..color = const Color(0xFFCFCFCC);
  late final Paint _inkNear = Paint()..color = const Color(0xFF9A9A97);
  late final Path _far = _hill(1500, 160, 0.004, 1.7);

  void _sun(Canvas c, Offset o, Color core, Color halo) {
    for (var i = 5; i > 0; i--) {
      c.drawCircle(o, 70.0 + i * 46, Paint()..color = halo.withValues(alpha: 0.06));
    }
    c.drawCircle(o, 78, Paint()..color = core);
  }

  void _paintDay(Canvas c) {
    c.drawRect(game.visibleDesign, _sky);
    _sun(c, const Offset(860, 210), const Color(0xFFFFF3C4), const Color(0xFFFFE08A));
    // long soft rays from the sun (baked: free at run time)
    final ray = Paint()..color = const Color(0x14FFFFFF);
    for (var i = 0; i < 9; i++) {
      final a = math.pi * (0.55 + i * 0.07);
      final p = Path()
        ..moveTo(860, 210)
        ..lineTo(860 + math.cos(a - 0.025) * 2600, 210 + math.sin(a - 0.025) * 2600)
        ..lineTo(860 + math.cos(a + 0.025) * 2600, 210 + math.sin(a + 0.025) * 2600)
        ..close();
      c.drawPath(p, ray);
    }
    c.drawPath(_back, _hillBack);
    c.save();
    c.translate(0, 18);
    c.drawPath(_front, _hillShade);
    c.restore();
    c.drawPath(_front, _hillFront);
  }

  void _paintNight(Canvas c) {
    c.drawRect(game.visibleDesign, _nightSky);
    final p = Paint();
    for (final (x, y, rad) in _stars) {
      p.color = Palette.white.withValues(alpha: 0.14 + rad * 0.09);
      c.drawCircle(Offset(x, y), rad, p);
    }
    _sun(c, const Offset(230, 230), const Color(0xFFF2F5FF), const Color(0xFF9FB6FF)); // the moon
    c.drawCircle(const Offset(205, 215), 16, Paint()..color = const Color(0x1A2A3A70)); // craters
    c.drawCircle(const Offset(255, 255), 10, Paint()..color = const Color(0x142A3A70));
    c.drawPath(_back, _nightBack);
    c.drawPath(_front, _nightFront);
  }

  void _paintInk(Canvas c) {
    c.drawRect(game.visibleDesign, _paper);
    // an ink sun: a ring and a dot
    c.drawCircle(const Offset(820, 260), 92, Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 10
      ..color = const Color(0xFF1C1C1C));
    c.drawCircle(const Offset(820, 260), 36, Paint()..color = const Color(0xFF1C1C1C));
    c.drawPath(_far, _inkFar);
    c.drawPath(_back, _inkNear);
    c.drawPath(_front, Paint()..color = const Color(0xFF2A2A2A));
  }

  // ===== U-4: DESERT + RAINY =====
  late final Paint _desertSky = Paint()
    ..shader = Gradient.linear(const Offset(0, -300), const Offset(0, 1600), [const Color(0xFFF3A15E), const Color(0xFFF9D79A), const Color(0xFFFCEBCB)], [0, 0.55, 1]);
  late final Path _dune1 = _hill(1430, 120, 0.0032, 0.9);
  late final Path _dune2 = _hill(1600, 90, 0.0055, 2.6);
  late final Path _dune3 = _hill(1760, 60, 0.008, 4.1);
  late final Paint _rainSky = Paint()
    ..shader = Gradient.linear(const Offset(0, -300), const Offset(0, 1700), [const Color(0xFF5D6E7C), const Color(0xFF93A4B1), const Color(0xFFB6C3CD)], [0, 0.6, 1]);

  void _paintDesert(Canvas c) {
    c.drawRect(game.visibleDesign, _desertSky);
    _sun(c, const Offset(250, 330), const Color(0xFFFFF0C8), const Color(0xFFFFB04A));
    c.drawPath(_dune1, Paint()..color = const Color(0xFFE9B472));
    c.drawPath(_dune2, Paint()..color = const Color(0xFFDB9A55));
    c.save();
    c.translate(0, 14);
    c.drawPath(_dune3, Paint()..color = const Color(0xFFB9773C)); // the shaded lee of the near dune
    c.restore();
    c.drawPath(_dune3, Paint()..color = const Color(0xFFD08944));
    // a lone cactus on the far dune
    final cactus = Paint()
      ..color = const Color(0xFF4E7A3A)
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 22;
    c.drawLine(const Offset(860, 1395), const Offset(860, 1290), cactus);
    c.drawLine(const Offset(860, 1345), const Offset(825, 1345), cactus..strokeWidth = 14);
    c.drawLine(const Offset(825, 1345), const Offset(825, 1315), cactus);
    c.drawLine(const Offset(860, 1330), const Offset(895, 1330), cactus);
    c.drawLine(const Offset(895, 1330), const Offset(895, 1300), cactus);
  }

  void _paintRain(Canvas c) {
    c.drawRect(game.visibleDesign, _rainSky);
    final cloud = Paint()..color = const Color(0xFF4C5B67).withValues(alpha: 0.55);
    for (final (x, y, r) in const [(-60.0, 60.0, 170.0), (180.0, 20.0, 200.0), (460.0, 80.0, 180.0), (740.0, 30.0, 210.0), (1020.0, 90.0, 170.0)]) {
      c.drawCircle(Offset(x, y), r, cloud);
    }
    c.drawPath(_far, Paint()..color = const Color(0xFF7F909C));
    c.drawPath(_back, Paint()..color = const Color(0xFF5E7066));
    c.drawPath(_front, Paint()..color = const Color(0xFF41524A));
  }

  void _paintStatic(Canvas c) => switch (_w) {
        GameWorld.night => _paintNight(c),
        GameWorld.mono => _paintInk(c),
        GameWorld.desert => _paintDesert(c),
        GameWorld.rain => _paintRain(c),
        _ => _paintDay(c),
      };

  @override
  void render(Canvas canvas) {
    final v = game.visibleDesign;
    if (_bakedTheme != game.themeVersion) {
      _bakedTheme = game.themeVersion;
      _baked.invalidate();
    }
    _baked.draw(canvas, v, game.pixelScale, _paintStatic);
    if (game.lowFx) return;
    final w = v.width + 400;
    if (_w == GameWorld.night) {
      // fireflies: soft warm dots wandering above the hills
      final f = Paint();
      for (var i = 0; i < 9; i++) {
        final x = v.left + ((i * 137.0 + _t * (9 + i)) % w) - 200;
        final y = 1450 + math.sin(_t * 0.7 + i * 1.9) * 120 + (i % 3) * 70;
        final on = 0.5 + 0.5 * math.sin(_t * 2.2 + i * 2.7);
        f.color = const Color(0xFFFFF1A0).withValues(alpha: 0.12 * on);
        canvas.drawCircle(Offset(x, y), 18, f);
        f.color = const Color(0xFFFFF6C4).withValues(alpha: 0.85 * on);
        canvas.drawCircle(Offset(x, y), 4.5, f);
      }
      return;
    }
    if (_w == GameWorld.desert) {
      // heat shimmer over the dunes + drifting sand
      final haze = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 6
        ..color = const Color(0x1FFFFFFF);
      for (var i = 0; i < 4; i++) {
        final y = 1380.0 + i * 46;
        final p = Path()..moveTo(v.left, y);
        for (var x = v.left; x <= v.right; x += 30) {
          p.lineTo(x, y + math.sin(x * 0.02 + _t * 2.4 + i) * 6);
        }
        canvas.drawPath(p, haze);
      }
      final sand = Paint()..color = const Color(0x66FFF3D6);
      for (var i = 0; i < 14; i++) {
        final x = v.left + ((i * 211.0 + _t * (60 + i * 7)) % w) - 200;
        final y = 1300 + (i * 97) % 500 + math.sin(_t * 1.7 + i) * 20;
        canvas.drawCircle(Offset(x, y), 2.5 + (i % 3), sand);
      }
      return;
    }
    if (_w == GameWorld.rain) {
      // slanting rain + puddle rings at the foot of the screen
      final drop = Paint()
        ..strokeWidth = 3
        ..strokeCap = StrokeCap.round
        ..color = const Color(0x55E8F2FA);
      final h = v.height + 300;
      for (var i = 0; i < 70; i++) {
        final x0 = v.left + (i * 157.0) % (v.width + 300) - 150;
        final y = v.top + ((i * 389.0 + _t * (900 + (i % 5) * 120)) % h) - 150;
        final x = x0 - (y - v.top) * 0.18;
        canvas.drawLine(Offset(x, y), Offset(x - 9, y + 46), drop);
      }
      final ring = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3;
      for (var i = 0; i < 6; i++) {
        final k = (_t * 0.9 + i / 6) % 1.0;
        final o = Offset(v.left + 90 + (i * 173.0) % (v.width - 180), v.bottom - 60 - (i % 3) * 50);
        ring.color = Palette.white.withValues(alpha: 0.35 * (1 - k));
        canvas.drawOval(Rect.fromCenter(center: o, width: 30 + 90 * k, height: (30 + 90 * k) * 0.32), ring);
      }
      return;
    }
    if (_w == GameWorld.mono) {
      // ink birds gliding by
      final ink = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 5
        ..strokeCap = StrokeCap.round
        ..color = const Color(0xFF1C1C1C);
      for (var i = 0; i < 3; i++) {
        final x = v.left + ((300 + i * 420 + _t * (16 + i * 5)) % w) - 200;
        final y = 380 + i * 90 + math.sin(_t * 1.3 + i) * 14;
        final flap = math.sin(_t * 5 + i * 2) * 9;
        canvas.drawPath(
            Path()
              ..moveTo(x - 26, y - flap)
              ..quadraticBezierTo(x - 12, y - 14, x, y)
              ..quadraticBezierTo(x + 12, y - 14, x + 26, y - flap),
            ink);
      }
      return;
    }
    _drawCloud(canvas, v.left + (120 + _t * 14) % w - 200, 120, 1.0);
    _drawCloud(canvas, v.left + (700 + _t * 9) % w - 200, 560, 0.75);
    _drawCloud(canvas, v.left + (380 + _t * 6) % w - 200, 1250, 0.6);
  }
}

// ===== U-1: A WINDOW ONTO A WORLD =====
/// The world picker's card art: a small window onto the world's scenery
/// (plain gradients and shapes: no bake).
void paintSceneryWindow(Canvas c, Rect r, GameWorld w) {
  final rr = RRect.fromRectAndRadius(r, const Radius.circular(44));
  c.drawRRect(rr.shift(const Offset(0, 8)), Paint()..color = const Color(0x2E000000));
  c.save();
  c.clipRRect(rr);
  Path hill(double base, double amp, double f, double ph) {
    final h = Path()..moveTo(r.left, r.bottom);
    for (var x = r.left; x <= r.right + 20; x += 20) {
      h.lineTo(x, r.bottom - base - amp * math.sin((x - r.left) * f + ph));
    }
    return h
      ..lineTo(r.right, r.bottom)
      ..close();
  }

  switch (w) {
    case GameWorld.night:
      c.drawRect(r, Paint()..shader = Gradient.linear(r.topCenter, r.bottomCenter, [const Color(0xFF070B1E), const Color(0xFF243063)]));
      var seed = 1207;
      final star = Paint();
      for (var i = 0; i < 30; i++) {
        seed = (seed * 1103515245 + 12345) & 0x7fffffff;
        final x = r.left + (seed % 1000) / 1000 * r.width;
        seed = (seed * 1103515245 + 12345) & 0x7fffffff;
        final y = r.top + (seed % 1000) / 1000 * r.height * 0.7;
        star.color = Palette.white.withValues(alpha: 0.25 + (i % 3) * 0.15);
        c.drawCircle(Offset(x, y), 1.6 + (i % 3), star);
      }
      final m = Offset(r.left + r.width * 0.22, r.top + r.height * 0.3);
      c.drawCircle(m, r.height * 0.16, Paint()..color = const Color(0x339FB6FF));
      c.drawCircle(m, r.height * 0.1, Paint()..color = const Color(0xFFF2F5FF));
      c.drawPath(hill(r.height * 0.2, 16, 0.02, 0.4), Paint()..color = const Color(0xFF0F1631));
    case GameWorld.mono:
      c.drawRect(r, Paint()..shader = Gradient.linear(r.topCenter, r.bottomCenter, [const Color(0xFFFAFAF8), const Color(0xFFE2E2DF)]));
      final s = Offset(r.left + r.width * 0.75, r.top + r.height * 0.3);
      c.drawCircle(s, r.height * 0.12, Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 6
        ..color = const Color(0xFF1C1C1C));
      c.drawCircle(s, r.height * 0.05, Paint()..color = const Color(0xFF1C1C1C));
      c.drawPath(hill(r.height * 0.3, 20, 0.012, 1.2), Paint()..color = const Color(0xFFBDBDBA));
      c.drawPath(hill(r.height * 0.16, 14, 0.02, 0.2), Paint()..color = const Color(0xFF2A2A2A));
    case GameWorld.desert:
      c.drawRect(r, Paint()..shader = Gradient.linear(r.topCenter, r.bottomCenter, [const Color(0xFFF3A15E), const Color(0xFFFCEBCB)]));
      final s = Offset(r.left + r.width * 0.24, r.top + r.height * 0.32);
      c.drawCircle(s, r.height * 0.18, Paint()..color = const Color(0x55FFB04A));
      c.drawCircle(s, r.height * 0.11, Paint()..color = const Color(0xFFFFF0C8));
      c.drawPath(hill(r.height * 0.28, 16, 0.01, 0.9), Paint()..color = const Color(0xFFE9B472));
      c.drawPath(hill(r.height * 0.14, 12, 0.018, 2.6), Paint()..color = const Color(0xFFD08944));
    case GameWorld.rain:
      c.drawRect(r, Paint()..shader = Gradient.linear(r.topCenter, r.bottomCenter, [const Color(0xFF5D6E7C), const Color(0xFFB6C3CD)]));
      final drop = Paint()
        ..strokeWidth = 2.5
        ..strokeCap = StrokeCap.round
        ..color = const Color(0x66E8F2FA);
      for (var i = 0; i < 22; i++) {
        final x = r.left + (i * 61.0) % r.width, y = r.top + (i * 97.0) % (r.height * 0.7);
        c.drawLine(Offset(x, y), Offset(x - 6, y + 26), drop);
      }
      c.drawPath(hill(r.height * 0.2, 14, 0.016, 0.3), Paint()..color = const Color(0xFF5E7066));
      c.drawPath(hill(r.height * 0.1, 10, 0.024, 1.8), Paint()..color = const Color(0xFF41524A));
    default:
      c.drawRect(r, Paint()..shader = Gradient.linear(r.topCenter, r.bottomCenter, [Palette.skyTop, Palette.skyBottom]));
      final s = Offset(r.left + r.width * 0.78, r.top + r.height * 0.28);
      c.drawCircle(s, r.height * 0.17, Paint()..color = const Color(0x40FFE08A));
      c.drawCircle(s, r.height * 0.1, Paint()..color = const Color(0xFFFFF3C4));
      c.drawPath(hill(r.height * 0.26, 18, 0.012, 0.6), Paint()..color = Palette.hillBack);
      c.drawPath(hill(r.height * 0.14, 14, 0.02, 1.4), Paint()..color = Palette.hillFront);
  }
  c.restore();
  c.drawRRect(rr.deflate(2), Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 4
    ..color = Palette.white.withValues(alpha: 0.55));
}
