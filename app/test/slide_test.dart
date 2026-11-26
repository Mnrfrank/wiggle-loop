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

  test('the owner (Q-1e): merges leave FEWER blocks, and every level always keeps a way home', () {
    var removedTotal = 0, keptTotal = 0;
    for (var L = 1; L <= 90; L++) {
      final lv = buildSlideLevel(L);
      expect(SlidePlay(lv).wayHome(), isNotNull, reason: 'level $L starts with a way home');
      expect(SlidePlay.solveCheck(lv, mergeAll: true), isEmpty, reason: 'level $L: merge everything, then the snake still reaches the flag');
      final p = SlidePlay(lv);
      final before = p.grid.expand((r) => r).whereType<SlideTile>().length;
      final made = p.mergeEverything();
      final after = p.grid.expand((r) => r).whereType<SlideTile>().length;
      if (L <= 2) expect(made, greaterThan(0));
      if (made > 0) expect(after, lessThan(before), reason: 'level $L: merges really thin the board out');
      expect(p.wayHome(), isNotNull, reason: 'level $L keeps a way home');
      removedTotal += before - after;
      keptTotal += p.prog['kept'] ?? 0;
    }
    // ignore: avoid_print
    print('blocks merged away: $removedTotal, kept back for the way home: $keptTotal');
  });

  test('reaching the flag always finishes: missed goals give one star', () {
    final lv = buildSlideLevel(3); // gems to collect
    final p = SlidePlay(lv)..grid = cloneGrid(lv.solved);
    for (final row in p.grid) {
      for (final t in row) {
        t?.gem = false;
      }
    }
    p.go();
    for (var i = 0; i < 60 * 120 && p.stars == null; i++) {
      p.step(1 / 60);
    }
    expect(p.stars, 1);
    expect(p.missed.map((g) => g.type), contains('gems'));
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
    expect((r.$1, p.grid[0][1]!.tier, r.$2.length, p.grid[0][2], p.grid[0][0]), ('super', 2, 1, null, null), reason: 'merged blocks leave gaps');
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
    expect((p.grid[1][0]!.tier, p.grid[2][0], p.grid[3][0], p.grid[0][0]), (3, null, null, null));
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
