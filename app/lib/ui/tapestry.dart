// ===== T-1: THE TWIN POD + THE GLASS BLOOM (beta) =====
// The owner: the Lab key sits top right WITH Settings, "a beautiful tapestry
// between them, sitting together in harmony", and Settings opens "like magic,
// in a glassy way". Both are procedural (layered strokes, no blur, no assets)
// and cheap: a few dozen lines a frame, nothing while still.
import 'dart:math' as math;
import 'dart:ui';

import 'glass.dart';
import 'theme.dart';

/// The Lab's own pink → violet (the R-1 banner block).
const Color kLabPink = Color(0xFFE0457B);
const Color kLabViolet = Color(0xFF8A5CF0);

/// One frosted capsule holding the Lab key ([a]) and the Settings key ([b]):
/// three silk threads — the Lab's pink, the board's own colour and white —
/// weave between them, over and under each other, drifting slowly; a bead
/// shines where two threads cross. Drawn BEFORE the keys, so the threads slip
/// in behind them. [calm] (reduce effects / lowFx) holds the weave still.
void twinPod(Canvas c, Rect pod, Offset a, Offset b, double t, {required Color own, bool calm = false}) {
  glassRect(c, pod, radius: pod.height / 2, lift: 8);
  // a soft shared glow along the capsule's middle (layered, no blur)
  final mid = Offset((a.dx + b.dx) / 2, (a.dy + b.dy) / 2);
  for (var i = 3; i > 0; i--) {
    c.drawOval(Rect.fromCenter(center: mid, width: 70.0 + i * 34, height: 30.0 + i * 16),
        Paint()..color = Color.lerp(kLabPink, own, 0.5)!.withValues(alpha: 0.05));
  }
  final ph = calm ? 0.6 : t * 1.4;
  final threads = <(Color, Color)>[
    (kLabPink, kLabViolet),
    (own, Color.lerp(own, Palette.white, 0.35)!),
    (Palette.white, Palette.white),
  ];
  const n = 36;
  final x0 = a.dx, x1 = b.dx;
  // each thread: a sine across the gap, tapering into each key; its depth
  // (the cosine) says which thread lies on top at each stitch
  (Offset, double) at(int k, double u) {
    final w = ph + u * math.pi * 3 + k * 2 * math.pi / 3;
    final env = math.sin(math.pi * u).clamp(0.0, 1.0);
    return (Offset(x0 + (x1 - x0) * u, mid.dy + math.sin(w) * 24 * (0.35 + 0.65 * env)), math.cos(w));
  }

  final shadow = Paint()
    ..strokeWidth = 9
    ..strokeCap = StrokeCap.round
    ..color = const Color(0xFF000000).withValues(alpha: 0.12);
  for (var k = 0; k < 3; k++) {
    for (var s = 0; s < n; s++) {
      final p = at(k, s / n).$1, q = at(k, (s + 1) / n).$1;
      c.drawLine(p.translate(0, 3), q.translate(0, 3), shadow);
    }
  }
  final line = Paint()
    ..strokeWidth = 6.5
    ..strokeCap = StrokeCap.round;
  final order = [0, 1, 2];
  for (var s = 0; s < n; s++) {
    final u = s / n, v = (s + 1) / n;
    order.sort((i, j) => at(i, u).$2.compareTo(at(j, u).$2)); // deepest first
    for (final k in order) {
      final (p, d) = at(k, u);
      final q = at(k, v).$1;
      final (c0, c1) = threads[k];
      // a thread lying under the others is a shade darker: the weave reads as depth
      final col = Color.lerp(c0, c1, u)!;
      line.color = Color.lerp(col, const Color(0xFF2B2350), (1 - d) * 0.14)!.withValues(alpha: k == 2 ? 0.85 : 1);
      c.drawLine(p, q, line);
    }
  }
  // beads where threads cross (sampled, so they follow the drift)
  final bead = Paint()..color = Palette.white;
  for (var s = 1; s < n; s++) {
    final u = s / n, v = (s + 1) / n;
    for (var i = 0; i < 3; i++) {
      for (var j = i + 1; j < 3; j++) {
        final d0 = at(i, u).$1.dy - at(j, u).$1.dy, d1 = at(i, v).$1.dy - at(j, v).$1.dy;
        if (d0.sign != d1.sign && d0 != 0) {
          final o = at(i, (u + v) / 2).$1;
          c.drawCircle(o, 6.5, Paint()..color = Color.lerp(threads[i].$1, threads[j].$1, 0.5)!);
          c.drawCircle(o.translate(-1.5, -1.5), 2.6, bead);
        }
      }
    }
  }
}

// ===== T-1: THE GLASS BLOOM (Settings opens like magic) =====
/// A lens of glass blooms out of the key that was pressed: the new page
/// appears inside a growing circle whose rim is a prism ring, woven threads
/// spiral out of the key and glints drift along the rim; the cards rise into
/// place one after another. ~0.95 s; [calm] is a quick plain reveal.
class GlassBloom {
  GlassBloom(this.origin, {required this.own, this.calm = false});

  final Offset origin;
  final Color own;
  final bool calm;
  double _t = 0;

  double get length => calm ? 0.32 : 1.1;
  double get p => (_t / length).clamp(0.0, 1.0);
  bool get done => _t >= length;

  void update(double dt) => _t += dt;

  static double _ease(double x) => 1 - math.pow(1 - x, 3).toDouble();

  /// The lens radius that covers [view] at the end.
  double radius(Rect view) {
    double far = 0;
    for (final q in [view.topLeft, view.topRight, view.bottomLeft, view.bottomRight]) {
      far = math.max(far, (q - origin).distance);
    }
    final x = p;
    final e = calm ? _ease(x) : (x < 0.5 ? 4 * x * x * x : 1 - math.pow(-2 * x + 2, 3) / 2); // glides, then settles
    return far * e + 1;
  }

  /// Card [i] rises this far (design px) and grows from this scale.
  (double, double) card(int i) {
    if (calm) return (0, 1);
    final q = _ease(((p - 0.1 - math.min(i, 7) * 0.05) / 0.5).clamp(0.0, 1.0)); // the 8th card lands by 95 %
    return ((1 - q) * 70, 0.94 + 0.06 * q);
  }

  /// Clip the page to the lens (call between save/restore).
  void clip(Canvas c, Rect view) =>
      c.clipPath(Path()..addOval(Rect.fromCircle(center: origin, radius: radius(view))));

  /// The rim, the threads and the glints, over everything.
  void paint(Canvas c, Rect view) {
    if (done) return;
    final r = radius(view);
    final fade = 1 - _ease(((p - 0.55) / 0.45).clamp(0.0, 1.0));
    if (fade <= 0) return;
    // the lens: a frosted band of glass just inside the rim, brightest at the edge
    if (r > 40) {
      final inner = math.max(0.0, (r - 170) / r);
      c.drawCircle(origin, r, Paint()
        ..shader = Gradient.radial(origin, r, [
          Palette.white.withValues(alpha: 0),
          Palette.white.withValues(alpha: 0),
          Palette.white.withValues(alpha: 0.16 * fade),
          Palette.white.withValues(alpha: 0.42 * fade),
        ], [0, inner, (inner + 1) / 2, 1]));
    }
    // frosted rim: wide soft bands + a thin bright edge
    for (final (w, a) in const [(46.0, 0.07), (24.0, 0.12), (10.0, 0.22)]) {
      c.drawCircle(origin, r, Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = w
        ..color = Palette.white.withValues(alpha: a * fade));
    }
    if (!calm) {
      // the prism: a slowly turning rainbow just inside the edge
      c.drawCircle(origin, r - 8, Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 6
        ..shader = Gradient.sweep(origin, [
          kLabPink.withValues(alpha: 0.75 * fade),
          const Color(0xFFFFD23F).withValues(alpha: 0.7 * fade),
          own.withValues(alpha: 0.75 * fade),
          const Color(0xFF3CE0A8).withValues(alpha: 0.7 * fade),
          kLabViolet.withValues(alpha: 0.75 * fade),
          kLabPink.withValues(alpha: 0.75 * fade),
        ], const [0, 0.2, 0.4, 0.6, 0.8, 1], TileMode.clamp, p * math.pi * 1.4, p * math.pi * 1.4 + math.pi * 2));
    }
    c.drawCircle(origin, r, Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.5
      ..color = Palette.white.withValues(alpha: 0.9 * fade));
    if (calm) return;
    // woven threads spiralling out of the key (a tapestry unrolling)
    final cols = [kLabPink, own, Palette.white, kLabViolet, own, Palette.white];
    for (var k = 0; k < cols.length; k++) {
      final path = Path();
      const steps = 40;
      for (var s = 0; s <= steps; s++) {
        final u = s / steps;
        final rr = r * u;
        final ang = k * math.pi / 3 + u * 2.4 + math.sin(u * 9 + k) * 0.12 + p * 1.2;
        final o = origin + Offset(math.cos(ang), math.sin(ang)) * rr;
        s == 0 ? path.moveTo(o.dx, o.dy) : path.lineTo(o.dx, o.dy);
      }
      // a silk ribbon: a soft wide band, the colour, a bright core
      c.drawPath(path, Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 18
        ..strokeCap = StrokeCap.round
        ..color = cols[k].withValues(alpha: 0.14 * fade));
      c.drawPath(path, Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 8
        ..strokeCap = StrokeCap.round
        ..color = cols[k].withValues(alpha: 0.7 * fade));
      c.drawPath(path, Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5
        ..strokeCap = StrokeCap.round
        ..color = Palette.white.withValues(alpha: 0.8 * fade));
    }
    // glints riding the rim
    final glint = Paint()..color = Palette.white.withValues(alpha: fade);
    for (var i = 0; i < 28; i++) {
      final ang = i * 2 * math.pi / 28 + p * 2.2 + (i.isEven ? 0.09 : -0.07);
      final o = origin + Offset(math.cos(ang), math.sin(ang)) * (r + (i % 3 - 1) * 14);
      final s = 9.0 + (i % 4) * 5;
      c.drawPath(_spark(o, s), glint);
    }
  }

  static Path _spark(Offset o, double s) => Path()
    ..moveTo(o.dx, o.dy - s)
    ..quadraticBezierTo(o.dx, o.dy, o.dx + s, o.dy)
    ..quadraticBezierTo(o.dx, o.dy, o.dx, o.dy + s)
    ..quadraticBezierTo(o.dx, o.dy, o.dx - s, o.dy)
    ..quadraticBezierTo(o.dx, o.dy, o.dx, o.dy - s)
    ..close();
}
