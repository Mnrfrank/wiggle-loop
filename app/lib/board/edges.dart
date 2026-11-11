// ===== F-2: TILE EDGE MODEL =====
// The single source of truth for which edges a tile opens. One function
// (type + turns -> open edges [N,E,S,W]) powers rotation, joint glow, the BFS
// solve check and (F-3) snake pathing. Port of `edgesOf` in index.html.

/// Directions, clockwise: N=0 E=1 S=2 W=3. Opposite = (d + 2) % 4.
abstract final class Dir {
  static const int n = 0, e = 1, s = 2, w = 3;
  static const List<int> dx = [0, 1, 0, -1];
  static const List<int> dy = [-1, 0, 1, 0];
  static int opposite(int d) => (d + 2) % 4;
}

enum TileType {
  corner, // quarter arc N-E
  straight, // N-S
  tee, // N-E-S (chapter 2+)
  cross, // all four (chapter 6+)
  den, // snake start, one open edge (E at rot 0)
  exit, // goal, opens into the board (W at rot 0)
  portal, // wormhole mouth: one open edge, linked to its twin
  rock; // solid blocker (signpost / critter obstacles)

  static TileType parse(String s) => TileType.values.byName(s);

  /// Base open edges [N,E,S,W] at rotation 0.
  List<int> get baseEdges => switch (this) {
        TileType.corner => const [1, 1, 0, 0],
        TileType.straight => const [1, 0, 1, 0],
        TileType.tee => const [1, 1, 1, 0],
        TileType.cross => const [1, 1, 1, 1],
        TileType.den => const [0, 1, 0, 0],
        TileType.exit => const [0, 0, 0, 1],
        TileType.portal => const [0, 1, 0, 0],
        TileType.rock => const [0, 0, 0, 0],
      };

  bool get rotatable => this == corner || this == straight || this == tee || this == cross;
}

/// Quarter turns normalised to 0..3 (turn counters may go negative).
int rotOf(int turns) => ((turns % 4) + 4) % 4;

/// Open edges [N,E,S,W] of [type] after [turns] clockwise quarter turns.
List<int> edgesOf(TileType type, int turns) {
  final base = type.baseEdges;
  final r = rotOf(turns);
  final e = [0, 0, 0, 0];
  for (var i = 0; i < 4; i++) {
    e[(i + r) % 4] = base[i];
  }
  return e;
}

/// True when [type] at [a] and [b] turns opens exactly the same edges
/// (a straight at 0 and 2 are the same piece of track).
bool sameEdges(TileType type, int a, int b) {
  final ea = edgesOf(type, a), eb = edgesOf(type, b);
  for (var i = 0; i < 4; i++) {
    if (ea[i] != eb[i]) return false;
  }
  return true;
}
