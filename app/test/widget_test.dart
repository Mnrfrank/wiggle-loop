import 'package:flame_test/flame_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wiggle_loop/game/fixed_clock.dart';
import 'package:wiggle_loop/game/wiggle_game.dart';
import 'package:wiggle_loop/scenes/title_scene.dart';

void main() {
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
}
