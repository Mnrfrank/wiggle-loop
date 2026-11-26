// ===== Q-1: SLIDE LAB — the pure game (beta only) =====
// The owner's idea, prototyped first (the "Slide Lab" page) and ported here:
// every tile is a jigsaw block in a colour of the level's own pack. Tap turns a
// block, a drag (or a hold, then a drag) slides it into a gap or merges it into
// a neighbour of the same colour. A merge pulls in every plain block of that
// colour touching the target: 2 blocks → a power block, 3 → super, 4+ → MEGA.
// Two power blocks make a super blast. Build a track from the burrow to the
// flag and send the snake: it crosses power blocks (sun, boost, shield,
// bridge, bloom, prism), collects gems, cracks ice, breaks crates.
//
// Pure Dart (no Flutter, no Flame): levels are seeded (mulberry32, the same
// numbers on phone and web), built backwards from a solved board scrambled by
// LEGAL slides only, so every level can be put back (test/slide_test.dart
// clears all 60 + endless boards with every goal met). The scene
// (lib/scenes/slide_scene.dart) only draws and reads input.
import 'dart:math' as math;

import '../levels/rng.dart';

// ---- the pieces -------------------------------------------------------------
const List<int> kDX = [0, 1, 0, -1], kDY = [-1, 0, 1, 0];
int opp(int d) => (d + 2) % 4;

enum SlideType { straight, corner, tee, cross, den, exit, crate, hole }

const Map<SlideType, List<int>> _base = {
  SlideType.straight: [1, 0, 1, 0],
  SlideType.corner: [1, 1, 0, 0],
  SlideType.tee: [1, 1, 1, 0],
  SlideType.cross: [1, 1, 1, 1],
  SlideType.den: [0, 1, 0, 0],
  SlideType.exit: [0, 0, 0, 1],
  SlideType.crate: [0, 0, 0, 0],
  SlideType.hole: [0, 0, 0, 0],
};

/// The one edge model: open sides [N, E, S, W] of [type] turned [rot] quarter turns clockwise.
List<int> edgesOf(SlideType type, int rot) {
  final b = _base[type]!, r = ((rot % 4) + 4) % 4, m = [0, 0, 0, 0];
  for (var d = 0; d < 4; d++) {
    if (b[d] == 1) m[(d + r) % 4] = 1;
  }
  return m;
}

enum PowerKind { sun, boost, shield, bridge, bloom, prism }

class PowerInfo {
  const PowerInfo(this.name, this.text);
  final String name, text;
}

const Map<PowerKind, PowerInfo> kPowerInfo = {
  PowerKind.sun: PowerInfo('Sun', '+150 when the snake crosses it (super 450, mega 900)'),
  PowerKind.boost: PowerInfo('Boost', 'the snake dashes and points double (3 / 6 / 9 tiles)'),
  PowerKind.shield: PowerInfo('Shield', 'a dead end waits 3 s longer (1 / 2 / 3 shields)'),
  PowerKind.bridge: PowerInfo('Bridge', 'the snake may cross it twice (three times when super)'),
  PowerKind.bloom: PowerInfo('Bloom', 'cracks ice and crates all round (radius 1 / 2 / 3)'),
  PowerKind.prism: PowerInfo('Prism', 'joins any colour chain (+1 / +2 / +3 links)'),
};

const List<String> kTierName = ['', '', 'Super ', 'MEGA '];

int _uid = 0;

class SlideTile {
  SlideTile(this.type, this.rot, [this.c = 0])
      : id = ++_uid,
        rv = rot.toDouble(),
        fixed = type == SlideType.den || type == SlideType.exit || type == SlideType.crate || type == SlideType.hole;

  SlideTile._copy(SlideTile t)
      : id = t.id,
        type = t.type,
        rot = t.rot,
        rv = t.rot.toDouble(),
        c = t.c,
        knobs = List.of(t.knobs),
        power = t.power,
        tier = t.tier,
        ice = t.ice,
        honey = t.honey,
        gem = t.gem,
        layers = t.layers,
        fixed = t.fixed,
        pairs = t.pairs,
        routeDirs = t.routeDirs,
        onTrack = t.onTrack;

  final int id;
  SlideType type;
  int rot;
  int c;

  /// Jigsaw knobs in the block's own frame [N, E, S, W]: +1 a tab, -1 a socket, 0 flat.
  List<int> knobs = [0, 0, 0, 0];
  PowerKind? power;
  int tier = 0, ice = 0, layers = 0;
  bool honey = false, gem = false, onTrack = false;
  final bool fixed;
  int? pairs; // the generator's merge partner (its id)
  List<int>? routeDirs; // the generator's track sides (par counting)

  // drawing state (the scene animates these; the rules never read them)
  double rv;
  double landAt = -1e9, shakeAt = -1e9, birthAt = -1e9, flashAt = -1e9, hitAt = -1e9;

  SlideTile clone() => SlideTile._copy(this);
  List<int> get edges => edgesOf(type, rot);
  bool get isHole => type == SlideType.hole;

  /// Knobs as they sit on the board now, [N, E, S, W].
  List<int> worldKnobs([int? r]) {
    final rr = r ?? rot;
    return [for (var d = 0; d < 4; d++) knobs[(((d - rr) % 4) + 4) % 4]];
  }

  /// May be slid / lifted (fixed pieces, ice and honey stay put).
  bool get movable => !fixed && ice == 0 && !honey;
}

typedef SlideGrid = List<List<SlideTile?>>;
SlideGrid cloneGrid(SlideGrid g) => [for (final row in g) [for (final t in row) t?.clone()]];

// ---- worlds and specs -------------------------------------------------------
enum SlideStyle { candy, glass, neon, marble }

class SlideWorld {
  const SlideWorld(this.name, this.look, this.style, this.blurb);
  final String name, look, blurb;
  final SlideStyle style;
}

const List<SlideWorld> kSlideWorlds = [
  SlideWorld('Sugar Meadow', 'candy', SlideStyle.candy, 'Turn, slide and collect gems. Colour chains.'),
  SlideWorld('Glass Lagoon', 'glass', SlideStyle.glass, 'Merge colours into power blocks. Snug puzzle joints.'),
  SlideWorld('Night Arcade', 'classic', SlideStyle.neon, 'Frozen blocks. Crack the ice.'),
  SlideWorld('Marble Hall', 'real', SlideStyle.marble, 'Crates fill slots. Honey sticks blocks in place.'),
  SlideWorld('Honey Grove', 'honey', SlideStyle.candy, 'Pair two power blocks: super blasts.'),
  SlideWorld('Crystal Peaks', 'crystal', SlideStyle.glass, 'Big boards, six colours, everything at once.'),
];

/// Designed levels (10 per world); past them, endless boards.
const int kSlideLevels = 60;

class SlideSpec {
  SlideSpec(this.level);
  final int level;
  late int world, n, colours, slides, gaps, voids;
  int gems = 0, chain = 0, merges = 0, snug = 0, ice = 0, crates = 0, honey = 0, powers = 0;
  late bool mergeOn, superOn, blastOn, wandOn;
}

SlideSpec slideSpecOf(int L) {
  final endless = L > kSlideLevels;
  final w = endless ? 5 : (L - 1) ~/ 10, i = endless ? 9 : (L - 1) % 10;
  final s = SlideSpec(L)
    ..world = w
    ..n = const [5, 5, 6, 6, 6, 7][w]
    ..colours = const [3, 4, 4, 5, 5, 6][w]
    ..slides = L == 1 ? 0 : jsRound(2 + i * .7 + w * 1.4)
    ..gaps = w >= 5 ? 3 : 2
    ..voids = w >= 1 ? i ~/ 3 : 0
    ..mergeOn = true // the owner: merging from the first level
    ..superOn = true
    ..wandOn = L >= 2
    ..blastOn = L >= 3;
  if (w == 0) {
    if (i >= 3 && i < 7) s.colours = 4;
    if (L == 2) s.slides = 2;
  }
  if (w == 1 && i >= 5) s.n = 6;
  final r = mulberry32(L * 7919 + 13);
  if (L >= 3) s.gems = L == 3 ? 2 : (r() < .6 ? 2 + (r() * 3).floor() : 0);
  if (L == 8 || (L > 8 && r() < .35)) s.chain = 3 + (w >= 3 ? 1 : 0);
  if (L <= 2) {
    s.merges = 1;
  } else if (L <= 12 || r() < .55) {
    s.merges = 1 + (r() * (w >= 2 ? 3 : 2)).floor();
  }
  if (L == 13 || (L > 13 && r() < .4)) s.snug = 2 + (r() * 2).floor();
  if (w == 2 || (L > 30 && r() < .45)) s.ice = 2 + (r() * 3).floor();
  if (w == 3 || (L > 40 && r() < .5)) s.crates = 1 + (r() * 3).floor();
  if (L >= 34 && r() < .6) s.honey = 1 + (r() * 2).floor();
  s.powers = L == 3 ? 2 : (L > 3 && r() < .4 ? 2 : 0); // two ready power blocks side by side: a super blast to try
  return s;
}

/// The card shown the first time a level with a new idea opens.
const Map<int, (String, String)> kSlideIntros = {
  1: ('Turn and merge', 'Tap a block to turn it. Drag a block onto a neighbour of the SAME colour: they merge into a power block and fresh blocks drop in where the others were. Merging never costs you a piece of the track. Build a track from the burrow to the flag, then send the snake.'),
  2: ('Slide, bigger merges, the Wand', 'Drag a block into an empty gap to slide it. A merge pulls in every block of that colour touching the one you drop on: 2 make a power block, 3 a super block, 4 or more a MEGA block. New booster: the Wand turns any plain block into a power block.'),
  3: ('Gems + super blasts', 'Gems ride on blocks: lead the snake over them. Two glowing power blocks wait side by side: drop one on the other for a SUPER BLAST. Two of a kind make their own blast; a MEGA block clears every blocker.'),
  6: ('Boosters', 'Hammer smashes a blocker, or a block (a fresh one of the same shape drops in). Swap trades two blocks. Undo takes back a move. None of them cost moves.'),
  8: ('Colour chains', 'Blocks of one colour in a row along the track build a chain. Reach the chain goal.'),
  13: ('Snug joints', 'Every block is a puzzle piece. Where a knob sits in a socket along the snake’s track, the joint is snug and pays a bonus.'),
  21: ('Ice', 'Frozen blocks can’t move. A merge beside them, or the snake passing by, cracks the ice.'),
  31: ('Crates', 'Crates fill a slot. Merges beside them and the snake passing by break them open.'),
  34: ('Honey', 'Honey blocks still turn, but they stick to their place.'),
  51: ('Crystal Peaks', 'Bigger boards, six colours and everything you have learned. Good luck.'),
};

// ---- a level's own blocks: colours, patterns, emblems ------------------------
const List<String> kPatterns = ['dots', 'stripes', 'chevron', 'waves', 'checks', 'sprinkles', 'rings', 'starlets', 'plaid', 'swirl', 'scales', 'bubbles'];
const List<String> kMotifs = ['circle', 'triangle', 'square', 'diamond', 'star', 'heart', 'moon', 'sun', 'leaf', 'flower', 'drop', 'bolt', 'note', 'crown', 'shell', 'clover'];

class PackEntry {
  const PackEntry(this.argb, this.pattern, this.motif, this.kind);
  final int argb;
  final String pattern, motif;
  final PowerKind kind;
}

/// HSL (degrees, %, %) → 0xAARRGGBB, as the prototype's `hsl()`.
int hslArgb(double h, double s, double l) {
  s /= 100;
  l /= 100;
  double k(int n) => (n + h / 30) % 12;
  final a = s * math.min(l, 1 - l);
  double f(int n) => l - a * math.max(-1, math.min(k(n) - 3, math.min(9 - k(n), 1)));
  int c(double v) => (v * 255).round().clamp(0, 255);
  return 0xFF000000 | (c(f(0)) << 16) | (c(f(8)) << 8) | c(f(4));
}

List<PackEntry> makePack(int L, int k, SlideStyle style) {
  final r = mulberry32(L * 104729 + 7), start = r() * 360, hues = <double>[];
  for (var i = 0; i < k; i++) {
    hues.add((start + i * 360 / k + (r() - .5) * 18 + 360) % 360);
  }
  final pats = shuffled(r, kPatterns), mots = shuffled(r, kMotifs);
  return [
    for (var i = 0; i < k; i++)
      PackEntry(
          switch (style) {
            SlideStyle.neon => hslArgb(hues[i], 95, 58),
            SlideStyle.marble => hslArgb(hues[i], 38, 60),
            SlideStyle.glass => hslArgb(hues[i], 82, 66),
            SlideStyle.candy => hslArgb(hues[i], 80, 60.0 + (i % 2) * 4),
          },
          pats[i],
          mots[i],
          PowerKind.values[i % PowerKind.values.length]),
  ];
}

// ---- the level -------------------------------------------------------------
class SlideGoal {
  SlideGoal(this.type, this.need);
  final String type; // escape, gems, chain, merges, snug, ice, crates
  final int need;
}

class SlideLevel {
  SlideLevel(this.spec, this.grid, this.solved, this.path, this.par, this.pack, this.name, this.goals);
  final SlideSpec spec;
  final SlideGrid grid, solved;
  final List<(int, int)> path;
  final int par;
  final List<PackEntry> pack;
  final String name;
  final List<SlideGoal> goals;
  int get n => spec.n;
  SlideWorld get world => kSlideWorlds[spec.world];
}

const List<String> _adj = ['Lemon', 'Mint', 'Velvet', 'Sugar', 'Cocoa', 'Peach', 'Berry', 'Honey', 'Frost', 'Pixel', 'Marble', 'Cinnamon', 'Plum', 'Coral', 'Glacier', 'Toffee', 'Saffron', 'Jade', 'Rose', 'Comet'];
const List<String> _noun = ['Steps', 'Spiral', 'Garden', 'Bridge', 'Loop', 'Harbour', 'Lantern', 'Maze', 'Orchard', 'Tower', 'Crossing', 'Ribbon', 'Hollow', 'Fountain', 'Terrace', 'Canyon', 'Arcade', 'Grove', 'Summit', 'Brook'];

T _pick<T>(double Function() r, List<T> a) => a[(r() * a.length).floor()];
void _shuffleIn<T>(double Function() r, List<T> a) {
  for (var i = a.length - 1; i > 0; i--) {
    final j = (r() * (i + 1)).floor();
    final t = a[i];
    a[i] = a[j];
    a[j] = t;
  }
}

String _k(int x, int y) => '$x,$y';

List<(int, int)>? _routeWalk(double Function() r, int n, int minLen, int maxLen) {
  final dy = (r() * n).floor(), ey = (r() * n).floor();
  for (var tries = 0; tries < 300; tries++) {
    final path = <(int, int)>[(0, dy)];
    final seen = <String>{_k(0, dy)};
    for (var step = 0; step < 120; step++) {
      final (x, y) = path.last;
      if (x == n - 1 && y == ey) break;
      final opts = <(int, int)>[];
      for (var d = 0; d < 4; d++) {
        final nx = x + kDX[d], ny = y + kDY[d];
        if (nx < 0 || ny < 0 || nx >= n || ny >= n || seen.contains(_k(nx, ny))) continue;
        if (nx == 0) continue; // the den column stays clear
        if (nx == n - 1 && ny != ey && r() < .6) continue;
        var touch = 0; // never touch an earlier part of the walk
        for (var e = 0; e < 4; e++) {
          final qx = nx + kDX[e], qy = ny + kDY[e];
          if (seen.contains(_k(qx, qy)) && !(qx == x && qy == y)) touch++;
        }
        if (touch > 0) continue;
        opts.add((nx, ny));
      }
      if (opts.isEmpty) break;
      final nx = _pick(r, opts);
      path.add(nx);
      seen.add(_k(nx.$1, nx.$2));
    }
    final last = path.last;
    if (last.$1 == n - 1 && last.$2 == ey && path.length >= minLen && path.length <= maxLen) return path;
  }
  return null;
}

final Map<int, SlideLevel> _cache = {};

/// Level [L] (1-based; past [kSlideLevels] an endless board). Deterministic.
SlideLevel buildSlideLevel(int L) {
  final hit = _cache[L];
  if (hit != null) return hit;
  final spec = slideSpecOf(L);
  for (var attempt = 0; attempt < 80; attempt++) {
    final lv = _tryBuild(spec, attempt);
    if (lv != null) {
      if (_cache.length > 24) _cache.remove(_cache.keys.first);
      return _cache[L] = lv;
    }
  }
  throw StateError('slide level $L could not be built');
}

int _dirTo((int, int) a, (int, int) b) {
  for (var d = 0; d < 4; d++) {
    if (a.$1 + kDX[d] == b.$1 && a.$2 + kDY[d] == b.$2) return d;
  }
  return -1;
}

SlideLevel? _tryBuild(SlideSpec spec, int attempt) {
  final n = spec.n, r = mulberry32(spec.level * 2654435761 + attempt * 97 + 1);
  final path = _routeWalk(r, n, n * 2 - 1, n * n - n);
  if (path == null) return null;
  final onRoute = <String, int>{for (var i = 0; i < path.length; i++) _k(path[i].$1, path[i].$2): i};
  final SlideGrid grid = [for (var y = 0; y < n; y++) List<SlideTile?>.filled(n, null)];
  for (var i = 0; i < path.length; i++) {
    final c = path[i];
    SlideTile t;
    if (i == 0) {
      t = SlideTile(SlideType.den, (_dirTo(c, path[1]) + 3) % 4);
    } else if (i == path.length - 1) {
      t = SlideTile(SlideType.exit, (_dirTo(c, path[i - 1]) + 1) % 4);
    } else {
      final a = _dirTo(c, path[i - 1]), b = _dirTo(c, path[i + 1]);
      if (a == opp(b)) {
        t = SlideTile(SlideType.straight, a % 2 == 0 ? 0 : 1);
      } else {
        var rr = 0;
        for (; rr < 4; rr++) {
          final m = edgesOf(SlideType.corner, rr);
          if (m[a] == 1 && m[b] == 1) break;
        }
        t = SlideTile(SlideType.corner, rr);
      }
      t.routeDirs = [a, b];
      t.onTrack = true;
    }
    grid[c.$2][c.$1] = t;
  }
  // the board's silhouette: a few holes (never on the track, never in the den column)
  final free = <(int, int)>[];
  for (var y = 0; y < n; y++) {
    for (var x = 1; x < n; x++) {
      if (!onRoute.containsKey(_k(x, y))) free.add((x, y));
    }
  }
  _shuffleIn(r, free);
  for (var v = 0; v < spec.voids && free.length > 6; v++) {
    final (x, y) = free.removeLast();
    grid[y][x] = SlideTile(SlideType.hole, 0);
  }
  for (var y = 0; y < n; y++) {
    for (var x = 0; x < n; x++) {
      if (grid[y][x] != null) continue;
      final q = r();
      final type = q < .34 ? SlideType.straight : q < .7 ? SlideType.corner : q < .9 ? SlideType.tee : SlideType.cross;
      grid[y][x] = SlideTile(type, (r() * 4).floor());
    }
  }
  // colours + puzzle knobs
  for (var y = 0; y < n; y++) {
    for (var x = 0; x < n; x++) {
      final t = grid[y][x]!;
      if (t.fixed) continue;
      t.c = (r() * spec.colours).floor();
      t.knobs = [for (var d = 0; d < 4; d++) r() < .15 ? 0 : (r() < .5 ? 1 : -1)];
    }
  }
  void setWorldKnob(SlideTile t, int side, int v) => t.knobs[(((side - t.rot) % 4) + 4) % 4] = v;
  final inner = path.sublist(1, path.length - 1);
  // snug joints along the track
  final joints = <int>[for (var i = 1; i < path.length - 2; i++) i];
  _shuffleIn(r, joints);
  if (spec.snug > 0 && joints.length < spec.snug) return null;
  final take = spec.snug > 0 ? spec.snug + 1 : (joints.length * .3).floor();
  for (final i in joints.take(take)) {
    final a = grid[path[i].$2][path[i].$1]!, b = grid[path[i + 1].$2][path[i + 1].$1]!;
    final d = _dirTo(path[i], path[i + 1]), s = r() < .5 ? 1 : -1;
    setWorldKnob(a, d, s);
    setWorldKnob(b, opp(d), -s);
  }
  if (spec.chain > 0) {
    if (inner.length < spec.chain + 1) return null;
    final st = 1 + (r() * (inner.length - spec.chain)).floor(), c = (r() * spec.colours).floor();
    for (var i = st; i < st + spec.chain; i++) {
      grid[path[i].$2][path[i].$1]!.c = c;
    }
  }
  if (spec.gems > 0) {
    final g = List.of(inner);
    _shuffleIn(r, g);
    for (final (x, y) in g.take(math.min(spec.gems, inner.length))) {
      grid[y][x]!.gem = true;
    }
  }
  // gaps (never on the track, never in the den column)
  final fillers = <(int, int)>[];
  for (var y = 0; y < n; y++) {
    for (var x = 1; x < n; x++) {
      if (!onRoute.containsKey(_k(x, y)) && !grid[y][x]!.isHole) fillers.add((x, y));
    }
  }
  _shuffleIn(r, fillers);
  if (fillers.length < spec.gaps + 2) return null;
  for (var g = 0; g < spec.gaps; g++) {
    final (x, y) = fillers.removeLast();
    grid[y][x] = null;
  }
  final solved = cloneGrid(grid);
  // scramble with legal slides only; remember every cell they touched
  final touched = <String>{};
  var slidesDone = 0, lastId = -1;
  for (var k = 0; k < spec.slides * 8 && slidesDone < spec.slides; k++) {
    final holes = <(int, int)>[];
    for (var y = 0; y < n; y++) {
      for (var x = 0; x < n; x++) {
        if (grid[y][x] == null) holes.add((x, y));
      }
    }
    final (hx, hy) = _pick(r, holes);
    final nb = <(int, int)>[];
    for (var d = 0; d < 4; d++) {
      final nx = hx + kDX[d], ny = hy + kDY[d];
      if (nx >= 0 && ny >= 0 && nx < n && ny < n) {
        final t = grid[ny][nx];
        if (t != null && !t.fixed && t.id != lastId) nb.add((nx, ny));
      }
    }
    if (nb.isEmpty) continue;
    final (sx, sy) = _pick(r, nb);
    lastId = grid[sy][sx]!.id;
    grid[hy][hx] = grid[sy][sx];
    grid[sy][sx] = null;
    touched
      ..add(_k(hx, hy))
      ..add(_k(sx, sy));
    slidesDone++;
  }
  final byId = <int, SlideTile>{
    for (final row in solved)
      for (final t in row.nonNulls) t.id: t
  };
  void both(SlideTile t, void Function(SlideTile) f) {
    f(t);
    final s = byId[t.id];
    if (s != null) f(s);
  }

  int adjRoute(int x, int y) {
    var c = 0;
    for (var d = 0; d < 4; d++) {
      final i = onRoute[_k(x + kDX[d], y + kDY[d])];
      if (i != null && i > 0) c++;
    }
    return c;
  }

  final quiet = <(int, int)>[]; // cells the undoing of the scramble never needs
  for (var y = 0; y < n; y++) {
    for (var x = 1; x < n; x++) {
      final t = grid[y][x];
      if (t != null && !t.fixed && !touched.contains(_k(x, y)) && !onRoute.containsKey(_k(x, y))) quiet.add((x, y));
    }
  }
  _shuffleIn(r, quiet);
  var crates = 0;
  for (var c = 0; c < spec.crates; c++) {
    final i = quiet.indexWhere((p) => adjRoute(p.$1, p.$2) > 0);
    if (i < 0) break;
    final (x, y) = quiet.removeAt(i);
    final cr = SlideTile(SlideType.crate, 0)..layers = math.min(1 + (r() * 2).floor(), adjRoute(x, y));
    grid[y][x] = cr;
    solved[y][x] = cr.clone();
    crates++;
  }
  var iceCount = 0;
  for (var c = 0; c < spec.ice; c++) {
    final i = quiet.indexWhere((p) => adjRoute(p.$1, p.$2) > 0);
    if (i < 0) break;
    final (x, y) = quiet.removeAt(i);
    final v = math.min(r() < .4 ? 2 : 1, adjRoute(x, y));
    both(grid[y][x]!, (t) => t
      ..ice = v
      ..gem = false);
    iceCount++;
  }
  for (var c = 0; c < spec.honey; c++) {
    final cand = inner.where((p) => !touched.contains(_k(p.$1, p.$2)) && grid[p.$2][p.$1] != null && !grid[p.$2][p.$1]!.honey).toList();
    if (cand.isEmpty) break;
    final (x, y) = _pick(r, cand);
    both(grid[y][x]!, (t) => t.honey = true);
  }
  // merge pairs: two loose blocks side by side, recoloured to match (never track blocks)
  var mergesMade = 0;
  (int, int)? posIn(SlideGrid g, int id) {
    for (var y = 0; y < n; y++) {
      for (var x = 0; x < n; x++) {
        if (g[y][x]?.id == id) return (x, y);
      }
    }
    return null;
  }

  for (var m = 0; m < spec.merges; m++) {
    final pairs = <(SlideTile, SlideTile)>[];
    for (var y = 0; y < n; y++) {
      for (var x = 0; x < n; x++) {
        for (final d in const [1, 2]) {
          final a = grid[y][x], nx = x + kDX[d], ny = y + kDY[d];
          if (nx >= n || ny >= n) continue;
          final b = grid[ny][nx];
          if (a == null || b == null || a.fixed || b.fixed || a.ice > 0 || b.ice > 0 || a.honey || b.honey) continue;
          if (a.pairs != null || b.pairs != null || a.onTrack || b.onTrack || a.gem || b.gem) continue;
          pairs.add((a, b));
        }
      }
    }
    if (pairs.isEmpty) break;
    final (a, b) = _pick(r, pairs);
    // a colour no other block beside either of them wears (scrambled and solved
    // board), so the merge the level asks for pulls in just the two
    final nearC = <int>{};
    for (final g in [grid, solved]) {
      for (final t in [a, b]) {
        final p = posIn(g, t.id);
        if (p == null) continue;
        for (var d = 0; d < 4; d++) {
          final qy = p.$2 + kDY[d], qx = p.$1 + kDX[d];
          if (qy < 0 || qy >= n || qx < 0 || qx >= n) continue;
          final q = g[qy][qx];
          if (q != null && !q.fixed && q.id != a.id && q.id != b.id) nearC.add(q.c);
        }
      }
    }
    final ok = [for (var c = 0; c < spec.colours; c++) c];
    _shuffleIn(r, ok);
    ok.removeWhere(nearC.contains);
    if (ok.isEmpty) continue;
    final c = ok.first;
    both(a, (t) => t
      ..c = c
      ..pairs = b.id);
    both(b, (t) => t
      ..c = c
      ..pairs = a.id);
    mergesMade++;
  }
  if (spec.merges > 0 && mergesMade < spec.merges) return null;
  // ready power blocks: two loose blocks side by side (never track, pairs, gems)
  if (spec.powers > 0) {
    final cand = <(SlideTile, SlideTile)>[];
    for (var y = 0; y < n; y++) {
      for (var x = 0; x < n; x++) {
        for (final d in const [1, 2]) {
          final a = grid[y][x], nx = x + kDX[d], ny = y + kDY[d];
          if (nx >= n || ny >= n) continue;
          final b = grid[ny][nx];
          if (a == null || b == null || a.fixed || b.fixed || a.ice > 0 || b.ice > 0 || a.honey || b.honey) continue;
          if (a.pairs != null || b.pairs != null || a.onTrack || b.onTrack || a.gem || b.gem) continue;
          cand.add((a, b));
        }
      }
    }
    if (cand.isEmpty) return null;
    final (a, b) = _pick(r, cand);
    final pk = makePack(spec.level, spec.colours, kSlideWorlds[spec.world].style);
    for (final t in [a, b]) {
      both(t, (u) {
        u.power = pk[u.c].kind;
        u.tier = 1;
      });
    }
  }
  // turn everything that can turn
  for (final row in grid) {
    for (final t in row) {
      if (t != null && !t.fixed && t.ice == 0) {
        t.rot = (r() * 4).floor();
        t.rv = t.rot.toDouble();
      }
    }
  }
  // par: the slides to undo + the turns each track block needs + the merges asked for
  var turns = 0;
  final cur = <int, SlideTile>{
    for (final row in grid)
      for (final t in row.nonNulls) t.id: t
  };
  for (final row in solved) {
    for (final s in row) {
      if (s?.routeDirs == null) continue;
      final t = cur[s!.id];
      if (t == null) continue;
      var k = 0;
      while (k < 4 && !(edgesOf(t.type, t.rot + k)[s.routeDirs![0]] == 1 && edgesOf(t.type, t.rot + k)[s.routeDirs![1]] == 1)) {
        k++;
      }
      turns += k % 4;
    }
  }
  if (connectedIn(grid).contains(exitKeyIn(grid))) return null; // never start solved
  final goals = <SlideGoal>[SlideGoal('escape', 1)];
  if (spec.gems > 0) goals.add(SlideGoal('gems', math.min(spec.gems, inner.length)));
  if (spec.chain > 0) goals.add(SlideGoal('chain', spec.chain));
  if (spec.merges > 0) goals.add(SlideGoal('merges', spec.merges));
  if (spec.snug > 0) goals.add(SlideGoal('snug', spec.snug));
  if (iceCount > 0) goals.add(SlideGoal('ice', iceCount));
  if (crates > 0) goals.add(SlideGoal('crates', crates));
  var finalGoals = goals;
  final feature = const ['gems', 'merges', 'ice', 'crates', 'merges', 'snug'][spec.world];
  final extra = goals.sublist(1);
  if (extra.length > 3) {
    final own = extra.where((g) => g.type == feature).toList(), rest = extra.where((g) => g.type != feature).toList();
    _shuffleIn(r, rest);
    finalGoals = [goals[0], ...own, ...rest].take(4).toList();
  }
  final L = spec.level;
  return SlideLevel(spec, grid, solved, path, slidesDone + turns + spec.merges + 1, makePack(L, spec.colours, kSlideWorlds[spec.world].style),
      L > kSlideLevels ? 'Endless ${L - kSlideLevels}' : '${_adj[(L * 7) % _adj.length]} ${_noun[(L * 11 + 3) % _noun.length]}', finalGoals);
}

(int, int)? findIn(SlideGrid g, SlideType type) {
  for (var y = 0; y < g.length; y++) {
    for (var x = 0; x < g.length; x++) {
      if (g[y][x]?.type == type) return (x, y);
    }
  }
  return null;
}

String exitKeyIn(SlideGrid g) {
  final e = findIn(g, SlideType.exit)!;
  return _k(e.$1, e.$2);
}

bool linkedIn(SlideGrid g, int x, int y, int d) {
  final n = g.length;
  if (y < 0 || y >= n || x < 0 || x >= n) return false;
  final a = g[y][x];
  if (a == null) return false;
  final nx = x + kDX[d], ny = y + kDY[d];
  if (nx < 0 || ny < 0 || nx >= n || ny >= n) return false;
  final b = g[ny][nx];
  return b != null && a.edges[d] == 1 && b.edges[opp(d)] == 1;
}

/// Cells joined to the den through matching edges (the lit track).
Set<String> connectedIn(SlideGrid g) {
  final s = findIn(g, SlideType.den)!;
  final out = <String>{_k(s.$1, s.$2)};
  final q = <(int, int)>[s];
  while (q.isNotEmpty) {
    final (x, y) = q.removeAt(0);
    for (var d = 0; d < 4; d++) {
      if (!linkedIn(g, x, y, d)) continue;
      final k = _k(x + kDX[d], y + kDY[d]);
      if (out.add(k)) q.add((x + kDX[d], y + kDY[d]));
    }
  }
  return out;
}
