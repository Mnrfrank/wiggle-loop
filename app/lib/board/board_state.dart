// ===== F-2: BOARD STATE + BFS SOLVE CHECK =====
// Live tile state, rotation rules, the BFS from the den (through portal links)
// and the matched-joint set that drives the glow. Pure Dart, no rendering:
// it is unit-tested against the web build's own results (board_parity.json).
import 'edges.dart';
import 'level_def.dart';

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
  List<int> get edges => edgesOf(type, turns);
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
  BoardState(this.level)
      : tiles = [
          for (var y = 0; y < level.grid; y++)
            [for (var x = 0; x < level.grid; x++) Tile(level.rows[y][x], x, y)],
        ] {
    recompute(0);
  }

  final LevelDef level;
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

  Tile? portalTwin(Tile t) {
    if (t.def.portalId == 0) return null;
    for (final row in tiles) {
      for (final o in row) {
        if (o != t && o.def.portalId == t.def.portalId) return o;
      }
    }
    return null;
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
  List<Joint> recompute(double nowMs) {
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
