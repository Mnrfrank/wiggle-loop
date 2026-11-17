// ===== C-4: ZEN PAGE + ZEN PLAY =====
import 'dart:ui';

import 'package:flame_test/flame_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wiggle_loop/board/snake.dart';
import 'package:wiggle_loop/game/wiggle_game.dart';
import 'package:wiggle_loop/levels/chapters.dart';
import 'package:wiggle_loop/meta/zen.dart';
import 'package:wiggle_loop/scenes/game_scene.dart';
import 'package:wiggle_loop/scenes/zen_scene.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  void frames(WiggleGame g, int n) {
    for (var i = 0; i < n; i++) {
      g.update(1 / 60);
      final rec = PictureRecorder();
      g.render(Canvas(rec)); // every frame must draw cleanly
      rec.endRecording().dispose();
    }
  }

  testWithGame<WiggleGame>('zen page: a random pick from all 1000, Another draws a new one, size chips filter', WiggleGame.new,
      (game) async {
    await game.ready();
    expect(game.progress.unlocked, 1, reason: 'a brand-new player: Zen is still fully open');
    game.showZen();
    await game.ready();
    final z = game.scene! as ZenScene;
    frames(game, 30);
    final seen = <int>{z.pick};
    for (var i = 0; i < 40; i++) {
      final before = z.pick;
      z.swipeLeft();
      expect(z.pick, isNot(before));
      seen.add(z.pick);
    }
    expect(seen.any((i) => i >= kLevelCount), isTrue, reason: 'Zen-only levels come up');
    expect(seen.any((i) => i > 40 && i < kLevelCount), isTrue, reason: 'locked campaign levels come up too');
    // the 8x8 chip
    z.tapContent(const Offset(88 + 4 * 184 + 84, 1236 + 44 - 330));
    expect(game.progress.zenSize, 8);
    expect(zenGrid(z.pick), 8);
    for (var i = 0; i < 10; i++) {
      z.swipeLeft();
      expect(zenGrid(z.pick), 8);
    }
    frames(game, 20);
  });

  testWithGame<WiggleGame>('zen play: a Zen-only level escapes, is remembered, awards nothing; NEXT draws another', WiggleGame.new,
      (game) async {
    await game.ready();
    final i = kLevelCount + 123;
    game.startGame(i, zen: true);
    await game.ready();
    final s = game.scene! as GameScene;
    expect(s.level.index, zenIndex(123));
    s.board.applySolution();
    for (var f = 0; f < 60 * 60 && s.run.phase != RunPhase.escaped; f++) {
      game.update(1 / 60);
    }
    expect(s.run.phase, RunPhase.escaped);
    expect(game.progress.zenPlayed, contains(i));
    expect(game.progress.totalStars, 0);
    frames(game, 10);
    s.allButtons.firstWhere((b) => b.id == 'next').onTap();
    await game.ready();
    expect((game.scene! as GameScene).zen, isTrue);
    expect((game.scene! as GameScene).index, isNot(i));
    frames(game, 10);
  });
}
