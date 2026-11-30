// ===== R-1: WHAT'S NEW — SLIDE LAB (beta) =====
// The canvas mock-up "What's new: Slide Lab": the first time a beta build opens
// the map, a full-screen card announces the new mode — two same-colour blocks
// merging into a glowing power block, the ladder 2 → POWER · 3 → SUPER · 4+ →
// MEGA, three feature chips, TRY IT (the one solid action) and "Later".
// Shown once (`Progress.seen` 'whatsnew.lab'); the map's banner and the Lab
// key's NEW tag stay until Slide Lab is opened. Procedural, no blur.
import 'dart:math' as math;
import 'dart:ui';

import '../game/wiggle_game.dart';
import '../ui/candy.dart';
import '../ui/kit.dart';
import '../ui/theme.dart';

const Rect kWhatsNewTry = Rect.fromLTWH(90, 1560, 900, 150);
const Rect kWhatsNewLater = Rect.fromLTWH(240, 1740, 600, 90);
const Rect kWhatsNewClose = Rect.fromLTWH(930, 70, 110, 110);

class WhatsNewPanel {
  WhatsNewPanel(this.game);

  final WiggleGame game;
  bool open = false;
  double _t = 0, _openAt = 0;
  String? _down;
  double up = 0, down = 0; // Q-2: tall-phone bands (set by the home scene)

  /// Opens once per install (beta only; the caller checks labsOn).
  bool maybeShow() {
    if (!game.progress.seen.add('whatsnew.lab')) return false;
    game.saveProgress();
    open = true;
    _openAt = _t;
    gameLog('whats new open');
    return true;
  }

  void close() {
    open = false;
    _down = null;
  }

  void update(double dt) => _t += dt;

  Rect get _try => kWhatsNewTry.translate(0, down);
  Rect get _later => kWhatsNewLater.translate(0, down);
  Rect get _close => kWhatsNewClose.translate(0, -up);

  String? _hit(Offset p) => _try.inflate(10).contains(p)
      ? 'try'
      : _later.inflate(10).contains(p)
          ? 'later'
          : _close.inflate(10).contains(p)
              ? 'close'
              : null;

  void pointerDown(Offset p) {
    _down = _hit(p);
    if (_down != null) game.keyDown();
  }

  void pointerUp(Offset p) {
    final d = _down;
    _down = null;
    if (d == null || _hit(p) != d) return;
    game.uiFeedback();
    close();
    if (d == 'try') {
      gameLog('whats new: try it');
      game.showSlideMap();
    }
  }

  void cancel() => _down = null;

  // ---- drawing ------------------------------------------------------------------
  static const _pink = Color(0xFFE0457B), _pinkHi = Color(0xFFFF9AC6), _pinkLip = Color(0xFFA92A5C);
  static const _gold = Color(0xFFFFB020), _goldHi = Color(0xFFFFF1A8), _goldLip = Color(0xFFC97A00);
  static const _sun = Color(0xFFFFD23F);

  void render(Canvas canvas, Rect v) {
    if (!open) return;
    final f = math.min(1.0, (_t - _openAt) / 0.35);
    final k = 1 - math.pow(1 - f, 3).toDouble();
    canvas.save();
    canvas.drawRect(
        v,
        Paint()
          ..shader = Gradient.radial(Offset(540, 560 - up), 1500,
              const [Color(0xFFFF7AB3), Color(0xFF8A5CF0), Color(0xFF2B2350)], const [0, 0.42, 1]));
    // slow rays behind the hero
    final rays = Paint()..color = Palette.white.withValues(alpha: 0.07 * k);
    final hero = Offset(540, 620 - up * 0.5);
    for (var i = 0; i < 12; i++) {
      final a = i / 12 * math.pi * 2 + _t * 0.08, b = a + 0.12;
      canvas.drawPath(
          Path()
            ..moveTo(hero.dx, hero.dy)
            ..lineTo(hero.dx + math.cos(a) * 2200, hero.dy + math.sin(a) * 2200)
            ..lineTo(hero.dx + math.cos(b) * 2200, hero.dy + math.sin(b) * 2200)
            ..close(),
          rays);
    }
    // NEW UPDATE · BETA pill + close key
    final pill = cachedText('NEW UPDATE · BETA', Fonts.body(36, color: const Color(0xFF2B2350), weight: 900));
    final pr = Rect.fromCenter(center: Offset(540, 125 - up), width: pill.width + 70, height: 76);
    canvas.drawRRect(RRect.fromRectAndRadius(pr, const Radius.circular(38)), Paint()..color = _sun);
    pill.paint(canvas, pr.center - Offset(pill.width / 2, pill.height / 2));
    final cr = _close;
    canvas.drawCircle(cr.center, 52, Paint()..color = Palette.white.withValues(alpha: _down == 'close' ? 0.3 : 0.18));
    canvas.drawCircle(
        cr.center,
        52,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3
          ..color = Palette.white.withValues(alpha: 0.45));
    canvas.save();
    canvas.translate(cr.center.dx, cr.center.dy);
    Icons2.close(canvas, 60, Palette.white);
    canvas.restore();

    // the hero: two pink blocks slide together into a gold power block
    final beat = (math.sin(_t * 2.4) + 1) / 2;
    final gap = 230 - 40 * k;
    _block(canvas, hero + Offset(-gap, 60), 220, -0.17, _pinkHi, _pink, _pinkLip);
    _block(canvas, hero + Offset(gap, 60), 220, 0.17, _pinkHi, _pink, _pinkLip);
    canvas.drawCircle(hero, 230 + beat * 16, Paint()..color = _sun.withValues(alpha: 0.18 * k));
    canvas.drawCircle(hero, 175 + beat * 10, Paint()..color = _sun.withValues(alpha: 0.22 * k));
    final s = 260 * (0.85 + 0.15 * k) * (1 + beat * 0.03);
    _block(canvas, hero, s, 0, _goldHi, _gold, _goldLip, ring: true);
    canvas.save();
    canvas.translate(hero.dx, hero.dy);
    _bolt(canvas, s * 0.55);
    canvas.restore();
    // the merge ladder (the fonts have no arrow glyph: chevrons are drawn)
    const steps = [('2', 'POWER'), ('3', 'SUPER'), ('4+', 'MEGA')];
    final parts = [for (final (n, w) in steps) (cachedText(n, Fonts.display(52, color: _sun)), cachedText(w, Fonts.display(52, color: _sun)))];
    const arrow = 46.0, gapW = 54.0;
    var total = 0.0;
    for (final (a, b) in parts) {
      total += a.width + arrow + b.width;
    }
    total += gapW * (parts.length - 1);
    var x = 540 - total / 2;
    final ly = hero.dy + 250;
    final chev = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 8
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..color = _sun;
    for (var i = 0; i < parts.length; i++) {
      final (a, b) = parts[i];
      a.paint(canvas, Offset(x, ly));
      x += a.width;
      final cy = ly + a.height / 2;
      canvas.drawPath(
          Path()
            ..moveTo(x + 12, cy - 12)
            ..lineTo(x + 26, cy)
            ..lineTo(x + 12, cy + 12),
          chev);
      x += arrow;
      b.paint(canvas, Offset(x, ly));
      x += b.width;
      if (i < parts.length - 1) {
        canvas.drawCircle(Offset(x + gapW / 2, cy), 6, Paint()..color = _sun);
        x += gapW;
      }
    }

    final ty = 1000 - up * 0.3;
    final title = cachedText('Slide Lab', Fonts.display(130));
    title.paint(canvas, Offset(540 - title.width / 2, ty));
    const lines = ['Slide jigsaw blocks, merge same colours', 'into power blocks, and pair two powers', 'for a super blast.'];
    for (var i = 0; i < lines.length; i++) {
      final l = cachedText(lines[i], Fonts.body(42, color: Palette.white.withValues(alpha: 0.9), weight: 800));
      final sc = math.min(1.0, 940 / l.width);
      canvas.save();
      canvas.translate(540, ty + 175 + i * 58.0);
      canvas.scale(sc);
      l.paint(canvas, Offset(-l.width / 2, 0));
      canvas.restore();
    }

    // three feature chips
    const feats = [
      ('60 levels', '6 worlds + endless'),
      ('Blasts', 'power + power'),
      ('Boosters', 'hammer · swap · wand'),
    ];
    final fy = 1330 + down * 0.4;
    for (var i = 0; i < 3; i++) {
      final r = Rect.fromLTWH(60 + i * 330.0, fy, 300, 190);
      final rr = RRect.fromRectAndRadius(r, const Radius.circular(50));
      canvas.drawRRect(rr, Paint()..color = Palette.white.withValues(alpha: 0.14));
      canvas.drawRRect(
          rr,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 3
            ..color = Palette.white.withValues(alpha: 0.35));
      canvas.save();
      canvas.translate(r.center.dx, r.top + 52);
      switch (i) {
        case 0:
          Icons2.gallery(canvas, 64, Palette.white);
        case 1:
          _bolt(canvas, 46, color: Palette.white);
        default:
          Icons2.lab(canvas, 64, Palette.white);
      }
      canvas.restore();
      final t = cachedText(feats[i].$1, Fonts.display(42));
      t.paint(canvas, Offset(r.center.dx - t.width / 2, r.top + 92));
      final sub = cachedText(feats[i].$2, Fonts.body(28, color: Palette.white.withValues(alpha: 0.78), weight: 800));
      final ss = math.min(1.0, 270 / sub.width); // one line, scaled to fit the chip
      canvas.save();
      canvas.translate(r.center.dx, r.top + 144);
      canvas.scale(ss);
      sub.paint(canvas, Offset(-sub.width / 2, 0));
      canvas.restore();
    }

    // TRY IT (solid) + Later (text)
    final tr = _try.shift(Offset(0, _down == 'try' ? 8 : 0));
    final trr = RRect.fromRectAndRadius(tr, const Radius.circular(75));
    if (_down != 'try') canvas.drawRRect(trr.shift(const Offset(0, 16)), Paint()..color = const Color(0xFFD9542F));
    canvas.drawRRect(
        trr,
        Paint()
          ..shader = Gradient.linear(tr.topCenter, tr.bottomCenter, const [Color(0xFFFF9A5A), Color(0xFFFF7A45)]));
    final tt = cachedText('TRY IT', Fonts.display(70));
    tt.paint(canvas, tr.center - Offset(tt.width / 2, tt.height / 2));
    final lt = cachedText('Later · it lives on the map\'s Lab key',
        Fonts.body(36, color: Palette.white.withValues(alpha: _down == 'later' ? 1 : 0.85), weight: 900));
    lt.paint(canvas, _later.center - Offset(lt.width / 2, lt.height / 2));
    canvas.restore();
  }

  void _block(Canvas c, Offset o, double s, double rot, Color hi, Color face, Color lip, {bool ring = false}) {
    c.save();
    c.translate(o.dx, o.dy);
    c.rotate(rot);
    final r = Rect.fromCenter(center: Offset.zero, width: s, height: s);
    final rr = RRect.fromRectAndRadius(r, Radius.circular(s * 0.22));
    if (ring) {
      c.drawRRect(
          rr.inflate(14),
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 14
            ..color = Palette.white.withValues(alpha: 0.35));
    }
    c.drawRRect(rr.shift(Offset(0, s * 0.07)), Paint()..color = lip);
    c.drawRRect(rr, Paint()..shader = Gradient.linear(r.topLeft, r.bottomRight, [hi, face]));
    // a soft top sheen (lit straight down, like the baked pieces)
    c.drawRRect(
        RRect.fromRectAndRadius(Rect.fromLTWH(r.left + s * 0.12, r.top + s * 0.08, s * 0.76, s * 0.22), Radius.circular(s * 0.11)),
        Paint()..color = Palette.white.withValues(alpha: 0.28));
    // the jigsaw knob on the right side
    c.drawCircle(Offset(r.right + s * 0.06, 0), s * 0.13, Paint()..color = face);
    c.restore();
  }

  void _bolt(Canvas c, double s, {Color color = Palette.white}) {
    c.drawPath(
        Path()
          ..moveTo(s * 0.1, -s * 0.5)
          ..lineTo(-s * 0.32, s * 0.08)
          ..lineTo(-s * 0.02, s * 0.08)
          ..lineTo(-s * 0.12, s * 0.5)
          ..lineTo(s * 0.32, -s * 0.08)
          ..lineTo(s * 0.02, -s * 0.08)
          ..close(),
        Paint()..color = color);
  }
}
