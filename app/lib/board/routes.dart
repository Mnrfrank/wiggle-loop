// ===== F-9: STAR ROUTES =====
// Every level offers a real choice: each shortcut chord skips a star detour,
// so routes exist for 0, 1, 2 and 3 stars. routeTurns() gives the piece
// rotations for one such route — used by the star-choice battery, the
// tap-driven tests and the emulator play-test plan.
import 'board_state.dart';
import 'edges.dart';
import 'level_def.dart';

int _dirTo(Cell a, Cell b) => b.x - a.x == 1
    ? Dir.e
    : b.x - a.x == -1
        ? Dir.w
        : b.y - a.y == 1
            ? Dir.s
            : Dir.n;

/// Target turns for the route that walks the star detours in [take] (indexes
/// into `meta.detours`) and cuts every other one short. Route pieces get
/// their solved rotation. For each taken detour the chord tee closes its
/// chord side (opening the outward 4th edge instead), and a loose piece
/// beyond that edge is turned away from it, as a player routing for stars does.
Map<Tile, int> routeTurns(BoardState b, Set<int> take) {
  final m = b.level.meta!;
  final out = <Tile, int>{};
  for (final row in b.tiles) {
    for (final t in row) {
      if (t.canRotate && t.def.solvedRot != null) out[t] = t.def.solvedRot!;
    }
  }
  for (final k in take) {
    final dt = m.detours[k];
    final c = m.path[dt.bi], tee = b.at(c.x, c.y);
    final chord = _dirTo(c, m.path[dt.ri]);
    for (var r = 0; r < 4; r++) {
      if (edgesOf(TileType.tee, r)[chord] == 0) {
        out[tee] = r;
        break;
      }
    }
    final extra = 6 - _dirTo(c, m.path[dt.bi - 1]) - _dirTo(c, m.path[dt.bi + 1]) - chord;
    final nx = c.x + Dir.dx[extra], ny = c.y + Dir.dy[extra];
    if (nx < 0 || ny < 0 || nx >= b.grid || ny >= b.grid) continue;
    final d = b.at(nx, ny);
    if (d.onRoute || !d.canRotate || d.type == TileType.cross) continue;
    // facing the den would start the snake early (open ends, F-8)
    final den = b.den, ports = den.ports;
    final toDen = (d.x - den.x).abs() + (d.y - den.y).abs() == 1
        ? (d.x > den.x ? Dir.w : d.x < den.x ? Dir.e : d.y > den.y ? Dir.n : Dir.s)
        : -1;
    final denOpen = toDen >= 0 && (ports == null || ports[Dir.opposite(toDen)] == 1);
    for (var r = 0; r < 4; r++) {
      final turns = d.turns + r; // fewest clockwise taps from where it lies
      final e = edgesOf(d.type, turns);
      if (e[Dir.opposite(extra)] == 0 && !(denOpen && e[toDen] == 1)) {
        out[d] = turns;
        break;
      }
    }
  }
  return out;
}

/// Stars a route earns when it walks the detours in [take].
int starsFor(LevelDef l, Set<int> take) => take.fold(0, (s, k) => s + l.meta!.detours[k].stars);

/// One detour subset per star count 0..3 (null where none exists).
Map<int, Set<int>> starChoices(LevelDef l) {
  final n = l.meta!.detours.length;
  final out = <int, Set<int>>{};
  for (var mask = 0; mask < (1 << n); mask++) {
    final take = {for (var k = 0; k < n; k++) if (mask & (1 << k) != 0) k};
    out.putIfAbsent(starsFor(l, take), () => take);
  }
  return out;
}

/// Applies [routeTurns] to the board (tests / headless batteries).
void applyRoute(BoardState b, Set<int> take) {
  routeTurns(b, take).forEach((t, turns) {
    t.turns = turns;
    t.from = turns.toDouble();
  });
  b.recompute(0);
}

/// Player taps that build the route for [stars] stars on [b] as it stands now:
/// (x, y, taps clockwise) or a hold (one counter-clockwise turn), with the den's
/// route neighbour LAST so the live snake only sets off once all is built. Used
/// by the play-test drivers (emulator plan, web bridge).
List<Map<String, Object>> tapPlan(BoardState b, int stars) {
  final take = starChoices(b.level)[stars] ?? {for (var k = 0; k < b.level.meta!.detours.length; k++) k};
  final want = routeTurns(b, take);
  final first = b.level.meta!.path[1];
  int last(Tile t) => t.x == first.x && t.y == first.y ? 1 : 0;
  final order = want.keys.toList()..sort((a, c) => last(a) - last(c));
  final steps = <Map<String, Object>>[];
  for (final t in order) {
    var k = 0;
    while (k < 4 && !sameEdges(t.type, t.turns + k, want[t]!)) {
      k++;
    }
    if (k == 0 || k == 4) continue;
    steps.add({'x': t.x, 'y': t.y, if (k == 3) 'hold': true, if (k != 3) 'taps': k});
  }
  return steps;
}
