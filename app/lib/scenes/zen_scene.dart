// ===== C-4: ZEN — a calm page, a random level =====
// Zen is free play: no chapters, every level open, a random one each time from
// the pool of 1000 (500 campaign + 500 Zen-only). The page sits on the CalmSky
// held at a warm dusk: a frosted window shows the level you will get, as you
// will get it (scrambled, the snake resting in its den), size chips narrow the pool (Any · 5×5 ·
// 6×6 · 7×7 · 8×8), PLAY starts it and "Another" (or a swipe left) draws a
// new one. Levels finished in Zen are counted; unfinished ones come up first.
import 'dart:ui';

import 'package:flame/components.dart' show Vector2;

import '../board/board_state.dart';
import '../board/snake.dart';
import '../levels/chapters.dart';
import '../meta/zen.dart';
import '../ui/candy.dart';
import '../ui/glass.dart';
import '../ui/theme.dart';
import 'board_view.dart';
import 'menu_screen.dart';

/// The hour of the calm sky Zen lives at (warm dusk, between golden and violet).
const double kZenHour = 0.7;

class ZenScene extends MenuScreen {
  ZenScene() : super('Zen', 'A random level · the snake waits for you');

  @override
  String get id => 'zen';
  @override
  double get journey => kZenHour;

  // layout (screen coords)
  static const Rect _window = Rect.fromLTWH(150, 330, 780, 780);
  static const double _pvScale = 700 / kBoardPx;
  static const double _chipY = 1236, _btnY = 1380;
  static const _sizes = [0, 5, 6, 7, 8];
  Rect _chip(int i) => Rect.fromLTWH(88 + i * 184.0, _chipY, 168, 88);

  late int pick;
  late BoardView _view;
  late BoardState _board;
  late SnakeRun _run;
  late CandyButton _play, _another;
  CandyButton? _down;
  int? _downPointer; // E-9: only the finger that pressed a key can release it

  @override
  double get contentHeight => 1300; // a still page: everything fits

  @override
  Future<void> onLoad() async {
    await super.onLoad();
    pick = game.nextZen();
    _board = BoardState(game.table.zenPool(pick)); // E-9: made once (it was built twice)
    _run = SnakeRun(_board, zen: true);
    _view = BoardView(_board)
      ..scale = Vector2.all(_pvScale)
      ..position = Vector2(_window.left + 40, _window.top + 40)
      ..priority = 2;
    add(_view);
    _play = CandyButton(id: 'zplay', rect: const Rect.fromLTWH(170, _btnY, 480, 150), label: 'PLAY', fontSize: 72,
        onTap: () => game.startGame(pick, zen: true));
    _another = CandyButton(id: 'another', rect: const Rect.fromLTWH(676, _btnY + 10, 234, 130), label: 'Another', fontSize: 42,
        look: ButtonLook.soloKey, onTap: _shuffle);
    _view.setBoard(_board, _run);
    _view.refreshTheme();
  }

  void _preview() {
    // the puzzle as you will get it: scrambled, the snake resting in its den
    // (a solved preview would give the answer away)
    _board = BoardState(game.table.zenPool(pick));
    _run = SnakeRun(_board, zen: true);
    _view.setBoard(_board, _run);
    _view.refreshTheme();
  }

  void _shuffle() {
    pick = game.nextZen(not: pick);
    _preview();
  }

  @override
  void update(double dt) {
    super.update(dt);
    _play.update(dt);
    _another.update(dt);
    // the Zen snake waits in its den (it only sets off on a closed route)
    _run.step(dt.clamp(0.0, 0.1) * 1000); // E-9: no huge step after a background break
    _run.events.clear();
  }

  // ---- drawing (behind the preview: the frosted window; over it: the rest) ----
  @override
  void paintContent(Canvas canvas) {
    canvas.save();
    canvas.translate(0, scroll.offset - top); // this page draws in screen coords
    frostCard(canvas, _window, radius: 64, alpha: 0.5);
    canvas.restore();
  }

  @override
  void paintOverlay(Canvas canvas) {
    final def = game.table.zenPool(pick);
    final own = pick >= kLevelCount;
    final cap = cachedText(own ? 'Zen level ${pick - kLevelCount + 1}' : 'Level ${pick + 1} · ${kChapters[pick ~/ kLevelsPerChapter].painting}',
        Fonts.display(52, color: onSkyInk));
    cap.paint(canvas, Offset(540 - cap.width / 2, 1124));
    final sub = cachedText('${def.grid}×${def.grid}${own ? ' · made for Zen' : ''}${game.progress.zenPlayed.contains(pick) ? ' · finished before' : ''}',
        Fonts.body(32, color: onSkyInk.withValues(alpha: 0.75), weight: 800));
    sub.paint(canvas, Offset(540 - sub.width / 2, 1184));
    for (var i = 0; i < _sizes.length; i++) {
      final r = _chip(i);
      final on = game.progress.zenSize == _sizes[i];
      final rr = RRect.fromRectAndRadius(r, const Radius.circular(44));
      canvas.drawRRect(rr.shift(const Offset(0, 5)), Paint()..color = harmony.ink.withValues(alpha: 0.12));
      canvas.drawRRect(rr, Paint()..color = on ? harmony.next : harmony.card.withValues(alpha: 0.75));
      canvas.drawRRect(rr.deflate(1.5), Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..color = Palette.white.withValues(alpha: 0.8));
      final t = cachedText(_sizes[i] == 0 ? 'Any' : '${_sizes[i]}×${_sizes[i]}', Fonts.display(40, color: on ? harmony.nextText : harmony.ink));
      t.paint(canvas, r.center - Offset(t.width / 2, t.height / 2 + 2));
    }
    _play.render(canvas);
    _another.render(canvas);
    final n = game.progress.zenPlayed.length;
    final foot = cachedText('$kZenPool levels · $n finished in Zen', Fonts.body(32, color: onSkyInk.withValues(alpha: 0.8), weight: 800));
    foot.paint(canvas, Offset(540 - foot.width / 2, 1590));
  }

  // ---- input -----------------------------------------------------------------
  @override
  void pointerDown(int pointer, Offset p, double ts) {
    for (final b in [_play, _another]) {
      if (b.hit(p) && _down == null) {
        _down = b..down = true;
        _downPointer = pointer;
        game.keyDown();
        return;
      }
    }
    super.pointerDown(pointer, p, ts);
  }

  @override
  void pointerUp(int pointer, Offset p, double ts) {
    final b = _down;
    if (b != null) {
      if (pointer != _downPointer) return; // a second finger lifting
      _down = null;
      _downPointer = null;
      b.down = false;
      if (b.hit(p)) {
        game.uiFeedback();
        b.onTap();
      }
      return;
    }
    super.pointerUp(pointer, p, ts);
  }

  @override
  void pointerCancel(int pointer) {
    if (pointer == _downPointer) {
      _down?.down = false; // E-9: a cancelled touch never leaves a key held down
      _down = null;
      _downPointer = null;
      return;
    }
    super.pointerCancel(pointer);
  }

  @override
  void tapContent(Offset p) {
    final s = p.translate(0, top - scroll.offset); // back to screen coords
    for (var i = 0; i < _sizes.length; i++) {
      if (_chip(i).inflate(10).contains(s)) {
        game.progress.zenSize = _sizes[i];
        game.saveProgress();
        game.switchFeedback(true);
        if (_sizes[i] != 0 && zenGrid(pick) != _sizes[i]) _shuffle();
        return;
      }
    }
    if (_window.contains(s)) game.startGame(pick, zen: true); // the window itself opens the level
  }

  @override
  void swipeLeft() {
    game.uiFeedback();
    _shuffle();
  }

  @override
  void swipeRight() => game.showGallery();

  // E-1: back (the arrow key and the system button) returns to the page Zen
  // was opened from — Home, or the gallery it was swiped to from
  @override
  void goBack() => game.showHome(); // P-5: the Zen key always goes home (the owner's bug report)
}
