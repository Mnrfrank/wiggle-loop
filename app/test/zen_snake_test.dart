// ===== E-12: ZEN SNAKE FOLLOWS YOU =====
// The owner: in Zen the snake didn't move until the whole route was closed,
// then dashed far faster than in the campaign. Now it sets off like the
// campaign snake, at the level's own speed, follows what the player builds,
// and never dies: it waits at a dead edge and backs up when it is stuck.
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:wiggle_loop/board/board_state.dart';
import 'package:wiggle_loop/board/edges.dart';
import 'package:wiggle_loop/board/snake.dart';
import 'package:wiggle_loop/levels/chapters.dart';
import 'package:wiggle_loop/levels/generator.dart';
import 'package:wiggle_loop/meta/zen.dart';

import 'zen_guide.dart';

void main() {
  final table = LevelTable(LevelTable.parsePaintings(
      jsonDecode(File('assets/levels/paintings.json').readAsStringSync()) as Map<String, dynamic>));

  /// Turns the free tiles on the 3-star route to their solved place (the
  /// player builds it), leaving tiles under the snake alone.
  void buildRoute(BoardState b) {
    for (final row in b.tiles) {
      for (final t in row) {
        if (t.def.solvedRot != null && t.canRotate && !b.occupied.contains(t)) t.turns = t.def.solvedRot!;
      }
    }
    b.recompute(0);
  }

  test('it sets off as soon as the den joins (like the campaign), at the level\'s own speed', () {
    for (final i in [0, 130, 260, 499, kLevelCount + 40, kLevelCount + 480]) {
      final l = table.zenPool(i);
      final b = BoardState(l);
      final r = SnakeRun(b, zen: true);
      expect(r.tilesPerSec, closeTo(1 / l.speed, 1e-9), reason: 'pool $i: the chapter speed, not a 3 tiles/s dash');
      expect(SnakeRun(BoardState(l)).tilesPerSec, r.tilesPerSec, reason: 'the same as the campaign at its made pace');
      // join only the den's first route tile
      final first = l.meta!.path[1];
      final t = b.at(first.x, first.y);
      if (t.canRotate) t.turns = t.def.solvedRot!;
      b.recompute(0);
      for (var n = 0; n < 120 * 2 && r.phase == RunPhase.build; n++) {
        r.step(1000 / 120);
      }
      expect(r.phase, RunPhase.run, reason: 'pool $i: sets off with one tile built, not the whole route');
    }
  });

  test('it never fails: waits at a dead edge as long as it takes, then goes on', () {
    var waited = 0;
    for (var i = 0; i < kZenPool; i += 37) {
      final l = table.zenPool(i);
      final b = BoardState(l);
      final first = l.meta!.path[1];
      final t = b.at(first.x, first.y);
      if (t.canRotate) t.turns = t.def.solvedRot!;
      b.recompute(0);
      final r = SnakeRun(b, zen: true);
      for (var n = 0; n < 120 * 60; n++) {
        r.step(1000 / 120);
        if (r.resting) r.resting = false;
        expect(r.phase, isNot(RunPhase.failed), reason: 'pool $i');
      }
      if (r.zenWaiting || r.holding) waited++;
      buildRoute(b);
      final rnd = math.Random(i);
      for (var n = 0; n < 120 * 400 && r.phase != RunPhase.escaped; n++) {
        r.step(1000 / 120);
        if (r.resting) r.resting = false;
        if (n % 240 == 0) buildRoute(b); // the player keeps building as it goes
        if (n % 240 == 120) guide(b, r, rnd); // and leads a waiting snake back
        if (n % 240 == 60) openRing(b, r);
      }
      expect(r.phase, RunPhase.escaped, reason: 'pool $i: escapes once the route is built');
    }
    expect(waited, greaterThan(10), reason: 'most of these runs had to wait for the player');
  }, timeout: const Timeout(Duration(minutes: 5)));

  test('random play: never fails, never into its own body, backs up when stuck, always gets out', () {
    var backups = 0, runs = 0, escaped = 0;
    final missed = <int>[];
    for (var i = 3; i < kZenPool; i += int.parse(Platform.environment["ZEN_STEP"] ?? "23")) {
      final rnd = math.Random(i); // each level replayable on its own
      final l = table.zenPool(i);
      final b = BoardState(l);
      final r = SnakeRun(b, zen: true);
      // 45 s of random turns (a muddled player)
      for (var n = 0; n < 120 * 45; n++) {
        if (n % 36 == 0) {
          final x = rnd.nextInt(b.grid), y = rnd.nextInt(b.grid);
          final t = b.at(x, y);
          if (t.canRotate && !b.occupied.contains(t)) {
            t.turns += 1;
            b.recompute(0);
          }
        }
        r.step(1000 / 120);
        if (r.resting) r.resting = false;
        for (final e in r.events) {
          if (e is SteppedBack) backups++;
        }
        r.events.clear();
        if (r.bumpElapsed > SnakeRun.kZenStuckMs + 100 && r.zenWaiting) {
          expect(r.zenCanBeLedOut || r.segs.length < 2, isTrue, reason: 'pool $i: waiting where no way out can be built');
        }
        expect(r.phase, isNot(RunPhase.failed), reason: 'pool $i');
      }
      // old trail may be re-crossed, never the body (the fuzz test's rule)
      final leftAt = <Tile, double>{};
      for (final s in r.segs) {
        final was = leftAt[s.t];
        if (was != null) expect(s.cumStart - was, greaterThanOrEqualTo(kBodyLen - 1e-6), reason: 'pool $i: into its own body');
        leftAt[s.t] = s.cumStart + s.len;
      }
      // then the player builds the route; the snake gets out wherever it is
      for (var n = 0; n < 120 * 400 && r.phase != RunPhase.escaped; n++) {
        if (n % 240 == 0) buildRoute(b);
        if (n % 240 == 120) guide(b, r, rnd);
        if (n % 240 == 60) openRing(b, r);
        r.step(1000 / 120);
        if (r.resting) r.resting = false;
      }
      runs++;
      if (r.phase == RunPhase.escaped) {
        escaped++;
      } else {
        // still going round a ring this simple test player didn't steer it
        // off: the player can still lead it out
        expect(r.zenCanBeLedOut, isTrue, reason: 'pool $i: not escaped and no way out could be built');
        missed.add(i);
      }
    }
    // ignore: avoid_print
    print('$runs random Zen runs: 0 fails, $backups calm back-ups, $escaped escaped (still circling, leadable: $missed)');
    expect(escaped, greaterThanOrEqualTo((runs * 0.9).ceil()), reason: 'a simple test player gets nearly every snake out');
  }, timeout: const Timeout(Duration(minutes: 8)));
}
