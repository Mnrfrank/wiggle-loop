// ===== S-1: ZEN PRACTICE ROOM (beta) — the mock-up "Zen Practice Room" =====
// The sanctuary card (what is playing), the next Zen level drawn small,
// Awaken Snake (play it) and Randomize (another), the board size chips, the
// element switches (levels with switched-off ideas are left out of the draw)
// and the ambient loops. Zen itself is unchanged: no timer, never fails.
import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/material.dart' show Icons, IconData;

import '../meta/audio.dart' show GameAudio;
import '../meta/zen.dart';
import 'neon_draw.dart';
import 'neon_kit.dart';
import 'neon_screen.dart';

class NeonZen extends NeonScreen {
  @override
  String get id => 'zen';
  @override
  String get tab => 'zen';
  @override
  String? get title => 'Zen Practice Room';

  late int pick;

  @override
  Future<void> onLoad() async {
    await super.onLoad();
    pick = game.nextZen();
  }

  void _another() => pick = game.nextZen(not: pick);
  void _play() => game.startGame(pick, zen: true);

  static const _sizes = [(5, 'Gentle', 'Soft micro loops'), (6, 'Focus', 'Balanced harmony'), (7, 'Flow', 'Expansive currents'), (8, 'Master Mazes', 'Deep meditation')];
  static const _rules = <(String, IconData, Color, String, String)>[
    ('portals', Icons.cyclone, N.pink, 'Portals', 'Magenta loop'),
    ('tees', Icons.alt_route, N.cyan, 'T-Junctions', 'Triple splits'),
    ('keys', Icons.key, N.goldDim, 'Keys & Gates', 'Circuit locks'),
    ('oneways', Icons.call_split, N.goldDim, 'One-ways', 'Arrow tracks'),
  ];
  static const _tracks = <(IconData, String)>[
    (Icons.grass, 'Bright meadow chimes over a soft pulse'),
    (Icons.air, 'Warm drifting pads, a slow breeze'),
    (Icons.nightlight_outlined, 'Deep night drone and distant bells'),
    (Icons.spa_outlined, 'The calmest loop: almost silence'),
  ];

  @override
  double paintBody(Canvas c) {
    final p = game.progress;
    final x = px(16), w = 1080 - px(32);
    var y = 0.0;

    // ---- sanctuary card ----
    final sc = Rect.fromLTWH(x, y, w, px(96));
    nCard(c, sc, color: N.high);
    nDot(c, Offset(sc.left + px(20), sc.top + px(22)), 8, N.cyan, pulse: 0.5 * math.sin(now * 2.5).abs());
    nText(c, 'ZEN SANCTUARY', nMono(10, c: N.cyan), Offset(sc.left + px(30), sc.top + px(22)), middle: true);
    final name = GameAudio.trackNames[p.track.clamp(0, GameAudio.trackNames.length - 1)];
    final chip = nChip(c, Offset(sc.right - px(16), sc.top + px(28)), p.music ? '$name · ambient' : 'Music off',
        icon: Icons.album, bg: N.container, fg: N.pink, h: 28, padX: 10, align: Align.right);
    nText(c, 'Zero Pressure Flow', nHead(22, w: 600), Offset(sc.left + px(16), sc.top + px(32)), maxW: chip.left - sc.left - px(28));
    // a waveform that breathes with the music
    const cols = [N.cyan, N.cyan, N.cyan, N.cyan, N.pink, N.pink, N.cyan, N.goldDim, N.goldDim, N.cyan, N.cyan, N.pink];
    final bw = (w - px(32)) / cols.length;
    for (var i = 0; i < cols.length; i++) {
      final hgt = p.music ? px(4) + px(8) * (0.5 + 0.5 * math.sin(now * 3 + i * 1.7)) : px(3);
      final bx = sc.left + px(16) + i * bw + bw / 2 - px(2);
      nFill(c, Rect.fromLTWH(bx, sc.bottom - px(14) - hgt, px(4), hgt), cols[i].withValues(alpha: 0.8), radius: 2);
    }
    y = sc.bottom + px(16);

    // ---- the next Zen level ----
    final side = math.min(w, px(360));
    final board = Rect.fromLTWH(540 - side / 2, y, side, side);
    nCard(c, board, color: N.lowest, shadow: 1, blobs: [(const Offset(0, 0), 110, const Color(0x1A00F5D4)), (Offset(side / u, side / u), 110, const Color(0x1AE20476))]);
    final grid = Rect.fromLTWH(board.left + px(8), board.top + px(8), side - px(16), side - px(40));
    final def = game.table.zenPool(pick);
    final g = Rect.fromCenter(center: grid.center, width: grid.height, height: grid.height);
    drawMiniLevel(c, g, def, gap: 6, radius: 8, t: now);
    nIcon(c, Icons.touch_app, Offset(board.left + px(18), board.bottom - px(18)), 14, N.cyan);
    nText(c, 'Tap to play · ${def.grid}x${def.grid}', nMono(10, c: N.textSoft), Offset(board.left + px(30), board.bottom - px(18)), middle: true);
    nText(c, 'Never fails · no timer', nMono(10, c: N.goldDim), Offset(board.right - px(12), board.bottom - px(18)), align: Align.right, middle: true);
    tap(board, _play);
    y = board.bottom + px(16);

    // ---- actions ----
    final aw = Rect.fromLTWH(x, y, w, px(56));
    nAction(c, aw, 'AWAKEN SNAKE (FREE GLIDE)', icon: Icons.wb_twilight, pressed: pressed(aw), fg: const Color(0xFF006C5C), style: nHead(20, w: 700, c: const Color(0xFF006C5C)));
    tap(aw, _play);
    y += px(64);
    final rz = Rect.fromLTWH(x, y, w, px(44));
    nCard(c, rz, color: pressed(rz) ? N.high : N.container, radius: 8);
    final lw = nWidth('RANDOMIZE GARDEN MATRIX', nMono(12, w: 500, ls: 0.1)) + px(24);
    nIcon(c, Icons.casino, Offset(540 - lw / 2 + px(8), rz.center.dy), 18, N.cyanDim);
    nText(c, 'RANDOMIZE GARDEN MATRIX', nMono(12, w: 500, ls: 0.1), Offset(540 - lw / 2 + px(24), rz.center.dy), middle: true);
    tap(rz, _another);
    y = rz.bottom + px(20);

    // ---- grid scale ----
    _section(c, y, 'GRID MATRIX SCALE', 'Relaxed Geometry', N.cyan);
    y += px(22);
    final cw = (w - px(4)) / 2;
    for (var i = 0; i < _sizes.length; i++) {
      final (n, name, sub) = _sizes[i];
      final on = p.zenSize == n;
      final r = Rect.fromLTWH(x + (i % 2) * (cw + px(4)), y + (i ~/ 2) * px(60), cw, px(56));
      nFill(c, r, on ? N.highest : N.container, radius: 8);
      nText(c, '${n}x$n $name', nMono(12, w: 600, c: on ? N.cyan : N.text), Offset(r.left + px(12), r.top + px(12)), maxW: cw - px(40));
      if (on) nIcon(c, Icons.check_circle, Offset(r.right - px(16), r.top + px(19)), 14, N.cyan);
      nText(c, sub, nBody(13, c: on ? N.primary : N.textSoft), Offset(r.left + px(12), r.top + px(31)), maxW: cw - px(24));
      tap(r, () {
        p.zenSize = on ? 0 : n; // the chosen one again = any size
        game.saveProgress();
        game.switchFeedback(!on);
        if (p.zenSize != 0 && zenGrid(pick) != p.zenSize) _another();
      });
    }
    y += px(124) + px(16);

    // ---- elements ----
    _section(c, y, 'HARMONIC ELEMENTS', 'Custom Rules', N.pink);
    y += px(22);
    for (var i = 0; i < _rules.length; i++) {
      final (rid, icon, col, name, sub) = _rules[i];
      final on = p.neon.zenRule(rid);
      final r = Rect.fromLTWH(x + (i % 2) * (cw + px(4)), y + (i ~/ 2) * px(56), cw, px(52));
      nFill(c, r, N.container, radius: 8);
      nIcon(c, icon, Offset(r.left + px(18), r.center.dy), 20, col);
      nText(c, name, nMono(12, w: 500), Offset(r.left + px(34), r.top + px(10)), maxW: cw - px(84));
      nText(c, sub, nMono(10, c: N.textSoft), Offset(r.left + px(34), r.top + px(28)), maxW: cw - px(84));
      nToggle(c, Rect.fromLTWH(r.right - px(44), r.center.dy - px(10), px(36), px(20)), on,
          onColor: rid == 'portals' ? N.magenta : rid == 'keys' || rid == 'oneways' ? N.goldDeep : N.cyan,
          knobOn: rid == 'portals' ? const Color(0xFFFFFBFF) : rid == 'keys' || rid == 'oneways' ? const Color(0xFF795B00) : const Color(0xFF006C5C));
      tap(r, () {
        p.neon.zenRules[rid] = !on;
        game.saveProgress();
        game.switchFeedback(!on);
        if (!on == false && zenIdeas(pick).contains(rid)) _another();
      });
    }
    y += px(112) + px(16);

    // ---- ambient loops ----
    _section(c, y, 'AUDITORY DIMENSION', 'Ambient Loops', N.cyanDim);
    y += px(22);
    for (var i = 0; i < GameAudio.trackNames.length && i < _tracks.length; i++) {
      final (icon, blurb) = _tracks[i];
      final on = p.music && p.track == i;
      final r = Rect.fromLTWH(x, y, w, px(56));
      nFill(c, r, on ? N.high : N.container, radius: 8);
      final ib = Rect.fromLTWH(r.left + px(8), r.top + px(8), px(40), px(40));
      nFill(c, ib, N.lowest, radius: 8);
      nIcon(c, icon, ib.center, 20, on ? N.cyan : N.textSoft);
      nText(c, '${GameAudio.trackNames[i]} Loop', nMono(12, w: 600, c: on ? N.cyan : N.text), Offset(ib.right + px(8), r.top + px(10)), maxW: w - px(120));
      nText(c, blurb, nBody(13, c: N.textSoft), Offset(ib.right + px(8), r.top + px(28)), maxW: w - px(120));
      if (on) {
        for (var b = 0; b < 3; b++) {
          final hgt = px(8) + px(10) * (0.5 + 0.5 * math.sin(now * 4 + b * 2));
          nFill(c, Rect.fromLTWH(r.right - px(34) + b * px(8), r.center.dy - hgt / 2, px(4), hgt), N.cyan, radius: 2);
        }
      } else {
        nIcon(c, Icons.play_arrow, Offset(r.right - px(22), r.center.dy), 18, N.outline);
      }
      tap(r, () {
        p.track = i;
        p.setMusicOn(true);
        game.applySettings();
        game.saveProgress();
        game.switchFeedback(true);
      });
      y += px(60);
    }
    return y + px(16);
  }

  void _section(Canvas c, double y, String a, String b, Color bc) {
    nText(c, a, nMono(10, c: N.textSoft, ls: 0.1), Offset(px(16), y));
    nText(c, b, nMono(10, c: bc), Offset(1080 - px(16), y), align: Align.right);
  }
}
