// ===== G-3: BOARD STYLE EDITOR =====
// "Make the board yours": a live board at the top (a real level, the snake
// running round it on a loop) and, below, the ready-made themes, the track's
// texture, a colour row for the tray, tiles, track and joined track, the
// scenery and the glow. Every tap repaints the preview and is saved at once.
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
  BoardStyleScene() : super('Board look', 'Pick a theme, then make it yours');

  @override
  String get id => 'boardstyle';

  // the live preview sits under the title; the options scroll below it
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
    // N-1: the chosen background, behind the live board
    add(PaintLayer((c) => paintSceneryWindow(c, const Rect.fromLTRB(232, 272, 848, 812), _theme.scenery))..priority = 1);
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

  void _changed() {
    game.boardStyleChanged();
    game.haptic(HapticFeedback.selectionClick);
    game.uiFeedback();
  }

  // ---- layout (content coordinates) ------------------------------------------
  static const _labels = ['Theme', 'Track texture', 'Tray', 'Tiles', 'Track', 'Joined track', 'Background'];
  static const double _presetY = 56, _presetH = 250;
  static const double _lookY = 390, _chipH = 104;
  static const List<String> _rows = ['tray', 'tile', 'off', 'lit'];
  static double _rowLabelY(int i) => 530 + i * 170.0;
  static double _rowY(int i) => _rowLabelY(i) + 104;
  static const double _sceneLabelY = 1210, _sceneY = 1264;
  static const double _resetY = 1420;

  @override
  double get contentHeight => _resetY + 200;

  // L-1 / M-1: six themes / textures in a row (Candy, Glass, Clay, Stone, Classic, Real)
  // S-1: the row of looks shares the width (seven in beta, with Neon)
  double get _presetStep => 1002 / boardThemes.length;
  Rect _preset(int i) => Rect.fromLTWH(40 + i * _presetStep, _presetY, _presetStep - 8, _presetH);
  Rect _look(int i) => Rect.fromLTWH(40 + i * 167.0, _lookY, 159, _chipH);
  Offset _swatch(int row, int i) => Offset(50 + 61 + i * 122.0, _rowY(row));
  Rect _scene(int i) => Rect.fromLTWH(40 + i * 167.0, _sceneY, 159, _chipH);
  Rect get _glowChip => Rect.fromLTWH(708, _sceneY, 332, _chipH);
  Rect get _reset => Rect.fromLTWH(290, _resetY, 500, 120);

  Color _rowColour(String k) => switch (k) {
        'tray' => _theme.tray,
        'tile' => _theme.tile,
        'off' => _theme.off,
        _ => _theme.lit,
      };

  void _setRow(String k, Color c) {
    switch (k) {
      case 'tray':
        _style.tray = c;
      case 'tile':
        _style.tile = c;
      case 'off':
        _style.off = c;
      default:
        _style.lit = c;
    }
  }

  @override
  void paintContent(Canvas canvas) {
    final th = _theme;
    void label(String t, double y) => cachedText(t, Fonts.display(46, color: onSkyInk)).paint(canvas, Offset(56, y));

    // themes
    label(_labels[0], 0);
    for (var i = 0; i < boardThemes.length; i++) {
      final p = boardThemes[i];
      final r = _preset(i);
      final on = _style.base == p.id;
      _card(canvas, r, on);
      _mini(canvas, Rect.fromLTWH(r.left + 22, r.top + 20, r.width - 44, 148), p);
      final n = cachedText(p.name, Fonts.display(36, color: harmony.ink));
      final ns = (r.width - 16) / n.width < 1 ? (r.width - 16) / n.width : 1.0; // S-1: never wider than its card
      canvas.save();
      canvas.translate(r.center.dx, r.bottom - 66);
      canvas.scale(ns);
      n.paint(canvas, Offset(-n.width / 2, 0));
      canvas.restore();
    }
    if (_style.customised) {
      final t = cachedText('your own mix on ${themeById(_style.base).name}', Fonts.body(30, color: onSkyInk.withValues(alpha: 0.75), weight: 800));
      t.paint(canvas, Offset(1030 - t.width, 10));
    }

    // texture
    label(_labels[1], _lookY - 52);
    for (var i = 0; i < TubeLook.values.length; i++) {
      final l = TubeLook.values[i];
      _chip(canvas, _look(i), l.label, th.look == l);
    }

    // colour rows (N-1: a row this look's pieces don't wear is shown faded,
    // with a note — it still tints the menus)
    for (var row = 0; row < _rows.length; row++) {
      label(_labels[2 + row], _rowLabelY(row));
      final worn = th.paints(_rows[row]);
      if (!worn) {
        final n = cachedText(th.photoreal ? 'real materials: menus only' : '${th.look.label} keeps its own: menus only',
            Fonts.body(28, color: onSkyInk.withValues(alpha: 0.75), weight: 800));
        n.paint(canvas, Offset(1030 - n.width, _rowLabelY(row) + 12));
        canvas.saveLayer(Rect.fromLTWH(0, _rowY(row) - 70, 1080, 140), Paint()..color = const Color(0x73000000));
      }
      final cur = _rowColour(_rows[row]);
      final sw = kThemeSwatches[_rows[row]]!;
      for (var i = 0; i < sw.length; i++) {
        _swatchDot(canvas, _swatch(row, i), sw[i], sw[i].toARGB32() == cur.toARGB32());
      }
      if (!worn) canvas.restore();
    }

    // scenery + glow
    label(_labels[6], _sceneLabelY);
    for (var i = 0; i < Scenery.values.length; i++) {
      _chip(canvas, _scene(i), Scenery.values[i].label, th.scenery == Scenery.values[i]);
    }
    _chip(canvas, _glowChip, th.glow ? 'Glow: on' : 'Glow: off', th.glow);

    // reset
    final rr = _reset;
    frostCard(canvas, rr, radius: 60, alpha: 0.85);
    final t = cachedText(_style.customised ? 'Back to ${themeById(_style.base).name}' : 'Theme as made', Fonts.display(44, color: harmony.ink));
    t.paint(canvas, rr.center - Offset(t.width / 2, t.height / 2 + 4));
  }

  /// A white card; the chosen one gets a thick ink ring and a tick (shape, not colour).
  void _card(Canvas c, Rect r, bool on) {
    frostCard(c, r, radius: 34, alpha: on ? 0.95 : 0.74);
    if (on) {
      c.drawRRect(RRect.fromRectAndRadius(r.deflate(3), const Radius.circular(31)), Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 6
        ..color = harmony.ink);
      final o = Offset(r.right - 30, r.top + 30);
      c.drawCircle(o, 22, Paint()..color = harmony.ink);
      c.save();
      c.translate(o.dx, o.dy);
      Icons2.check(c, 30, Palette.white);
      c.restore();
    }
  }

  void _chip(Canvas c, Rect r, String text, bool on) {
    // C-3: a calm pill — solid ink when chosen, milky glass when not
    final pill = RRect.fromRectAndRadius(r, Radius.circular(r.height / 2));
    c.drawRRect(pill.shift(const Offset(0, 5)), Paint()..color = harmony.ink.withValues(alpha: 0.12));
    c.drawRRect(pill, Paint()..color = on ? harmony.ink : harmony.card.withValues(alpha: 0.8));
    c.drawRRect(pill.deflate(1.5), Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3
      ..color = Palette.white.withValues(alpha: on ? 0.25 : 0.85));
    final t = cachedText(text, Fonts.display(34, color: on ? Palette.white : harmony.ink));
    t.paint(c, r.center - Offset(t.width / 2, t.height / 2 + 3));
  }

  void _swatchDot(Canvas c, Offset o, Color col, bool on) {
    c.drawCircle(o.translate(0, 6), 44, Paint()..color = const Color(0x33000000));
    if (on) c.drawCircle(o, 52, Paint()..color = harmony.ink);
    c.drawCircle(o, 44, Paint()..color = Palette.white);
    c.drawCircle(o, 38, Paint()..color = col);
    if (on) {
      final light = col.computeLuminance() > 0.45;
      c.save();
      c.translate(o.dx, o.dy);
      Icons2.check(c, 40, light ? harmony.ink : Palette.white);
      c.restore();
    }
  }

  /// A thumbnail of a theme: its tray, two tiles, a pipe and a joined pipe.
  void _mini(Canvas c, Rect r, BoardTheme p) {
    final rr = RRect.fromRectAndRadius(r, const Radius.circular(22));
    c.drawRRect(rr.shift(const Offset(0, 6)), Paint()..color = p.trayLip);
    c.drawRRect(rr, Paint()..color = p.tray);
    final tw = (r.width - 36) / 2;
    for (var k = 0; k < 2; k++) {
      final t = Rect.fromLTWH(r.left + 12 + k * (tw + 12), r.top + 14, tw, r.height - 28);
      final glass = p.look == TubeLook.glass;
      c.drawRRect(RRect.fromRectAndRadius(t, const Radius.circular(16)), Paint()..color = glass ? p.tile.withValues(alpha: 0.25) : p.tile);
      if (glass) {
        c.drawRRect(RRect.fromRectAndRadius(t.deflate(1), const Radius.circular(16)), Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..color = Palette.white.withValues(alpha: 0.5));
      }
      final col = k == 0 ? p.off : p.lit;
      final w = p.look == TubeLook.candy ? 18.0 : 24.0;
      if (k == 1 && p.glow) {
        c.drawLine(Offset(t.left, t.center.dy), Offset(t.right, t.center.dy), Paint()
          ..strokeWidth = w * 2
          ..color = col.withValues(alpha: 0.3));
      }
      c.drawLine(Offset(t.left, t.center.dy), Offset(t.right, t.center.dy), Paint()
        ..strokeWidth = w
        ..color = col);
      if (k == 1) {
        c.drawLine(Offset(t.left, t.center.dy), Offset(t.right, t.center.dy), Paint()
          ..strokeWidth = 5
          ..color = Palette.white.withValues(alpha: 0.9));
      }
    }
  }

  // N-1: targets are grown for fingers, so neighbours (8 px apart) overlap a
  // little: the one whose real edge is NEAREST wins (a tap on the left edge of
  // "Glow" used to pick Salon, and each chip's left edge its left neighbour)
  /// The target (of [n]) under [p] once each is grown by [grow] for fingers;
  /// where grown targets overlap, the one whose REAL edge is nearest wins.
  static int? _nearest(int n, Rect Function(int i) rect, Offset p, double grow) {
    int? best;
    var bd = double.infinity;
    for (var i = 0; i < n; i++) {
      final r = rect(i);
      if (!r.inflate(grow).contains(p)) continue;
      final dx = p.dx < r.left ? r.left - p.dx : (p.dx > r.right ? p.dx - r.right : 0.0);
      final dy = p.dy < r.top ? r.top - p.dy : (p.dy > r.bottom ? p.dy - r.bottom : 0.0);
      final d = dx * dx + dy * dy;
      if (d < bd) {
        bd = d;
        best = i;
      }
    }
    return best;
  }

  @override
  void tapContent(Offset p) {
    final preset = _nearest(boardThemes.length, _preset, p, 8);
    if (preset != null) {
      _style.pick(boardThemes[preset].id);
      return _changed();
    }
    final look = _nearest(TubeLook.values.length, _look, p, 18);
    if (look != null) {
      _style.look = TubeLook.values[look];
      _style.glow = null; // the texture brings its natural glow
      return _changed();
    }
    for (var row = 0; row < _rows.length; row++) {
      final sw = kThemeSwatches[_rows[row]]!;
      // G-5: the whole cell is the target (~40 x 47 dp on a small phone), not just the dot
      final i = _nearest(sw.length, (i) => Rect.fromCenter(center: _swatch(row, i), width: 122, height: 140), p, 0);
      if (i != null) {
        _setRow(_rows[row], sw[i]);
        return _changed();
      }
    }
    // the scenery chips and the glow chip share one row: nearest of all five
    final scene = _nearest(Scenery.values.length + 1, (i) => i < Scenery.values.length ? _scene(i) : _glowChip, p, 18);
    if (scene != null) {
      if (scene < Scenery.values.length) {
        _style.scenery = Scenery.values[scene];
      } else {
        _style.glow = !_theme.glow;
      }
      return _changed();
    }
    if (_reset.inflate(18).contains(p)) {
      _style.pick(_style.base);
      return _changed();
    }
  }

  @override
  void goBack() => game.goBackFrom(id); // E-1: back to the page that opened the editor
}
