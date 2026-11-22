// E-12: a test player that leads a waiting Zen snake toward the exit.
import 'dart:math' as math;

import 'package:wiggle_loop/board/board_state.dart';
import 'package:wiggle_loop/board/edges.dart';
import 'package:wiggle_loop/board/snake.dart';

/// Steps from (x, y), entered travelling [d], to the exit over tiles the
/// snake could pass if free pieces were turned (shape-aware, like the snake's
/// own check); null when there is no way. [blocked] tiles can't be used.
int? stepsToExit(BoardState b, int x0, int y0, int d0, Set<Tile> blocked, [int keys0 = 0]) {
  final g = b.grid;
  final seen = <int>{};
  final q = <(int, int, int, int, int)>[(x0, y0, d0, 0, keys0)];
  for (var i = 0; i < q.length; i++) {
    var (x, y, d, n, keys) = q[i];
    if (x < 0 || y < 0 || x >= g || y >= g) continue;
    if (!seen.add(((y * g + x) * 4 + d) * 16 + keys)) continue;
    final t = b.at(x, y);
    if (blocked.contains(t) || b.occupied.contains(t)) continue;
    if (t.def.gateId != 0 && keys & (1 << t.def.gateId) == 0) continue;
    if (t.def.oneWayDir != null && t.def.oneWayDir != d) continue;
    if (t.def.keyId != 0) keys |= 1 << t.def.keyId;
    final back = Dir.opposite(d);
    List<int> outs;
    if (t.canRotate) {
      outs = switch (t.type) {
        TileType.straight => [d],
        TileType.corner => [(d + 1) % 4, (d + 3) % 4],
        _ => [d, (d + 1) % 4, (d + 3) % 4],
      };
    } else {
      if (t.edges[back] == 0) continue;
      if (t.type == TileType.exit) return n;
      if (t.type == TileType.portal) {
        final tw = b.portalTwin(t);
        if (tw == null) continue;
        for (var o = 0; o < 4; o++) {
          if (tw.edges[o] == 1) q.add((tw.x + Dir.dx[o], tw.y + Dir.dy[o], o, n + 1, keys));
        }
        continue;
      }
      outs = [for (var o = 0; o < 4; o++) if (o != back && t.edges[o] == 1) o];
    }
    for (final o in outs) {
      q.add((x + Dir.dx[o], y + Dir.dy[o], o, n + 1, keys));
    }
  }
  return null;
}

/// The player shows a waiting snake the way on: of the free tiles beside the
/// head's open sides, the one (and turn) that leads on to the exit in the
/// fewest steps its shapes allow is joined; a joined tile on another side
/// that leads nowhere better is turned away, so the snake takes the good way.
void guide(BoardState b, SnakeRun r, math.Random rnd) {
  if (!(r.zenWaiting || r.holding) || r.segs.isEmpty) return;
  final last = r.segs.last;
  if (last.exit < 0) return;
  final head = last.t;
  (Tile, int)? best;
  var bestScore = 1 << 30;
  final options = <(Tile, int, int)>[]; // tile, turns, side
  for (var d = 0; d < 4; d++) {
    if (head.edges[d] == 0 || d == last.entry) continue;
    final nx = head.x + Dir.dx[d], ny = head.y + Dir.dy[d];
    if (nx < 0 || ny < 0 || nx >= b.grid || ny >= b.grid) continue;
    final nb = b.at(nx, ny);
    if (!nb.canRotate || b.occupied.contains(nb)) continue;
    final was = nb.turns;
    for (var k = 0; k < 4; k++) {
      nb.turns = k;
      b.recompute(0);
      if (nb.edges[Dir.opposite(d)] == 0) continue;
      var score = 1 << 20;
      for (var o = 0; o < 4; o++) {
        if (o == Dir.opposite(d) || nb.edges[o] == 0) continue;
        var held = 0;
        for (final k in r.keysCollected) {
          held |= 1 << k;
        }
        if (nb.def.keyId != 0) held |= 1 << nb.def.keyId;
        final s = stepsToExit(b, nx + Dir.dx[o], ny + Dir.dy[o], o, {nb, head}, held);
        if (s != null) score = math.min(score, s);
      }
      options.add((nb, k, d));
      if (score < bestScore || (score == bestScore && rnd.nextBool())) {
        bestScore = score;
        best = (nb, k);
      }
    }
    nb.turns = was;
    b.recompute(0);
  }
  if (best == null) return;
  final (tile, turns) = best;
  // turn every other joined neighbour away (it is not the way), then join the best
  for (var d = 0; d < 4; d++) {
    if (head.edges[d] == 0 || d == last.entry) continue;
    final nx = head.x + Dir.dx[d], ny = head.y + Dir.dy[d];
    if (nx < 0 || ny < 0 || nx >= b.grid || ny >= b.grid) continue;
    final nb = b.at(nx, ny);
    if (nb == tile || !nb.canRotate || b.occupied.contains(nb)) continue;
    for (var k = 0; k < 4 && nb.edges[Dir.opposite(d)] == 1; k++) {
      nb.turns += 1;
      b.recompute(0);
    }
  }
  tile.turns = turns;
  b.recompute(0);
}

/// A snake going round a closed ring (allowed: it circles until the player
/// opens it) is stopped by turning the tile just ahead of it away, so it
/// waits and [guide] can lead it out.
void openRing(BoardState b, SnakeRun r) {
  if (r.phase != RunPhase.run || r.zenWaiting || r.holding || r.segs.length < 2 * b.grid * b.grid) return;
  final last = r.segs.last, d = last.exit;
  if (d < 0) return;
  final nx = last.t.x + Dir.dx[d], ny = last.t.y + Dir.dy[d];
  if (nx < 0 || ny < 0 || nx >= b.grid || ny >= b.grid) return;
  final nb = b.at(nx, ny);
  if (!nb.canRotate || b.occupied.contains(nb)) return;
  for (var k = 0; k < 4 && nb.edges[Dir.opposite(d)] == 1; k++) {
    nb.turns += 1;
    b.recompute(0);
  }
}
