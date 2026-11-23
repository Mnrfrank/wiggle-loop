// ===== F-3: SEEDED BACKWARDS LEVEL GENERATOR =====
// Line-for-line port of index.html's tryGenerate / getLevel (plan §7):
// author a valid route first (self-avoiding walk, or two walks joined by a
// wormhole), add 2-3 shortcut chords whose skipped segments carry the stars,
// overlay keys/gates, one-ways, pre-locks and rest pads on the mandatory route,
// decompose to typed tiles, fill rocks + decoys, then scramble with a validator.
// Every random draw happens in the same order as the web build, so all 500
// levels are identical (verified by test/level_generator_test.dart). Search
// budgets are attempt COUNTS, never time.
import 'dart:math' as math;

import '../board/edges.dart';
import '../board/level_def.dart';
import '../board/board_state.dart';
import '../board/routes.dart' show starChoices, applyRoute;
import '../board/snake.dart';
import '../meta/zen.dart';
import '../meta/daily.dart';
import '../meta/events.dart';
import 'campaign_order.dart';
import 'endless.dart';
import 'chapters.dart';
import 'rng.dart';

typedef Rnd = double Function();
typedef XY = (int, int);

const double kPicturePad = 0.9; // painting spans 90% of the board (also the ghost overlay)

int _dirBetween(XY a, XY b) {
  if (b.$1 - a.$1 == 1) return 1;
  if (b.$1 - a.$1 == -1) return 3;
  if (b.$2 - a.$2 == 1) return 2;
  return 0;
}

String _sig(TileType t, int rot) => edgesOf(t, rot).join();

({TileType type, int rot})? _typeFromEdges(Set<int> dirs) {
  final want = [0, 0, 0, 0];
  for (final d in dirs) {
    want[d] = 1;
  }
  final sig = want.join();
  for (final type in const [TileType.corner, TileType.straight, TileType.tee, TileType.cross]) {
    for (var rot = 0; rot < 4; rot++) {
      if (_sig(type, rot) == sig) return (type: type, rot: rot);
    }
  }
  return null;
}

/// Minimum taps to restore a tile's solved edge set (straights repeat every 2).
int rotDistance(TileType type, int from, int to) {
  var best = 4;
  for (var m = 0; m < 4; m++) {
    if (_sig(type, (from + m) % 4) == _sig(type, to % 4)) best = math.min(best, math.min(m, 4 - m));
  }
  return best;
}

/// Randomised self-avoiding DFS walk from [from] to [to]; [prefer] cells are
/// explored first (finales hug the painting) but every direction is still tried.
List<XY>? findWalk(int g, XY from, XY to, int minLen, Set<int> blocked, Rnd rnd, Set<int>? prefer) {
  int k(int x, int y) => y * 64 + x;
  final seen = <int>{k(from.$1, from.$2)};
  final path = <XY>[from];
  var expansions = 0;
  bool dfs(XY cell) {
    if (++expansions > 4000) return false;
    if (cell.$1 == to.$1 && cell.$2 == to.$2) return path.length >= minLen;
    var dirs = shuffled(rnd, const [0, 1, 2, 3]);
    if (prefer != null) {
      int inP(int d) => prefer.contains(k(cell.$1 + Dir.dx[d], cell.$2 + Dir.dy[d])) ? 0 : 1;
      dirs = stableSorted(dirs, (a, b) => inP(a) - inP(b));
    }
    for (final d in dirs) {
      final nx = cell.$1 + Dir.dx[d], ny = cell.$2 + Dir.dy[d];
      final key = k(nx, ny);
      if (nx < 0 || ny < 0 || nx >= g || ny >= g || seen.contains(key) || blocked.contains(key)) continue;
      seen.add(key);
      path.add((nx, ny));
      if (dfs((nx, ny))) return true;
      seen.remove(key);
      path.removeLast();
    }
    return false;
  }

  return dfs(from) ? path : null;
}

// ---- mutable cells while assembling a level ---------------------------------
class _C {
  _C(this.t, {this.s = 0, this.r, this.f = false, this.portal = 0, this.v = 0});
  TileType t;
  int s;
  int? r;
  bool f;
  bool star = false, rest = false;
  int keyId = 0, gateId = 0, portal, v;
  int? ow;

  CellDef freeze() => CellDef(
        type: t, scramble: s, solvedRot: r, fixed: f, star: star, keyId: keyId, gateId: gateId,
        oneWayDir: ow, portalId: portal, variant: v, rest: rest);
}

class _Def {
  _Def(this.g, this.den, this.exit, this.rows);
  final int g;
  final XY den, exit;
  final List<List<_C>> rows;
}

bool _reachesExit(_Def def, bool useStart) {
  final g = def.g;
  int turns(_C c) => useStart ? c.s : (c.r ?? c.s);
  final portals = <XY>[];
  for (var y = 0; y < g; y++) {
    for (var x = 0; x < g; x++) {
      if (def.rows[y][x].portal != 0) portals.add((x, y));
    }
  }
  final seen = <int>{def.den.$2 * 64 + def.den.$1};
  final q = <XY>[def.den];
  while (q.isNotEmpty) {
    final (x, y) = q.removeLast();
    final c = def.rows[y][x];
    final e = edgesOf(c.t, turns(c));
    for (var d = 0; d < 4; d++) {
      if (e[d] == 0) continue;
      final nx = x + Dir.dx[d], ny = y + Dir.dy[d], key = ny * 64 + nx;
      if (nx < 0 || ny < 0 || nx >= g || ny >= g || seen.contains(key)) continue;
      final nb = def.rows[ny][nx];
      if (edgesOf(nb.t, turns(nb))[Dir.opposite(d)] == 1) {
        seen.add(key);
        q.add((nx, ny));
      }
    }
    if (portals.contains((x, y))) {
      for (final tw in portals) {
        if (tw != (x, y)) {
          if (seen.add(tw.$2 * 64 + tw.$1)) q.add(tw);
          break;
        }
      }
    }
  }
  return seen.contains(def.exit.$2 * 64 + def.exit.$1);
}

bool _denConnected(_Def def) {
  final g = def.g;
  final den = def.rows[def.den.$2][def.den.$1];
  final e = edgesOf(den.t, den.s);
  for (var d = 0; d < 4; d++) {
    if (e[d] == 0) continue;
    final nx = def.den.$1 + Dir.dx[d], ny = def.den.$2 + Dir.dy[d];
    if (nx >= 0 && ny >= 0 && nx < g && ny < g) {
      final nb = def.rows[ny][nx];
      if (edgesOf(nb.t, nb.s)[Dir.opposite(d)] == 1) return true;
    }
  }
  return false;
}

// ---- one generation attempt ------------------------------------------------
LevelDef? tryGenerate(int chapter, int li, Rnd rnd, int relax, Set<int>? pic, int index, {int? grid, ChapterSpec? spec}) {
  // H-1: an endless chapter passes its own blend of rules
  spec ??= kChapters[chapter];
  final g = grid ?? spec.grid; // E-3: small-board variants pass their own size
  int key(XY c) => c.$2 * 64 + c.$1;

  // 1. exit on the border, den far away (finales put both on the painting)
  final border = <(int, int, int)>[];
  for (var i = 0; i < g; i++) {
    border
      ..add((i, 0, 0))
      ..add((g - 1, i, 1))
      ..add((i, g - 1, 2))
      ..add((0, i, 3));
  }
  var exPick = border[randInt(rnd, border.length)];
  final picCells = pic?.map((k) => (k % 64, k ~/ 64)).toList();
  if (picCells != null) {
    int distTo((int, int, int) b) =>
        picCells.map((c) => (c.$1 - b.$1).abs() + (c.$2 - b.$2).abs()).reduce(math.min);
    final best = border.map(distTo).reduce(math.min);
    final near = border.where((b) => distTo(b) == best).toList();
    exPick = near[randInt(rnd, near.length)];
  }
  final (ex, ey, outDir) = exPick;
  XY? den;
  for (var i = 0; i < 30 && den == null; i++) {
    final XY c = picCells != null ? picCells[randInt(rnd, picCells.length)] : (randInt(rnd, g), randInt(rnd, g));
    if ((c.$1 - ex).abs() + (c.$2 - ey).abs() >= g - 1) den = c;
  }
  if (den == null) return null;

  // 2. main path (portal chapters: two walks joined by a wormhole)
  final cap = g >= 7 ? 0.18 : 0.22;
  final relaxF = relax >= 3 ? 0.6 : relax == 2 ? 0.7 : relax == 1 ? 0.8 : 1.0;
  final minLen = math.max(2 * g - 2, jsRound(g * g * (0.32 + cap * li / (kLevelsPerChapter - 1)) * relaxF));
  List<XY>? path;
  var pb = -1;
  if (spec.portals) {
    for (var t = 0; t < 12 && path == null; t++) {
      final XY p1 = (randInt(rnd, g), randInt(rnd, g));
      final XY p2 = (randInt(rnd, g), randInt(rnd, g));
      if ((p1.$1 - p2.$1).abs() + (p1.$2 - p2.$2).abs() < g - 1) continue;
      if ((p1.$1 == ex && p1.$2 == ey) || (p2.$1 == ex && p2.$2 == ey)) continue;
      if ((p1.$1 == den.$1 && p1.$2 == den.$2) || (p2.$1 == den.$1 && p2.$2 == den.$2)) continue;
      final half = math.max(g - 1, jsRound(minLen / 2));
      final w1 = findWalk(g, den, p1, half, {ey * 64 + ex, key(p2)}, rnd, pic);
      if (w1 == null) continue;
      final w2 = findWalk(g, p2, (ex, ey), half, w1.map(key).toSet(), rnd, pic);
      if (w2 == null) continue;
      path = [...w1, ...w2];
      pb = w1.length - 1;
    }
    if (path == null) return null;
  } else {
    path = findWalk(g, den, (ex, ey), minLen, const {}, rnd, pic);
    if (path == null) return null;
  }
  final route = path;

  // 3. edge map from consecutive path cells (no edge across the wormhole)
  final edges = <int, Set<int>>{}; // map/set literals are insertion-ordered, like JS Map/Set
  for (final c in route) {
    edges[key(c)] = <int>{};
  }
  for (var i = 1; i < route.length; i++) {
    if (i - 1 == pb) continue;
    final d = _dirBetween(route[i - 1], route[i]);
    edges[key(route[i - 1])]!.add(d);
    edges[key(route[i])]!.add((d + 2) % 4);
  }

  // 4. shortcut chords: the skipped segments are the star detours
  final taken = <int>{};
  final detours = <Detour>[];
  if (spec.detours) {
    final wanted = (g >= 6 && li >= (kLevelsPerChapter * 0.6).floor()) ? 3 : 2;
    final idxOf = <int, int>{};
    for (var i = 0; i < route.length; i++) {
      idxOf[key(route[i])] = i;
    }
    var cands = <(int, int)>[];
    for (var i = 1; i < route.length - 1; i++) {
      for (final d in const [1, 2]) {
        final j = idxOf[(route[i].$2 + Dir.dy[d]) * 64 + route[i].$1 + Dir.dx[d]];
        if (j == null || j <= i) continue;
        if (j - i < 3 || j - i > 7 || j >= route.length - 1) continue;
        cands.add((i, j));
      }
    }
    cands = shuffled(rnd, cands);
    if (spec.keys > 0 || spec.oneways > 0) cands = stableSorted(cands, (a, b) => (a.$2 - a.$1) - (b.$2 - b.$1));
    bool extraOk(int ti, int otherI) {
      final cell = route[ti];
      final chordD = _dirBetween(cell, route[otherI]);
      final prevD = _dirBetween(cell, route[ti - 1]);
      final nextD = _dirBetween(cell, route[ti + 1]);
      final extra = 6 - prevD - nextD - chordD;
      final nx = cell.$1 + Dir.dx[extra], ny = cell.$2 + Dir.dy[extra];
      if (nx < 0 || ny < 0 || nx >= g || ny >= g) return true;
      final nb = edges[ny * 64 + nx];
      if (nb == null) return true;
      return !nb.contains((extra + 2) % 4);
    }

    final teeCells = <XY>[];
    bool nearTee(XY c) => teeCells.any((tc) => (tc.$1 - c.$1).abs() + (tc.$2 - c.$2).abs() == 1);
    for (final (i, j) in cands) {
      if (detours.length >= wanted) break;
      if (detours.any((dt) => i <= dt.ri && dt.bi <= j)) continue;
      if (pb >= 0 && i <= pb + 1 && j > pb) continue;
      if (edges[key(route[i])]!.length != 2 || edges[key(route[j])]!.length != 2) continue;
      if (!extraOk(i, j) || !extraOk(j, i)) continue;
      if (nearTee(route[i]) || nearTee(route[j])) continue;
      final d = _dirBetween(route[i], route[j]);
      edges[key(route[i])]!.add(d);
      edges[key(route[j])]!.add((d + 2) % 4);
      detours.add(Detour(i, j, [for (final c in route.sublist(i + 1, j)) Cell(c.$1, c.$2)]));
      teeCells
        ..add(route[i])
        ..add(route[j]);
    }
    if (detours.length < 2) return null;
  }

  // 5. keys/gates + one-ways on the MANDATORY route only
  final bypassable = <int>{};
  for (final dt in detours) {
    for (var m = dt.bi + 1; m < dt.ri; m++) {
      bypassable.add(m);
    }
  }
  final eligible = <int>[];
  for (var i = 1; i < route.length - 1; i++) {
    if (!bypassable.contains(i) && edges[key(route[i])]!.length == 2) eligible.add(i);
  }
  final keyPairs = <(int, XY, XY)>[];
  if (spec.keys > 0) {
    final picks = shuffled(rnd, eligible).take(spec.keys * 2).toList()..sort();
    if (picks.length < spec.keys * 2) return null;
    for (var k = 0; k < spec.keys; k++) {
      final ki = picks[k * 2], gi = picks[k * 2 + 1];
      keyPairs.add((k + 1, route[ki], route[gi]));
      taken
        ..add(ki)
        ..add(gi);
    }
  }
  final onewayCells = <(XY, int)>[];
  if (spec.oneways > 0) {
    final straights = eligible.where((i) {
      if (taken.contains(i)) return false;
      final e = edges[key(route[i])]!.toList();
      return (e[0] + 2) % 4 == e[1] || (e[1] + 2) % 4 == e[0];
    }).toList();
    for (final i in shuffled(rnd, straights).take(spec.oneways)) {
      onewayCells.add((route[i], _dirBetween(route[i - 1], route[i])));
      taken.add(i);
    }
    if (onewayCells.length < (relax != 0 ? 1 : spec.oneways)) return null;
  }

  // 5b. pre-locks and rest pads may sit anywhere on the route
  final eligible2 = <int>[];
  for (var i = 1; i < route.length - 1; i++) {
    if (!taken.contains(i) && edges[key(route[i])]!.length == 2) eligible2.add(i);
  }
  final prelockCells = <XY>[];
  if (spec.prelock > 0) {
    for (final i in shuffled(rnd, eligible2).take(spec.prelock)) {
      prelockCells.add(route[i]);
      taken.add(i);
    }
  }
  final restCells = <XY>[];
  if (route.length >= 13) {
    final targets = route.length >= 26
        ? const [0.3, 0.55, 0.8]
        : route.length >= 18
            ? const [0.4, 0.7]
            : const [0.55];
    for (final frac in targets) {
      final goal = jsRound(route.length * frac);
      final free = stableSorted(eligible2.where((i) => !taken.contains(i)).toList(),
          (a, b) => (a - goal).abs() - (b - goal).abs());
      if (free.isNotEmpty) {
        restCells.add(route[free.first]);
        taken.add(free.first);
      }
    }
  }

  // 6. exactly 3 stars: on the path in chapter 1, else split across detours
  final starCells = <XY>[];
  if (spec.starsOnPath) {
    final idx = [for (var j = 1; j < route.length - 1; j++) j];
    for (final i in shuffled(rnd, idx).take(3)) {
      starCells.add(route[i]);
    }
  } else {
    final order = stableSorted(detours, (a, b) => b.cells.length - a.cells.length);
    final split = detours.length >= 3 ? const [1, 1, 1] : const [2, 1];
    for (var k = 0; k < split.length; k++) {
      final free = <XY>[];
      for (var m = order[k].bi + 1; m < order[k].ri; m++) {
        if (!taken.contains(m)) free.add(route[m]);
      }
      if (free.length < split[k]) return null;
      order[k].stars = split[k];
      starCells.addAll(shuffled(rnd, free).take(split[k]));
    }
  }
  if (starCells.length != 3) return null;

  // 7. assemble rows: typed route tiles, rocks + decoys elsewhere
  final portalA = pb >= 0 ? key(route[pb]) : null;
  final portalB = pb >= 0 ? key(route[pb + 1]) : null;
  final rows = <List<_C?>>[];
  for (var y = 0; y < g; y++) {
    final row = <_C?>[];
    for (var x = 0; x < g; x++) {
      final k = y * 64 + x;
      if (x == den.$1 && y == den.$2) {
        row.add(_C(TileType.den, f: true, s: (_dirBetween(den, route[1]) - 1 + 4) % 4));
      } else if (x == ex && y == ey) {
        row.add(_C(TileType.exit, f: true, s: (((outDir + 2) % 4) - 3 + 4) % 4));
      } else if (k == portalA || k == portalB) {
        final dir = edges[k]!.first;
        row.add(_C(TileType.portal, f: true, s: (dir - 1 + 4) % 4, portal: 1));
      } else if (edges.containsKey(k)) {
        final tf = _typeFromEdges(edges[k]!);
        if (tf == null) return null;
        row.add(_C(tf.type, r: tf.rot, s: tf.rot));
      } else {
        row.add(null);
      }
    }
    rows.add(row);
  }
  final freeCells = <XY>[];
  for (var y = 0; y < g; y++) {
    for (var x = 0; x < g; x++) {
      if (rows[y][x] == null) freeCells.add((x, y));
    }
  }
  final rockCount = jsRound(freeCells.length * 0.22);
  final shuffledFree = shuffled(rnd, freeCells);
  for (final (x, y) in shuffledFree.take(rockCount)) {
    rows[y][x] = _C(TileType.rock, f: true, v: randInt(rnd, 3));
  }
  for (final (x, y) in shuffledFree.skip(rockCount)) {
    final t = spec.pool[randInt(rnd, spec.pool.length)];
    rows[y][x] = _C(t, s: randInt(rnd, 4));
  }
  final cells = [for (final r in rows) [for (final c in r) c!]];

  // 8. overlay flags
  _C at(XY c) => cells[c.$2][c.$1];
  for (final c in starCells) {
    at(c).star = true;
  }
  for (final (id, kc, gc) in keyPairs) {
    at(kc).keyId = id;
    at(gc).gateId = id;
  }
  for (final (c, dir) in onewayCells) {
    at(c)
      ..f = true
      ..ow = dir;
  }
  for (final c in prelockCells) {
    at(c).f = true;
  }
  for (final c in restCells) {
    at(c).rest = true;
  }

  // 9. scramble + validator: unsolved and den unconnected at load, solved canonically
  final def = _Def(g, den, (ex, ey), cells);
  final routeTiles = <_C>[
    for (final row in cells)
      for (final c in row)
        if (c.r != null && !c.f && c.t.rotatable) c,
  ];
  for (var attempt = 0; attempt < 25; attempt++) {
    for (final c in routeTiles) {
      c.s = c.t == TileType.straight ? (c.r! + 1) % 4 : (c.r! + 1 + randInt(rnd, 3)) % 4;
      if (c.t == TileType.cross) c.s = c.r!;
    }
    var par = 0;
    for (final c in routeTiles) {
      par += rotDistance(c.t, c.s, c.r!);
    }
    final parOk = par >= math.max(3, (routeTiles.length * 0.4).ceil()) || attempt > 15;
    if (parOk && !_reachesExit(def, true) && !_denConnected(def)) {
      if (!_reachesExit(def, false)) return null;
      final isPic = pic != null;
      final ch = chapter + 1;
      return LevelDef(
        index: index,
        chapter: ch,
        level: li + 1,
        grid: g,
        speed: spec.speed,
        title: isPic ? 'CHAPTER $ch  ·  FINALE  ·  LIVE' : 'CHAPTER $ch  ·  LEVEL ${li + 1}  ·  LIVE',
        hints: isPic
            ? ['Finale: your route draws the ${spec.painting}!', 'Follow the ghost picture under the tiles']
            : spec.hints,
        painting: spec.painting,
        den: Cell(den.$1, den.$2),
        exit: Cell(ex, ey),
        rows: [for (final r in cells) [for (final c in r) c.freeze()]],
        par: par,
        meta: LevelMeta(
          path: [for (final c in route) Cell(c.$1, c.$2)],
          detours: detours,
          portalBoundary: pb,
          picture: isPic,
        ),
      );
    }
  }
  return null;
}

// ---- finale pictures ---------------------------------------------------------
/// Chapter paintings as point lists (null = pen lift), exported from the web
/// build so rasterisation is bit-identical (assets/levels/paintings.json).
typedef Paintings = Map<String, List<(double, double)?>>;

(double, double) Function((double, double)) pictureMapper(List<(double, double)?> raw, String mode) {
  final pts = raw.whereType<(double, double)>().toList();
  var x0 = double.infinity, x1 = double.negativeInfinity, y0 = double.infinity, y1 = double.negativeInfinity;
  for (final (x, y) in pts) {
    x0 = math.min(x0, x);
    x1 = math.max(x1, x);
    y0 = math.min(y0, y);
    y1 = math.max(y1, y);
  }
  var sx = x1 - x0, sy = y1 - y0;
  if (sx == 0) sx = 1;
  if (sy == 0) sy = 1;
  var ox = 0.0, oy = 0.0;
  if (mode == 'fit') {
    final s = math.max(sx, sy);
    ox = (s - sx) / 2;
    oy = (s - sy) / 2;
    sx = s;
    sy = s;
  }
  const m = (1 - kPicturePad) / 2;
  return (p) => (m + kPicturePad * (p.$1 - x0 + ox) / sx, m + kPicturePad * (p.$2 - y0 + oy) / sy);
}

/// Grid cells the painting passes through (insertion-ordered, like the web build).
Set<int> paintingCells(List<(double, double)?> pts, int g, String mode) {
  final cells = <int>{}; // insertion-ordered (LinkedHashSet), like the JS Set
  final map = pictureMapper(pts, mode);
  int cell((double, double) p) {
    final (u, v) = map(p);
    final x = math.max(0, math.min(g - 1, (u * g).floor()));
    final y = math.max(0, math.min(g - 1, (v * g).floor()));
    return y * 64 + x;
  }

  for (var i = 1; i < pts.length; i++) {
    final a = pts[i - 1], b = pts[i];
    if (a == null || b == null) continue;
    for (double s = 0; s <= 1; s += 0.05) {
      cells.add(cell((a.$1 + (b.$1 - a.$1) * s, a.$2 + (b.$2 - a.$2) * s)));
    }
  }
  return cells;
}

double pictureScore(LevelDef def, Set<int> pic) {
  final path = def.meta!.path;
  final onPic = path.where((c) => pic.contains(c.y * 64 + c.x)).length;
  return 0.6 * onPic / pic.length + 0.4 * onPic / path.length;
}

// ---- the level table -----------------------------------------------------------
class LevelTable {
  LevelTable(this.paintings);
  final Paintings paintings;
  final Map<int, LevelDef> _cache = {}; // by design index

  /// E-11: the level at map slot [slot] (chapters run easy → hard): the
  /// generated level kCampaignOrder[slot]. H-1: slots past the designed 500
  /// come from the endless chapters.
  LevelDef level(int slot) => slot < kLevelCount ? design(kCampaignOrder[slot]) : endlessChapter(slot ~/ kLevelsPerChapter)[slot % kLevelsPerChapter];

  // ===== H-1: ENDLESS CHAPTERS =====
  final Map<int, List<LevelDef>> _endless = {};

  /// Endless chapter [c]'s 25 levels in map order (made here when not made
  /// ahead on a background isolate — tests, the web).
  List<LevelDef> endlessChapter(int c) {
    // I-3: kept most-recently-used last; only the last few chapters stay in
    // memory (a long session climbing hundreds of chapters grew without bound)
    final made = _endless.remove(c) ?? generateEndlessChapter(c);
    _endless[c] = made;
    _trimEndless();
    return made;
  }

  bool isEndlessCached(int c) => _endless.containsKey(c);
  void storeEndless(int c, List<LevelDef> levels) {
    if (_endless.containsKey(c)) return;
    _endless[c] = levels;
    _trimEndless();
  }

  /// Endless chapters kept in memory at most (the one in play, its
  /// neighbours, and the next one made ahead fit easily).
  static const int kEndlessKept = 8;

  void _trimEndless() {
    while (_endless.length > kEndlessKept) {
      _endless.remove(_endless.keys.first);
    }
  }

  /// The painting level [l] paints (its chapter's: designed or generated).
  List<(double, double)?>? paintingOf(LevelDef l) => l.chapter > kChapters.length ? endlessPainting(l.chapter - 1) : paintings[l.painting];

  /// The points of chapter [c]'s painting (designed or generated).
  List<(double, double)?>? chapterPainting(int c) => c < kChapters.length ? paintings[kChapters[c].painting] : endlessPainting(c);

  /// The generated level [d] in the web build's order (parity tests, effort table).
  LevelDef design(int d) => _cache[d] ??= _generate(d);

  bool isCached(int slot) => slot < kLevelCount ? _cache.containsKey(kCampaignOrder[slot]) : isEndlessCached(slot ~/ kLevelsPerChapter);

  /// Stores a level generated elsewhere (a background isolate): the same pure
  /// function of the slot, so the result is identical.
  void store(int slot, LevelDef def) {
    if (slot < kLevelCount) _cache[kCampaignOrder[slot]] ??= def;
  }

  /// Generates the level at map slot [slot] from [paintings] alone (no table
  /// state), so it can run on a background isolate.
  static LevelDef generateIn(Paintings paintings, int slot) => slot < kLevelCount
      ? LevelTable(paintings)._generate(kCampaignOrder[slot])
      : generateEndlessChapter(slot ~/ kLevelsPerChapter)[slot % kLevelsPerChapter];

  LevelDef _generate(int index) {
    final chapter = index ~/ kLevelsPerChapter, li = index % kLevelsPerChapter;
    final spec = kChapters[chapter];
    if (li == kLevelsPerChapter - 1) {
      // finale: trace the chapter painting; count-based budgets (deterministic)
      final g = spec.grid;
      final maxAttempts = g <= 5 ? 2000 : 400, want = g >= 7 ? 3 : 5;
      for (final mode in const ['fill', 'fit']) {
        final pic = paintingCells(paintings[spec.painting]!, g, mode);
        LevelDef? best;
        double bestScore = -1;
        var found = 0;
        for (var attempt = 0; attempt < maxAttempts && found < want; attempt++) {
          final relax = attempt > maxAttempts / 2
              ? 3
              : attempt > maxAttempts * 0.3
                  ? 2
                  : attempt > maxAttempts * 0.1
                      ? 1
                      : 0;
          final def = tryGenerate(chapter, li, mulberry32(7 + index * 7919 + attempt * 104729), relax, pic, index);
          if (def == null) continue;
          found++;
          final score = pictureScore(def, pic);
          if (best == null || score > bestScore) {
            best = def;
            bestScore = score;
          }
        }
        if (best != null) return withPicture(best, mode, bestScore);
      }
    }
    for (var attempt = 0; attempt < 360; attempt++) {
      final relax = attempt > 180
          ? 3
          : attempt > 90
              ? 2
              : attempt > 30
                  ? 1
                  : 0;
      final def = tryGenerate(chapter, li, mulberry32(1 + index * 7919 + attempt * 104729), relax, null, index);
      if (def != null) return def;
    }
    throw StateError('level generation failed for index $index');
  }

  // ===== F-14: EVENT LEVELS =====
  final Map<String, LevelDef> _event = {};

  /// Event level [i] (0..9) of [e] in [season]: the event's chapter rules for
  /// that slot, its own seed space, identical on every device.
  LevelDef event(GameEvent e, int season, int i) => _event[eventKey(e, season, i)] ??= _generateEvent(e, season, i);

  LevelDef _generateEvent(GameEvent e, int season, int i) {
    for (var attempt = 0; attempt < 360; attempt++) {
      final relax = attempt > 180
          ? 3
          : attempt > 90
              ? 2
              : attempt > 30
                  ? 1
                  : 0;
      final def = tryGenerate(e.chapters[i], 8 + i, mulberry32(eventSeed(e, season, i, attempt)), relax, null, eventIndex(e, i));
      if (def != null) return def;
    }
    throw StateError('event generation failed: ${e.id} $season $i');
  }

  // ===== C-4: ZEN-ONLY LEVELS =====
  final Map<int, LevelDef> _zen = {};

  /// Zen-only level [k] (0..499): chapter k ~/ 25's rules, its own seed space.
  LevelDef zen(int k) => _zen[k] ??= _generateZen(k);

  /// Any level of the Zen pool: campaign 0..499, Zen-only 500..999.
  LevelDef zenPool(int i) => i < kLevelCount ? level(i) : zen(i - kLevelCount);

  LevelDef _generateZen(int k) {
    for (var attempt = 0; attempt < 360; attempt++) {
      final relax = attempt > 180
          ? 3
          : attempt > 90
              ? 2
              : attempt > 30
                  ? 1
                  : 0;
      final def = tryGenerate(zenChapter(k), k % kLevelsPerChapter, mulberry32(zenSeed(k, attempt)), relax, null, zenIndex(k));
      // every Zen level must offer real 0/1/2/3-star routes the snake escapes
      // (checked here, deterministically: a level that fails is skipped)
      if (def != null && starFair(def)) return def;
    }
    throw StateError('zen generation failed: $k');
  }

  // ===== E-3: LITTLE BOARDS =====
  // Every campaign level but the finale has a small-board twin: the same
  // chapter rules (keys, portals, one-ways...) and slot in the chapter, on a
  // 4x4 board, or 5x5 when the chapter's ideas need the room (more often the
  // later the chapter, so the ramp holds). The game mode decides who plays
  // them (Pace.little): Easy mode for the Easy and Medium slots, Normal for
  // the Easy slots, Hard never. Own seed space: the 500 pinned levels are
  // untouched. Every twin is gated by starFair (real 0/1/2/3-star routes the
  // snake escapes); a slot with no twin plays the original. 3x3 can't hold
  // two star detours, so it is never used. Hashes pinned (test/little_test.dart).
  // E-11: a twin belongs to its generated level (keyed by design index) and
  // moves with it when the chapter is re-ordered.
  final Map<int, LevelDef?> _small = {};

  /// The little-board twin of the level at map slot [slot] (null: none, play the original).
  /// (H-1: endless chapters have no little twins.)
  LevelDef? small(int slot) => slot >= kLevelCount ? null : _small.putIfAbsent(kCampaignOrder[slot], () => generateSmallDesign(kCampaignOrder[slot]));
  bool isSmallCached(int slot) => slot >= kLevelCount || _small.containsKey(kCampaignOrder[slot]);
  void storeSmall(int slot, LevelDef? def) {
    if (slot < kLevelCount) _small.putIfAbsent(kCampaignOrder[slot], () => def);
  }

  /// The twin of the level at map slot [slot], made from scratch (background isolates).
  static LevelDef? generateSmall(int slot) => slot >= kLevelCount ? null : generateSmallDesign(kCampaignOrder[slot]);

  /// The twin of generated level [i] (design index; pinned by test/little_test.dart).
  static LevelDef? generateSmallDesign(int i) {
    final chapter = i ~/ kLevelsPerChapter, li = i % kLevelsPerChapter;
    if (i < 0 || i >= kLevelCount || li == kLevelsPerChapter - 1) return null; // finales stay as made
    for (final g in const [4, 5]) {
      if (g >= kChapters[chapter].grid) break;
      for (var attempt = 0; attempt < 1500; attempt++) {
        final relax = attempt > 750
            ? 3
            : attempt > 375
                ? 2
                : attempt > 125
                    ? 1
                    : 0;
        final def = tryGenerate(chapter, li, mulberry32(smallSeed(i, g, attempt)), relax, null, i, grid: g);
        if (def != null && starFair(def)) return def;
      }
    }
    return null;
  }

  // ===== F-10: DAILY PUZZLE =====
  final Map<int, LevelDef> _daily = {};

  /// The daily puzzle for [day]: a level with the rules of the weekday's
  /// chapter, from its own seed space (identical on every device).
  LevelDef daily(int day) => _daily[day] ??= _generateDaily(day);

  LevelDef _generateDaily(int day) {
    final d = dailySpec(day);
    for (var attempt = 0; attempt < 360; attempt++) {
      final relax = attempt > 180
          ? 3
          : attempt > 90
              ? 2
              : attempt > 30
                  ? 1
                  : 0;
      final def = tryGenerate(d.chapter, d.level, mulberry32(dailySeed(day, attempt)), relax, null, dailyIndex(day));
      if (def != null) return def;
    }
    throw StateError('daily generation failed for day $day');
  }


  static Paintings parsePaintings(Map<String, dynamic> j) => {
        for (final e in j.entries)
          e.key: [
            for (final p in e.value as List)
              p == null ? null : (((p as List)[0] as num).toDouble(), (p[1] as num).toDouble()),
          ],
      };
}

/// C-4: whether [def] has a real route for 0, 1, 2 and 3 stars that the snake
/// escapes collecting exactly that many (the star-choice battery, as a gate).
bool starFair(LevelDef def) {
  try {
    return _starFair(def);
  } catch (_) {
    return false; // E-3: a malformed candidate (seen once on a tiny portal board) is simply skipped
  }
}

/// E-3: the little-board seed space (apart from campaign, Zen, daily, events).
int smallSeed(int i, int g, int attempt) => 900001 + i * 7919 + g * 15485863 + attempt * 104729;

bool _starFair(LevelDef def) {
  final choices = starChoices(def);
  for (final want in const [0, 1, 2, 3]) {
    final take = choices[want];
    if (take == null) return false;
    final b = BoardState(def);
    applyRoute(b, take);
    final run = SnakeRun(b);
    for (var n = 0; n < 120 * 600 && (run.phase == RunPhase.build || run.phase == RunPhase.run); n++) {
      run.step(1000 / 120);
      if (run.resting) run.resting = false;
    }
    if (run.phase != RunPhase.escaped || run.starsCollected != want) return false;
  }
  return true;
}

/// A finale candidate marked as tracing the painting ([mode], [score]).
LevelDef withPicture(LevelDef d, String mode, double score) => LevelDef(
        index: d.index,
        chapter: d.chapter,
        level: d.level,
        grid: d.grid,
        speed: d.speed,
        title: d.title,
        hints: d.hints,
        painting: d.painting,
        den: d.den,
        exit: d.exit,
        rows: d.rows,
        par: d.par,
        meta: LevelMeta(
          path: d.meta!.path,
          detours: d.meta!.detours,
          portalBoundary: d.meta!.portalBoundary,
          picture: true,
          picMode: mode,
          pictureScore: score,
        ),
      );
