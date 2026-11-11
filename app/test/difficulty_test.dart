// F-4 difficulty verification.
//  1. The V2-6 pressure model (par·0.65 s ÷ (route·speed + pads·6 s + grace)),
//     per chapter: medians must ramp ~0.30 (ch1) -> ~0.60 (ch20), max <= 0.70.
//  2. A simulated impatient player: connects the den FIRST (the snake leaves at
//     once), then fixes the route tiles in route order, one clockwise tap every
//     `secPerTap`, while the real snake logic runs. For each level we search the
//     slowest tap pace that still escapes — the level's "tap budget".
// Results are written to build/difficulty.json for the report.
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:wiggle_loop/board/board_state.dart';
import 'package:wiggle_loop/board/edges.dart';
import 'package:wiggle_loop/board/level_def.dart';
import 'package:wiggle_loop/board/snake.dart';
import 'package:wiggle_loop/levels/chapters.dart';
import 'package:wiggle_loop/levels/generator.dart';

double pressure(LevelDef d) {
  final path = d.meta!.path.length;
  final pads = path >= 26 ? 3 : path >= 18 ? 2 : path >= 13 ? 1 : 0;
  return (d.par * 0.65) / (path * d.speed + pads * 6 + 1.5);
}

/// Quarter turns (+ tap / - hold, whichever is shorter) to bring [t] onto its
/// solved edges.
int bestTurn(Tile t) {
  for (final k in const [0, 1, -1, 2]) {
    if (sameEdges(t.type, t.turns + k, t.def.solvedRot!)) return k;
  }
  return 0;
}

/// The tiles the snake will actually run over on the solved (lazy) board, in
/// order — an impatient player fixes exactly these, nothing else.
List<Tile> lazyRoute(LevelDef def) {
  final b = BoardState(def)..applySolution();
  final run = SnakeRun(b);
  for (var n = 0; n < 60 * 900 && run.phase != RunPhase.escaped && run.phase != RunPhase.failed; n++) {
    run.step(1000 / 60);
    run.resting = false;
  }
  return [for (final s in run.segs) s.t];
}

/// Plays [def] as the impatient player at [secPerTap] (a hold costs the same as
/// a tap). The den neighbour is fixed first, so the snake leaves at once.
bool playImpatient(LevelDef def, double secPerTap, List<Tile> lazy) {
  final b = BoardState(def);
  final run = SnakeRun(b);
  final order = <Tile>[
    for (final t in lazy)
      if (b.at(t.x, t.y).canRotate) b.at(t.x, t.y),
  ];
  const stepMs = 1000 / 60;
  var nextTapMs = 0.0, now = 0.0, oi = 0;
  for (var n = 0; n < 60 * 900; n++) {
    if (now >= nextTapMs) {
      // reactive: the tile the snake is heading into comes first, else the plan
      Tile? target;
      if (run.running && run.segs.last.exit >= 0) {
        final l = run.segs.last, d = l.exit;
        final nx = l.t.x + Dir.dx[d], ny = l.t.y + Dir.dy[d];
        if (nx >= 0 && ny >= 0 && nx < b.grid && ny < b.grid) {
          final ahead = b.at(nx, ny);
          if (ahead.canRotate && ahead.onRoute && bestTurn(ahead) != 0 && !b.occupied.contains(ahead)) target = ahead;
        }
      }
      if (target == null) {
        while (oi < order.length && (bestTurn(order[oi]) == 0 || b.occupied.contains(order[oi]))) {
          oi++;
        }
        if (oi < order.length) target = order[oi];
      }
      if (target != null) {
        final (r, _) = b.rotate(target, bestTurn(target).sign, now, target.turns.toDouble());
        if (r == RotateResult.rotated) nextTapMs = now + secPerTap * 1000;
      }
    }
    run.step(stepMs);
    now += stepMs;
    if (run.phase == RunPhase.escaped) return true;
    if (run.phase == RunPhase.failed) return false;
  }
  return false;
}

/// Slowest pace (s/tap, 0.1 s resolution) at which the impatient player escapes.
double tapBudget(LevelDef def) {
  final lazy = lazyRoute(def);
  if (!playImpatient(def, 0.1, lazy)) return 0;
  var lo = 0.1, hi = 4.0;
  if (playImpatient(def, hi, lazy)) return hi;
  while (hi - lo > 0.1) {
    final mid = (lo + hi) / 2;
    if (playImpatient(def, mid, lazy)) {
      lo = mid;
    } else {
      hi = mid;
    }
  }
  return (lo * 10).floor() / 10;
}

double median(List<double> v) => (List.of(v)..sort())[v.length ~/ 2];

void main() {
  test('difficulty: pressure ramp + simulated impatient player', () {
    final table = LevelTable(LevelTable.parsePaintings(
        jsonDecode(File('assets/levels/paintings.json').readAsStringSync()) as Map<String, dynamic>));
    final rows = <Map<String, Object>>[];
    for (var i = 0; i < kLevelCount; i++) {
      final d = table.level(i);
      rows.add({
        'level': i + 1,
        'chapter': d.chapter,
        'finale': d.meta!.picture,
        'grid': d.grid,
        'speed': d.speed,
        'route': d.meta!.path.length,
        'par': d.par,
        'pressure': double.parse(pressure(d).toStringAsFixed(3)),
        'tapBudget': tapBudget(d),
      });
    }
    Directory('build').createSync(recursive: true);
    File('build/difficulty.json').writeAsStringSync(jsonEncode(rows));

    final buf = StringBuffer('ch | pressure med  max | tap budget s/tap: median  min | finale p\n');
    var worst = 0.0;
    final meds = <double>[];
    for (var c = 1; c <= 20; c++) {
      final ch = rows.where((r) => r['chapter'] == c && r['finale'] == false).toList();
      final p = [for (final r in ch) r['pressure'] as double];
      final tb = [for (final r in ch) r['tapBudget'] as double];
      final fin = rows.firstWhere((r) => r['chapter'] == c && r['finale'] == true);
      final mx = p.reduce(math.max);
      worst = math.max(worst, math.max(mx, fin['pressure'] as double));
      meds.add(median(p));
      buf.writeln('${c.toString().padLeft(2)} |  ${median(p).toStringAsFixed(2)}  ${mx.toStringAsFixed(2)}  |'
          '  ${median(tb).toStringAsFixed(1)}  ${tb.reduce(math.min).toStringAsFixed(1)}  |  '
          '${(fin['pressure'] as double).toStringAsFixed(2)}');
    }
    final budgets = [for (final r in rows) r['tapBudget'] as double];
    final under = rows.where((r) => (r['tapBudget'] as double) < 0.65).map((r) => r['level']).toList();
    buf.writeln('worst pressure: ${worst.toStringAsFixed(2)} | impatient player escapes at 0.65 s/tap on '
        '${rows.length - under.length}/500 | tightest budgets: ${(List.of(budgets)..sort()).take(5).toList()}');
    // ignore: avoid_print
    print(buf);

    expect(meds.first, inInclusiveRange(0.25, 0.35), reason: 'chapter 1 pressure median');
    expect(meds.last, inInclusiveRange(0.55, 0.65), reason: 'chapter 20 pressure median');
    expect(worst, lessThanOrEqualTo(0.705), reason: 'pressure ceiling (V2-6: 0.70)');
    expect(meds.last, greaterThan(meds.first * 1.6), reason: 'the ramp must actually ramp');
    // impatient player (den first, then reactive building): never unwinnable,
    // and every chapter's median level allows at least one tap per 0.5 s
    expect(budgets.reduce(math.min), greaterThanOrEqualTo(0.1), reason: 'a level is unwinnable den-first');
    for (var c = 1; c <= 20; c++) {
      final tb = [for (final r in rows) if (r['chapter'] == c && r['finale'] == false) r['tapBudget'] as double];
      expect(median(tb), greaterThanOrEqualTo(0.5), reason: 'chapter $c tap budget median');
    }
  }, timeout: const Timeout(Duration(minutes: 20)));
}
