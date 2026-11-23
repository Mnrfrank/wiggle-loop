// ===== H-2: FRESH LEVELS =====
// With Settings → Levels → Fresh levels on, every campaign slot gets a NEW
// layout each time the player opens it (from the map, with NEXT, or with
// Restart; a retry after a trap and a step back keep the board). A fresh
// layout is made with the slot's own chapter rules and grid, and from a few
// fair candidates (real 0/1/2/3★ routes, `starFair`) the one closest to the
// slot's own level in time pressure + taps wins — so every slot keeps its
// place in its chapter's easy → medium → hard climb. Finales trace their
// chapter painting again. Own seed space; attempt COUNTS, never time.
//
// Pure (no table state): runs on a background isolate.
import 'dart:math' as math;

import '../board/level_def.dart';
import 'chapters.dart';
import 'endless.dart' show chapterSpec;
import 'generator.dart';
import 'rng.dart';

/// What a fresh layout has to match: the slot's own level.
class FreshAsk {
  const FreshAsk({
    required this.slot,
    required this.draw,
    required this.grid,
    required this.index,
    required this.pressure,
    required this.par,
    this.picture,
  });

  /// Map slot (chapter = slot ~/ 25) and the player's draw number.
  final int slot, draw;

  /// The reference level's grid (its little twin's for a little board), its
  /// level index, time pressure and taps.
  final int grid, index, par;
  final double pressure;

  /// The chapter painting for a finale (null: an ordinary level).
  final List<(double, double)?>? picture;

  static FreshAsk of(LevelDef ref, int slot, int draw, {List<(double, double)?>? picture}) => FreshAsk(
        slot: slot,
        draw: draw,
        grid: ref.grid,
        index: ref.index,
        pressure: freshPressure(ref),
        par: ref.par,
        picture: ref.meta?.picture == true ? picture : null,
      );
}

/// The time-pressure proxy E-11 orders the chapters by.
double freshPressure(LevelDef l) => l.par * 0.65 / (l.meta!.path.length * l.speed + 1.5);

int freshSeed(int slot, int draw, int attempt) => 97000049 + slot * 15485863 + draw * 2654435 + attempt * 7919;

/// A fresh layout for [a], or null when none could be made in the attempt
/// budget (the slot then plays its own level this time).
LevelDef? generateFresh(FreshAsk a) {
  final c = a.slot ~/ kLevelsPerChapter, li = a.slot % kLevelsPerChapter;
  if (c >= kCampaignChapters) return null;
  final spec = chapterSpec(c);
  final small = a.grid < spec.grid;
  if (a.picture != null) return _finale(a, c, li, spec);
  // little boards are hard to make fair: more attempts, fewer candidates
  final budget = small ? 1500 : 320, want = small ? 3 : 6;
  final found = <LevelDef>[];
  for (var attempt = 0; attempt < budget && found.length < want; attempt++) {
    final f = attempt / budget;
    final relax = f > 0.6
        ? 3
        : f > 0.35
            ? 2
            : f > 0.12
                ? 1
                : 0;
    final def = tryGenerate(c, li, mulberry32(freshSeed(a.slot, a.draw, attempt)), relax, null, a.index, grid: a.grid, spec: spec);
    if (def != null && starFair(def)) found.add(def);
  }
  if (found.isEmpty) return null;
  // closest to the slot's own level: same place on the easy → hard climb
  double off(LevelDef l) => (math.log(freshPressure(l) / a.pressure)).abs() + (math.log(math.max(1, l.par) / math.max(1, a.par))).abs();
  return stableSorted(found, (x, y) => off(x).compareTo(off(y))).first;
}

LevelDef? _finale(FreshAsk a, int c, int li, ChapterSpec spec) {
  for (final mode in const ['fill', 'fit']) {
    final pic = paintingCells(a.picture!, a.grid, mode);
    LevelDef? best;
    double bestScore = -1;
    var found = 0;
    for (var attempt = 0; attempt < 300 && found < 2; attempt++) {
      final relax = attempt > 150
          ? 3
          : attempt > 90
              ? 2
              : attempt > 30
                  ? 1
                  : 0;
      final def = tryGenerate(c, li, mulberry32(freshSeed(a.slot, a.draw, 5000 + attempt)), relax, pic, a.index, grid: a.grid, spec: spec);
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
  return null; // the chapter's own finale plays this time
}
