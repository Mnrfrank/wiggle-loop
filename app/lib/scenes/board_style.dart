// ===== U-1: WORLDS (was the G-3 board look editor) =====
// "Choose your world": a live board at the top (a real level, the snake
// running round it on a loop, in front of the world's own scenery) and, below,
// one card per world — Day, Night, Black & White, then Desert and Rainy, which
// open later (stars). A tap on an open world dresses the whole game at once
// (board, pieces, snake, scenery, menus) and is saved.
import 'dart:ui';

import 'package:flame/components.dart' show Vector2;
import 'package:flutter/services.dart' show HapticFeedback;

import '../board/board_state.dart';
import '../board/snake.dart';
import '../meta/board_theme.dart';
import '../ui/backdrop.dart' show paintSceneryWindow;
import '../ui/candy.dart';
import '../ui/glass.dart';
import '../ui/kit.dart';
import '../ui/theme.dart';
import 'board_view.dart';
import 'menu_screen.dart';

class BoardStyleScene extends MenuScreen {
  BoardStyleScene() : super('Worlds', 'The whole game follows the world you pick');

  @override
  String get id => 'boardstyle';

  // the live preview sits under the title; the worlds scroll below it
  static const double _pvScale = 0.5, _pvY = 300;
  @override
  double get top => _pvY + kBoardPx * _pvScale + 70;

  late BoardView _view;
  late BoardState _board;
  late SnakeRun _run;
  double _again = -1; // seconds until the preview starts its next lap

  BoardStyle get _style => game.progress.board;
  BoardTheme get _theme => game.boardTheme;

  @override
  Future<void> onLoad() async {
    await super.onLoad();
    _board = BoardState(game.table.level(6));
    _view = BoardView(_board)
      ..scale = Vector2.all(_pvScale)
      ..position = Vector2(540 - kBoardPx * _pvScale / 2, _pvY)
      ..priority = 2;
    add(_view);
    // the world's own scenery, behind the live board
    add(PaintLayer((c) => paintSceneryWindow(c, const Rect.fromLTRB(232, 272, 848, 812), _theme.world))..priority = 1);
    _restart();
  }

  void _restart() {
    _board = BoardState(game.table.level(6))..applySolution();
    _run = SnakeRun(_board);
    _view.setBoard(_board, _run);
    _again = -1;
  }

  @override
  void update(double dt) {
    super.update(dt);
    // the preview plays itself: the snake runs the route, lights it, starts over
    // E-9: a long background break comes back as one huge dt — step at most 0.1 s
    for (var left = dt.clamp(0.0, 0.1) * 1000; left > 0; left -= 1000 / 120) {
      _run.step(left < 1000 / 120 ? left : 1000 / 120);
      if (_run.resting) _run.resting = false;
    }
    for (final e in _run.events) {
      _view.onRunEvent(e);
    }
    _run.events.clear();
    if (_run.phase == RunPhase.escaped || _run.phase == RunPhase.failed) {
      if (_again < 0) _again = 2.2;
      _again -= dt;
      if (_again <= 0) _restart();
    }
  }

  // ---- layout (content coordinates) ------------------------------------------
  static const double _cardH = 236, _gap = 30;
  Rect _card(int i) => Rect.fromLTWH(40, 20 + i * (_cardH + _gap), 1000, _cardH);

  @override
  double get contentHeight => 20 + GameWorld.values.length * (_cardH + _gap) + 120;

  /// U-1: whether world [w] can be picked now (built, and its stars reached).
  bool open(GameWorld w) => w.built && game.progress.totalStars >= w.unlockStars;

  @override
  void paintContent(Canvas canvas) {
    for (var i = 0; i < GameWorld.values.length; i++) {
      final w = GameWorld.values[i];
      final r = _card(i);
      if (!onScreen(r.top, r.bottom)) continue;
      final on = _theme.world == w, can = open(w);
      frostCard(canvas, r, radius: 44, alpha: on ? 0.95 : 0.8);
      final win = Rect.fromLTWH(r.left + 20, r.top + 20, 300, r.height - 40);
      paintSceneryWindow(canvas, win, w);
      if (!can) canvas.drawRRect(RRect.fromRectAndRadius(win, const Radius.circular(44)), Paint()..color = const Color(0x66000000));
      final name = cachedText(w.label, Fonts.display(52, color: harmony.ink));
      name.paint(canvas, Offset(win.right + 34, r.top + 40));
      final blurb = cachedText(w.blurb, Fonts.body(30, color: harmony.inkSoft, weight: 800), maxWidth: 600);
      blurb.paint(canvas, Offset(win.right + 34, r.top + 108));
      final String? state = on
          ? null
          : !w.built
              ? 'Coming soon · opens at ${w.unlockStars} stars'
              : !can
                  ? 'Opens at ${w.unlockStars} stars · you have ${game.progress.totalStars}'
                  : null;
      if (state != null) {
        final st = cachedText(state, Fonts.body(28, color: harmony.accentInk, weight: 900), maxWidth: 600);
        st.paint(canvas, Offset(win.right + 34, r.bottom - 58));
      }
      if (!can) {
        canvas.save();
        canvas.translate(win.center.dx, win.center.dy);
        Icons2.lock(canvas, 70, Palette.white);
        canvas.restore();
      }
      if (on) {
        // the chosen world: a thick ink ring and a tick (shape, not colour)
        canvas.drawRRect(RRect.fromRectAndRadius(r.deflate(3), const Radius.circular(41)), Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 6
          ..color = harmony.ink);
        final o = Offset(r.right - 44, r.top + 44);
        canvas.drawCircle(o, 28, Paint()..color = harmony.ink);
        canvas.save();
        canvas.translate(o.dx, o.dy);
        Icons2.check(canvas, 38, Palette.white);
        canvas.restore();
      }
    }
  }

  String? _note;
  double _noteAt = -10;

  @override
  void paintOverlay(Canvas canvas) {
    final n = _note;
    if (n == null || t - _noteAt > 2.5) return;
    final tx = cachedText(n, Fonts.body(32, color: Palette.white, weight: 900), maxWidth: 860);
    final r = Rect.fromCenter(center: Offset(540, game.visibleDesign.bottom - 140), width: tx.width + 64, height: tx.height + 36);
    glassRect(canvas, r, radius: r.height / 2, lift: 6);
    tx.paint(canvas, r.center - Offset(tx.width / 2, tx.height / 2));
  }

  @override
  void tapContent(Offset p) {
    for (var i = 0; i < GameWorld.values.length; i++) {
      if (!_card(i).inflate(8).contains(p)) continue;
      final w = GameWorld.values[i];
      if (!open(w)) {
        _note = w.built ? '${w.label} opens at ${w.unlockStars} stars' : '${w.label} is on its way — it opens at ${w.unlockStars} stars';
        _noteAt = t;
        game.haptic(HapticFeedback.lightImpact);
        game.audio.play('sfx_locked');
        return;
      }
      if (_theme.world == w) return;
      _style.pick(w.name);
      // the world brings its own music (Day: Meadow, Night: Night, Black & White: Still)
      game.progress.track = switch (w) { GameWorld.night => 2, GameWorld.mono || GameWorld.rain => 3, GameWorld.desert => 1, _ => 0 };
      game.applySettings();
      game.boardStyleChanged();
      game.haptic(HapticFeedback.mediumImpact);
      game.audio.play('sfx_chime3');
      _restart();
      return;
    }
  }

  @override
  void goBack() => game.goBackFrom(id); // E-1: back to the page that opened it
}
