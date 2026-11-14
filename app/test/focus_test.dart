// ===== P-8: FOCUS MODE =====
import 'dart:ui';

import 'package:flame_test/flame_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wiggle_loop/board/board_state.dart';
import 'package:wiggle_loop/game/wiggle_game.dart';
import 'package:wiggle_loop/scenes/board_view.dart';
import 'package:wiggle_loop/scenes/focus_camera.dart';
import 'package:wiggle_loop/scenes/game_scene.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('camera', () {
    FocusCamera cam() => FocusCamera()..setArea(const Rect.fromLTWH(0, -240, 1080, 2400));

    test('rests at the classic layout; focus fits the whole board, centred', () {
      final c = cam();
      expect(c.targetScale, 1);
      expect(c.targetPos, const Offset(kBoardX, kBoardY));
      expect(c.zoom, 1);
      c.enter();
      expect(c.zoom, closeTo(1, 1e-9));
      // the tray (board + 24 px rim) is inside the area, horizontally centred
      final w = kBoardPx * c.targetScale;
      expect(c.targetPos.dx + w / 2, closeTo(c.area.center.dx, 1e-6));
      expect(c.targetPos.dx - 24 * c.targetScale, greaterThanOrEqualTo(c.area.left - 1e-6));
      expect(c.targetPos.dy - 24 * c.targetScale, greaterThanOrEqualTo(c.area.top - 1e-6));
      expect(c.targetPos.dy + (kBoardPx + 46) * c.targetScale, lessThanOrEqualTo(c.area.bottom + 1e-6));
      expect(c.pannable, isFalse);
      c.leave();
      expect(c.targetScale, 1);
      expect(c.targetPos, const Offset(kBoardX, kBoardY));
    });

    test('zoom keeps the point under the fingers fixed, and stays within its limits', () {
      final c = cam()..enter();
      const about = Offset(700, 1100);
      final local = (about - c.targetPos) / c.targetScale;
      c.zoomTo(c.targetScale * 2, about);
      expect(c.zoom, closeTo(2, 1e-9));
      final after = c.targetPos + local * c.targetScale;
      expect((after - about).distance, lessThan(1e-6));
      c.zoomTo(c.targetScale * 100, about);
      expect(c.zoom, closeTo(FocusCamera.maxZoom, 1e-9));
      c.zoomTo(c.targetScale / 1000, about);
      expect(c.zoom, closeTo(FocusCamera.minZoom, 1e-9));
      // smaller than the area: centred, nothing to pan
      expect(c.targetPos.dx + kBoardPx * c.targetScale / 2, closeTo(c.area.center.dx, 1e-6));
      expect(c.pannable, isFalse);
    });

    test('a zoomed board cannot be dragged off screen', () {
      final c = cam()..enter();
      c.zoomBy(2.5);
      expect(c.pannable, isTrue);
      c.panBy(const Offset(99999, 99999));
      final m = 40 * c.targetScale;
      expect(c.targetPos.dx, closeTo(c.area.left + m, 1e-6)); // left edge just inside
      expect(c.targetPos.dy, closeTo(c.area.top + m, 1e-6));
      c.panBy(const Offset(-99999, -99999));
      expect(c.targetPos.dx + kBoardPx * c.targetScale, closeTo(c.area.right - m, 1e-6));
      expect(c.targetPos.dy + kBoardPx * c.targetScale, closeTo(c.area.bottom - m, 1e-6));
    });

    test('zoomed in, the camera follows the head back into the middle; fitted, it stays put', () {
      final c = cam()..enter();
      expect(c.follow(const Offset(900, 900)), isFalse); // the whole board is visible
      c.zoomBy(2.5);
      c.panBy(const Offset(99999, 99999)); // looking at the top-left corner
      const head = Offset(760, 760); // the snake is far down-right, off screen
      expect(c.follow(head), isTrue);
      final inner = c.area.deflate(c.area.shortestSide * 0.26);
      final at = c.targetPos + head * c.targetScale;
      expect(inner.inflate(1).contains(at), isTrue, reason: 'head at $at, inner $inner');
      expect(c.follow(head), isFalse); // already in view
      // the drawn camera eases to the target
      for (var i = 0; i < 120; i++) {
        c.update(1 / 60);
      }
      expect((c.pos - c.targetPos).distance, lessThan(0.01));
      expect(c.scale, closeTo(c.targetScale, 1e-6));
    });
  });

  group('game', () {
    Future<GameScene> open(WiggleGame game, [int level = 30]) async {
      await game.ready();
      game.startGame(level);
      await game.ready();
      return game.gameScene!;
    }

    void frames(WiggleGame game, int n) {
      for (var i = 0; i < n; i++) {
        game.update(1 / 60);
      }
    }

    Offset centre(GameScene s, Tile t) {
      final T = s.view.tile;
      return Offset(s.cam.pos.dx + (t.x + 0.5) * T * s.cam.scale, s.cam.pos.dy + (t.y + 0.5) * T * s.cam.scale);
    }

    Tile loose(GameScene s) => [for (final row in s.board.tiles) ...row].firstWhere((t) => t.canRotate);
    Set<String> shown(GameScene s) => {for (final b in s.buttons) if (b.visible) b.id};

    testWithGame<WiggleGame>('focus mode hides the HUD, keeps the essentials, and is remembered', WiggleGame.new, (game) async {
      final s = await open(game);
      expect(shown(s), containsAll(['home', 'focus', 'hint', 'pause', 'restart']));
      expect(shown(s).intersection({'unfocus', 'fpause', 'zin', 'zout', 'zfit'}), isEmpty);
      s.toggleFocus();
      frames(game, 60);
      expect(s.cam.on, isTrue);
      expect(shown(s), {'unfocus', 'fpause', 'zin', 'zout', 'zfit'});
      expect(game.progress.focus, isTrue);
      expect(s.view.scale.x, closeTo(s.cam.fitScale, 1e-3));
      // the next level (and the next session's scenes) open in focus mode too
      game.startGame(31);
      await game.ready();
      expect(game.gameScene!.cam.on, isTrue);
      expect(shown(game.gameScene!), contains('unfocus'));
      game.gameScene!.toggleFocus();
      frames(game, 90);
      expect(game.progress.focus, isFalse);
      expect(game.gameScene!.view.scale.x, closeTo(1, 1e-3));
      expect(game.gameScene!.view.position.x, closeTo(kBoardX, 0.1));
      expect(shown(game.gameScene!), containsAll(['home', 'focus', 'pause']));
    });

    testWithGame<WiggleGame>('zoomed in: a tap still turns the tile under the finger', WiggleGame.new, (game) async {
      final s = await open(game);
      s.toggleFocus();
      s.zoomTo(2.2);
      frames(game, 90);
      // a tile that is on screen after the zoom
      final t = [for (final row in s.board.tiles) ...row]
          .firstWhere((t) => t.canRotate && s.cam.area.deflate(60).contains(centre(s, t)));
      final before = t.turns;
      final p = centre(s, t);
      expect(s.view.cellAt(p), t);
      s.pointerDown(1, p, 1000);
      s.pointerUp(1, p, 1060);
      expect(t.turns, before + 1);
    });

    testWithGame<WiggleGame>('a pinch zooms about the fingers and never turns a tile', WiggleGame.new, (game) async {
      final s = await open(game);
      s.toggleFocus();
      frames(game, 60);
      final t = loose(s);
      final before = t.turns, z0 = s.cam.zoom;
      final a = centre(s, t), b = a + const Offset(200, 0);
      s.pointerDown(1, a, 0);
      s.pointerDown(2, b, 20);
      s.pointerMove(1, a - const Offset(100, 0), 40);
      s.pointerMove(2, b + const Offset(100, 0), 60); // spread 200 -> 400
      expect(s.cam.zoom, closeTo(z0 * 2, 0.02));
      s.pointerUp(2, b + const Offset(100, 0), 80);
      s.pointerUp(1, a - const Offset(100, 0), 100);
      frames(game, 30);
      expect(t.turns, before, reason: 'the pinch must not rotate');
      // fingers lifted: the next tap works again
      final p = centre(s, t);
      if (s.view.cellAt(p) == t) {
        s.pointerDown(3, p, 2000);
        s.pointerUp(3, p, 2050);
        expect(t.turns, before + 1);
      }
    });

    testWithGame<WiggleGame>('dragging a zoomed board pans it without turning a tile; fitted, a small drag is still a tap',
        WiggleGame.new, (game) async {
      final s = await open(game);
      s.toggleFocus();
      frames(game, 60);
      final t = loose(s);
      // fitted: nothing to pan, a short wobble on the tile is a tap
      var p = centre(s, t);
      var before = t.turns;
      s.pointerDown(1, p, 0);
      s.pointerMove(1, p + const Offset(10, 6), 30);
      s.pointerUp(1, p + const Offset(10, 6), 60);
      expect(t.turns, before + 1);
      // zoomed: a drag moves the board
      s.zoomTo(2.5);
      frames(game, 90);
      final t2 = [for (final row in s.board.tiles) ...row]
          .firstWhere((t) => t.canRotate && s.cam.area.deflate(120).contains(centre(s, t)));
      p = centre(s, t2);
      before = t2.turns;
      final pos0 = s.cam.targetPos;
      s.pointerDown(2, p, 1000);
      for (var i = 1; i <= 6; i++) {
        s.pointerMove(2, p + Offset(-20.0 * i, -15.0 * i), 1000 + i * 16.0);
      }
      s.pointerUp(2, p + const Offset(-120, -90), 1200);
      expect(t2.turns, before, reason: 'a pan must not rotate');
      expect((s.cam.targetPos - pos0).distance, greaterThan(60));
    });

    testWithGame<WiggleGame>('the escape shows the whole board again; the wheel zooms', WiggleGame.new, (game) async {
      final s = await open(game, 2);
      s.toggleFocus();
      frames(game, 30);
      s.wheel(s.cam.area.center, -600); // wheel up: zoom in
      expect(s.cam.zoom, greaterThan(1.5));
      s.board.applySolution();
      for (var i = 0; i < 60 * 120 && s.run.phase.name != 'escaped'; i++) {
        game.update(1 / 60);
      }
      expect(s.run.phase.name, 'escaped');
      expect(s.cam.zoom, closeTo(1, 1e-6));
      expect(shown(s), containsAll(['unfocus', 'next']));
      expect(shown(s).intersection({'zin', 'zout', 'zfit', 'fpause'}), isEmpty);
    });
  });
}
