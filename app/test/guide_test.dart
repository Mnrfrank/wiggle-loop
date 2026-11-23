// ===== I-1 / I-2: CHAPTER WELCOME TWICE, LIVE PAINTING, LEVEL 1 GUIDE =====
import 'dart:convert';
import 'dart:io';
import 'dart:ui';

import 'package:flame_test/flame_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wiggle_loop/board/board_state.dart';
import 'package:wiggle_loop/board/snake.dart';
import 'package:wiggle_loop/game/wiggle_game.dart';
import 'package:wiggle_loop/levels/generator.dart';
import 'package:wiggle_loop/scenes/game_scene.dart';
import 'package:wiggle_loop/scenes/level_guide.dart';

import 'daily_test.dart' show runToEnd;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('doing only what the guide shows builds the 3-star route, the den last, and escapes with 3 stars', () {
    final table = LevelTable(LevelTable.parsePaintings(
        jsonDecode(File('assets/levels/paintings.json').readAsStringSync()) as Map<String, dynamic>));
    final boards = [
      for (var i = 0; i < 25; i++) table.level(i), // every chapter-1 level, though the guide plays on level 1
      table.small(0)!, // level 1's little twin (Easy / Medium players)
      table.level(130), table.level(260),
    ];
    for (final l in boards) {
      final b = BoardState(l);
      final g = LevelGuide(b);
      final run = SnakeRun(b);
      expect(g.tip(run).$1, 'Tap the glowing tile');
      final first = l.meta!.path[1];
      GuideStep? last;
      for (var n = 0; n < 200; n++) {
        final s = g.next();
        if (s == null) break;
        expect(g.tip(run).$1, isNotEmpty);
        s.tile.turns += s.taps; // a hold (3) turns it back one step: the same edges
        s.tile.from = s.tile.turns.toDouble();
        b.recompute(0);
        g.turns++;
        last = s;
      }
      expect(g.next(), isNull, reason: 'level ${l.index}: the guide runs out');
      expect(last == null || (last.tile.x == first.x && last.tile.y == first.y), isTrue, reason: 'the den is joined last');
      expect(b.solved, isTrue);
      expect(runToEnd(b), (RunPhase.escaped, 3), reason: 'level ${l.index}: the guided route earns 3 stars');
    }
  }, timeout: const Timeout(Duration(minutes: 3)));

  testWithGame<WiggleGame>('level 1: welcome, then the guide steers the hand to the exit; Skip ends it for good', WiggleGame.new, (game) async {
    await game.ready();
    game.progress.modeChosen = true;
    game.startGame(0);
    await game.ready();
    final s = game.scene as GameScene;
    expect(s.welcome, isNotNull);
    game.update(1 / 60);
    expect(s.view.coachTile, isNull, reason: 'no hand while the welcome plays');
    s.welcome = null;
    game.update(1 / 60);
    expect(s.guide, isNotNull);
    expect(s.view.coachTile, isNotNull, reason: 'the hand points at the first tile');
    // draw a frame with the guide card and the hand
    final rec = PictureRecorder();
    game.render(Canvas(rec));
    rec.endRecording().dispose();
    s.pointerDown(1, GameScene.guideSkip.center, 0);
    s.pointerUp(1, GameScene.guideSkip.center, 60);
    expect(s.guide, isNull);
    expect(game.progress.coached, isTrue);
    game.update(1 / 60);
    expect(s.view.coachTile, isNull);
  });

  testWithGame<WiggleGame>('a chapter welcome plays twice: before its first level and before its finale; in between the painting grows live', WiggleGame.new, (game) async {
    await game.ready();
    game.progress
      ..modeChosen = true
      ..coached = true
      ..unlocked = 60;
    for (var i = 25; i < 29; i++) {
      game.progress.complete(i, 3);
    }
    game.startGame(30);
    await game.ready();
    var s = game.scene as GameScene;
    expect(s.welcome, isNull, reason: 'levels in between have none');
    for (var n = 0; n < 30; n++) {
      game.update(1 / 60);
    }
    final rec = PictureRecorder();
    game.render(Canvas(rec)); // the live painting window draws
    rec.endRecording().dispose();
    game.startGame(49);
    await game.ready();
    s = game.scene as GameScene;
    expect(s.welcome, isNotNull);
    expect(s.welcome!.finale, isTrue);
    expect(s.welcome!.painted, 4);
    expect(game.progress.seen, contains('welcome.1.end'));
    game.startGame(49);
    await game.ready();
    expect((game.scene as GameScene).welcome, isNull, reason: 'once');
  });
}
