// ===== C-4: ZEN =====
// Zen is free play: every level is open, a random one each time, from a pool
// of 1000 — the 500 campaign levels plus 500 Zen-only levels made here from
// their own seed space (Zen level k follows chapter k ~/ 25's rules, so every
// idea of the ladder shows up; identical on every device, battery-tested).
// The snake follows the player's track and never fails (E-12); no stars, no timer, no unlocks.
import 'dart:math' as math;

import '../levels/chapters.dart' show kChapters, kLevelCount, kLevelsPerChapter;

const int kZenLevels = 500;

/// Every level Zen can play: campaign 0..499, then Zen-only 500..999.
const int kZenPool = kLevelCount + kZenLevels;

/// Seed for Zen-only level [k] (0..499), generation attempt [attempt].
int zenSeed(int k, int attempt) => 7000003 + k * 7919 + attempt * 104729;

/// LevelDef index of Zen-only level [k] (logs / power-up seeds only; never progress).
int zenIndex(int k) => 300000 + k;

/// The chapter rules Zen-only level [k] is made with.
int zenChapter(int k) => (k ~/ kLevelsPerChapter).clamp(0, kChapters.length - 1);

/// The grid size of any pool level (campaign or Zen-only), without generating it.
int zenGrid(int i) => kChapters[i < kLevelCount ? i ~/ kLevelsPerChapter : zenChapter(i - kLevelCount)].grid;

/// S-1: the ideas pool level [i] is made with ('tees', 'portals', 'keys', 'oneways').
Set<String> zenIdeas(int i) {
  final c = i < kLevelCount ? i ~/ kLevelsPerChapter : zenChapter(i - kLevelCount);
  final s = kChapters[c];
  return {
    if (c >= 1) 'tees', // shortcut tees arrive in chapter 2
    if (s.portals) 'portals',
    if (s.keys > 0) 'keys',
    if (s.oneways > 0) 'oneways',
  };
}

/// A random pool level, preferring ones not yet finished in Zen; [grid] keeps
/// only that board size (null = any); never the one just played if avoidable.
int pickZen(math.Random rnd, {int? grid, Set<int> played = const {}, int? not, Set<String> off = const {}}) {
  var all = [for (var i = 0; i < kZenPool; i++) if (grid == null || zenGrid(i) == grid) i];
  // S-1: the practice room's element switches leave out levels with those ideas
  if (off.isNotEmpty) {
    final kept = [for (final i in all) if (!zenIdeas(i).any(off.contains)) i];
    if (kept.isNotEmpty) all = kept;
  }
  final fresh = [for (final i in all) if (!played.contains(i) && i != not) i];
  final from = fresh.isNotEmpty ? fresh : [for (final i in all) if (i != not) i];
  return (from.isEmpty ? all : from)[rnd.nextInt((from.isEmpty ? all : from).length)];
}
