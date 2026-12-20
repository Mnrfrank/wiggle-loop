// ===== F-6: UI KIT =====
// Screen base class (raw pointers with design coords), an inertial scroller
// that tells taps from drags, vector icons (fonts carry no symbol glyphs),
// candy cards and the painting renderer used by the gallery and banners.
import 'dart:math' as math;
import 'dart:ui';

import 'package:flame/components.dart';
import 'package:flutter/painting.dart' show HSLColor;

import '../game/wiggle_game.dart';
import '../levels/generator.dart' show pictureMapper;
import 'harmony.dart';
import 'theme.dart';

/// Draws with a callback at a given priority (children render after their
/// parent, so a screen paints its content in a layer above its backdrop).
/// A static layer rendered ONCE into a bitmap at the screen's real pixel
/// density, then drawn each frame as a single image (a replayed Picture still
/// re-rasterises every shape — hill paths, tile slabs — on every frame).
/// Re-bakes when its bounds or the pixel density change.
class BakedLayer {
  Image? _img;
  Rect _rect = Rect.zero;
  double _scale = 0;
  final Paint _paint = Paint()..filterQuality = FilterQuality.low;

  void invalidate() {
    _img?.dispose();
    _img = null;
  }

  void draw(Canvas c, Rect rect, double scale, void Function(Canvas c) paint) {
    if (_img == null || rect != _rect || (scale - _scale).abs() > 1e-3) {
      invalidate();
      if ((rect.width * scale).ceil() <= 0 || (rect.height * scale).ceil() <= 0) return; // E-9: a zero-size window
      final rec = PictureRecorder();
      final rc = Canvas(rec)
        ..scale(scale)
        ..translate(-rect.left, -rect.top);
      paint(rc);
      final pic = rec.endRecording();
      _img = pic.toImageSync((rect.width * scale).ceil(), (rect.height * scale).ceil());
      pic.dispose();
      _rect = rect;
      _scale = scale;
    }
    final img = _img!;
    c.drawImageRect(img, Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble()),
        Rect.fromLTWH(rect.left, rect.top, img.width / scale, img.height / scale), _paint);
  }
}

class PaintLayer extends Component {
  PaintLayer(this.painter, {super.priority = 1});
  final void Function(Canvas canvas) painter;
  @override
  void render(Canvas canvas) => painter(canvas);
}

/// A full-screen scene that receives raw pointer events in design space.
abstract class Screen extends PositionComponent with HasGameReference<WiggleGame> {
  Screen() : super(size: Vector2(kDesignW, kDesignH));

  /// Stable name for play-test drivers (runtimeType is minified in release).
  String get id;
  void pointerDown(int pointer, Offset p, double ts) {}
  void pointerMove(int pointer, Offset p, double ts) {}
  void pointerUp(int pointer, Offset p, double ts) {}
  void pointerCancel(int pointer) {}

  /// Mouse wheel / trackpad scroll at [p] (design space); [dy] > 0 scrolls down.
  void wheel(Offset p, double dy) {}

  /// System back (Android back button / gesture).
  bool onBack() => false;

  // ===== Q-2: TALL SCREENS ON EVERY PAGE =====
  /// The 1080x1920 design is fitted inside the safe area; a tall phone shows
  /// more above and below it. A page's header rises by [tallUp] (clear of the
  /// status bar) and its bottom keys settle by [tallDown] (clear of the gesture
  /// bar), each at most 240 design px; both are 0 on a 16:9 phone.
  double get tallUp => tallBands(game).$1;
  double get tallDown => tallBands(game).$2;
}

/// How far a page's header may rise and its bottom keys settle (design px).
(double, double) tallBands(WiggleGame game) {
  final v = game.visibleDesign, z = game.camera.viewfinder.zoom, pad = game.safeInsets;
  final up = (-v.top - pad.top / z - 14).clamp(0.0, 240.0).roundToDouble();
  final down = (v.bottom - kDesignH - pad.bottom / z - 14).clamp(0.0, 240.0).roundToDouble();
  return (up, down);
}

/// Vertical drag scrolling with inertia; [tapAt] reports a press that never
/// turned into a drag. Offsets grow as the content moves up.
class Scroller {
  /// [upward]: content y grows UP the screen (the home map's road), so a drag
  /// must move the offset the other way to keep the content under the finger.
  Scroller({this.min = 0, this.max = 0, this.upward = false});
  double min, max;
  final bool upward;
  double offset = 0, _vel = 0;
  double? _lastY;
  double _startY = 0, _lastT = 0;
  bool dragging = false;
  int? _pointer;
  Offset? _downAt;
  bool _caught = false; // this press stopped a moving list: it is not a tap

  void down(int pointer, Offset p, double ts) {
    if (_pointer != null) return;
    _pointer = pointer;
    _downAt = p;
    _lastY = p.dy;
    _startY = p.dy;
    _lastT = ts;
    _caught = _vel.abs() > 250;
    _vel = 0;
    dragging = false;
  }

  void move(int pointer, Offset p, double ts) {
    if (pointer != _pointer || _lastY == null) return;
    if (!dragging && (p.dy - _startY).abs() > 24) dragging = true;
    if (dragging) {
      final dy = (p.dy - _lastY!) * (upward ? -1 : 1);
      offset = (offset - dy).clamp(min - 120, max + 120);
      final dt = math.max(1.0, ts - _lastT);
      _vel = -dy / dt * 1000 * 0.8 + _vel * 0.2;
    }
    _lastY = p.dy;
    _lastT = ts;
  }

  /// Returns the press point if this was a tap (not a drag, and not the touch
  /// that caught a gliding list), else null. A drag that came to rest before
  /// the finger lifted ([ts], ms) does not fling.
  Offset? up(int pointer, Offset p, [double? ts]) {
    if (pointer != _pointer) return null;
    _pointer = null;
    if (ts != null && ts - _lastT > 90) _vel = 0;
    final tap = dragging || _caught ? null : _downAt;
    _lastY = null;
    return tap;
  }

  void cancel(int pointer) {
    if (pointer == _pointer) {
      _pointer = null;
      _lastY = null;
    }
  }

  void update(double dt) {
    if (_pointer != null) return;
    offset += _vel * dt;
    _vel *= math.pow(0.04, dt).toDouble();
    if (_vel.abs() < 5) _vel = 0;
    // spring back inside the bounds
    if (offset < min) offset += (min - offset) * math.min(1, dt * 12);
    if (offset > max) offset += (max - offset) * math.min(1, dt * 12);
  }

  /// Mouse wheel: move by [d] at once (no glide).
  void nudge(double d) {
    offset = (offset + d).clamp(min, max);
    _vel = 0;
  }

  void jumpTo(double v) {
    offset = v.clamp(min, max);
    _vel = 0;
  }
}

// ---- candy shapes -------------------------------------------------------------
void candyCard(Canvas c, Rect r, {Color? face, Color? lip, double radius = 40, double depth = 12}) {
  face ??= harmony.card; // G-2: cards follow the board
  lip ??= harmony.cardLip;
  final rr = RRect.fromRectAndRadius(r, Radius.circular(radius));
  c.drawRRect(rr.shift(Offset(0, depth)), Paint()..color = lip);
  c.drawRRect(rr, Paint()..color = face);
}

void candyCircle(Canvas c, Offset o, double r, Color face, Color lip, {double depth = 10}) {
  c.drawCircle(o.translate(0, depth), r, Paint()..color = lip);
  c.drawCircle(o, r, Paint()..color = face);
  c.drawOval(Rect.fromCenter(center: o.translate(-r * 0.15, -r * 0.45), width: r * 0.9, height: r * 0.32),
      Paint()..color = Palette.white.withValues(alpha: 0.32));
}

Paint _stroke(Color c, double w) => Paint()
  ..style = PaintingStyle.stroke
  ..strokeWidth = w
  ..strokeCap = StrokeCap.round
  ..strokeJoin = StrokeJoin.round
  ..color = c;

/// Vector icons, centred on the origin, [s] = icon size.
abstract final class Icons2 {
  static void lock(Canvas c, double s, Color color) {
    c.drawRRect(RRect.fromRectAndRadius(Rect.fromCenter(center: Offset(0, s * 0.12), width: s * 0.62, height: s * 0.48),
        Radius.circular(s * 0.1)), Paint()..color = color);
    c.drawArc(Rect.fromCircle(center: Offset(0, -s * 0.12), radius: s * 0.2), math.pi, math.pi, false, _stroke(color, s * 0.1));
  }

  static void play(Canvas c, double s, Color color) {
    c.drawPath(
        Path()
          ..moveTo(-s * 0.22, -s * 0.3)
          ..lineTo(s * 0.32, 0)
          ..lineTo(-s * 0.22, s * 0.3)
          ..close(),
        Paint()..color = color);
  }

  static void pause(Canvas c, double s, Color color) {
    final p = Paint()..color = color;
    for (final x in [-s * 0.16, s * 0.16]) {
      c.drawRRect(RRect.fromRectAndRadius(Rect.fromCenter(center: Offset(x, 0), width: s * 0.17, height: s * 0.56),
          Radius.circular(s * 0.06)), p);
    }
  }

  static void gallery(Canvas c, double s, Color color) {
    c.drawRRect(RRect.fromRectAndRadius(Rect.fromCenter(center: Offset.zero, width: s * 0.78, height: s * 0.62),
        Radius.circular(s * 0.08)), _stroke(color, s * 0.08));
    c.drawPath(
        Path()
          ..moveTo(-s * 0.28, s * 0.2)
          ..lineTo(-s * 0.06, -s * 0.06)
          ..lineTo(s * 0.08, s * 0.08)
          ..lineTo(s * 0.18, -s * 0.02)
          ..lineTo(s * 0.3, s * 0.2),
        _stroke(color, s * 0.07));
    c.drawCircle(Offset(s * 0.17, -s * 0.15), s * 0.06, Paint()..color = color);
  }

  static void zen(Canvas c, double s, Color color) {
    // a calm leaf
    final p = Path()
      ..moveTo(0, s * 0.36)
      ..quadraticBezierTo(-s * 0.42, 0, 0, -s * 0.36)
      ..quadraticBezierTo(s * 0.42, 0, 0, s * 0.36);
    c.drawPath(p, _stroke(color, s * 0.08));
    c.drawLine(Offset(0, s * 0.36), Offset(0, -s * 0.2), _stroke(color, s * 0.06));
  }

  static void skins(Canvas c, double s, Color color) {
    // a little wiggle snake
    final p = Path()..moveTo(-s * 0.34, s * 0.16);
    p.cubicTo(-s * 0.2, -s * 0.2, 0, s * 0.3, s * 0.12, -s * 0.06);
    c.drawPath(p, _stroke(color, s * 0.13));
    c.drawCircle(Offset(s * 0.2, -s * 0.16), s * 0.13, Paint()..color = color);
  }

  /// R-1: Slide Lab — a jigsaw block with a power bolt.
  static void lab(Canvas c, double s, Color color) {
    final r = Rect.fromCenter(center: Offset(-s * 0.04, s * 0.04), width: s * 0.62, height: s * 0.62);
    c.drawRRect(RRect.fromRectAndRadius(r, Radius.circular(s * 0.12)), _stroke(color, s * 0.08));
    c.drawCircle(Offset(r.right + s * 0.05, r.center.dy), s * 0.1, Paint()..color = color); // the knob
    c.drawPath(
        Path()
          ..moveTo(s * 0.02, -s * 0.2)
          ..lineTo(-s * 0.14, s * 0.06)
          ..lineTo(-s * 0.02, s * 0.06)
          ..lineTo(-s * 0.08, s * 0.26)
          ..lineTo(s * 0.1, -s * 0.02)
          ..lineTo(-s * 0.02, -s * 0.02)
          ..close(),
        Paint()..color = color);
  }

  /// R-1: Slide Lab boosters.
  static void hammer(Canvas c, double s, Color color) {
    c.save();
    c.rotate(-math.pi / 4);
    c.drawRRect(RRect.fromRectAndRadius(Rect.fromCenter(center: Offset(0, -s * 0.2), width: s * 0.56, height: s * 0.24), Radius.circular(s * 0.06)),
        Paint()..color = color);
    c.drawLine(Offset(0, -s * 0.1), Offset(0, s * 0.38), _stroke(color, s * 0.1));
    c.restore();
  }

  static void swap(Canvas c, double s, Color color) {
    final st = _stroke(color, s * 0.08);
    c.drawLine(Offset(-s * 0.3, -s * 0.14), Offset(s * 0.3, -s * 0.14), st);
    c.drawPath(Path()..moveTo(s * 0.16, -s * 0.28)..lineTo(s * 0.3, -s * 0.14)..lineTo(s * 0.16, 0), st);
    c.drawLine(Offset(s * 0.3, s * 0.16), Offset(-s * 0.3, s * 0.16), st);
    c.drawPath(Path()..moveTo(-s * 0.16, s * 0.02)..lineTo(-s * 0.3, s * 0.16)..lineTo(-s * 0.16, s * 0.3), st);
  }

  static void wand(Canvas c, double s, Color color) {
    c.drawLine(Offset(-s * 0.32, s * 0.32), Offset(s * 0.12, -s * 0.12), _stroke(color, s * 0.1));
    final p = Paint()..color = color;
    for (final (o, r) in [(Offset(s * 0.24, -s * 0.24), s * 0.1), (Offset(s * 0.34, s * 0.02), s * 0.05), (Offset(-s * 0.02, -s * 0.34), s * 0.05)]) {
      c.drawPath(
          Path()
            ..moveTo(o.dx, o.dy - r * 1.6)
            ..lineTo(o.dx + r * 0.5, o.dy - r * 0.5)
            ..lineTo(o.dx + r * 1.6, o.dy)
            ..lineTo(o.dx + r * 0.5, o.dy + r * 0.5)
            ..lineTo(o.dx, o.dy + r * 1.6)
            ..lineTo(o.dx - r * 0.5, o.dy + r * 0.5)
            ..lineTo(o.dx - r * 1.6, o.dy)
            ..lineTo(o.dx - r * 0.5, o.dy - r * 0.5)
            ..close(),
          p);
    }
  }

  static void gear(Canvas c, double s, Color color) {
    final p = Paint()..color = color;
    for (var i = 0; i < 8; i++) {
      c.save();
      c.rotate(i * math.pi / 4);
      c.drawRRect(RRect.fromRectAndRadius(Rect.fromCenter(center: Offset(0, -s * 0.3), width: s * 0.16, height: s * 0.18),
          Radius.circular(s * 0.04)), p);
      c.restore();
    }
    c.drawCircle(Offset.zero, s * 0.27, p);
    c.drawCircle(Offset.zero, s * 0.1, Paint()..color = Palette.white);
  }

  static void home(Canvas c, double s, Color color) {
    final p = Path()
      ..moveTo(-s * 0.34, -s * 0.02)
      ..lineTo(0, -s * 0.34)
      ..lineTo(s * 0.34, -s * 0.02);
    c.drawPath(p, _stroke(color, s * 0.09));
    c.drawRRect(RRect.fromRectAndRadius(Rect.fromLTRB(-s * 0.24, -s * 0.06, s * 0.24, s * 0.32), Radius.circular(s * 0.05)),
        _stroke(color, s * 0.09));
  }

  static void bulb(Canvas c, double s, Color color) {
    c.drawCircle(Offset(0, -s * 0.08), s * 0.24, _stroke(color, s * 0.08));
    c.drawLine(Offset(-s * 0.1, s * 0.24), Offset(s * 0.1, s * 0.24), _stroke(color, s * 0.08));
    c.drawLine(Offset(-s * 0.07, s * 0.36), Offset(s * 0.07, s * 0.36), _stroke(color, s * 0.08));
  }

  /// E-7: step back — two chevrons pointing back.
  static void rewind(Canvas c, double s, Color color) {
    final p = _stroke(color, s * 0.1)
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    for (final dx in [-0.16, 0.12]) {
      c.drawPath(
          Path()
            ..moveTo(s * (dx + 0.14), -s * 0.2)
            ..lineTo(s * (dx - 0.06), 0)
            ..lineTo(s * (dx + 0.14), s * 0.2),
          p);
    }
  }

  /// A small 'video' badge for rewarded actions.
  static void video(Canvas c, double s, Color color) {
    c.drawRRect(RRect.fromRectAndRadius(Rect.fromCenter(center: Offset(-s * 0.06, 0), width: s * 0.6, height: s * 0.44),
        Radius.circular(s * 0.08)), Paint()..color = color);
    c.drawPath(
        Path()
          ..moveTo(s * 0.22, -s * 0.12)
          ..lineTo(s * 0.4, -s * 0.22)
          ..lineTo(s * 0.4, s * 0.22)
          ..lineTo(s * 0.22, s * 0.12)
          ..close(),
        Paint()..color = color);
  }

  /// F-11: stopwatch for the speed timer.
  static void timer(Canvas c, double s, Color color) {
    c.drawCircle(Offset(0, s * 0.06), s * 0.3, _stroke(color, s * 0.08));
    c.drawLine(Offset(0, -s * 0.24), Offset(0, -s * 0.34), _stroke(color, s * 0.08));
    c.drawLine(Offset(-s * 0.1, -s * 0.36), Offset(s * 0.1, -s * 0.36), _stroke(color, s * 0.08));
    c.drawLine(Offset(0, s * 0.06), Offset(s * 0.12, -s * 0.06), _stroke(color, s * 0.07));
  }

  // ---- G-1 pause-sheet switches ----
  static void sound(Canvas c, double s, Color color) {
    c.drawPath(
        Path()
          ..moveTo(-s * 0.34, -s * 0.1)
          ..lineTo(-s * 0.18, -s * 0.1)
          ..lineTo(s * 0.02, -s * 0.27)
          ..lineTo(s * 0.02, s * 0.27)
          ..lineTo(-s * 0.18, s * 0.1)
          ..lineTo(-s * 0.34, s * 0.1)
          ..close(),
        Paint()..color = color);
    final st = _stroke(color, s * 0.08);
    c.drawArc(Rect.fromCircle(center: Offset(s * 0.02, 0), radius: s * 0.17), -0.9, 1.8, false, st);
    c.drawArc(Rect.fromCircle(center: Offset(s * 0.02, 0), radius: s * 0.31), -0.9, 1.8, false, st);
  }

  static void music(Canvas c, double s, Color color) {
    final st = _stroke(color, s * 0.08);
    c.drawPath(
        Path()
          ..moveTo(-s * 0.12, s * 0.2)
          ..lineTo(-s * 0.12, -s * 0.26)
          ..lineTo(s * 0.26, -s * 0.34)
          ..lineTo(s * 0.26, s * 0.12),
        st);
    final p = Paint()..color = color;
    c.drawOval(Rect.fromCenter(center: Offset(-s * 0.2, s * 0.22), width: s * 0.22, height: s * 0.17), p);
    c.drawOval(Rect.fromCenter(center: Offset(s * 0.18, s * 0.14), width: s * 0.22, height: s * 0.17), p);
  }

  static void vibrate(Canvas c, double s, Color color) {
    final st = _stroke(color, s * 0.08);
    c.drawRRect(RRect.fromRectAndRadius(Rect.fromCenter(center: Offset.zero, width: s * 0.34, height: s * 0.6), Radius.circular(s * 0.07)), st);
    c.drawLine(Offset(-s * 0.32, -s * 0.12), Offset(-s * 0.32, s * 0.12), st);
    c.drawLine(Offset(s * 0.32, -s * 0.12), Offset(s * 0.32, s * 0.12), st);
  }

  // ---- P-8 focus mode ----
  /// Four corner brackets pointing outward (enter focus) / inward (leave it).
  static void _corners(Canvas c, double s, Color color, bool outward) {
    final st = _stroke(color, s * 0.1);
    final a = s * (outward ? 0.34 : 0.12), b = s * (outward ? 0.12 : 0.34);
    for (final sx in [-1.0, 1.0]) {
      for (final sy in [-1.0, 1.0]) {
        // the bracket's corner sits at distance a from the centre, its arms reach to b
        c.drawPath(
            Path()
              ..moveTo(sx * a, sy * b)
              ..lineTo(sx * a, sy * a)
              ..lineTo(sx * b, sy * a),
            st);
      }
    }
  }

  static void expand(Canvas c, double s, Color color) => _corners(c, s, color, true);
  static void compress(Canvas c, double s, Color color) => _corners(c, s, color, false);

  static void plus(Canvas c, double s, Color color) {
    final st = _stroke(color, s * 0.12);
    c.drawLine(Offset(-s * 0.26, 0), Offset(s * 0.26, 0), st);
    c.drawLine(Offset(0, -s * 0.26), Offset(0, s * 0.26), st);
  }

  static void minus(Canvas c, double s, Color color) =>
      c.drawLine(Offset(-s * 0.26, 0), Offset(s * 0.26, 0), _stroke(color, s * 0.12));

  /// "Fit the board": a rounded frame with a dot in the middle.
  static void fit(Canvas c, double s, Color color) {
    c.drawRRect(RRect.fromRectAndRadius(Rect.fromCenter(center: Offset.zero, width: s * 0.66, height: s * 0.66),
        Radius.circular(s * 0.14)), _stroke(color, s * 0.09));
    c.drawCircle(Offset.zero, s * 0.09, Paint()..color = color);
  }

  static void close(Canvas c, double s, Color color) {
    final st = _stroke(color, s * 0.13);
    c.drawLine(Offset(-s * 0.22, -s * 0.22), Offset(s * 0.22, s * 0.22), st);
    c.drawLine(Offset(s * 0.22, -s * 0.22), Offset(-s * 0.22, s * 0.22), st);
  }

  static void check(Canvas c, double s, Color color) {
    c.drawPath(
        Path()
          ..moveTo(-s * 0.26, 0)
          ..lineTo(-s * 0.06, s * 0.2)
          ..lineTo(s * 0.28, -s * 0.2),
        _stroke(color, s * 0.13));
  }
}

// ---- paintings ------------------------------------------------------------------
/// Draws a chapter painting into [r]: the whole outline as a pale ghost, then
/// the first [fraction] of its length in [color] (one fragment per completed
/// level). Uses the same 'fit' mapping family as the finale ghosts.
/// Paintings sit still on the map and in the gallery, so each is recorded
/// once into a Picture (in its own box) and replayed; only animated ones (the
/// escape banner's growing fragment, the chapter celebration) pass
/// `still: false` and rebuild their coloured stroke per frame.
///
/// X-2 (the owner: "heavenly beautiful"): the same pictures, a new look —
/// unless [sky] is off (the chapter welcome has its own sky, the live window
/// is tiny) each painting sits on its own little heaven: a dawn gradient,
/// a soft sunburst with light rays, cloud wisps and stardust; the unpainted
/// outline is a fine dotted silver thread; the painted part is a glowing
/// ribbon that flows from the trail colour through gold to rose, with a
/// bright core and gold twinkles along it; a finished painting is gilded.
/// Layered strokes and gradients only (no blur), recorded once when still.
void drawPainting(Canvas c, Rect r, List<(double, double)?> pts, double fraction, Color color,
    {Color ghost = Palette.ghost, double width = 0.045, bool still = true, bool sky = true, double pad = 0, bool round = false}) {
  final f = fraction.clamp(0.0, 1.0);
  c.save();
  c.translate(r.left, r.top);
  if (still) {
    final key = (pts, r.width, r.height, f, color, ghost, width, sky, pad, round);
    var pic = _paintingPics[key];
    if (pic == null) {
      if (_paintingPics.length > 80) {
        // E-9: free the native pictures, not just the map
        for (final p in _paintingPics.values) {
          p.dispose();
        }
        _paintingPics.clear();
      }
      final rec = PictureRecorder();
      _drawPainting(Canvas(rec), r.size, pts, f, color, ghost, width, sky, pad, round);
      pic = _paintingPics[key] = rec.endRecording();
    }
    c.drawPicture(pic);
  } else {
    _drawPainting(c, r.size, pts, f, color, ghost, width, sky, pad, round);
  }
  c.restore();
}

// ===== X-2: HEAVENLY PAINTINGS =====
final Map<Object, Picture> _heavens = {};

/// The painting's little heaven, recorded once per size + colour.
void _heaven(Canvas c, Size size, Color color, double fraction) {
  final key = (size, color);
  var pic = _heavens[key];
  if (pic == null) {
    if (_heavens.length > 40) {
      for (final p in _heavens.values) {
        p.dispose();
      }
      _heavens.clear();
    }
    final rec = PictureRecorder();
    _paintHeaven(Canvas(rec), size, color);
    pic = _heavens[key] = rec.endRecording();
  }
  c.drawPicture(pic);
  // nothing painted yet: the heaven waits, paler, like a sky before sunrise
  if (fraction <= 0) {
    c.drawRect(Offset.zero & size, Paint()..color = const Color(0xFFFFFFFF).withValues(alpha: 0.38));
  }
}

/// Pastel heaven colours drawn from the trail colour (so skins still change
/// the paintings: cosmetics change the paintings).
(Color, Color, Color, Color) heavenTones(Color c) {
  final h = HSLColor.fromColor(c);
  Color tone(double dh, double s, double l) => HSLColor.fromAHSL(1, (h.hue + dh) % 360, s, l).toColor();
  return (
    tone(200, 0.55, 0.88), // top: a soft complementary lavender / sky
    const Color(0xFFFFF7EC), // middle: warm cream light
    Color.lerp(const Color(0xFFFFDDBD), tone(0, 0.7, 0.86), 0.22)!, // bottom: peach-gold glow, a breath of the trail
    Color.lerp(const Color(0xFFFF8FB8), c, 0.2)!, // rose: the ribbon's far end, warm on every skin
  );
}

void _paintHeaven(Canvas c, Size size, Color color) {
  final rect = Offset.zero & size;
  final s = size.shortestSide;
  final (top, mid, low, _) = heavenTones(color);
  c.drawRect(
      rect,
      Paint()
        ..shader = Gradient.linear(rect.topCenter, rect.bottomCenter, [top, mid, low], const [0, 0.55, 1]));
  // sunburst behind the picture
  final sun = Offset(size.width * 0.5, size.height * 0.22);
  c.drawCircle(
      sun,
      s * 0.75,
      Paint()
        ..shader = Gradient.radial(sun, s * 0.75, [
          const Color(0xFFFFE7A8).withValues(alpha: 0.75),
          const Color(0xFFFFF1CF).withValues(alpha: 0.28),
          const Color(0x00FFF1CF),
        ], const [0, 0.45, 1]));
  // light rays fanning down from the sun
  final ray = Paint()..color = const Color(0xFFFFFFFF).withValues(alpha: 0.16);
  for (var i = 0; i < 11; i++) {
    final a = math.pi * (0.08 + 0.84 * i / 10);
    final w = (i.isEven ? 0.05 : 0.025);
    final far = s * 1.6;
    c.drawPath(
        Path()
          ..moveTo(sun.dx, sun.dy)
          ..lineTo(sun.dx + math.cos(a - w) * far, sun.dy + math.sin(a - w) * far)
          ..lineTo(sun.dx + math.cos(a + w) * far, sun.dy + math.sin(a + w) * far)
          ..close(),
        ray);
  }
  // cloud wisps along the bottom and the sides
  final cloud = Paint()..color = const Color(0xFFFFFFFF).withValues(alpha: 0.42);
  final rng = math.Random(color.toARGB32());
  for (final (cx, cy, k) in [(0.12, 0.86, 1.0), (0.82, 0.9, 1.2), (0.5, 0.97, 1.4), (0.9, 0.35, 0.7), (0.06, 0.42, 0.6)]) {
    final o = Offset(size.width * cx, size.height * cy);
    for (var j = 0; j < 4; j++) {
      final r0 = s * (0.055 + 0.02 * (j % 3)) * k; // soft flat puffs, wider than tall
      c.drawOval(Rect.fromCenter(center: o + Offset((j - 1.5) * s * 0.08 * k, -(j % 2) * s * 0.025 * k), width: r0 * 2.6, height: r0 * 1.3), cloud);
    }
  }
  // stardust
  for (var i = 0; i < 18; i++) {
    final p = Offset(rng.nextDouble() * size.width, rng.nextDouble() * size.height * 0.8);
    final gold = i % 3 == 0;
    c.drawCircle(p, s * (0.004 + rng.nextDouble() * 0.006),
        Paint()..color = (gold ? const Color(0xFFFFD873) : const Color(0xFFFFFFFF)).withValues(alpha: 0.55 + rng.nextDouble() * 0.4));
  }
}

/// A four-point twinkle at [p], radius [r].
void _twinkle(Canvas c, Offset p, double r, Color col) {
  final path = Path()
    ..moveTo(p.dx, p.dy - r)
    ..quadraticBezierTo(p.dx, p.dy, p.dx + r, p.dy)
    ..quadraticBezierTo(p.dx, p.dy, p.dx, p.dy + r)
    ..quadraticBezierTo(p.dx, p.dy, p.dx - r, p.dy)
    ..quadraticBezierTo(p.dx, p.dy, p.dx, p.dy - r)
    ..close();
  c.drawCircle(p, r * 0.55, Paint()..color = col.withValues(alpha: 0.25));
  c.drawPath(path, Paint()..color = col);
  c.drawCircle(p, r * 0.16, Paint()..color = const Color(0xFFFFFFFF));
}

final Map<Object, Picture> _paintingPics = {};
final Map<Object, (List<(Offset, Offset)>, double)> _paintingSegs = {};

void _drawPainting(Canvas c, Size size, List<(double, double)?> pts, double fraction, Color color, Color ghost, double width, bool sky, double pad, bool round) {
  if (_paintingSegs.length > 80) _paintingSegs.clear(); // E-9: bounded
  final (segs, total) = _paintingSegs.putIfAbsent((pts, size, pad), () {
    final map = pictureMapper(pts, 'fit');
    // X-2: [pad] keeps the picture inside its heaven, which fills the rect
    Offset at((double, double) p) {
      final (u, v) = map(p);
      return Offset(pad + u * (size.width - pad * 2), pad + v * (size.height - pad * 2));
    }

    final segs = <(Offset, Offset)>[];
    var total = 0.0;
    for (var i = 1; i < pts.length; i++) {
      final a = pts[i - 1], b = pts[i];
      if (a == null || b == null) continue;
      final s = (at(a), at(b));
      segs.add(s);
      total += (s.$2 - s.$1).distance;
    }
    return (segs, total);
  });
  final w = (size.shortestSide - pad * 2) * width;
  if (!sky) {
    // the old plain look (welcome card, live window): solid ghost + ribbon
    final g = _stroke(ghost, w);
    for (final (a, b) in segs) {
      c.drawLine(a, b, g);
    }
  } else {
    // X-3: [round] = a circular window (the chapter welcome)
    final clip = RRect.fromRectAndRadius(Offset.zero & size, Radius.circular(round ? size.shortestSide / 2 : size.shortestSide * 0.09));
    c.save();
    c.clipRRect(clip);
    _heaven(c, size, color, fraction);
    // the unpainted outline: a fine dotted silver thread
    final dot = Paint()..color = const Color(0xFF9A93B4).withValues(alpha: 0.55);
    final step = w * 1.9;
    var carry = 0.0;
    for (final (a, b) in segs) {
      final len = (b - a).distance;
      var d = carry;
      while (d < len) {
        c.drawCircle(Offset.lerp(a, b, d / len)!, w * 0.32, dot);
        d += step;
      }
      carry = d - len;
    }
  }
  if (fraction <= 0) {
    if (sky) c.restore();
    return;
  }
  var left = total * fraction;
  final path = Path();
  Offset? tip;
  final marks = <Offset>[];
  var walked = 0.0, nextMark = total / 7;
  for (final (a, b) in segs) {
    if (left <= 0) break;
    final len = (b - a).distance;
    final end = len <= left ? b : Offset.lerp(a, b, left / len)!;
    path
      ..moveTo(a.dx, a.dy)
      ..lineTo(end.dx, end.dy);
    while (sky && nextMark <= walked + math.min(len, left) && nextMark < total * fraction - total * 0.04) {
      marks.add(Offset.lerp(a, b, (nextMark - walked) / len)!);
      nextMark += total / 7;
    }
    walked += len;
    left -= len;
    tip = end;
  }
  if (!sky) {
    c.drawPath(path, _stroke(color.withValues(alpha: 0.3), w * 2.2));
    c.drawPath(path, _stroke(color, w * 1.25));
    return;
  }
  final (_, _, _, rose) = heavenTones(color);
  const gold = Color(0xFFFFC95C);
  final bounds = Offset.zero & size;
  // aura: soft layered halos (no blur)
  c.drawPath(path, _stroke(gold.withValues(alpha: 0.12), w * 4.2));
  c.drawPath(path, _stroke(Color.lerp(color, gold, 0.4)!.withValues(alpha: 0.22), w * 2.7));
  // the ribbon: trail colour → gold → rose across the picture
  c.drawPath(
      path,
      _stroke(color, w * 1.6)
        ..shader = Gradient.linear(bounds.topLeft, bounds.bottomRight, [color, Color.lerp(color, gold, 0.55)!, rose], const [0, 0.5, 1]));
  // a bright core, like light running through it
  c.drawPath(path, _stroke(const Color(0xFFFFFFFF).withValues(alpha: 0.55), w * 0.3));
  for (final m in marks) {
    _twinkle(c, m, w * 1.5, gold);
  }
  if (tip != null && fraction < 1) _twinkle(c, tip, w * 2.4, const Color(0xFFFFF1C4));
  if (fraction >= 1) {
    // finished: the painting is gilded
    final rim = RRect.fromRectAndRadius(bounds.deflate(w * 0.5), Radius.circular(round ? size.shortestSide / 2 : size.shortestSide * 0.09));
    c.drawRRect(rim, _stroke(gold.withValues(alpha: 0.25), w * 2.4));
    c.drawRRect(
        rim,
        _stroke(gold, w * 0.7)
          ..shader = Gradient.linear(bounds.topLeft, bounds.bottomRight, const [Color(0xFFFFE9A6), Color(0xFFE0A93A), Color(0xFFFFF4C9), Color(0xFFD99A2B)], const [0, 0.35, 0.65, 1]));
    for (final (u, v) in round
        ? [(0.15, 0.15), (0.85, 0.15), (0.15, 0.85), (0.85, 0.85)]
        : [(0.0, 0.0), (1.0, 0.0), (0.0, 1.0), (1.0, 1.0)]) {
      _twinkle(c, Offset(u * size.width + (u < 0.5 ? w * 2 : -w * 2), v * size.height + (v < 0.5 ? w * 2 : -w * 2)), w * 1.8, const Color(0xFFFFF1C4));
    }
  }
  c.restore();
}

/// X-2: a slow band of light that passes over a painted painting every few
/// seconds (one authored moment — Emil Kowalski / impeccable: rare, slow,
/// eased); [phase] staggers neighbouring cards. Off under reduce effects /
/// lowFx (the caller decides). One gradient rect, clipped — no blur.
void paintingShine(Canvas c, RRect window, double t, {double phase = 0, double period = 5.5}) {
  final k = ((t + phase) % period) / 1.4; // the sweep takes 1.4 s, then rests
  if (k >= 1) return;
  final e = 1 - math.pow(1 - k, 3).toDouble(); // ease-out
  final r = window.outerRect;
  final x = r.left - r.width * 0.6 + (r.width * 2.2) * e;
  c.save();
  c.clipRRect(window);
  c.drawRect(
      r,
      Paint()
        ..shader = Gradient.linear(Offset(x - r.width * 0.25, r.top), Offset(x + r.width * 0.25, r.bottom), [
          const Color(0x00FFFFFF),
          const Color(0xFFFFFFFF).withValues(alpha: 0.42 * (1 - k * 0.5)),
          const Color(0x00FFFFFF),
        ], const [0, 0.5, 1]));
  c.restore();
}

// ===== X-4: LIVING PAINTINGS (gallery + map, like the welcome) =====

/// X-4: how far a painting has traced itself in since it first came into
/// view ([seen] holds the moment each [key] was first drawn). It eases from
/// 0 to 1 over [dur] seconds after a short [delay], so the picture draws
/// itself stroke by stroke like the chapter welcome. 1 when [calm].
double paintingReveal(Map<int, double> seen, int key, double t, {bool calm = false, double delay = 0.15, double dur = 1.6}) {
  if (calm) return 1;
  final start = seen.putIfAbsent(key, () => t);
  final k = ((t - start - delay) / dur).clamp(0.0, 1.0);
  return 1 - math.pow(1 - k, 3).toDouble(); // ease-out, like the welcome
}

/// X-4: the welcome's gilded ring for a gallery / map window — a soft golden
/// aura of fine layered rings outside it and a gold rim catching the light
/// as it slowly turns (sweep gradient; still when [calm]). [glow] 0..1 fades
/// it in (a painting with nothing painted keeps a plain rim). No blur.
void goldenRim(Canvas c, RRect window, double t, {double glow = 1, bool calm = false, double width = 5, double phase = 0}) {
  if (glow <= 0) return;
  final o = window.center;
  for (var i = 6; i >= 1; i--) {
    c.drawRRect(window.inflate(2 + i * 3.5), Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.5
      ..color = const Color(0xFFFFE4A0).withValues(alpha: 0.05 * glow));
  }
  final turn = calm ? 0.0 : (t + phase) * 0.6;
  final a = glow;
  c.drawRRect(window, Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = width
    ..shader = Gradient.sweep(o, [
      const Color(0xFFFFE9A6).withValues(alpha: a),
      const Color(0xFFF2B84B).withValues(alpha: a),
      const Color(0xFFFFF7D6).withValues(alpha: a),
      const Color(0xFFD9A03A).withValues(alpha: a),
      const Color(0xFFFFE9A6).withValues(alpha: a),
    ], const [0, 0.25, 0.5, 0.75, 1], TileMode.clamp, turn, turn + math.pi * 2));
}
