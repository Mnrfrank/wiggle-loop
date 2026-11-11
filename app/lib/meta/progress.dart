// ===== F-6: PLAYER PROGRESS =====
// Best stars per completed level, linear unlocks, owned/equipped skins and
// settings. Lives in memory for now; F-7 persists it (and adds a JSON
// round-trip test). Zen replays never touch it (v2 rule).
import '../levels/chapters.dart';
import 'skins.dart';

class CompleteResult {
  CompleteResult({required this.firstClear, required this.newBest, required this.chapterDone, this.newSkin});
  final bool firstClear, newBest, chapterDone; // chapterDone: this clear finished the chapter's painting
  final Skin? newSkin; // a star-unlocked skin earned by this clear
}

class Progress {
  /// Best stars per completed level (a key exists once the level is escaped).
  final Map<int, int> best = {};

  /// Levels 0..unlocked-1 are playable.
  int unlocked = 1;

  String skin = 'meadow';
  final Set<String> purchased = {};
  bool coached = false; // level-1 tap coach shown
  bool music = true, sound = true, haptics = true, reduceFx = false;

  int get totalStars => best.values.fold(0, (a, b) => a + b);
  bool isUnlocked(int i) => i < unlocked;
  bool isDone(int i) => best.containsKey(i);
  int starsOf(int i) => best[i] ?? 0;

  /// Levels completed in chapter [c] (0-based) = painting fragments revealed.
  int chapterDone(int c) {
    var n = 0;
    for (var i = c * kLevelsPerChapter; i < (c + 1) * kLevelsPerChapter; i++) {
      if (best.containsKey(i)) n++;
    }
    return n;
  }

  int chapterStars(int c) {
    var n = 0;
    for (var i = c * kLevelsPerChapter; i < (c + 1) * kLevelsPerChapter; i++) {
      n += best[i] ?? 0;
    }
    return n;
  }

  bool chapterUnlocked(int c) => isUnlocked(c * kLevelsPerChapter);

  /// First level the player hasn't completed yet (CONTINUE target).
  int get nextLevel {
    for (var i = 0; i < unlocked && i < kLevelCount; i++) {
      if (!best.containsKey(i)) return i;
    }
    return (unlocked - 1).clamp(0, kLevelCount - 1);
  }

  bool owns(Skin s) => s.premium ? purchased.contains(s.id) : totalStars >= s.stars;

  CompleteResult complete(int level, int stars) {
    final first = !best.containsKey(level);
    final prev = best[level] ?? -1;
    final ownedBefore = {for (final s in kSkins) if (owns(s)) s.id};
    final chapter = level ~/ kLevelsPerChapter;
    final doneBefore = chapterDone(chapter);
    if (stars > prev) best[level] = stars;
    unlocked = (level + 2).clamp(unlocked, kLevelCount);
    final gained = kSkins.where((s) => owns(s) && !ownedBefore.contains(s.id));
    return CompleteResult(
      firstClear: first,
      newBest: stars > prev,
      chapterDone: doneBefore < kLevelsPerChapter && chapterDone(chapter) == kLevelsPerChapter,
      newSkin: gained.isEmpty ? null : gained.first,
    );
  }
}
