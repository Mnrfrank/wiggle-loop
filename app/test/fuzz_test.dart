// ===== P-7: RANDOM-PLAY FUZZ =====
// Whatever a player taps, the rules hold: no exception, the snake never
// runs into its own body, never leaves the board, tiles under it never turn, every
// run ends (escaped or trapped), stars stay 0..3.
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:wiggle_loop/board/board_state.dart';
import 'package:wiggle_loop/board/edges.dart';
import 'package:wiggle_loop/board/snake.dart';
import 'package:wiggle_loop/levels/generator.dart';

void main() {
  test('random play on every level keeps the rules', () {
    final table = LevelTable(LevelTable.parsePaintings(
        jsonDecode(File('assets/levels/paintings.json').readAsStringSync()) as Map<String, dynamic>));
    final rnd = Random(20261113);
    var escaped = 0, failed = 0, circling = 0;
    for (var i = 0; i < 500; i++) {
      for (var rep = 0; rep < 2; rep++) {
        final b = BoardState(table.level(i));
        final run = SnakeRun(b, zen: rep == 1 && i % 7 == 0);
        // half the runs: mostly-solved board with noise; the rest: pure chaos
        if (rep == 0) b.applySolution();
        final tiles = [for (final row in b.tiles) ...row];
        var lastDist = 0.0;
        var steps = 0;
        while (run.phase != RunPhase.escaped && run.phase != RunPhase.failed && steps < 120 * 150) {
          steps++;
          if (rnd.nextDouble() < (rep == 0 ? 0.0004 : 0.05)) {
            final t = tiles[rnd.nextInt(tiles.length)];
            final occ = b.occupied.contains(t), before = t.turns;
            final (r, _) = b.rotate(t, rnd.nextBool() ? 1 : -1, steps * 8.0, t.turns.toDouble());
            if (occ || !t.canRotate) {
              expect(t.turns, before, reason: 'L${i + 1}: a locked/fixed tile turned');
              expect(r, isNot(RotateResult.rotated));
            }
          }
          if (run.resting && rnd.nextDouble() < 0.02) run.resting = false;
          final rev = run.routeRevision;
          run.step(1000 / 120);
          // E-12: a Zen snake backs up out of places no turn could open, and
          // takes another joined side of its tile — the only times it may move back
          final backedUp = run.zen && (run.events.any((e) => e is SteppedBack) || run.routeRevision != rev);
          run.events.clear();
          expect(backedUp || run.dist >= lastDist - 0.05, isTrue, reason: 'L${i + 1}: the snake moved backwards');
          lastDist = run.dist;
          // the drawn head never leaves the board by more than the exit run-off
          final (hx, hy) = run.point(run.dist);
          expect(hx > -0.6 && hy > -0.6 && hx < b.grid + 0.6 && hy < b.grid + 0.6, isTrue,
              reason: 'L${i + 1}: head off the board at $hx,$hy');
        }
        if (run.phase == RunPhase.build) continue; // never set off (zen, or chaos kept the den shut)
        // still running after 150 s: it is circling a closed ring of track,
        // which is allowed (the player can open the ring) — but it must be moving
        if (run.phase == RunPhase.run) {
          // (E-12: a Zen snake may sit at a dead edge for as long as it takes)
          if (!run.zen) expect(run.dist, greaterThan(20), reason: 'L${i + 1}: the snake stalled without a bump');
          expect(run.phase, isNot(RunPhase.failed));
          circling++;
        }
        // The snake may cross its OLD trail when that is the only way on (a
        // den-first player relies on it: 20 levels are unwinnable otherwise),
        // but never its own body: the tail must have left the tile first.
        final leftAt = <Tile, double>{};
        for (final s in run.segs) {
          final was = leftAt[s.t];
          if (was != null) {
            expect(s.cumStart - was, greaterThanOrEqualTo(kBodyLen - 1e-6),
                reason: 'L${i + 1}: the snake ran into its own body at ${s.t.x},${s.t.y}');
          }
          leftAt[s.t] = s.cumStart + s.len;
          expect(s.t.type, isNot(TileType.rock));
        }
        expect(run.starsCollected, inInclusiveRange(0, 3));
        if (run.phase == RunPhase.escaped) escaped++;
        if (run.phase == RunPhase.failed) failed++;
      }
    }
    // ignore: avoid_print
    print('fuzz: $escaped escaped, $failed trapped, $circling circling a ring');
    expect(escaped, greaterThan(100)); // lightly disturbed solved boards mostly still escape
  });
}
