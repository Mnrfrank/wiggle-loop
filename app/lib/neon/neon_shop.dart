// ===== S-1: SHOP & ARMORY (beta) — the mock-up "Shop & Armory" (no gems) =====
// The owner: the neon look and layout, no gem currency. So: the featured
// supporter skin, filter chips, the armory roster of snake skins (earned with
// stars, won in seasonal events, or bought as before), the help items the
// store already sells (10 hints, Remove Ads, restore) and the daily puzzle's
// countdown. Every price is the store's own.
import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/material.dart' show Icons, IconData;
import 'package:flutter/services.dart' show HapticFeedback;

import '../meta/events.dart';
import '../meta/monetization_config.dart' show Sku;
import '../meta/skins.dart';
import '../ui/snake_art.dart';
import 'neon_kit.dart';
import 'neon_screen.dart';

class NeonShop extends NeonScreen {
  @override
  String get id => 'skins';
  @override
  String get tab => 'shop';
  @override
  String? get title => 'Shop & Armory';

  int _filter = 0; // all / earned / seasonal / supporter
  static const _filters = ['ALL SKINS', 'EARNED', 'SEASONAL', 'SUPPORTER'];
  final Map<String, String> _note = {};

  @override
  Future<void> onLoad() async {
    await super.onLoad();
    game.iap.refresh(); // prices (and the store) after an offline start
  }

  static String tierOf(Skin s) => s.premium
      ? 'SUPPORTER'
      : s.event != null
          ? 'SEASONAL'
          : s.stars >= 400
              ? 'LEGENDARY'
              : s.stars >= 180
                  ? 'EPIC'
                  : s.stars > 0
                      ? 'RARE'
                      : 'COMMON';

  static Color tierColour(Skin s) => switch (tierOf(s)) {
        'SUPPORTER' => N.pink,
        'SEASONAL' => N.goldDim,
        'LEGENDARY' => N.textSoft,
        'EPIC' => N.goldDim,
        'RARE' => N.cyan,
        _ => N.textSoft,
      };

  void _equip(Skin s) {
    final p = game.progress;
    if (p.owns(s)) {
      if (p.canClaim(s)) p.claim(s);
      p.skin = s.id;
      game.haptic(HapticFeedback.mediumImpact);
      game.saveProgress();
      toast('${s.name} equipped: its trail paints your mosaics');
    } else if (s.event != null) {
      toast('Finish the ${eventById(s.event!).name} event to win ${s.name}');
    } else if (s.premium) {
      game.iap.purchase(s.sku!, () {
        p.skin = s.id;
        game.saveProgress();
      }, onError: toast);
    } else {
      toast('Collect ${s.stars - p.totalStars} more stars to unlock ${s.name}');
    }
  }

  @override
  double paintBody(Canvas c) {
    final p = game.progress;
    final x = px(16), w = 1080 - px(32);
    var y = 0.0;

    // ---- the bar under the header ----
    final sb = Rect.fromLTWH(x, y, w, px(44));
    nCard(c, sb, color: N.low);
    final st = nChip(c, Offset(sb.left + px(12), sb.center.dy - px(12)), '${p.totalStars}', icon: Icons.star, bg: N.container, fg: N.goldDeep, style: nMono(12, w: 700, c: N.gold), h: 24, padX: 10);
    nChip(c, Offset(st.right + px(8), sb.center.dy - px(12)), '${p.hints}', icon: Icons.lightbulb_outline, bg: N.container, fg: N.cyan, style: nMono(12, w: 700, c: N.cyan), h: 24, padX: 10);
    final now = DateTime.now();
    final left = DateTime(now.year, now.month, now.day + 1).difference(now);
    c.save();
    c.translate(sb.right - px(150), sb.center.dy);
    c.rotate(this.now * 1.2);
    nIcon(c, Icons.refresh, Offset.zero, 15, N.textSoft);
    c.restore();
    nText(c, 'NEW DAILY IN ${left.inHours}H ${left.inMinutes % 60}M', nMono(10, c: N.textSoft), Offset(sb.right - px(12), sb.center.dy), align: Align.right, middle: true);
    y = sb.bottom + px(16);

    // ---- filter chips ----
    var fx = x;
    for (var i = 0; i < _filters.length; i++) {
      final on = i == _filter;
      final r = nChip(c, Offset(fx, y), _filters[i], bg: on ? N.cyan : N.high, fg: on ? const Color(0xFF006C5C) : N.textSoft,
          style: nMono(12, w: on ? 700 : 500, c: on ? const Color(0xFF006C5C) : N.textSoft), h: 30, padX: 14, glow: on);
      tap(r.inflate(px(4)), () => _filter = i);
      fx = r.right + px(6);
    }
    y += px(30) + px(20);

    // ---- featured supporter skin ----
    final premium = kSkins.where((s) => s.premium).toList();
    final feat = premium.firstWhere((s) => !p.owns(s), orElse: () => premium.last);
    final fc = Rect.fromLTWH(x, y, w, px(362));
    nCard(c, fc, color: N.high, shadow: 1, blobs: [(const Offset(350, 0), 96, const Color(0x3300F5D4)), (const Offset(0, 330), 88, const Color(0x33E20476))]);
    final tx = fc.left + px(16);
    final t1 = nChip(c, Offset(tx, fc.top + px(16)), 'SUPPORTER', bg: N.magenta, fg: const Color(0xFFFFFBFF), style: nMono(10, w: 700, c: const Color(0xFFFFFBFF)), h: 20, padX: 8, glow: true);
    nChip(c, Offset(t1.right + px(6), fc.top + px(16)), 'FEATURED', bg: N.highest, fg: N.cyan, h: 20, padX: 8);
    final tpw = nText(c, 'TRAIL PREVIEW', nMono(10, c: N.goldDim), Offset(fc.right - px(16), fc.top + px(26)), align: Align.right, middle: true).width;
    nIcon(c, Icons.auto_awesome, Offset(fc.right - px(28) - tpw, fc.top + px(26)), 16, N.goldDim);
    final pv = Rect.fromLTWH(tx, fc.top + px(52), w - px(32), px(176));
    nFill(c, pv, N.lowest, radius: 8);
    c.save();
    c.clipRRect(rr(pv, 8));
    // a guide rail and the skin's trail running along it
    final rail = Path()..moveTo(pv.left + px(20), pv.center.dy);
    for (var k = 0; k <= 40; k++) {
      final xx = pv.left + px(20) + (pv.width - px(40)) * k / 40;
      rail.lineTo(xx, pv.center.dy - px(34) * math.sin(k / 40 * math.pi * 2 + 0.6));
    }
    c.drawPath(rail, Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 8 * u
      ..strokeCap = StrokeCap.round
      ..color = const Color(0x14FFFFFF));
    c.drawPath(rail, Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4 * u
      ..strokeCap = StrokeCap.round
      ..shader = Gradient.linear(pv.centerLeft, pv.centerRight, [N.cyan, feat.trail, N.goldDeep], const [0, 0.5, 1]));
    SnakeArt.preview(c, game, feat, Offset(pv.left + px(120), pv.center.dy + px(10)), n: 8, step: px(16), t: this.now, amp: px(10), tailR: px(5), headR: px(15));
    c.restore();
    nChip(c, Offset(pv.left + px(8), pv.bottom - px(28)), 'Its trail paints your mosaics', icon: Icons.auto_awesome, bg: N.highest.withValues(alpha: 0.9), fg: N.cyan, style: nMono(10, c: N.text), h: 20, padX: 6);
    nText(c, feat.name, nHead(22, w: 600), Offset(tx, pv.bottom + px(12)));
    nText(c, 'A supporter skin: thank you for keeping the game ad-light and growing.', nBody(13, c: N.textSoft), Offset(tx, pv.bottom + px(42)), maxW: w - px(32));
    final look = Rect.fromLTWH(tx, fc.bottom - px(56), px(124), px(40));
    nFill(c, look, pressed(look) ? N.bright : N.container, radius: 8);
    nIcon(c, Icons.visibility_outlined, Offset(look.left + px(22), look.center.dy), 18, N.text);
    nText(c, 'BOARD LOOK', nMono(12, w: 500), Offset(look.left + px(36), look.center.dy), middle: true);
    tap(look, game.showBoardStyle);
    final buy = Rect.fromLTWH(look.right + px(8), look.top, fc.right - px(16) - look.right - px(8), px(40));
    final owned = p.owns(feat);
    nAction(c, buy, owned ? (p.skin == feat.id ? 'EQUIPPED' : 'EQUIP') : game.iap.prices[feat.sku] ?? 'BUY', icon: owned ? Icons.check : Icons.favorite_outline,
        pressed: pressed(buy), fg: const Color(0xFF006C5C), style: nMono(14, w: 700, c: const Color(0xFF006C5C)));
    tap(buy, () => _equip(feat));
    y = fc.bottom + px(24);

    // ---- the roster ----
    final shown = kSkins.where((s) => switch (_filter) {
          1 => !s.premium && s.event == null,
          2 => s.event != null,
          3 => s.premium,
          _ => true,
        }).toList();
    nIcon(c, Icons.palette_outlined, Offset(x + px(10), y + px(14)), 20, N.cyan);
    nText(c, 'Armory Roster', nHead(22, w: 600), Offset(x + px(26), y));
    nText(c, '${kSkins.where(p.owns).length} / ${kSkins.length} OWNED', nMono(10, w: 500, c: N.textSoft), Offset(1080 - x, y + px(8)), align: Align.right);
    y += px(40);
    final cw = (w - px(8)) / 2;
    for (var i = 0; i < shown.length; i++) {
      final s = shown[i];
      final r = Rect.fromLTWH(x + (i % 2) * (cw + px(8)), y + (i ~/ 2) * px(196), cw, px(188));
      final own = p.owns(s), worn = p.skin == s.id;
      nCard(c, r, color: N.container);
      final pv2 = Rect.fromLTWH(r.left + px(8), r.top + px(8), cw - px(16), px(96));
      nFill(c, pv2, N.low, radius: 8);
      c.save();
      c.clipRRect(rr(pv2, 8));
      SnakeArt.preview(c, game, s, Offset(pv2.left + px(22), pv2.center.dy), n: 7, step: px(14), t: this.now + i, amp: px(7), tailR: px(4), headR: px(12),
          opacity: own ? 1 : 0.45);
      if (!own) {
        c.drawRect(pv2, Paint()..color = N.lowest.withValues(alpha: 0.45));
        nIcon(c, Icons.lock, pv2.center, 28, N.textSoft);
      }
      c.restore();
      nChip(c, Offset(pv2.left + px(6), pv2.bottom - px(22)), tierOf(s), bg: N.lowest.withValues(alpha: 0.8), fg: tierColour(s), h: 16, padX: 4);
      if (worn) nChip(c, Offset(pv2.right - px(6), pv2.top + px(6)), 'ACTIVE', icon: Icons.check, bg: N.cyan.withValues(alpha: 0.2), fg: N.cyan, h: 18, padX: 5, align: Align.right);
      nText(c, s.name, nBody(15, w: 600), Offset(r.left + px(8), pv2.bottom + px(6)), maxW: cw - px(16));
      final sub = s.premium
          ? 'Supporter skin'
          : s.event != null
              ? '${eventById(s.event!).name} event'
              : s.stars == 0
                  ? 'Your first snake'
                  : own
                      ? 'Earned with ${s.stars} stars'
                      : '${p.totalStars} / ${s.stars} stars';
      nText(c, sub, nMono(10, c: N.textSoft), Offset(r.left + px(8), pv2.bottom + px(26)), maxW: cw - px(16));
      final btn = Rect.fromLTWH(r.left + px(8), r.bottom - px(36), cw - px(16), px(28));
      final label = worn
          ? 'EQUIPPED'
          : own
              ? 'EQUIP'
              : s.premium
                  ? game.iap.prices[s.sku] ?? 'BUY'
                  : s.event != null
                      ? 'IN EVENT'
                      : '${s.stars} STARS';
      final live = !worn && (own || s.premium);
      if (live) {
        nAction(c, btn, label, pressed: pressed(btn), radius: 8, glow: false, style: nMono(10, w: 700, c: const Color(0xFF006C5C)));
      } else {
        nFill(c, btn, worn ? N.highest : N.high, radius: 8);
        nText(c, label, nMono(10, w: 700, c: N.textSoft), btn.center, align: Align.center, middle: true);
      }
      tap(r, () => _equip(s));
    }
    y += ((shown.length + 1) ~/ 2) * px(196) + px(16);

    // ---- help & extras (the store's own items) ----
    nIcon(c, Icons.bolt, Offset(x + px(10), y + px(14)), 20, N.pink);
    nText(c, 'Help & Extras', nHead(22, w: 600), Offset(x + px(26), y));
    nText(c, 'STORE ITEMS', nMono(10, c: N.textSoft), Offset(1080 - x, y + px(8)), align: Align.right);
    y += px(40);
    final rows = <(String, IconData, Color, String, String, int, String, void Function())>[
      ('hints', Icons.lightbulb_outline, N.cyan, '10 Hints', _note['hints'] ?? 'You have ${p.hints}', math.min(5, (p.hints / 2).ceil()), game.iap.prices[Sku.hints10] ?? 'BUY',
          () => _buy('hints', Sku.hints10)),
      ('ads', Icons.block, N.goldDim, 'Remove Ads', _note['ads'] ?? (p.adsRemoved ? 'Thank you: no ad breaks' : 'No ad breaks between levels'), p.adsRemoved ? 5 : 0,
          p.adsRemoved ? 'OWNED' : game.iap.prices[Sku.removeAds] ?? 'BUY', () => p.adsRemoved ? null : _buy('ads', Sku.removeAds)),
      ('restore', Icons.restore, N.pink, 'Restore Purchases', _note['restore'] ?? 'After reinstalling or on a new phone', -1, 'RESTORE', () {
        _note['restore'] = 'Restoring…';
        game.iap.restore(onStatus: (m) => _note['restore'] = m);
      }),
    ];
    for (final (_, icon, col, name, sub, dots, price, go) in rows) {
      final r = Rect.fromLTWH(x, y, w, px(60));
      nCard(c, r, color: N.container);
      final ib = Rect.fromLTWH(r.left + px(8), r.top + px(10), px(40), px(40));
      nFill(c, ib, N.high, radius: 8);
      nIcon(c, icon, ib.center, 24, col);
      nText(c, name, nBody(15, w: 600), Offset(ib.right + px(8), r.top + px(10)), maxW: w - px(170));
      if (dots >= 0) {
        nLevelDots(c, Offset(ib.right + px(8), r.top + px(36)), dots, 5, col);
        nText(c, sub, nMono(10, c: N.textSoft), Offset(ib.right + px(72), r.top + px(33)), maxW: w - px(240));
      } else {
        nText(c, sub, nMono(10, c: N.textSoft), Offset(ib.right + px(8), r.top + px(33)), maxW: w - px(170));
      }
      final pb = Rect.fromLTWH(r.right - px(92), r.center.dy - px(15), px(80), px(30));
      nFill(c, pb, pressed(pb) ? N.bright : N.high, radius: 8);
      nText(c, price, nMono(12, w: 700, c: N.cyan), pb.center, align: Align.center, middle: true, maxW: px(72));
      tap(r, go);
      y += px(68);
    }
    y += px(12);

    // ---- the daily puzzle's countdown (the mock's chest, with no chest) ----
    final dc = Rect.fromLTWH(x, y, w, px(128));
    nCard(c, dc, color: N.high, blobs: [(const Offset(320, 64), 60, const Color(0x1AFFD576))]);
    nIcon(c, Icons.lock_clock, Offset(dc.left + px(26), dc.top + px(24)), 18, N.goldDim);
    nText(c, 'DAILY CONSTELLATION', nMono(10, w: 700, c: N.goldDim, ls: 0.12), Offset(dc.left + px(40), dc.top + px(24)), middle: true);
    nText(c, 'Daily Picture Hunt', nHead(22, w: 600), Offset(dc.left + px(16), dc.top + px(38)));
    nText(c, 'One puzzle a day: +1 hint for a clear, +3 every 7th day of your streak.', nBody(13, c: N.textSoft), Offset(dc.left + px(16), dc.top + px(68)),
        maxW: w * 0.62);
    nIcon(c, Icons.schedule, Offset(dc.left + px(24), dc.bottom - px(18)), 16, N.cyan);
    nText(c, '${left.inHours.toString().padLeft(2, '0')}:${(left.inMinutes % 60).toString().padLeft(2, '0')}:${(left.inSeconds % 60).toString().padLeft(2, '0')}',
        nMono(12, w: 500, c: N.primary), Offset(dc.left + px(36), dc.bottom - px(18)), middle: true);
    final art = Offset(dc.right - px(56), dc.center.dy);
    c.drawCircle(art, px(40), Paint()..shader = Gradient.radial(art, px(40), [const Color(0x1AFFD576), const Color(0x00FFD576)]));
    nIcon(c, Icons.view_comfy_outlined, art, 44, N.goldDeep);
    tap(dc, () => p.dailyOpen ? game.startDaily() : toast('The daily puzzle opens after 10 levels'));
    y = dc.bottom + px(24);
    return y;
  }

  void _buy(String row, String sku) {
    _note.remove(row);
    game.iap.purchase(sku, () => _note.remove(row), onError: (m) => _note[row] = m);
  }
}
