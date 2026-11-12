// ===== F-6/F-7: PLAYER PROGRESS + SAVE =====
// Best stars per completed level, linear unlocks, owned/equipped skins and
// settings. Saved as JSON in shared_preferences under a versioned key (v2 was
// a clean reset in the web build; the Flutter app starts its own key).
// Zen replays never touch it (v2 rule).
import '../levels/chapters.dart';
import 'daily.dart';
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
  int track = 0; // ambient music track (0..2)
  bool adsRemoved = false; // 'Remove Ads' purchase
  int wins = 0; // campaign escapes (interstitial cadence)
  int hints = 3; // free hints to start; more from rewarded videos or the hint pack
  final DailyLog daily = DailyLog(); // F-10: daily puzzle records + streak

  static const String saveKey = 'wiggle2.progress.v1';

  Map<String, Object> toJson() => {
        'v': 1,
        'best': {for (final e in best.entries) '${e.key}': e.value},
        'unlocked': unlocked,
        'skin': skin,
        'purchased': purchased.toList(),
        'coached': coached,
        'music': music,
        'sound': sound,
        'haptics': haptics,
        'reduceFx': reduceFx,
        'track': track,
        'adsRemoved': adsRemoved,
        'wins': wins,
        'hints': hints,
        'daily': daily.toJson(),
      };

  /// Restores from [j]; anything missing or malformed keeps its default (a
  /// corrupt save must never crash the game).
  static Progress fromJson(Map<String, dynamic> j) {
    final p = Progress();
    try {
      final b = j['best'];
      if (b is Map) {
        for (final e in b.entries) {
          final i = int.tryParse('${e.key}'), s = e.value;
          if (i != null && i >= 0 && i < kLevelCount && s is num) p.best[i] = s.toInt().clamp(0, 3);
        }
      }
      final u = j['unlocked'];
      if (u is num) p.unlocked = u.toInt().clamp(1, kLevelCount);
      if (j['skin'] is String) p.skin = j['skin'] as String;
      final pu = j['purchased'];
      if (pu is List) p.purchased.addAll(pu.whereType<String>());
      bool flag(String k, bool d) => j[k] is bool ? j[k] as bool : d;
      p.coached = flag('coached', false);
      p.music = flag('music', true);
      p.sound = flag('sound', true);
      p.haptics = flag('haptics', true);
      p.reduceFx = flag('reduceFx', false);
      p.adsRemoved = flag('adsRemoved', false);
      if (j['track'] is num) p.track = (j['track'] as num).toInt().clamp(0, 2);
      if (j['wins'] is num) p.wins = (j['wins'] as num).toInt();
      if (j['hints'] is num) p.hints = (j['hints'] as num).toInt().clamp(0, 9999);
      p.daily.readJson(j['daily']);
    } catch (_) {
      // keep whatever parsed so far
    }
    return p;
  }

  void copyFrom(Progress o) {
    best
      ..clear()
      ..addAll(o.best);
    unlocked = o.unlocked;
    skin = o.skin;
    purchased
      ..clear()
      ..addAll(o.purchased);
    coached = o.coached;
    music = o.music;
    sound = o.sound;
    haptics = o.haptics;
    reduceFx = o.reduceFx;
    track = o.track;
    adsRemoved = o.adsRemoved;
    wins = o.wins;
    hints = o.hints;
    daily.copyFrom(o.daily);
  }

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

  /// F-10: the daily puzzle opens after [kDailyUnlockAfter] campaign clears.
  bool get dailyOpen => best.length >= kDailyUnlockAfter;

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
