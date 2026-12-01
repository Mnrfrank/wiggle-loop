// ===== S-1: PLAY HUB (beta) — the mock-up "Home & Play Hub" =====
// Hero card (brand, a looping neon track, the chapter's progress), the quick
// play card (the next level drawn small, its goals, RESUME RUN), the stats
// ribbon, the launchpad (Arcade Rush = the campaign, Zen Practice, Daily
// Picture Hunt, Slide Lab), the equipped snake and two quick switches.
import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/material.dart' show Icons, IconData;

import '../levels/chapters.dart';
import '../levels/endless.dart' show chapterSpec;
import '../meta/events.dart';
import '../meta/labs.dart';
import '../meta/skins.dart';
import '../meta/medals.dart';
import '../board/level_def.dart';
import '../meta/pace.dart';
import '../ui/snake_art.dart';
import '../scenes/mode_panel.dart';
import 'neon_draw.dart';
import 'neon_kit.dart';
import 'neon_screen.dart';
import 'neon_shop.dart';

class NeonHome extends NeonScreen {
  NeonHome({this.pickPaceFor});

  /// E-4: a first campaign level waits for the pace picker.
  final int? pickPaceFor;
  late final ModePanel modes = ModePanel(game);

  @override
  Future<void> onLoad() async {
    await super.onLoad();
    if (pickPaceFor != null) modes.show(pickPaceFor!);
  }

  @override
  void update(double dt) {
    super.update(dt);
    modes.update(dt);
  }

  @override
  void paintOver(Canvas c) => modes.render(c, game.visibleDesign);

  @override
  void pointerDown(int pointer, Offset p, double ts) {
    if (!modes.open) return super.pointerDown(pointer, p, ts);
    if (modes.tapOutside(p)) {
      modes.close();
    } else {
      modes.down(p);
    }
  }

  @override
  void pointerUp(int pointer, Offset p, double ts) {
    if (!modes.open) return super.pointerUp(pointer, p, ts);
    modes.up(p);
  }

  @override
  void pointerCancel(int pointer) {
    modes.cancel();
    super.pointerCancel(pointer);
  }

  @override
  bool onBack() {
    if (modes.open) {
      modes.close();
      return true;
    }
    return super.onBack();
  }

  @override
  String get id => 'home';
  @override
  String get tab => 'play';

  Path? _loop;

  @override
  double paintBody(Canvas c) {
    final p = game.progress;
    final next = p.nextLevel, ch = next ~/ kLevelsPerChapter, slot = next % kLevelsPerChapter;
    final spec = chapterSpec(ch);
    var y = 0.0;
    final x = px(16), w = 1080 - px(32);

    // ---- hero card ----
    final hero = Rect.fromLTWH(x, y, w, px(220));
    nCard(c, hero, color: N.low, blobs: [(const Offset(12, 12), 110, const Color(0x3300F5D4)), (const Offset(346, 208), 110, const Color(0x40E20476))]);
    c.save();
    c.clipRRect(rr(hero, 12));
    c.translate(hero.left, hero.top);
    c.scale(hero.width / px(360), hero.height / px(220));
    final loop = _loop ??= () {
      Offset q(double a, double b) => Offset(a * u, b * u);
      final a = q(40, 110), b1 = q(40, 50), b2 = q(120, 50), m = q(180, 110), d1 = q(240, 170), d2 = q(320, 170), e = q(320, 110);
      final f1 = q(320, 50), f2 = q(240, 50), g1 = q(120, 170), g2 = q(40, 170);
      return Path()
        ..moveTo(a.dx, a.dy)
        ..cubicTo(b1.dx, b1.dy, b2.dx, b2.dy, m.dx, m.dy)
        ..cubicTo(d1.dx, d1.dy, d2.dx, d2.dy, e.dx, e.dy)
        ..cubicTo(f1.dx, f1.dy, f2.dx, f2.dy, m.dx, m.dy)
        ..cubicTo(g1.dx, g1.dy, g2.dx, g2.dy, a.dx, a.dy)
        ..close();
    }();
    c.drawPath(loop, Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 12 * u
      ..strokeCap = StrokeCap.round
      ..color = N.highest.withValues(alpha: 0.4));
    // a cyan dash runs round the loop (the mock's animated stroke)
    final metric = loop.computeMetrics().first, len = metric.length;
    final start = (now * 0.25 % 1) * len;
    for (final (s0, s1) in [(start, math.min(len, start + 80 * u)), if (start + 80 * u > len) (0.0, start + 80 * u - len)]) {
      c.drawPath(metric.extractPath(s0, s1), Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4 * u
        ..strokeCap = StrokeCap.round
        ..color = N.cyan.withValues(alpha: 0.55));
    }
    c.restore();
    final hx = hero.left + px(16);
    final live = nChip(c, Offset(hx, hero.top + px(16)), 'LIVE CAMPAIGN', bg: N.highest.withValues(alpha: 0.8), fg: N.primary, style: nMono(10, c: N.primary), padX: 18);
    nDot(c, Offset(live.left + px(9), live.center.dy), 7, N.cyan, pulse: 0.4 * math.sin(now * 3).abs());
    nChip(c, Offset(hero.right - px(16), hero.top + px(17)), 'CH ${ch + 1} · ${Pace.tier(next).label.toUpperCase()}',
        icon: Icons.bolt, bg: N.highest.withValues(alpha: 0.8), fg: N.goldDeep, style: nMono(10, c: N.gold), h: 20, align: Align.right);
    nText(c, 'WIGGLE LOOP', nHead(32, c: N.primary, ls: -0.02), Offset(hx, hero.top + px(62)));
    nText(c, 'Rotate the track. Race the snake.\nReveal the picture.', nBody(15, c: N.textSoft), Offset(hx, hero.top + px(104)));
    final strip = Rect.fromLTWH(hx, hero.bottom - px(52), w - px(32), px(36));
    nFill(c, strip, N.lowest.withValues(alpha: 0.8), radius: 8);
    nIcon(c, Icons.motion_photos_on, Offset(strip.left + px(18), strip.center.dy), 18, N.magenta);
    nText(c, 'CHAPTER PAINTING', nMono(10, c: N.pinkFixed), Offset(strip.left + px(32), strip.center.dy), middle: true);
    final done = p.chapterDone(ch), frac = done / kLevelsPerChapter;
    nBar(c, Rect.fromLTWH(strip.right - px(140), strip.center.dy - px(3), px(96), px(6)), frac, [N.cyan], glow: true);
    nText(c, '${(frac * 100).round()}%', nMono(10, c: N.cyanFixed), Offset(strip.right - px(10), strip.center.dy), align: Align.right, middle: true);
    y = hero.bottom + px(16);

    // ---- quick play card ----
    final qp = Rect.fromLTWH(x, y, w, px(268));
    nCard(c, qp, color: N.container, blobs: [(const Offset(340, 20), 80, const Color(0x1A00F5D4))]);
    final qx = qp.left + px(16);
    final badge = nChip(c, Offset(qx, qp.top + px(16)), 'CHAPTER ${ch + 1}', bg: N.magenta, fg: const Color(0xFFFFFBFF), h: 20, padX: 8);
    nText(c, 'LEVEL ${slot + 1} OF $kLevelsPerChapter', nMono(10, c: N.textSoft), Offset(badge.right + px(8), badge.center.dy), middle: true);
    nText(c, '${spec.painting} · ${Pace.tier(next).label}', nHead(22, w: 600), Offset(qx, qp.top + px(42)), maxW: w - px(80));
    final ib = Rect.fromLTWH(qp.right - px(52), qp.top + px(16), px(36), px(36));
    nGlow(c, rr(ib, 8), N.cyan, spread: 6, alpha: 0.3);
    nFill(c, ib, N.high, radius: 8);
    nIcon(c, Icons.play_circle_outline, ib.center, 20, N.cyan);
    // the level itself, small
    final mini = Rect.fromLTWH(qx, qp.top + px(84), px(112), px(112));
    nFill(c, mini, N.lowest, radius: 8);
    final lv = _levelOrNull(next);
    if (lv != null) drawMiniLevel(c, mini.deflate(px(4)), lv, gap: 2, radius: 3, t: now);
    // goals
    final medals = lv == null || next >= kLevelCount ? null : game.medalsFor(next);
    final got = p.starsOf(next), medal = p.medal[next] ?? 0;
    final goals = <(String, IconData, String, bool)>[
      ('Gold time', Icons.timer_outlined, medals == null ? '—' : '< ${medals.gold.toStringAsFixed(1)}s', medal >= Medal.gold.index),
      ('Full mosaic stencil', Icons.star, '$got/3', got == 3),
      ('Zero derails', Icons.star_border, p.isDone(next) ? 'Clean' : 'Try', p.isDone(next)),
    ];
    for (var i = 0; i < goals.length; i++) {
      final (label, icon, value, ok) = goals[i];
      final gr = Rect.fromLTWH(mini.right + px(8), mini.top + i * px(30) + px(8), qp.right - px(16) - mini.right - px(8), px(26));
      nFill(c, gr, N.lowest, radius: 4);
      nText(c, label, nBody(13, c: N.textSoft), Offset(gr.left + px(6), gr.center.dy), middle: true, maxW: gr.width - px(70));
      nText(c, value, nMono(10, c: ok ? N.gold : N.textSoft), Offset(gr.right - px(6), gr.center.dy), align: Align.right, middle: true);
      nIcon(c, icon, Offset(gr.right - px(14) - nWidth(value, nMono(10)), gr.center.dy), 14, ok ? N.goldDeep : N.outline);
    }
    final cta = Rect.fromLTWH(qx, qp.bottom - px(64), w - px(32), px(48));
    nAction(c, cta, p.isDone(next) ? 'REPLAY RUN — LEVEL ${slot + 1}' : 'RESUME RUN — LEVEL ${slot + 1}',
        icon: Icons.sports_esports, pressed: pressed(cta), fg: N.onPrimary);
    tap(cta, () => game.startCampaign(next));
    tap(mini, () => game.startCampaign(next));
    y = qp.bottom + px(16);

    // ---- stats ribbon ----
    final cw = (w - px(16)) / 3;
    final painted = [for (var cc = 0; cc < kChapters.length; cc++) if (p.chapterDone(cc) == kLevelsPerChapter) cc].length;
    final stats = <(IconData, String, Color, String, String, double)>[
      (Icons.stars_outlined, 'STARS', N.goldDeep, '${p.totalStars}', '/1.5k', p.totalStars / (kLevelCount * 3)),
      (Icons.palette_outlined, 'GALLERY', N.magenta, '$painted', '/${kChapters.length} Arts', painted / kChapters.length),
      (Icons.blur_on, 'MOSAIC', N.cyan, '${(frac * 100).round()}% ', spec.painting, frac),
    ];
    for (var i = 0; i < 3; i++) {
      final (icon, label, col, big, small, f) = stats[i];
      final r = Rect.fromLTWH(x + i * (cw + px(8)), y, cw, px(72));
      nCard(c, r, color: N.low, radius: 12);
      nIcon(c, icon, Offset(r.left + px(14), r.top + px(16)), 16, col);
      nText(c, label, nMono(10, c: N.textSoft), Offset(r.left + px(26), r.top + px(16)), middle: true);
      final bw = nText(c, big, nMono(14, w: 700, c: i == 0 ? N.gold : i == 1 ? N.pink : N.primary), Offset(r.left + px(8), r.top + px(30))).width;
      nText(c, small, nBody(12, c: N.textSoft.withValues(alpha: 0.6)), Offset(r.left + px(8) + bw, r.top + px(32)), maxW: cw - bw - px(14));
      nBar(c, Rect.fromLTWH(r.left + px(8), r.bottom - px(14), cw - px(16), px(4)), f, [col]);
    }
    y += px(72) + px(16);

    // ---- launchpad ----
    nText(c, 'LAUNCHPAD SELECT', nMono(12, w: 500, c: N.textSoft), Offset(x + px(4), y));
    final modes = <(IconData, Color, String, String, Color, String, void Function())>[
      (Icons.speed, N.cyan, 'Arcade Rush', 'LIVE CRAWL', N.primary, 'The campaign: race the snake, 3-star detours', () => game.startCampaign(next)),
      (Icons.self_improvement, N.magenta, 'Zen Practice', 'NO TIMER', N.textSoft, 'Zero countdown, the snake waits for you', game.showZen),
      (Icons.view_comfy_outlined, N.goldDeep, 'Daily Picture Hunt', '+1 HINT', N.gold,
          p.dailyOpen ? 'One puzzle a day, the same for everyone' : 'Opens after 10 levels', () => p.dailyOpen ? game.startDaily() : toast('The daily puzzle opens after 10 levels')),
      if (_event != null)
        (Icons.celebration_outlined, N.goldDeep, _event!.name, 'SEASONAL', N.gold,
            p.dailyOpen ? '${p.eventDone(_event!, _event!.seasonOf(game.today()))}/$kEventLevels levels · win the ${skinById(_event!.skin).name} skin' : 'Opens after 10 levels',
            _playEvent),
      if (labsOn) (Icons.extension_outlined, N.pink, 'Slide Lab', 'NEW', N.pink, 'Slide, merge and blast jigsaw blocks', game.showSlideMap),
    ];
    nText(c, '${modes.length} MODES READY', nMono(10, c: N.primary), Offset(1080 - x - px(4), y + px(2)), align: Align.right);
    y += px(24);
    for (final (icon, col, name, tag, tagCol, blurb, go) in modes) {
      final r = Rect.fromLTWH(x, y, w, px(72));
      nCard(c, r, color: pressed(r) ? N.high : N.container);
      final ic = Rect.fromLTWH(r.left + px(12), r.top + px(12), px(48), px(48));
      nGlow(c, rr(ic, 8), col, spread: 6, alpha: 0.3);
      nFill(c, ic, N.highest, radius: 8);
      nIcon(c, icon, ic.center, 24, col);
      final tw = nText(c, name, nHead(20, w: 600), Offset(ic.right + px(12), r.top + px(14)), maxW: px(170)).width;
      nChip(c, Offset(ic.right + px(20) + tw, r.top + px(17)), tag, bg: tagCol.withValues(alpha: 0.18), fg: tagCol, h: 18, padX: 6);
      nText(c, blurb, nBody(13, c: N.textSoft), Offset(ic.right + px(12), r.top + px(44)), maxW: w - px(110));
      nIcon(c, Icons.chevron_right, Offset(r.right - px(18), r.center.dy), 20, N.textSoft);
      tap(r, go);
      y += px(80);
    }
    y += px(8);

    // ---- equipped snake ----
    final sk = game.skin;
    final er = Rect.fromLTWH(x, y, w, px(132));
    nCard(c, er, color: N.low);
    nIcon(c, Icons.auto_awesome, Offset(er.left + px(26), er.top + px(26)), 20, N.cyan);
    nText(c, 'EQUIPPED COSMIC SNAKE', nMono(10, c: N.textSoft), Offset(er.left + px(40), er.top + px(26)), middle: true);
    final change = nChip(c, Offset(er.right - px(16), er.top + px(14)), 'CHANGE SKIN', bg: N.highest, fg: N.primary, h: 24, padX: 10, align: Align.right);
    tap(change.inflate(px(6)), game.showShop);
    final av = Rect.fromLTWH(er.left + px(16), er.top + px(52), px(64), px(64));
    nGlow(c, rr(av, 12), sk.trail, spread: 8, alpha: 0.35);
    nFill(c, av, N.lowest, radius: 12);
    c.save();
    c.clipRRect(rr(av, 12));
    SnakeArt.preview(c, game, sk, Offset(av.left + px(8), av.center.dy), n: 5, step: px(10), t: now, amp: px(4), tailR: px(3.5), headR: px(10));
    c.restore();
    nText(c, sk.name, nHead(22, w: 600), Offset(av.right + px(16), av.top + px(4)), maxW: px(170));
    nText(c, NeonShop.tierOf(sk), nMono(10, c: N.pinkFixed),
        Offset(1080 - x - px(16), av.top + px(10)), align: Align.right);
    nText(c, 'Its trail colour paints your mosaics and ignition confetti.', nBody(13, c: N.textSoft), Offset(av.right + px(16), av.top + px(34)),
        maxW: w - px(110));
    y = er.bottom + px(16);

    // ---- quick switches ----
    final tw2 = (w - px(8)) / 2;
    final sw = <(IconData, Color, String, String, bool, void Function())>[
      (Icons.vibration, N.cyan, 'Haptics', 'Mechanical snap', p.haptics, () => p.haptics = !p.haptics),
      (Icons.graphic_eq, N.goldDeep, 'Lo-Fi Synth', 'Ambient music', p.music, () => p.setMusicOn(!p.music)),
    ];
    for (var i = 0; i < 2; i++) {
      final (icon, col, name, sub, on, flip) = sw[i];
      final r = Rect.fromLTWH(x + i * (tw2 + px(8)), y, tw2, px(56));
      nCard(c, r, color: N.container);
      nIcon(c, icon, Offset(r.left + px(22), r.center.dy), 20, col);
      nText(c, name, nMono(12, w: 500), Offset(r.left + px(38), r.top + px(12)));
      nText(c, sub, nBody(11, c: N.textSoft), Offset(r.left + px(38), r.top + px(30)), maxW: tw2 - px(90));
      nToggle(c, Rect.fromLTWH(r.right - px(44), r.center.dy - px(8), px(32), px(16)), on);
      tap(r, () {
        flip();
        game.applySettings();
        game.saveProgress();
        game.switchFeedback(!on);
      });
    }
    y += px(56) + px(24);
    return y;
  }

  // ===== the seasonal event (it had its own badge in the calm design) =====
  GameEvent? get _event => activeEvent(game.today());

  void _playEvent() {
    final p = game.progress;
    if (!p.dailyOpen) return toast('Events open after 10 levels');
    final day = game.today(), e = activeEvent(day);
    if (e == null) return;
    final season = e.seasonOf(day);
    var next = 0;
    for (var i = 0; i < kEventLevels; i++) {
      if (!p.eventBest.containsKey(eventKey(e, season, i))) {
        next = i;
        break;
      }
    }
    game.startEvent(next, day: day);
  }

  LevelDef? _levelOrNull(int i) {
    try {
      if (i >= kLevelCount && !game.table.isEndlessCached(i ~/ kLevelsPerChapter)) return null; // made on the background isolate
      return game.table.level(i);
    } catch (_) {
      return null;
    }
  }
}
