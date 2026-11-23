// ===== H-1: ENDLESS CAMPAIGN =====
// The owner: 25,000 levels in all, easy → medium → hard, the original 500
// merged in. The campaign is 1000 chapters × 25 levels:
//  * chapters 1-20 are the designed ones (pinned to the web build, unchanged);
//  * chapters 21-1000 are made here, from their own seed space, identical on
//    every device (attempt counts, never time). Each one is a new BLEND of the
//    ideas players have met (keys, one-ways, portals, crosses, pre-locks) at
//    chapter 11-20 difficulty — never harder than chapter 20, so the game
//    stays fair forever; every level is gated by starFair (real 0/1/2/3-star
//    routes the snake escapes); the 24 levels are ordered easy → hard like
//    E-11, and the finale traces the chapter's own generated painting.
// A chapter is made all at once (its order needs all 24): on a background
// isolate before the player gets there (WiggleGame.prefetchAround).
import 'dart:math' as math;

import '../board/edges.dart';
import '../board/level_def.dart';
import 'chapters.dart';
import 'generator.dart';
import 'rng.dart';

/// Chapters 1-20 are the designed ones.
int get kDesignedChapters => kChapters.length;

/// The rules of chapter [c] (0-based): designed, or an endless blend.
ChapterSpec chapterSpec(int c) => c < kChapters.length ? kChapters[c] : endlessSpec(c);

/// The ideas an endless chapter blends.
enum EndlessIdea {
  keys('keys'),
  oneways('one-ways'),
  portals('portals'),
  crosses('crosses'),
  prelocks('pre-locks');

  const EndlessIdea(this.label);
  final String label;
}

final Map<int, (ChapterSpec, List<EndlessIdea>)> _specs = {};

/// The blend chapter [c] (≥ 20) is made of.
List<EndlessIdea> endlessIdeas(int c) => (_specs[c] ?? _make(c)).$2;

ChapterSpec endlessSpec(int c) => (_specs[c] ?? _make(c)).$1;

(ChapterSpec, List<EndlessIdea>) _make(int c) {
  final rnd = mulberry32(41000017 + c * 104729);
  final pool = [...EndlessIdea.values];
  final ideas = <EndlessIdea>[];
  final n = rnd() < 0.35 ? 3 : 2;
  while (ideas.length < n) {
    ideas.add(pool.removeAt(randInt(rnd, pool.length)));
  }
  ideas.sort((a, b) => a.index.compareTo(b.index));
  final keys = ideas.contains(EndlessIdea.keys) ? 1 + (rnd() < 0.5 ? 1 : 0) : 0;
  final oneways = ideas.contains(EndlessIdea.oneways) ? 1 + (rnd() < 0.5 ? 1 : 0) : 0;
  final portals = ideas.contains(EndlessIdea.portals);
  final crosses = ideas.contains(EndlessIdea.crosses);
  final prelock = ideas.contains(EndlessIdea.prelocks) ? 1 + (rnd() < 0.5 ? 1 : 0) : 0;
  final weight = keys + oneways + (portals ? 1.5 : 0) + (crosses ? 1 : 0) + prelock * 0.5;
  final grid = weight >= 3.5 || (portals && keys >= 2) || rnd() < 0.3 ? 8 : 7;
  // heavier blends run slower: never quicker than chapter 19 (0.75 s/tile)
  final speed = ((0.95 - 0.04 * weight) * 20).round() / 20;
  final (name, _) = endlessPaintingOf(c);
  final spec = ChapterSpec(
    grid: grid,
    speed: speed.clamp(0.75, 0.95),
    pool: crosses
        ? const [TileType.corner, TileType.straight, TileType.tee, TileType.cross]
        : const [TileType.corner, TileType.straight, TileType.tee],
    detours: true,
    keys: keys,
    oneways: oneways,
    portals: portals,
    prelock: prelock,
    painting: name,
    hints: ['A new blend: ${ideas.map((i) => i.label).join(' · ')}', 'Shortcuts are quicker, the long way has the stars'],
  );
  return _specs[c] = (spec, ideas);
}

// ===== H-1: GENERATED PAINTINGS =====
// Every endless chapter paints its own picture: one continuous line (the
// finale's route traces it, the gallery fills it in), from a family of
// curves with its own proportions, and a name.
const _adjectives = [
  'Amber', 'Quiet', 'Velvet', 'Silver', 'Morning', 'Ember', 'Hidden', 'Wandering', 'Sleepy', 'Lucky', //
  'Golden', 'Misty', 'Coral', 'Cosmic', 'Gentle', 'Bright', 'Secret', 'Dancing', 'Twilight', 'Spring', //
  'Paper', 'Honey', 'Moss', 'Starlit', 'Rain', 'Little', 'Painted', 'Drifting', 'Summer', 'Frosted',
];

typedef EndlessPainting = (String, List<(double, double)?>);

final Map<int, EndlessPainting> _paintings = {};

/// Chapter [c]'s generated painting (≥ 20): its name and its line.
EndlessPainting endlessPaintingOf(int c) => _paintings[c] ??= _paint(c);

List<(double, double)?> endlessPainting(int c) => endlessPaintingOf(c).$2;

EndlessPainting _paint(int c) {
  final rnd = mulberry32(52000021 + c * 7919);
  final adj = _adjectives[randInt(rnd, _adjectives.length)];
  final kind = randInt(rnd, 12);
  double r() => rnd();
  final pts = <(double, double)?>[];
  void polar(double Function(double t) rad, double turns, int n, {double phase = 0}) {
    for (var i = 0; i <= n; i++) {
      final t = turns * 2 * math.pi * i / n;
      final rr = rad(t);
      pts.add((rr * math.cos(t + phase), rr * math.sin(t + phase)));
    }
  }

  String noun;
  switch (kind) {
    case 0: // rose
      final k = [2, 3, 4, 5][randInt(rnd, 4)];
      polar((t) => math.cos(k * t).abs() * 0.5 + 0.05, 1, 140);
      noun = k == 4 ? 'Clover' : 'Rose';
    case 1: // spiral
      final turns = 2.0 + r();
      polar((t) => 0.05 + 0.45 * t / (turns * 2 * math.pi), turns, 160);
      noun = r() < 0.5 ? 'Spiral' : 'Shell';
    case 2: // star polygon
      final n = 5 + randInt(rnd, 4), inner = 0.38 + r() * 0.2;
      for (var i = 0; i <= n * 2; i++) {
        final a = -math.pi / 2 + i * math.pi / n, rr = i.isEven ? 0.5 : 0.5 * inner;
        pts.add((rr * math.cos(a), rr * math.sin(a)));
      }
      noun = 'Star';
    case 3: // lissajous
      final (a, b) = [(1, 2), (2, 3), (3, 2), (3, 4)][randInt(rnd, 4)];
      final d = r() * math.pi / 2;
      for (var i = 0; i <= 180; i++) {
        final t = 2 * math.pi * i / 180;
        pts.add((0.5 * math.sin(a * t + d), 0.45 * math.sin(b * t)));
      }
      noun = r() < 0.5 ? 'Ribbon' : 'Knot';
    case 4: // cardioid bloom
      polar((t) => 0.25 * (1 - math.cos(t)) + 0.04, 1, 120, phase: math.pi / 2);
      noun = 'Bloom';
    case 5: // wave
      final k = 2 + randInt(rnd, 3), amp = 0.2 + r() * 0.15;
      for (var i = 0; i <= 120; i++) {
        final x = -0.5 + i / 120;
        pts.add((x, amp * math.sin(k * math.pi * (x + 0.5))));
      }
      noun = r() < 0.5 ? 'Wave' : 'River';
    case 6: // ridge
      var x = -0.5;
      pts.add((x, 0.3));
      while (x < 0.5) {
        x += 0.12 + r() * 0.1;
        pts.add((math.min(x, 0.5), pts.length.isOdd ? -0.25 - r() * 0.2 : 0.2 + r() * 0.1));
      }
      noun = 'Ridge';
    case 7: // flower (epitrochoid)
      final petals = 4 + randInt(rnd, 4);
      for (var i = 0; i <= 200; i++) {
        final t = 2 * math.pi * i / 200;
        final rr = 0.32 + 0.16 * math.cos(petals * t);
        pts.add((rr * math.cos(t), rr * math.sin(t)));
      }
      noun = r() < 0.5 ? 'Flower' : 'Mandala';
    case 8: // lemniscate
      for (var i = 0; i <= 140; i++) {
        final t = 2 * math.pi * i / 140, s = 1 + math.sin(t) * math.sin(t);
        pts.add((0.5 * math.cos(t) / s, 0.5 * math.sin(t) * math.cos(t) / s));
      }
      noun = 'Loop';
    case 9: // crescent
      for (var i = 0; i <= 60; i++) {
        final a = math.pi / 2 + math.pi * i / 60;
        pts.add((0.45 * math.cos(a), 0.45 * math.sin(a)));
      }
      for (var i = 0; i <= 60; i++) {
        final a = 3 * math.pi / 2 - math.pi * i / 60;
        pts.add((-0.12 + 0.3 * math.cos(a), 0.45 * math.sin(a)));
      }
      noun = 'Moon';
    case 10: // leaf
      for (var i = 0; i <= 60; i++) {
        final t = math.pi * i / 60;
        pts.add((-0.5 + t / math.pi, 0.25 * math.sin(t)));
      }
      for (var i = 0; i <= 60; i++) {
        final t = math.pi * i / 60;
        pts.add((0.5 - t / math.pi, -0.25 * math.sin(t)));
      }
      noun = 'Leaf';
    default: // gem / polygon
      final n = 5 + randInt(rnd, 3);
      for (var i = 0; i <= n; i++) {
        final a = -math.pi / 2 + i * 2 * math.pi / n;
        pts.add((0.5 * math.cos(a), 0.5 * math.sin(a)));
      }
      noun = n == 6 ? 'Hive' : 'Gem';
  }
  return ('$adj $noun', pts);
}

// ===== H-1: A WHOLE CHAPTER =====
int endlessSeed(int c, int li, int attempt) => 61000033 + c * 15485863 + li * 7919 + attempt * 104729;

/// The 25 levels of endless chapter [c] (≥ 20) in map order: the 24 levels
/// easy → hard (rank of time pressure + rank of taps, as E-11), then the
/// finale. Pure (no table state): it runs on a background isolate.
List<LevelDef> generateEndlessChapter(int c) {
  assert(c >= kChapters.length && c < kCampaignChapters);
  final spec = endlessSpec(c);
  final levels = <LevelDef>[];
  for (var li = 0; li < kLevelsPerChapter - 1; li++) {
    levels.add(_level(c, li, spec) ?? _level(c, li, _calmer(spec)) ?? (throw StateError('endless chapter ${c + 1} level ${li + 1}')));
  }
  double pressureOf(LevelDef l) => l.par * 0.65 / (l.meta!.path.length * l.speed + 1.5);
  Map<LevelDef, int> rankBy(num Function(LevelDef) f) {
    final o = stableSorted(levels, (a, b) => f(a).compareTo(f(b)));
    return {for (var r = 0; r < o.length; r++) o[r]: r};
  }

  final rp = rankBy(pressureOf), rt = rankBy((l) => l.par);
  final ordered = stableSorted(levels, (a, b) {
    final x = (rp[a]! + rt[a]!).compareTo(rp[b]! + rt[b]!);
    return x != 0 ? x : pressureOf(a).compareTo(pressureOf(b));
  });
  return [...ordered, _finale(c, spec)];
}

LevelDef? _level(int c, int li, ChapterSpec spec) {
  for (var attempt = 0; attempt < 360; attempt++) {
    final relax = attempt > 180
        ? 3
        : attempt > 90
            ? 2
            : attempt > 30
                ? 1
                : 0;
    final def = tryGenerate(c, li, mulberry32(endlessSeed(c, li, attempt)), relax, null, c * kLevelsPerChapter + li, spec: spec);
    if (def != null && starFair(def)) return def;
  }
  return null;
}

/// A blend that would not make a level (very rare): drop its heaviest idea.
ChapterSpec _calmer(ChapterSpec s) => ChapterSpec(
      grid: 8,
      speed: math.min(0.95, s.speed + 0.05),
      pool: s.pool,
      detours: true,
      keys: math.min(s.keys, 1),
      oneways: math.min(s.oneways, 1),
      portals: s.portals && s.keys == 0,
      prelock: math.min(s.prelock, 1),
      painting: s.painting,
      hints: s.hints,
    );

LevelDef _finale(int c, ChapterSpec spec) {
  final li = kLevelsPerChapter - 1, index = c * kLevelsPerChapter + li;
  final g = spec.grid;
  for (final mode in const ['fill', 'fit']) {
    final pic = paintingCells(endlessPainting(c), g, mode);
    LevelDef? best;
    double bestScore = -1;
    var found = 0;
    for (var attempt = 0; attempt < 400 && found < 3; attempt++) {
      final relax = attempt > 200
          ? 3
          : attempt > 120
              ? 2
              : attempt > 40
                  ? 1
                  : 0;
      final def = tryGenerate(c, li, mulberry32(endlessSeed(c, 99, attempt)), relax, pic, index, spec: spec);
      if (def == null || !starFair(def)) continue;
      found++;
      final score = pictureScore(def, pic);
      if (best == null || score > bestScore) {
        best = def;
        bestScore = score;
      }
    }
    if (best != null) return withPicture(best, mode, bestScore);
  }
  // no picture route: a plain hardest level still closes the chapter
  return _level(c, li, spec) ?? _level(c, li, _calmer(spec))!;
}
