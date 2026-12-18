// ===== F-3: LIVE SNAKE RUN =====
// Port of index.html modules 2 + 3 + V2-1. The snake leaves the den as soon as
// its first edge connects and advances at the chapter speed; the route is
// committed tile by tile as the head crosses. Distances are in TILE units.
// Rules that never break: tiles under the body can't rotate (occupied lock);
// at a dead edge the snake waits 1.5 s (grace bump) before failing.
// Pure logic (no rendering) so the 500-level escape battery runs headless.
import 'dart:math' as math;

import 'board_state.dart';
import 'edges.dart';
import 'pickups.dart';

const double kGraceMs = 1500; // grace bump at a dead edge (never break)
const double kRestMs = 6000; // snake coils on a rest pad; tap it to resume early
const double kBodyLen = 2.1; // tiles
// F-8: with open ends, a piece being tapped round beside the den often faces it
// for a moment; the snake only sets off once a side has stayed joined this long
const double kArmMs = 650;
const double kArcLen = math.pi / 4; // quarter arc through a tile, in tiles

enum RunPhase { build, run, escaped, failed }

class Seg {
  Seg(this.t, this.entry, this.exit, this.len, this.cumStart);
  final Tile t;
  final int entry; // -1: rises from the tile centre (den / portal exit)
  final int exit; // -2: sinks into the tile centre (portal entrance)
  final double len, cumStart;
}

/// Events the renderer/audio react to (drained each frame).
sealed class RunEvent {}

class StarPicked extends RunEvent {
  StarPicked(this.t, this.slot);
  final Tile t;
  final int slot;
}

class KeyPicked extends RunEvent {
  KeyPicked(this.t);
  final Tile t;
}

class TileCleared extends RunEvent {
  TileCleared(this.t, this.n);
  final Tile t;
  final int n; // 0,1,2… for the rising trail note
}

class Bumped extends RunEvent {}

/// F-15: the head entered a new tile (close-call detection lives in the scene).
class Entered extends RunEvent {
  Entered(this.t);
  final Tile t;
}

/// F-12: a power-up collected.
class PickedUp extends RunEvent {
  PickedUp(this.t, this.kind);
  final Tile t;
  final Pickup kind;
}

class Rested extends RunEvent {}

class Escaped extends RunEvent {}

class Failed extends RunEvent {}

/// E-7: the snake stepped back from a dead end.
class SteppedBack extends RunEvent {
  SteppedBack(this.tiles);
  final int tiles;
}

/// E-7: the run's collected state as the head entered a tile — what a step
/// back restores (stars, keys and power-ups on the dropped tiles go back).
class _Snap {
  _Snap(SnakeRun r)
      : stars = r.starsCollected,
        starsDone = {...r._starsDone},
        keys = {...r.keysCollected},
        pickupsDone = {...r._pickupsDone},
        restDone = {...r._restDone},
        cleared = {...r.cleared},
        bonusMs = r.bonusMs,
        hourglassMs = r.hourglassMs,
        shield = r.shield,
        banked = r.rewindsBanked;
  final int stars, banked; // banked: kept for reference (a step back never refunds a spent shell)
  final Set<Tile> starsDone, pickupsDone, restDone, cleared;
  final Set<int> keys;
  final double bonusMs, hourglassMs;
  final bool shield;
}

/// E-7: after a step back the snake waits this long at most (or until the
/// way ahead is joined and at least [kRewindMinHoldMs] has passed).
const double kRewindHoldMs = 3000, kRewindMinHoldMs = 450;

/// E-7: how many tiles a step back drops.
const int kStepBackTiles = 2;

class SnakeRun {
  /// [pace] (D-1): × the chapter speed — the level's place on its chapter
  /// curve, the game mode and the adaptive help (1 = the speed as made).
  SnakeRun(this.board, {this.zen = false, double pace = 1})
      : tilesPerSec = pace / board.level.speed;

  final BoardState board;

  // ===== E-12: ZEN SNAKE FOLLOWS YOU =====
  /// Zen practice (the owner: it waited in its den for the whole route, then
  /// dashed at 3 tiles/s — not like the campaign at all). Now it behaves like
  /// the campaign snake — sets off once a den side stays joined, moves along
  /// what the player builds at the level's own speed — but never dies: at a
  /// dead edge it waits as long as it takes (and takes another open way out
  /// of its tile once the player builds one); when no turn of a free tile
  /// could ever let it on, it calmly backs up two tiles and waits for the
  /// player to re-route. No stars, no timer, no unlocks.
  final bool zen;
  double armMs = 0; // how long a den side has been joined (live start wind-up)
  double tilesPerSec;
  RunPhase phase = RunPhase.build;
  final List<Seg> segs = [];
  double total = 0;
  int runoffDir = 0;
  double endX = 0, endY = 0; // tile units from the board origin

  double dist = 0;
  bool bumped = false;
  double bumpElapsed = 0;

  // ===== W-1: HOW CLOSE IS THE EDGE? (read-only, for the scene's tension) =====
  /// Tiles left before the head reaches a dead edge — the next tile on its way
  /// is not joined, is a shut gate or a one-way the wrong way — or null when
  /// the way on is open, at the exit, through a portal, in Zen or not running.
  /// Never changes the run (batteries untouched).
  double? get deadEdgeIn {
    if (phase != RunPhase.run || zen || segs.isEmpty) return null;
    final last = segs.last;
    if (last.t.type == TileType.exit || last.exit < 0) return null;
    final d = last.exit;
    final nx = last.t.x + Dir.dx[d], ny = last.t.y + Dir.dy[d];
    final inb = nx >= 0 && ny >= 0 && nx < board.grid && ny < board.grid;
    final nb = inb ? board.at(nx, ny) : null;
    final open = nb != null &&
        nb.edges[Dir.opposite(d)] == 1 &&
        (nb.def.gateId == 0 || keysCollected.contains(nb.def.gateId)) &&
        (nb.def.oneWayDir == null || nb.def.oneWayDir == d);
    if (open) return null;
    return math.max(0.0, total - dist);
  }
  bool resting = false;
  double restElapsed = 0;
  int starsCollected = 0;
  final Set<int> keysCollected = {};
  final Set<Tile> _starsDone = {};
  final Set<Tile> _restDone = {};
  final Set<Tile> cleared = {};
  final List<RunEvent> events = [];
  double slowmoMs = 0; // rewarded slow-mo (50 % speed) remaining (F-7 wiring)

  // F-12 power-ups
  double bonusMs = 0; // apples: taken off the speed-medal clock
  double hourglassMs = 0; // half speed remaining
  bool shield = false; // bubble held: the next dead edge waits longer
  double graceMs = kGraceMs; // grace of the current bump

  // F-15: a close call (a tile finished just before the head reached it)
  // slows the snake for a heartbeat. Set by the game scene, never by logic,
  // so headless batteries are unaffected.
  double closeCallMs = 0;
  final Set<Tile> _pickupsDone = {};
  bool pickedUp(Tile t) => _pickupsDone.contains(t);

  // ===== E-7: STEP BACK =====
  int rewindsBanked = 0; // rewind shells crossed (and not yet used)

  /// E-9: bumped whenever the route behind the head changes (a step back, a
  /// re-chosen way out) so the painted trail is rebuilt along the real path.
  int routeRevision = 0;
  final List<_Snap> _snaps = []; // one per seg, taken as the head enters it
  double holdMs = 0, _held = 0; // waiting after a step back
  bool get holding => holdMs > 0;

  /// A trapped snake that has left its den can step back.
  bool get canStepBack => phase == RunPhase.failed && !zen && segs.length >= 2;

  /// E-12: the Zen snake is waiting at a dead edge (no countdown: it never fails).
  bool get zenWaiting => zen && bumped && phase == RunPhase.run;

  /// E-12 (Zen hint off the 3-star route): a free tile beside the head and
  /// the turns that make the snake's way on from there lead out (the side it
  /// is heading for first); null when no single turn does. N-1: the campaign
  /// hint uses it too, when an open den side took the snake off the route.
  (Tile, int)? zenWayOn() {
    if (phase != RunPhase.run || segs.isEmpty) return null;
    final last = segs.last;
    if (last.exit < 0) return null;
    final sides = [last.exit, for (var d = 0; d < 4; d++) if (d != last.exit) d];
    for (final d in sides) {
      if (last.t.edges[d] == 0 || d == last.entry) continue;
      final nx = last.t.x + Dir.dx[d], ny = last.t.y + Dir.dy[d];
      if (nx < 0 || ny < 0 || nx >= board.grid || ny >= board.grid) continue;
      final nb = board.at(nx, ny);
      if (!nb.canRotate || board.occupied.contains(nb)) continue;
      final was = nb.turns;
      for (final k in const [0, 1, -1, 2]) {
        nb.turns = was + k;
        board.recompute(0);
        final ok = nb.edges[Dir.opposite(d)] == 1 && _searchExit(only: d);
        nb.turns = was;
        board.recompute(0);
        if (ok) return k == 0 ? null : (nb, k);
      }
    }
    return null;
  }

  /// E-12: whether the player can still lead the Zen snake out from here.
  bool get zenCanBeLedOut => phase != RunPhase.run || segs.isEmpty || _zenCanReachExit();

  /// Drops the last [tiles] tiles of the route (never the den): the snake
  /// goes back to where it was before them, everything it collected there
  /// goes back on the board, the tiles it leaves can be turned again, and it
  /// waits a moment for the player to fix the way ahead. Returns the tiles
  /// dropped (0 = nothing to step back to).
  int stepBack([int tiles = kStepBackTiles]) {
    if (!canStepBack) return 0;
    return _rewind(tiles);
  }

  /// E-12 (Zen): how long the snake sits at a dead edge before it checks
  /// whether the player could still open the way, and backs up if not.
  static const double kZenStuckMs = 1200;

  /// Whether the player could still lead the snake from where it is to the
  /// exit by turning free tiles: a search over (tile, way in) from the head,
  /// through tiles not under the body — a free piece may leave by any side
  /// its shape can turn to (straight: on; corner: left/right; tee and cross:
  /// on/left/right), a fixed piece only by its open sides; portals carry it
  /// to their twin; a one-way only the right way; a gate only with its key
  /// (held, or picked up on the way there).
  bool _zenCanReachExit() {
    final key = (board.revision, segs.length, keysCollected.length, -1);
    if (key == _reachKey) return _reachable;
    _reachKey = key;
    return _reachable = _searchExit();
  }

  /// E-12: whether the way the snake is about to take leads out (after a
  /// back-up it only moves on once it does — never straight back in).
  bool _zenWayAheadLeadsOut() {
    final key = (board.revision, segs.length, keysCollected.length, segs.last.exit);
    if (key == _aheadKey) return _ahead;
    _aheadKey = key;
    return _ahead = _searchExit(only: segs.last.exit);
  }

  (int, int, int, int)? _reachKey, _aheadKey;
  bool _reachable = true, _ahead = true;

  bool _searchExit({int? only}) {
    final last = segs.last;
    if (last.exit == -2 || last.t.type == TileType.exit) return true;
    final g = board.grid;
    var held = 0; // keys as a bit mask (ids 1..3)
    for (final k in keysCollected) {
      held |= 1 << k;
    }
    final seen = <int>{};
    // x, y, travel direction, keys, and whether the tile counts as it is
    // turned now (the next tile when checking the way ahead)
    final q = <(int, int, int, int, bool)>[];
    void from(Tile t, int entry, int keys, [int? onlyDir]) {
      final e = t.edges;
      for (var d = 0; d < 4; d++) {
        if (e[d] == 1 && d != entry && (onlyDir == null || d == onlyDir)) q.add((t.x + Dir.dx[d], t.y + Dir.dy[d], d, keys, onlyDir != null));
      }
    }

    from(last.t, last.entry, held, only);
    for (var qi = 0; qi < q.length; qi++) {
      var (x, y, d, keys, asIs) = q[qi];
      if (x < 0 || y < 0 || x >= g || y >= g) continue;
      if (!asIs && !seen.add((((y * g) + x) * 4 + d) * 16 + keys)) continue;
      final nb = board.at(x, y);
      if (board.occupied.contains(nb)) continue;
      final g0 = nb.def.gateId;
      if (g0 != 0 && keys & (1 << g0) == 0) continue; // a gate opens only with its key
      if (nb.def.oneWayDir != null && nb.def.oneWayDir != d) continue;
      if (nb.def.keyId != 0) keys |= 1 << nb.def.keyId;
      final back = Dir.opposite(d);
      if (nb.canRotate && !asIs) {
        final outs = switch (nb.type) {
          TileType.straight => [d],
          TileType.corner => [(d + 1) % 4, (d + 3) % 4],
          _ => [d, (d + 1) % 4, (d + 3) % 4],
        };
        for (final o in outs) {
          q.add((x + Dir.dx[o], y + Dir.dy[o], o, keys, false));
        }
        continue;
      }
      if (nb.edges[back] == 0) continue; // a fixed piece that doesn't open this way
      if (nb.type == TileType.exit) return true;
      if (nb.type == TileType.portal) {
        final tw = board.portalTwin(nb);
        if (tw != null && !board.occupied.contains(tw)) from(tw, -1, keys);
        continue;
      }
      from(nb, back, keys);
    }
    return false;
  }

  /// E-12 (Zen): the snake has gone twice round a ring the player can never
  /// open — so short (≤ 4 tiles) that its body always covers every tile, or
  /// made only of pieces that can't turn. (A longer ring is fine: it circles
  /// until the player opens it, the campaign's rule.)
  bool _zenRingTrap() {
    final n = segs.length;
    for (var k = 2; k <= 12 && n - 1 - 2 * k >= 0; k++) {
      final t = segs[n - 1].t;
      if (segs[n - 1 - k].t != t || segs[n - 1 - 2 * k].t != t) continue;
      final ring = [for (var i = n - k; i < n; i++) segs[i].t];
      return k <= 4 || ring.every((r) => !r.canRotate);
    }
    return false;
  }

  /// E-12 (Zen): stuck where no turn can lead it out — back up a tile at a
  /// time (never past the den) until the player can show it a way again.
  void _zenBackUp() {
    // (tiles already dropped this step — e.g. out of a ring — count too)
    var dropped = 0;
    for (final e in events) {
      if (e is SteppedBack) dropped += e.tiles;
    }
    while (segs.length >= 2 && !_zenCanReachExit()) {
      final n = _rewind(1);
      if (n == 0) break;
      dropped += n;
    }
    events.removeWhere((e) => e is SteppedBack);
    if (dropped > 0) events.add(SteppedBack(dropped));
  }

  int _rewind(int tiles) {
    var keep = math.max(1, segs.length - tiles);
    // E-9: never wait on a portal entrance (the wormhole would carry the snake
    // straight back into the trap): wait one tile before it
    while (keep > 1 && segs[keep - 1].exit == -2) {
      keep--;
    }
    // E-9: shells already collected stay collected (one shell = one step back,
    // it can't be farmed by stepping back over it)
    final shellsTaken = [for (final t in _pickupsDone) if (board.pickups[t] == Pickup.shell) t];
    final dropped = segs.length - keep;
    final s = _snaps[keep];
    segs.removeRange(keep, segs.length);
    _snaps.removeRange(keep, _snaps.length);
    final last = segs.last;
    total = last.cumStart + last.len;
    runoffDir = last.exit >= 0 ? last.exit : 1;
    endX = last.t.x + 0.5 + (last.exit >= 0 ? Dir.dx[last.exit] * 0.5 : 0);
    endY = last.t.y + 0.5 + (last.exit >= 0 ? Dir.dy[last.exit] * 0.5 : 0);
    _cursor = 0;
    starsCollected = s.stars;
    _starsDone
      ..clear()
      ..addAll(s.starsDone);
    keysCollected
      ..clear()
      ..addAll(s.keys);
    _pickupsDone
      ..clear()
      ..addAll(s.pickupsDone)
      ..addAll(shellsTaken);
    _restDone
      ..clear()
      ..addAll(s.restDone);
    cleared
      ..clear()
      ..addAll(s.cleared);
    bonusMs = s.bonusMs;
    hourglassMs = s.hourglassMs;
    shield = s.shield;
    // the banked count is NOT restored: what was spent stays spent
    dist = total;
    phase = RunPhase.run;
    bumped = false;
    bumpElapsed = 0;
    resting = false;
    holdMs = kRewindHoldMs;
    _held = 0;
    routeRevision++;
    _updateOccupied();
    events.add(SteppedBack(dropped));
    return dropped;
  }

  /// E-7: the tile the snake waits on chose its way out while the board was
  /// still broken; once the player has rebuilt it, choose again (the tile is
  /// under the head, so it cannot turn — only which open side it leaves by).
  void _rechooseLast() {
    final last = segs.last;
    var exit = _chooseExitAvoiding(last.t, last.entry);
    // E-12 (Zen): a side the player has joined beats one still open to
    // nowhere — even when it means crossing old trail (else a snake on a
    // cross waits forever for the one fresh side while the joined ones sit there)
    if (zen && exit >= 0 && !_joinedOut(last.t, exit)) {
      final joined = [for (var d = 0; d < 4; d++) if (d != last.entry && last.t.edges[d] == 1 && _joinedOut(last.t, d)) d];
      if (joined.isNotEmpty) {
        final fresh = [for (final d in joined) if (!_visitedBefore(last.t.x + Dir.dx[d], last.t.y + Dir.dy[d])) d];
        exit = (fresh.isNotEmpty ? fresh : joined).first;
      }
    }
    if (exit == last.exit) return;
    final len = (last.entry == -1 || exit == -2)
        ? 0.5
        : exit == (last.entry + 2) % 4
            ? 1.0
            : kArcLen;
    segs[segs.length - 1] = Seg(last.t, last.entry, exit, len, last.cumStart);
    routeRevision++;
    total = last.cumStart + len;
    dist = total;
    runoffDir = exit >= 0 ? exit : 1;
    endX = last.t.x + 0.5 + (exit >= 0 ? Dir.dx[exit] * 0.5 : 0);
    endY = last.t.y + 0.5 + (exit >= 0 ? Dir.dy[exit] * 0.5 : 0);
  }

  /// [_chooseExit] for a tile already on the route: its own seg must not
  /// count as 'visited' for the neighbour check.
  int _chooseExitAvoiding(Tile t, int entry) {
    final mine = segs.removeLast();
    final e = _chooseExit(t, entry);
    segs.add(mine);
    return e;
  }

  /// E-12: whether leaving [t] by side [d] enters a joined tile the snake may enter.
  bool _joinedOut(Tile t, int d) {
    final nx = t.x + Dir.dx[d], ny = t.y + Dir.dy[d];
    if (nx < 0 || ny < 0 || nx >= board.grid || ny >= board.grid) return false;
    final nb = board.at(nx, ny);
    if (board.occupied.contains(nb)) return false;
    final gateOpen = nb.def.gateId == 0 || keysCollected.contains(nb.def.gateId);
    final onewayOk = nb.def.oneWayDir == null || nb.def.oneWayDir == d;
    return nb.edges[Dir.opposite(d)] == 1 && gateOpen && onewayOk;
  }

  /// [_visited] ignoring the head's own seg.
  bool _visitedBefore(int x, int y) {
    for (var i = 0; i < segs.length - 1; i++) {
      if (segs[i].t.x == x && segs[i].t.y == y) return true;
    }
    return false;
  }

  /// The tile the head would enter next, if the way there is open now.
  Tile? _enterable() {
    final last = segs.last, d = last.exit;
    if (d < 0) return last.t; // portal / flag: no edge to check
    final nx = last.t.x + Dir.dx[d], ny = last.t.y + Dir.dy[d];
    if (nx < 0 || ny < 0 || nx >= board.grid || ny >= board.grid) return null;
    final nb = board.at(nx, ny);
    final gateOpen = nb.def.gateId == 0 || keysCollected.contains(nb.def.gateId);
    final onewayOk = nb.def.oneWayDir == null || nb.def.oneWayDir == d;
    return nb.edges[Dir.opposite(d)] == 1 && gateOpen && onewayOk ? nb : null;
  }

  bool get running => phase == RunPhase.run;

  // ---- route building ------------------------------------------------------
  bool denConnected() {
    final den = board.den, e = den.edges;
    for (var d = 0; d < 4; d++) {
      if (e[d] == 0) continue;
      final nx = den.x + Dir.dx[d], ny = den.y + Dir.dy[d];
      if (nx >= 0 && ny >= 0 && nx < board.grid && ny < board.grid && board.at(nx, ny).edges[Dir.opposite(d)] == 1) {
        return true;
      }
    }
    return false;
  }

  Map<Tile, int> _exitDistances() {
    final g = board.grid;
    final dist = <Tile, int>{board.exit: 0};
    final q = <Tile>[board.exit];
    for (var qi = 0; qi < q.length; qi++) {
      final t = q[qi], e = t.edges;
      for (var d = 0; d < 4; d++) {
        if (e[d] == 0) continue;
        final nx = t.x + Dir.dx[d], ny = t.y + Dir.dy[d];
        if (nx < 0 || ny < 0 || nx >= g || ny >= g) continue;
        final nb = board.at(nx, ny);
        if (!dist.containsKey(nb) && nb.edges[Dir.opposite(d)] == 1) {
          dist[nb] = dist[t]! + 1;
          q.add(nb);
        }
      }
      final tw = board.portalTwin(t);
      if (tw != null && !dist.containsKey(tw)) {
        dist[tw] = dist[t]! + 1;
        q.add(tw);
      }
    }
    return dist;
  }

  int _chooseExit(Tile t, int entry) {
    final e = t.edges;
    if (t.type == TileType.exit && !board.classicEnds) return -2; // F-8: sink into the flag
    if (t.type == TileType.portal) {
      if (entry == -1) {
        for (var d = 0; d < 4; d++) {
          if (e[d] == 1) return d;
        }
      }
      return -2;
    }
    var cands = [for (var d = 0; d < 4; d++) if (d != entry && e[d] == 1) d];
    if (cands.isEmpty) return (entry + 2) % 4; // exit tile: straight off the board
    // never turn back onto the snake's own trail: a valid route visits each tile
    // once, and while the route ahead is unbuilt a closed shortcut chord would
    // otherwise lead the snake back into its den (bug found by the F-4 battery)
    final fresh = [
      for (final d in cands)
        if (!_visited(t.x + Dir.dx[d], t.y + Dir.dy[d])) d,
    ];
    if (fresh.isNotEmpty) cands = fresh;
    if (cands.length == 1) return cands[0];
    // at a junction, take the matched edge closest to the exit (no loops)
    final dist = _exitDistances();
    int? best;
    var bestScore = 1 << 30;
    for (final d in cands) {
      final nx = t.x + Dir.dx[d], ny = t.y + Dir.dy[d];
      if (nx < 0 || ny < 0 || nx >= board.grid || ny >= board.grid) continue;
      final nb = board.at(nx, ny);
      if (nb.edges[Dir.opposite(d)] == 0) continue;
      final score = dist[nb] ?? 1000000000;
      if (score < bestScore) {
        bestScore = score;
        best = d;
      }
    }
    return best ?? cands[0];
  }

  bool _visited(int x, int y) {
    for (final s in segs) {
      if (s.t.x == x && s.t.y == y) return true;
    }
    return false;
  }

  void _appendSeg(Tile t, int entry) {
    _snaps.add(_Snap(this)); // E-7: what a step back to this tile restores
    final exit = _chooseExit(t, entry);
    final len = (entry == -1 || exit == -2)
        ? 0.5
        : exit == (entry + 2) % 4
            ? 1.0
            : kArcLen;
    segs.add(Seg(t, entry, exit, len, total));
    total += len;
    runoffDir = exit >= 0 ? exit : 1;
    endX = t.x + 0.5 + (exit >= 0 ? Dir.dx[exit] * 0.5 : 0);
    endY = t.y + 0.5 + (exit >= 0 ? Dir.dy[exit] * 0.5 : 0);
  }

  void start() {
    segs.clear();
    _snaps.clear();
    total = 0;
    _appendSeg(board.den, -1);
    phase = RunPhase.run;
    dist = 0;
    bumped = false;
    bumpElapsed = 0;
  }

  // ---- one fixed logic step --------------------------------------------------
  double speedFactor() {
    var f = 1.0;
    if (slowmoMs > 0) f *= 0.5;
    if (hourglassMs > 0) f *= 0.5;
    if (closeCallMs > 0) f *= 0.3;
    f *= math.min(1, 0.55 + 0.45 * dist); // emerge gently from the burrow
    final last = segs.isEmpty ? null : segs.last;
    if (last != null && last.t.type == TileType.exit && dist > total - 1) {
      f *= dist > total ? 2.4 : 1.25; // exit whip, then a quick gulp into the flag
    }
    return f;
  }

  void step(double stepMs) {
    if (phase == RunPhase.build) {
      if (denConnected()) {
        armMs += stepMs;
        if (armMs >= kArmMs || board.classicEnds) start();
      } else {
        armMs = 0;
      }
      return;
    }
    if (phase != RunPhase.run) return;
    if (slowmoMs > 0) slowmoMs = math.max(0, slowmoMs - stepMs);
    if (hourglassMs > 0 && !resting) hourglassMs = math.max(0, hourglassMs - stepMs);
    if (closeCallMs > 0) closeCallMs = math.max(0, closeCallMs - stepMs);
    _advance(stepMs);
    _collect();
    _markCleared();
    _updateOccupied();
  }

  void _advance(double stepMs) {
    if (holdMs > 0) {
      // E-7: waiting after a step back — go once the way ahead is joined
      _held += stepMs;
      // E-12: a Zen snake that backed up waits until the way it would take
      // leads out (else it would walk straight back into the same dead end)
      holdMs = zen ? kRewindHoldMs : math.max(0, holdMs - stepMs);
      // E-12: still no way out from here (it needs a tile under the body):
      // back up further
      if (zen && segs.length >= 2 && !_zenCanReachExit()) _zenBackUp();
      if (_held >= kRewindMinHoldMs) _rechooseLast(); // the player may have rebuilt the way out
      if (_held >= kRewindMinHoldMs && _enterable() != null && (!zen || _zenWayAheadLeadsOut())) holdMs = 0;
      if (holdMs > 0) return;
      _rechooseLast();
    }
    if (resting) {
      restElapsed += stepMs;
      if (restElapsed >= kRestMs) resting = false;
      return;
    }
    dist += tilesPerSec * speedFactor() * stepMs / 1000;
    for (final s in segs) {
      if (!s.t.def.rest || _restDone.contains(s.t)) continue;
      final centre = s.cumStart + s.len / 2;
      if (dist >= centre) {
        dist = centre;
        _restDone.add(s.t);
        resting = true;
        restElapsed = 0;
        events.add(Rested());
        return;
      }
    }
    while (dist >= total) {
      final last = segs.last;
      if (last.t.type == TileType.exit) {
        if (dist >= total + kBodyLen + (board.classicEnds ? 0.3 : 0)) {
          phase = RunPhase.escaped;
          board.occupied.clear();
          events.add(Escaped());
        }
        return;
      }
      if (last.exit == -2) {
        _appendSeg(board.portalTwin(last.t)!, -1); // wormhole: surface at the twin
        bumped = false;
        bumpElapsed = 0;
        continue;
      }
      final d = last.exit;
      final nx = last.t.x + Dir.dx[d], ny = last.t.y + Dir.dy[d];
      final inb = nx >= 0 && ny >= 0 && nx < board.grid && ny < board.grid;
      final nb = inb ? board.at(nx, ny) : null;
      final gateOpen = nb == null || nb.def.gateId == 0 || keysCollected.contains(nb.def.gateId);
      final onewayOk = nb == null || nb.def.oneWayDir == null || nb.def.oneWayDir == d;
      if (nb != null && nb.edges[Dir.opposite(d)] == 1 && gateOpen && onewayOk) {
        _appendSeg(nb, Dir.opposite(d));
        events.add(Entered(nb));
        bumped = false;
        bumpElapsed = 0;
        if (zen && _zenRingTrap()) {
          _rewind(kStepBackTiles); // out of a ring no turn could ever open
          _zenBackUp(); // and further while no way out can be built from there
          return;
        }
      } else {
        dist = total; // grace bump: park at the dead edge, never die instantly
        if (!bumped) {
          bumped = true;
          bumpElapsed = 0;
          graceMs = shield ? kBubbleGraceMs : kGraceMs; // a bubble pops into extra time
          shield = false;
          events.add(Bumped());
        }
        bumpElapsed += stepMs;
        if (zen) {
          // E-12: never fails — wait; take another open side once it is joined;
          // back up when the way can't be opened from here at all
          _rechooseLast();
          if (bumpElapsed >= kZenStuckMs && segs.length >= 2 && !_zenCanReachExit()) _zenBackUp();
          return;
        }
        if (bumpElapsed >= graceMs) {
          phase = RunPhase.failed;
          events.add(Failed());
        }
        return;
      }
    }
  }

  void _collect() {
    for (final s in segs) {
      if (s.cumStart > dist) break;
      final t = s.t;
      if (t.def.star && !_starsDone.contains(t)) {
        _starsDone.add(t);
        events.add(StarPicked(t, starsCollected++));
      }
      if (t.def.keyId != 0 && keysCollected.add(t.def.keyId)) events.add(KeyPicked(t));
      final pk = board.pickups[t];
      if (pk != null && _pickupsDone.add(t)) {
        switch (pk) {
          case Pickup.apple:
            bonusMs += kAppleMs;
          case Pickup.hourglass:
            hourglassMs = kHourglassMs;
          case Pickup.bubble:
            shield = true;
          case Pickup.shell:
            rewindsBanked++;
        }
        events.add(PickedUp(t, pk));
      }
    }
  }

  void _markCleared() {
    for (final s in segs) {
      if (s.cumStart + s.len > dist) break;
      if (cleared.add(s.t)) events.add(TileCleared(s.t, cleared.length - 1));
    }
  }

  void _updateOccupied() {
    board.occupied.clear();
    final head = dist, tail = math.max(0, dist - kBodyLen);
    for (final s in segs) {
      if (s.cumStart < head && s.cumStart + s.len > tail) board.occupied.add(s.t);
    }
  }

  bool starCollected(Tile t) => _starsDone.contains(t);

  /// F-15: tiles left to the exit along the built track from the head's tile,
  /// or null while the route to the flag is still open.
  int? tilesToExit() {
    if (segs.isEmpty) return null;
    return _exitDistances()[segs.last.t];
  }

  /// Tap the coiled snake to send it early.
  bool wakeIfTapped(Tile t) {
    if (!resting || !board.occupied.contains(t)) return false;
    resting = false;
    return true;
  }

  // ---- geometry (tile units, board origin) ------------------------------------
  /// Head distance as drawn: interpolated within the current logic step.
  double renderDist(double alphaStepMs) {
    var d = (phase == RunPhase.run && !bumped && !resting && holdMs <= 0) ? dist + tilesPerSec * speedFactor() * alphaStepMs / 1000 : dist;
    if (segs.isNotEmpty && segs.last.t.type != TileType.exit && d > total) d = total;
    return d;
  }

  int _cursor = 0;

  (double, double) point(double d) {
    if (segs.isEmpty) return (board.den.x + 0.5, board.den.y + 0.5);
    if (d <= 0) return (segs[0].t.x + 0.5, segs[0].t.y + 0.5);
    if (d >= total) {
      if (segs.last.exit == -2) return (endX, endY); // swallowed by the flag / portal
      final over = d - total;
      return (endX + Dir.dx[runoffDir] * over, endY + Dir.dy[runoffDir] * over);
    }
    var i = _cursor < segs.length ? _cursor : 0;
    while (i > 0 && d < segs[i].cumStart) {
      i--;
    }
    while (i < segs.length - 1 && d >= segs[i + 1].cumStart) {
      i++;
    }
    _cursor = i;
    final s = segs[i];
    final p = (d - s.cumStart) / s.len;
    final cx = s.t.x + 0.5, cy = s.t.y + 0.5;
    if (s.exit == -2) {
      final enx = cx + Dir.dx[s.entry] * 0.5, eny = cy + Dir.dy[s.entry] * 0.5;
      return (enx + (cx - enx) * p, eny + (cy - eny) * p);
    }
    final exx = cx + Dir.dx[s.exit] * 0.5, exy = cy + Dir.dy[s.exit] * 0.5;
    if (s.entry == -1) return (cx + (exx - cx) * p, cy + (exy - cy) * p);
    final enx = cx + Dir.dx[s.entry] * 0.5, eny = cy + Dir.dy[s.entry] * 0.5;
    if (s.exit == (s.entry + 2) % 4) return (enx + (exx - enx) * p, eny + (exy - eny) * p);
    // quarter arc around the corner shared by the entry and exit edges
    final kx = cx + (Dir.dx[s.entry] + Dir.dx[s.exit]) * 0.5;
    final ky = cy + (Dir.dy[s.entry] + Dir.dy[s.exit]) * 0.5;
    final a0 = math.atan2(eny - ky, enx - kx), a1 = math.atan2(exy - ky, exx - kx);
    var da = a1 - a0;
    while (da > math.pi) {
      da -= 2 * math.pi;
    }
    while (da < -math.pi) {
      da += 2 * math.pi;
    }
    final a = a0 + da * p;
    return (kx + math.cos(a) * 0.5, ky + math.sin(a) * 0.5);
  }
}
