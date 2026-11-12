// The escape battery (CLAUDE.md V2-6 / P-4 / F-9), headless in Dart: every
// level is run by the real snake logic —
//  A) 3-star route: every star detour walked     -> must escape with 3 stars
//  B) lazy route: canonical solution, shortcuts open -> must escape with 0
//  C) star choice: one real route per star count 0..3, each escaped exactly
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:wiggle_loop/board/board_state.dart';
import 'package:wiggle_loop/board/edges.dart';
import 'package:wiggle_loop/board/routes.dart';
import 'package:wiggle_loop/board/snake.dart';
import 'package:wiggle_loop/levels/chapters.dart';
import 'package:wiggle_loop/levels/generator.dart';

(RunPhase, int) runToEnd(BoardState b) {
  final run = SnakeRun(b);
  for (var n = 0; n < 120 * 600 && (run.phase == RunPhase.build || run.phase == RunPhase.run); n++) {
    run.step(1000 / 120);
    if (run.resting) run.resting = false; // skip rest-pad waits
  }
  return (run.phase, run.starsCollected);
}

void main() {
  test('all 500 levels escape on the 3-star route (3 stars) and the lazy route (0 stars)', () {
    final table = LevelTable(LevelTable.parsePaintings(
        jsonDecode(File('assets/levels/paintings.json').readAsStringSync()) as Map<String, dynamic>));
    final bad = <String>[];
    for (var i = 0; i < kLevelCount; i++) {
      final def = table.level(i);
      final lazy = BoardState(def)..applySolution();
      final (pb, sb) = runToEnd(lazy);
      final full = BoardState(def);
      applyRoute(full, {for (var k = 0; k < def.meta!.detours.length; k++) k});
      final (pa, sa) = runToEnd(full);
      if (pa != RunPhase.escaped || sa != 3 || pb != RunPhase.escaped || sb != 0) {
        bad.add('L${i + 1}: 3★ ${pa.name}/$sa  lazy ${pb.name}/$sb');
      }
    }
    expect(bad, isEmpty, reason: bad.take(12).join('\n'));
    // ignore: avoid_print
    print('500/500 levels: 3-star route + lazy route escape');
  });

  // ===== F-9: STAR CHOICE =====
  test('every one of the 500 levels can be escaped with exactly 0, 1, 2 and 3 stars', () {
    final table = LevelTable(LevelTable.parsePaintings(
        jsonDecode(File('assets/levels/paintings.json').readAsStringSync()) as Map<String, dynamic>));
    final bad = <String>[];
    for (var i = 0; i < kLevelCount; i++) {
      final def = table.level(i);
      final choices = starChoices(def);
      for (final want in const [0, 1, 2, 3]) {
        final take = choices[want];
        if (take == null) {
          bad.add('L${i + 1}: no route for $want★');
          continue;
        }
        final b = BoardState(def);
        applyRoute(b, take);
        final (ph, got) = runToEnd(b);
        if (ph != RunPhase.escaped || got != want) bad.add('L${i + 1}: $want★ route -> ${ph.name}/$got');
      }
    }
    expect(bad, isEmpty, reason: bad.take(12).join('\n'));
    // ignore: avoid_print
    print('500/500 levels: real routes for 0, 1, 2 and 3 stars, each escaped by the snake');
  });

  test('grace bump: a dead edge waits 1.5 s, then fails', () {
    final table = LevelTable(LevelTable.parsePaintings(
        jsonDecode(File('assets/levels/paintings.json').readAsStringSync()) as Map<String, dynamic>));
    final b = BoardState(table.level(0))..applySolution();
    final run = SnakeRun(b);
    // break a mandatory route tile (no shortcut bypasses it), then let the snake go
    final m = b.level.meta!, p = m.path;
    var i = 2;
    while (m.detours.any((d) => i >= d.bi && i <= d.ri) || !b.at(p[i].x, p[i].y).canRotate) {
      i++;
    }
    final t = b.at(p[i].x, p[i].y);
    t.turns += t.type == TileType.straight ? 1 : 2;
    b.recompute(0);
    var bumpAt = -1.0, failAt = -1.0, ms = 0.0;
    for (var n = 0; n < 120 * 60 && run.phase != RunPhase.failed; n++) {
      run.step(1000 / 120);
      ms += 1000 / 120;
      if (run.bumped && bumpAt < 0) bumpAt = ms;
      if (run.phase == RunPhase.failed) failAt = ms;
    }
    expect(bumpAt, greaterThan(0));
    expect(failAt - bumpAt, closeTo(kGraceMs, 20));
    // occupied lock: the tile under the parked head refuses to rotate
    final head = run.segs.last.t;
    expect(b.occupied, contains(head));
  });

  // The emulator play-test (.github/scripts/flutter-playtest.mjs) taps this
  // plan on level 1: the 3-star route from the board as it loads, the den's
  // neighbour last, one counter-clockwise hold instead of three taps.
  // Regenerate: WIGGLE_PIN_PLAYTEST=1 flutter test test/escape_battery_test.dart
  test('emulator play-test plan for level 1 is current and escapes with 3 stars', () {
    final table = LevelTable(LevelTable.parsePaintings(
        jsonDecode(File('assets/levels/paintings.json').readAsStringSync()) as Map<String, dynamic>));
    final b = BoardState(table.level(0));
    final want = routeTurns(b, {for (var k = 0; k < b.level.meta!.detours.length; k++) k});
    final first = b.level.meta!.path[1]; // the den's route neighbour: its tap sets the snake off
    int last(Tile t) => t.x == first.x && t.y == first.y ? 1 : 0;
    final order = want.keys.toList()..sort((a, c) => last(a) - last(c));
    final steps = <Map<String, Object>>[];
    for (final t in order) {
      var k = 0;
      while (k < 4 && !sameEdges(t.type, t.turns + k, want[t]!)) {
        k++;
      }
      if (k == 0 || k == 4) continue;
      steps.add({'x': t.x, 'y': t.y, if (k == 3) 'hold': true, if (k != 3) 'taps': k});
    }
    final plan = {'grid': b.grid, 'steps': steps};
    final f = File('test/fixtures/playtest_level1.json');
    if (Platform.environment['WIGGLE_PIN_PLAYTEST'] == '1') f.writeAsStringSync(const JsonEncoder.withIndent(' ').convert(plan));
    expect(jsonDecode(f.readAsStringSync()), plan, reason: 'regenerate the play-test plan');
    // and the plan really wins 3 stars
    for (final s in steps) {
      final t = b.at(s['x']! as int, s['y']! as int);
      t.turns += s['hold'] == true ? -1 : s['taps']! as int;
    }
    b.recompute(0);
    final (ph, st) = runToEnd(b);
    expect((ph, st), (RunPhase.escaped, 3));
  });
}
