// ===== E-9: AUDIT FIXES =====
// One regression test per fix from the code audit that can be checked
// headlessly (the ad / store / consent / iOS-audio fixes need a phone).
import 'dart:convert';
import 'dart:io';

import 'package:flame_test/flame_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wiggle_loop/board/board_state.dart';
import 'package:wiggle_loop/board/edges.dart';
import 'package:wiggle_loop/board/pickups.dart';
import 'package:wiggle_loop/board/routes.dart';
import 'package:wiggle_loop/board/snake.dart';
import 'package:wiggle_loop/game/wiggle_game.dart';
import 'package:wiggle_loop/levels/chapters.dart';
import 'package:wiggle_loop/levels/generator.dart';
import 'package:wiggle_loop/meta/daily.dart';
import 'package:wiggle_loop/meta/events.dart';
import 'package:wiggle_loop/meta/medals.dart';
import 'package:wiggle_loop/meta/progress.dart';
import 'package:wiggle_loop/scenes/board_style.dart';
import 'package:wiggle_loop/scenes/game_scene.dart';
import 'package:wiggle_loop/scenes/home_scene.dart';
import 'package:wiggle_loop/scenes/mode_panel.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));
  final table = LevelTable(LevelTable.parsePaintings(
      jsonDecode(File('assets/levels/paintings.json').readAsStringSync()) as Map<String, dynamic>));

  void runUntil(SnakeRun r, bool Function() stop) {
    for (var n = 0; n < 120 * 900 && !stop(); n++) {
      r.step(1000 / 120);
      if (r.resting) r.resting = false;
    }
  }

  // 2.1 — an ad break never strands the player on the pause sheet
  testWithGame<WiggleGame>('our own ad break hides the app without pausing the level; leaving does pause it', WiggleGame.new,
      (game) async {
    await game.ready();
    game.startGame(3);
    await game.ready();
    final s = game.scene as GameScene;
    game.showingAd = true;
    game.onAppHidden();
    expect(s.paused, isFalse, reason: 'the interstitial is not the player leaving');
    game.onAppShown();
    game.showingAd = false;
    game.onAppHidden();
    expect(s.paused, isTrue, reason: 'a real background still pauses');
    game.onAppShown();
    // no ad loaded (tests): the next screen opens at once
    var went = false;
    for (var k = 0; k < 3; k++) {
      game.adRules.noteWin();
    }
    game.maybeInterstitial(() => went = true);
    expect(went, isTrue);
    expect(game.showingAd, isFalse);
    expect(game.adRules.winsSinceAd, 3, reason: 'no ad showed: the cooldown and count are untouched');
  });

  // 1.2 — Back while a finger is on the pace picker
  testWithGame<WiggleGame>('Back while pressing a pace row, then lifting: no crash, nothing chosen', WiggleGame.new, (game) async {
    await game.ready();
    final home = game.scene as HomeScene;
    home.pointerDown(1, const Offset(540, 1660), 0); // PLAY
    home.pointerUp(1, const Offset(540, 1660), 0.05);
    await game.ready();
    expect(home.modes.open, isTrue);
    home.pointerDown(2, modeRow(1).center, 1);
    expect(game.handleBack(), isTrue);
    home.pointerUp(2, modeRow(1).center, 1.05); // used to throw (null button)
    home.pointerCancel(2);
    expect(home.modes.open, isFalse);
    expect(game.progress.modeChosen, isFalse);
    expect(game.sceneId, 'home');
  });

  // 4.2 — a little board not made yet is made in the background, then opens
  testWithGame<WiggleGame>('a little board not made yet opens after it is made (off the UI thread)', WiggleGame.new, (game) async {
    await game.ready();
    game.backgroundPrep = true;
    game.progress.modeChosen = true;
    expect(game.table.isSmallCached(1), isFalse);
    game.startGame(1); // level 2 is an Easy slot: a little board in Medium
    expect(game.sceneId, 'home', reason: 'not opened before it is ready');
    for (var i = 0; i < 400 && game.sceneId != 'game'; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 25));
      await game.ready();
    }
    expect(game.sceneId, 'game');
    expect(game.table.isSmallCached(1), isTrue);
    expect((game.scene as GameScene).little, isTrue);
  });

  // 1.4 — a rewind shell can't be farmed; the trail rebuilds after a step back
  test('a spent rewind shell stays collected: stepping back over it never gives it back', () {
    var tried = 0;
    for (var i = 0; i < kLevelCount && tried < 6; i++) {
      final l = table.level(i);
      final shells = [for (final e in pickupsFor(l).entries) if (e.value == Pickup.shell) e.key];
      if (shells.isEmpty) continue;
      final all = {for (var k = 0; k < l.meta!.detours.length; k++) k};
      final clean = BoardState(l);
      applyRoute(clean, all);
      final a = SnakeRun(clean);
      runUntil(a, () => a.phase == RunPhase.escaped || a.phase == RunPhase.failed);
      final walk = [for (final s in a.segs) (s.t.x, s.t.y)];
      final at = walk.indexOf((shells.first.x, shells.first.y));
      if (at < 0 || at + 2 >= walk.length) continue;
      // knock the tile just after the shell: the trap comes one tile past it
      final b = BoardState(l);
      applyRoute(b, all);
      final (kx, ky) = walk[at + 1];
      final bad = b.at(kx, ky);
      if (!bad.canRotate || bad.type == TileType.cross) continue;
      final good = bad.turns;
      bad.turns = good + 1;
      b.recompute(0);
      final r = SnakeRun(b);
      runUntil(r, () => r.phase == RunPhase.escaped || r.phase == RunPhase.failed);
      if (r.phase != RunPhase.failed || r.rewindsBanked != 1) continue;
      tried++;
      final rev = r.routeRevision;
      r.rewindsBanked--; // the scene spends the shell
      expect(r.stepBack(), greaterThan(0));
      expect(r.routeRevision, greaterThan(rev), reason: 'the painted trail is rebuilt');
      expect(r.pickedUp(b.at(shells.first.x, shells.first.y)), isTrue, reason: 'level ${i + 1}: the shell stays collected');
      bad.turns = good;
      b.recompute(0);
      runUntil(r, () => r.phase == RunPhase.escaped || r.phase == RunPhase.failed);
      expect(r.phase, RunPhase.escaped);
      expect(r.rewindsBanked, 0, reason: 'level ${i + 1}: crossing it again gives nothing');
    }
    expect(tried, greaterThan(0));
  });

  // 1.3 — a hint never turns a tile the snake has already crossed
  testWithGame<WiggleGame>('a hint fixes the way ahead, never a tile behind the snake', WiggleGame.new, (game) async {
    await game.ready();
    game.startGame(30);
    await game.ready();
    final s = game.scene as GameScene;
    applyRoute(s.board, {for (var k = 0; k < s.board.level.meta!.detours.length; k++) k});
    s.board.recompute(0);
    for (var n = 0; n < 60 * 30 && s.run.cleared.length < 5; n++) {
      game.update(1 / 60);
    }
    // turn a tile the snake has left behind (free again) the wrong way
    final behind = s.run.segs.map((g) => g.t).firstWhere((t) => t.canRotate && !s.board.occupied.contains(t) && t.type != TileType.cross,
        orElse: () => s.board.den);
    if (behind == s.board.den) return; // nothing to test on this route
    final was = behind.turns;
    behind.turns = was + 1;
    s.board.recompute(0);
    final hint = s.buttons.firstWhere((b) => b.id == 'hint');
    s.pointerDown(7, hint.rect.center, 1000);
    s.pointerUp(7, hint.rect.center, 1000.05);
    expect(behind.turns, was + 1, reason: 'the hint left the passed tile alone');
  });

  // 1.5 — Zen tests the closed route before the snake sets off
  test('Zen: a closed route the snake can really escape lets it go (the trial run agrees)', () {
    for (final i in [5, 120, 260, 470]) {
      final b = BoardState(table.level(i))..applySolution();
      final r = SnakeRun(b, zen: true);
      expect(r.zenWouldEscape(), isTrue, reason: 'level ${i + 1}');
      runUntil(r, () => r.phase == RunPhase.escaped || r.phase == RunPhase.failed);
      expect(r.phase, RunPhase.escaped);
    }
  });

  // 1.7 — a long background break doesn't freeze the board editor
  testWithGame<WiggleGame>('the board editor preview survives a 10-minute dt in a blink', WiggleGame.new, (game) async {
    await game.ready();
    game.showBoardStyle();
    await game.ready();
    final sw = Stopwatch()..start();
    (game.scene as BoardStyleScene).update(600);
    expect(sw.elapsedMilliseconds, lessThan(500));
  });

  // 3.1 — paused: the board's clock stops, a held finger is let go
  testWithGame<WiggleGame>('pausing freezes the board clock', WiggleGame.new, (game) async {
    await game.ready();
    game.startGame(2);
    await game.ready();
    final s = game.scene as GameScene;
    s.pause();
    game.update(1 / 60);
    final t = s.view.nowMs;
    for (var k = 0; k < 30; k++) {
      game.update(1 / 60);
    }
    expect(s.view.nowMs, t, reason: 'nothing runs out behind the pause sheet');
  });

  // 3.4, 3.6, 3.9 — small logic fixes
  test('times round to tenths before the minute; old days never rewind the streak; saves clamp', () {
    expect(formatTime(59.96), '1:00.0');
    expect(formatTime(119.96), '2:00.0');
    expect(formatTime(12.34), '12.3 s');
    final log = DailyLog();
    log.complete(100, 3, 100);
    log.complete(101, 3, 101);
    expect(log.streak, 2);
    log.complete(100 + 99, 1, 200); // fresh after a gap
    final s0 = log.streak;
    final r = log.complete(198, 2, 199); // an older day finished after a newer one
    expect(log.streak, s0, reason: 'the streak is not reset');
    expect(log.last, 199);
    expect(r.firstToday, isFalse);
    expect(eventById('no-such-event').id, kEvents.first.id);
    final p = Progress.fromJson({...Progress().toJson(), 'wins': -5, 'unlocked': 999});
    expect(p.wins, 0);
    p.unlocked = kLevelCount + 10; // a broken save
    p.complete(3, 2); // never throws
    expect(p.unlocked, kLevelCount);
  });

  // 3.5 — medals: only the snake's motion scales with its pace
  test('paced medal targets keep the fixed parts fixed', () {
    final m = medalTimes(table.level(150));
    expect(m.fixed, greaterThan(0), reason: 'the wind-up in the den');
    final half = m.paced(0.5);
    expect(half.travel, closeTo((m.travel - m.fixed) * 2 + m.fixed, 1e-9));
  });
}
