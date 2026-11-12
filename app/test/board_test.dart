import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:wiggle_loop/board/board_state.dart';
import 'package:wiggle_loop/board/edges.dart';
import 'package:wiggle_loop/board/level_def.dart';
import 'package:wiggle_loop/board/press.dart';
import 'package:wiggle_loop/board/snake.dart';
import 'package:wiggle_loop/levels/chapters.dart';
import 'package:wiggle_loop/levels/generator.dart';

List<LevelDef> loadFixtures() =>
    LevelDef.listFromJson(jsonDecode(File('assets/levels/fixtures.json').readAsStringSync()) as Map<String, dynamic>);

void main() {
  group('edge model', () {
    test('base pieces open the documented edges', () {
      expect(edgesOf(TileType.corner, 0), [1, 1, 0, 0]);
      expect(edgesOf(TileType.corner, 1), [0, 1, 1, 0]);
      expect(edgesOf(TileType.corner, -1), [1, 0, 0, 1]);
      expect(edgesOf(TileType.straight, 1), [0, 1, 0, 1]);
      expect(edgesOf(TileType.tee, 2), [1, 0, 1, 1]);
      expect(edgesOf(TileType.den, 3), [1, 0, 0, 0]);
      expect(edgesOf(TileType.exit, 1), [1, 0, 0, 0]);
      expect(edgesOf(TileType.rock, 7), [0, 0, 0, 0]);
    });

    test('turn counters wrap both ways', () {
      for (final t in TileType.values) {
        for (var k = -9; k <= 9; k++) {
          expect(edgesOf(t, k), edgesOf(t, k + 4));
        }
      }
      expect(sameEdges(TileType.straight, 0, 2), isTrue);
      expect(sameEdges(TileType.corner, 0, 2), isFalse);
    });
  });

  group('BFS + joints match the web build (index.html) exactly', () {
    final levels = {for (final l in loadFixtures()) l.index: l};
    final parity = jsonDecode(File('test/fixtures/board_parity.json').readAsStringSync()) as List;
    for (final p in parity) {
      final idx = (p['index'] as num).toInt();
      test('level ${idx + 1}', () {
        final board = BoardState(levels[idx]!, classicEnds: true); // v1 single-side ends
        for (final s in p['states'] as List) {
          final turns = s['turns'] as List;
          for (var y = 0; y < board.grid; y++) {
            for (var x = 0; x < board.grid; x++) {
              board.at(x, y).turns = ((turns[y] as List)[x] as num).toInt();
            }
          }
          board.recompute(0);
          final label = '${s['label']}';
          expect(board.connected.length, (s['connected'] as num).toInt(), reason: '$label connected');
          expect(board.solved, s['solved'], reason: '$label solved');
          expect(board.joints.length, (s['joints'] as num).toInt(), reason: '$label joints');
        }
      });
    }
  });

  group('board rules', () {
    final lv = loadFixtures().first;

    test('every fixture loads scrambled (not solved) and its solution closes the route', () {
      for (final l in loadFixtures()) {
        final b = BoardState(l);
        expect(b.solved, isFalse, reason: 'level ${l.index + 1} starts solved');
        b.applySolution();
        expect(b.solved, isTrue, reason: 'level ${l.index + 1} solution');
      }
    });

    test('fixed pieces and the den refuse to rotate (and shake)', () {
      final b = BoardState(lv);
      final (r, _) = b.rotate(b.den, 1, 500, b.den.turns.toDouble());
      expect(r, RotateResult.blocked);
      expect(b.den.shakeAt, 500);
    });

    test('occupied tiles never rotate (occupied lock)', () {
      final b = BoardState(lv);
      final t = b.tiles.expand((r) => r).firstWhere((t) => t.canRotate);
      b.occupied.add(t);
      final before = t.turns;
      final (r, _) = b.rotate(t, 1, 10, before.toDouble());
      expect(r, RotateResult.locked);
      expect(t.turns, before);
    });

    test('rotating reports freshly matched joints only once', () {
      final b = BoardState(lv);
      b.applySolution();
      final t = b.tiles.expand((r) => r).firstWhere((t) => t.canRotate && t.onRoute && t.type != TileType.cross);
      b.rotate(t, 1, 1, t.turns.toDouble()); // break it
      final (_, fresh) = b.rotate(t, -1, 2, t.turns.toDouble()); // mend it
      expect(fresh, isNotEmpty);
      expect(b.solved, isTrue);
      final (_, again) = b.rotate(t, 4, 3, t.turns.toDouble()); // full turn: same edges
      expect(again, isEmpty);
    });
  });

  group('tap / hold resolver (hardware timestamps decide)', () {
    test('quick tap = clockwise', () {
      final p = PressResolver<String>()..down(1, 'a', 0);
      expect(p.tick(40), isNull);
      expect(p.up(1, 'a', 40), ('a', 1));
    });

    test('hold = counter-clockwise, fired early by the clock', () {
      final p = PressResolver<String>()..down(1, 'a', 0);
      expect(p.tick(420), 'a');
      expect(p.up(1, 'a', 600), (null, 0));
    });

    test('stall fired the hold before the release of a quick tap -> net clockwise', () {
      final p = PressResolver<String>()..down(1, 'a', 0);
      expect(p.tick(900), 'a'); // frame stalled 900 ms; release (ts 40) was queued
      expect(p.up(1, 'a', 40), ('a', 2));
    });

    test('stall hid the clock during a real hold -> still counter-clockwise', () {
      final p = PressResolver<String>()..down(1, 'a', 0);
      expect(p.up(1, 'a', 600), ('a', -1));
    });

    test('second finger is ignored; sliding off cancels the tap', () {
      final p = PressResolver<String>()..down(1, 'a', 0);
      expect(p.down(2, 'b', 5), isFalse);
      expect(p.up(2, 'b', 30), (null, 0));
      expect(p.up(1, 'c', 50), (null, 0));
      expect(p.active, isFalse);
    });
  });

  // ===== F-8: OPEN ENDS =====
  group('open ends (den + exit open on every free side)', () {
    // 4x4: den (0,1) -> exit (3,1) along row 1, or the long way round row 2
    const rock = CellDef(type: TileType.rock, fixed: true);
    LevelDef twoWays() => LevelDef(
          index: 0, chapter: 1, level: 1, grid: 4, speed: 0.5, title: 't', hints: const [], painting: '',
          den: const Cell(0, 1), exit: const Cell(3, 1),
          rows: const [
            [rock, rock, rock, rock],
            [
              CellDef(type: TileType.den, fixed: true),
              CellDef(type: TileType.straight, solvedRot: 1),
              CellDef(type: TileType.straight, solvedRot: 1),
              CellDef(type: TileType.exit, fixed: true),
            ],
            [
              CellDef(type: TileType.corner),
              CellDef(type: TileType.straight, scramble: 1),
              CellDef(type: TileType.straight, scramble: 1),
              CellDef(type: TileType.corner, scramble: 3),
            ],
            [rock, rock, rock, rock],
          ],
        );

    test('the snake may leave and arrive by a side that is not the original one', () {
      final b = BoardState(twoWays());
      expect(b.den.ports, [0, 1, 1, 0]);
      expect(b.exit.ports, [0, 0, 1, 1]);
      final c = b.at(0, 2);
      expect(c.edges[Dir.n], 0, reason: 'a piece facing the den at load is turned away');
      while (!b.solved) {
        b.rotate(c, 1, 0, c.turns.toDouble());
      }
      final run = SnakeRun(b);
      for (var n = 0; n < 120 * 60 && run.phase != RunPhase.escaped && run.phase != RunPhase.failed; n++) {
        run.step(1000 / 120);
        final (x, y) = run.point(run.dist);
        expect(x >= 0 && y >= 0 && x <= 4 && y <= 4, isTrue, reason: 'the snake never leaves the board');
      }
      expect(run.phase, RunPhase.escaped);
      expect(run.segs.first.exit, Dir.s, reason: 'left the den downward');
      expect(run.segs.last.entry, Dir.s, reason: 'entered the flag from below');
      final (fx, fy) = run.point(run.total + 5);
      expect((fx, fy), (3.5, 1.5), reason: 'swallowed at the flag centre');
    });

    test('all 500 levels: never live at load, at least 2 sides except portal corners', () {
      final table = LevelTable(LevelTable.parsePaintings(
          jsonDecode(File('assets/levels/paintings.json').readAsStringSync()) as Map<String, dynamic>));
      final short = <int>[];
      for (var i = 0; i < kLevelCount; i++) {
        final b = BoardState(table.level(i));
        expect(b.connected.length, 1, reason: 'level ${i + 1}: den already joined at load');
        for (final t in [b.den, b.exit]) {
          if (t.ports!.reduce((a, c) => a + c) >= 2) continue;
          short.add(i + 1);
          final hemmed = [
            for (var d = 0; d < 4; d++)
              if (t.x + Dir.dx[d] >= 0 && t.y + Dir.dy[d] >= 0 && t.x + Dir.dx[d] < b.grid && t.y + Dir.dy[d] < b.grid)
                b.at(t.x + Dir.dx[d], t.y + Dir.dy[d]),
          ];
          expect(hemmed.any((n) => n.type == TileType.portal), isTrue, reason: 'level ${i + 1}: only a portal corner may stay single');
        }
      }
      expect(short.length, lessThanOrEqualTo(9), reason: '$short');
    });

    test('v1 parity mode keeps the single-side ends', () {
      final b = BoardState(twoWays(), classicEnds: true);
      expect(b.den.ports, isNull);
      expect(b.den.edges, [0, 1, 0, 0]);
    });
  });
}
