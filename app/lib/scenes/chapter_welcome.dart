// ===== H-3: CHAPTER WELCOME =====
// The first time a player opens a new chapter (chapter 2 onward, endless
// chapters included), a welcome plays over the board before the level starts:
// a sky in the chapter's own colours, one of eight living motifs (petals,
// lanterns, a constellation, ripples, fireflies, an aurora, ribbons, crystal
// shards) laid out from the chapter's own seed, an emblem with the chapter
// number and its own count of rays, the chapter's painting traced in light,
// its name, and the new idea it brings. Everything is derived from the
// chapter index, so all 1000 chapters look different and need no assets.
// Procedural strokes and circles only (no blur); reduce effects / lowFx keep
// the sky, emblem, painting and words, and drop the moving particles.
import 'dart:math' as math;
import 'dart:ui' hide TextStyle;

import 'package:flutter/painting.dart' show HSLColor, TextStyle;

import '../levels/chapters.dart';
import '../levels/endless.dart';
import '../levels/rng.dart';
import '../ui/candy.dart' show cachedText, plainCopy;
import '../ui/kit.dart' show drawPainting, paintingShine;
import '../ui/theme.dart';

/// The eight motifs a chapter welcome can be built around.
enum WelcomeMotif { petals, lanterns, constellation, ripples, fireflies, aurora, ribbons, shards }

/// Chapters 2-20 get a motif chosen for their idea; endless chapters draw one.
const List<WelcomeMotif> _designedMotifs = [
  WelcomeMotif.petals, // 1 (never shown: the first chapter starts the game)
  WelcomeMotif.petals, // 2 tees + shortcuts
  WelcomeMotif.shards, // 3 pre-locks
  WelcomeMotif.lanterns, // 4 keys and gates
  WelcomeMotif.ribbons, // 5 one-ways
  WelcomeMotif.constellation, // 6 crosses
  WelcomeMotif.ripples, // 7 portals
  WelcomeMotif.lanterns, // 8 two key rings
  WelcomeMotif.fireflies, // 9 bigger woods
  WelcomeMotif.ripples, // 10 portals + gates
  WelcomeMotif.ribbons, // 11 one-way networks
  WelcomeMotif.constellation, // 12 key chains
  WelcomeMotif.aurora, // 13 portals meet one-ways
  WelcomeMotif.shards, // 14 cross mazes
  WelcomeMotif.aurora, // 15 the big boards
  WelcomeMotif.ripples, // 16 far-flung portals
  WelcomeMotif.fireflies, // 17 locks and flows
  WelcomeMotif.ribbons, // 18 one-way storm
  WelcomeMotif.constellation, // 19 nearly everything
  WelcomeMotif.petals, // 20 the crown
];

/// The look of chapter [c]'s welcome (0-based), fully derived from [c].
class WelcomeTheme {
  WelcomeTheme(this.chapter)
      : motif = chapter < _designedMotifs.length
            ? _designedMotifs[chapter]
            : WelcomeMotif.values[(mulberry32(73000043 + chapter * 6007)() * WelcomeMotif.values.length).floor()],
        hue = (chapter * 137.508 + 28) % 360,
        rays = 5 + chapter % 7,
        seed = 73000043 + chapter * 104723;

  final int chapter, rays, seed;
  final WelcomeMotif motif;
  final double hue;

  Color _hsl(double h, double s, double l, [double a = 1]) => HSLColor.fromAHSL(a, h % 360, s, l).toColor();
  Color get skyTop => _hsl(hue + 220, 0.5, 0.11);
  Color get skyMid => _hsl(hue + 250, 0.48, 0.24);
  Color get skyLow => _hsl(hue + 10, 0.62, 0.46);
  Color get glow => _hsl(hue, 0.95, 0.74);
  Color get accent => _hsl(hue + 150, 0.85, 0.7);
  Color get warm => _hsl(hue + 35, 0.95, 0.8);

  /// Lanterns stay lantern-coloured (amber to rose), whatever the sky.
  Color get lantern => _hsl(28 + (hue % 40) - (hue % 80 > 40 ? 50 : 0), 0.95, 0.64);

  String get title => 'Chapter ${chapter + 1}';
  String get name => chapterSpec(chapter).painting;
  String get idea => plainCopy(chapterSpec(chapter).hints.first); // the bundled fonts have no ⟳ ⟲ glyphs
  String get detail {
    final s = chapterSpec(chapter);
    return '${s.grid}×${s.grid} boards · $kLevelsPerChapter levels · easy to hard';
  }
}

/// What every finale asks of the player.
const kFinaleIdea = 'Trace the painting · race the Beetle round the rim';

/// A welcome being shown: [t] seconds since it opened.
class ChapterWelcome {
  ChapterWelcome(int chapter, this.painting, {required this.calm, this.finale = false, this.painted = 0})
      : theme = WelcomeTheme(chapter),
        _bits = _scatter(WelcomeTheme(chapter));

  /// I-1: the second play, before the chapter's finale ("The finale"), with
  /// [painted] of its 24 levels already painted.
  final bool finale;
  final int painted;

  final WelcomeTheme theme;

  /// The chapter painting (null: none known — the emblem stays alone).
  final List<(double, double)?>? painting;

  /// Reduce effects / lowFx: no moving particles, the painting appears whole.
  final bool calm;

  final List<_Bit> _bits;
  double t = 0;
  double? _closingAt;

  /// Seconds until "tap to begin" shows, and until it closes on its own.
  static const double tapAfter = 1.2, autoClose = 6.5, fadeOut = 0.45;

  bool get closing => _closingAt != null;
  bool get done => _closingAt != null && t - _closingAt! >= fadeOut;

  void update(double dt) {
    t += dt.clamp(0.0, 0.05);
    if (t >= autoClose) close();
  }

  /// A tap: closes it once it has been seen for a moment.
  bool tap() {
    if (t < tapAfter * 0.6) return false;
    close();
    return true;
  }

  void close() => _closingAt ??= t;

  static double _ease(double x) => 1 - math.pow(1 - x.clamp(0.0, 1.0), 3).toDouble();
  static double _win(double t, double from, double len) => ((t - from) / len).clamp(0.0, 1.0);

  // ---- layout of the motif, from the chapter's seed ---------------------------------
  static List<_Bit> _scatter(WelcomeTheme th) {
    final r = mulberry32(th.seed);
    final n = switch (th.motif) {
      WelcomeMotif.petals => 18,
      WelcomeMotif.lanterns => 14,
      WelcomeMotif.constellation => 16,
      WelcomeMotif.ripples => 6,
      WelcomeMotif.fireflies => 26,
      WelcomeMotif.aurora => 4,
      WelcomeMotif.ribbons => 7,
      WelcomeMotif.shards => 22,
    };
    return [for (var i = 0; i < n; i++) _Bit(r(), r(), r(), r(), i)];
  }

  // ---- drawing ---------------------------------------------------------------------
  void render(Canvas c, Rect vis) {
    final th = theme;
    final fadeIn = _ease(_win(t, 0, 0.5));
    final out = _closingAt == null ? 1.0 : 1 - _win(t, _closingAt!, fadeOut);
    final a = fadeIn * out;
    if (a <= 0) return;
    c.saveLayer(vis, Paint()..color = Color.fromRGBO(255, 255, 255, a));
    // the chapter's sky
    c.drawRect(
        vis,
        Paint()
          ..shader = Gradient.linear(vis.topCenter, vis.bottomCenter, [th.skyTop, th.skyMid, th.skyLow], const [0, 0.55, 1]));
    // a soft sun of the chapter's colour behind the emblem (layered circles, no blur)
    const centre = Offset(540, 760);
    for (var k = 6; k >= 1; k--) {
      c.drawCircle(centre, 120.0 + k * 70, Paint()..color = th.glow.withValues(alpha: 0.035 * (7 - k) / 6 * _ease(_win(t, 0.1, 0.9))));
    }
    if (!calm) _motif(c, vis);
    _emblem(c, centre);
    _words(c);
    c.restore();
  }

  void _motif(Canvas c, Rect vis) {
    final th = theme, w = vis.width, h = vis.height;
    final grow = _ease(_win(t, 0.2, 1.4));
    final p = Paint();
    switch (th.motif) {
      case WelcomeMotif.petals:
        // petals spin out of the centre and drift
        for (final b in _bits) {
          final ang = b.a * math.pi * 2 + t * (0.25 + b.b * 0.3);
          final rad = (180 + b.c * 520) * grow;
          final o = const Offset(540, 760) + Offset(math.cos(ang), math.sin(ang)) * rad;
          c.save();
          c.translate(o.dx, o.dy);
          c.rotate(ang + t * 0.8);
          final s = 18 + b.d * 26;
          final path = Path()
            ..moveTo(0, -s)
            ..quadraticBezierTo(s * 0.8, 0, 0, s)
            ..quadraticBezierTo(-s * 0.8, 0, 0, -s);
          c.drawPath(path, p..color = (b.i.isEven ? th.warm : th.glow).withValues(alpha: 0.55 * grow));
          c.restore();
        }
      case WelcomeMotif.lanterns:
        // warm lanterns rise from below, swaying
        for (final b in _bits) {
          final speed = 70 + b.b * 90;
          final y = vis.bottom + 80 - ((t * speed + b.c * h) % (h + 160));
          final x = vis.left + b.a * w + math.sin(t * 1.3 + b.d * 6) * 26;
          final s = 22 + b.d * 22;
          final body = Rect.fromCenter(center: Offset(x, y), width: s * 1.6, height: s * 2);
          final cap = Paint()..color = th.skyTop.withValues(alpha: 0.85 * grow);
          c.drawCircle(Offset(x, y), s * 1.9, p..color = th.lantern.withValues(alpha: 0.12 * grow));
          c.drawOval(body, p..color = th.lantern.withValues(alpha: 0.9 * grow));
          c.drawOval(body.deflate(s * 0.35), p..color = const Color(0xFFFFF2C8).withValues(alpha: 0.75 * grow)); // the flame's glow
          for (final k in const [-0.33, 0.0, 0.33]) {
            c.drawLine(Offset(x + k * s * 1.6, body.top + s * 0.25), Offset(x + k * s * 1.6, body.bottom - s * 0.25), Paint()
              ..strokeWidth = 1.5
              ..color = th.skyTop.withValues(alpha: 0.25 * grow)); // paper ribs
          }
          c.drawRect(Rect.fromCenter(center: Offset(x, body.top), width: s * 0.8, height: s * 0.28), cap);
          c.drawRect(Rect.fromCenter(center: Offset(x, body.bottom), width: s * 0.7, height: s * 0.24), cap);
        }
      case WelcomeMotif.constellation:
        // stars appear one by one and join into a constellation
        final pts = [for (final b in _bits) Offset(vis.left + 80 + b.a * (w - 160), vis.top + 200 + b.b * (h * 0.42))];
        final line = Paint()
          ..strokeWidth = 3
          ..strokeCap = StrokeCap.round;
        for (var i = 0; i + 1 < pts.length; i++) {
          final k = _win(t, 0.3 + i * 0.09, 0.35);
          if (k <= 0) break;
          c.drawLine(pts[i], Offset.lerp(pts[i], pts[i + 1], k)!, line..color = th.glow.withValues(alpha: 0.45));
        }
        for (var i = 0; i < pts.length; i++) {
          final k = _win(t, 0.2 + i * 0.09, 0.3);
          final tw = 0.7 + 0.3 * math.sin(t * 3 + i);
          c.drawCircle(pts[i], 16 * k, p..color = th.glow.withValues(alpha: 0.18 * k));
          c.drawCircle(pts[i], 6 * k * tw, p..color = Palette.white.withValues(alpha: 0.95 * k));
        }
      case WelcomeMotif.ripples:
        // rings ripple out from drops on a still pond
        final ring = Paint()..style = PaintingStyle.stroke;
        for (final b in _bits) {
          final o = Offset(vis.left + 120 + b.a * (w - 240), vis.top + h * (0.58 + b.b * 0.34));
          for (var k = 0; k < 3; k++) {
            final ph = ((t * 0.55 + b.c + k / 3) % 1.0);
            c.drawOval(Rect.fromCenter(center: o, width: 40 + ph * 420, height: (40 + ph * 420) * 0.36),
                ring
                  ..strokeWidth = 4 * (1 - ph) + 1
                  ..color = th.accent.withValues(alpha: 0.5 * (1 - ph) * grow));
          }
        }
      case WelcomeMotif.fireflies:
        // fireflies wander, blinking
        for (final b in _bits) {
          final x = vis.left + w * (0.5 + 0.45 * math.sin(t * (0.3 + b.a * 0.4) + b.b * 9));
          final y = vis.top + h * (0.5 + 0.42 * math.cos(t * (0.25 + b.c * 0.35) + b.d * 9));
          final blink = (0.5 + 0.5 * math.sin(t * (2 + b.d * 3) + b.a * 20)) * grow;
          c.drawCircle(Offset(x, y), 18, p..color = th.warm.withValues(alpha: 0.16 * blink));
          c.drawCircle(Offset(x, y), 5, p..color = Palette.white.withValues(alpha: 0.9 * blink));
        }
      case WelcomeMotif.aurora:
        // slow curtains of light across the upper sky
        for (final b in _bits) {
          final path = Path();
          final base = vis.top + 220 + b.a * 360;
          path.moveTo(vis.left, base);
          for (var x = 0.0; x <= w; x += 40) {
            path.lineTo(vis.left + x, base + math.sin(x / (160 + b.b * 160) + t * (0.6 + b.c * 0.5) + b.d * 6) * 70);
          }
          path
            ..lineTo(vis.right, base + 260)
            ..lineTo(vis.left, base + 260)
            ..close();
          c.drawPath(
              path,
              p
                ..shader = Gradient.linear(Offset(0, base - 70), Offset(0, base + 260),
                    [(b.i.isEven ? th.accent : th.glow).withValues(alpha: 0.42 * grow), th.skyMid.withValues(alpha: 0)]));
          p.shader = null;
        }
      case WelcomeMotif.ribbons:
        // ribbons curl down the screen in the chapter's colours
        final rib = Paint()
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round;
        for (final b in _bits) {
          final path = Path();
          final x0 = vis.left + b.a * w;
          final top = vis.top - 200 + ((t * (80 + b.b * 60) + b.c * h) % (h + 400));
          for (var k = 0; k <= 24; k++) {
            final y = top - k * 22;
            final x = x0 + math.sin(k * 0.45 + t * 2 + b.d * 6) * (40 + b.d * 40);
            k == 0 ? path.moveTo(x, y) : path.lineTo(x, y);
          }
          c.drawPath(
              path,
              rib
                ..strokeWidth = 12 + b.d * 8
                ..color = (b.i % 3 == 0 ? th.warm : b.i % 3 == 1 ? th.glow : th.accent).withValues(alpha: 0.6 * grow));
        }
      case WelcomeMotif.shards:
        // crystal shards fly in and settle into a ring round the emblem
        for (final b in _bits) {
          final k = _ease(_win(t, b.i * 0.035, 1.3));
          final ang = b.i / _bits.length * math.pi * 2 + t * 0.15;
          final home = const Offset(540, 760) + Offset(math.cos(ang), math.sin(ang)) * 330;
          final from = Offset(vis.left + b.a * w, b.b < 0.5 ? vis.top - 80 : vis.bottom + 80);
          final o = Offset.lerp(from, home, k)!;
          c.save();
          c.translate(o.dx, o.dy);
          c.rotate(ang + (1 - k) * 4 + math.sin(t + b.c * 6) * 0.1);
          final s = 16 + b.d * 18;
          final path = Path()
            ..moveTo(0, -s * 1.6)
            ..lineTo(s * 0.6, 0)
            ..lineTo(0, s * 1.6)
            ..lineTo(-s * 0.6, 0)
            ..close();
          c.drawPath(path, p..color = th.accent.withValues(alpha: 0.75 * k));
          c.drawLine(Offset(0, -s * 1.6), Offset(0, s * 1.6), Paint()
            ..strokeWidth = 2
            ..color = Palette.white.withValues(alpha: 0.7 * k));
          c.restore();
        }
    }
  }

  void _emblem(Canvas c, Offset o) {
    final th = theme;
    final k = _ease(_win(t, 0.15, 0.8));
    // rays: their count is the chapter's own
    final ray = Paint()
      ..strokeWidth = 8
      ..strokeCap = StrokeCap.round
      ..color = th.warm.withValues(alpha: 0.7 * k);
    final spin = calm ? 0.0 : t * 0.18;
    for (var i = 0; i < th.rays; i++) {
      final a = spin + i / th.rays * math.pi * 2;
      final d = Offset(math.cos(a), math.sin(a));
      c.drawLine(o + d * 262, o + d * (262 + 46 * k), ray);
    }
    // ===== X-3: HEAVENLY WELCOME WINDOW =====
    // the window opens onto the painting's own heaven (the same look as the
    // gallery, X-2): a golden aura of soft layered rings around it, the
    // picture drawn in as a glowing ribbon, gilded once it is whole, and a
    // gold ring that catches the light as it turns (no blur, layered only)
    final rad = 230 * (0.6 + 0.4 * k);
    for (var i = 14; i >= 1; i--) {
      c.drawCircle(o, rad + 6 + i * 7, Paint()..color = const Color(0xFFFFE4A0).withValues(alpha: 0.028 * k));
    }
    c.drawCircle(o, rad + 14, Paint()..color = th.glow.withValues(alpha: 0.3 * k));
    final pts = painting;
    final window = Rect.fromCircle(center: o, radius: rad);
    if (pts != null && k > 0) {
      final f = calm ? 1.0 : _ease(_win(t, 0.6, 1.8));
      c.saveLayer(window.inflate(2), Paint()..color = Color.fromRGBO(255, 255, 255, k));
      drawPainting(c, window, pts, f, th.skyLow, width: 0.045, still: f >= 1, pad: rad * 0.32, round: true);
      if (f >= 1 && !calm) paintingShine(c, RRect.fromRectXY(window, rad, rad), t, phase: 3.6, period: 4.5);
      c.restore();
    } else {
      c.drawCircle(o, rad, Paint()..color = const Color(0xFFFFF8EE).withValues(alpha: 0.94 * k));
    }
    final turn = calm ? 0.0 : t * 0.6;
    c.drawCircle(o, rad, Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 9
      ..shader = Gradient.sweep(o, [
        const Color(0xFFFFE9A6).withValues(alpha: k), th.warm.withValues(alpha: k), const Color(0xFFFFF7D6).withValues(alpha: k),
        const Color(0xFFD9A03A).withValues(alpha: k), const Color(0xFFFFE9A6).withValues(alpha: k),
      ], const [0, 0.25, 0.5, 0.75, 1], TileMode.clamp, turn, turn + math.pi * 2));
    // the chapter number on a medallion under the window
    final m = o + Offset(0, rad + 6);
    c.drawCircle(m, 58 * k, Paint()..color = th.skyMid);
    c.drawCircle(m, 58 * k, Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 6
      ..color = th.warm.withValues(alpha: k));
    if (k > 0.5) {
      final n = cachedText('${th.chapter + 1}', Fonts.display(th.chapter >= 99 ? 40 : 54));
      n.paint(c, m - Offset(n.width / 2, n.height / 2 + 2));
    }
  }

  void _words(Canvas c) {
    final th = theme;
    void line(String s, TextStyle st, double y, double from, {double maxWidth = 900}) {
      final k = _ease(_win(t, from, 0.6));
      if (k <= 0) return;
      final tp = cachedText(s, st, maxWidth: maxWidth);
      c.save();
      c.translate(540, y + (1 - k) * 40);
      final b = Rect.fromLTWH(-tp.width / 2 - 20, -20, tp.width + 40, tp.height + 40);
      c.saveLayer(b, Paint()..color = Color.fromRGBO(255, 255, 255, k));
      tp.paint(c, Offset(-tp.width / 2, 0));
      c.restore();
      c.restore();
    }

    // a soft smoked panel keeps the words readable over any motif
    final pk = _ease(_win(t, 0.8, 0.6));
    if (pk > 0) {
      final r = RRect.fromRectAndRadius(const Rect.fromLTWH(80, 1080, 920, 290), const Radius.circular(60));
      c.drawRRect(r, Paint()..color = th.skyTop.withValues(alpha: 0.42 * pk));
      c.drawRRect(r, Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = Palette.white.withValues(alpha: 0.16 * pk));
    }
    final idea = finale ? kFinaleIdea : th.idea;
    final detail = finale ? '$painted / ${kLevelsPerChapter - 1} levels painted · the last stroke is yours' : th.detail;
    final ideaSize = cachedText(idea, Fonts.body(44, weight: 800)).width > 860 ? 34.0 : 44.0;
    line(finale ? 'THE FINALE OF' : 'WELCOME TO', Fonts.body(34, color: Palette.white.withValues(alpha: 0.8), weight: 900), 250, 0.25);
    line(th.title, Fonts.display(96, color: th.warm), 300, 0.4);
    line(th.name, Fonts.display(76), 1112, 0.9);
    line(idea, Fonts.body(ideaSize, color: th.glow, weight: 800), 1222, 1.15);
    line(detail, Fonts.body(34, color: Palette.white.withValues(alpha: 0.78)), 1302, 1.35);
    if (t >= tapAfter && !closing) {
      final pulse = 0.55 + 0.45 * math.sin((t - tapAfter) * 3.2);
      final tp = cachedText('Tap to begin', Fonts.body(40, color: Palette.white, weight: 800));
      final r = Rect.fromCenter(center: const Offset(540, 1560), width: tp.width + 90, height: 96);
      c.drawRRect(RRect.fromRectAndRadius(r, const Radius.circular(48)), Paint()..color = th.glow.withValues(alpha: 0.18 + 0.12 * pulse));
      c.drawRRect(RRect.fromRectAndRadius(r, const Radius.circular(48)), Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..color = Palette.white.withValues(alpha: 0.5 + 0.4 * pulse));
      tp.paint(c, r.center - Offset(tp.width / 2, tp.height / 2));
    }
  }
}

class _Bit {
  _Bit(this.a, this.b, this.c, this.d, this.i);
  final double a, b, c, d; // the chapter seed's draws for this bit
  final int i; // its place among the motif's bits
}
