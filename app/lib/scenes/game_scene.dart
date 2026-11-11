// ===== F-2: GAME SCENE — HUD, input, route-closed banner =====
// Plays the reference fixtures (F-3 brings the snake and the full 500 levels).
// Input arrives as raw pointer events with hardware timestamps (see
// [PressResolver]); HUD buttons fire on release inside their rect.
import 'dart:math' as math;
import 'dart:ui';

import 'package:flame/components.dart';
import 'package:flutter/painting.dart' show TextPainter;
import 'package:flutter/services.dart' show HapticFeedback;

import '../board/board_state.dart';
import '../board/level_def.dart';
import '../board/press.dart';
import '../game/wiggle_game.dart';
import '../ui/candy.dart';
import '../ui/theme.dart';
import 'board_view.dart';
import 'title_scene.dart' show Backdrop;

class GameScene extends PositionComponent with HasGameReference<WiggleGame> {
  GameScene(this.levels, {this.index = 0}) : super(size: Vector2(kDesignW, kDesignH));

  final List<LevelDef> levels;
  int index;
  late BoardState board;
  late BoardView view;
  final PressResolver<Tile> _press = PressResolver<Tile>();
  late final List<CandyButton> _buttons;
  CandyButton? _pressedButton;
  int? _buttonPointer;
  late _Hud _hud;
  double _solvedAt = -1;

  LevelDef get level => levels[index];

  @override
  Future<void> onLoad() async {
    board = BoardState(level);
    view = BoardView(board);
    _buttons = [
      CandyButton(
          id: 'back',
          rect: const Rect.fromLTWH(48, 120, 130, 120),
          label: '',
          icon: backIcon,
          face: Palette.hudBtn,
          lip: Palette.hudBtnLip,
          textColor: Palette.ink,
          onTap: game.showTitle),
      CandyButton(
          id: 'restart',
          rect: const Rect.fromLTWH(902, 120, 130, 120),
          label: '',
          icon: restartIcon,
          face: Palette.hudBtn,
          lip: Palette.hudBtnLip,
          textColor: Palette.ink,
          onTap: () => _load(index)),
      CandyButton(
          id: 'next',
          rect: const Rect.fromLTWH(340, 1745, 400, 150),
          label: 'NEXT',
          fontSize: 76,
          face: Palette.next,
          lip: Palette.nextLip,
          onTap: () => _load((index + 1) % levels.length))
        ..visible = false,
      CandyButton(
          id: 'skip',
          rect: const Rect.fromLTWH(800, 1800, 220, 90),
          label: 'skip ›',
          fontSize: 44,
          face: Palette.hudBtn,
          lip: Palette.hudBtnLip,
          textColor: Palette.inkSoft,
          onTap: () => _load((index + 1) % levels.length)),
    ];
    _hud = _Hud(this);
    addAll([Backdrop(), view, _hud]);
  }

  void _load(int i) {
    index = i;
    board = BoardState(level);
    view.setBoard(board);
    _solvedAt = -1;
    _hud.relayout();
    _syncButtons();
  }

  void _syncButtons() {
    final solved = board.solved;
    for (final b in _buttons) {
      if (b.id == 'next') b.visible = solved;
      if (b.id == 'skip') b.visible = !solved;
    }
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
    if (board.solved) return; // route closed: the board rests until NEXT
    _press.down(pointer, view.cellAt(p), timeStampMs, nowMs: view.nowMs);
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
    if (board.solved) return;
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
    if (board.solved) {
      _solvedAt = view.nowMs;
      HapticFeedback.mediumImpact();
    }
    _syncButtons();
  }

  @override
  void update(double dt) {
    final hold = _press.tick(view.nowMs);
    if (hold != null) _rotate(hold, -1);
    for (final b in _buttons) {
      b.update(dt);
    }
  }

  double get solvedAge => _solvedAt < 0 ? -1 : view.nowMs - _solvedAt;
  List<CandyButton> get buttons => _buttons;
}

/// Titles, hints, the solved banner and the buttons (drawn above the board).
class _Hud extends Component {
  _Hud(this.scene) {
    relayout();
  }

  final GameScene scene;
  late TextPainter _title, _sub, _banner, _bannerSub;
  late List<TextPainter> _hints;

  void relayout() {
    final l = scene.level;
    _title = textPainter('Chapter ${l.chapter} · Level ${l.level}', Fonts.display(64, color: Palette.ink));
    _sub = textPainter('${l.painting}  ·  ${l.grid}×${l.grid}', Fonts.body(40, color: Palette.inkSoft));
    _hints = [for (final h in l.hints) textPainter(plainCopy(h), Fonts.body(42, color: Palette.ink), maxWidth: 960)];
    _banner = textPainter('Route closed!', Fonts.display(84, color: Palette.ink));
    _bannerSub = textPainter('the snake arrives in F-3', Fonts.body(38, color: Palette.inkSoft));
  }

  @override
  void render(Canvas canvas) {
    _title.paint(canvas, Offset(540 - _title.width / 2, 140));
    _sub.paint(canvas, Offset(540 - _sub.width / 2, 222));
    // three star slots (stars are earned by the snake in F-3)
    for (var i = 0; i < 3; i++) {
      final sp = starPath(34).shift(Offset(450 + i * 90.0, 350));
      canvas.drawPath(sp, Paint()..color = Palette.white.withValues(alpha: 0.6));
      canvas.drawPath(sp, Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 5
        ..strokeJoin = StrokeJoin.round
        ..color = Palette.ink.withValues(alpha: 0.5));
    }
    final age = scene.solvedAge;
    if (age < 0) {
      var y = 1590.0;
      for (final h in _hints) {
        h.paint(canvas, Offset(540 - h.width / 2, y));
        y += h.height + 8;
      }
    } else {
      final k = Curves.backOut(math.min(1, age / 380));
      canvas.save();
      canvas.translate(540, 1652);
      canvas.scale(0.6 + 0.4 * k, 0.6 + 0.4 * k);
      final card = RRect.fromRectAndRadius(const Rect.fromLTRB(-420, -76, 420, 76), const Radius.circular(48));
      canvas.drawRRect(card.shift(const Offset(0, 14)), Paint()..color = Palette.hudBtnLip);
      canvas.drawRRect(card, Paint()..color = Palette.banner);
      _banner.paint(canvas, Offset(-_banner.width / 2, -66));
      _bannerSub.paint(canvas, Offset(-_bannerSub.width / 2, 24));
      canvas.restore();
    }
    for (final b in scene.buttons) {
      b.render(canvas, pulse: b.id == 'next' ? math.sin(scene.view.nowMs / 260) * 0.03 : 0);
    }
  }
}

abstract final class Curves {
  static double backOut(double t) {
    const c1 = 1.70158, c3 = c1 + 1;
    final u = t - 1;
    return 1 + c3 * u * u * u + c1 * u * u;
  }
}
