// ===== Q-1: SLIDE LAB — playing a level (rules, boosters, the snake) =====
// Pure rules: the scene calls [SlidePlay] for every touch and reads [fx] (what
// just happened, for sounds and effects) after each call and each [step].
import 'dart:math' as math;

import 'slide_core.dart';

/// Something the scene shows / plays. [x], [y] are cells.
class SlideFx {
  SlideFx(this.kind, this.x, this.y, {this.text, this.colour = -1, this.n = 0, this.cells = const []});
  final String kind;
  final int x, y;
  final String? text;
  final int colour; // pack index, or -1
  final int n;
  final List<(int, int)> cells;
  @override
  String toString() => '$kind($x,$y${text == null ? '' : ' $text'})';
}

/// The snake: a route of tile segments (entry → exit side) and its progress.
class SlideSeg {
  SlideSeg(this.x, this.y, this.entry, this.exit);
  final int x, y, entry;
  int exit;
}

/// One cell of a way home: where the snake comes in and goes out, and whether
/// the block there stays put (turned only) or a loose block is slid in.
class WayCell {
  const WayCell(this.x, this.y, this.entry, this.out, this.stuck);
  final int x, y, entry, out;
  final bool stuck;
}

class SlideSnake {
  SlideSnake(this.route, this.visits);
  final List<SlideSeg> route;
  final Map<String, int> visits;
  double t = 0, wait = 0;
  int shield = 0, boost = 0, chain = 0, lastC = -1, n = 0;
  bool prismLast = false, done = false, failed = false;
  final List<(double, double)> trail = []; // head positions in cell units (centre of x = x + .5)

  /// Cells the body covers (they can't move or turn).
  Set<String> get body => {for (var i = math.max(0, route.length - 3); i < route.length; i++) '${route[i].x},${route[i].y}'};
}

class _Snap {
  _Snap(this.grid, this.moves, this.score, this.prog);
  final SlideGrid grid;
  final int moves, score;
  final Map<String, int> prog;
}

const double kSlideSpeed = 1.7, kSlideGrace = 1.8;

class SlidePlay {
  SlidePlay(this.level, {Map<String, int>? boosters})
      : grid = cloneGrid(level.grid),
        boosters = boosters ?? {'hammer': 3, 'swap': 3, 'wand': 2} {
    conn = connectedIn(grid);
  }

  final SlideLevel level;
  SlideGrid grid;
  final Map<String, int> boosters; // shared with the save (the scene persists it)
  Set<String> conn = {};
  SlideSnake? snake;
  int moves = 0, score = 0, mergeChain = 0;
  double _clock = 0, _mergeAt = -1e9;
  Map<String, int> prog = _fresh();
  final List<_Snap> _history = [];
  _Snap? _goSnap;
  final List<SlideFx> fx = [];

  /// Set when a run ends: escaped with every goal (stars 1-3), or missed goals.
  int? stars;
  List<SlideGoal> missed = [];

  int get n => grid.length;
  SlideSpec get spec => level.spec;
  List<PackEntry> get pack => level.pack;
  static Map<String, int> _fresh() => {'gems': 0, 'chain': 0, 'merges': 0, 'snug': 0, 'ice': 0, 'crates': 0, 'bank': 0};

  SlideTile? at(int x, int y) => (x < 0 || y < 0 || x >= n || y >= n) ? null : grid[y][x];
  String k(int x, int y) => '$x,$y';
  bool linked(int x, int y, int d) => linkedIn(grid, x, y, d);
  Set<String> get occupied => snake?.body ?? const {};
  bool get trackDone => conn.contains(exitKeyIn(grid));
  bool get canUndo => _history.isNotEmpty && snake == null;
  bool get running => snake != null && !snake!.done && !snake!.failed;

  void _afterChange({bool quiet = false}) {
    final before = conn.length;
    conn = connectedIn(grid);
    if (!quiet && conn.length > before && snake == null) fx.add(SlideFx('chime', 0, 0, n: conn.length - 1));
    if (!quiet && trackDone && snake == null && before != conn.length) fx.add(SlideFx('ready', 0, 0));
  }

  void _push() {
    _history.add(_Snap(cloneGrid(grid), moves, score, Map.of(prog)));
    if (_history.length > 40) _history.removeAt(0);
  }

  void _restore(_Snap s) {
    grid = cloneGrid(s.grid);
    moves = s.moves;
    score = s.score;
    prog = Map.of(s.prog);
    _afterChange(quiet: true);
  }

  // ---- input ---------------------------------------------------------------
  /// Why the block at (x, y) can't be lifted, or null.
  String? liftRefusal(int x, int y) {
    final t = at(x, y);
    if (t == null || t.isHole) return '';
    if (t.fixed) return t.type == SlideType.crate ? 'Crates don’t move: break them' : 'That piece is fixed';
    if (t.ice > 0) return 'Frozen: crack the ice first';
    if (t.honey) return 'Honey keeps it in place (it still turns)';
    if (occupied.contains(k(x, y))) return 'The snake is on that block';
    return null;
  }

  /// A tap: turn the block a quarter clockwise.
  bool tap(int x, int y) {
    final t = at(x, y);
    if (t == null || t.isHole) return false;
    final why = t.fixed
        ? (t.type == SlideType.crate ? 'Break crates with merges or the snake' : 'That piece is fixed')
        : t.ice > 0
            ? 'Frozen: crack the ice first'
            : occupied.contains(k(x, y))
                ? 'The snake is on that block'
                : null;
    if (why != null) {
      fx.add(SlideFx('refuse', x, y, text: why));
      return false;
    }
    _push();
    t.rot += 1;
    moves++;
    fx.add(SlideFx('turn', x, y, colour: t.c));
    _afterChange();
    return true;
  }

  /// Why dropping the block from (ax, ay) onto the block at (bx, by) can't merge, or null.
  /// The owner (Q-1c): same-colour power blocks MERGE too (tiers add up);
  /// only power blocks of different colours blast.
  String? mergeRefusal(int ax, int ay, int bx, int by) {
    final a = at(ax, ay), b = at(bx, by);
    if (a == null || b == null || b.isHole) return 'Nothing there';
    if (b.fixed) return b.type == SlideType.crate ? 'Crates don’t merge: break them' : 'That piece is fixed';
    if (b.ice > 0) return 'Frozen: crack the ice first';
    if (occupied.contains(k(bx, by))) return 'The snake is on that block';
    if (a.c != b.c) {
      if (a.power != null && b.power != null) return spec.blastOn ? null : 'Two power blocks of different colours blast from level 3';
      return 'Only the same colour merges';
    }
    if (!spec.blastOn && (a.tier >= 3 || b.tier >= 3)) return 'Already MEGA: past MEGA it blasts from level 3';
    return null;
  }

  /// Drop the block at (x, y) one cell toward [dir]: slide into a gap or merge.
  /// Returns 'slide', 'merge' or the refusal text.
  String drop(int x, int y, int dir) {
    final why = liftRefusal(x, y);
    if (why != null) return why.isEmpty ? 'Nothing there' : why;
    final tx = x + kDX[dir], ty = y + kDY[dir];
    if (tx < 0 || ty < 0 || tx >= n || ty >= n) return 'That’s the edge of the board';
    final t = grid[y][x]!, tg = grid[ty][tx];
    if (tg == null) {
      _push();
      grid[ty][tx] = t;
      grid[y][x] = null;
      moves++;
      fx.add(SlideFx('slide', tx, ty, colour: t.c, cells: [(x, y)]));
      _afterChange();
      return 'slide';
    }
    final r = mergeRefusal(x, y, tx, ty);
    if (r != null) return r;
    _push();
    moves++;
    final res = applyMerge(t, tg, tx, ty, ax: x, ay: y);
    mergeChain = _clock - _mergeAt < 3.5 ? mergeChain + 1 : 1;
    _mergeAt = _clock;
    final what = res.$1, members = res.$2;
    final cells = [(x, y), for (final m in members) (m.$1, m.$2)];
    if (what.endsWith('!')) {
      if (members.isNotEmpty || tg.power != null) {
        fx.add(SlideFx('merge', tx, ty, text: 'MEGA ${kPowerInfo[tg.power ?? t.power]?.name ?? ''}!', colour: tg.c, n: 3, cells: cells));
      }
      fx.add(SlideFx('blast', tx, ty, text: what, colour: tg.c, cells: cells));
    } else {
      final mult = what == 'mega' ? 120 : what == 'super' ? 60 : 25;
      score += mult * mergeChain * (what == 'power' ? 1 : members.length + 1);
      final name = kPowerInfo[tg.power]!.name;
      final text = what == 'mega'
          ? 'MEGA $name!'
          : what == 'super'
              ? 'Super $name!'
              : mergeChain > 1
                  ? '${const ['', '', 'Double', 'Triple', 'Quad', 'Mega', 'Giga'][math.min(mergeChain, 6)]} merge! $name'
                  : 'Merge! $name';
      fx.add(SlideFx('merge', tx, ty, text: text, colour: tg.c, n: tg.tier, cells: cells));
    }
    _afterChange();
    return 'merge';
  }

  // ---- merging ---------------------------------------------------------------
  /// The blocks of b's colour touching b (4-way, through each other), power blocks too.
  List<(int, int, SlideTile)> groupOf(SlideTile b, int bx, int by, {String? skip}) {
    final occ = occupied, out = <(int, int, SlideTile)>[], seen = <String>{k(bx, by), ?skip};
    final q = <(int, int)>[(bx, by)];
    while (q.isNotEmpty) {
      final (x, y) = q.removeAt(0);
      for (var d = 0; d < 4; d++) {
        final nx = x + kDX[d], ny = y + kDY[d], key = k(nx, ny), t = at(nx, ny);
        if (!seen.add(key)) continue;
        if (t == null || t.c != b.c || !t.movable || occ.contains(key) || conn.contains(key)) continue;
        out.add((nx, ny, t));
        q.add((nx, ny));
      }
    }
    return out;
  }

  void makePower(SlideTile b, PowerKind kind, int tier) {
    b.power = kind;
    b.tier = tier; // Q-1d: a block keeps its shape whatever its power (a Bridge is no longer turned into a cross)
  }

  // ===== Q-1e: THE PATH KEEPER =====
  // The owner: merges should leave FEWER blocks, and the game must still always
  // leave a way home. After every merge (and hammer blow) the keeper looks for a
  // way home ([wayHome]): a chain of cells from the burrow to the flag that the
  // blocks left can fill — stuck blocks (ice, honey, under the snake, or in a
  // region with no gap to slide in) where they are, turned if they can turn;
  // loose blocks slid in from their own region (straights for straight steps,
  // corners for turns, tees and crosses for either). If a merge would leave no
  // way home, the game keeps back just enough of the merged blocks (fresh blocks
  // of the same shape in a new colour) for the way to stay open.
  final math.Random _rnd = math.Random(7);

  static bool _fits(SlideTile t, int a, int b, bool canTurn) {
    if (!canTurn) {
      final m = t.edges;
      return m[a] == 1 && m[b] == 1;
    }
    for (var r = 0; r < 4; r++) {
      final m = edgesOf(t.type, r);
      if (m[a] == 1 && m[b] == 1) return true;
    }
    return false;
  }

  /// A way home for the board as it is, or null: the cells from the burrow's
  /// neighbour to the flag's, each with its way in / way out and whether its
  /// block stays put. [budget] bounds the search (attempt counts, never time).
  List<WayCell>? wayHome({int budget = 40000}) {
    final d = findIn(grid, SlideType.den), e = findIn(grid, SlideType.exit);
    if (d == null || e == null) return const [];
    final occ = occupied;
    final d0 = grid[d.$2][d.$1]!.edges.indexOf(1), eo = grid[e.$2][e.$1]!.edges.indexOf(1);
    final gx = e.$1 + kDX[eo], gy = e.$2 + kDY[eo], lastOut = opp(eo);
    String cls(int x, int y) {
      if (x < 0 || y < 0 || x >= n || y >= n) return 'x';
      final t = grid[y][x];
      if (t == null) return 'free';
      if (t.fixed) return 'x';
      if (t.ice > 0 || t.honey || occ.contains(k(x, y))) return 'lock';
      return 'free';
    }

    // loose blocks move only inside their own region of free cells
    final comp = <String, int>{}, info = <List<int>>[]; // [straights, corners, flex, gaps]
    for (var y = 0; y < n; y++) {
      for (var x = 0; x < n; x++) {
        if (cls(x, y) != 'free' || comp.containsKey(k(x, y))) continue;
        final id = info.length, c = [0, 0, 0, 0];
        info.add(c);
        comp[k(x, y)] = id;
        final q = <(int, int)>[(x, y)];
        while (q.isNotEmpty) {
          final (qx, qy) = q.removeAt(0);
          final t = grid[qy][qx];
          c[t == null ? 3 : t.type == SlideType.straight ? 0 : t.type == SlideType.corner ? 1 : 2]++;
          for (var j = 0; j < 4; j++) {
            final nx = qx + kDX[j], ny = qy + kDY[j];
            if (cls(nx, ny) == 'free' && !comp.containsKey(k(nx, ny))) {
              comp[k(nx, ny)] = id;
              q.add((nx, ny));
            }
          }
        }
      }
    }
    var nodes = 0;
    final path = <WayCell>[], seen = <String>{k(d.$1, d.$2)}, need = <int, List<int>>{};
    bool ok() {
      for (final MapEntry(key: id, value: v) in need.entries) {
        final c = info[id];
        if (v[0] > c[0] + c[2] || v[1] > c[1] + c[2] || v[0] + v[1] > c[0] + c[1] + c[2]) return false;
      }
      return true;
    }

    bool step(int x, int y, int entry) {
      if (++nodes > budget) return false;
      final kind = cls(x, y);
      if (kind == 'x' || seen.contains(k(x, y))) return false;
      final id = comp[k(x, y)];
      final stuck = kind == 'lock' || (id != null && info[id][3] == 0);
      seen.add(k(x, y));
      final outs = [for (var o = 0; o < 4; o++) if (o != entry) o]
        ..sort((a, b) => ((x + kDX[a] - gx).abs() + (y + kDY[a] - gy).abs()).compareTo((x + kDX[b] - gx).abs() + (y + kDY[b] - gy).abs()));
      for (final o in outs) {
        final t = grid[y][x], straight = o == opp(entry);
        if (stuck) {
          final canTurn = kind == 'free' || (t != null && t.honey && t.ice == 0 && !occ.contains(k(x, y)));
          if (t == null || !_fits(t, entry, o, canTurn)) continue;
        } else {
          final v = need.putIfAbsent(id!, () => [0, 0]);
          straight ? v[0]++ : v[1]++;
        }
        path.add(WayCell(x, y, entry, o, stuck));
        final done = x == gx && y == gy && o == lastOut;
        if (done ? ok() : step(x + kDX[o], y + kDY[o], opp(o))) {
          seen.remove(k(x, y));
          return true;
        }
        path.removeLast();
        if (!stuck) straight ? need[id]![0]-- : need[id]![1]--;
      }
      seen.remove(k(x, y));
      return false;
    }

    return step(d.$1 + kDX[d0], d.$2 + kDY[d0], opp(d0)) ? List.of(path) : null;
  }

  /// A fresh block of the same shape in a new colour, kept on the board for the way home.
  void _keepBack(int x, int y, SlideTile old, int avoid) {
    final cols = [for (var c = 0; c < pack.length; c++) if (c != avoid) c];
    grid[y][x] = SlideTile(old.type, old.rot, cols.isEmpty ? 0 : cols[_rnd.nextInt(cols.length)])
      ..knobs = List.of(old.knobs)
      ..onTrack = old.onTrack
      ..routeDirs = old.routeDirs;
    fx.add(SlideFx('refill', x, y));
  }

  /// After blocks left the board: if there is no way home, keep back just enough of them.
  int _keepWayHome(List<(int, int, SlideTile)> removed, int avoid) {
    var kept = 0;
    for (var i = 0; i < removed.length && wayHome() == null; i++) {
      final (x, y, t) = removed[i];
      if (grid[y][x] != null) continue;
      _keepBack(x, y, t, avoid);
      kept++;
    }
    if (kept > 0) {
      prog['kept'] = (prog['kept'] ?? 0) + kept;
      fx.add(SlideFx('kept', 0, 0, n: kept, text: 'Kept $kept block${kept > 1 ? 's' : ''} so there is still a way home'));
    }
    return kept;
  }

  /// What a block brings to a merge: a plain block 1, a power block its tier + 1.
  static int mergeValue(SlideTile t) => t.power != null ? t.tier + 1 : 1;

  /// The rule (no drawing): what b becomes and who joined. Returns
  /// ('power' | 'super' | 'mega' | a blast's name ending in '!', members).
  /// [ax], [ay]: where the dropped block came from (it leaves a gap there).
  (String, List<(int, int, SlideTile)>) applyMerge(SlideTile a, SlideTile b, int bx, int by, {int? ax, int? ay}) {
    prog['merges'] = prog['merges']! + 1;
    final skip = ax == null ? null : k(ax, ay!);
    final removed = <(int, int, SlideTile)>[];
    if (ax != null) {
      if (identical(grid[ay!][ax], a)) grid[ay][ax] = null;
      removed.add((ax, ay, a));
    }
    if (a.gem) b.gem = true; // gems ride to the merged block
    if (a.power != null && b.power != null && a.c != b.c) {
      final what = _blast(a, b, bx, by);
      _keepWayHome(removed, b.c);
      return (what, const []);
    }
    // same colour: the whole touching group joins, power blocks too; tiers add up
    final members = groupOf(b, bx, by, skip: skip);
    var units = mergeValue(a) + mergeValue(b);
    var kind = b.power ?? a.power;
    for (final (x, y, t) in members) {
      units += mergeValue(t);
      kind ??= t.power;
      if (t.gem) b.gem = true;
      grid[y][x] = null;
      removed.add((x, y, t));
    }
    kind ??= pack[b.c].kind;
    final tier = math.min(3, units - 1), over = units - 1 > 3 && spec.blastOn;
    makePower(b, kind, tier);
    hitAround(bx, by, 1, diagonal: tier >= 3);
    if (kind == PowerKind.bloom) hitAround(bx, by, tier, diagonal: true);
    _keepWayHome(removed, b.c);
    if (over) return (_kindBlast(kind, b, bx, by), members); // past MEGA: the colour's own super blast
    return (tier >= 3 ? 'mega' : tier == 2 ? 'super' : 'power', members);
  }

  void _forBlockers(void Function(int x, int y) f) {
    for (var y = 0; y < n; y++) {
      for (var x = 0; x < n; x++) {
        final t = at(x, y);
        if (t != null && (t.ice > 0 || t.type == SlideType.crate)) f(x, y);
      }
    }
  }

  /// A kind's own super blast (two of a kind, or a merge past MEGA).
  String _kindBlast(PowerKind kind, SlideTile b, int bx, int by) {
    switch (kind) {
      case PowerKind.sun:
        _forBlockers(hit);
        score += 500;
        return 'Solar flare!';
      case PowerKind.boost:
        for (var i = 0; i < n; i++) {
          for (var o = -1; o <= 1; o++) {
            if (by + o >= 0 && by + o < n) hit(i, by + o);
            if (bx + o >= 0 && bx + o < n) hit(bx + o, i);
          }
        }
        score += 300;
        return 'Thunder!';
      case PowerKind.shield:
        prog['bank'] = prog['bank']! + 3;
        hitAround(bx, by, 1);
        score += 200;
        return 'Fortress! +3 shields';
      case PowerKind.bridge:
        makePower(b, PowerKind.bridge, 3);
        hitAround(bx, by, 1, diagonal: true);
        score += 200;
        return 'Crossroads!';
      case PowerKind.bloom:
        hitAround(bx, by, 2, diagonal: true);
        hitAround(bx, by, 2, diagonal: true);
        score += 300;
        return 'Big bloom!';
      case PowerKind.prism:
        _rainbow(b.c, pack[b.c].kind);
        score += 400;
        return 'Rainbow!';
    }
  }

  /// Two power blocks of different colours: a super blast (b becomes plain, except Crossroads).
  String _blast(SlideTile a, SlideTile b, int bx, int by) {
    final ka = a.power!, kb = b.power!, mega = a.tier >= 3 || b.tier >= 3;
    b.power = null;
    b.tier = 0;
    if (mega) {
      _forBlockers((x, y) {
        while (at(x, y) != null && (at(x, y)!.ice > 0 || at(x, y)!.type == SlideType.crate)) {
          hit(x, y);
        }
      });
      score += 1000;
      return 'Mega blast!';
    }
    if (ka == kb) return _kindBlast(ka, b, bx, by);
    if (ka == PowerKind.prism || kb == PowerKind.prism) {
      final other = ka == PowerKind.prism ? b : a;
      _rainbow(other.c, ka == PowerKind.prism ? kb : ka);
      score += 400;
      return 'Rainbow!';
    }
    for (var i = 0; i < n; i++) {
      if (i != bx) hit(i, by);
      if (i != by) hit(bx, i);
    }
    score += 200;
    return 'Firework!';
  }

  /// Every plain loose block of colour [c] becomes a power block of [kind].
  void _rainbow(int c, PowerKind kind) {
    final occ = occupied;
    for (var y = 0; y < n; y++) {
      for (var x = 0; x < n; x++) {
        final t = at(x, y);
        if (t == null || t.fixed || t.power != null || t.c != c || occ.contains(k(x, y)) || conn.contains(k(x, y))) continue;
        makePower(t, kind == PowerKind.bridge ? PowerKind.sun : kind, 1);
        fx.add(SlideFx('rainbow', x, y, colour: c, n: x + y));
      }
    }
  }

  void hitAround(int x, int y, int radius, {bool diagonal = false}) {
    for (var yy = y - radius; yy <= y + radius; yy++) {
      for (var xx = x - radius; xx <= x + radius; xx++) {
        if (xx == x && yy == y) continue;
        if (!diagonal && (xx - x).abs() + (yy - y).abs() > radius) continue;
        hit(xx, yy);
      }
    }
  }

  void hit(int x, int y) {
    final t = at(x, y);
    if (t == null) return;
    if (t.ice > 0) {
      t.ice--;
      fx.add(SlideFx('ice', x, y, n: t.ice));
      if (t.ice == 0) prog['ice'] = prog['ice']! + 1;
    } else if (t.type == SlideType.crate) {
      t.layers--;
      fx.add(SlideFx('crate', x, y, n: math.max(0, t.layers)));
      if (t.layers <= 0) {
        grid[y][x] = null;
        prog['crates'] = prog['crates']! + 1;
      }
    }
  }

  // ---- boosters ------------------------------------------------------------
  String? useHammer(int x, int y) {
    final t = at(x, y);
    if ((boosters['hammer'] ?? 0) <= 0) return 'No hammers left';
    if (t == null || t.isHole || t.type == SlideType.den || t.type == SlideType.exit) return 'Pick a block, an ice block or a crate';
    if (occupied.contains(k(x, y))) return 'The snake is on that block';
    _push();
    boosters['hammer'] = boosters['hammer']! - 1;
    if (t.type == SlideType.crate) {
      grid[y][x] = null;
      prog['crates'] = prog['crates']! + 1;
    } else if (t.ice > 0) {
      t.ice = 0;
      prog['ice'] = prog['ice']! + 1;
    } else {
      grid[y][x] = null;
      _keepWayHome([(x, y, t)], t.c); // never the last way home
    }
    fx.add(SlideFx('hammer', x, y, colour: t.fixed ? -1 : t.c));
    _afterChange();
    return null;
  }

  String? useSwap(int ax, int ay, int bx, int by) {
    final a = at(ax, ay), b = at(bx, by);
    if ((boosters['swap'] ?? 0) <= 0) return 'No swaps left';
    if (a == null || b == null || !a.movable || !b.movable || occupied.contains(k(ax, ay)) || occupied.contains(k(bx, by))) return 'Pick two loose blocks';
    if (ax == bx && ay == by) return 'Pick another block';
    _push();
    grid[ay][ax] = b;
    grid[by][bx] = a;
    boosters['swap'] = boosters['swap']! - 1;
    fx.add(SlideFx('swap', bx, by, cells: [(ax, ay)]));
    _afterChange();
    return null;
  }

  String? useWand(int x, int y) {
    final t = at(x, y);
    if ((boosters['wand'] ?? 0) <= 0) return 'No wands left';
    if (t == null || t.fixed || t.power != null || occupied.contains(k(x, y))) return 'Pick a plain block';
    _push();
    boosters['wand'] = boosters['wand']! - 1;
    makePower(t, pack[t.c].kind, 1);
    fx.add(SlideFx('wand', x, y, colour: t.c, text: '${kPowerInfo[t.power]!.name}!'));
    _afterChange();
    return null;
  }

  bool undo() {
    if (!canUndo) return false;
    _restore(_history.removeLast());
    fx.add(SlideFx('undo', 0, 0));
    return true;
  }

  // ---- the snake -------------------------------------------------------------
  void go() {
    if (snake != null) return;
    _goSnap = _Snap(cloneGrid(grid), moves, score, Map.of(prog));
    final (dx, dy) = findIn(grid, SlideType.den)!;
    final den = grid[dy][dx]!;
    snake = SlideSnake([SlideSeg(dx, dy, -1, den.edges.indexOf(1))], {k(dx, dy): 1})..shield = prog['bank']!;
    fx.add(SlideFx('go', dx, dy));
  }

  /// Back to the board as it was before the run.
  void rewind() {
    final s = _goSnap;
    snake = null;
    stars = null;
    missed = [];
    if (s != null) _restore(s);
    _goSnap = null;
  }

  bool canEnter(SlideSnake s, int x, int y) {
    final t = at(x, y), v = s.visits[k(x, y)] ?? 0;
    return t != null && (v == 0 || (t.power == PowerKind.bridge && v < (t.tier >= 2 ? 3 : 2)));
  }

  /// Can the flag still be reached through joined pieces from (x, y)?
  bool leadsOut(SlideSnake s, int x, int y) {
    final (ex, ey) = findIn(grid, SlideType.exit)!;
    final seen = <String>{k(x, y)}, q = <(int, int)>[(x, y)];
    while (q.isNotEmpty) {
      final (qx, qy) = q.removeAt(0);
      if (qx == ex && qy == ey) return true;
      for (var d = 0; d < 4; d++) {
        if (!linked(qx, qy, d)) continue;
        final nx = qx + kDX[d], ny = qy + kDY[d];
        if (seen.contains(k(nx, ny)) || !canEnter(s, nx, ny)) continue;
        seen.add(k(nx, ny));
        q.add((nx, ny));
      }
    }
    return false;
  }

  int chooseExit(SlideSnake s, int x, int y, int entry) {
    final t = at(x, y);
    if (t == null || t.type == SlideType.exit) return -1;
    final m = t.edges;
    final (ex, ey) = findIn(grid, SlideType.exit)!;
    var best = -1, bs = 1 << 30;
    for (var d = 0; d < 4; d++) {
      if (m[d] == 0 || d == entry) continue;
      final nx = x + kDX[d], ny = y + kDY[d];
      if (nx < 0 || ny < 0 || nx >= n || ny >= n || !canEnter(s, nx, ny)) continue;
      final sc = (linked(x, y, d) ? (leadsOut(s, nx, ny) ? 0 : 50) : 100) + (nx - ex).abs() + (ny - ey).abs();
      if (sc < bs) {
        bs = sc;
        best = d;
      }
    }
    return best;
  }

  /// A point on segment [seg] at [u] (0..1), in cell units.
  static (double, double) pointOn(SlideSeg seg, double u) {
    final c = (seg.x + .5, seg.y + .5);
    (double, double) mid(int d) => (c.$1 + kDX[d] * .5, c.$2 + kDY[d] * .5);
    if (seg.entry < 0 && seg.exit < 0) return c;
    if (seg.entry < 0) {
      final b = mid(seg.exit);
      return (c.$1 + (b.$1 - c.$1) * u, c.$2 + (b.$2 - c.$2) * u);
    }
    final a = mid(seg.entry);
    if (seg.exit < 0) return (a.$1 + (c.$1 - a.$1) * u, a.$2 + (c.$2 - a.$2) * u);
    final b = mid(seg.exit);
    if (seg.entry == opp(seg.exit)) return (a.$1 + (b.$1 - a.$1) * u, a.$2 + (b.$2 - a.$2) * u);
    final v = 1 - u;
    return (v * v * a.$1 + 2 * v * u * c.$1 + u * u * b.$1, v * v * a.$2 + 2 * v * u * c.$2 + u * u * b.$2);
  }

  double get graceLeft {
    final s = snake;
    if (s == null) return 0;
    return kSlideGrace + (s.shield > 0 ? 3 : 0);
  }

  /// Advance the game [dt] seconds (the snake, when it is out).
  void step(double dt) {
    _clock += dt;
    final s = snake;
    if (s == null || s.done || s.failed) return;
    final seg = s.route.last, half = seg.entry < 0 || seg.exit < 0;
    if (s.t < 1) s.t = math.min(1, s.t + dt * kSlideSpeed * (s.boost > 0 ? 2.2 : 1) / (half ? .5 : 1));
    final hp = pointOn(seg, s.t);
    if (s.trail.isEmpty || (hp.$1 - s.trail.last.$1).abs() + (hp.$2 - s.trail.last.$2).abs() > .005) {
      s.trail.add(hp);
      if (s.trail.length > 600) s.trail.removeAt(0);
    }
    if (s.t < 1) return;
    final here = at(seg.x, seg.y);
    if (here != null && here.type == SlideType.exit) {
      s.done = true;
      _finish();
      return;
    }
    // waiting: a joined side may open (a junction re-chooses)
    if (seg.entry >= 0 && (seg.exit < 0 || !linked(seg.x, seg.y, seg.exit))) {
      final alt = chooseExit(s, seg.x, seg.y, seg.entry);
      if (alt >= 0 && linked(seg.x, seg.y, alt)) seg.exit = alt;
    }
    if (seg.exit >= 0) {
      final nx = seg.x + kDX[seg.exit], ny = seg.y + kDY[seg.exit];
      if (linked(seg.x, seg.y, seg.exit) && canEnter(s, nx, ny)) {
        final entry = opp(seg.exit), key = k(nx, ny);
        s.visits[key] = (s.visits[key] ?? 0) + 1;
        final snug = here!.worldKnobs()[seg.exit] * at(nx, ny)!.worldKnobs()[entry] == -1;
        s.route.add(SlideSeg(nx, ny, entry, chooseExit(s, nx, ny, entry)));
        if (s.shield > 0 && s.wait > kSlideGrace) {
          s.shield--;
          fx.add(SlideFx('saved', nx, ny, text: 'Shield saved you!'));
        }
        s.t = 0;
        s.wait = 0;
        if (s.boost > 0) s.boost--;
        _enter(nx, ny, snug, seg);
        return;
      }
    }
    s.wait += dt;
    if (s.wait > graceLeft) {
      s.failed = true;
      fx.add(SlideFx('fail', seg.x, seg.y));
    }
  }

  void _enter(int x, int y, bool snug, SlideSeg from) {
    final s = snake!, t = at(x, y)!;
    hitAround(x, y, 1);
    if (snug && t.type != SlideType.exit && at(from.x, from.y)!.type != SlideType.den) {
      prog['snug'] = prog['snug']! + 1;
      score += 30;
      fx.add(SlideFx('snug', x, y, cells: [(from.x, from.y)]));
    }
    if (t.type == SlideType.exit) return;
    s.n++;
    final prism = t.power == PowerKind.prism;
    s.chain = (prism || s.prismLast || t.c == s.lastC) ? s.chain + (prism ? t.tier : 1) : 1;
    if (!prism) s.lastC = t.c;
    s.prismLast = prism;
    prog['chain'] = math.max(prog['chain']!, s.chain);
    score += 10 * math.min(8, s.chain).toInt() * (s.boost > 0 ? 2 : 1);
    fx.add(SlideFx('tile', x, y, colour: t.c, n: s.n - 1));
    if (s.chain >= 2) fx.add(SlideFx('chain', x, y, colour: t.c, n: math.min(8, s.chain), text: 'Chain ×${math.min(8, s.chain)}'));
    if (t.gem) {
      t.gem = false;
      prog['gems'] = prog['gems']! + 1;
      score += 50;
      fx.add(SlideFx('gem', x, y));
    }
    switch (t.power) {
      case PowerKind.sun:
        final pts = const [0, 150, 450, 900][t.tier];
        score += pts;
        fx.add(SlideFx('power', x, y, colour: t.c, text: '${kTierName[t.tier]}Sun! +$pts', n: t.tier));
      case PowerKind.boost:
        s.boost = 3 * t.tier;
        fx.add(SlideFx('power', x, y, colour: t.c, text: '${kTierName[t.tier]}Boost!', n: t.tier));
      case PowerKind.shield:
        s.shield += t.tier;
        fx.add(SlideFx('power', x, y, colour: t.c, text: 'Shield up!', n: t.tier));
      case PowerKind.bloom:
        hitAround(x, y, t.tier, diagonal: true);
        fx.add(SlideFx('power', x, y, colour: t.c, text: '${kTierName[t.tier]}Bloom!', n: t.tier));
      default:
    }
    if (t.power != null && t.power != PowerKind.bridge && t.power != PowerKind.prism) {
      t.power = null;
      t.tier = 0;
    }
  }

  bool goalMet(SlideGoal g) => g.type == 'escape' ? (snake?.done ?? false) : (prog[g.type] ?? 0) >= g.need;
  int progressOf(SlideGoal g) => g.type == 'escape' ? (goalMet(g) ? 1 : 0) : math.min(g.need, prog[g.type] ?? 0);

  void _finish() {
    // Q-1e: reaching the flag always finishes the level; missed goals cap it at one star
    missed = level.goals.where((g) => !goalMet(g)).toList();
    score += 200 + math.max(0, level.par - moves) * 25;
    stars = missed.isNotEmpty
        ? 1
        : moves <= level.par
        ? 3
        : moves <= level.par + math.max(3, (level.par * .5).ceil())
            ? 2
            : 1;
    fx.add(SlideFx('win', 0, 0, n: stars!));
  }

  /// Test helper: from the SOLVED board, make the merges the level asks for
  /// and run the snake to the end. Returns the goals missed (empty = cleared),
  /// or ['trapped'].
  /// [mergeAll]: then make every merge there is (again and again) before the run.
  static List<String> solveCheck(SlideLevel lv, {bool scrambled = false, bool mergeAll = false}) {
    final p = SlidePlay(lv)..grid = cloneGrid(scrambled ? lv.grid : lv.solved);
    p.conn = connectedIn(p.grid);
    final where = <int, (int, int)>{};
    for (var y = 0; y < lv.n; y++) {
      for (var x = 0; x < lv.n; x++) {
        final t = p.grid[y][x];
        if (t != null) where[t.id] = (x, y);
      }
    }
    final done = <int>{};
    for (final MapEntry(key: id, value: (x, y)) in where.entries) {
      final a = p.grid[y][x];
      if (a == null || a.pairs == null || done.contains(id)) continue;
      final pb = where[a.pairs];
      if (pb == null) continue;
      final b = p.grid[pb.$2][pb.$1];
      if (b == null || b.id != a.pairs) continue;
      p.applyMerge(a, b, pb.$1, pb.$2, ax: x, ay: y);
      p.conn = connectedIn(p.grid);
      done
        ..add(id)
        ..add(a.pairs!);
    }
    if (mergeAll) {
      // merge everything on the board as the player gets it, then lay the
      // keeper's way home (the slides and turns a player would make) and run
      p.grid = cloneGrid(lv.grid);
      p.conn = connectedIn(p.grid);
      p.mergeEverything();
      final way = p.wayHome();
      if (way == null) return ['no way home'];
      p.buildWay(way);
      p.conn = connectedIn(p.grid);
    }
    p.go();
    for (var i = 0; i < 60 * 300 && !p.snake!.done && !p.snake!.failed; i++) {
      p.step(1 / 60);
    }
    if (!p.snake!.done) return ['trapped'];
    if (mergeAll) return const []; // (goals may be missed after merging everything; the flag still finishes the level)
    return [for (final g in lv.goals.where((g) => !p.goalMet(g))) '${g.type} ${p.prog[g.type]}/${g.need}'];
  }

  /// Test helper: lay a way home — loose blocks slid into its cells (exact shapes
  /// first, then tees / crosses), every block on it turned to fit.
  void buildWay(List<WayCell> way) {
    bool isFree(int x, int y) {
      final t = grid[y][x];
      return t == null || (!t.fixed && t.ice == 0 && !t.honey);
    }

    final comp = <String, int>{};
    var nid = 0;
    for (var y = 0; y < n; y++) {
      for (var x = 0; x < n; x++) {
        if (!isFree(x, y) || comp.containsKey(k(x, y))) continue;
        final q = <(int, int)>[(x, y)];
        comp[k(x, y)] = nid;
        while (q.isNotEmpty) {
          final (qx, qy) = q.removeAt(0);
          for (var j = 0; j < 4; j++) {
            final nx = qx + kDX[j], ny = qy + kDY[j];
            if (nx >= 0 && ny >= 0 && nx < n && ny < n && isFree(nx, ny) && !comp.containsKey(k(nx, ny))) {
              comp[k(nx, ny)] = nid;
              q.add((nx, ny));
            }
          }
        }
        nid++;
      }
    }
    final gaps = <int>{
      for (var y = 0; y < n; y++)
        for (var x = 0; x < n; x++)
          if (isFree(x, y) && grid[y][x] == null) comp[k(x, y)]!
    };
    final pools = <int, List<SlideTile>>{}, cells = <int, List<(int, int)>>{};
    for (var y = 0; y < n; y++) {
      for (var x = 0; x < n; x++) {
        final id = comp[k(x, y)];
        if (id == null || !gaps.contains(id)) continue;
        cells.putIfAbsent(id, () => []).add((x, y));
        final t = grid[y][x];
        if (t != null) pools.putIfAbsent(id, () => []).add(t);
        grid[y][x] = null;
      }
    }
    bool turnTo(SlideTile t, int a, int b) {
      for (var r = 0; r < 4; r++) {
        final m = edgesOf(t.type, r);
        if (m[a] == 1 && m[b] == 1) {
          t.rot = r;
          t.rv = r.toDouble();
          return true;
        }
      }
      return false;
    }

    for (final c in way.where((c) => c.stuck)) {
      final t = grid[c.y][c.x];
      if (t != null && t.ice == 0) turnTo(t, c.entry, c.out);
    }
    final used = <String>{};
    for (final exact in [true, false]) {
      for (final c in way) {
        if (c.stuck || used.contains(k(c.x, c.y))) continue;
        final pool = pools[comp[k(c.x, c.y)]] ?? [];
        final straight = c.out == opp(c.entry);
        final i = pool.indexWhere((t) => exact
            ? t.type == (straight ? SlideType.straight : SlideType.corner)
            : (t.type == SlideType.tee || t.type == SlideType.cross));
        if (i < 0) continue;
        final t = pool.removeAt(i);
        turnTo(t, c.entry, c.out);
        grid[c.y][c.x] = t;
        used.add(k(c.x, c.y));
      }
    }
    for (final MapEntry(key: id, value: list) in cells.entries) {
      final pool = pools[id] ?? [];
      for (final (x, y) in list) {
        if (grid[y][x] == null && pool.isNotEmpty && !used.contains(k(x, y))) grid[y][x] = pool.removeAt(0);
      }
    }
  }

  /// Test helper: make every legal merge on the board, again and again (≤ [limit]).
  int mergeEverything({int limit = 80}) {
    var made = 0;
    for (; made < limit; made++) {
      (int, int, int, int)? found;
      for (var y = 0; y < n && found == null; y++) {
        for (var x = 0; x < n && found == null; x++) {
          for (var d = 0; d < 4 && found == null; d++) {
            final a = at(x, y), nx = x + kDX[d], ny = y + kDY[d];
            if (a != null && at(nx, ny) != null && a.movable && mergeRefusal(x, y, nx, ny) == null) found = (x, y, nx, ny);
          }
        }
      }
      if (found == null) break;
      final (x, y, nx, ny) = found;
      applyMerge(at(x, y)!, at(nx, ny)!, nx, ny, ax: x, ay: y);
      conn = connectedIn(grid);
    }
    fx.clear();
    return made;
  }
}
