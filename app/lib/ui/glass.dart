// ===== G-1: GLASS KIT =====
// The game's frosted-glass surfaces: smoked panels that float over the candy
// world, with a bright top edge, a dark lower edge and a soft shadow. Our own
// take on the material (no platform assets): candy stays for the ONE main
// action on a screen, everything else is glass.
//
// 60 fps rule: nothing here blurs per frame. Panels are a few flat draws; the
// only real blur is [Frost], which blurs a quarter-size snapshot of the scene
// ONCE when a sheet opens and then draws that bitmap.
import 'dart:math' as math;
import 'dart:ui';

import 'package:flame/components.dart' show Component;

import 'harmony.dart';

abstract final class Glass {
  /// Smoked glass over the bright world (HUD bars, chips, stand-alone keys):
  /// ~70 %, no live blur behind it, so a little denser than a blurred pane.
  /// G-2: smoked in the board's own hue ([harmony]).
  static Color get smoke => harmony.smoke;

  /// A sheet over a frosted (blurred + dimmed) scene.
  static Color get sheet => harmony.sheet;
  static const Color edge = Color(0x40FFFFFF);
  static const Color text = Color(0xFFFFFFFF);
  static const Color textSoft = Color(0xD9FFFFFF);
  static const Color shadow = Color(0x52101630);
  static const Color scrim = Color(0x75080C1E);

  /// A raised key resting on a glass panel.
  static const Color puck = Color(0x2EFFFFFF);
  static const Color puckEdge = Color(0x52FFFFFF);
  static const Color on = Color(0xFFF4F7FF); // a switched-on key: solid white (shape, not hue alone)
  static Color get onInk => harmony == Harmony.candy || harmony.neon ? const Color(0xFF1B2550) : harmony.ink; // S-1: dark on the white switched-on key
}

final Paint _fill = Paint();
final Paint _line = Paint()..style = PaintingStyle.stroke;

/// A glass panel: shadow, smoked body, hairline edge, bright top rim and dark
/// lower rim. [r] is its rounded rect.
void glassPanel(Canvas c, RRect r, {Color? color, double lift = 14}) {
  color ??= Glass.smoke;
  if (lift > 0) c.drawRRect(r.shift(Offset(0, lift)).inflate(2), _fill..color = Glass.shadow);
  c.drawRRect(r, _fill..color = color);
  c.drawRRect(r.deflate(1), _line
    ..strokeWidth = 2
    ..color = Glass.edge);
  // the rims: clipped slivers of a stroke, bright on top, dark underneath
  c.save();
  c.clipRect(Rect.fromLTRB(r.left, r.top, r.right, r.top + math.min(r.height / 2, r.tlRadiusY + 2)));
  c.drawRRect(r.deflate(2.5), _line
    ..strokeWidth = 3
    ..color = const Color(0x66FFFFFF));
  c.restore();
  c.save();
  c.clipRect(Rect.fromLTRB(r.left, r.bottom - math.min(r.height / 2, r.blRadiusY + 2), r.right, r.bottom));
  c.drawRRect(r.deflate(2.5), _line
    ..strokeWidth = 3
    ..color = const Color(0x47000000));
  c.restore();
}

void glassRect(Canvas c, Rect r, {double radius = 48, Color? color, double lift = 14}) =>
    glassPanel(c, RRect.fromRectAndRadius(r, Radius.circular(radius)), color: color, lift: lift);

/// A round or pill key. [press] 0..1 sinks and dims it; [on] makes it solid
/// white (a switched-on toggle); [solo] keys stand alone on the scene (smoked),
/// the others rest on a panel (light).
void glassKey(Canvas c, Rect rect, {double press = 0, bool on = false, bool solo = false}) {
  final sink = 5 * press;
  final r = RRect.fromRectAndRadius(rect.shift(Offset(0, sink)), Radius.circular(rect.shortestSide / 2));
  c.drawRRect(r.shift(Offset(0, 9 - sink)), _fill..color = Glass.shadow);
  if (on) {
    c.drawRRect(r, _fill..color = const Color(0xFFC8D2F2)); // lower lip
    c.drawRRect(RRect.fromRectAndRadius(Rect.fromLTRB(r.left, r.top, r.right, r.bottom - 6), r.tlRadius), _fill..color = Glass.on);
  } else {
    c.drawRRect(r, _fill..color = solo ? Glass.smoke : Glass.puck);
    c.drawRRect(r.deflate(1), _line
      ..strokeWidth = 2
      ..color = solo ? Glass.edge : Glass.puckEdge);
    c.save();
    c.clipRect(Rect.fromLTRB(r.left, r.top, r.right, r.top + r.height * 0.42));
    c.drawRRect(r.deflate(2.5), _line
      ..strokeWidth = 3
      ..color = const Color(0x73FFFFFF));
    c.restore();
    c.save();
    c.clipRect(Rect.fromLTRB(r.left, r.bottom - r.height * 0.36, r.right, r.bottom));
    c.drawRRect(r.deflate(2.5), _line
      ..strokeWidth = 3
      ..color = const Color(0x40000000));
    c.restore();
  }
  if (press > 0.01) c.drawRRect(r, _fill..color = Color.fromRGBO(8, 12, 30, 0.22 * press));
}

/// A frosted snapshot of the scene behind a modal sheet: the given components
/// are rendered once at quarter size, blurred once, and that bitmap is drawn
/// (with a dark scrim) for as long as the sheet is open.
class Frost {
  Image? _img;
  Rect _area = Rect.zero;
  final Paint _paint = Paint()..filterQuality = FilterQuality.medium;

  bool get ready => _img != null;

  void capture(Iterable<Component> layers, Rect area, double pixelScale) {
    clear();
    try {
      final s = (pixelScale * 0.25).clamp(0.08, 1.0);
      final w = (area.width * s).ceil(), h = (area.height * s).ceil();
      final rec = PictureRecorder();
      final c = Canvas(rec)
        ..scale(s)
        ..translate(-area.left, -area.top);
      for (final l in layers) {
        l.renderTree(c);
      }
      final pic = rec.endRecording();
      final raw = pic.toImageSync(w, h);
      pic.dispose();
      final rec2 = PictureRecorder();
      Canvas(rec2).drawImage(raw, Offset.zero, Paint()..imageFilter = ImageFilter.blur(sigmaX: 5, sigmaY: 5, tileMode: TileMode.clamp));
      final pic2 = rec2.endRecording();
      _img = pic2.toImageSync(w, h);
      pic2.dispose();
      raw.dispose();
      _area = area;
    } catch (_) {
      _img = null; // no raster surface (some tests): the scrim alone is drawn
    }
  }

  void clear() {
    _img?.dispose();
    _img = null;
  }

  /// Draws the frosted scene (if captured) and the scrim over [visible].
  void draw(Canvas c, Rect visible) {
    final img = _img;
    if (img != null) {
      c.drawImageRect(img, Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble()), _area, _paint);
    }
    c.drawRect(visible, _fill..color = img != null ? Glass.scrim : harmony.overlay);
  }
}

/// S-1: soft shadows are tinted with the menus' ink — black on Neon (whose ink is light).
Color get _shadowInk => harmony.neon ? const Color(0xFF000000) : harmony.ink;

// ===== C-2: FROST CARD =====
/// A light frosted card for the calm map and pages: milky glass over the sky
/// with a soft shadow, a bright hairline and a brighter top rim.
void frostCard(Canvas c, Rect r, {double radius = 44, double alpha = 0.66}) {
  final rr = RRect.fromRectAndRadius(r, Radius.circular(radius));
  c.drawRRect(rr.shift(const Offset(0, 10)).inflate(2), _fill..color = _shadowInk.withValues(alpha: 0.10));
  c.drawRRect(rr, _fill..color = harmony.card.withValues(alpha: alpha));
  c.drawRRect(rr.deflate(1.5), _line
    ..strokeWidth = 3
    ..color = harmony.rim);
  c.save();
  c.clipRRect(rr);
  c.drawRect(Rect.fromLTWH(r.left, r.top, r.width, math.min(18, r.height / 3)), _fill..color = const Color(0x33FFFFFF));
  c.restore();
}

/// A round frosted pebble (the map's badges): soft shadow, milky glass, bright
/// rim, a highlight; an optional coloured [glow] ring marks something live.
void frostPebble(Canvas c, Offset o, double r, {Color? glow}) {
  c.drawCircle(o.translate(0, 8), r, _fill..color = _shadowInk.withValues(alpha: 0.14));
  if (glow != null) {
    c.drawCircle(o, r + 6, _line
      ..strokeWidth = 6
      ..color = glow.withValues(alpha: 0.6));
  }
  c.drawCircle(o, r, _fill..color = harmony.card.withValues(alpha: 0.88));
  c.drawCircle(o, r - 2, _line
    ..strokeWidth = 4
    ..color = const Color(0xE6FFFFFF));
  c.drawOval(Rect.fromCenter(center: o.translate(-r * 0.2, -r * 0.5), width: r * 0.9, height: r * 0.28), _fill..color = const Color(0x40FFFFFF));
}

/// E-1: a calm flat disc (week strip, event pips): soft shadow, the colour, a
/// white rim — replaces the old candy bubbles with their thick lips. Same
/// arguments as candyCircle so call sites swap one word; the lip is ignored.
void softDisc(Canvas c, Offset o, double r, Color face, Color lip, {double depth = 0}) {
  c.drawCircle(o.translate(0, 5), r, _fill..color = _shadowInk.withValues(alpha: 0.12));
  c.drawCircle(o, r, _fill..color = face);
  c.drawCircle(o, r - 1.5, _line
    ..strokeWidth = 3
    ..color = const Color(0xCCFFFFFF));
}
