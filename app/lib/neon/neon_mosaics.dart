// ===== S-1: CHAPTERS & MOSAIC GALLERY (beta) — the mock-up "Mosaics" =====
// The archive stats, a sideways carousel of chapters (each its painting), the
// chosen chapter's 5×5 restoration (the painting shows through the levels
// already escaped; the rest are dark tiles with their number, the next one
// lit, the finale a gold BOSS tile), the up-next call-out and the level
// matrix (tap a level to play it), and two quick actions.
import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/material.dart' show Icons, IconData;

import '../levels/chapters.dart';
import '../levels/endless.dart' show chapterSpec;
import '../meta/pace.dart';
import '../meta/skins.dart';
import '../ui/kit.dart' show drawPainting;
import 'neon_kit.dart';
import 'neon_screen.dart';

class NeonMosaics extends NeonScreen {
  NeonMosaics({int? chapter}) : _sel = chapter;

  @override
  String get id => 'gallery';
  @override
  String get tab => 'mosaics';

  int? _sel;
  double _cx = 0, _cxVel = 0; // carousel scroll (design px)
  Rect _carousel = Rect.zero; // on screen
  Offset? _hDown;
  double _hStart = 0;
  bool _hDrag = false, _preview = false;

  int get _count => math.max(kChapters.length, game.progress.nextLevel ~/ kLevelsPerChapter + 1);
  int get sel => (_sel ?? game.progress.nextLevel ~/ kLevelsPerChapter).clamp(0, _count - 1);

  static const double _cardW = 176, _gap = 12;

  @override
  Future<void> onLoad() async {
    await super.onLoad();
    // the chosen chapter's card in view
    _cx = math.max(0, sel * px(_cardW + _gap) - px(16));
  }

  @override
  void update(double dt) {
    super.update(dt);
    if (!_hDrag) {
      _cx += _cxVel * dt;
      _cxVel *= math.pow(0.05, dt).toDouble();
      final max = math.max(0.0, _count * px(_cardW + _gap) + px(40) - 1080);
      _cx = _cx.clamp(0.0, max);
    }
  }

  @override
  void pointerDown(int pointer, Offset p, double ts) {
    _hDown = _carousel.contains(p) ? p : null;
    _hStart = _cx;
    _hDrag = false;
    super.pointerDown(pointer, p, ts);
  }

  @override
  bool horizontalDrag(Offset p) {
    final d = _hDown;
    if (d == null) return false;
    final dx = p.dx - d.dx;
    if (!_hDrag && dx.abs() > 30 && dx.abs() > (p.dy - d.dy).abs()) _hDrag = true;
    if (_hDrag) {
      final before = _cx;
      _cx = _hStart - dx;
      _cxVel = (_cx - before) * 30;
    }
    return _hDrag;
  }

  @override
  bool consumeTap(Offset p) {
    final was = _hDrag;
    _hDrag = false;
    _hDown = null;
    return was;
  }

  @override
  double paintBody(Canvas c) {
    final pr = game.progress;
    final x = px(16), w = 1080 - px(32);
    var y = 0.0;
    final s = sel, spec = chapterSpec(s), done = pr.chapterDone(s);

    // ---- archive stats ----
    final st = Rect.fromLTWH(x, y, w, px(186));
    nCard(c, st, color: N.high, blobs: [(const Offset(350, 8), 64, const Color(0x1A00F5D4)), (const Offset(8, 178), 64, const Color(0x26E20476))]);
    nIcon(c, Icons.auto_awesome, Offset(st.left + px(26), st.top + px(26)), 20, N.cyan);
    nText(c, 'CONSTELLATION ARCHIVE', nMono(10, c: N.cyanFixed), Offset(st.left + px(40), st.top + px(26)), middle: true);
    nChip(c, Offset(st.right - px(16), st.top + px(16)), '${kChapters.length} CHAPTERS TOTAL', bg: N.highest, fg: N.textSoft, h: 20, align: Align.right);
    final painted = [for (var cc = 0; cc < kChapters.length; cc++) if (pr.chapterDone(cc) == kLevelsPerChapter) cc].length;
    final boxes = <(IconData, Color, String, String, Color, String)>[
      (Icons.star, N.goldDeep, 'STARS', '${pr.totalStars}', N.gold, '/${kLevelCount * 3}'),
      (Icons.brush, N.pink, 'MOSAICS', '$painted', N.pink, '/${kChapters.length} Done'),
      (Icons.tune, N.cyan, 'RESTORED', '${(done * 100 / kLevelsPerChapter).round()}%', N.cyan, 'Ch. ${s + 1}'),
    ];
    final bw = (w - px(32) - px(16)) / 3;
    for (var i = 0; i < 3; i++) {
      final (icon, ic, label, big, bc, small) = boxes[i];
      final r = Rect.fromLTWH(st.left + px(16) + i * (bw + px(8)), st.top + px(52), bw, px(56));
      nFill(c, r, N.container, radius: 8);
      nIcon(c, icon, Offset(r.left + px(12), r.top + px(14)), 14, ic);
      nText(c, label, nMono(10, c: N.textSoft), Offset(r.left + px(22), r.top + px(14)), middle: true);
      final ww = nText(c, big, nMono(14, w: 700, c: bc), Offset(r.left + px(6), r.top + px(26))).width;
      nText(c, small, nMono(10, c: N.outline), Offset(r.left + px(10) + ww, r.top + px(29)), maxW: bw - ww - px(14));
    }
    // the next star skin is the milestone
    final nextSkin = kSkins.where((k) => k.stars > pr.totalStars && k.event == null && !k.premium).firstOrNull;
    final goal = nextSkin?.stars ?? kLevelCount * 3;
    nText(c, nextSkin == null ? 'Every star skin unlocked' : 'Star milestone to the ${nextSkin.name} skin', nMono(10, c: N.textSoft),
        Offset(st.left + px(16), st.top + px(124)), maxW: w - px(140));
    nText(c, '${pr.totalStars} / $goal stars', nMono(10, w: 700, c: N.cyanFixed), Offset(st.right - px(16), st.top + px(124)), align: Align.right);
    nBar(c, Rect.fromLTWH(st.left + px(16), st.top + px(144), w - px(32), px(6)), pr.totalStars / goal, [N.cyan, N.magenta], track: N.lowest);
    y = st.bottom + px(16);

    // ---- chapter carousel ----
    nText(c, 'Select Chapter Tree', nHead(22, w: 600), Offset(x, y));
    nText(c, 'Scroll to Navigate', nMono(10, c: N.cyanFixed), Offset(1080 - x, y + px(8)), align: Align.right);
    y += px(36);
    final band = Rect.fromLTWH(0, y, 1080, px(176));
    _carousel = band.shift(Offset(0, _bodyDy));
    c.save();
    c.clipRect(band);
    for (var i = 0; i < _count; i++) {
      final active = i == s;
      final cw = active ? 192.0 : _cardW;
      final left = px(16) + i * px(_cardW + _gap) + (i > s ? px(16) : 0) - _cx;
      if (left > 1080 || left + px(cw) < 0) continue;
      final r = Rect.fromLTWH(left, y + px(8), px(cw), px(160));
      final open = pr.chapterUnlocked(i), dn = pr.chapterDone(i), sp = chapterSpec(i);
      nCard(c, r, color: active ? N.highest : open ? N.high : N.container, shadow: active ? 1 : 0.5);
      if (active) nGlow(c, rr(r, 12), N.cyan, spread: 8, alpha: 0.25);
      final img = Rect.fromLTWH(r.left + px(4), r.top + px(4), r.width - px(8), px(96));
      nFill(c, img, N.lowest, radius: 8);
      final pts = game.table.chapterPainting(i);
      if (open && pts != null) {
        c.save();
        c.clipRRect(rr(img, 8));
        drawPainting(c, img.deflate(px(14)), pts, dn / kLevelsPerChapter, game.skin.trail, ghost: N.highest);
        c.restore();
      } else {
        nIcon(c, Icons.lock, img.center, 32, N.outline);
      }
      if (dn == kLevelsPerChapter) {
        nChip(c, Offset(img.right - px(6), img.top + px(6)), '25/25', icon: Icons.verified, bg: N.lowest.withValues(alpha: 0.8), fg: N.goldDeep, style: nMono(10, c: N.gold), h: 18, padX: 5, align: Align.right);
      } else if (open && active) {
        nChip(c, Offset(img.left + px(6), img.bottom - px(24)), '${(dn * 100 / kLevelsPerChapter).round()}%', icon: Icons.pie_chart_outline, bg: N.lowest.withValues(alpha: 0.8), fg: N.cyan, style: nMono(10, c: N.cyanFixed), h: 18, padX: 5);
      }
      if (active) nChip(c, Offset(r.right + px(4), r.top - px(4)), 'ACTIVE', bg: N.cyan, fg: N.onCyan, h: 18, padX: 8, align: Align.right);
      final tx = r.left + px(8);
      nText(c, open ? 'CH ${(i + 1).toString().padLeft(2, '0')}${active && dn < kLevelsPerChapter ? ' • $dn/25 LEVELS' : ''}' : 'CH ${(i + 1).toString().padLeft(2, '0')} • LOCKED',
          nMono(10, c: active ? N.cyanDim : open ? N.textSoft : N.outline), Offset(tx, img.bottom + px(6)), maxW: r.width - px(16));
      nText(c, sp.painting, nBody(15, w: 700, c: active ? N.cyan : open ? N.primary : N.textSoft), Offset(tx, img.bottom + px(20)), maxW: r.width - px(16));
      final status = !open
          ? 'Unlocks at Level ${i * kLevelsPerChapter}'
          : dn == kLevelsPerChapter
              ? 'MASTERED'
              : '${pr.chapterStars(i)} / 75 Stars';
      nText(c, status, nMono(10, c: dn == kLevelsPerChapter ? N.pink : open ? N.gold : N.outline), Offset(tx, img.bottom + px(40)), maxW: r.width - px(16));
      if (!_hDrag) tap(r, () => _sel = i);
    }
    c.restore();
    y = band.bottom + px(16);

    // ---- restoration ----
    final mc = Rect.fromLTWH(x, y, w, px(486));
    nCard(c, mc, color: N.high, shadow: 1);
    final mx = mc.left + px(16);
    nText(c, 'CHAPTER ${(s + 1).toString().padLeft(2, '0')} RESTORATION', nMono(10, w: 700, c: N.magenta, ls: 0.15), Offset(mx, mc.top + px(16)));
    nText(c, spec.painting, nHead(26, c: N.primary), Offset(mx, mc.top + px(30)), maxW: px(200));
    final pv = nChip(c, Offset(mc.right - px(16), mc.top + px(20)), 'Preview (${(done * 100 / kLevelsPerChapter).round()}%)',
        icon: Icons.visibility_outlined, bg: N.highest, fg: N.cyanFixed, h: 30, padX: 10, align: Align.right);
    tap(pv.inflate(px(4)), () => _preview = !_preview);
    final grid = Rect.fromCenter(center: Offset(mc.center.dx, mc.top + px(76) + px(170)), width: px(326), height: px(326));
    nFill(c, grid, N.lowest, radius: 12);
    final pts = game.table.chapterPainting(s);
    final art = grid.deflate(px(8));
    if (pts != null) {
      c.save();
      c.clipRRect(rr(art, 8));
      c.drawRect(art, Paint()..color = const Color(0xFF14182E));
      drawPainting(c, art.deflate(px(18)), pts, 1, game.skin.trail, ghost: N.highest);
      c.restore();
    }
    final first = s * kLevelsPerChapter, next = pr.nextLevel;
    final cell = (art.width - px(4) * 4) / 5;
    for (var k = 0; k < kLevelsPerChapter; k++) {
      final i = first + k;
      final cr = Rect.fromLTWH(art.left + (k % 5) * (cell + px(4)), art.top + (k ~/ 5) * (cell + px(4)), cell, cell);
      if (pr.isDone(i) && !(_preview && false)) continue; // escaped: the painting shows through
      final boss = k == kLevelsPerChapter - 1;
      final veil = _preview ? 0.18 : (boss ? 0.92 : 0.9);
      nFill(c, cr, (boss ? N.high : N.lowest).withValues(alpha: veil), radius: 4);
      if (_preview) continue;
      if (boss) {
        nFill(c, cr, N.goldDeep.withValues(alpha: 0.1), radius: 4);
        nIcon(c, Icons.military_tech, cr.center.translate(0, -px(5)), 18, N.goldDeep);
        nText(c, 'BOSS', nMono(8, w: 700, c: N.gold), cr.center.translate(0, px(11)), align: Align.center, middle: true);
      } else if (i == next) {
        nIcon(c, Icons.lock_open, cr.center.translate(0, -px(5)), 16, N.cyan.withValues(alpha: 0.6 + 0.4 * math.sin(now * 4).abs()));
        nText(c, '${k + 1}', nMono(8, c: N.cyanFixed), cr.center.translate(0, px(11)), align: Align.center, middle: true);
      } else {
        nIcon(c, Icons.lock, cr.center.translate(0, -px(5)), 14, N.outline);
        nText(c, '${k + 1}', nMono(8, c: N.outline), cr.center.translate(0, px(11)), align: Align.center, middle: true);
      }
    }
    final fin = Rect.fromLTWH(mx, grid.bottom + px(12), w - px(32), px(56));
    nFill(c, fin, N.lowest, radius: 8);
    final fi = Rect.fromLTWH(fin.left + px(8), fin.top + px(8), px(40), px(40));
    nFill(c, fi, N.high, radius: 8);
    nIcon(c, Icons.flag_circle_outlined, fi.center, 24, N.goldDeep);
    final fw = nText(c, 'FINALE MILESTONE: LEVEL 25', nMono(10, w: 700, c: N.gold), Offset(fi.right + px(8), fin.top + px(12))).width;
    nChip(c, Offset(fi.right + px(14) + fw, fin.top + px(10)), '${spec.grid}x${spec.grid} Grid', bg: N.goldDeep, fg: const Color(0xFF795B00), style: nMono(9, w: 800, c: const Color(0xFF795B00)), h: 16, padX: 5);
    nText(c, 'A picture route traces the ${spec.painting} and finishes the painting', nBody(13, c: N.textSoft), Offset(fi.right + px(8), fin.top + px(30)), maxW: fin.width - px(64));
    y = mc.bottom + px(16);

    // ---- level matrix ----
    nIcon(c, Icons.grid_view, Offset(x + px(10), y + px(14)), 20, N.cyan);
    nText(c, 'Level Matrix Tree', nHead(22, w: 600), Offset(x + px(26), y));
    nText(c, 'Levels 01 - 25', nMono(10, c: N.textSoft), Offset(1080 - x, y + px(8)), align: Align.right);
    y += px(40);
    final inCh = next >= first && next < first + kLevelsPerChapter;
    if (inCh) {
      final up = Rect.fromLTWH(x, y, w, px(76));
      nCard(c, up, color: N.high);
      final nb = Rect.fromLTWH(up.left + px(12), up.top + px(14) - 3 * u * math.sin(now * 4).abs(), px(48), px(48));
      nGlow(c, rr(nb, 12), N.cyan, spread: 8, alpha: 0.5);
      nFill(c, nb, N.cyan, radius: 12);
      nText(c, '${next - first + 1}', nHead(22, c: N.onCyan), nb.center, align: Align.center, middle: true);
      final tx = nb.right + px(12);
      final uw = nText(c, 'UP NEXT', nMono(10, w: 700, c: N.cyanFixed, ls: 0.12), Offset(tx, up.top + px(12))).width;
      nDot(c, Offset(tx + uw + px(8), up.top + px(19)), 6, N.cyan);
      nText(c, '${spec.grid}x${spec.grid} Circuit', nMono(10, c: N.outline), Offset(tx + uw + px(16), up.top + px(12)));
      nText(c, '${spec.painting} · ${Pace.tier(next).label}', nBody(18, w: 700, c: N.primary), Offset(tx, up.top + px(28)), maxW: px(190));
      nText(c, 'Mechanics: ${_ideas(spec)}', nBody(13, c: N.textSoft), Offset(tx, up.top + px(52)), maxW: px(190));
      final play = Rect.fromLTWH(up.right - px(80), up.center.dy - px(20), px(66), px(40));
      nAction(c, play, 'PLAY', pressed: pressed(play), glow: false, radius: 8, style: nMono(12, w: 700, c: N.onCyan));
      tap(play.inflate(px(4)), () => game.startCampaign(next));
      y = up.bottom + px(12);
    }
    final mg = Rect.fromLTWH(x, y, w, w);
    nFill(c, mg, N.high, radius: 12);
    final mcell = (w - px(16) - px(8) * 4) / 5;
    for (var k = 0; k < kLevelsPerChapter; k++) {
      final i = first + k;
      final r = Rect.fromLTWH(mg.left + px(8) + (k % 5) * (mcell + px(8)), mg.top + px(8) + (k ~/ 5) * (mcell + px(8)), mcell, mcell);
      final open = pr.isUnlocked(i), cur = i == next, boss = k == kLevelsPerChapter - 1, stars = pr.starsOf(i);
      final num = (k + 1).toString().padLeft(2, '0');
      if (cur) {
        nGlow(c, rr(r, 8), N.cyan, spread: 10, alpha: 0.7);
        nFill(c, r, N.cyan, radius: 8);
        c.drawRRect(rr(r, 8), Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2 * u
          ..color = N.cyanFixed);
        nText(c, num, nMono(10, w: 700, c: N.onCyan), Offset(r.center.dx, r.top + px(10)), align: Align.center, middle: true);
        c.save();
        c.translate(r.center.dx, r.center.dy);
        c.rotate(now * 1.5);
        nIcon(c, Icons.motion_photos_on, Offset.zero, 16, N.onCyan);
        c.restore();
        nText(c, 'READY', nMono(8, w: 800, c: N.onCyan), Offset(r.center.dx, r.bottom - px(10)), align: Align.center, middle: true);
      } else if (boss) {
        nFill(c, r, N.high, radius: 8);
        nFill(c, r, N.goldDeep.withValues(alpha: 0.1), radius: 8);
        nText(c, '25', nMono(10, w: 700, c: N.gold), Offset(r.center.dx, r.top + px(10)), align: Align.center, middle: true);
        nIcon(c, Icons.workspace_premium, r.center, 18, N.goldDeep);
        nText(c, 'BOSS', nMono(8, w: 700, c: N.gold), Offset(r.center.dx, r.bottom - px(10)), align: Align.center, middle: true);
      } else if (!open) {
        nFill(c, r, N.lowest.withValues(alpha: 0.6), radius: 8);
        nText(c, num, nMono(10, c: N.outline), Offset(r.center.dx, r.center.dy - px(9)), align: Align.center, middle: true);
        nIcon(c, Icons.lock, r.center.translate(0, px(7)), 14, N.outline);
      } else {
        final check = (k + 1) % 5 == 0;
        nFill(c, r, pressed(r) ? N.high : N.container, radius: 8);
        nText(c, num, nMono(10, w: check ? 700 : 600, c: check ? N.gold : N.outline), Offset(r.center.dx, r.top + px(10)), align: Align.center, middle: true);
        nIcon(c, check ? Icons.hub : _levelIcon(spec, k), r.center, 14, check ? N.goldDeep : N.cyan);
        for (var j = 0; j < 3; j++) {
          nStar(c, Offset(r.center.dx + (j - 1) * px(10), r.bottom - px(10)), 9, filled: j < stars, color: N.goldDeep);
        }
      }
      if (open || cur) tap(r, () => game.startCampaign(i));
    }
    y = mg.bottom + px(16);

    // ---- quick actions ----
    final half = (w - px(8)) / 2;
    final qa = <(IconData, Color, String, String, void Function())>[
      (Icons.self_improvement, N.pink, 'Zen Practice', 'No Timers', game.showZen),
      (Icons.view_comfy_outlined, N.cyan, 'Daily Hunt', pr.dailyOpen ? 'Today\'s puzzle' : 'After 10 levels', () => pr.dailyOpen ? game.startDaily() : toast('The daily puzzle opens after 10 levels')),
    ];
    for (var i = 0; i < 2; i++) {
      final (icon, col, name, sub, go) = qa[i];
      final r = Rect.fromLTWH(x + i * (half + px(8)), y, half, px(52));
      nCard(c, r, color: pressed(r) ? N.highest : N.high);
      final ib = Rect.fromLTWH(r.left + px(8), r.top + px(10), px(32), px(32));
      nFill(c, ib, N.lowest, radius: 8);
      nIcon(c, icon, ib.center, 18, col);
      nText(c, name, nMono(12, w: 700, c: i == 0 ? N.pink : N.primary), Offset(ib.right + px(8), r.top + px(10)), maxW: half - px(56));
      nText(c, sub, nMono(10, c: N.textSoft), Offset(ib.right + px(8), r.top + px(28)), maxW: half - px(56));
      tap(r, go);
    }
    y += px(52) + px(12);
    final tip = Rect.fromLTWH(x, y, w, px(40));
    nFill(c, tip, N.lowest, radius: 12);
    nIcon(c, Icons.psychology_outlined, Offset(tip.left + px(18), tip.center.dy), 18, N.goldDeep);
    nText(c, 'Every escape restores one tile of the painting', nBody(13, c: N.textSoft), Offset(tip.left + px(34), tip.center.dy), middle: true, maxW: w - px(70));
    nIcon(c, Icons.chevron_right, Offset(tip.right - px(16), tip.center.dy), 16, N.outline);
    y += px(40) + px(24);
    return y;
  }

  double get _bodyDy => body.top + px(8) - scroll.offset;

  static String _ideas(ChapterSpec s) => [
        if (s.portals) 'Portals',
        if (s.keys > 0) 'Keys + Gates',
        if (s.oneways > 0) 'One-ways',
        if (s.prelock > 0) 'Pre-locks',
        if (s.detours) 'Star detours',
      ].take(2).join(' + ').ifEmpty('Tees + shortcuts');

  static IconData _levelIcon(ChapterSpec s, int k) {
    final ideas = <IconData>[
      Icons.alt_route,
      if (s.portals) Icons.cyclone,
      if (s.keys > 0) Icons.vpn_key_outlined,
      if (s.oneways > 0) Icons.call_split,
    ];
    return ideas[k % ideas.length];
  }
}

extension on String {
  String ifEmpty(String other) => isEmpty ? other : this;
}
