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
    final head = cachedText('$total / ${kSlideLevels * 3} stars · Hammer ${b['hammer'] ?? 0} · Swap ${b['swap'] ?? 0} · Wand ${b['wand'] ?? 0}',
        Fonts.body(34, color: onSkyInk, weight: 800));
    head.paint(canvas, Offset(540 - head.width / 2, 30));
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
