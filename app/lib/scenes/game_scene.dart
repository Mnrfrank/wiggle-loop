// ===== F-3: GAME SCENE — live play, HUD, escape / trapped banners =====
// All-Live campaign: the snake leaves its den on the first connection and runs
// at the chapter speed while you build ahead of it. Raw pointer events carry
// hardware timestamps (see [PressResolver]); HUD buttons fire on release.
import 'dart:math' as math;
import 'dart:ui';

import 'package:flame/components.dart';
import 'package:flutter/painting.dart' show TextPainter;
import 'package:flutter/services.dart' show HapticFeedback;

import '../board/board_state.dart';
import '../board/level_def.dart';
import '../board/press.dart';
import '../board/snake.dart';
import '../game/wiggle_game.dart';
import '../levels/chapters.dart';
import '../ui/candy.dart';
import '../ui/theme.dart';
import 'board_view.dart';
import 'title_scene.dart' show Backdrop;

class GameScene extends PositionComponent with HasGameReference<WiggleGame> {
  GameScene({this.index = 0}) : super(size: Vector2(kDesignW, kDesignH));

  int index;
  late BoardState board;
  late SnakeRun run;
  late BoardView view;
  final PressResolver<Tile> _press = PressResolver<Tile>();
  late final List<CandyButton> _buttons;
  CandyButton? _pressedButton;
  int? _buttonPointer;
  late _Hud _hud;
  double _shakeUntil = 0, _shakeAmp = 0;

  LevelDef get level => game.table.level(index);

  @override
  Future<void> onLoad() async {
    board = BoardState(level);
    run = SnakeRun(board);
    view = BoardView(board)..run = run;
    CandyButton hud(String id, Rect r, void Function(Canvas, double, Color) icon, void Function() onTap) =>
        CandyButton(id: id, rect: r, label: '', icon: icon, face: Palette.hudBtn, lip: Palette.hudBtnLip,
            textColor: Palette.ink, onTap: onTap);
    _buttons = [
      hud('back', const Rect.fromLTWH(48, 120, 130, 120), backIcon, game.showTitle),
      hud('restart', const Rect.fromLTWH(902, 120, 130, 120), restartIcon, () => _load(index)),
      CandyButton(
          id: 'next',
          rect: const Rect.fromLTWH(560, 1745, 420, 150),
          label: 'NEXT',
          fontSize: 76,
          face: Palette.next,
          lip: Palette.nextLip,
          onTap: () => _load((index + 1) % kLevelCount))
        ..visible = false,
      CandyButton(
          id: 'retry',
          rect: const Rect.fromLTWH(330, 1745, 420, 150),
          label: 'RETRY',
          fontSize: 76,
          onTap: () => _load(index))
        ..visible = false,
      CandyButton(
          id: 'skip',
          rect: const Rect.fromLTWH(800, 1800, 220, 90),
          label: 'skip ›',
          fontSize: 44,
          face: Palette.hudBtn,
          lip: Palette.hudBtnLip,
          textColor: Palette.inkSoft,
          onTap: () => _load((index + 1) % kLevelCount)),
    ];
    _hud = _Hud(this);
    addAll([Backdrop(), view, _hud]);
    game.addTicker(_tick);
  }

  @override
  void onRemove() {
    game.removeTicker(_tick);
    super.onRemove();
  }

  void _load(int i) {
    index = i;
    game.currentLevel = i;
    board = BoardState(level);
    run = SnakeRun(board);
    view.setBoard(board, run);
    _hud.relayout();
    _syncButtons();
  }

  void _syncButtons() {
    final p = run.phase;
    for (final b in _buttons) {
      switch (b.id) {
        case 'next':
          b.visible = p == RunPhase.escaped;
        case 'retry':
          b.visible = p == RunPhase.failed;
        case 'skip':
          b.visible = p == RunPhase.build || p == RunPhase.run;
      }
    }
  }

  // ---- fixed-step logic --------------------------------------------------------
  void _tick(double step) {
    final before = run.phase;
    run.step(step * 1000);
    for (final e in run.events) {
      view.onRunEvent(e);
      switch (e) {
        case StarPicked():
          HapticFeedback.mediumImpact();
        case TileCleared():
          HapticFeedback.selectionClick();
        case Bumped():
          HapticFeedback.heavyImpact();
          _shake(10, 160);
        case Failed():
          HapticFeedback.heavyImpact();
          _shake(26, 420);
        case Escaped():
          HapticFeedback.mediumImpact();
        case KeyPicked():
        case Rested():
      }
    }
    run.events.clear();
    if (run.phase != before) _syncButtons();
  }

  void _shake(double amp, double ms) {
    _shakeAmp = amp;
    _shakeUntil = view.nowMs + ms;
  }

  // ---- input -----------------------------------------------------------------
  void pointerDown(int pointer, Offset p, double timeStampMs) {
    for (final b in _buttons) {
      if (b.hit(p) && _buttonPointer == null) {
        _pressedButton = b..down = true;
        _buttonPointer = pointer;
        return;
      }
    }
    final t = view.cellAt(p);
    if (run.phase == RunPhase.failed) {
      if (view.nowMs > view.failedAt + 500 && t != null) _load(index); // tap the board to retry
      return;
    }
    if (run.phase == RunPhase.escaped) {
      if (view.nowMs > view.escapedAt + 800) _load((index + 1) % kLevelCount);
      return;
    }
    if (t != null && run.wakeIfTapped(t)) return; // poke the coiled snake to send it early
    _press.down(pointer, t, timeStampMs, nowMs: view.nowMs);
  }

  void pointerUp(int pointer, Offset p, double timeStampMs) {
    if (pointer == _buttonPointer) {
      final b = _pressedButton!..down = false;
      _pressedButton = null;
      _buttonPointer = null;
      if (b.hit(p)) {
        HapticFeedback.selectionClick();
        b.onTap();
      }
      return;
    }
    final (t, turns) = _press.up(pointer, view.cellAt(p), timeStampMs);
    if (t != null && turns != 0) _rotate(t, turns);
  }

  void pointerCancel(int pointer) {
    if (pointer == _buttonPointer) {
      _pressedButton?.down = false;
      _pressedButton = null;
      _buttonPointer = null;
    }
    _press.cancel(pointer);
  }

  void _rotate(Tile t, int turns) {
    if (run.phase == RunPhase.escaped || run.phase == RunPhase.failed) return;
    final (r, fresh) = board.rotate(t, turns, view.nowMs, view.renderTurns(t));
    if (r != RotateResult.rotated) {
      HapticFeedback.heavyImpact();
      return;
    }
    HapticFeedback.selectionClick();
    if (fresh.isNotEmpty) {
      HapticFeedback.lightImpact();
      view.onFreshJoints(fresh);
    }
  }

  @override
  void update(double dt) {
    final hold = _press.tick(view.nowMs);
    if (hold != null) _rotate(hold, -1);
    for (final b in _buttons) {
      b.update(dt);
    }
    final k = view.nowMs < _shakeUntil ? (_shakeUntil - view.nowMs) / 420 : 0.0;
    view.position = Vector2(kBoardX + math.sin(view.nowMs * 0.09) * _shakeAmp * k, kBoardY);
  }

  List<CandyButton> get buttons => _buttons;
}

/// Titles, hints, star slots, the end banners and the buttons.
class _Hud extends Component {
  _Hud(this.scene) {
    relayout();
  }

  final GameScene scene;
  late TextPainter _title, _sub, _escaped, _trapped, _trappedSub, _tapNext;
  late List<TextPainter> _hints;

  void relayout() {
    final l = scene.level;
    final finale = l.meta?.picture ?? false;
    _title = textPainter(finale ? 'Chapter ${l.chapter} · Finale' : 'Chapter ${l.chapter} · Level ${l.level}',
        Fonts.display(64, color: Palette.ink));
    _sub = textPainter('${l.painting}  ·  ${l.grid}×${l.grid}  ·  ${l.speed}s per tile', Fonts.body(38, color: Palette.inkSoft));
    _hints = [for (final h in l.hints) textPainter(plainCopy(h), Fonts.body(42, color: Palette.ink), maxWidth: 960)];
    _escaped = textPainter('Escaped!', Fonts.display(84, color: Palette.ink));
    _tapNext = textPainter('tap anywhere for the next level', Fonts.body(34, color: Palette.inkSoft));
    _trapped = textPainter('Trapped!', Fonts.display(84, color: Palette.ink));
    _trappedSub = textPainter('tap the board to try again', Fonts.body(36, color: Palette.inkSoft));
  }

  void _card(Canvas canvas, double age, void Function(Canvas) body, {double h = 160}) {
    final k = _backOut(math.min(1, age / 380));
    canvas.save();
    canvas.translate(540, 1652);
    canvas.scale(0.6 + 0.4 * k, 0.6 + 0.4 * k);
    final card = RRect.fromRectAndRadius(Rect.fromLTRB(-470, -h / 2, 470, h / 2), const Radius.circular(48));
    canvas.drawRRect(card.shift(const Offset(0, 14)), Paint()..color = Palette.hudBtnLip);
    canvas.drawRRect(card, Paint()..color = Palette.banner);
    body(canvas);
    canvas.restore();
  }

  @override
  void render(Canvas canvas) {
    final v = scene.view, run = scene.run;
    _title.paint(canvas, Offset(540 - _title.width / 2, 140));
    _sub.paint(canvas, Offset(540 - _sub.width / 2, 222));
    for (var i = 0; i < 3; i++) {
      final c = BoardView.starSlot(i) + const Offset(kBoardX, kBoardY);
      final got = i < run.starsCollected;
      final landed = got && !v.flyers.any((f) => f.slot == i);
      final sp = starPath(landed ? 40 : 34).shift(c);
      if (landed) {
        canvas.drawPath(sp.shift(const Offset(0, 5)), Paint()..color = Palette.starLip);
        canvas.drawPath(sp, Paint()..color = Palette.star);
      } else {
        canvas.drawPath(sp, Paint()..color = Palette.white.withValues(alpha: 0.6));
      }
      canvas.drawPath(sp, Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 5
        ..strokeJoin = StrokeJoin.round
        ..color = Palette.ink.withValues(alpha: landed ? 0.9 : 0.5));
    }
    switch (run.phase) {
      case RunPhase.build:
      case RunPhase.run:
        var y = 1590.0;
        for (final h in _hints) {
          h.paint(canvas, Offset(540 - h.width / 2, y));
          y += h.height + 8;
        }
      case RunPhase.escaped:
        final age = v.nowMs - v.escapedAt - 500;
        if (age > 0) {
          _card(canvas, age, (c) {
            _escaped.paint(c, Offset(-420, -_escaped.height / 2 - 18));
            _tapNext.paint(c, Offset(-420, 34));
            for (var i = 0; i < 3; i++) {
              final pp = (age - 150 - i * 170) / 260;
              final sc = pp <= 0 ? 0.001 : pp < 1 ? 1 + 0.35 * math.sin(pp * math.pi) : 1.0;
              final sp = starPath(44 * sc).shift(Offset(190 + i * 100.0, -4));
              final got = i < run.starsCollected;
              c.drawPath(sp, Paint()..color = got ? Palette.star : Palette.white);
              c.drawPath(sp, Paint()
                ..style = PaintingStyle.stroke
                ..strokeWidth = 5
                ..strokeJoin = StrokeJoin.round
                ..color = Palette.ink.withValues(alpha: got ? 0.9 : 0.35));
            }
          });
        }
      case RunPhase.failed:
        final age = v.nowMs - v.failedAt - 400;
        if (age > 0) {
          _card(canvas, age, (c) {
            _trapped.paint(c, Offset(-_trapped.width / 2, -_trapped.height / 2 - 22));
            _trappedSub.paint(c, Offset(-_trappedSub.width / 2, 34));
          });
        }
    }
    for (final b in scene.buttons) {
      b.render(canvas, pulse: b.id == 'next' ? math.sin(v.nowMs / 260) * 0.03 : 0);
    }
  }

  static double _backOut(double t) {
    const c1 = 1.70158, c3 = c1 + 1;
    final u = t - 1;
    return 1 + c3 * u * u * u + c1 * u * u;
  }
}
