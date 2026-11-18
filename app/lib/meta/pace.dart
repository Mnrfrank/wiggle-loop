// ===== D-1: PACE — easy, medium, hard, and a game that adapts =====
// The 500 campaign levels can't change (they are pinned to the web build), so
// the difficulty is shaped by the snake's PACE instead, the way puzzle games
// shape a level map:
//
//  * A designed curve per chapter (kPaceShape): a gentle opening, a gradual
//    climb, three Hard spikes (levels 11, 17, 23) each followed by a breather,
//    then the boss finale. Measured time pressure (taps × 0.65 s ÷ (travel +
//    grace), the V2-6 model) varied randomly inside a chapter — some opened
//    with their hardest level. Each level now runs at the speed that puts it
//    on the curve: in Normal the snake is only ever SLOWED (never faster than
//    the chapter speed, never below 72 % of it), so every verified battery
//    still holds; a level easier than its slot simply stays as it is.
//  * Tiers (Easy / Medium / Hard / Boss) from the resulting pressure, ranked
//    inside each chapter: shown on the map and the level title.
//  * Game mode (Settings): Easy (a calmer snake, ×0.82, more help), Normal,
//    Hard (×1.12, no help). The 1.5 s grace bump is the same in every mode
//    (a rule that never breaks); a closed route always wins at any speed.
//  * Adapting to the player: each failed attempt at a level eases the snake a
//    little more on the next try (Normal ×0.92 / 0.85 / 0.78; Easy deeper),
//    and a rough patch (most of the last 8 levels needed retries) eases every
//    level a touch until the player is cruising again.
// Pure (no Flame), tested in test/pace_test.dart.
import 'dart:math' as math;

import '../levels/chapters.dart' show kLevelCount, kLevelsPerChapter;
import '../levels/pace_table.dart';

enum GameMode {
  easy('Easy', 'a calmer snake and more help'),
  normal('Medium', 'the designed pace, help when you need it'), // E-4: shown as Medium (the owner's word); saved as 'normal'
  hard('Hard', 'a quicker snake, no help');

  const GameMode(this.label, this.blurb);
  final String label, blurb;
}

enum Tier {
  easy('Easy'),
  medium('Medium'),
  hard('Hard'),
  boss('Boss');

  const Tier(this.label);
  final String label;
}

/// The chapter curve: target pressure per level position, × the chapter's
/// median. Hard spikes at 11, 17, 23 (index 10, 16, 22), each followed by a breather.
const List<double> kPaceShape = [
  0.70, 0.75, 0.80, 0.78, 0.85, //
  0.90, 0.95, 0.85, 0.98, 1.02, //
  1.12, 0.86, 0.95, 1.00, 1.05, //
  1.10, 1.16, 0.88, 1.00, 1.05, //
  1.08, 1.14, 1.20, 0.90, 1.00, // the last is the boss finale (kept as made)
];

const double kMinPace = 0.72, kHardPace = 1.12, kEasyPace = 0.82;

/// The calmest a level's designed pace may make it (time pressure).
const double kFloorPressure = 0.32;

/// Time pressure of a level run at [scale] × its chapter speed (V2-6 model).
double pressure(int taps, double travel, [double scale = 1]) => taps * 0.65 / (travel / scale + 1.5);

class Pace {
  Pace._();

  static final List<double> _median = [
    for (var c = 0; c < kLevelCount ~/ kLevelsPerChapter; c++) _medianOf(c),
  ];

  static double _medianOf(int c) {
    final p = [
      for (var k = 0; k < kLevelsPerChapter; k++) pressure(kLevelEffort[c * kLevelsPerChapter + k].$1, kLevelEffort[c * kLevelsPerChapter + k].$2),
    ]..sort();
    return (p[p.length ~/ 2] + p[(p.length - 1) ~/ 2]) / 2;
  }

  static final List<double> _curve = [for (var i = 0; i < kLevelCount; i++) _curveScale(i)];

  static double _curveScale(int i) {
    final k = i % kLevelsPerChapter;
    if (k == kLevelsPerChapter - 1) return 1; // the boss finale stays as made
    final (taps, travel) = kLevelEffort[i];
    // never calmer than kFloorPressure: the first chapters are gentle already, an
    // even slower snake would only drag
    final target = math.max(kFloorPressure, _median[i ~/ kLevelsPerChapter] * kPaceShape[k]);
    if (pressure(taps, travel) <= target) return 1; // already gentle enough: never faster
    final need = taps * 0.65 / target - 1.5; // travel time that would give the target
    return need <= 0 ? kMinPace : (travel / need).clamp(kMinPace, 1.0);
  }

  /// The designed (Normal mode) speed scale of campaign level [i]: ≤ 1.
  static double curve(int i) => _curve[i];

  /// Pressure of campaign level [i] at its designed pace.
  static double designed(int i) => pressure(kLevelEffort[i].$1, kLevelEffort[i].$2, _curve[i]);

  static final List<Tier> _tiers = [for (var c = 0; c < kLevelCount ~/ kLevelsPerChapter; c++) ..._chapterTiers(c)];

  static List<Tier> _chapterTiers(int c) {
    final first = c * kLevelsPerChapter;
    final order = [for (var k = 0; k < kLevelsPerChapter - 1; k++) k]
      ..sort((a, b) => designed(first + a).compareTo(designed(first + b)));
    final tiers = List<Tier>.filled(kLevelsPerChapter, Tier.medium);
    for (var r = 0; r < order.length; r++) {
      tiers[order[r]] = r < 9 ? Tier.easy : r >= order.length - 5 ? Tier.hard : Tier.medium;
    }
    tiers[kLevelsPerChapter - 1] = Tier.boss;
    return tiers;
  }

  /// How hard campaign level [i] plays at its designed pace, ranked in its chapter.
  static Tier tier(int i) => _tiers[i];

  // ===== E-3: LITTLE BOARDS =====
  /// Whether campaign level [i] plays as its little-board twin in [mode]:
  /// Easy mode for its Easy and Medium slots, Normal for the Easy slots,
  /// Hard never (the original boards).
  static bool little(GameMode mode, int i) {
    if (i % kLevelsPerChapter == kLevelsPerChapter - 1) return false;
    final t = tier(i);
    return switch (mode) {
      GameMode.easy => t == Tier.easy || t == Tier.medium,
      GameMode.normal => t == Tier.easy,
      GameMode.hard => false,
    };
  }

  /// The designed pace of a little twin of slot [i] with [taps] / [travel]:
  /// never more pressure than the slot's own designed pace (a small board
  /// with a fast late-chapter snake could otherwise be the harder one), never
  /// faster than the chapter speed.
  static double littleCurve(int i, int taps, double travel) {
    final target = designed(i);
    if (pressure(taps, travel) <= target) return 1;
    final need = taps * 0.65 / target - 1.5;
    return need <= 0 ? kLittleMin : (travel / need).clamp(kLittleMin, 1.0);
  }

  static const double kLittleMin = 0.5;

  /// The speed scale to play with right now.
  /// [campaign]: the campaign level (null for the daily, events: they keep
  /// their made pace); [failsHere]: failed attempts at this level in a row;
  /// [recent]: the player's last outcomes (true = escaped at the first try).
  /// [base]: the designed scale to start from instead of the campaign curve
  /// (E-3: a little twin's own littleCurve).
  static double scale({required GameMode mode, int? campaign, int failsHere = 0, List<bool> recent = const [], double? base}) {
    var s = base ?? (campaign == null ? 1.0 : curve(campaign));
    switch (mode) {
      case GameMode.hard:
        return math.min(kHardPace, s * kHardPace); // no help in Hard
      case GameMode.easy:
        s *= kEasyPace;
      case GameMode.normal:
        break;
    }
    s *= assist(mode, failsHere, recent);
    final m = base == null ? kMinPace : kLittleMin; // the original levels keep their floor exactly
    return math.max(mode == GameMode.easy ? m * kEasyPace : m * 0.85, s);
  }

  /// The adaptive help: 1 = none, lower = a calmer snake.
  static double assist(GameMode mode, int failsHere, List<bool> recent) {
    if (mode == GameMode.hard) return 1;
    final steps = mode == GameMode.easy ? const [1.0, 0.88, 0.78, 0.7] : const [1.0, 0.92, 0.85, 0.78];
    var a = steps[math.min(failsHere, steps.length - 1)];
    final last = recent.length > 8 ? recent.sublist(recent.length - 8) : recent;
    if (last.length >= 5 && last.where((ok) => !ok).length > last.length / 2) a *= 0.94; // a rough patch
    return a;
  }
}
