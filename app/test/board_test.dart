import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:wiggle_loop/board/board_state.dart';
import 'package:wiggle_loop/board/edges.dart';
import 'package:wiggle_loop/board/level_def.dart';
import 'package:wiggle_loop/board/press.dart';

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
        final board = BoardState(levels[idx]!);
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
}
