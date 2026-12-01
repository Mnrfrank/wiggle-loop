// ===== F-6/F-7: PLAYER PROGRESS + SAVE =====
// Best stars per completed level, linear unlocks, owned/equipped skins and
// settings. Saved as JSON in shared_preferences under a versioned key (v2 was
// a clean reset in the web build; the Flutter app starts its own key).
// Zen replays never touch it (v2 rule).
import 'dart:math' as math;

import 'neon_save.dart';

import 'sky_mode.dart';
import 'zen.dart' show kZenPool;
import '../levels/campaign_order.dart';
import '../levels/chapters.dart';
import 'board_theme.dart';
import 'daily.dart';
import 'events.dart';
import 'pace.dart';
import 'skins.dart';

/// G-4: ambient loops (GameAudio.tracks) and the calmest one, 'Still'.
const kTrackCount = 4, kCalmTrack = 3;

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
  bool modeChosen = false;
  bool highRefresh = true; // E-6: 90/120 Hz where the phone has it // E-4: the player picked a pace before their first level
  bool music = true, sound = true, haptics = true, reduceFx = false;
  bool focus = false; // P-8: levels open in focus mode (the player's last choice)
  bool celebrate = true; // O-1: the trail party on every tile the snake crosses
  // Q-1: Slide Lab (beta only): its own stars per level and booster counts
  final Map<int, int> slideStars = {};
  final Map<String, int> slideBoost = {'hammer': 3, 'swap': 3, 'wand': 2};

  /// G-3: the board's look (a ready-made theme plus the player's own choices).
  final BoardStyle board = BoardStyle();
  int track = kCalmTrack; // ambient music track (0..kTrackCount-1); new players get 'Still'
  int musicLevel = 4, sfxLevel = 4; // C-3: volume steps 0..4 (0 % .. 100 %)

  // N-1: the switches and the volume dots tell one story: volume 0 is "off",
  // and switching on at volume 0 brings the sound back at a middle level
  void setMusicOn(bool v) {
    music = v;
    if (v && musicLevel == 0) musicLevel = 2;
  }

  void setSoundOn(bool v) {
    sound = v;
    if (v && sfxLevel == 0) sfxLevel = 2;
  }

  void setMusicLevel(int v) {
    musicLevel = v.clamp(0, 4);
    music = musicLevel > 0;
  }

  void setSfxLevel(int v) {
    sfxLevel = v.clamp(0, 4);
    sound = sfxLevel > 0;
  }
  bool adsRemoved = false; // 'Remove Ads' purchase
  int wins = 0; // campaign escapes (interstitial cadence)
  int hints = 3; // free hints to start; more from rewarded videos or the hint pack
  final DailyLog daily = DailyLog(); // F-10: daily puzzle records + streak

  /// F-11: best escape time (ms) and best speed medal (Medal.index) per level.
  final Map<int, int> bestMs = {}, medal = {};

  /// F-12: power-ups already explained to the player (by name).
  final Set<String> seen = {};

  /// D-1: the game mode (Easy / Normal / Hard) and the player's recent levels
  /// (true = escaped at the first try), which the adaptive pace reads.
  GameMode mode = GameMode.normal;
  final List<bool> recent = [];

  void noteOutcome(bool firstTry) {
    recent.add(firstTry);
    if (recent.length > 12) recent.removeAt(0);
  }

  /// C-4: Zen pool levels (0..999) finished in Zen, and the size filter (0 = any).
  final Set<int> zenPlayed = {};
  int zenSize = 0;
  SkyMode sky = SkyMode.calm; // E-2: the background choice
  String textures = 'auto'; // R-1: texture detail (TextureChoice name)
  final NeonSave neon = NeonSave(); // S-1: the new design's own records + choices (beta)

  /// F-13: chapters (0-based) whose boss race was won.
  final Set<int> trophies = {};

  // ===== H-2: FRESH LEVELS =====
  /// Fresh levels: every campaign level gets a new layout each time it is
  /// opened; its stars are then the LATEST result there (the total can fall).
  bool fresh = false;

  /// Layouts drawn so far (each draw is a new seed, across sessions too).
  int freshDraw = 0;

  /// Star skins claimed for good: one stays yours even if fresh levels later
  /// take the total below its price. With fresh levels off the total never
  /// falls, so every skin reached is kept at once.
  final Set<String> keptSkins = {};

  /// F-14: best stars per event level ('event.season.i') and event skins won.
  final Map<String, int> eventBest = {};
  final Set<String> eventSkins = {};

  /// N-1: store purchase ids already granted (a purchase the store redelivers
  /// after the app closed mid-grant gives nothing twice); the latest 200.
  final Set<String> grantedPurchases = {};

  static const String saveKey = 'wiggle2.progress.v1';

  /// E-11: the campaign order the records are kept in (absent = before E-11).
  static const int kOrderVersion = 2;

  Map<String, Object> toJson() => {
        'v': 1,
        'order': kOrderVersion, // E-11: records are kept by map slot of the easy → hard order
        'best': {for (final e in best.entries) '${e.key}': e.value},
        'unlocked': unlocked,
        'skin': skin,
        'purchased': purchased.toList(),
        'coached': coached,
        'modeChosen': modeChosen,
        'highRefresh': highRefresh,
        'music': music,
        'sound': sound,
        'haptics': haptics,
        'reduceFx': reduceFx,
        'focus': focus,
        'celebrate': celebrate,
        'board': board.toJson(),
        'track': track,
        'musicLevel': musicLevel,
        'sfxLevel': sfxLevel,
        'adsRemoved': adsRemoved,
        'wins': wins,
        'hints': hints,
        'daily': daily.toJson(),
        'bestMs': {for (final e in bestMs.entries) '${e.key}': e.value},
        'medal': {for (final e in medal.entries) '${e.key}': e.value},
        'seen': seen.toList(),
        'zenPlayed': zenPlayed.toList(),
        'mode': mode.name,
        'sky': sky.name,
        'textures': textures,
        'neon': neon.toJson(),
        'recent': [for (final r in recent) r ? 1 : 0],
        'zenSize': zenSize,
        'trophies': trophies.toList(),
        'eventBest': eventBest,
        'eventSkins': eventSkins.toList(),
        'fresh': fresh,
        'freshDraw': freshDraw,
        'keptSkins': keptSkins.toList(),
        'grantedTx': grantedPurchases.toList(),
        'slideStars': {for (final e in slideStars.entries) '${e.key}': e.value},
        'slideBoost': slideBoost,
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
          if (i != null && i >= 0 && i < kCampaignLevels && s is num) p.best[i] = s.toInt().clamp(0, 3);
        }
      }
      final u = j['unlocked'];
      if (u is num) p.unlocked = u.toInt().clamp(1, kCampaignLevels);
      if (j['skin'] is String) p.skin = j['skin'] as String;
      final pu = j['purchased'];
      if (pu is List) p.purchased.addAll(pu.whereType<String>());
      bool flag(String k, bool d) => j[k] is bool ? j[k] as bool : d;
      p.coached = flag('coached', false);
      p.modeChosen = flag('modeChosen', false);
      p.highRefresh = flag('highRefresh', true);
      p.music = flag('music', true);
      p.sound = flag('sound', true);
      p.haptics = flag('haptics', true);
      p.reduceFx = flag('reduceFx', false);
      p.focus = flag('focus', false);
      p.celebrate = flag('celebrate', true);
      final ss = j['slideStars'];
      if (ss is Map) {
        for (final e in ss.entries) {
          final k = int.tryParse('${e.key}'), v = e.value;
          if (k != null && k > 0 && v is num) p.slideStars[k] = v.toInt().clamp(0, 3);
        }
      }
      final sb = j['slideBoost'];
      if (sb is Map) {
        for (final e in sb.entries) {
          if (e.key is String && e.value is num) p.slideBoost[e.key as String] = (e.value as num).toInt().clamp(0, 999);
        }
      }
      p.board.copyFrom(BoardStyle.fromJson(j['board']));
      p.adsRemoved = flag('adsRemoved', false);
      if (j['track'] is num) p.track = (j['track'] as num).toInt().clamp(0, kTrackCount - 1);
      if (j['musicLevel'] is num) p.musicLevel = (j['musicLevel'] as num).toInt().clamp(0, 4);
      if (j['sfxLevel'] is num) p.sfxLevel = (j['sfxLevel'] as num).toInt().clamp(0, 4);
      if (j['wins'] is num) p.wins = math.max(0, (j['wins'] as num).toInt()); // E-9
      if (j['hints'] is num) p.hints = (j['hints'] as num).toInt().clamp(0, 9999);
      p.daily.readJson(j['daily']);
      void ints(Object? m, Map<int, int> into, int hi) {
        if (m is! Map) return;
        for (final e in m.entries) {
          final i = int.tryParse('${e.key}'), v = e.value;
          if (i != null && i >= 0 && i < kCampaignLevels && v is num) into[i] = v.toInt().clamp(0, hi);
        }
      }

      ints(j['bestMs'], p.bestMs, 1 << 30);
      ints(j['medal'], p.medal, 3);
      final sn = j['seen'];
      if (sn is List) p.seen.addAll(sn.whereType<String>());
      p.sky = SkyMode.values.where((m) => m.name == j['sky']).firstOrNull ?? SkyMode.calm;
      p.textures = j['textures'] is String ? j['textures'] as String : 'auto';
      p.neon.copyFrom(NeonSave.fromJson(j['neon']));
      p.mode = GameMode.values.where((m) => m.name == j['mode']).firstOrNull ?? GameMode.normal;
      final rc = j['recent'];
      if (rc is List) p.recent.addAll(rc.whereType<num>().map((n) => n != 0).take(12));
      final zp = j['zenPlayed'];
      if (zp is List) p.zenPlayed.addAll(zp.whereType<num>().map((n) => n.toInt()).where((i) => i >= 0 && i < kZenPool)); // E-9: the pool's real size
      if (j['zenSize'] is num) p.zenSize = const [0, 5, 6, 7, 8].contains((j['zenSize'] as num).toInt()) ? (j['zenSize'] as num).toInt() : 0;
      final tr = j['trophies'];
      if (tr is List) p.trophies.addAll(tr.whereType<num>().map((n) => n.toInt()).where((c) => c >= 0 && c < kCampaignChapters));
      final eb = j['eventBest'];
      if (eb is Map) {
        for (final e in eb.entries) {
          if (e.value is num) p.eventBest['${e.key}'] = (e.value as num).toInt().clamp(0, 3);
        }
      }
      final es = j['eventSkins'];
      if (es is List) p.eventSkins.addAll(es.whereType<String>());
      p.fresh = flag('fresh', false);
      if (j['freshDraw'] is num) p.freshDraw = math.max(0, (j['freshDraw'] as num).toInt());
      final ks = j['keptSkins'];
      if (ks is List) p.keptSkins.addAll(ks.whereType<String>().where((id) => kSkins.any((s) => s.id == id && !s.premium && s.event == null)));
      final gt = j['grantedTx'];
      if (gt is List) p.grantedPurchases.addAll(gt.whereType<String>().take(200));
    } catch (_) {
      // keep whatever parsed so far
    }
    if (j['order'] != kOrderVersion) p._toEasyToHardOrder();
    p.keepEarnedSkins();
    // N-1: a worn skin that isn't the player's (an unknown id, a partial or
    // edited save) falls back to the first skin
    final worn = kSkins.where((s) => s.id == p.skin).firstOrNull;
    if (worn == null || !p.owns(worn)) p.skin = kSkins.first.id;
    return p;
  }

  // ===== E-11: EASY → MEDIUM → HARD (save migration) =====
  /// Saves before E-11 kept every record by the generated level's index; the
  /// chapters now show their levels easy → hard, so each record moves with
  /// its level to its new slot (stars, best time, medal, Zen played). Every
  /// slot holding a level already cleared stays open; a level not yet cleared
  /// that moved below them stays open on the map.
  void _toEasyToHardOrder() {
    Map<int, int> moved(Map<int, int> m) => {for (final e in m.entries) e.key < kLevelCount ? kCampaignSlot[e.key] : e.key: e.value};
    final b = moved(best), t = moved(bestMs), md = moved(medal);
    best
      ..clear()
      ..addAll(b);
    bestMs
      ..clear()
      ..addAll(t);
    medal
      ..clear()
      ..addAll(md);
    final z = {for (final i in zenPlayed) i < kLevelCount ? kCampaignSlot[i] : i};
    zenPlayed
      ..clear()
      ..addAll(z);
    for (final i in best.keys) {
      unlocked = math.max(unlocked, math.min(kCampaignLevels, i + 1));
    }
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
    modeChosen = o.modeChosen;
    highRefresh = o.highRefresh;
    music = o.music;
    sound = o.sound;
    haptics = o.haptics;
    reduceFx = o.reduceFx;
    focus = o.focus;
    celebrate = o.celebrate;
    slideStars
      ..clear()
      ..addAll(o.slideStars);
    slideBoost
      ..clear()
      ..addAll(o.slideBoost);
    board.copyFrom(o.board);
    track = o.track;
    musicLevel = o.musicLevel;
    sfxLevel = o.sfxLevel;
    adsRemoved = o.adsRemoved;
    wins = o.wins;
    hints = o.hints;
    daily.copyFrom(o.daily);
    bestMs
      ..clear()
      ..addAll(o.bestMs);
    medal
      ..clear()
      ..addAll(o.medal);
    zenPlayed
      ..clear()
      ..addAll(o.zenPlayed);
    zenSize = o.zenSize;
    sky = o.sky;
    textures = o.textures;
    neon.copyFrom(o.neon);
    mode = o.mode;
    recent
      ..clear()
      ..addAll(o.recent);
    seen
      ..clear()
      ..addAll(o.seen);
    trophies
      ..clear()
      ..addAll(o.trophies);
    eventBest
      ..clear()
      ..addAll(o.eventBest);
    eventSkins
      ..clear()
      ..addAll(o.eventSkins);
    fresh = o.fresh;
    freshDraw = o.freshDraw;
    keptSkins
      ..clear()
      ..addAll(o.keptSkins);
    grantedPurchases
      ..clear()
      ..addAll(o.grantedPurchases);
  }

  // ===== N-1: RESET PROGRESS =====
  /// Settings → Reset progress: every level, star, medal, trophy, streak and
  /// record goes; what was BOUGHT stays (Remove Ads, premium skins, hints and
  /// the purchase records), and so do the settings, the board look and the
  /// seasonal skins already won.
  void resetProgress() {
    final keep = Progress()
      ..purchased.addAll(purchased)
      ..adsRemoved = adsRemoved
      ..hints = math.max(3, hints)
      ..grantedPurchases.addAll(grantedPurchases)
      ..music = music
      ..sound = sound
      ..haptics = haptics
      ..reduceFx = reduceFx
      ..focus = focus
      ..celebrate = celebrate
      ..highRefresh = highRefresh
      ..track = track
      ..musicLevel = musicLevel
      ..sfxLevel = sfxLevel
      ..sky = sky
      ..textures = textures
      ..mode = mode
      ..modeChosen = modeChosen
      ..fresh = fresh
      ..freshDraw = freshDraw // seeds stay new
      ..zenSize = zenSize;
    keep.board.copyFrom(board);
    keep.neon
      ..hapticLevel = neon.hapticLevel // S-1: the design's choices stay (XP starts again)
      ..neonUi = neon.neonUi
      ..zenRules.addAll(neon.zenRules);
    keep.eventSkins.addAll(eventSkins); // a season's skin can't be won again until next year
    if (purchased.contains(skin) || eventSkins.contains(skin)) keep.skin = skin;
    copyFrom(keep);
  }

  /// F-14: event levels done this season.
  int eventDone(GameEvent e, int season) {
    var n = 0;
    for (var i = 0; i < kEventLevels; i++) {
      if (eventBest.containsKey(eventKey(e, season, i))) n++;
    }
    return n;
  }

  /// Records an event level clear; returns the skin newly won (all 10 done).
  Skin? completeEvent(GameEvent e, int season, int i, int stars) {
    final k = eventKey(e, season, i);
    eventBest[k] = (eventBest[k] ?? -1) < stars ? stars : eventBest[k]!;
    if (eventDone(e, season) == kEventLevels && eventSkins.add(e.skin)) return skinById(e.skin);
    return null;
  }

  /// F-11: records an escape time; returns (new best time?, medal improved?).
  (bool, bool) recordRun(int level, int ms, int medalIndex) {
    final faster = ms < (bestMs[level] ?? 1 << 30);
    if (faster) bestMs[level] = ms;
    final better = medalIndex > (medal[level] ?? 0);
    if (better) medal[level] = medalIndex;
    return (faster, better);
  }

  /// Medals won in total (gold, silver, bronze).
  (int, int, int) get medalCount {
    var g = 0, s = 0, b = 0;
    for (final m in medal.values) {
      if (m == 3) g++;
      if (m == 2) s++;
      if (m == 1) b++;
    }
    return (g, s, b);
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

  /// The level to play next (PLAY / CONTINUE target): the furthest open level
  /// while it isn't cleared — N-1: a level skipped (or left) further back no
  /// longer pulls PLAY, the map and the sky back to it; once the furthest is
  /// cleared too (the end of the campaign), the first one still unfinished.
  int get nextLevel {
    final front = (unlocked - 1).clamp(0, kCampaignLevels - 1);
    if (!best.containsKey(front)) return front;
    for (var i = 0; i < unlocked && i < kCampaignLevels; i++) {
      if (!best.containsKey(i)) return i;
    }
    return front;
  }

  /// F-10: the daily puzzle opens after [kDailyUnlockAfter] campaign clears.
  bool get dailyOpen => best.length >= kDailyUnlockAfter;

  bool owns(Skin s) => s.event != null
      ? eventSkins.contains(s.id)
      : s.premium
          ? purchased.contains(s.id)
          : keptSkins.contains(s.id) || totalStars >= s.stars;

  /// H-2: a star skin reached but not claimed yet (fresh levels on: claim it
  /// before the total changes, or it waits for the stars again).
  bool canClaim(Skin s) => !s.premium && s.event == null && s.stars > 0 && !keptSkins.contains(s.id) && totalStars >= s.stars;

  /// Claims star skin [s] for good (equipping it claims it too).
  void claim(Skin s) {
    if (canClaim(s)) keptSkins.add(s.id);
  }

  /// With fresh levels off (and the skin being worn) a reached skin is kept at once.
  void keepEarnedSkins() {
    for (final s in kSkins) {
      if (canClaim(s) && (!fresh || s.id == skin)) keptSkins.add(s.id);
    }
  }

  /// [latest]: a fresh layout was played — its stars replace the slot's
  /// (more or fewer); otherwise the best result stays.
  CompleteResult complete(int level, int stars, {bool latest = false}) {
    final first = !best.containsKey(level);
    final prev = best[level] ?? -1;
    final ownedBefore = {for (final s in kSkins) if (owns(s)) s.id};
    final chapter = level ~/ kLevelsPerChapter;
    final doneBefore = chapterDone(chapter);
    if (stars > prev || latest) best[level] = stars;
    unlocked = math.min(kCampaignLevels, math.max(unlocked, level + 2)); // E-9: clamp() threw if unlocked > the campaign
    keepEarnedSkins();
    final gained = kSkins.where((s) => owns(s) && !ownedBefore.contains(s.id));
    return CompleteResult(
      firstClear: first,
      newBest: stars > prev,
      chapterDone: doneBefore < kLevelsPerChapter && chapterDone(chapter) == kLevelsPerChapter,
      newSkin: gained.isEmpty ? null : gained.first,
    );
  }
}
