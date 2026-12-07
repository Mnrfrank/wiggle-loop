// ===== U-2: THE BOARD FEELS IT =====
import 'dart:ui';

import 'package:flame_test/flame_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wiggle_loop/board/snake.dart';
import 'package:wiggle_loop/game/wiggle_game.dart';
import 'package:wiggle_loop/meta/board_feel.dart';
import 'package:wiggle_loop/meta/board_theme.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('Black & White feels it most, Night is the calmest', () {
    expect(feelOf(GameWorld.mono), 1.0);
    expect(feelOf(GameWorld.day), lessThan(1.0));
    expect(feelOf(GameWorld.night), lessThan(feelOf(GameWorld.day)));
  });

  test('a hop rises, lands with a squash and ends still', () {
    final (y0, s0) = BoardFeel.hop(0, 1);
    expect((y0, s0), (0.0, 1.0));
    final (yUp, sUp) = BoardFeel.hop(BoardFeel.hopMs * 0.39, 1);
    expect(yUp, lessThan(-0.1), reason: 'up in the air');
    expect(sUp, greaterThan(1));
    final (_, sLand) = BoardFeel.hop(BoardFeel.hopMs * 0.89, 1);
    expect(sLand, lessThan(1), reason: 'a squash on landing');
    expect(BoardFeel.hop(BoardFeel.hopMs, 1), (0.0, 1.0));
    expect(BoardFeel.hop(100, 0), (0.0, 1.0), reason: 'no feel, no motion');
  });

  test('the heartbeat: one beat as the route grows, a double beat when it closes', () {
    expect(BoardFeel.pump(-1, 1, 1), 1);
    final one = BoardFeel.pump(BoardFeel.pumpMs * 0.4, 0.55, 1);
    final two = BoardFeel.pump(BoardFeel.pumpMs * 0.4, 1, 1);
    expect(one, greaterThan(1));
    expect(two, greaterThan(one));
    expect(BoardFeel.pump(BoardFeel.doubleGapMs + BoardFeel.pumpMs * 0.4, 1, 1), greaterThan(1), reason: 'the second beat');
    expect(BoardFeel.pump(BoardFeel.doubleGapMs + BoardFeel.pumpMs + 1, 1, 1), 1, reason: 'then still');
    // never more than a few percent: the board stays readable
    for (var ms = 0.0; ms < 800; ms += 10) {
      expect(BoardFeel.pump(ms, 1, 1), lessThan(1.04));
    }
  });

  test('the escape leap goes up and lands; breathing is tiny', () {
    final (y, _) = BoardFeel.jump(BoardFeel.jumpMs * 0.25, 1);
    expect(y, lessThan(-40));
    expect(BoardFeel.jump(BoardFeel.jumpMs, 1), (0.0, 1.0));
    for (var t = 0.0; t < 10; t += 0.1) {
      expect((BoardFeel.breath(t, 1) - 1).abs(), lessThan(0.01));
    }
  });

  testWithGame<WiggleGame>('on a real board: neighbours hop as the snake passes, the board pumps and leaps — rules untouched', WiggleGame.new,
      (game) async {
    await game.ready();
    game.progress.board.pick('mono');
    game.boardStyleChanged(save: false);
    game.startGame(2);
    await game.ready();
    final s = game.gameScene!;
    final v = s.view;
    expect(v.feelK, 1.0);
    s.board.applySolution();
    var hopped = false, pumped = false, leapt = false;
    for (var i = 0; i < 60 * 90 && s.run.phase != RunPhase.escaped; i++) {
      game.update(1 / 60);
      for (final row in s.board.tiles) {
        for (final t in row) {
          if (v.tileMotion(t).$1 < -0.01) hopped = true;
        }
      }
      if (v.boardMotion.$2 > 1.003) pumped = true;
    }
    expect(s.run.phase, RunPhase.escaped, reason: 'the feel never changes the run');
    for (var i = 0; i < 20; i++) {
      game.update(1 / 60);
      if (v.boardMotion.$1 < -10) leapt = true;
      final rec = PictureRecorder();
      s.renderTree(Canvas(rec));
      rec.endRecording().dispose();
    }
    expect(hopped, isTrue, reason: 'neighbour tiles hop');
    expect(pumped, isTrue, reason: 'the heartbeat');
    expect(leapt, isTrue, reason: 'the escape leap');
    // reduce effects: perfectly still
    game.progress.reduceFx = true;
    game.applySettings();
    expect(v.feelK, 0);
    expect(v.boardMotion, (0.0, 1.0));
  });
}
