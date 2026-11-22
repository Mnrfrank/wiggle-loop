// ===== E-12: ZEN PLAY (the owner's report: the snake froze and no tile would turn) =====
// The old Zen locked the board once its snake set off (it only set off on a
// closed route then). Now the Zen snake follows the player, so every free tile
// must turn while it runs or waits; tiles under its body still can't.
import 'dart:ui';

import 'package:flame_test/flame_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wiggle_loop/board/board_state.dart';
import 'package:wiggle_loop/board/snake.dart';
import 'package:wiggle_loop/game/wiggle_game.dart';
import 'package:wiggle_loop/scenes/game_scene.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  Offset centre(GameScene s, Tile t) {
    final v = s.view, T = v.tile;
    return Offset(v.position.x + (t.x + 0.5) * T * v.scale.x, v.position.y + (t.y + 0.5) * T * v.scale.y);
  }

  testWithGame<WiggleGame>('Zen: free tiles turn while the snake runs and waits; the body still locks its tiles', WiggleGame.new,
      (game) async {
    await game.ready();
    game.startGame(500 + 340, zen: true); // the owner's screenshot: "Zen level 341"
    await game.ready();
    final s = game.scene as GameScene;
    final b = s.board;
    final p1 = b.level.meta!.path[1];
    final t1 = b.at(p1.x, p1.y);
    t1.turns = t1.def.solvedRot!;
    b.recompute(0);
    for (var i = 0; i < 60 * 15; i++) {
      game.update(1 / 60);
    }
    expect(s.run.phase, RunPhase.run, reason: 'set off and still waiting, never trapped');
    var ts = 5000.0;
    Future<void> tap(Tile t) async {
      final p = centre(s, t);
      s.pointerDown(9, p, ts);
      s.pointerUp(9, p, ts + 0.05);
      ts += 1;
      game.update(1 / 60);
    }

    final free = [for (final row in b.tiles) ...row].where((t) => t.canRotate && !b.occupied.contains(t)).toList();
    expect(free, isNotEmpty);
    for (final t in free.take(6)) {
      final was = t.turns;
      await tap(t);
      expect(t.turns, isNot(was), reason: 'tile ${t.x},${t.y} turns while the Zen snake is out');
    }
    final under = b.occupied.where((t) => t.canRotate).toList();
    for (final t in under) {
      final was = t.turns;
      await tap(t);
      expect(t.turns, was, reason: 'tile ${t.x},${t.y} is under the body: locked');
    }
    expect(s.buttons.firstWhere((x) => x.id == 'hint').visible, isTrue, reason: 'the hint key stays while the snake is out');
  });

  testWithGame<WiggleGame>('Zen hint: a snake off the 3-star route is shown a way on', WiggleGame.new, (game) async {
    await game.ready();
    var shown = 0;
    for (var pool = 0; pool < 1000 && shown < 3; pool += 41) {
      game.startGame(pool, zen: true);
      await game.ready();
      final s = game.scene as GameScene;
      final r = s.run;
      // let it wander on the scramble (join the den side with a turn of whatever is there)
      for (var i = 0; i < 60 * 30 && r.phase == RunPhase.build; i++) {
        final den = s.board.den;
        for (final c in [(den.x + 1, den.y), (den.x - 1, den.y), (den.x, den.y + 1), (den.x, den.y - 1)]) {
          if (c.$1 < 0 || c.$2 < 0 || c.$1 >= s.board.grid || c.$2 >= s.board.grid) continue;
          final t = s.board.at(c.$1, c.$2);
          if (t.canRotate && i % 30 == 0) {
            t.turns++;
            s.board.recompute(0);
          }
        }
        game.update(1 / 60);
      }
      for (var i = 0; i < 60 * 20 && r.phase == RunPhase.run && !r.zenWaiting; i++) {
        game.update(1 / 60);
      }
      if (!r.zenWaiting) continue;
      final h = r.segs.last.t;
      if (s.board.level.meta!.path.any((c) => c.x == h.x && c.y == h.y)) continue; // on the route: the usual hint
      final way = r.zenWayOn();
      if (way == null) continue;
      final (t, _) = way;
      final was = t.turns;
      final hint = s.buttons.firstWhere((x) => x.id == 'hint');
      s.pointerDown(7, hint.rect.center, 9000);
      s.pointerUp(7, hint.rect.center, 9000.05);
      expect(t.turns, isNot(was), reason: 'pool $pool: the hint turned the tile in front of the snake');
      for (var i = 0; i < 60 * 2; i++) {
        game.update(1 / 60);
      }
      expect(r.zenWaiting && r.segs.last.t == h, isFalse, reason: 'pool $pool: the snake goes on');
      shown++;
    }
    expect(shown, greaterThan(0), reason: 'found Zen snakes off the route to hint');
  });
}
