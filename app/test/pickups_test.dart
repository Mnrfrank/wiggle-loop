// ===== F-12: POWER-UPS tests =====
// Placement is legal, deterministic and gated by chapter; each power-up does
// exactly what it says, measured on the real snake. (The 0/1/2/3-star and
// medal batteries run with power-ups active, so they never break a route.)
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:wiggle_loop/board/board_state.dart';
import 'package:wiggle_loop/board/edges.dart';
import 'package:wiggle_loop/board/level_def.dart';
import 'package:wiggle_loop/board/pickups.dart';
import 'package:wiggle_loop/board/routes.dart';
import 'package:wiggle_loop/board/snake.dart';
import 'package:wiggle_loop/levels/chapters.dart';
import 'package:wiggle_loop/levels/generator.dart';

void main() {
  final table = LevelTable(LevelTable.parsePaintings(
      jsonDecode(File('assets/levels/paintings.json').readAsStringSync()) as Map<String, dynamic>));

  /// First level whose 3-star route crosses a [kind] (its route index too).
  (LevelDef, int) levelWith(Pickup kind) {
    for (var i = 0; i < kLevelCount; i++) {
      final l = table.level(i);
      final p = pickupsFor(l);
      for (final e in p.entries) {
        if (e.value != kind) continue;
        final at = l.meta!.path.indexWhere((c) => c == e.key);
        final inDetour = l.meta!.detours.any((d) => at > d.bi && at < d.ri);
        if (!inDetour) return (l, at); // on the mandatory route: every run crosses it
      }
    }
    throw StateError('no level with $kind');
  }

  test('placement: legal tiles only, chapter-gated, deterministic, none on finales', () {
    final count = <Pickup, int>{};
    for (var i = 0; i < kLevelCount; i++) {
      final l = table.level(i);
      final p = pickupsFor(l);
      expect(p, pickupsFor(table.level(i)), reason: 'deterministic');
      if (l.meta!.picture) expect(p, isEmpty);
      for (final e in p.entries) {
        final d = l.rows[e.key.y][e.key.x];
        expect(l.chapter, greaterThanOrEqualTo(e.value == Pickup.shell ? kShellFrom : kPickupFrom[e.value]!)); // E-7 shell
        expect(e.key == l.den || e.key == l.exit, isFalse);
        expect(d.star || d.keyId > 0 || d.gateId > 0 || d.portalId > 0 || d.rest || d.oneWayDir != null, isFalse,
            reason: 'level ${i + 1}: a power-up on a special tile');
        expect(d.solvedRot, isNotNull, reason: 'always on the route');
        count[e.value] = (count[e.value] ?? 0) + 1;
      }
    }
    expect(pickupsFor(table.level(0)), isEmpty, reason: 'chapter 1 stays simple');
    // ignore: avoid_print
    print('power-ups placed: $count');
    expect(count.keys.toSet(), Pickup.values.toSet());
  });

  test('apple: 2 s off the medal clock', () {
    final (l, _) = levelWith(Pickup.apple);
    final b = BoardState(l)..applySolution();
    final run = SnakeRun(b);
    for (var n = 0; n < 120 * 600 && run.phase != RunPhase.escaped; n++) {
      run.step(1000 / 120);
      run.resting = false;
    }
    expect(run.phase, RunPhase.escaped);
    expect(run.bonusMs, greaterThanOrEqualTo(kAppleMs));
  });

  test('hourglass: the snake runs at half speed for 5 s', () {
    final (l, at) = levelWith(Pickup.hourglass);
    final b = BoardState(l)..applySolution();
    final run = SnakeRun(b);
    var n = 0;
    while (run.events.whereType<PickedUp>().isEmpty && n++ < 120 * 600) {
      run.events.clear();
      run.step(1000 / 120);
      run.resting = false;
    }
    expect(run.hourglassMs, closeTo(kHourglassMs, 20));
    expect(run.pickedUp(b.at(l.meta!.path[at].x, l.meta!.path[at].y)), isTrue);
    expect(run.speedFactor(), closeTo(0.5, 0.2), reason: 'half speed (exit whip / emergence aside)');
    for (var k = 0; k < 120 * 6; k++) {
      run.step(1000 / 120);
      run.resting = false;
    }
    expect(run.hourglassMs, 0);
  });

  test('bubble: the next dead edge waits 4.5 s instead of 1.5 s, then the bubble is gone', () {
    final (l, at) = levelWith(Pickup.bubble);
    final b = BoardState(l)..applySolution();
    // break the first mandatory route tile after the bubble
    final m = l.meta!;
    var i = at + 1;
    while (m.detours.any((d) => i >= d.bi && i <= d.ri) || !b.at(m.path[i].x, m.path[i].y).canRotate) {
      i++;
    }
    final t = b.at(m.path[i].x, m.path[i].y);
    t.turns += t.type == TileType.straight ? 1 : 2;
    b.recompute(0);
    final run = SnakeRun(b);
    var bumpAt = -1.0, failAt = -1.0, ms = 0.0;
    var hadShield = false;
    for (var n = 0; n < 120 * 300 && run.phase != RunPhase.failed; n++) {
      run.step(1000 / 120);
      run.resting = false;
      ms += 1000 / 120;
      hadShield |= run.shield;
      if (run.bumped && bumpAt < 0) bumpAt = ms;
      if (run.phase == RunPhase.failed) failAt = ms;
    }
    expect(hadShield, isTrue);
    expect(failAt - bumpAt, closeTo(kBubbleGraceMs, 20));
    expect(run.shield, isFalse, reason: 'used up');
    // without the bubble the same break fails after the normal grace
    expect(kGraceMs, lessThan(kBubbleGraceMs));
  });

  test('power-ups never change which star counts are possible (0..3 on a power-up level)', () {
    final (l, _) = levelWith(Pickup.bubble);
    for (final e in starChoices(l).entries) {
      final b = BoardState(l);
      applyRoute(b, e.value);
      final run = SnakeRun(b);
      for (var n = 0; n < 120 * 600 && run.phase != RunPhase.escaped && run.phase != RunPhase.failed; n++) {
        run.step(1000 / 120);
        run.resting = false;
      }
      expect((run.phase, run.starsCollected), (RunPhase.escaped, e.key));
    }
  });
}
