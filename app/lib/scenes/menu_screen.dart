// ===== F-6 / C-3: CALM MENU SCREENS (shared frame) =====
// Title bar with a back button, a vertically scrolling content area, taps vs
// drags, and horizontal swipe detection (Zen: swipe for another level). C-3: every menu
// sits on the CalmSky at the player's own hour of the journey (the sky they
// left on the map), with glass keys in the title bar.
import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/painting.dart' show TextPainter;

import '../ui/calm_sky.dart';
import '../ui/candy.dart';
import '../ui/kit.dart';
import '../ui/tapestry.dart';
import '../ui/theme.dart';

abstract class MenuScreen extends Screen {
  MenuScreen(this.title, this.subtitle);
  final String title, subtitle;

  /// Screen y where the scrolling content starts (a screen with a fixed header
  /// part, like the board-style preview, starts it lower).
  double get top => 330 - _up; // Q-2: the header rises on a tall phone, the list starts higher
  final Scroller scroll = Scroller();
  late CandyButton _back;
  CandyButton? _action; // optional title-bar button on the right (e.g. 'Board')
  int? _backPointer;
  Offset? _downAt;
  int? _swipePointer; // E-9: a swipe belongs to the finger that started it
  // the header is looked up each frame (cached), so it follows the board live
  TextPainter get _title => cachedText(title, Fonts.display(88, color: _night ? Palette.white : ink)); // Q-2: bigger
  TextPainter get _sub => cachedText(subtitle,
      Fonts.body(40, color: _night ? Palette.white.withValues(alpha: 0.85) : harmony.inkSoft, weight: 800),
      maxWidth: 860); // Q-2: bigger, one line on most pages // E-10: kept clear of the back key (it ends at x 174, y 216)

  /// The player's hour of the journey (their place on the map).
  /// H-1: past chapter 20 a new day begins every 20 chapters (as the map).
  double get journey {
    final n = game.progress.nextLevel;
    return n < 500 ? (n / 499).clamp(0.0, 1.0) : ((n - 500) / 500) % 1.0;
  }
  bool get _night => nightAt(skyHour(journey)) > 0.5;

  /// Text drawn straight on the sky (labels between cards): ink by day,
  /// white under the night sky of the last chapters.
  Color get onSkyInk => _night ? Palette.white : ink;
  double t = 0;

  /// T-1 (beta): the page blooms out of the key that opened it (Settings).
  GlassBloom? bloom;
  double _up = 0; // Q-2: how far the header rose (tall phones)

  double get contentHeight;
  void paintContent(Canvas canvas); // content coords: y=0 at the top of the list
  void tapContent(Offset p) {} // content coords
  void paintOverlay(Canvas canvas) {} // screen coords, over the list
  void goBack();

  /// G-3: a screen may offer one title-bar button on the right.
  (String, void Function())? get headerAction => null;
  void swipeLeft() {}
  void swipeRight() {}

  Color get ink => harmony.ink;

  /// Whether content between [y0] and [y1] (content coords) is on screen now
  /// (the visible area runs to the real screen bottom, past 1920 on tall phones).
  bool onScreen(double y0, double y1) =>
      y1 >= scroll.offset - 60 && y0 <= scroll.offset + game.visibleDesign.bottom - top + 60;

  @override
  Future<void> onLoad() async {
    _back = CandyButton(
        id: 'back',
        rect: const Rect.fromLTWH(44, 96, 130, 120),
        label: '',
        icon: backIcon,
        tone: Tone.key, // G-2: follows the board (live, in the board editor too)
        look: ButtonLook.soloKey, // C-3: a glass key on the calm sky
        onTap: goBack);
    final a = headerAction;
    if (a != null) {
      _action = CandyButton(
          id: 'action', rect: const Rect.fromLTWH(830, 96, 206, 120), label: a.$1, fontSize: 46, look: ButtonLook.soloKey, onTap: a.$2);
    }
    // tall phones show more than the 1920 design height: scroll to the real bottom
    scroll.max = math.max(0, contentHeight - (game.visibleDesign.bottom - 40 - top));
    addAll([CalmSky(journey: () => journey, scroll: () => scroll.offset * 0.4), PaintLayer(_paint)]);
  }

  @override
  void update(double dt) {
    t += dt;
    if (bloom != null) {
      bloom!.update(dt.clamp(0.0, 1 / 30)); // a slow first frame never skips the bloom
      if (bloom!.done) bloom = null;
    }
    final up = tallUp;
    if (up != _up) {
      _up = up;
      _back.rect = Rect.fromLTWH(44, 96 - up, 130, 120);
      _action?.rect = Rect.fromLTWH(830, 96 - up, 206, 120);
    }
    // E-9: the visible height can change (split screen, a foldable): keep the scroll range right
    scroll.max = math.max(0, contentHeight - (game.visibleDesign.bottom - 40 - top));
    scroll.update(dt);
    _back.update(dt);
    _action?.update(dt);
  }

  @override
  void pointerDown(int pointer, Offset p, double ts) {
    for (final b in [_back, ?_action]) {
      if (b.hit(p) && _backPointer == null) {
        b.down = true;
        _backPointer = pointer;
        game.keyDown();
        return;
      }
    }
    _downAt = p;
    _swipePointer = pointer;
    scroll.down(pointer, p, ts);
  }

  @override
  void pointerMove(int pointer, Offset p, double ts) => scroll.move(pointer, p, ts);

  @override
  void pointerUp(int pointer, Offset p, double ts) {
    if (pointer == _backPointer) {
      _backPointer = null;
      for (final b in [_back, ?_action]) {
        if (!b.down) continue;
        b.down = false;
        if (b.hit(p)) {
          game.uiFeedback();
          b.onTap();
        }
      }
      return;
    }
    final d = pointer == _swipePointer ? _downAt : null;
    if (pointer == _swipePointer) {
      _downAt = null;
      _swipePointer = null;
    }
    final tap = scroll.up(pointer, p, ts);
    if (d != null) {
      final dx = p.dx - d.dx, dy = p.dy - d.dy;
      if (dx.abs() > 140 && dx.abs() > dy.abs() * 2) {
        dx < 0 ? swipeLeft() : swipeRight();
        return;
      }
    }
    if (tap != null && tap.dy > top - 20) tapContent(Offset(tap.dx, tap.dy - top + scroll.offset));
  }

  @override
  void wheel(Offset p, double dy) => scroll.nudge(dy);

  @override
  void pointerCancel(int pointer) {
    scroll.cancel(pointer);
    if (pointer == _swipePointer) {
      _downAt = null;
      _swipePointer = null;
    }
    if (pointer == _backPointer) {
      _back.down = false;
      _action?.down = false;
      _backPointer = null;
    }
  }

  void _paint(Canvas canvas) {
    final v = game.visibleDesign;
    final b = bloom;
    if (b != null) {
      canvas.save();
      b.clip(canvas, v);
    }
    _paintPage(canvas, v);
    if (b != null) {
      canvas.restore();
      b.paint(canvas, v);
    }
  }

  void _paintPage(Canvas canvas, Rect v) {
    canvas.save();
    canvas.clipRect(Rect.fromLTRB(v.left, top - 30, v.right, v.bottom));
    canvas.translate(0, top - scroll.offset);
    paintContent(canvas);
    canvas.restore();
    _title.paint(canvas, Offset(540 - _title.width / 2, 110 - _up));
    _sub.paint(canvas, Offset(540 - _sub.width / 2, 228 - _up));
    _back.render(canvas);
    _action?.render(canvas);
    paintOverlay(canvas);
  }

  @override
  bool onBack() {
    goBack();
    return true;
  }
}
