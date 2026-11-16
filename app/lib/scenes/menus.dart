// ===== F-6: GALLERY · ZEN · SKINS · SETTINGS =====
import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/painting.dart' show TextPainter;
import 'package:flutter/services.dart' show HapticFeedback;

import '../levels/chapters.dart';
import '../meta/audio.dart';
import '../meta/monetization_config.dart';
import '../meta/events.dart';
import '../meta/skins.dart';
import '../ui/candy.dart';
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
      candyCard(canvas, r);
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

// ---- Zen: replay any unlocked level; the snake waits, no stars, no timer --------
class ZenScene extends MenuScreen {
  @override
  String get id => 'zen';
  ZenScene() : super('Zen practice', 'No timer · no stars · the snake waits for you', zen: true);

  static const double _chip = 74, _gapX = 16, _cardPad = 34;
  final Map<int, TextPainter> _nums = {};
  final Map<int, TextPainter> _names = {};

  List<int> get _chapters => [for (var c = 0; c < kChapters.length; c++) if (game.progress.chapterUnlocked(c)) c];

  double _cardH(int c) => 120 + 3 * (_chip + 18) + 20;

  @override
  double get contentHeight {
    var h = 20.0;
    for (final c in _chapters) {
      h += _cardH(c) + 36;
    }
    return h + 60;
  }

  Offset _chipPos(Rect card, int li) =>
      Offset(card.left + _cardPad + (li % 9) * (_chip + _gapX) + _chip / 2, card.top + 140 + (li ~/ 9) * (_chip + 18) + _chip / 2);

  Iterable<(int, Rect)> _cards() sync* {
    var y = 20.0;
    for (final c in _chapters) {
      yield (c, Rect.fromLTWH(50, y, 980, _cardH(c)));
      y += _cardH(c) + 36;
    }
  }

  @override
  void paintContent(Canvas canvas) {
    final p = game.progress;
    for (final (c, r) in _cards()) {
      if (!onScreen(r.top, r.bottom)) continue;
      candyCard(canvas, r, face: Palette.white, lip: Palette.ghost, radius: 36, depth: 8);
      final name = _names.putIfAbsent(c, () => textPainter('${c + 1}. ${kChapters[c].painting}', Fonts.display(48, color: Palette.zenInk)));
      name.paint(canvas, Offset(r.left + _cardPad, r.top + 36));
      for (var li = 0; li < kLevelsPerChapter; li++) {
        final i = c * kLevelsPerChapter + li;
        final o = _chipPos(r, li);
        final open = p.isUnlocked(i);
        canvas.drawCircle(o, _chip / 2, Paint()..color = open ? Palette.paper : Palette.paper.withValues(alpha: 0.5));
        if (open) {
          canvas.drawCircle(o, _chip / 2, Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 4
            ..color = p.isDone(i) ? Palette.zenAccent : Palette.ghost);
          final n = _nums.putIfAbsent(i, () => textPainter('${li + 1}', Fonts.body(32, color: Palette.zenInk, weight: 800)));
          n.paint(canvas, o - Offset(n.width / 2, n.height / 2));
        }
      }
    }
  }

  @override
  void tapContent(Offset p) {
    for (final (c, r) in _cards()) {
      if (!r.contains(p)) continue;
      for (var li = 0; li < kLevelsPerChapter; li++) {
        final i = c * kLevelsPerChapter + li;
        if ((p - _chipPos(r, li)).distance < _chip / 2 + 6 && game.progress.isUnlocked(i)) {
          game.haptic(HapticFeedback.selectionClick);
          game.startGame(i, zen: true);
          return;
        }
      }
    }
  }

  // the title-bar button shows a HOME icon, so it goes home (it used to drop
  // you on the gallery); the system back button / a swipe right step back to
  // the gallery the page was reached from
  @override
  void goBack() => game.showHome();
  @override
  bool onBack() {
    game.showGallery();
    return true;
  }

  @override
  void swipeRight() => game.showGallery();
}

// ---- Skins ---------------------------------------------------------------------------
class SkinsScene extends MenuScreen {
  @override
  String get id => 'skins';
  SkinsScene() : super('Snake skins', 'The trail colour paints your gallery');

  static const double _cw = 470, _ch = 470, _gap = 40;
  String? _toast;
  double _toastAt = -10;

  @override
  double get contentHeight => ((kSkins.length + 1) ~/ 2) * (_ch + _gap) + 200; // room above the toast

  // G-3: the board's look lives next to the snake's
  @override
  (String, void Function())? get headerAction => ('Board', game.showBoardStyle);

  Rect _card(int i) => Rect.fromLTWH(i.isEven ? 50 : 560, (i ~/ 2) * (_ch + _gap) + 10, _cw, _ch);

  @override
  void paintContent(Canvas canvas) {
    final p = game.progress;
    for (var i = 0; i < kSkins.length; i++) {
      final s = kSkins[i], r = _card(i);
      final equipped = p.skin == s.id, owned = p.owns(s);
      candyCard(canvas, r, face: equipped ? const Color(0xFFF2FFF6) : harmony.card, lip: equipped ? harmony.nodeDoneLip : harmony.cardLip);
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
                      ? 'Unlock · ${s.price}'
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
    candyCard(canvas, Rect.fromCenter(center: const Offset(540, y), width: tp.width + 80, height: tp.height + 50),
        face: harmony.ink, lip: harmony.inkSoft, radius: 50, depth: 6);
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
  void goBack() => game.showHome();
}

// ---- Settings -------------------------------------------------------------------------
class SettingsScene extends MenuScreen {
  @override
  String get id => 'settings';
  SettingsScene() : super('Settings', 'Sound, music, effects and purchases');

  static const double _rowH = 150;
  @override
  (String, void Function())? get headerAction => ('Board', game.showBoardStyle);

  late final List<(String, String, bool Function(), void Function(bool))> _rows = [
    ('Music', 'calm ambient loops', () => game.progress.music, (v) => game.progress.music = v),
    ('Sound effects', 'piece clicks, rising route chimes, trail notes', () => game.progress.sound, (v) => game.progress.sound = v),
    ('Haptics', 'a tick on every turn, a tap on every joint', () => game.progress.haptics, (v) => game.progress.haptics = v),
    ('Reduce effects', 'fewer sparks and glows on slow phones', () => game.progress.reduceFx, (v) => game.progress.reduceFx = v),
  ];

  @override
  double get contentHeight => (_rows.length + 6) * (_rowH + 24) + 40;
  String? _note;

  Rect _row(int i) => Rect.fromLTWH(50, i * (_rowH + 24) + 10, 980, _rowH);

  @override
  void paintContent(Canvas canvas) {
    for (var i = 0; i < _rows.length; i++) {
      final (name, sub, get, _) = _rows[i];
      final r = _row(i);
      candyCard(canvas, r, radius: 36, depth: 8);
      cachedText(name, Fonts.display(50, color: harmony.ink)).paint(canvas, Offset(r.left + 40, r.top + 26));
      cachedText(sub, Fonts.body(32, color: harmony.inkSoft)).paint(canvas, Offset(r.left + 40, r.top + 92));
      final on = get();
      final sw = Rect.fromCenter(center: Offset(r.right - 110, r.center.dy), width: 150, height: 80);
      canvas.drawRRect(RRect.fromRectAndRadius(sw, const Radius.circular(40)), Paint()..color = on ? harmony.nodeDone : harmony.nodeLocked);
      // the knob shows state by POSITION and a check/cross, not colour alone
      final k = Offset(on ? sw.right - 40 : sw.left + 40, sw.center.dy);
      canvas.drawCircle(k, 32, Paint()..color = Palette.white);
      canvas.save();
      canvas.translate(k.dx, k.dy);
      if (on) {
        Icons2.check(canvas, 40, harmony.nodeDoneLip);
      } else {
        canvas.drawLine(const Offset(-10, -10), const Offset(10, 10), Paint()
          ..strokeWidth = 6
          ..strokeCap = StrokeCap.round
          ..color = harmony.nodeLockedLip);
        canvas.drawLine(const Offset(10, -10), const Offset(-10, 10), Paint()
          ..strokeWidth = 6
          ..strokeCap = StrokeCap.round
          ..color = harmony.nodeLockedLip);
      }
      canvas.restore();
    }
    final tr = _row(_rows.length);
    candyCard(canvas, tr, radius: 36, depth: 8);
    cachedText('Music track', Fonts.display(50, color: harmony.ink)).paint(canvas, Offset(tr.left + 40, tr.top + 26));
    cachedText('tap to change', Fonts.body(32, color: harmony.inkSoft)).paint(canvas, Offset(tr.left + 40, tr.top + 92));
    final tn = cachedText(GameAudio.trackNames[game.progress.track], Fonts.display(50, color: harmony.accentInk));
    tn.paint(canvas, Offset(tr.right - 50 - tn.width, tr.center.dy - tn.height / 2));
    final r = _row(_rows.length + 1);
    candyCard(canvas, r, radius: 36, depth: 8);
    cachedText('Replay the tutorial', Fonts.display(50, color: harmony.ink)).paint(canvas, Offset(r.left + 40, r.top + 26));
    cachedText('shows the tap hint on level 1 again', Fonts.body(32, color: harmony.inkSoft)).paint(canvas, Offset(r.left + 40, r.top + 92));
    // shop
    final pr = game.progress, prices = game.iap.prices;
    final shop = [
      ('Remove ads', pr.adsRemoved ? 'thank you — no more ad breaks' : 'no ad breaks between levels', pr.adsRemoved ? 'owned' : prices[Sku.removeAds] ?? r'$2.99'),
      ('10 hints', 'you have ${pr.hints} hints', prices[Sku.hints10] ?? r'$0.99'),
      ('Restore purchases', _note ?? 'after reinstalling or on a new phone', ''),
    ];
    for (var k = 0; k < shop.length; k++) {
      final (name, sub, price) = shop[k];
      final sr = _row(_rows.length + 2 + k);
      candyCard(canvas, sr, radius: 36, depth: 8);
      cachedText(name, Fonts.display(50, color: harmony.ink)).paint(canvas, Offset(sr.left + 40, sr.top + 26));
      cachedText(sub, Fonts.body(32, color: harmony.inkSoft), maxWidth: 640).paint(canvas, Offset(sr.left + 40, sr.top + 92));
      if (price.isNotEmpty) {
        final tp = cachedText(price, Fonts.display(46, color: harmony.accentInk));
        tp.paint(canvas, Offset(sr.right - 50 - tp.width, sr.center.dy - tp.height / 2));
      }
    }
  }

  @override
  void tapContent(Offset p) {
    for (var i = 0; i < _rows.length; i++) {
      if (_row(i).contains(p)) {
        final (_, _, get, set) = _rows[i];
        set(!get());
        game.applySettings();
        game.saveProgress();
        game.switchFeedback(get());
        return;
      }
    }
    if (_row(_rows.length).contains(p)) {
      game.progress
        ..track = (game.progress.track + 1) % GameAudio.tracks.length
        ..music = true;
      game.applySettings();
      game.saveProgress();
      game.uiFeedback();
      return;
    }
    void err(String m) => _note = m;
    if (_row(_rows.length + 2).contains(p) && !game.progress.adsRemoved) {
      game.iap.purchase(Sku.removeAds, () {}, onError: err);
      return;
    }
    if (_row(_rows.length + 3).contains(p)) {
      game.iap.purchase(Sku.hints10, () {}, onError: err);
      return;
    }
    if (_row(_rows.length + 4).contains(p)) {
      game.iap.restore();
      _note = game.iap.available ? 'restoring…' : 'The store is not available right now';
      return;
    }
    if (_row(_rows.length + 1).contains(p)) {
      game.progress.coached = false;
      game.saveProgress();
      game.startGame(0);
    }
  }

  @override
  void goBack() => game.showHome();
}
