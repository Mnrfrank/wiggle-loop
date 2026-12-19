// ===== E-8: UHD SNAKE =====
// One painter for every snake in the game (play board, map, den peek, skins,
// event card, settings icon), drawn from the studio-baked UHD set
// (tools/blender/bake_snake.py → assets/sprites/snake.*): a sculpted head
// tinted with the skin, untinted glossy eyes on top (so every skin keeps real
// eyes), and scaled body beads. Previews always run tail → head: beads grow
// toward the neck and the HEAD is the biggest, drawn last (the owner's report:
// the old previews had the eyes on the small tail end). Falls back to the old
// tinted ball + painted eyes when the set is missing.
import 'dart:math' as math;
import 'dart:ui';

import '../game/wiggle_game.dart';
import '../meta/skins.dart';
import 'theme.dart';

class SnakeArt {
  SnakeArt._();

  /// The head at [at], radius [r] (game units), facing [angle] (0 = east).
  static void head(Canvas c, WiggleGame g, Offset at, double r, double angle, Color tint,
      {bool scared = false, bool blink = false, double opacity = 1}) {
    final art = g.snakeArt;
    if (art != null && art.has('snake_head')) {
      final size = r * 2 / 0.84;
      art.draw(c, 'snake_head', at, size, angle: angle, tint: tint, opacity: opacity);
      if (blink) {
        _blink(c, at, r, angle);
      } else {
        art.draw(c, scared ? 'snake_eyes_scared' : 'snake_eyes', at, size, angle: angle, opacity: opacity);
      }
      return;
    }
    // X-1: the world 'snake_ball' bakes carry a square shadow plate — the
    // fallback is a plain painted ball instead
    _ball(c, at, r, tint, opacity);
    if (blink) return _blink(c, at, r, angle);
    final u = Offset(math.cos(angle), math.sin(angle)), side = Offset(-u.dy, u.dx);
    for (final s in [-1.0, 1.0]) {
      final e = at + u * (r * 0.3) + side * (r * 0.48 * s);
      c.drawCircle(e, r * 0.32, Paint()..color = Palette.white.withValues(alpha: opacity));
      c.drawCircle(e + u * (r * 0.1), r * (scared ? 0.1 : 0.17), Paint()..color = Palette.ink.withValues(alpha: opacity));
    }
  }

  static void _blink(Canvas c, Offset at, double r, double angle) {
    final u = Offset(math.cos(angle), math.sin(angle)), side = Offset(-u.dy, u.dx);
    final p = Paint()
      ..strokeWidth = r * 0.1
      ..strokeCap = StrokeCap.round
      ..color = Palette.ink;
    for (final s in [-1.0, 1.0]) {
      final e = at + u * (r * 0.3) + side * (r * 0.48 * s);
      c.drawLine(e - side * (r * 0.2), e + side * (r * 0.2), p);
    }
  }

  /// One body bead (radius [r]) whose scales run along [angle].
  static void bead(Canvas c, WiggleGame g, Offset at, double r, double angle, Color tint, {double opacity = 1}) {
    final art = g.snakeArt;
    if (art != null && art.has('snake_body')) {
      art.draw(c, 'snake_body', at, r * 2 / 0.84, angle: angle, tint: tint, opacity: opacity);
    } else {
      _ball(c, at, r, tint, opacity);
    }
  }

  static void _ball(Canvas c, Offset at, double r, Color tint, double opacity) {
    c.drawCircle(at, r, Paint()..color = tint.withValues(alpha: opacity));
    c.drawCircle(at.translate(-r * 0.25, -r * 0.3), r * 0.36, Paint()..color = Palette.white.withValues(alpha: 0.35 * opacity));
  }

  /// A little wiggling snake of skin [s], tail at [tail], head to the right:
  /// beads grow toward the head, the head is the biggest and drawn last.
  static void preview(Canvas c, WiggleGame g, Skin s, Offset tail,
      {int n = 10, double step = 30, double t = 0, double amp = 22, double tailR = 15, double headR = 36, double opacity = 1}) {
    Offset at(int k) => Offset(tail.dx + k * step, tail.dy + math.sin(t * 4 - (n - 1 - k) * 0.7) * amp);
    // X-1: a faded snake fades as ONE piece (bead-by-bead fading showed every
    // overlap as a darker see-through ring)
    if (opacity < 1) {
      c.saveLayer(Rect.fromLTRB(tail.dx - headR * 2, tail.dy - amp - headR * 2, tail.dx + n * step + headR * 2, tail.dy + amp + headR * 2),
          Paint()..color = Color.fromRGBO(255, 255, 255, opacity));
      preview(c, g, s, tail, n: n, step: step, t: t, amp: amp, tailR: tailR, headR: headR);
      c.restore();
      return;
    }
    for (var k = 0; k < n - 1; k++) {
      final f = n <= 2 ? 1.0 : k / (n - 2); // E-9: no division by zero for a 2-piece snake
      final r = tailR + (headR * 0.82 - tailR) * f;
      final p = at(k), q = at(k + 1);
      bead(c, g, p, r, math.atan2(q.dy - p.dy, q.dx - p.dx), s.body, opacity: opacity);
    }
    final h = at(n - 1), b = at(n - 2);
    head(c, g, h, headR, math.atan2(h.dy - b.dy, h.dx - b.dx), s.head, opacity: opacity);
  }
}
