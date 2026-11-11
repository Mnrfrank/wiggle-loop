// The escape battery (CLAUDE.md V2-6 / P-4), headless in Dart: every level is
// run twice by the real snake logic —
//  A) 3-star route: every shortcut chord closed  -> must escape with 3 stars
//  B) lazy route: canonical solution, shortcuts open -> must escape
//     (0 stars from chapter 2 on; chapter 1 teaches with stars on the path)
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:wiggle_loop/board/board_state.dart';
import 'package:wiggle_loop/board/edges.dart';
import 'package:wiggle_loop/board/level_def.dart';
import 'package:wiggle_loop/board/snake.dart';
import 'package:wiggle_loop/levels/chapters.dart';
import 'package:wiggle_loop/levels/generator.dart';

int _dir(Cell a, Cell b) => b.x - a.x == 1 ? 1 : b.x - a.x == -1 ? 3 : b.y - a.y == 1 ? 2 : 0;

/// Closes every chord (one tee per chord: its closed edge faces the shortcut,
/// so it opens prev + next + an outward 4th edge). With [quiet], also turns a
/// free decoy away from that 4th edge — what a player routing for 3 stars does.
/// Same procedure as the web battery (P-4).
void closeShortcuts(BoardState b, {bool quiet = false}) {
  final m = b.level.meta!;
  for (final dt in m.detours) {
    final c = m.path[dt.bi], t = b.at(c.x, c.y);
    final chord = _dir(c, m.path[dt.ri]);
    for (var r = 0; r < 4; r++) {
      if (edgesOf(TileType.tee, r)[chord] == 0) {
        t.turns = r;
        break;
      }
    }
    if (!quiet) continue;
    final extra = 6 - _dir(c, m.path[dt.bi - 1]) - _dir(c, m.path[dt.bi + 1]) - chord;
    final nx = c.x + Dir.dx[extra], ny = c.y + Dir.dy[extra];
    if (nx < 0 || ny < 0 || nx >= b.grid || ny >= b.grid) continue;
    final d = b.at(nx, ny);
    if (d.onRoute || !d.canRotate || d.type == TileType.cross) continue;
    for (var r = 0; r < 4; r++) {
      if (edgesOf(d.type, r)[Dir.opposite(extra)] == 0) {
        d.turns = r;
        break;
      }
    }
  }
  b.recompute(0);
}

(RunPhase, int) runToEnd(BoardState b) {
  final run = SnakeRun(b);
  for (var n = 0; n < 120 * 600 && (run.phase == RunPhase.build || run.phase == RunPhase.run); n++) {
    run.step(1000 / 120);
    if (run.resting) run.resting = false; // skip rest-pad waits
  }
  return (run.phase, run.starsCollected);
}

void main() {
  test('all 500 levels escape on the 3-star route (3 stars) and the lazy route', () {
    final table = LevelTable(LevelTable.parsePaintings(
        jsonDecode(File('assets/levels/paintings.json').readAsStringSync()) as Map<String, dynamic>));
    final bad = <String>[];
    var quieted = 0;
    for (var i = 0; i < kLevelCount; i++) {
      final def = table.level(i);
      final lazy = BoardState(def)..applySolution();
      final (pb, sb) = runToEnd(lazy);
      final wantB = def.chapter == 1 ? 3 : 0;
      var full = BoardState(def)..applySolution();
      if (def.chapter > 1) closeShortcuts(full);
      var (pa, sa) = runToEnd(full);
      if (pa == RunPhase.escaped && sa < 3 || pa == RunPhase.failed) {
        full = BoardState(def)..applySolution();
        if (def.chapter > 1) closeShortcuts(full, quiet: true);
        (pa, sa) = runToEnd(full);
        quieted++;
      }
      if (pa != RunPhase.escaped || sa != 3 || pb != RunPhase.escaped || sb != wantB) {
        bad.add('L${i + 1}: 3★ ${pa.name}/$sa  lazy ${pb.name}/$sb (want $wantB)');
      }
    }
    expect(bad, isEmpty, reason: bad.take(12).join('\n'));
    // ignore: avoid_print
    print('500/500 levels: 3-star route + lazy route escape ($quieted needed a decoy turned away)');
  });

  test('grace bump: a dead edge waits 1.5 s, then fails', () {
    final table = LevelTable(LevelTable.parsePaintings(
        jsonDecode(File('assets/levels/paintings.json').readAsStringSync()) as Map<String, dynamic>));
    final b = BoardState(table.level(0))..applySolution();
    final run = SnakeRun(b);
    // break the route one tile after the den neighbour, then let the snake go
    final p = b.level.meta!.path;
    final t = b.at(p[3].x, p[3].y);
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
}
