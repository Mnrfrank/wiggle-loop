// ===== S-1: NEON ARCADE KIT (beta) =====
// The owner's mock-ups ("Wiggle Loop — Neon Tactile Arcade") drawn on our
// canvas: their colour tokens, their fonts (Space Grotesk headlines, DM Sans
// body, JetBrains Mono labels — OFL, bundled) and Material icons (Apache 2.0).
// Layouts are written in the mock's CSS px (a 390 px wide phone) and scaled by
// [u] to our 1080 px design space, so the screens follow the files closely.
// Glows are layered strokes / radial gradients (no blur per frame).
import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/material.dart' show IconData, TextStyle, TextPainter, Shadow;

import '../ui/candy.dart' show cachedText;

/// Mock CSS px → design px.
const double u = 1080 / 390;

double px(double v) => v * u;

/// A rect in mock px (relative to [o] in design px).
Rect mr(double x, double y, double w, double h, [Offset o = Offset.zero]) => Rect.fromLTWH(o.dx + x * u, o.dy + y * u, w * u, h * u);

abstract final class N {
  static const surface = Color(0xFF0F1222);
  static const lowest = Color(0xFF0A0D1D);
  static const low = Color(0xFF181B2B);
  static const container = Color(0xFF1C1F2F);
  static const high = Color(0xFF26293A);
  static const highest = Color(0xFF313445);
  static const bright = Color(0xFF35384A);
  static const variant = Color(0xFF313445);
  static const primary = Color(0xFFD7FFF3);
  static const cyan = Color(0xFF00F5D4); // primary-container
  static const cyanFixed = Color(0xFF26FEDC);
  static const cyanDim = Color(0xFF00DFC1);
  static const onCyan = Color(0xFF00201A); // on-primary-fixed
  static const onPrimary = Color(0xFF00382F);
  static const pink = Color(0xFFFFB1C6); // secondary
  static const magenta = Color(0xFFE20476); // secondary-container
  static const pinkFixed = Color(0xFFFFD9E1);
  static const gold = Color(0xFFFFDF9B); // tertiary-fixed
  static const goldDim = Color(0xFFEDC157);
  static const goldDeep = Color(0xFFFFD576); // tertiary-container
  static const text = Color(0xFFE0E1F8);
  static const textSoft = Color(0xFFB9CAC4);
  static const outline = Color(0xFF83948F);
  static const outlineVariant = Color(0xFF3A4A46);
}

// ---- type ---------------------------------------------------------------------
TextStyle _t(String family, double size, double weight, Color color, double ls) => TextStyle(
      fontFamily: family,
      fontSize: size * u,
      color: color,
      height: 1.2,
      letterSpacing: ls * size * u,
      fontVariations: [FontVariation('wght', weight)],
    );

/// Space Grotesk headline (mock sizes: md 22/600, lg-mobile 26/700, xl-mobile 32/700).
TextStyle nHead(double size, {double w = 700, Color c = N.text, double ls = -0.01}) => _t('SpaceGrotesk', size, w, c, ls);

/// DM Sans body (sm 13, md 15, lg 18).
TextStyle nBody(double size, {double w = 400, Color c = N.text}) => _t('DMSans', size, w, c, 0);

/// JetBrains Mono label (sm 10/600 +.08em, md 12/500 +.06em, lg 14/600 +.05em).
TextStyle nMono(double size, {double w = 600, Color c = N.text, double ls = 0.07}) => _t('JetBrainsMono', size, w, c, ls);

enum Align { left, center, right }

/// Draws [s] with its top-left (or centre / right) at [at]; returns its size.
Size nText(Canvas c, String s, TextStyle st, Offset at, {Align align = Align.left, double? maxW, bool middle = false}) {
  var tp = cachedText(s, st);
  var k = 1.0;
  if (maxW != null && tp.width > maxW) k = maxW / tp.width;
  final w = tp.width * k, h = tp.height * k;
  final x = switch (align) { Align.left => at.dx, Align.center => at.dx - w / 2, Align.right => at.dx - w };
  final y = middle ? at.dy - h / 2 : at.dy;
  if (k < 1) {
    c.save();
    c.translate(x, y);
    c.scale(k);
    tp.paint(c, Offset.zero);
    c.restore();
  } else {
    tp.paint(c, Offset(x, y));
  }
  return Size(w, h);
}

/// Text width (for layouts that flow).
double nWidth(String s, TextStyle st) => cachedText(s, st).width;

/// A Material icon centred at [o]; [size] in mock px.
void nIcon(Canvas c, IconData icon, Offset o, double size, Color color, {List<Shadow>? glow}) {
  final TextPainter tp = cachedText(
      String.fromCharCode(icon.codePoint),
      TextStyle(fontFamily: icon.fontFamily, package: icon.fontPackage, fontSize: size * u, color: color, height: 1.0, shadows: glow));
  tp.paint(c, o - Offset(tp.width / 2, tp.height / 2));
}

// ---- surfaces -------------------------------------------------------------------
final Paint _fill = Paint();
final Paint _line = Paint()..style = PaintingStyle.stroke;

RRect rr(Rect r, double radiusPx) => RRect.fromRectAndRadius(r, Radius.circular(radiusPx * u));

void nFill(Canvas c, Rect r, Color color, {double radius = 12}) => c.drawRRect(rr(r, radius), _fill..color = color);

/// A card: a filled rounded rect, a soft drop shadow, optional blurry-looking
/// colour blobs in its corners (radial gradients, clipped).
void nCard(Canvas c, Rect r, {Color color = N.container, double radius = 12, double shadow = 0.5, List<(Offset, double, Color)> blobs = const []}) {
  final rect = rr(r, radius);
  if (shadow > 0) {
    c.drawRRect(rect.shift(Offset(0, 6 * u)).inflate(2 * u), _fill..color = Color.fromRGBO(0, 0, 0, 0.35 * shadow));
  }
  c.drawRRect(rect, _fill..color = color);
  if (blobs.isNotEmpty) {
    c.save();
    c.clipRRect(rect);
    for (final (o, rad, col) in blobs) {
      final at = r.topLeft + o * u;
      c.drawCircle(at, rad * u, Paint()..shader = Gradient.radial(at, rad * u, [col, col.withValues(alpha: 0)]));
    }
    c.restore();
  }
}

/// A neon glow round [r] (layered strokes; cheap).
void nGlow(Canvas c, RRect r, Color color, {double spread = 10, double alpha = 0.45}) {
  for (var i = 3; i >= 1; i--) {
    c.drawRRect(r.inflate(spread * u * i / 6), _line
      ..strokeWidth = spread * u * i / 3
      ..color = color.withValues(alpha: alpha * 0.18 / i));
  }
}

/// A pill chip (bg, then optional icon + text).
Rect nChip(Canvas c, Offset at, String label, {IconData? icon, Color bg = N.high, Color fg = N.text, TextStyle? style, double h = 22, double padX = 8, Align align = Align.left, bool glow = false}) {
  final st = style ?? nMono(10, c: fg);
  final tw = nWidth(label, st);
  final iw = icon == null ? 0.0 : 16 * u + 4 * u;
  final w = tw + iw + padX * 2 * u;
  final x = switch (align) { Align.left => at.dx, Align.center => at.dx - w / 2, Align.right => at.dx - w };
  final r = Rect.fromLTWH(x, at.dy, w, h * u);
  final pill = RRect.fromRectAndRadius(r, Radius.circular(r.height / 2));
  if (glow) nGlow(c, pill, fg, spread: 6, alpha: 0.5);
  c.drawRRect(pill, _fill..color = bg);
  var cx = r.left + padX * u;
  if (icon != null) {
    nIcon(c, icon, Offset(cx + 8 * u, r.center.dy), 15, fg);
    cx += iw;
  }
  nText(c, label, st, Offset(cx, r.center.dy), middle: true);
  return r;
}

/// A progress bar (rounded), [frac] filled with [colors] (a gradient when 2+).
void nBar(Canvas c, Rect r, double frac, List<Color> colors, {Color track = N.highest, bool glow = false}) {
  final rad = Radius.circular(r.height / 2);
  c.drawRRect(RRect.fromRectAndRadius(r, rad), _fill..color = track);
  final f = frac.clamp(0.0, 1.0);
  if (f <= 0) return;
  final fr = Rect.fromLTWH(r.left, r.top, math.max(r.height, r.width * f), r.height);
  final p = Paint();
  if (colors.length > 1) {
    p.shader = Gradient.linear(fr.centerLeft, fr.centerRight, colors, [for (var i = 0; i < colors.length; i++) i / (colors.length - 1)]);
  } else {
    p.color = colors.first;
  }
  if (glow) nGlow(c, RRect.fromRectAndRadius(fr, rad), colors.first, spread: 5, alpha: 0.6);
  c.drawRRect(RRect.fromRectAndRadius(fr, rad), p);
}

/// The solid neon action (cyan, glowing): icon + label, centred.
void nAction(Canvas c, Rect r, String label, {IconData? icon, bool pressed = false, Color bg = N.cyan, Color fg = N.onCyan, double radius = 8, TextStyle? style, bool glow = true}) {
  final rect = rr(r.shift(Offset(0, pressed ? 2 * u : 0)), radius);
  if (glow) nGlow(c, rect, bg, spread: 12, alpha: pressed ? 0.8 : 0.55);
  c.drawRRect(rect, _fill..color = pressed ? Color.lerp(bg, const Color(0xFFFFFFFF), 0.15)! : bg);
  final st = style ?? nMono(14, w: 700, c: fg, ls: 0.05);
  final tw = nWidth(label, st);
  final iw = icon == null ? 0.0 : 24 * u;
  final w = tw + iw;
  final x0 = rect.outerRect.center.dx - w / 2;
  if (icon != null) nIcon(c, icon, Offset(x0 + 10 * u, rect.outerRect.center.dy), 20, fg);
  nText(c, label, st, Offset(x0 + iw, rect.outerRect.center.dy), middle: true, maxW: r.width - iw - 16 * u);
}

/// A toggle switch (mock: w-9 h-5 / w-11 h-6); the knob's place shows the state.
void nToggle(Canvas c, Rect r, bool on, {Color onColor = N.cyan, Color knobOn = N.onPrimary}) {
  final pill = RRect.fromRectAndRadius(r, Radius.circular(r.height / 2));
  c.drawRRect(pill, _fill..color = on ? onColor : N.highest);
  final d = r.height - 4 * u;
  final x = on ? r.right - 2 * u - d / 2 : r.left + 2 * u + d / 2;
  c.drawCircle(Offset(x, r.center.dy), d / 2, _fill..color = on ? knobOn : N.outline);
}

/// A star (filled or outlined) of [size] mock px at [o].
void nStar(Canvas c, Offset o, double size, {bool filled = true, Color color = N.gold, bool glow = false}) {
  final r = size * u / 2;
  final p = Path();
  for (var i = 0; i < 10; i++) {
    final a = -math.pi / 2 + i * math.pi / 5;
    final rad = i.isEven ? r : r * 0.45;
    final pt = o + Offset(math.cos(a) * rad, math.sin(a) * rad);
    i == 0 ? p.moveTo(pt.dx, pt.dy) : p.lineTo(pt.dx, pt.dy);
  }
  p.close();
  if (glow) c.drawCircle(o, r * 1.3, Paint()..shader = Gradient.radial(o, r * 1.3, [color.withValues(alpha: 0.45), color.withValues(alpha: 0)]));
  if (filled) {
    c.drawPath(p, _fill..color = color);
  } else {
    c.drawPath(p, _line
      ..strokeWidth = 1.6 * u
      ..strokeJoin = StrokeJoin.round
      ..color = color);
  }
}

/// A soft glowing dot (status lights).
void nDot(Canvas c, Offset o, double size, Color color, {double pulse = 0}) {
  final r = size * u / 2;
  c.drawCircle(o, r * (2.2 + pulse), Paint()..shader = Gradient.radial(o, r * (2.2 + pulse), [color.withValues(alpha: 0.5), color.withValues(alpha: 0)]));
  c.drawCircle(o, r, _fill..color = color);
}

/// A segmented 5-dot level meter (shop upgrades).
void nLevelDots(Canvas c, Offset at, int level, int max, Color color) {
  for (var i = 0; i < max; i++) {
    nFill(c, Rect.fromLTWH(at.dx + i * 12 * u, at.dy, 10 * u, 6 * u), i < level ? color : N.bright, radius: 3);
  }
}
