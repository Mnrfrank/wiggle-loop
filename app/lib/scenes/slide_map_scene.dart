// ===== Q-1: SLIDE LAB — the map of its worlds (beta only) =====
// Six worlds of ten levels (each world its own look and idea), then endless
// boards. A level opens once the one before it has a star. Stars and booster
// counts are Slide Lab's own (`Progress.slideStars` / `slideBoost`); they never
// touch the campaign.
import 'dart:ui';

import '../slide/slide_core.dart';
import '../ui/candy.dart';
import '../ui/glass.dart';
import '../ui/kit.dart' show Icons2;
import '../ui/theme.dart';
import 'menu_screen.dart';
import 'slide_art.dart';

class SlideMapScene extends MenuScreen {
  SlideMapScene() : super('Slide Lab', 'Slide, merge, blast · a beta test mode');

  @override
  String get id => 'slidemap';

  static const double _worldH = 520, _intro = 150;
  static const double _pebble = 150;

  @override
  double get contentHeight => _intro + kSlideWorlds.length * _worldH + 260;

  bool open(int L) => L == 1 || (game.progress.slideStars[L - 1] ?? 0) > 0;
  int get nextLevel {
    var n = 1;
    while (n <= kSlideLevels && (game.progress.slideStars[n] ?? 0) > 0) {
      n++;
    }
    return n;
  }

  Offset _node(int w, int i) => Offset(150 + (i % 5) * 195.0, _intro + w * _worldH + 200 + (i ~/ 5) * 170.0);
  Rect get _endless => Rect.fromLTWH(190, _intro + kSlideWorlds.length * _worldH + 40, 700, 140);

  @override
  void paintContent(Canvas canvas) {
    final total = game.progress.slideStars.values.fold<int>(0, (a, b) => a + b), b = game.progress.slideBoost;
    // R-1: stars and boosters on one dark glass bar (the canvas mock-up), with a BETA tag
    final bar = Rect.fromLTWH(50, 10, 980, 100);
    glassRect(canvas, bar, radius: 50, lift: 6);
    const white = Color(0xFFFFFFFF);
    final items = <(void Function(Canvas, double, Color)?, String)>[
      (null, '$total / ${kSlideLevels * 3}'),
      (Icons2.hammer, '${b['hammer'] ?? 0}'),
      (Icons2.swap, '${b['swap'] ?? 0}'),
      (Icons2.wand, '${b['wand'] ?? 0}'),
    ];
    for (var i = 0; i < items.length; i++) {
      final cx = bar.left + 70 + i * 205.0 + (i == 0 ? 0 : 60), cy = bar.center.dy;
      final (icon, text) = items[i];
      canvas.save();
      canvas.translate(cx, cy);
      if (icon == null) {
        canvas.drawPath(starPath(24), Paint()..color = Palette.star);
      } else {
        icon(canvas, 52, white);
      }
      canvas.restore();
      final t = cachedText(text, Fonts.display(40, color: white));
      t.paint(canvas, Offset(cx + 36, cy - t.height / 2));
    }
    final beta = cachedText('BETA', Fonts.body(28, color: white, weight: 900));
    final br = Rect.fromCenter(center: Offset(bar.right - 80, bar.center.dy), width: beta.width + 36, height: 48);
    canvas.drawRRect(RRect.fromRectAndRadius(br, const Radius.circular(24)), Paint()..color = const Color(0xFFE0457B));
    beta.paint(canvas, br.center - Offset(beta.width / 2, beta.height / 2));
    final next = nextLevel;
    for (var w = 0; w < kSlideWorlds.length; w++) {
      final y0 = _intro + w * _worldH;
      if (!onScreen(y0, y0 + _worldH)) continue;
      final world = kSlideWorlds[w], look = kSlideLooks[world.look]!;
      final card = Rect.fromLTWH(50, y0, 980, _worldH - 40);
      final rr = RRect.fromRectAndRadius(card, const Radius.circular(48));
      canvas.drawRRect(rr.shift(const Offset(0, 8)), Paint()..color = look.lip);
      canvas.drawRRect(rr, Paint()..shader = Gradient.linear(card.topLeft, card.bottomRight, [look.page0, look.page1]));
      final ink = look.dark ? const Color(0xFFF3F4FF) : const Color(0xFF2B2350);
      final t = cachedText('${w + 1}. ${world.name}', Fonts.display(54, color: ink));
      t.paint(canvas, Offset(90, y0 + 28));
      final s = cachedText(world.blurb, Fonts.body(32, color: ink.withValues(alpha: .8), weight: 800), maxWidth: 900);
      s.paint(canvas, Offset(90, y0 + 98));
      for (var i = 0; i < 10; i++) {
        final L = w * 10 + i + 1, o = _node(w, i), isOpen = open(L), st = game.progress.slideStars[L] ?? 0;
        final pr = RRect.fromRectAndRadius(Rect.fromCenter(center: o, width: _pebble, height: 130), const Radius.circular(36));
        canvas.drawRRect(pr.shift(const Offset(0, 6)), Paint()..color = shade(look.tray, -.3));
        canvas.drawRRect(pr, Paint()..color = isOpen ? look.tray : look.tray.withValues(alpha: .45));
        if (L == next) {
          canvas.drawRRect(
              pr.inflate(6),
              Paint()
                ..style = PaintingStyle.stroke
                ..strokeWidth = 6
                ..color = look.lit);
        }
        if (isOpen) {
          final n = cachedText('$L', Fonts.display(58, color: const Color(0xFFFFFFFF)));
          n.paint(canvas, o - Offset(n.width / 2, n.height / 2 + (st > 0 ? 12 : 0)));
        } else {
          canvas.save(); // Q-2: a clear lock instead of a tiny dot
          canvas.translate(o.dx, o.dy);
          Icons2.lock(canvas, 46, const Color(0xB3FFFFFF));
          canvas.restore();
        }
        if (st > 0) {
          final sp = cachedText('★' * st, Fonts.body(30, color: const Color(0xFFFFD23F), weight: 900));
          sp.paint(canvas, o + Offset(-sp.width / 2, 22));
        }
      }
    }
    final e = _endless, ready = nextLevel > kSlideLevels;
    frostCard(canvas, e, radius: 70, alpha: ready ? .8 : .4);
    final et = cachedText(ready ? 'Endless boards' : 'Endless boards · after level $kSlideLevels', Fonts.display(46, color: harmony.ink));
    et.paint(canvas, e.center - Offset(et.width / 2, et.height / 2));
  }

  @override
  void tapContent(Offset p) {
    for (var w = 0; w < kSlideWorlds.length; w++) {
      for (var i = 0; i < 10; i++) {
        final L = w * 10 + i + 1;
        if ((p - _node(w, i)).distance < 80 && open(L)) {
          game.uiFeedback();
          game.startSlide(L);
          return;
        }
      }
    }
    if (_endless.contains(p) && nextLevel > kSlideLevels) {
      game.uiFeedback();
      game.startSlide(kSlideLevels + 1 + DateTime.now().millisecondsSinceEpoch % 9999);
    }
  }

  @override
  void goBack() => game.showHome();
}
