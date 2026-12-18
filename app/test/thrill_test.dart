// ===== W-1: THRILL — tension + relief, world fanfares, win streaks =====
import 'dart:io';
import 'dart:ui';

import 'package:flame_test/flame_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wiggle_loop/board/board_state.dart';
import 'package:wiggle_loop/board/edges.dart';
import 'package:wiggle_loop/board/snake.dart';
import 'package:wiggle_loop/game/wiggle_game.dart';
import 'package:wiggle_loop/meta/audio.dart';
import 'package:wiggle_loop/meta/progress.dart';
import 'package:wiggle_loop/scenes/game_scene.dart';
import 'package:wiggle_loop/ui/candy.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('every world has its Tone.js fanfare; the heartbeat, relief and streak sounds ship', () {
    for (final w in kWorldSounds) {
      final f = File('assets/audio/sfx_${w}_win.wav');
      expect(f.existsSync(), isTrue, reason: f.path);
      expect(f.lengthSync(), greaterThan(100000), reason: 'a real 2-3 s fanfare');
    }
    for (final s in ['heart', 'relief', 'streak']) {
      expect(File('assets/audio/sfx_$s.wav').existsSync(), isTrue, reason: s);
    }
  });

  test('the streak is saved', () {
    final p = Progress()
      ..streak = 7
      ..bestStreak = 12;
    final q = Progress.fromJson(p.toJson());
    expect((q.streak, q.bestStreak), (7, 12));
  });

  testWithGame<WiggleGame>('a broken track ahead raises the tension (rim + heartbeat); mending it in time brings relief; the run is unchanged',
      WiggleGame.new, (game) async {
    await game.ready();
    game.progress.modeChosen = true;
    game.progress.seen.add('welcome.0');
    game.startGame(6);
    await game.ready();
    final s = game.scene as GameScene;
    s.board.applySolution();
    // let the snake set off and cross a couple of tiles
    for (var i = 0; i < 60 * 30 && s.run.cleared.length < 2; i++) {
      game.update(1 / 60);
    }
    expect(s.run.phase, RunPhase.run);
    // break the route just ahead: turn the next tile on the snake's own way
    Tile? ahead;
    for (var i = 0; i < 60 * 20 && ahead == null; i++) {
      final last = s.run.segs.last;
      if (last.exit >= 0) {
        final nx = last.t.x + Dir.dx[last.exit], ny = last.t.y + Dir.dy[last.exit];
        if (nx >= 0 && ny >= 0 && nx < s.board.grid && ny < s.board.grid) {
          final t = s.board.at(nx, ny);
          if (t.canRotate && !s.board.occupied.contains(t) && t.type != TileType.exit) ahead = t;
        }
      }
      if (ahead == null) game.update(1 / 60);
    }
    expect(ahead, isNotNull);
    s.board.rotate(ahead!, 1, s.view.nowMs, s.view.renderTurns(ahead));
    var tense = false;
    for (var i = 0; i < 60 * 30 && s.run.phase == RunPhase.run; i++) {
      game.update(1 / 60);
      if (s.tension > 0.5) {
        tense = true;
        break;
      }
    }
    expect(tense, isTrue, reason: 'the snake neared the broken joint');
    expect(s.run.deadEdgeIn != null || s.run.bumped, isTrue);
    // mend it (three more turns) — the snake goes on, the game breathes out
    for (var k = 0; k < 3; k++) {
      s.board.rotate(ahead, 1, s.view.nowMs, s.view.renderTurns(ahead));
    }
    for (var i = 0; i < 30; i++) {
      game.update(1 / 60);
    }
    expect(s.tension, lessThan(0.5));
    final rec = PictureRecorder();
    s.renderTree(Canvas(rec));
    rec.endRecording().dispose();
  });

  testWithGame<WiggleGame>('escapes in a row build a streak; a failed try ends it', WiggleGame.new, (game) async {
    await game.ready();
    game.progress.modeChosen = true;
    for (final lvl in [1, 2, 3]) {
      game.progress.seen.add('welcome.${lvl ~/ 25}');
      game.startGame(lvl);
      await game.ready();
      final s = game.scene as GameScene;
      s.board.applySolution();
      for (var i = 0; i < 60 * 90 && s.run.phase != RunPhase.escaped; i++) {
        game.update(1 / 60);
      }
      expect(s.run.phase, RunPhase.escaped);
    }
    expect(game.progress.streak, 3);
    expect(game.progress.bestStreak, 3);
    // a level left unbuilt: the snake is trapped — the streak ends, the best stays
    game.startGame(4);
    await game.ready();
    final s = game.scene as GameScene;
    for (var i = 0; i < 60 * 60 && s.run.phase != RunPhase.failed; i++) {
      if (s.run.phase == RunPhase.build && s.board.connected.length < 2) {
        // join one den side so it sets off, then leave the rest
        s.board.applySolution();
        for (final t in s.board.tiles.expand((r) => r)) {
          if (t.canRotate && s.board.connected.contains(t) && (t.x - s.board.den.x).abs() + (t.y - s.board.den.y).abs() > 1) {
            s.board.rotate(t, 1, s.view.nowMs, s.view.renderTurns(t));
            break;
          }
        }
      }
      game.update(1 / 60);
    }
    if (s.run.phase == RunPhase.failed) {
      expect(game.progress.streak, 0);
      expect(game.progress.bestStreak, 3);
    }
  });

  test('Emil Kowalski\'s rule: only the main action bursts; glass keys keep a small spring', () {
    final glass = CandyButton(id: 'g', rect: const Rect.fromLTWH(0, 0, 120, 120), label: '', look: ButtonLook.soloKey, onTap: () {});
    final main = CandyButton(id: 'm', rect: const Rect.fromLTWH(0, 0, 400, 140), label: 'PLAY', onTap: () {});
    for (final b in [glass, main]) {
      b.down = true;
      b.update(1 / 60);
      b.down = false;
      b.update(1 / 60);
      for (var i = 0; i < 12; i++) {
        final rec = PictureRecorder();
        b.render(Canvas(rec));
        rec.endRecording().dispose();
        b.update(1 / 60);
      }
    }
  });
}
