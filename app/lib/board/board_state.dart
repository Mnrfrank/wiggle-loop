// ===== F-2: BOARD STATE + BFS SOLVE CHECK =====
// Live tile state, rotation rules, the BFS from the den (through portal links)
// and the matched-joint set that drives the glow. Pure Dart, no rendering:
// it is unit-tested against the web build's own results (board_parity.json).
import 'edges.dart';
import 'level_def.dart';
import 'pickups.dart';

class Tile {
  Tile(this.def, this.x, this.y)
      : type = def.type,
        turns = def.scramble,
        from = def.scramble.toDouble();

  final CellDef def;
  final int x, y;
  final TileType type;

  /// Integer quarter-turn counter (may go negative; see [rotOf]).
  int turns;

  /// Rendering tween: animate from [from] (in turns) to [turns] since [animStart].
  double from;
  double animStart = -1e9;
  double shakeAt = -1e9;

  bool get fixed => def.fixed;
  bool get canRotate => type.rotatable && !def.fixed;

  /// F-8 open ends: the den's and exit's open sides (null for every other tile).
  List<int>? ports;
  List<int> get edges => ports ?? edgesOf(type, turns);
  bool get onRoute => def.solvedRot != null;
}

/// A matched joint between a tile and its E (d=1) or S (d=2) neighbour.
class Joint {
  Joint(this.x, this.y, this.d, this.born);
  final int x, y, d;
  final double born; // ms, for the pop animation
  int get key => (y * 64 + x) * 4 + d;
}

enum RotateResult { rotated, blocked, locked }

class BoardState {
  /// [classicEnds]: the v1 single-edge den/exit (only for the web-parity tests).
  BoardState(this.level, {this.classicEnds = false})
      : tiles = [
          for (var y = 0; y < level.grid; y++)
            [for (var x = 0; x < level.grid; x++) Tile(level.rows[y][x], x, y)],
        ] {
    if (!classicEnds) {
      _openEnds();
      pickupsFor(level).forEach((c, k) => pickups[tiles[c.y][c.x]] = k);
    }
    recompute(0);
  }

  /// F-12: power-ups lying on route tiles (the snake collects them).
  final Map<Tile, Pickup> pickups = {};

  final LevelDef level;
  final bool classicEnds;
  final List<List<Tile>> tiles;

  /// Tiles under the snake's body (F-3). They never rotate (occupied lock).
  final Set<Tile> occupied = {};

  Set<Tile> connected = {};
  bool solved = false;
  Map<int, Joint> joints = {};

  int get grid => level.grid;
  Tile at(int x, int y) => tiles[y][x];
  Tile get den => tiles[level.den.y][level.den.x];
  Tile get exit => tiles[level.exit.y][level.exit.x];

  /// Each portal mouth -> its twin (built on first use, after the open-ends
  /// pass has settled the tiles; the BFS asks for every tile it visits).
  late final Map<Tile, Tile> _twins = () {
    final byId = <int, List<Tile>>{};
    for (final row in tiles) {
      for (final o in row) {
        if (o.def.portalId != 0) (byId[o.def.portalId] ??= []).add(o);
      }
    }
    return {
      for (final ps in byId.values)
        if (ps.length == 2) ...{ps[0]: ps[1], ps[1]: ps[0]},
    };
  }();

  Tile? portalTwin(Tile t) => t.def.portalId == 0 ? null : _twins[t];

  // ===== F-8: OPEN ENDS =====
  /// The den and the exit open toward every neighbour the player can turn
  /// (not rocks, fixed pieces or crosses, never off the board), plus their
  /// original route side. So the snake may leave and arrive by any built side.
  /// A neighbour already facing the den at load is turned away (deterministic),
  /// so the snake never sets off before the first tap.
  void _openEnds() {
    // Loose pieces the 3-star route must turn away from a closed shortcut
    // tee: they may not be asked to turn away from the den/exit too (some
    // can't do both, which made 3 stars impossible — found by the F-14 battery).
    final quietNeeded = <Tile, int>{}; // loose piece -> direction of its tee
    final m = level.meta;
    if (m != null) {
      int dirTo(Cell a, Cell b) => b.x - a.x == 1 ? Dir.e : b.x - a.x == -1 ? Dir.w : b.y - a.y == 1 ? Dir.s : Dir.n;
      for (final dt in m.detours) {
        final c = m.path[dt.bi];
        final extra = 6 - dirTo(c, m.path[dt.bi - 1]) - dirTo(c, m.path[dt.bi + 1]) - dirTo(c, m.path[dt.ri]);
        final n = _nb(tiles[c.y][c.x], extra);
        if (n != null && !n.onRoute) quietNeeded[n] = Dir.opposite(extra);
      }
    }
    for (final t in [den, exit]) {
      // never toward a route tee/cross: a shortcut tee always opens 3 sides, so
      // it would be forced to face the end and cut the 3-star route short. A
      // decoy cross always faces back: fine at the exit, but at the den it
      // would start the snake before the first tap.
      bool opens(Tile? n) =>
          n != null &&
          n.canRotate &&
          !(n.onRoute && (n.type == TileType.tee || n.type == TileType.cross)) &&
          !quietNeeded.containsKey(n) &&
          (n.type != TileType.cross || t == exit);
      var p = edgesOf(t.type, t.turns);
      for (var d = 0; d < 4; d++) {
        if (opens(_nb(t, d))) p[d] = 1;
      }
      // at least two ways in/out: loosen what hems the end in, mildest first —
      // a rock becomes a loose piece, a decoy cross by the den a tee, a
      // pre-locked track unlocks. (Portals and one-way tracks are never touched.)
      for (final pass in const [0, 1, 2, 3]) {
        for (var d = 0; d < 4 && p.reduce((a, b) => a + b) < 2; d++) {
          final n = _nb(t, d);
          if (n == null || p[d] == 1) continue;
          final def = n.def;
          CellDef? loose;
          if (pass == 0 && n.type == TileType.rock) {
            loose = CellDef(type: TileType.corner, scramble: (n.x + n.y) % 4);
          } else if (pass == 1 && n.type == TileType.cross && !n.onRoute && !def.fixed) {
            loose = CellDef(type: TileType.tee, scramble: n.turns);
          } else if (pass == 2 && def.fixed && n.type.rotatable && n.type != TileType.cross && def.oneWayDir == null && def.gateId == 0) {
            loose = CellDef(type: n.type, scramble: n.turns, solvedRot: def.solvedRot, star: def.star,
                keyId: def.keyId, rest: def.rest, variant: def.variant);
          } else if (pass == 3 && quietNeeded.containsKey(n)) {
            // a piece that can turn away from both the end and its tee at once
            final toEnd = Dir.opposite(d), toTee = quietNeeded[n]!;
            loose = CellDef(type: toEnd == Dir.opposite(toTee) ? TileType.straight : TileType.corner, scramble: n.turns);
          }
          if (loose == null) continue;
          tiles[n.y][n.x] = Tile(loose, n.x, n.y);
          p[d] = 1;
        }
      }
      t.ports = p;
    }
    final base = edgesOf(den.type, den.turns);
    for (var d = 0; d < 4; d++) {
      final n = _nb(den, d);
      if (den.ports![d] == 0 || n == null || base[d] == 1) continue;
      // E-9: at most one full turn (a cross faces every way: it never stops)
      for (var k = 0; k < 4 && n.edges[Dir.opposite(d)] == 1; k++) {
        n.turns += 1;
        n.from = n.turns.toDouble();
      }
    }
  }

  Tile? _nb(Tile t, int d) {
    final nx = t.x + Dir.dx[d], ny = t.y + Dir.dy[d];
    return (nx < 0 || ny < 0 || nx >= grid || ny >= grid) ? null : tiles[ny][nx];
  }

  /// Rotates [t] by [dir] quarter turns (+ clockwise). Fixed pieces and
  /// occupied tiles refuse (and shake). Returns the joints newly matched.
  (RotateResult, List<Joint>) rotate(Tile t, int dir, double nowMs, double renderTurns) {
    if (!t.canRotate) {
      t.shakeAt = nowMs;
      return (RotateResult.blocked, const []);
    }
    if (occupied.contains(t)) {
      t.shakeAt = nowMs;
      return (RotateResult.locked, const []);
    }
    t.from = renderTurns;
    t.turns += dir;
    t.animStart = nowMs;
    return (RotateResult.rotated, recompute(nowMs));
  }

  /// BFS from the den over matched edges (portal links always open), then the
  /// matched-joint set. Returns the joints that did not exist before.
  /// E-9: bumped on every recompute (any turn): lets checks run once per board.
  int revision = 0;

  List<Joint> recompute(double nowMs) {
    revision++;
    final g = grid;
    final seen = <Tile>{den};
    final stack = <Tile>[den];
    while (stack.isNotEmpty) {
      final t = stack.removeLast();
      final e = t.edges;
      for (var d = 0; d < 4; d++) {
        if (e[d] == 0) continue;
        final nx = t.x + Dir.dx[d], ny = t.y + Dir.dy[d];
        if (nx < 0 || ny < 0 || nx >= g || ny >= g) continue;
        final nb = tiles[ny][nx];
        if (!seen.contains(nb) && nb.edges[Dir.opposite(d)] == 1) {
          seen.add(nb);
          stack.add(nb);
        }
      }
      final tw = portalTwin(t);
      if (tw != null && seen.add(tw)) stack.add(tw);
    }
    connected = seen;
    solved = seen.contains(exit);

    final next = <int, Joint>{};
    final fresh = <Joint>[];
    for (var y = 0; y < g; y++) {
      for (var x = 0; x < g; x++) {
        final e = tiles[y][x].edges;
        for (final d in const [Dir.e, Dir.s]) {
          if (e[d] == 0) continue;
          final nx = x + Dir.dx[d], ny = y + Dir.dy[d];
          if (nx >= g || ny >= g) continue;
          if (tiles[ny][nx].edges[Dir.opposite(d)] == 1) {
            final j = Joint(x, y, d, nowMs);
            final old = joints[j.key];
            if (old != null) {
              next[j.key] = old;
            } else {
              next[j.key] = j;
              fresh.add(j);
            }
          }
        }
      }
    }
    joints = next;
    return fresh;
  }

  /// Sets every route tile to its solved rotation (tests / hint plumbing).
  void applySolution() {
    for (final row in tiles) {
      for (final t in row) {
        if (t.def.solvedRot != null && t.canRotate) {
          t.turns = t.def.solvedRot!;
          t.from = t.turns.toDouble();
        }
      }
    }
    recompute(0);
  }
}
