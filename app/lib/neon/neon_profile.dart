// ===== S-1: PLAYER PROFILE (beta) — the mock-up "Player Profile" =====
// The player's snake in a holographic frame with their level and rank (local
// XP, no servers), the mosaic strip, career records, emblems, and the touch +
// sound settings (haptic strength, volumes, celebrations, effects); ALL
// SETTINGS opens the full settings page, and the old calm design is one tap away.
import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/material.dart' show Icons, IconData;

import '../levels/chapters.dart';
import '../meta/medals.dart';
import '../meta/neon_save.dart';
import '../ui/kit.dart' show drawPainting;
import '../ui/snake_art.dart';
import 'neon_kit.dart';
import 'neon_screen.dart';

/// An emblem: name, what earns it, icon, colour, and whether it is earned.
typedef Emblem = (String, String, IconData, Color, bool);

class NeonProfile extends NeonScreen {
  @override
  String get id => 'profile';
  @override
  String get tab => '';
  @override
  String? get title => 'Player Profile';
  @override
  bool get backKey => true;
  @override
  bool get tabs => false;

  List<Emblem> emblems() {
    final p = game.progress;
    final tri = p.best.values.where((s) => s == 3).length;
    final golds = p.medal.values.where((m) => m >= Medal.gold.index).length;
    final fastest = p.bestMs.values.fold<int>(1 << 30, math.min);
    return [
      ('Key Master', 'Paint chapter 4: keys + gates', Icons.vpn_key, N.cyan, p.chapterDone(3) == kLevelsPerChapter),
      ('Quantum Leaper', 'Paint chapter 7: portals', Icons.cyclone, N.pink, p.chapterDone(6) == kLevelsPerChapter),
      ('Light Speed', 'A clear under 10 s', Icons.speed, N.goldDeep, fastest < 10000),
      ('Starlight Eye', '100 tri-star runs', Icons.auto_awesome, N.cyanFixed, tri >= 100),
      ('First Loop', 'Escape your first level', Icons.all_inclusive, N.cyan, p.best.isNotEmpty),
      ('Mosaic Maker', 'Paint a whole chapter', Icons.brush, N.pink, p.chapterDone(0) == kLevelsPerChapter),
      ('Gold Rush', '10 gold medals', Icons.military_tech, N.goldDeep, golds >= 10),
      ('Daily Devotee', 'A 7-day daily streak', Icons.local_fire_department, N.goldDeep, p.daily.bestStreak >= 7),
      ('Zen Master', '20 levels finished in Zen', Icons.self_improvement, N.pink, p.zenPlayed.length >= 20),
      ('Boss Slayer', 'Beat a boss race', Icons.workspace_premium, N.goldDeep, p.trophies.isNotEmpty),
      ('Combo King', 'A ×8 trail combo', Icons.electric_bolt, N.cyanFixed, p.neon.bestCombo >= 40),
      ('Completionist', 'Escape all 500 designed levels', Icons.hotel_class, N.goldDeep, [for (var i = 0; i < kLevelCount; i++) i].every(p.isDone)),
    ];
  }

  @override
  double paintBody(Canvas c) {
    final p = game.progress;
    final x = px(16), w = 1080 - px(32);
    var y = 0.0;
    _sliders.clear();
    final (lv, into, need) = levelOf(p.neon.xp);

    // ---- hero ----
    final hero = Rect.fromLTWH(x, y, w, px(188));
    nCard(c, hero, color: N.container, shadow: 1, blobs: [(const Offset(340, 0), 88, const Color(0x1A00F5D4)), (const Offset(0, 188), 72, const Color(0x1AE20476))]);
    final av = Rect.fromLTWH(hero.left + px(16), hero.top + px(16), px(80), px(80));
    nGlow(c, rr(av, 12), N.cyan, spread: 10, alpha: 0.35);
    nFill(c, av, N.high, radius: 12);
    nFill(c, av.deflate(px(2)), N.lowest, radius: 10);
    SnakeArt.head(c, game, av.center.translate(0, px(4)), px(26), -math.pi / 2 + 0.2 * math.sin(now * 1.5), game.skin.head);
    nChip(c, Offset(av.right + px(6), av.bottom - px(14)), '$lv', icon: Icons.bolt, bg: N.magenta, fg: const Color(0xFFFFFBFF),
        style: nMono(10, w: 700, c: const Color(0xFFFFFBFF)), h: 20, padX: 6, align: Align.right, glow: true);
    final tx = av.right + px(16);
    final tag = nChip(c, Offset(tx, av.top + px(2)), 'LEVEL $lv', bg: N.primary.withValues(alpha: 0.1), fg: N.cyanDim, h: 20, padX: 16);
    nDot(c, Offset(tag.left + px(8), tag.center.dy), 6, N.cyanFixed, pulse: 0.4 * math.sin(now * 3).abs());
    nChip(c, Offset(tag.right + px(6), av.top + px(2)), '${p.best.length} ESCAPES', bg: N.bright.withValues(alpha: 0.6), fg: N.textSoft, h: 20, padX: 6);
    nText(c, rankTitle(lv), nHead(22, w: 600), Offset(tx, av.top + px(28)), maxW: hero.right - tx - px(16));
    nIcon(c, Icons.explore_outlined, Offset(tx + px(7), av.top + px(66)), 14, N.cyanFixed);
    nText(c, 'Wearing ${game.skin.name}', nMono(12, w: 500, c: N.cyanFixed), Offset(tx + px(18), av.top + px(66)), middle: true);
    final xb = Rect.fromLTWH(hero.left, hero.bottom - px(64), w, px(64));
    nFill(c, xb, N.lowest.withValues(alpha: 0.6), radius: 12);
    nIcon(c, Icons.stars, Offset(xb.left + px(22), xb.top + px(20)), 12, N.goldDim);
    nText(c, 'Rank $lv ${rankTitle(lv)}', nMono(10, c: N.textSoft), Offset(xb.left + px(32), xb.top + px(20)), middle: true);
    nText(c, '$into / $need XP', nMono(10, w: 700, c: N.cyanFixed), Offset(xb.right - px(16), xb.top + px(20)), align: Align.right, middle: true);
    nBar(c, Rect.fromLTWH(xb.left + px(16), xb.top + px(36), w - px(32), px(8)), into / need, [N.cyanDim, N.cyan, N.pink], glow: true);
    y = hero.bottom + px(16);

    // ---- mosaic strip ----
    final ms = Rect.fromLTWH(x, y, w, px(150));
    nCard(c, ms, color: N.low);
    nIcon(c, Icons.brush, Offset(ms.left + px(26), ms.top + px(24)), 18, N.pink);
    nText(c, 'MOSAIC GALLERY PROGRESS', nMono(12, w: 500), Offset(ms.left + px(40), ms.top + px(24)), middle: true);
    final painted = [for (var cc = 0; cc < kChapters.length; cc++) if (p.chapterDone(cc) == kLevelsPerChapter) cc].length;
    nText(c, '$painted / ${kChapters.length} Cleared', nMono(10, w: 700, c: N.pink), Offset(ms.right - px(16), ms.top + px(24)), align: Align.right, middle: true);
    final tw = (w - px(32) - px(24)) / 4;
    for (var i = 0; i < 4; i++) {
      final r = Rect.fromLTWH(ms.left + px(16) + i * (tw + px(8)), ms.top + px(44), tw, tw.clamp(0, px(90)));
      final open = p.chapterUnlocked(i);
      nFill(c, r, open ? N.container : N.high, radius: 8);
      final pts = game.table.chapterPainting(i);
      if (open && pts != null) {
        c.save();
        c.clipRRect(rr(r, 8));
        drawPainting(c, r.deflate(px(8)), pts, p.chapterDone(i) / kLevelsPerChapter, game.skin.trail, ghost: N.highest);
        c.restore();
        nChip(c, Offset(r.right - px(4), r.bottom - px(20)), '#${(i + 1).toString().padLeft(2, '0')}', bg: N.lowest.withValues(alpha: 0.9), fg: N.primary, h: 16, padX: 4, align: Align.right);
      } else {
        nIcon(c, Icons.lock, r.center.translate(0, -px(6)), 20, N.textSoft);
        nText(c, 'Ch.$i Lvl 25', nMono(9, c: N.textSoft), r.center.translate(0, px(14)), align: Align.center, middle: true);
      }
      tap(r, () => game.showGallery());
    }
    y = ms.bottom + px(16);

    // ---- career ----
    nText(c, 'CAREER TELEMETRY', nMono(12, w: 500, c: N.textSoft, ls: 0.1), Offset(x + px(4), y));
    nText(c, 'Saved on this phone', nMono(10, c: N.cyanDim), Offset(1080 - x - px(4), y + px(2)), align: Align.right);
    y += px(24);
    final tri = p.best.values.where((s) => s == 3).length;
    final fastest = p.bestMs.entries.fold<MapEntry<int, int>?>(null, (a, e) => a == null || e.value < a.value ? e : a);
    final cards = <(String, IconData, Color, String, String, Color, String?, double?)>[
      ('TOTAL SOLVED', Icons.route, N.cyan, '${p.best.length}', 'loops', N.text, null, p.best.length / kLevelCount),
      ('TRI-STARS', Icons.hotel_class, N.goldDeep, '$tri', '/ ${p.best.length}', N.gold, null, p.best.isEmpty ? 0 : tri / p.best.length),
      ('FASTEST CLEAR', Icons.timer_outlined, N.pink, fastest == null ? '—' : formatTime(fastest.value / 1000), '', N.pinkFixed,
          fastest == null ? 'No escape yet' : 'Ch.${fastest.key ~/ kLevelsPerChapter + 1} · Lvl ${fastest.key % kLevelsPerChapter + 1}', null),
      ('WIGGLE STREAK', Icons.electric_bolt, N.cyanFixed, '${p.neon.bestCombo}', 'tiles', N.cyanFixed, 'Longest unbroken chain', null),
    ];
    final cw = (w - px(8)) / 2;
    for (var i = 0; i < 4; i++) {
      final (label, icon, ic, big, small, bc, foot, bar) = cards[i];
      final r = Rect.fromLTWH(x + (i % 2) * (cw + px(8)), y + (i ~/ 2) * px(100), cw, px(92));
      nCard(c, r, color: N.container);
      nText(c, label, nMono(10, c: N.textSoft), Offset(r.left + px(10), r.top + px(10)));
      nIcon(c, icon, Offset(r.right - px(18), r.top + px(16)), 16, ic);
      final bw = nText(c, big, nHead(26, c: bc), Offset(r.left + px(10), r.top + px(28)), maxW: cw - px(60)).width;
      nText(c, small, nMono(10, c: N.textSoft), Offset(r.left + px(14) + bw, r.top + px(44)));
      if (bar != null) nBar(c, Rect.fromLTWH(r.left + px(10), r.bottom - px(14), cw - px(20), px(4)), bar, [ic], track: N.high);
      if (foot != null) nText(c, foot, nMono(10, c: N.textSoft), Offset(r.left + px(10), r.bottom - px(20)), maxW: cw - px(20));
    }
    y += px(200) + px(8);

    // ---- emblems ----
    final em = emblems();
    final got = em.where((e) => e.$5).toList(), notYet = em.where((e) => !e.$5).toList();
    nText(c, 'HOLOGRAPHIC EMBLEMS', nMono(12, w: 500, c: N.textSoft, ls: 0.1), Offset(x + px(4), y));
    nText(c, '${got.length} / ${em.length} Unlocked', nMono(10, w: 600, c: N.goldDeep), Offset(1080 - x - px(4), y + px(2)), align: Align.right);
    y += px(24);
    final show = [...got, ...notYet];
    for (var i = 0; i < show.length; i++) {
      final (name, how, icon, col, ok) = show[i];
      final r = Rect.fromLTWH(x + (i % 2) * (cw + px(8)), y + (i ~/ 2) * px(64), cw, px(56));
      nCard(c, r, color: N.low, shadow: 0.3);
      final ib = Rect.fromLTWH(r.left + px(8), r.top + px(8), px(40), px(40));
      if (ok) nGlow(c, rr(ib, 8), col, spread: 6, alpha: 0.4);
      nFill(c, ib, N.highest, radius: 8);
      nIcon(c, ok ? icon : Icons.lock_outline, ib.center, 20, ok ? col : N.outline);
      nText(c, name, nMono(12, w: 600, c: ok ? N.text : N.textSoft), Offset(ib.right + px(8), r.top + px(10)), maxW: cw - px(64));
      nText(c, how, nBody(11, c: N.textSoft), Offset(ib.right + px(8), r.top + px(30)), maxW: cw - px(64));
    }
    y += ((show.length + 1) ~/ 2) * px(64) + px(12);

    // ---- touch + sound ----
    final ts = Rect.fromLTWH(x, y, w, px(360));
    nCard(c, ts, color: N.container, shadow: 1);
    nIcon(c, Icons.tune, Offset(ts.left + px(26), ts.top + px(26)), 20, N.cyan);
    nText(c, 'Tactile & Acoustic Synth', nHead(17, w: 600), Offset(ts.left + px(40), ts.top + px(26)), middle: true);
    nChip(c, Offset(ts.right - px(16), ts.top + px(16)), 'BETA', bg: N.high, fg: N.textSoft, h: 20, padX: 8, align: Align.right);
    var yy = ts.top + px(56);
    const hl = ['Soft', 'Crisp', 'Heavy'];
    nIcon(c, Icons.vibration, Offset(ts.left + px(24), yy + px(8)), 16, N.cyanDim);
    nText(c, 'Haptic Pivot Snap', nMono(12, w: 500), Offset(ts.left + px(36), yy + px(8)), middle: true);
    nText(c, hl[p.neon.hapticLevel], nMono(12, w: 600, c: N.cyan), Offset(ts.right - px(16), yy + px(8)), align: Align.right, middle: true);
    yy += px(20);
    final seg = Rect.fromLTWH(ts.left + px(16), yy, w - px(32), px(34));
    nFill(c, seg, N.lowest, radius: 8);
    final sw = (seg.width - px(8)) / 3;
    for (var i = 0; i < 3; i++) {
      final r = Rect.fromLTWH(seg.left + px(4) + i * sw, seg.top + px(4), sw, px(26));
      final on = p.neon.hapticLevel == i;
      if (on) {
        nGlow(c, rr(r, 6), N.cyan, spread: 6, alpha: 0.4);
        nFill(c, r, N.cyan, radius: 6);
      }
      nText(c, hl[i], nMono(10, w: on ? 700 : 600, c: on ? const Color(0xFF006C5C) : N.textSoft), r.center, align: Align.center, middle: true);
      tap(r, () {
        p.neon.hapticLevel = i;
        game.saveProgress();
        game.switchFeedback(true);
      });
    }
    yy += px(48);
    for (final (label, icon, col, value, set) in [
      ('Music Volume', Icons.volume_up, N.pink, p.musicLevel, p.setMusicLevel),
      ('Effects & Resonances', Icons.surround_sound, N.cyanFixed, p.sfxLevel, p.setSfxLevel),
    ]) {
      nIcon(c, icon, Offset(ts.left + px(24), yy + px(8)), 16, col);
      nText(c, label, nMono(12, w: 500), Offset(ts.left + px(36), yy + px(8)), middle: true);
      nText(c, '${value * 25}%', nMono(10, c: col), Offset(ts.right - px(16), yy + px(8)), align: Align.right, middle: true);
      final track = Rect.fromLTWH(ts.left + px(16), yy + px(22), w - px(32), px(6));
      nBar(c, track, value / 4, [col], track: N.highest);
      c.drawCircle(Offset(track.left + track.width * value / 4, track.center.dy), px(8), Paint()..color = col);
      _sliders.add((track.shift(Offset(0, _bodyY)), set));
      yy += px(46);
    }
    for (final (label, sub, icon, col, on, flip) in [
      ('Celebrations', 'A little party on every tile crossed', Icons.album, N.goldDeep, p.celebrate, () => p.celebrate = !p.celebrate),
      ('Shake & Ignition Waves', 'Sparks, glows and the ignition wave', Icons.waves, N.cyan, !p.reduceFx, () => p.reduceFx = !p.reduceFx),
    ]) {
      final r = Rect.fromLTWH(ts.left + px(16), yy, w - px(32), px(50));
      nFill(c, r, N.low, radius: 8);
      c.drawCircle(Offset(r.left + px(24), r.center.dy), px(16), Paint()..color = N.high);
      nIcon(c, icon, Offset(r.left + px(24), r.center.dy), 18, col);
      nText(c, label, nMono(12, w: 500), Offset(r.left + px(48), r.top + px(9)), maxW: w - px(140));
      nText(c, sub, nBody(11, c: N.textSoft), Offset(r.left + px(48), r.top + px(27)), maxW: w - px(140));
      nToggle(c, Rect.fromLTWH(r.right - px(52), r.center.dy - px(12), px(44), px(24)), on,
          onColor: col == N.cyan ? N.cyan : N.magenta, knobOn: col == N.cyan ? N.surface : const Color(0xFFFFFBFF));
      tap(r, () {
        flip();
        game.applySettings();
        game.saveProgress();
        game.switchFeedback(!on);
      });
      yy += px(56);
    }
    y = ts.bottom + px(16);

    // ---- all settings + the old design ----
    final all = Rect.fromLTWH(x, y, w, px(52));
    nAction(c, all, 'ALL SETTINGS', icon: Icons.settings_outlined, pressed: pressed(all), fg: const Color(0xFF006C5C), style: nMono(14, w: 700, c: const Color(0xFF006C5C)));
    tap(all, game.showSettings);
    y += px(64);
    final classic = nText(c, 'Switch to the calm design', nMono(12, w: 600, c: N.textSoft), Offset(540, y), align: Align.center);
    tap(Rect.fromCenter(center: Offset(540, y + classic.height / 2), width: classic.width + px(40), height: px(40)), () {
      p.neon.neonUi = false;
      game.saveProgress();
      game.showHome();
    });
    return y + px(48);
  }

  final List<(Rect, void Function(int))> _sliders = [];
  double get _bodyY => body.top + px(8) - scroll.offset;

  @override
  bool consumeTap(Offset p) {
    for (final (r, set) in _sliders) {
      if (r.inflate(px(14)).contains(p)) {
        set(((p.dx - r.left) / r.width * 4).round().clamp(0, 4));
        game.applySettings();
        game.saveProgress();
        game.switchFeedback(true);
        return true;
      }
    }
    return false;
  }

  @override
  void goBack() => game.showHome();
}
