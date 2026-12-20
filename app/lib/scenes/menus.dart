// ===== F-6: GALLERY · ZEN · SKINS · SETTINGS =====
export 'settings_scene.dart' show SettingsScene;
export 'zen_scene.dart' show ZenScene;

import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/painting.dart' show TextPainter;
import 'package:flutter/services.dart' show HapticFeedback;

import '../levels/chapters.dart';
import '../levels/endless.dart' show chapterSpec;
import '../meta/events.dart';
import '../meta/skins.dart';
import '../ui/snake_art.dart';
import '../ui/candy.dart';
import '../ui/glass.dart';
import '../ui/kit.dart';
import '../ui/theme.dart';
import 'menu_screen.dart';

// ---- Gallery: the 20 chapter paintings, filling in level by level ------------
class GalleryScene extends MenuScreen {
  @override
  String get id => 'gallery';
  GalleryScene() : super('Gallery', 'Every escape paints a piece of a painting');

  static const double _cw = 470, _ch = 560, _gap = 40;
  final Map<int, (TextPainter, TextPainter)> _labels = {};
  final Map<int, double> _seen = {}; // X-4: when each painting first came into view

  // H-1: the 20 designed paintings, then the endless chapters' own up to
  // the one after the player's (the gallery grows as they climb)
  // I-3: from the furthest level open (not the first unfinished one)
  int get _shown => math.min(
      kCampaignChapters, math.max(kChapters.length, math.max(game.progress.unlocked - 1, game.progress.nextLevel) ~/ kLevelsPerChapter + 2));

  @override
  double get contentHeight => (_shown / 2).ceil() * (_ch + _gap) + 60;

  Rect _card(int c) => Rect.fromLTWH(c.isEven ? 50 : 560, (c ~/ 2) * (_ch + _gap) + 10, _cw, _ch);

  @override
  void paintContent(Canvas canvas) {
    final p = game.progress;
    for (var c = 0; c < _shown; c++) {
      final r = _card(c);
      if (!onScreen(r.top, r.bottom)) continue;
      final open = p.chapterUnlocked(c);
      final done = p.chapterDone(c);
      frostCard(canvas, r, radius: 40, alpha: 0.78); // C-3: frosted, on the calm sky
      final art = Rect.fromLTWH(r.left + 24, r.top + 24, r.width - 48, 360);
      canvas.drawRRect(RRect.fromRectAndRadius(art, const Radius.circular(28)), Paint()..color = Palette.canvasPaper);
      final pts = game.table.chapterPainting(c);
      // X-2: the heaven fills the window, the picture sits inside it; a
      // finished painting gilds itself (the old separate gold frame is gone)
      // X-4: like the welcome — the painting traces itself in the first time
      // its card comes into view (staggered down the page), then a gilded
      // rim turns slowly round it under a soft golden aura
      final calm = game.progress.reduceFx || game.lowFx;
      final win = RRect.fromRectAndRadius(art.deflate(6), Radius.circular((art.height - 12) * 0.09));
      if (pts != null) {
        final f = done / kLevelsPerChapter;
        final rv = f > 0 ? paintingReveal(_seen, c, t, calm: calm, delay: 0.15 + (c % 6) * 0.12) : 1.0;
        drawPainting(canvas, art.deflate(6), pts, f * rv, game.skin.trail, pad: 30, still: rv >= 1);
        if (done > 0) goldenRim(canvas, win, t, glow: rv, calm: calm, phase: c * 0.7);
      }
      if (pts != null && done > 0 && !calm) paintingShine(canvas, win, t, phase: c * 0.9);
      if (!open) {
        canvas.drawRRect(RRect.fromRectAndRadius(art, const Radius.circular(28)), Paint()..color = Palette.white.withValues(alpha: 0.55));
        canvas.save();
        canvas.translate(art.center.dx, art.center.dy);
        Icons2.lock(canvas, 110, harmony.nodeLockedLip);
        canvas.restore();
      }
      final (a, b) = _labels.putIfAbsent(
          c,
          () => (
                textPainter('${c + 1}. ${chapterSpec(c).painting}', Fonts.display(50, color: harmony.ink), maxWidth: _cw - 48),
                // E-13: say how a painting opens (it just said "locked")
                textPainter(open ? '$done/25 painted  ·  ${p.chapterStars(c)} stars' : 'Opens after chapter $c', Fonts.body(34, color: harmony.inkSoft),
                    maxWidth: _cw - 48),
              ));
      a.paint(canvas, Offset(r.left + 28, r.top + 400));
      b.paint(canvas, Offset(r.left + 28, r.top + 470));
    }
  }

  @override
  void tapContent(Offset p) {
    for (var c = 0; c < _shown; c++) {
      if (_card(c).contains(p) && game.progress.chapterUnlocked(c)) {
        game.haptic(HapticFeedback.selectionClick);
        final first = c * kLevelsPerChapter;
        var focus = first;
        while (focus < first + kLevelsPerChapter - 1 && game.progress.isDone(focus)) {
          focus++;
        }
        game.showHome(focus: focus);
        return;
      }
    }
  }

  @override
  void goBack() => game.showHome();
  // E-10: no swipe to Zen any more — a swipe in from the screen edge is the
  // phone's own Back gesture, so it never worked reliably; the Zen key on the
  // map is the way in
}


// ---- Skins ---------------------------------------------------------------------------
class SkinsScene extends MenuScreen {
  @override
  String get id => 'skins';
  SkinsScene() : super('Snake skins', 'The trail colour paints your gallery');

  static const double _cw = 470, _ch = 470, _gap = 40, _label = 84;
  String? _toast;
  double _toastAt = -10;

  // E-1: a calm page — the skins you earn first, the seasonal ones next, and
  // the optional supporter skins quietly last (no sales feel up front)
  static final List<(String, List<int>)> _sections = [
    ('Earned with stars', [for (var i = 0; i < kSkins.length; i++) if (!kSkins[i].premium && kSkins[i].event == null) i]),
    ('Seasonal — won in events', [for (var i = 0; i < kSkins.length; i++) if (kSkins[i].event != null) i]),
    ('Supporter skins · optional', [for (var i = 0; i < kSkins.length; i++) if (kSkins[i].premium) i]),
  ];
  static final Map<int, Rect> _rects = {};
  static final List<(String, double)> _labels = [];
  static final double _height = () {
    var y = 10.0;
    for (final (name, ids) in _sections) {
      _labels.add((name, y));
      y += _label;
      for (var k = 0; k < ids.length; k++) {
        _rects[ids[k]] = Rect.fromLTWH(k.isEven ? 50 : 560, y + (k ~/ 2) * (_ch + _gap), _cw, _ch);
      }
      y += ((ids.length + 1) ~/ 2) * (_ch + _gap) + 10;
    }
    return y;
  }();

  @override
  double get contentHeight => _height + 200; // room above the toast

  // X-1: no 'Board' key here any more (it opened the Worlds page, the owner:
  // it doesn't belong on the snake's page; Worlds lives in Settings → Look)

  Rect _card(int i) {
    _height; // laid out once
    return _rects[i]!;
  }

  // ===== X-1: SKIN PICK MOTION =====
  // Picking a skin is rare, so it may be expressive (Emil Kowalski's rule):
  // the card pops on a damped spring, the snake hops and wiggles happily and
  // stars burst from its head; a locked skin gives a small "not yet" shake.
  int _popCard = -1, _shakeCard = -1;
  double _popAt = -10, _shakeAt = -10;

  bool get _calm => game.progress.reduceFx || game.lowFx;

  /// The card's spring scale (1 at rest), [k] seconds after the pick.
  static double popScale(double k) => k < 0 || k > 0.7 ? 1 : 1 + 0.06 * math.exp(-k * 7) * math.sin(k * 22 + 0.4) / math.sin(0.4) * math.min(1, k * 12);

  /// The locked card's sideways shake (design px), [k] seconds after the tap.
  static double shakeX(double k) => k < 0 || k > 0.45 ? 0 : 14 * math.exp(-k * 8) * math.sin(k * 48);

  void _sparkles(Canvas canvas, Offset head, double k) {
    if (k < 0 || k > 0.9 || _calm) return;
    final sp = game.sprites;
    for (var j = 0; j < 10; j++) {
      final a = j / 10 * math.pi * 2 + 0.3;
      final d = 30 + 150 * (1 - math.pow(1 - k / 0.9, 3));
      final at = head + Offset(math.cos(a), math.sin(a) * 0.8) * d.toDouble();
      final o = (1 - k / 0.9).clamp(0.0, 1.0);
      final size = (j.isEven ? 46.0 : 30.0) * (0.6 + 0.4 * o);
      if (sp != null && sp.has('star')) {
        sp.draw(canvas, 'star', at, size, angle: k * 4 + j, opacity: o);
      } else {
        canvas.drawCircle(at, size * 0.3, Paint()..color = Palette.white.withValues(alpha: o));
      }
    }
  }

  @override
  void paintContent(Canvas canvas) {
    final p = game.progress;
    _height;
    for (final (name, y) in _labels) {
      cachedText(name.toUpperCase(), Fonts.body(30, color: onSkyInk.withValues(alpha: 0.8), weight: 900)).paint(canvas, Offset(78, y + 30));
    }
    for (var i = 0; i < kSkins.length; i++) {
      final s = kSkins[i], r = _card(i);
      if (!onScreen(r.top, r.bottom)) continue;
      final equipped = p.skin == s.id, owned = p.owns(s);
      final kPop = i == _popCard ? t - _popAt : -1.0, kShake = i == _shakeCard ? t - _shakeAt : -1.0;
      canvas.save();
      final sc = _calm ? 1.0 : popScale(kPop);
      canvas.translate(r.center.dx + (_calm ? 0 : shakeX(kShake)), r.center.dy);
      canvas.scale(sc);
      canvas.translate(-r.center.dx, -r.center.dy);
      _paintCard(canvas, i, s, r, equipped, owned, kPop);
      canvas.restore();
    }
  }

  void _paintCard(Canvas canvas, int i, Skin s, Rect r, bool equipped, bool owned, double kPop) {
    final p = game.progress;
    {
      frostCard(canvas, r, radius: 40, alpha: equipped ? 0.92 : 0.74); // C-3: frosted; the worn skin wears a ring
      if (equipped) {
        canvas.drawRRect(RRect.fromRectAndRadius(r.deflate(3), const Radius.circular(37)), Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 6
          ..color = harmony.next);
      }
      // E-8: the studio snake, tail → head (the head is the big one, with the eyes)
      // X-1: a just-picked snake hops (two shrinking bounces) and wiggles faster
      final happy = kPop >= 0 && kPop < 1.0 && !_calm;
      final hop = happy ? -46 * (math.sin(kPop * math.pi * 2.6).abs()) * math.exp(-kPop * 2.6) : 0.0;
      final tail = Offset(r.left + 70, r.top + 170 + hop);
      SnakeArt.preview(canvas, game, s, tail, step: 34, t: happy ? t + kPop * 1.6 : t, amp: happy ? 22 + 14 * (1 - kPop) : 22, opacity: owned ? 1 : 0.55);
      _sparkles(canvas, tail + const Offset(9 * 34.0, 0), kPop);
      // E-13: the bar wears the snake's own colour (the owner: Pumpkin's purple
      // trail colour under an orange snake looked wrong); a skin still earned
      // with stars shows how far the player has come instead
      final a = Offset(r.left + 40, r.top + 290), b = Offset(r.right - 40, r.top + 290);
      final bar = Paint()
        ..strokeWidth = 16
        ..strokeCap = StrokeCap.round;
      final toEarn = !owned && !s.premium && s.event == null && s.stars > 0;
      if (toEarn) {
        canvas.drawLine(a, b, bar..color = harmony.ink.withValues(alpha: 0.12));
        final f = (p.totalStars / s.stars).clamp(0.0, 1.0);
        if (f > 0) canvas.drawLine(a, Offset.lerp(a, b, f)!, bar..color = s.body);
      } else {
        canvas.drawLine(a, b, bar..color = s.body);
      }
      cachedText(s.name, Fonts.display(54, color: harmony.ink)).paint(canvas, Offset(r.left + 36, r.top + 320));
      final status = equipped
          ? 'Equipped'
          : p.canClaim(s) && p.fresh
              ? 'Tap to claim it' // H-2: stars can fall with fresh levels — claimed skins stay
          : owned
              ? 'Tap to equip'
              : s.event != null
                  ? '${eventById(s.event!).name} event'
                  : s.premium
                      ? (game.iap.prices[s.sku] != null ? 'Supporter · ${game.iap.prices[s.sku]}' : 'Supporter skin')
                      : '${math.min(p.totalStars, s.stars)} / ${s.stars} stars';
      cachedText(status, Fonts.body(36, color: equipped ? harmony.nodeDoneLip : harmony.inkSoft)).paint(canvas, Offset(r.left + 36, r.top + 392));
      if (!owned) {
        canvas.save();
        canvas.translate(r.right - 60, r.top + 60);
        Icons2.lock(canvas, 56, harmony.nodeLockedLip);
        canvas.restore();
      } else if (equipped) {
        canvas.save();
        canvas.translate(r.right - 60, r.top + 60);
        Icons2.check(canvas, 60, harmony.nodeDoneLip);
        canvas.restore();
      }
    }
  }

  // the toast stays on screen (it used to sit below the last card, out of view)
  @override
  void paintOverlay(Canvas canvas) {
    if (_toast == null || t - _toastAt >= 2.6) return;
    const y = 1780.0;
    final tp = cachedText(_toast!, Fonts.body(40, color: Palette.white, weight: 800), maxWidth: 900);
    glassRect(canvas, Rect.fromCenter(center: const Offset(540, y), width: tp.width + 80, height: tp.height + 50), radius: 50, lift: 8);
    tp.paint(canvas, Offset(540 - tp.width / 2, y - tp.height / 2));
  }

  @override
  void tapContent(Offset p) {
    final pr = game.progress;
    for (var i = 0; i < kSkins.length; i++) {
      if (!_card(i).contains(p)) continue;
      final s = kSkins[i];
      if (pr.owns(s)) {
        if (pr.canClaim(s)) {
          pr.claim(s); // H-2: kept for good, whatever the stars do later
          _toast = '${s.name} is yours for good';
          _toastAt = t;
        }
        if (pr.skin != s.id) {
          _popCard = i; // X-1: the pick celebrates (only a real change)
          _popAt = t;
          game.audio.play(_calm ? 'sfx_sparkle0' : 'sfx_sparkle${2 + i % 2}');
        }
        pr.skin = s.id;
        game.haptic(HapticFeedback.mediumImpact);
        game.saveProgress();
        return;
      }
      if (!s.premium) {
        _shakeCard = i; // X-1: not yet — a small shake beside the toast
        _shakeAt = t;
      }
      if (s.event != null) {
        final e = eventById(s.event!);
        _toast = 'Finish the ${e.name} event to win ${s.name}';
        _toastAt = t;
        game.haptic(HapticFeedback.heavyImpact);
      } else if (s.premium) {
        game.iap.purchase(s.sku!, () {
          pr.skin = s.id; // granted (and saved) by the store listener; equip it
          game.saveProgress();
        }, onError: (m) {
          _toast = m;
          _toastAt = t;
        });
      } else {
        _toast = 'Collect ${s.stars - pr.totalStars} more stars to unlock ${s.name}';
        _toastAt = t;
        game.haptic(HapticFeedback.heavyImpact);
      }
      return;
    }
  }

  @override
  void goBack() => game.goBackFrom(id); // E-1: Home, or Settings when opened from there
}

