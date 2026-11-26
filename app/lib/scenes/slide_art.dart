// ===== Q-1: SLIDE LAB — the art of a block (jigsaw piece, pattern, emblem) =====
// Every block is a jigsaw piece in its pack colour with a pattern and an emblem
// of its own. The body (piece + colour + pattern + emblem) is drawn once per
// (colour, knobs, look, size) into a small bitmap and reused every frame.
import 'dart:math' as math;
import 'dart:ui';

import '../levels/rng.dart';
import '../slide/slide_core.dart';

Color shade(Color c, double f) => Color.lerp(c, f < 0 ? const Color(0xFF000000) : const Color(0xFFFFFFFF), f.abs())!;

/// Rotate (x, y) by [d] quarter turns clockwise (screen coords, y down).
Offset _rot(int d, double x, double y) {
  for (var i = 0; i < d; i++) {
    final t = x;
    x = -y;
    y = t;
  }
  return Offset(x, y);
}

/// A jigsaw piece of size [s] centred on 0,0: knobs [N, E, S, W], +1 a tab, -1 a socket.
Path piecePath(double s, List<int> knobs) {
  final b = s * .4, r = s * .09, kw = s * .09, kh = s * .13;
  final p = Path();
  final p0 = _rot(0, -b + r, -b);
  p.moveTo(p0.dx, p0.dy);
  for (var d = 0; d < 4; d++) {
    void l(double x, double y) {
      final q = _rot(d, x, y);
      p.lineTo(q.dx, q.dy);
    }

    void c(double x1, double y1, double x2, double y2, double x, double y) {
      final a = _rot(d, x1, y1), cc = _rot(d, x2, y2), e = _rot(d, x, y);
      p.cubicTo(a.dx, a.dy, cc.dx, cc.dy, e.dx, e.dy);
    }

    final k = knobs[d];
    if (k != 0) {
      final v = -b - kh * k;
      l(-kw, -b);
      c(-kw * .15, -b - kh * .15 * k, -kw * 1.75, v, 0, v);
      c(kw * 1.75, v, kw * .15, -b - kh * .15 * k, kw, -b);
    }
    l(b - r, -b);
    final e = _rot(d, b, -b + r);
    p.arcToPoint(e, radius: Radius.circular(r));
  }
  p.close();
  return p;
}

Path _star(int n, double ro, double ri) {
  final p = Path();
  for (var i = 0; i < n * 2; i++) {
    final a = -math.pi / 2 + i * math.pi / n, rr = i.isOdd ? ri : ro;
    i == 0 ? p.moveTo(math.cos(a) * rr, math.sin(a) * rr) : p.lineTo(math.cos(a) * rr, math.sin(a) * rr);
  }
  return p..close();
}

/// A block's emblem, size [s], centred on 0,0.
void drawMotif(Canvas g, String m, double s, Color col) {
  final fill = Paint()..color = col;
  final line = Paint()
    ..color = col
    ..style = PaintingStyle.stroke
    ..strokeWidth = s * .16
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;
  final p = Path();
  switch (m) {
    case 'circle':
      g.drawCircle(Offset.zero, s * .5, fill);
    case 'triangle':
      g.drawPath(p..moveTo(0, -s * .55)..lineTo(s * .5, s * .4)..lineTo(-s * .5, s * .4)..close(), fill);
    case 'square':
      g.drawRect(Rect.fromLTWH(-s * .42, -s * .42, s * .84, s * .84), fill);
    case 'diamond':
      g.drawPath(p..moveTo(0, -s * .6)..lineTo(s * .45, 0)..lineTo(0, s * .6)..lineTo(-s * .45, 0)..close(), fill);
    case 'star':
      g.drawPath(_star(5, s * .6, s * .26), fill);
    case 'heart':
      p
        ..moveTo(0, s * .5)
        ..cubicTo(-s * .8, -s * .05, -s * .35, -s * .65, 0, -s * .25)
        ..cubicTo(s * .35, -s * .65, s * .8, -s * .05, 0, s * .5);
      g.drawPath(p, fill);
    case 'moon':
      final outer = Path()..addOval(Rect.fromCircle(center: Offset.zero, radius: s * .5));
      final cut = Path()..addOval(Rect.fromCircle(center: Offset(s * .2, -s * .05), radius: s * .38));
      g.drawPath(Path.combine(PathOperation.difference, outer, cut), fill);
    case 'sun':
      g.drawCircle(Offset.zero, s * .28, fill);
      for (var i = 0; i < 8; i++) {
        final a = i * math.pi / 4;
        g.drawLine(Offset(math.cos(a) * s * .4, math.sin(a) * s * .4), Offset(math.cos(a) * s * .6, math.sin(a) * s * .6), line);
      }
    case 'leaf':
      p
        ..moveTo(-s * .5, s * .5)
        ..quadraticBezierTo(-s * .5, -s * .5, s * .5, -s * .5)
        ..quadraticBezierTo(s * .5, s * .5, -s * .5, s * .5);
      g.drawPath(p, fill);
    case 'flower':
      for (var i = 0; i < 5; i++) {
        final a = i * math.pi * 2 / 5;
        g.drawCircle(Offset(math.cos(a) * s * .32, math.sin(a) * s * .32), s * .22, fill);
      }
    case 'drop':
      p
        ..moveTo(0, -s * .6)
        ..quadraticBezierTo(s * .55, s * .1, 0, s * .5)
        ..quadraticBezierTo(-s * .55, s * .1, 0, -s * .6);
      g.drawPath(p, fill);
    case 'bolt':
      p
        ..moveTo(s * .12, -s * .6)
        ..lineTo(-s * .35, s * .08)
        ..lineTo(-s * .02, s * .08)
        ..lineTo(-s * .12, s * .6)
        ..lineTo(s * .38, -s * .1)
        ..lineTo(s * .04, -s * .1)
        ..close();
      g.drawPath(p, fill);
    case 'note':
      g.drawOval(Rect.fromCenter(center: Offset(-s * .12, s * .32), width: s * .44, height: s * .34), fill);
      g.drawRect(Rect.fromLTWH(s * .04, -s * .55, s * .12, s * .85), fill);
      g.drawPath(Path()..moveTo(s * .16, -s * .55)..quadraticBezierTo(s * .55, -s * .4, s * .4, -s * .05), line);
    case 'crown':
      p
        ..moveTo(-s * .5, s * .35)
        ..lineTo(-s * .5, -s * .3)
        ..lineTo(-s * .2, 0)
        ..lineTo(0, -s * .45)
        ..lineTo(s * .2, 0)
        ..lineTo(s * .5, -s * .3)
        ..lineTo(s * .5, s * .35)
        ..close();
      g.drawPath(p, fill);
    case 'shell':
      var first = true;
      for (var a = 0.0; a < math.pi * 4; a += .2) {
        final rr = s * .06 + a * s * .04;
        first ? p.moveTo(math.cos(a) * rr, math.sin(a) * rr) : p.lineTo(math.cos(a) * rr, math.sin(a) * rr);
        first = false;
      }
      g.drawPath(p, line..strokeWidth = s * .14);
    default: // clover
      for (var i = 0; i < 4; i++) {
        final a = i * math.pi / 2 + math.pi / 4;
        g.drawCircle(Offset(math.cos(a) * s * .28, math.sin(a) * s * .28), s * .2, fill);
      }
  }
}

/// A block's pattern (white, faint), size [s], clipped by the caller.
void drawPattern(Canvas g, String kind, double s, int seed) {
  final r = mulberry32(seed), b = s * .55;
  final fill = Paint()..color = const Color(0x38FFFFFF);
  final line = Paint()
    ..color = const Color(0x38FFFFFF)
    ..style = PaintingStyle.stroke
    ..strokeWidth = s * .035
    ..strokeCap = StrokeCap.round;
  switch (kind) {
    case 'dots':
      for (var x = -b; x <= b; x += s * .16) {
        for (var y = -b; y <= b; y += s * .16) {
          g.drawCircle(Offset(x + ((y / (s * .16)).round().isOdd ? s * .08 : 0), y), s * .03, fill);
        }
      }
    case 'stripes':
      g.save();
      g.rotate(-.6);
      for (var x = -b * 1.5; x <= b * 1.5; x += s * .14) {
        g.drawRect(Rect.fromLTWH(x, -b * 1.5, s * .055, b * 3), fill);
      }
      g.restore();
    case 'chevron':
      for (var y = -b; y <= b; y += s * .16) {
        final p = Path()..moveTo(-b, y);
        for (var x = -b; x <= b; x += s * .12) {
          p.lineTo(x, y + ((x / (s * .12)).round().isOdd ? s * .05 : -s * .05));
        }
        g.drawPath(p, line);
      }
    case 'waves':
      for (var y = -b; y <= b; y += s * .15) {
        final p = Path()..moveTo(-b, y);
        for (var x = -b; x <= b; x += s * .03) {
          p.lineTo(x, y + math.sin(x / (s * .07)) * s * .03);
        }
        g.drawPath(p, line);
      }
    case 'checks':
      final f = Paint()..color = const Color(0x21FFFFFF);
      for (var x = -b; x <= b; x += s * .2) {
        for (var y = -b; y <= b; y += s * .2) {
          if (((x / (s * .2)).round() + (y / (s * .2)).round()).isOdd) g.drawRect(Rect.fromLTWH(x, y, s * .2, s * .2), f);
        }
      }
    case 'sprinkles':
      const cols = [Color(0x80FFFFFF), Color(0x80FFF3A8), Color(0x80FFD0F0), Color(0x80C8F5FF)];
      for (var i = 0; i < 18; i++) {
        final x = (r() - .5) * s * .8, y = (r() - .5) * s * .8, a = r() * 3;
        g.drawLine(Offset(x, y), Offset(x + math.cos(a) * s * .07, y + math.sin(a) * s * .07), Paint()
          ..color = cols[i % 4]
          ..strokeWidth = s * .035
          ..strokeCap = StrokeCap.round);
      }
    case 'rings':
      for (var rr = s * .1; rr < s * .6; rr += s * .1) {
        g.drawCircle(Offset(-s * .1, -s * .1), rr, line);
      }
    case 'starlets':
      for (var i = 0; i < 9; i++) {
        final o = Offset((r() - .5) * s * .75, (r() - .5) * s * .75);
        g.drawPath(_star(4, s * .045, s * .015).shift(o), fill);
      }
    case 'plaid':
      final f = Paint()..color = const Color(0x24FFFFFF);
      for (var x = -b; x <= b; x += s * .18) {
        g.drawRect(Rect.fromLTWH(x, -b, s * .05, b * 2), f);
        g.drawRect(Rect.fromLTWH(-b, x, b * 2, s * .05), f);
      }
    case 'swirl':
      final p = Path()..moveTo(0, 0);
      for (var a = 0.0; a < math.pi * 8; a += .1) {
        final rr = a * s * .022;
        p.lineTo(math.cos(a) * rr, math.sin(a) * rr);
      }
      g.drawPath(p, line);
    case 'scales':
      for (var y = -b; y <= b; y += s * .12) {
        for (var x = -b; x <= b; x += s * .16) {
          final cx = x + ((y / (s * .12)).round().isOdd ? s * .08 : 0);
          g.drawArc(Rect.fromCircle(center: Offset(cx, y), radius: s * .08), 0, math.pi, false, line);
        }
      }
    default: // bubbles
      for (var i = 0; i < 10; i++) {
        g.drawCircle(Offset((r() - .5) * s * .8, (r() - .5) * s * .8), s * (.02 + r() * .06), line);
      }
  }
}

/// The look of a world's boards.
class SlideLook {
  const SlideLook(this.page0, this.page1, this.tray, this.lip, this.hole, this.track, this.trackEdge, this.lit, this.core, this.fixed, this.style,
      {this.dark = false});
  final Color page0, page1, tray, lip, hole, track, trackEdge, lit, core, fixed;
  final SlideStyle style;
  final bool dark;
}

const Map<String, SlideLook> kSlideLooks = {
  'candy': SlideLook(Color(0xFF8FD3FF), Color(0xFFFFE3F1), Color(0xFFB7A6EC), Color(0xFF8F7DD0), Color(0x403C2878), Color(0xFFFFF8EA),
      Color(0x593C285A), Color(0xFF55E6FF), Color(0xFFFFFFFF), Color(0xFFEFE7DA), SlideStyle.candy),
  'glass': SlideLook(Color(0xFF1B2232), Color(0xFF0D111C), Color(0xFF263049), Color(0xFF151B2B), Color(0x59000000), Color(0xFFE9F3FF),
      Color(0x59000000), Color(0xFF7CF7D4), Color(0xFFFFFFFF), Color(0xFF3A4560), SlideStyle.glass,
      dark: true),
  'classic': SlideLook(Color(0xFF131A3A), Color(0xFF0A0E1F), Color(0xFF141B3C), Color(0xFF0A0F26), Color(0x66000000), Color(0xFF5B6B9D),
      Color(0x4D000000), Color(0xFF45E0C0), Color(0xFFDFFFF7), Color(0xFF1E2749), SlideStyle.neon,
      dark: true),
  'real': SlideLook(Color(0xFF4A3324), Color(0xFF1C130E), Color(0xFF5A3B26), Color(0xFF2D1D12), Color(0x61000000), Color(0xFFB08A4E),
      Color(0x73281400), Color(0xFFF1B64B), Color(0xFFFFF3CF), Color(0xFFD9D4C8), SlideStyle.marble,
      dark: true),
  'honey': SlideLook(Color(0xFFFFD88A), Color(0xFFFF9E6B), Color(0xFFE39B4B), Color(0xFFB86F2A), Color(0x405A2800), Color(0xFFFFF3DC),
      Color(0x595A2800), Color(0xFFFFEF5A), Color(0xFFFFFFFF), Color(0xFFF6E3C8), SlideStyle.candy),
  'crystal': SlideLook(Color(0xFFC7ECFF), Color(0xFFEFE6FF), Color(0xFFA9C7F0), Color(0xFF7E9FD0), Color(0x381E3C78), Color(0xFFFFFFFF),
      Color(0x591E3C78), Color(0xFFFF7AD9), Color(0xFFFFFFFF), Color(0xFFE8F2FF), SlideStyle.glass),
};

/// Draws a block body (no pipe, no overlays) centred on 0,0 at cell size [s].
void paintBody(Canvas g, double s, List<int> knobs, PackEntry? p, SlideLook look, int seed) {
  final base = p == null ? look.fixed : Color(p.argb);
  final path = piecePath(s, knobs);
  g.drawPath(path.shift(Offset(0, s * .055)), Paint()..color = shade(base, -.38));
  final grd = Paint()
    ..shader = Gradient.linear(Offset(0, -s * .5), Offset(0, s * .5), [shade(base, .3), base, shade(base, -.14)], const [0, .5, 1]);
  if (look.style == SlideStyle.glass && p != null) {
    g.saveLayer(null, Paint()..color = const Color(0xDBFFFFFF));
    g.drawPath(path, grd);
    g.restore();
  } else {
    g.drawPath(path, grd);
  }
  if (p != null) {
    g.save();
    g.clipPath(path);
    drawPattern(g, p.pattern, s, seed);
    if (look.style == SlideStyle.marble) {
      final v = Paint()
        ..color = const Color(0x59FFFFFF)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2;
      for (var i = 0; i < 3; i++) {
        final o = (i - 1) * s * .25;
        g.drawPath(Path()..moveTo(-s * .6, o)..cubicTo(-s * .1, o - s * .3, s * .1, o + s * .3, s * .6, o - s * .1), v);
      }
    }
    g.save();
    g.translate(-s * .16, -s * .27);
    g.rotate(-.35);
    g.drawOval(Rect.fromCenter(center: Offset.zero, width: s * .4, height: s * .14), Paint()..color = const Color(0x57FFFFFF));
    g.restore();
    g.restore();
    g.save();
    g.translate(s * .25, s * .25);
    drawMotif(g, p.motif, s * .13, const Color(0xC7FFFFFF));
    g.restore();
  }
  g.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = math.max(1.4, s * .025)
        ..color = look.style == SlideStyle.neon && p != null
            ? shade(base, .45)
            : look.style == SlideStyle.glass
                ? const Color(0xCCFFFFFF)
                : const Color(0x80FFFFFF));
}

/// The track a piece carries, for stroking (centred on 0,0, half size [h], unrotated).
Path pipePath(SlideType type, double h) {
  final p = Path();
  switch (type) {
    case SlideType.straight:
      p
        ..moveTo(0, -h)
        ..lineTo(0, h);
    case SlideType.corner:
      p
        ..moveTo(0, -h)
        ..arcTo(Rect.fromCircle(center: Offset(h, -h), radius: h), math.pi, -math.pi / 2, false);
    case SlideType.tee:
      p
        ..moveTo(0, -h)
        ..lineTo(0, h)
        ..moveTo(0, 0)
        ..lineTo(h, 0);
    case SlideType.cross:
      p
        ..moveTo(0, -h)
        ..lineTo(0, h)
        ..moveTo(-h, 0)
        ..lineTo(h, 0);
    case SlideType.den:
      p
        ..moveTo(0, 0)
        ..lineTo(h, 0);
    case SlideType.exit:
      p
        ..moveTo(-h, 0)
        ..lineTo(0, 0);
    default:
  }
  return p;
}

/// A power block's emblem (white on a dark disc), size [s].
void drawPowerIcon(Canvas c, PowerKind p, double s) {
  c.drawCircle(Offset.zero, s, Paint()..color = const Color(0x4D000000));
  final f = Paint()..color = const Color(0xFFFFF6CF);
  final path = Path();
  switch (p) {
    case PowerKind.sun:
      c.drawCircle(Offset.zero, s * .42, f);
      final l = Paint()
        ..color = const Color(0xFFFFF6CF)
        ..strokeWidth = s * .14
        ..strokeCap = StrokeCap.round;
      for (var i = 0; i < 8; i++) {
        final a = i * math.pi / 4;
        c.drawLine(Offset(math.cos(a) * s * .55, math.sin(a) * s * .55), Offset(math.cos(a) * s * .8, math.sin(a) * s * .8), l);
      }
      return;
    case PowerKind.boost:
      path
        ..moveTo(s * .15, -s * .7)
        ..lineTo(-s * .4, s * .1)
        ..lineTo(-s * .02, s * .1)
        ..lineTo(-s * .15, s * .7)
        ..lineTo(s * .42, -s * .12)
        ..lineTo(s * .04, -s * .12)
        ..close();
    case PowerKind.shield:
      path
        ..moveTo(0, -s * .65)
        ..lineTo(s * .52, -s * .4)
        ..quadraticBezierTo(s * .48, s * .4, 0, s * .7)
        ..quadraticBezierTo(-s * .48, s * .4, -s * .52, -s * .4)
        ..close();
    case PowerKind.bridge:
      path
        ..addRect(Rect.fromLTWH(-s * .14, -s * .65, s * .28, s * 1.3))
        ..addRect(Rect.fromLTWH(-s * .65, -s * .14, s * 1.3, s * .28));
    case PowerKind.bloom:
      for (var i = 0; i < 6; i++) {
        final a = i * math.pi / 3;
        path.addOval(Rect.fromCircle(center: Offset(math.cos(a) * s * .38, math.sin(a) * s * .38), radius: s * .24));
      }
    case PowerKind.prism:
      path
        ..moveTo(0, -s * .7)
        ..lineTo(s * .6, s * .5)
        ..lineTo(-s * .6, s * .5)
        ..close();
  }
  c.drawPath(path, f);
}

void drawGem(Canvas c, double s) {
  final body = Path()
    ..moveTo(0, -s)
    ..lineTo(s * .85, -s * .2)
    ..lineTo(0, s)
    ..lineTo(-s * .85, -s * .2)
    ..close();
  c.drawPath(body, Paint()..color = const Color(0xFF5FF0FF));
  c.drawPath(Path()..moveTo(0, -s)..lineTo(s * .4, -s * .2)..lineTo(-s * .4, -s * .2)..close(), Paint()..color = const Color(0xFFE4FEFF));
  c.drawPath(
      body,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = const Color(0xFF0A7F9B));
}

Path slideStar(double r) => _star(5, r, r * .45);
