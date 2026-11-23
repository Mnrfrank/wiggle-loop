// ===== I-2: LEVEL 1 GUIDE =====
// The very first level walks the player all the way to the exit: a hand and a
// glowing ring sit on the next tile to turn (tap, tap twice, or hold), tile by
// tile along the 3-star route — built from the exit back toward the den, the
// den's own neighbour last, so the snake only sets off once the way is ready —
// and a tip card says what is happening and what comes next (joints, stars on
// the long way, shortcuts, holding, the snake's lock, the exit). Pure: it
// reads the board and the run, the scene draws it. Skippable; shown until the
// first escape (Settings → Help → Replay the tutorial shows it again).
import '../board/board_state.dart';
import '../board/edges.dart';
import '../board/routes.dart';
import '../board/snake.dart';

/// The next move the guide points at: a tile and how to turn it.
class GuideStep {
  const GuideStep(this.tile, this.taps);
  final Tile tile;

  /// Clockwise taps needed (1 or 2), or 3 = hold once (turn back).
  final int taps;
  bool get hold => taps == 3;
  String get label => hold
      ? 'hold to turn back'
      : taps == 2
          ? 'tap twice'
          : 'tap to turn';
}

class LevelGuide {
  LevelGuide(this.board) : _want = routeTurns(board, {for (var k = 0; k < board.level.meta!.detours.length; k++) k}) {
    final path = board.level.meta!.path;
    int at(Tile t) {
      // a route tile's place on the route; a tile beside it (a shortcut tee's
      // neighbour) takes the place of the route tile it touches
      var best = -1, bestD = 1 << 20;
      for (var i = 0; i < path.length; i++) {
        final d = (path[i].x - t.x).abs() + (path[i].y - t.y).abs();
        if (d < bestD) {
          bestD = d;
          best = i;
        }
      }
      return best;
    }

    final first = path.length > 1 ? path[1] : null;
    bool isFirst(Tile t) => first != null && t.x == first.x && t.y == first.y;
    _order = _want.keys.toList()
      ..sort((a, b) {
        if (isFirst(a) != isFirst(b)) return isFirst(a) ? 1 : -1; // the den's neighbour LAST
        return at(b).compareTo(at(a)); // from the exit back toward the den
      });
    _detourTiles = {
      for (final d in board.level.meta!.detours)
        for (var i = d.bi + 1; i < d.ri; i++) (path[i].x, path[i].y),
    };
    _tees = {for (final d in board.level.meta!.detours) (path[d.bi].x, path[d.bi].y)};
  }

  final BoardState board;
  final Map<Tile, int> _want;
  late final List<Tile> _order;
  late final Set<(int, int)> _detourTiles, _tees;

  /// Turns made so far (the first tip changes after the first one).
  int turns = 0;

  /// The guide was skipped or the level escaped.
  bool done = false;

  /// The next tile to turn, or null when the route is built (or every tile
  /// left is under the snake).
  GuideStep? next() {
    for (final t in _order) {
      if (!t.canRotate || board.occupied.contains(t)) continue;
      final want = _want[t]!;
      var k = 0;
      while (k < 4 && !sameEdges(t.type, t.turns + k, want)) {
        k++;
      }
      if (k == 0 || k == 4) continue;
      return GuideStep(t, k);
    }
    return null;
  }

  /// Tiles still to turn (for "three more" style counts).
  int get left {
    var n = 0;
    for (final t in _order) {
      if (t.canRotate && !board.occupied.contains(t) && !sameEdges(t.type, t.turns, _want[t]!)) n++;
    }
    return n;
  }

  /// The tip card for this moment: (headline, line).
  (String, String) tip(SnakeRun run) {
    switch (run.phase) {
      case RunPhase.escaped:
        return ('You made it!', 'Shortcuts are quicker · the long way holds the stars');
      case RunPhase.failed:
        return ('Trapped — no worries', 'Tap the board to try again; the guide stays with you');
      case RunPhase.run:
        final s = next();
        if (s != null) return ('Keep building ahead', 'The snake follows your track · tiles under it are locked');
        return ('Lead it home', 'The snake heads for the flag — it never turns back');
      case RunPhase.build:
        break;
    }
    final s = next();
    if (s == null) return ('Ready!', 'The snake sets off once its den stays joined');
    final pos = (s.tile.x, s.tile.y);
    final firstOfRoute = board.level.meta!.path.length > 1 &&
        board.level.meta!.path[1].x == s.tile.x &&
        board.level.meta!.path[1].y == s.tile.y;
    if (turns == 0) return ('Tap the glowing tile', 'Each tap turns it a quarter clockwise');
    if (firstOfRoute) return ('Last one: join the den', 'The snake sets off as soon as its den is joined');
    if (s.hold) return ('Hold to turn back', 'A long press turns a tile one step anticlockwise');
    if (_tees.contains(pos)) return ('Close the shortcut', 'This tee skips a star — turn it to keep the long way');
    if (s.tile.def.star || _detourTiles.contains(pos)) return ('Take the long way', 'Stars sit on the detours · collect all three');
    if (turns < 3) return ('Joined edges glow', 'Build from the exit back toward the den');
    final n = left;
    return ('Nice — $n to go', n > 3 ? 'The den last: the snake waits until you join it' : 'Almost there');
  }
}
