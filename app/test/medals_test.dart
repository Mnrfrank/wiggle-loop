// ===== F-11: SPEED MEDALS tests =====
// Targets are derived from each level, ordered, and REACHABLE: a simulated
// player who builds the 3-star route at the gold pace (0.45 s per tap, den
// neighbour last, real snake rules incl. the 650 ms wind-up) earns gold on all
// 500 levels with all 3 stars. Shortcuts are always faster than the 3-star run.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:wiggle_loop/board/board_state.dart';
import 'package:wiggle_loop/board/routes.dart';
import 'package:wiggle_loop/board/snake.dart';
import 'package:wiggle_loop/board/edges.dart';
import 'package:wiggle_loop/levels/chapters.dart';
import 'package:wiggle_loop/levels/generator.dart';
import 'package:wiggle_loop/meta/medals.dart';
import 'package:wiggle_loop/meta/progress.dart';

/// Builds the 3-star route at [perTap] seconds per action (a hold for 3 turns),
/// the den's route neighbour last, stepping the real snake the whole time.
/// Returns (phase, stars, seconds on the medal clock).
(RunPhase, int, double) playBuildFirst(BoardState b, double perTap) {
  final m = b.level.meta!;
  final want = routeTurns(b, {for (var k = 0; k < m.detours.length; k++) k});
  final first = m.path[1];
  final order = want.keys.toList()..sort((a, c) => (a.x == first.x && a.y == first.y ? 1 : 0) - (c.x == first.x && c.y == first.y ? 1 : 0));
  final run = SnakeRun(b);
  var ms = 0.0;
  void wait(double sec) {
    for (var n = 0; n < (sec * 120).round(); n++) {
      if (run.phase == RunPhase.escaped || run.phase == RunPhase.failed) return;
      if (run.resting) {
        run.resting = false;
        continue;
      }
      run.step(1000 / 120);
      ms += 1000 / 120;
    }
  }

  for (final t in order) {
    var k = 0;
    while (k < 4 && !sameEdges(t.type, t.turns + k, want[t]!)) {
      k++;
    }
    if (k == 0 || k == 4) continue;
    for (final step in k == 3 ? const [-1] : List.filled(k, 1)) {
      wait(perTap);
      b.rotate(t, step, ms, t.turns.toDouble());
    }
  }
  wait(900);
  return (run.phase, run.starsCollected, (ms - run.bonusMs) / 1000); // apples count, as in the game
}

void main() {
  final table = LevelTable(LevelTable.parsePaintings(
      jsonDecode(File('assets/levels/paintings.json').readAsStringSync()) as Map<String, dynamic>));

  test('medal ladder: ordered, rounded to 0.5 s, and shortcuts are always faster than the 3-star run', () {
    for (var i = 0; i < kLevelCount; i++) {
      final l = table.level(i);
      final m = medalTimes(l);
      expect(m.taps, greaterThan(0));
      expect(m.gold, greaterThan(m.travel));
      expect(m.gold, lessThan(m.silver));
      expect(m.silver, lessThan(m.bronze));
      for (final t in [m.gold, m.silver, m.bronze]) {
        expect(t * 2, t * 2.roundToDouble());
      }
      expect(travelSeconds(l, const {}), lessThan(m.travel), reason: 'level ${i + 1}: the shortcut run is not faster');
      expect(m.of(m.gold), Medal.gold);
      expect(m.of(m.gold + 0.01), Medal.silver);
      expect(m.of(m.bronze + 0.01), Medal.none);
    }
  });

  test('gold is reachable WITH 3 stars on all 500 levels (build-first player at the gold pace)', () {
    final bad = <String>[];
    var spare = 0.0;
    for (var i = 0; i < kLevelCount; i++) {
      final l = table.level(i);
      final m = medalTimes(l);
      final (ph, stars, sec) = playBuildFirst(BoardState(l), kGoldPerTap);
      if (ph != RunPhase.escaped || stars != 3 || m.of(sec) != Medal.gold) {
        bad.add('L${i + 1}: ${ph.name} $stars★ ${sec.toStringAsFixed(2)} s vs gold ${m.gold}');
      }
      spare += m.gold - sec;
    }
    expect(bad, isEmpty, reason: bad.take(10).join('\n'));
    // ignore: avoid_print
    print('500/500 levels: gold with 3 stars at ${kGoldPerTap}s/tap (mean spare ${(spare / kLevelCount).toStringAsFixed(2)} s)');
  });

  test('medal records: best time and best medal only ever improve, and survive a save', () {
    final p = Progress();
    expect(p.recordRun(4, 20000, Medal.silver.index), (true, true));
    expect(p.recordRun(4, 25000, Medal.gold.index), (false, true), reason: 'a slower run can still not lower the best time');
    expect(p.recordRun(4, 18000, Medal.bronze.index), (true, false));
    expect(p.bestMs[4], 18000);
    expect(p.medal[4], Medal.gold.index);
    expect(p.medalCount, (1, 0, 0));
    final back = Progress.fromJson(jsonDecode(jsonEncode(p.toJson())) as Map<String, dynamic>);
    expect((back.bestMs[4], back.medal[4]), (18000, 3));
    expect(Progress.fromJson({'order': Progress.kOrderVersion, 'medal': {'4': 99, 'x': 1}}).medal, {4: 3});
  });

  test('time format', () {
    expect(formatTime(9.04), '9.0 s');
    expect(formatTime(64.5), '1:04.5');
  });
}
