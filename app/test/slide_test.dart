// ===== Q-1: SLIDE LAB (beta only) =====
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:wiggle_loop/slide/slide_core.dart';
import 'package:wiggle_loop/slide/slide_play.dart';

String summary(int L) {
  final lv = buildSlideLevel(L);
  return '$L ${lv.n}x${lv.n} par ${lv.par} ${lv.goals.map((g) => g.type + (g.type == 'escape' ? '' : '${g.need}')).join(',')}';
}

/// A hand-made 5×5 board of plain straights in the colours of [rows] (level 30's rules).
SlidePlay board(List<String> rows) {
  final p = SlidePlay(buildSlideLevel(30));
  p.grid = [
    for (final r in rows) [for (final ch in r.split('')) SlideTile(SlideType.straight, 0, int.parse(ch))]
  ];
  p.conn = {};
  return p;
}

void main() {
  test('every level (60 designed + 30 endless) can be cleared with every goal met', () {
    for (var L = 1; L <= 90; L++) {
      expect(SlidePlay.solveCheck(buildSlideLevel(L)), isEmpty, reason: 'level $L');
    }
  });

  test('the owner (Q-1d): merge EVERYTHING on every level and there is still a way out', () {
    for (var L = 1; L <= 90; L++) {
      expect(SlidePlay.solveCheck(buildSlideLevel(L), mergeAll: true), isEmpty, reason: 'level $L after every merge');
    }
  });

  test('a merge never changes the pieces: shapes, turns and gaps stay where they were', () {
    for (var L = 1; L <= 90; L++) {
      final p = SlidePlay(buildSlideLevel(L));
      final before = [for (final row in p.grid) [for (final t in row) t == null ? '.' : '${t.type.name}${t.rot % 4}']];
      final made = p.mergeEverything();
      if (L <= 2) expect(made, greaterThan(0));
      for (var y = 0; y < p.n; y++) {
        for (var x = 0; x < p.n; x++) {
          final t = p.grid[y][x];
          final now = t == null ? '.' : '${t.type.name}${t.rot % 4}';
          if (before[y][x].startsWith('crate')) continue; // a crate can break into a gap
          expect(now, before[y][x], reason: 'level $L cell $x,$y');
        }
      }
    }
  });

  test('no level starts solved: the scrambled boards trap the snake', () {
    for (var L = 1; L <= 60; L++) {
      expect(SlidePlay.solveCheck(buildSlideLevel(L), scrambled: true), isNotEmpty, reason: 'level $L');
    }
  });

  test('the same levels as the prototype page (seeded, identical on every device)', () {
    final want = File('test/fixtures/slide_levels.txt').readAsLinesSync().where((l) => l.trim().isNotEmpty).toList();
    expect(want, hasLength(60));
    for (var i = 0; i < 60; i++) {
      expect(summary(i + 1), want[i]);
    }
  });

  test('the owner: merging from level 1, a ready pair to merge on every level, blasts to try from level 3', () {
    for (var L = 1; L <= 60; L++) {
      final p = SlidePlay(buildSlideLevel(L));
      var canMerge = false, canBlast = false;
      for (var y = 0; y < p.n; y++) {
        for (var x = 0; x < p.n; x++) {
          for (var d = 0; d < 4; d++) {
            final nx = x + kDX[d], ny = y + kDY[d];
            if (p.at(x, y) == null || p.at(nx, ny) == null || p.liftRefusal(x, y) != null || p.mergeRefusal(x, y, nx, ny) != null) continue;
            canMerge = true;
            if (p.at(x, y)!.power != null && p.at(nx, ny)!.power != null) canBlast = true;
          }
        }
      }
      expect(canMerge, isTrue, reason: 'level $L has a merge ready');
      if (L == 3) expect(canBlast, isTrue, reason: 'level 3 shows a super blast');
    }
  });

  test('merges by group size: 2 → power, 3 → super, 4+ → MEGA', () {
    var p = board(['00122', '11222', '33333', '33333', '33333']);
    var r = p.applyMerge(p.grid[0][0]!, p.grid[0][1]!, 1, 0, ax: 0, ay: 0);
    expect((r.$1, p.grid[0][1]!.tier, r.$2.length), ('power', 1, 0));
    p = board(['00022', '11122', '33333', '33333', '33333']);
    r = p.applyMerge(p.grid[0][0]!, p.grid[0][1]!, 1, 0, ax: 0, ay: 0);
    expect((r.$1, p.grid[0][1]!.tier, r.$2.length, p.grid[0][2]!.type, p.grid[0][2]!.c != 0), ('super', 2, 1, SlideType.straight, true), reason: 'a fresh block of the same shape fills the member’s place');
    p = board(['00022', '10122', '33333', '33333', '33333']);
    r = p.applyMerge(p.grid[0][0]!, p.grid[0][1]!, 1, 0, ax: 0, ay: 0);
    expect((r.$1, p.grid[0][1]!.tier, r.$2.length), ('mega', 3, 2));
    p = board(['00022', '11122', '33333', '33333', '33333']);
    p.makePower(p.grid[0][1]!, PowerKind.sun, 1);
    p.applyMerge(p.grid[0][0]!, p.grid[0][1]!, 1, 0, ax: 0, ay: 0);
    expect((p.grid[0][1]!.tier, p.grid[0][1]!.power), (3, PowerKind.sun), reason: 'a power block levels up by what it swallows');
  });

  test('the owner (Q-1c): same-colour power blocks merge, tiers add up, past MEGA the colour blasts', () {
    var p = board(['00222', '11122', '33333', '33333', '33333']);
    p.makePower(p.grid[0][0]!, PowerKind.sun, 1);
    p.makePower(p.grid[0][1]!, PowerKind.sun, 1);
    expect(p.mergeRefusal(0, 0, 1, 0), isNull);
    var r = p.applyMerge(p.grid[0][0]!, p.grid[0][1]!, 1, 0, ax: 0, ay: 0);
    expect((r.$1, p.grid[0][1]!.tier), ('mega', 3), reason: 'power 1 + power 1 = MEGA');
    // the owner's screenshot: a column of same-colour power blocks merges into one
    p = board(['02222', '02222', '02222', '02222', '11111']);
    for (var y = 0; y < 4; y++) {
      p.makePower(p.grid[y][0]!, PowerKind.shield, 1);
    }
    r = p.applyMerge(p.grid[0][0]!, p.grid[1][0]!, 0, 1, ax: 0, ay: 0);
    expect(r.$1, 'Fortress! +3 shields', reason: 'four powers go past MEGA: the colour blasts');
    expect((p.grid[1][0]!.tier, p.grid[2][0]!.power, p.grid[3][0]!.power, p.grid[0][0]!.power), (3, null, null, null));
    // levels 1-2: no blasts yet, so past MEGA is refused, but power + power merges
    final q = SlidePlay(buildSlideLevel(1));
    q.grid = [
      for (final row in ['00222', '11122', '33333', '33333', '33333']) [for (final ch in row.split('')) SlideTile(SlideType.straight, 0, int.parse(ch))]
    ];
    q.conn = {};
    q.makePower(q.grid[0][0]!, PowerKind.sun, 1);
    q.makePower(q.grid[0][1]!, PowerKind.sun, 1);
    expect(q.mergeRefusal(0, 0, 1, 0), isNull);
    q.makePower(q.grid[0][1]!, PowerKind.sun, 3);
    expect(q.mergeRefusal(0, 0, 1, 0), startsWith('Already MEGA'));
  });

  test('power + power: super blasts', () {
    void ice(SlidePlay p, int x, int y) => p.grid[y][x]!.ice = 2;
    var p = board(['01222', '22222', '22222', '22222', '22222']);
    p.makePower(p.grid[0][0]!, PowerKind.sun, 1);
    p.makePower(p.grid[0][1]!, PowerKind.sun, 1);
    ice(p, 4, 4);
    ice(p, 3, 2);
    expect(p.applyMerge(p.grid[0][0]!, p.grid[0][1]!, 1, 0).$1, 'Solar flare!');
    expect((p.grid[4][4]!.ice, p.grid[2][3]!.ice, p.grid[0][1]!.power), (1, 1, null));

    p = board(['01222', '22222', '22222', '22222', '22222']);
    p.makePower(p.grid[0][0]!, PowerKind.sun, 3);
    p.makePower(p.grid[0][1]!, PowerKind.boost, 1);
    ice(p, 4, 4);
    p.grid[2][2] = SlideTile(SlideType.crate, 0)..layers = 2;
    expect(p.applyMerge(p.grid[0][0]!, p.grid[0][1]!, 1, 0).$1, 'Mega blast!');
    expect((p.grid[4][4]!.ice, p.grid[2][2]), (0, null));

    p = board(['01222', '22222', '22222', '22222', '22222']);
    p.makePower(p.grid[0][0]!, PowerKind.shield, 1);
    p.makePower(p.grid[0][1]!, PowerKind.shield, 1);
    expect(p.applyMerge(p.grid[0][0]!, p.grid[0][1]!, 1, 0).$1, startsWith('Fortress'));
    expect(p.prog['bank'], 3);

    p = board(['01222', '22222', '22222', '22222', '22222']);
    p.makePower(p.grid[0][0]!, PowerKind.bridge, 1);
    p.makePower(p.grid[0][1]!, PowerKind.bridge, 1);
    expect(p.applyMerge(p.grid[0][0]!, p.grid[0][1]!, 1, 0).$1, 'Crossroads!');
    expect((p.grid[0][1]!.power, p.grid[0][1]!.tier, p.grid[0][1]!.type), (PowerKind.bridge, 3, SlideType.straight));

    p = board(['01111', '22222', '22222', '22222', '22222']);
    p.makePower(p.grid[0][0]!, PowerKind.prism, 1);
    p.makePower(p.grid[0][1]!, PowerKind.bloom, 1);
    expect(p.applyMerge(p.grid[0][0]!, p.grid[0][1]!, 1, 0).$1, 'Rainbow!');
    expect(p.grid.expand((r) => r).where((t) => t != null && t.c == 1 && t.power == PowerKind.bloom), hasLength(4));

    p = board(['01222', '22222', '22222', '22222', '22222']);
    p.makePower(p.grid[0][0]!, PowerKind.boost, 1);
    p.makePower(p.grid[0][1]!, PowerKind.bloom, 1);
    ice(p, 1, 4);
    ice(p, 4, 4);
    expect(p.applyMerge(p.grid[0][0]!, p.grid[0][1]!, 1, 0).$1, 'Firework!');
    expect((p.grid[4][1]!.ice, p.grid[4][4]!.ice), (1, 2));
  });

  test('a Fortress banks shields for the run; the Wand makes a power block', () {
    final p = SlidePlay(buildSlideLevel(30))..prog['bank'] = 3;
    p.go();
    expect(p.snake!.shield, 3);
    final q = SlidePlay(buildSlideLevel(30));
    final (x, y) = [
      for (var y = 0; y < q.n; y++)
        for (var x = 0; x < q.n; x++)
          if (q.grid[y][x] != null && !q.grid[y][x]!.fixed && q.grid[y][x]!.power == null) (x, y)
    ].first;
    final before = q.boosters['wand']!;
    expect(q.useWand(x, y), isNull);
    expect(q.grid[y][x]!.power, q.pack[q.grid[y][x]!.c].kind);
    expect(q.boosters['wand'], before - 1);
    expect(q.undo(), isTrue);
    expect(q.grid[y][x]!.power, isNull);
  });

  test('taps turn, drops slide into gaps, refusals say why', () {
    final p = SlidePlay(buildSlideLevel(2));
    final den = findIn(p.grid, SlideType.den)!;
    expect(p.tap(den.$1, den.$2), isFalse);
    expect(p.fx.last.kind, 'refuse');
    // find a block beside a gap and slide it
    for (var y = 0; y < p.n; y++) {
      for (var x = 0; x < p.n; x++) {
        for (var d = 0; d < 4; d++) {
          final t = p.at(x, y), nx = x + kDX[d], ny = y + kDY[d];
          if (t == null || !t.movable || nx < 0 || ny < 0 || nx >= p.n || ny >= p.n || p.grid[ny][nx] != null) continue;
          expect(p.drop(x, y, d), 'slide');
          expect(p.grid[ny][nx], same(t));
          expect(p.moves, 1);
          return;
        }
      }
    }
    fail('no slide found');
  });
}
