// ===== S-1: NEON SCREEN SHELL (beta) =====
// Every page of the new design: a dark header (brand or title, the gem and
// star chips, the profile key), a scrolling body drawn in mock px, and the
// bottom tab bar (Play · Mosaics · Zen · Shop). Pages draw immediate-mode:
// each tappable area is registered with [tap] while it is painted, so what is
// drawn is exactly what can be tapped.
import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/material.dart' show Icons, IconData;

import '../ui/kit.dart';
import 'neon_kit.dart';

typedef Tap = void Function();

abstract class NeonScreen extends Screen {
  final Scroller scroll = Scroller();

  /// Which tab is lit ('play', 'mosaics', 'zen', 'shop'; '' = none).
  String get tab;

  /// The header: null = the WIGGLE LOOP brand, else an uppercase title.
  String? get title => null;

  /// A back arrow in the header (the profile page).
  bool get backKey => false;

  /// Whether this page shows the tab bar.
  bool get tabs => true;

  /// Drawn over everything (a page's own card, e.g. the pace picker).
  void paintOver(Canvas c) {}

  /// The body, drawn in design px from x 0..1080 and y 0 (scrolls); returns its height.
  double paintBody(Canvas c);

  // ---- layout ----------------------------------------------------------------
  double get headerH => px(64);
  double get navH => tabs ? px(80) : 0;
  late double _top, _bottom; // the body's window on screen
  Rect get body => Rect.fromLTRB(game.visibleDesign.left, _top, game.visibleDesign.right, _bottom);
  double now = 0;

  // ---- taps --------------------------------------------------------------------
  final List<(Rect, Tap)> _hits = [];
  double _dy = 0;
  bool _inBody = false;
  Offset? _down;
  int? _ptr;
  bool _fixedPress = false;

  /// Registers [r] (in the coordinates being painted) as tappable.
  void tap(Rect r, Tap f) {
    final s = _inBody ? r.shift(Offset(0, _dy)) : r;
    if (_inBody && (s.bottom < _top || s.top > _bottom)) return;
    _hits.add((s, f));
  }

  /// Whether a finger is down on [r] (for pressed looks).
  bool pressed(Rect r) {
    final d = _down;
    if (d == null || scroll.dragging) return false;
    final s = _inBody ? r.shift(Offset(0, _dy)) : r;
    return s.contains(d);
  }

  @override
  Future<void> onLoad() async {
    add(PaintLayer(_paint));
  }

  @override
  void update(double dt) {
    now += dt;
    scroll.update(dt);
  }

  void _paint(Canvas c) {
    final v = game.visibleDesign;
    final up = tallUp;
    _top = -up + headerH + 6;
    _bottom = math.max(_top + 400, v.bottom - navH);
    _hits.clear();
    c.drawRect(v, Paint()..color = N.surface);
    // the body
    c.save();
    c.clipRect(Rect.fromLTRB(v.left, _top, v.right, _bottom));
    _dy = _top + px(8) - scroll.offset;
    _inBody = true;
    c.translate(0, _dy);
    final h = paintBody(c);
    c.restore();
    _inBody = false;
    scroll.max = math.max(0, h + px(24) - (_bottom - _top));
    _header(c, v, up);
    if (tabs) _nav(c, v);
    _paintToast(c);
    paintOver(c);
  }

  // ===== header =====
  void _header(Canvas c, Rect v, double up) {
    final bottom = -up + headerH;
    c.drawRect(Rect.fromLTRB(v.left, v.top, v.right, bottom), Paint()..color = N.lowest.withValues(alpha: 0.92));
    c.drawRect(Rect.fromLTRB(v.left, bottom - 2, v.right, bottom), Paint()..color = N.cyan.withValues(alpha: 0.06));
    final cy = bottom - headerH / 2;
    var x = px(16);
    if (backKey) {
      final b = Rect.fromCenter(center: Offset(x + px(18), cy), width: px(44), height: px(44));
      nIcon(c, Icons.arrow_back, b.center, 24, N.text);
      tap(b, goBack);
      x += px(48);
    }
    final t = title;
    if (t == null) {
      // brand: a glowing logo box + WIGGLE / LOOP
      final box = Rect.fromLTWH(x, cy - px(18), px(36), px(36));
      nGlow(c, rr(box, 8), N.cyan, spread: 8, alpha: 0.6);
      nFill(c, box, N.high, radius: 8);
      nIcon(c, Icons.all_inclusive, box.center, 22, N.cyan);
      nText(c, 'WIGGLE', nHead(22, w: 600, c: N.primary), Offset(box.right + px(6), cy - px(17)));
      nText(c, 'LOOP', nMono(10, c: N.magenta, ls: 0.3), Offset(box.right + px(7), cy + px(5)));
    } else {
      nText(c, t.toUpperCase(), nHead(20, w: 600, ls: -0.01), Offset(x, cy), middle: true, maxW: px(backKey ? 170 : 190));
    }
    // right: gems, stars, profile
    var rx = v.right - px(16);
    final prof = Rect.fromCenter(center: Offset(rx - px(16), cy), width: px(32), height: px(32));
    c.drawCircle(prof.center, prof.width / 2, Paint()..color = N.primary);
    nIcon(c, Icons.person, prof.center, 18, N.onPrimary);
    if (!backKey) tap(prof.inflate(px(6)), game.showProfile);
    rx = prof.left - px(6);
    final p = game.progress;
    final stars = nChip(c, Offset(rx, cy - px(12)), _fmt(p.totalStars),
        icon: Icons.star, bg: N.high.withValues(alpha: 0.9), fg: N.goldDeep, style: nMono(12, w: 600, c: N.gold), h: 24, align: Align.right);
    final hints = nChip(c, Offset(stars.left - px(6), cy - px(12)), '${p.hints}',
        icon: Icons.lightbulb_outline, bg: N.high.withValues(alpha: 0.9), fg: N.cyan, style: nMono(12, w: 600, c: N.cyanFixed), h: 24, align: Align.right);
    tap(hints, game.showShop);
  }

  static String _fmt(int n) => n >= 1000 ? '${n ~/ 1000},${(n % 1000).toString().padLeft(3, '0')}' : '$n';
  static String fmt(int n) => _fmt(n);

  // ===== tab bar =====
  static const List<(String, String, IconData)> kTabs = [
    ('play', 'Play', Icons.sports_esports_outlined),
    ('mosaics', 'Mosaics', Icons.auto_stories_outlined),
    ('zen', 'Zen', Icons.spa_outlined),
    ('shop', 'Shop', Icons.palette_outlined),
  ];

  void _nav(Canvas c, Rect v) {
    final top = _bottom;
    c.drawRect(Rect.fromLTRB(v.left, top - px(6), v.right, top), Paint()
      ..shader = Gradient.linear(Offset(0, top - px(6)), Offset(0, top), [const Color(0x00000000), const Color(0x66000000)]));
    c.drawRect(Rect.fromLTRB(v.left, top, v.right, v.bottom), Paint()..color = N.lowest.withValues(alpha: 0.95));
    final w = (v.width - px(8)) / kTabs.length;
    for (var i = 0; i < kTabs.length; i++) {
      final (id, label, icon) = kTabs[i];
      final r = Rect.fromLTWH(v.left + px(4) + i * w, top, w, px(80));
      final on = id == tab;
      final col = on ? N.cyan : N.textSoft;
      final glow = on ? [Shadow(color: N.cyan.withValues(alpha: 0.6), blurRadius: 16)] : null;
      nIcon(c, icon, Offset(r.center.dx, r.top + px(30)), 24, col, glow: glow);
      nText(c, label, nMono(11, w: on ? 700 : 600, c: col, ls: 0.06), Offset(r.center.dx, r.top + px(46)), align: Align.center);
      tap(r, () => _go(id));
    }
  }

  void _go(String id) {
    if (id == tab) return;
    game.uiFeedback();
    switch (id) {
      case 'play':
        game.showHome();
      case 'mosaics':
        game.showGallery();
      case 'zen':
        game.showZen();
      case 'shop':
        game.showShop();
    }
  }

  void goBack() => game.showHome();

  // ---- a toast over the tab bar ----
  String? _toast;
  double _toastAt = -10;
  void toast(String s) {
    _toast = s;
    _toastAt = now;
  }

  void _paintToast(Canvas c) {
    final t = _toast;
    if (t == null || now - _toastAt > 2.6) return;
    final a = ((2.6 - (now - _toastAt)) / 0.3).clamp(0.0, 1.0);
    final st = nBody(14, w: 600, c: N.text.withValues(alpha: a));
    final w = math.min(nWidth(t, st) + px(32), 1000.0);
    final r = Rect.fromCenter(center: Offset(540, _bottom - px(30)), width: w, height: px(40));
    nFill(c, r, N.highest.withValues(alpha: 0.95 * a), radius: 20);
    nText(c, t, st, r.center, align: Align.center, middle: true, maxW: w - px(24));
  }

  // ---- input ---------------------------------------------------------------------
  @override
  void pointerDown(int pointer, Offset p, double ts) {
    if (_ptr != null) return;
    _ptr = pointer;
    _down = p;
    _fixedPress = p.dy < _top || p.dy > _bottom;
    if (!_fixedPress) scroll.down(pointer, p, ts);
  }

  @override
  void pointerMove(int pointer, Offset p, double ts) {
    if (pointer != _ptr || _fixedPress) return;
    if (!horizontalDrag(p)) scroll.move(pointer, p, ts);
  }

  /// Pages with a sideways strip (the chapter carousel) follow the finger
  /// here; true = the strip took the move (the page doesn't scroll).
  bool horizontalDrag(Offset p) => false;

  @override
  void pointerUp(int pointer, Offset p, double ts) {
    if (pointer != _ptr) return;
    _ptr = null;
    final down = _down;
    _down = null;
    Offset? at;
    if (_fixedPress) {
      at = down != null && (p - down).distance < 40 ? p : null;
    } else {
      at = scroll.up(pointer, p, ts);
      if (at != null && consumeTap(at)) at = null;
    }
    if (at == null) return;
    for (final (r, f) in _hits.reversed) {
      if (r.contains(at)) {
        game.uiFeedback();
        f();
        return;
      }
    }
  }

  /// A page may claim a tap first (true = handled, e.g. a carousel drag end).
  bool consumeTap(Offset p) => false;

  @override
  void pointerCancel(int pointer) {
    if (pointer == _ptr) {
      _ptr = null;
      _down = null;
      scroll.cancel(pointer);
    }
  }

  @override
  void wheel(Offset p, double dy) => scroll.nudge(dy);

  @override
  bool onBack() {
    if (tab == 'play') return false; // home is the root
    game.showHome();
    return true;
  }
}
