// ===== F-6: GALLERY · ZEN · SKINS · SETTINGS =====
export 'settings_scene.dart' show SettingsScene;
export 'zen_scene.dart' show ZenScene;

import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/painting.dart' show TextPainter;
import 'package:flutter/services.dart' show HapticFeedback;

import '../levels/chapters.dart';
import '../meta/events.dart';
import '../meta/skins.dart';
import '../ui/candy.dart';
import '../ui/glass.dart';
import '../ui/kit.dart';
import '../ui/theme.dart';
import 'menu_screen.dart';

// ---- Gallery: the 20 chapter paintings, filling in level by level ------------
class GalleryScene extends MenuScreen {
  @override
  String get id => 'gallery';
  GalleryScene() : super('Gallery', 'Every escape paints a piece  ·  swipe left for Zen');

  static const double _cw = 470, _ch = 560, _gap = 40;
  final Map<int, (TextPainter, TextPainter)> _labels = {};

  @override
  double get contentHeight => (kChapters.length / 2).ceil() * (_ch + _gap) + 60;

  Rect _card(int c) => Rect.fromLTWH(c.isEven ? 50 : 560, (c ~/ 2) * (_ch + _gap) + 10, _cw, _ch);

  @override
  void paintContent(Canvas canvas) {
    final p = game.progress;
    for (var c = 0; c < kChapters.length; c++) {
      final r = _card(c);
      if (!onScreen(r.top, r.bottom)) continue;
      final open = p.chapterUnlocked(c);
      final done = p.chapterDone(c);
      frostCard(canvas, r, radius: 40, alpha: 0.78); // C-3: frosted, on the calm sky
      final art = Rect.fromLTWH(r.left + 24, r.top + 24, r.width - 48, 360);
      canvas.drawRRect(RRect.fromRectAndRadius(art, const Radius.circular(28)), Paint()..color = Palette.canvasPaper);
      final pts = game.table.paintings[kChapters[c].painting];
      if (pts != null) drawPainting(canvas, art.deflate(34), pts, done / kLevelsPerChapter, game.skin.trail);
      if (done == kLevelsPerChapter) {
        // finished: a gold frame
        canvas.drawRRect(RRect.fromRectAndRadius(art.deflate(4), const Radius.circular(26)), Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 8
          ..color = Palette.star);
      }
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
                textPainter('${c + 1}. ${kChapters[c].painting}', Fonts.display(50, color: harmony.ink), maxWidth: _cw - 48),
                textPainter(open ? '$done/25 painted  ·  ${p.chapterStars(c)} stars' : 'locked', Fonts.body(34, color: harmony.inkSoft)),
              ));
      a.paint(canvas, Offset(r.left + 28, r.top + 400));
      b.paint(canvas, Offset(r.left + 28, r.top + 470));
    }
  }

  @override
  void tapContent(Offset p) {
    for (var c = 0; c < kChapters.length; c++) {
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
  @override
  void swipeLeft() => game.showZen();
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

  // G-3: the board's look lives next to the snake's
  @override
  (String, void Function())? get headerAction => ('Board', game.showBoardStyle);

  Rect _card(int i) {
    _height; // laid out once
    return _rects[i]!;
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
      frostCard(canvas, r, radius: 40, alpha: equipped ? 0.92 : 0.74); // C-3: frosted; the worn skin wears a ring
      if (equipped) {
        canvas.drawRRect(RRect.fromRectAndRadius(r.deflate(3), const Radius.circular(37)), Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 6
          ..color = harmony.next);
      }
      // wiggling preview snake built from the Blender ball, tinted
      for (var k = 9; k >= 0; k--) {
        final x = r.left + 90 + k * 30.0;
        final y = r.top + 170 + math.sin(t * 4 - k * 0.7) * 22;
        final rad = 22 + (9 - k) * 1.6;
        final sp = game.sprites;
        final col = k == 9 ? s.head : s.body;
        if (sp != null) {
          sp.draw(canvas, 'snake_ball', Offset(x, y), rad * 2 / 0.84, tint: col, opacity: owned ? 1 : 0.55);
        } else {
          canvas.drawCircle(Offset(x, y), rad, Paint()..color = col.withValues(alpha: owned ? 1 : 0.55));
        }
      }
      final hx = r.left + 90 + 9 * 30.0, hy = r.top + 170 + math.sin(t * 4 - 6.3) * 22;
      for (final e in [-1.0, 1.0]) {
        canvas.drawCircle(Offset(hx + 8, hy + e * 12), 8, Paint()..color = Palette.white);
        canvas.drawCircle(Offset(hx + 11, hy + e * 12), 4, Paint()..color = harmony.ink);
      }
      canvas.drawLine(Offset(r.left + 40, r.top + 290), Offset(r.right - 40, r.top + 290), Paint()
        ..strokeWidth = 16
        ..strokeCap = StrokeCap.round
        ..color = s.trail);
      cachedText(s.name, Fonts.display(54, color: harmony.ink)).paint(canvas, Offset(r.left + 36, r.top + 320));
      final status = equipped
          ? 'Equipped'
          : owned
              ? 'Tap to equip'
              : s.event != null
                  ? '${eventById(s.event!).name} event'
                  : s.premium
                      ? 'Supporter · ${s.price}'
                      : '${s.stars} stars needed (${p.totalStars})';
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
        pr.skin = s.id;
        game.haptic(HapticFeedback.mediumImpact);
        game.saveProgress();
      } else if (s.event != null) {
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

