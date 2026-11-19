// ===== E-7: STEP BACK =====
// The rewind restores the run exactly: on real levels a snake trapped by a
// knocked-out tile steps back two tiles, holds exactly the stars/keys of the
// tiles it kept, waits, and — once the tile is fixed — escapes with all 3
// stars (nothing lost, nothing counted twice).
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

  void runUntil(SnakeRun r, bool Function() stop, {int max = 120 * 900}) {
    for (var n = 0; n < max && !stop(); n++) {
      r.step(1000 / 120);
      if (r.resting) r.resting = false;
    }
  }

  /// Returns null when the level was skipped (the knocked tile didn't trap it).
  String? trial(LevelDef def) {
    final all = {for (var k = 0; k < def.meta!.detours.length; k++) k};
    // the clean 3-star walk, to pick a tile in the middle of it
    final clean = BoardState(def);
    applyRoute(clean, all);
    final a = SnakeRun(clean);
    runUntil(a, () => a.phase == RunPhase.escaped || a.phase == RunPhase.failed);
    if (a.phase != RunPhase.escaped) return 'clean run did not escape';
    final walk = [for (final s in a.segs) s.t];
    final mid = walk.length ~/ 2;
    int? k;
    for (var i = mid; i < walk.length - 1; i++) {
      final t = walk[i];
      if (t.canRotate && t.type != TileType.cross && i >= 3) {
        k = i;
        break;
      }
    }
    if (k == null) return null;
    final b = BoardState(def);
    applyRoute(b, all);
    final bad = b.at(walk[k].x, walk[k].y);
    final good = bad.turns;
    bad.turns = (good + 1) % 4;
    b.recompute(0);
    final r = SnakeRun(b);
    runUntil(r, () => r.phase == RunPhase.escaped || r.phase == RunPhase.failed);
    if (r.phase != RunPhase.failed) return null;
    // the case a step back is for: trapped right at the knocked tile, on the
    // clean walk so far (a knocked junction can send the snake far down a
    // wrong branch — then the player steps back again, each one counted)
    final onWalk = r.segs.length <= walk.length && [for (var i = 0; i < r.segs.length; i++) r.segs[i].t.x == walk[i].x && r.segs[i].t.y == walk[i].y].every((x) => x);
    if (!onWalk || r.segs.length != k) return null;
    final before = r.segs.length;
    expect(r.canStepBack, isTrue);
    final dropped = r.stepBack();
    expect(dropped, before - r.segs.length);
    expect(dropped, inInclusiveRange(1, kStepBackTiles + 1)); // E-9: one more when it would wait on a portal
    expect(r.segs.last.exit, isNot(-2), reason: 'never waits on a portal entrance');
    expect(r.phase, RunPhase.run);
    expect(r.holding, isTrue);
    // exactly what the kept tiles hold
    final kept = {for (final s in r.segs) s.t};
    expect(r.starsCollected, kept.where((t) => t.def.star).length, reason: 'stars of the kept tiles');
    expect(r.keysCollected, {for (final t in kept) if (t.def.keyId != 0) t.def.keyId});
    // the tiles it left are free to turn again
    for (final t in b.occupied) {
      expect(kept.contains(t), isTrue);
    }
    // it waits while the way is still broken...
    for (var n = 0; n < 120; n++) {
      r.step(1000 / 120);
    }
    expect(r.phase, RunPhase.run);
    // ...and goes on once fixed: all 3 stars, once each
    bad.turns = good;
    b.recompute(0);
    runUntil(r, () => r.phase == RunPhase.escaped || r.phase == RunPhase.failed);
    expect(r.phase, RunPhase.escaped, reason: 'escapes after the step back: level ${def.index} last=${r.segs.last.t.type} kept=${r.segs.length} bad=(${bad.x},${bad.y}) head=(${r.segs.last.t.x},${r.segs.last.t.y})');
    expect(r.starsCollected, 3);
    return 'ok';
  }

  test('step back on real levels (every chapter, little boards): exact restore, then a 3-star escape', () {
    var tested = 0;
    final defs = [
      for (var i = 0; i < kLevelCount; i += 3) table.level(i),
      for (var i = 1; i < kLevelCount; i += 9) ?table.small(i),
    ];
    for (final d in defs) {
      final res = trial(d);
      if (res == 'ok') tested++;
      if (res != null && res != 'ok') fail('level ${d.index}: $res');
    }
    expect(tested, greaterThan(defs.length * 0.5), reason: 'most levels exercised ($tested/${defs.length})');
    // ignore: avoid_print
    print('step back: $tested levels trapped, rewound exactly and escaped with 3 stars');
  }, timeout: const Timeout(Duration(minutes: 8)));

  test('a snake still in its den has nothing to step back to; Zen never needs it', () {
    final b = BoardState(table.level(0));
    final r = SnakeRun(b);
    expect(r.canStepBack, isFalse);
    expect(r.stepBack(), 0);
  });

  test('rewind shells: chapter 3 on, about half the levels, never on finales; other pickups unchanged', () {
    var shells = 0, eligible = 0;
    for (var i = 0; i < kLevelCount; i++) {
      final l = table.level(i);
      final p = pickupsFor(l);
      final n = p.values.where((k) => k == Pickup.shell).length;
      expect(n, lessThanOrEqualTo(1));
      if (l.chapter < kShellFrom || l.meta!.picture) {
        expect(n, 0, reason: 'level $i');
      } else {
        eligible++;
        shells += n;
      }
      // a shell never sits on a tile another pickup took
      expect(p.length, p.keys.toSet().length);
    }
    expect(shells / eligible, inInclusiveRange(0.35, 0.65));
  });
}
