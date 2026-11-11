import 'package:flame_test/flame_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wiggle_loop/game/fixed_clock.dart';
import 'package:wiggle_loop/game/wiggle_game.dart';
import 'package:wiggle_loop/board/edges.dart';
import 'package:wiggle_loop/scenes/board_view.dart';
import 'package:wiggle_loop/scenes/title_scene.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('FixedClock', () {
    test('runs whole ticks only and carries the remainder', () {
      final c = FixedClock(step: 0.01);
      var n = 0;
      c.advance(0.035, (_) => n++);
      expect(n, 3);
      expect(c.alpha, closeTo(0.5, 1e-9));
      c.advance(0.005, (_) => n++);
      expect(n, 4);
    });

    test('caps catch-up after a long pause', () {
      final c = FixedClock(step: 0.01, maxCatchUp: 0.1);
      var n = 0;
      c.advance(30, (_) => n++);
      expect(n, 10);
    });

    test('same frame times give the same tick count (deterministic)', () {
      int run() {
        final c = FixedClock();
        var n = 0;
        for (var i = 0; i < 600; i++) {
          c.advance(1 / 60, (_) => n++);
        }
        return n;
      }

      expect(run(), run());
      expect(run(), closeTo(1200, 1));
    });
  });

  testWithGame<WiggleGame>('title scene loads with its snake ring and PLAY button', WiggleGame.new, (game) async {
    await game.ready();
    final scene = game.world.children.whereType<TitleScene>().single;
    expect(scene.children.whereType<LoopRing>(), hasLength(1));
    expect(scene.children.whereType<PlayButton>(), hasLength(1));
    final before = game.clock.ticks;
    game.update(0.2);
    expect(game.clock.ticks - before, 24);
  });

  testWithGame<WiggleGame>('level 1 is solved by real tap events on the board', WiggleGame.new, (game) async {
    await game.ready();
    game.startGame(0);
    await game.ready();
    final scene = game.gameScene!;
    final board = scene.board;
    final T = kBoardPx / board.grid;
    var ts = 1000.0;
    void tap(int x, int y) {
      final p = Offset(kBoardX + (x + 0.5) * T, kBoardY + (y + 0.5) * T);
      scene.pointerDown(1, p, ts);
      ts += 50;
      scene.pointerUp(1, p, ts);
      ts += 200;
      game.update(0.2);
    }

    // route tiles except the den neighbour first, then close the route
    final route = [
      for (final row in board.tiles)
        for (final t in row)
          if (t.canRotate && t.onRoute) t,
    ];
    for (final t in route) {
      for (var g = 0; g < 4 && !sameEdges(t.type, t.turns, t.def.solvedRot!); g++) {
        tap(t.x, t.y);
      }
    }
    expect(board.solved, isTrue);
    expect(scene.buttons.firstWhere((b) => b.id == 'next').visible, isTrue);
    expect(board.joints, isNotEmpty);

    // a hold rotates counter-clockwise, and fixed pieces refuse
    game.startGame(1);
    await game.ready();
    final s2 = game.gameScene!;
    final t = s2.board.tiles.expand((r) => r).firstWhere((t) => t.canRotate);
    final before = t.turns;
    final p = Offset(kBoardX + (t.x + 0.5) * T, kBoardY + (t.y + 0.5) * T);
    s2.pointerDown(7, p, 5000);
    s2.pointerUp(7, p, 5600);
    expect(t.turns, before - 1);
  });
}
