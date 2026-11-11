// ===== F-1: TITLE SCENE =====
// First screen of the Flutter build in the approved "Candy base + neon glow"
// mix: candy sky and hills, a neon loop with the cartoon snake chasing round it,
// and a big squishy PLAY button. Drawn procedurally for now; F-5 swaps in the
// Blender-baked sprites. No shadow blurs anywhere in per-frame drawing.
import 'dart:math' as math;
import 'dart:ui';

import 'package:flame/components.dart';
import 'package:flame/events.dart';
import 'package:flutter/painting.dart' show TextPainter, TextSpan, TextAlign, TextDirection;

import '../game/wiggle_game.dart';
import '../ui/theme.dart';

class TitleScene extends PositionComponent with HasGameReference<WiggleGame> {
  TitleScene() : super(size: Vector2(kDesignW, kDesignH));

  @override
  Future<void> onLoad() async {
    addAll([
      Backdrop(),
      TitleText(position: Vector2(kDesignW / 2, 330)),
      LoopRing(center: Vector2(kDesignW / 2, 900), radius: 250),
      PlayButton(position: Vector2(kDesignW / 2, 1440)),
      VersionLabel(position: Vector2(kDesignW / 2, 1840)),
    ]);
  }
}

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

  @override
  void render(Canvas canvas) {
    final v = game.visibleDesign;
    canvas.drawRect(v, _sky);
    final w = v.width + 400;
    _drawCloud(canvas, v.left + (120 + _t * 14) % w - 200, 120, 1.0);
    _drawCloud(canvas, v.left + (700 + _t * 9) % w - 200, 560, 0.75);
    _drawCloud(canvas, v.left + (380 + _t * 6) % w - 200, 1250, 0.6);
    canvas.drawPath(_back, _hillBack);
    canvas.save();
    canvas.translate(0, 18);
    canvas.drawPath(_front, _hillShade);
    canvas.restore();
    canvas.drawPath(_front, _hillFront);
  }
}

// ---- chunky title with a candy outline and a hard drop shadow ---------------
class TitleText extends PositionComponent {
  TitleText({required super.position}) : super(anchor: Anchor.center);

  late final List<TextPainter> _lines = [
    for (final word in ['Wiggle', 'Loop'])
      for (final (color, stroke) in [(Palette.ink, true), (Palette.white, false)])
        TextPainter(
          text: TextSpan(
            text: word,
            style: Fonts.display(190, color: color).copyWith(
              foreground: stroke
                  ? (Paint()
                    ..style = PaintingStyle.stroke
                    ..strokeWidth = 26
                    ..strokeJoin = StrokeJoin.round
                    ..color = Palette.ink)
                  : null,
            ),
          ),
          textAlign: TextAlign.center,
          textDirection: TextDirection.ltr,
        )..layout(),
  ];
  late final TextPainter _tag = TextPainter(
    text: TextSpan(text: 'rotate the track · race the snake', style: Fonts.body(44, color: Palette.ink)),
    textDirection: TextDirection.ltr,
  )..layout();
  double _t = 0;

  @override
  void update(double dt) => _t += dt;

  @override
  void render(Canvas canvas) {
    for (var i = 0; i < 2; i++) {
      final bob = math.sin(_t * 2.2 + i * 0.9) * 8;
      final y = -190.0 + i * 180 + bob;
      final outline = _lines[i * 2], fill = _lines[i * 2 + 1];
      outline.paint(canvas, Offset(-outline.width / 2, y + 14)); // drop shadow
      outline.paint(canvas, Offset(-outline.width / 2, y));
      fill.paint(canvas, Offset(-fill.width / 2, y));
    }
    _tag.paint(canvas, Offset(-_tag.width / 2, 200));
  }
}

// ---- neon loop + cartoon snake (fixed-step motion, interpolated drawing) -----
class LoopRing extends Component with HasGameReference<WiggleGame> {
  LoopRing({required this.center, required this.radius});

  final Vector2 center;
  final double radius;
  static const int _segments = 18;
  static const double _spacing = 0.13; // radians between body segments

  double _angle = 0, _prev = 0, _wiggle = 0, _prevWiggle = 0;

  final Paint _tube = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 78
    ..color = Palette.trackLip;
  final Paint _tubeTop = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 66
    ..color = Palette.trackTube;
  final List<Paint> _glow = [
    for (final (w, a) in [(110.0, 0.10), (80.0, 0.16), (40.0, 0.45), (24.0, 0.8)])
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = w
        ..color = Palette.neonGlow.withValues(alpha: a),
  ];
  final Paint _core = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 8
    ..color = Palette.neonCore;
  final Paint _body = Paint()..color = Palette.snake;
  final Paint _bodyShade = Paint()..color = Palette.snakeShade;
  final Paint _belly = Paint()..color = Palette.snakeBelly;
  final Paint _eyeW = Paint()..color = Palette.white;
  final Paint _eyeB = Paint()..color = Palette.ink;

  void _tick(double step) {
    _prev = _angle;
    _prevWiggle = _wiggle;
    _angle += step * 1.25;
    _wiggle += step * 9;
  }

  @override
  void onMount() => game.addTicker(_tick);
  @override
  void onRemove() => game.removeTicker(_tick);

  Offset _at(double a, double wig) {
    final r = radius + math.sin(wig) * 9;
    return Offset(center.x + math.cos(a) * r, center.y + math.sin(a) * r);
  }

  @override
  void render(Canvas canvas) {
    final o = Offset(center.x, center.y);
    canvas.drawCircle(o.translate(0, 12), radius, _tube);
    canvas.drawCircle(o, radius, _tubeTop);
    for (final g in _glow) {
      canvas.drawCircle(o, radius, g);
    }
    canvas.drawCircle(o, radius, _core);

    final k = game.clock.alpha;
    final head = _prev + (_angle - _prev) * k;
    final wig = _prevWiggle + (_wiggle - _prevWiggle) * k;
    for (var i = _segments - 1; i >= 0; i--) {
      final p = _at(head - i * _spacing, wig - i * 0.7);
      final r = 30 - i * 0.9;
      canvas.drawCircle(p.translate(0, 6), r, _bodyShade);
      canvas.drawCircle(p, r, _body);
      canvas.drawCircle(p.translate(-r * 0.25, -r * 0.3), r * 0.38, _belly);
    }
    final hp = _at(head, wig);
    final dir = Offset(-math.sin(head), math.cos(head)); // travel direction
    final side = Offset(-dir.dy, dir.dx);
    canvas.drawCircle(hp.translate(0, 6), 38, _bodyShade);
    canvas.drawCircle(hp, 38, _body);
    for (final s in [-1.0, 1.0]) {
      final e = hp + dir * 14 + side * (16 * s);
      canvas.drawCircle(e, 13, _eyeW);
      canvas.drawCircle(e + dir * 4, 6.5, _eyeB);
    }
  }
}

// ---- big squishy PLAY button -------------------------------------------------
class PlayButton extends PositionComponent with TapCallbacks, HasGameReference<WiggleGame> {
  PlayButton({required super.position}) : super(size: Vector2(560, 190), anchor: Anchor.center);

  double _t = 0, _press = 0, _toast = 0;
  bool _down = false;
  final Paint _lip = Paint()..color = Palette.playLip;
  final Paint _face = Paint()..color = Palette.play;
  final Paint _shine = Paint()..color = Palette.white.withValues(alpha: 0.28);
  late final TextPainter _label = TextPainter(
    text: TextSpan(text: 'PLAY', style: Fonts.display(110)),
    textDirection: TextDirection.ltr,
  )..layout();
  late final TextPainter _soon = TextPainter(
    text: TextSpan(text: 'The new board lands in step F-2', style: Fonts.body(40, color: Palette.ink)),
    textDirection: TextDirection.ltr,
  )..layout();

  @override
  void onTapDown(TapDownEvent event) => _down = true;
  @override
  void onTapUp(TapUpEvent event) {
    _down = false;
    _toast = 2.4;
  }

  @override
  void onTapCancel(TapCancelEvent event) => _down = false;

  @override
  void update(double dt) {
    _t += dt;
    _press += ((_down ? 1.0 : 0.0) - _press) * math.min(1, dt * 20);
    if (_toast > 0) _toast -= dt;
  }

  @override
  void render(Canvas canvas) {
    final pulse = 1 + math.sin(_t * 3.2) * 0.035 * (1 - _press);
    final sx = pulse * (1 + _press * 0.06), sy = pulse * (1 - _press * 0.08);
    canvas.save();
    canvas.translate(size.x / 2, size.y / 2);
    canvas.scale(sx, sy);
    final w = size.x, h = size.y - 26;
    final lipDrop = 26 * (1 - _press);
    canvas.drawRRect(RRect.fromLTRBR(-w / 2, -h / 2 + 26, w / 2, h / 2 + 26, Radius.circular(h / 2)), _lip);
    final top = -h / 2 + 26 - lipDrop;
    canvas.drawRRect(RRect.fromLTRBR(-w / 2, top, w / 2, top + h, Radius.circular(h / 2)), _face);
    canvas.drawRRect(RRect.fromLTRBR(-w / 2 + 40, top + 16, w / 2 - 40, top + 52, const Radius.circular(18)), _shine);
    _label.paint(canvas, Offset(-_label.width / 2, top + h / 2 - _label.height / 2));
    canvas.restore();
    if (_toast > 0) {
      final a = (_toast.clamp(0, 0.4) / 0.4);
      canvas.saveLayer(null, Paint()..color = Palette.white.withValues(alpha: a));
      _soon.paint(canvas, Offset(size.x / 2 - _soon.width / 2, size.y + 40));
      canvas.restore();
    }
  }
}

class VersionLabel extends PositionComponent {
  VersionLabel({required super.position}) : super(anchor: Anchor.center);
  late final TextPainter _p = TextPainter(
    text: TextSpan(text: 'Wiggle Loop 2 · Flutter preview', style: Fonts.body(32, color: Palette.white, weight: 800)),
    textDirection: TextDirection.ltr,
  )..layout();
  @override
  void render(Canvas canvas) => _p.paint(canvas, Offset(-_p.width / 2, -_p.height / 2));
}
