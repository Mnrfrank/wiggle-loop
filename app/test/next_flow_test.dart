// ===== P-9: NEXT, PLAY AND THE MAP ALWAYS OPEN A LEVEL =====
// The owner's report: after a win NEXT did nothing, then PLAY and every map
// level did nothing either (Fresh levels on). These run the phone's real path
// (levels made on the background isolate) in every pace, Fresh on and off.
import 'package:flame_test/flame_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wiggle_loop/game/wiggle_game.dart';
import 'package:wiggle_loop/meta/pace.dart';
import 'package:wiggle_loop/scenes/home_scene.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  for (final mode in GameMode.values) {
  for (final fresh in [false, true]) {
  testWithGame<WiggleGame>('NEXT through chapter 1, then PLAY and a map level, as on the phone ($mode, fresh $fresh)', WiggleGame.new, (game) async {
    await game.ready();
    game.backgroundPrep = true;
    game.progress
      ..mode = mode
      ..fresh = fresh
      ..coached = true;
    game.progress.modeChosen = true;
    game.startGame(0);
    for (var k = 0; k < 1500 && game.gameScene == null; k++) {
      await Future<void>.delayed(const Duration(milliseconds: 20));
      game.update(1 / 60);
      await game.ready();
    }
    await game.ready();
    for (var level = 0; level < 9; level++) {
      final s = game.gameScene!;
      expect(s.index, level);
      s.welcome = null;
      s.guide = null;
      s.board.applySolution();
      for (var i = 0; i < 60 * 120 && s.run.phase.name != 'escaped'; i++) {
        game.update(1 / 60);
      }
      expect(s.run.phase.name, 'escaped');
      for (var i = 0; i < 120; i++) {
        game.update(1 / 60);
      }
      final next = s.buttons.firstWhere((b) => b.id == 'next');
      expect(next.visible, isTrue, reason: 'NEXT shows');
      next.onTap();
      // let the isolate work and the new level load
      for (var k = 0; k < 1500; k++) {
        await Future<void>.delayed(const Duration(milliseconds: 20));
        game.update(1 / 60);
        await game.ready();
        final g = game.gameScene;
        if (g != null && g.index == level + 1 && g.isMounted) break;
      }
      expect(game.gameScene?.index, level + 1, reason: 'NEXT from ${level + 1} opens ${level + 2}');
    }
    // then home, and PLAY
    game.showHome();
    await game.ready();
    final home = game.scene! as HomeScene;
    home.buttonsForTest.firstWhere((b) => b.id == 'play').onTap();
    for (var k = 0; k < 1500 && game.gameScene == null; k++) {
      await Future<void>.delayed(const Duration(milliseconds: 20));
      game.update(1 / 60);
      await game.ready();
    }
    await game.ready();
    expect(game.gameScene, isNotNull, reason: 'PLAY opens a level');
    // and a level on the map
    game.showHome();
    await game.ready();
    (game.scene! as HomeScene).openLevelForTest(3);
    for (var k = 0; k < 1500 && game.gameScene?.index != 3; k++) {
      await Future<void>.delayed(const Duration(milliseconds: 20));
      game.update(1 / 60);
      await game.ready();
    }
    expect(game.gameScene?.index, 3, reason: 'a map level opens');
  }, timeout: const Timeout(Duration(minutes: 3)));
  }
  }
}
