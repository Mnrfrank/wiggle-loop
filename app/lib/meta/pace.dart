// ===== D-1: PACE — easy, medium, hard, and a game that adapts =====
// The 500 campaign levels can't change (they are pinned to the web build), so
// the difficulty is shaped by the snake's PACE instead, the way puzzle games
// shape a level map:
//
//  * E-11 (the owner: easy → medium → hard): each chapter's levels are
//    ORDERED by difficulty (lib/levels/campaign_order.dart) and the curve
//    (kPaceShape) climbs steadily — Easy for slots 1-9, Medium 10-19, Hard
//    20-24, then the boss finale; a backward pass slows an earlier level so
//    the pressure never dips from one level to the next. (D-1's curve had
//    Hard spikes at 11 / 17 / 23 with breathers.) Measured time pressure (taps × 0.65 s ÷ (travel +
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

import '../levels/campaign_order.dart';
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
/// median. E-11: a steady climb — Easy 0.70→0.86, Medium 0.88→1.04, Hard 1.08→1.20.
const List<double> kPaceShape = [
  0.70, 0.72, 0.74, 0.76, 0.78, 0.80, 0.82, 0.84, 0.86, // Easy (slots 1-9)
  0.88, 0.90, 0.92, 0.93, 0.95, 0.97, 0.99, 1.00, 1.02, 1.04, // Medium (10-19)
  1.08, 1.11, 1.14, 1.17, 1.20, // Hard (20-24)
  1.00, // the boss finale (kept as made)
];

/// E-11: tiers by place in the chapter (the levels are ordered by difficulty).
const int kEasySlots = 9, kHardFrom = 19;

/// The 3-star effort (taps, travel at the chapter speed) of the level at map slot [i].
(int, double) effortAt(int i) => kLevelEffort[kCampaignOrder[i]];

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
      for (var k = 0; k < kLevelsPerChapter; k++) pressure(effortAt(c * kLevelsPerChapter + k).$1, effortAt(c * kLevelsPerChapter + k).$2),
    ]..sort();
    return (p[p.length ~/ 2] + p[(p.length - 1) ~/ 2]) / 2;
  }

  static final List<double> _curve = _makeCurve();

  static List<double> _makeCurve() {
    final c = [for (var i = 0; i < kLevelCount; i++) _curveScale(i)];
    // E-11: never a dip — walking back from the chapter's last Hard level, an
    // earlier level is slowed (never sped up) to at most the next one's pressure
    for (var ch = 0; ch < kLevelCount ~/ kLevelsPerChapter; ch++) {
      final first = ch * kLevelsPerChapter;
      for (var i = first + kLevelsPerChapter - 3; i >= first; i--) {
        final (taps, travel) = effortAt(i);
        final next = pressure(effortAt(i + 1).$1, effortAt(i + 1).$2, c[i + 1]);
        if (pressure(taps, travel, c[i]) <= next) continue;
        final need = taps * 0.65 / next - 1.5;
        c[i] = need <= 0 ? kMinPace : math.min(c[i], (travel / need).clamp(kMinPace, 1.0));
      }
    }
    return c;
  }

  static double _curveScale(int i) {
    final k = i % kLevelsPerChapter;
    if (k == kLevelsPerChapter - 1) return 1; // the boss finale stays as made
    final (taps, travel) = effortAt(i);
    // never calmer than kFloorPressure: the first chapters are gentle already, an
    // even slower snake would only drag
    final target = math.max(kFloorPressure, _median[i ~/ kLevelsPerChapter] * kPaceShape[k]);
    if (pressure(taps, travel) <= target) return 1; // already gentle enough: never faster
    final need = taps * 0.65 / target - 1.5; // travel time that would give the target
    return need <= 0 ? kMinPace : (travel / need).clamp(kMinPace, 1.0);
  }

  /// The designed (Normal mode) speed scale of campaign level [i]: ≤ 1.
  /// H-1: an endless chapter (already ordered easy → hard) climbs gently
  /// from 0.80 to the chapter speed; its finale runs as made.
  static double curve(int i) {
    if (i < kLevelCount) return _curve[i];
    final k = i % kLevelsPerChapter;
    return k == kLevelsPerChapter - 1 ? 1 : 0.80 + 0.20 * k / (kLevelsPerChapter - 2);
  }

  /// Pressure of campaign level [i] at its designed pace.
  static double designed(int i) => pressure(effortAt(i).$1, effortAt(i).$2, _curve[i]);

  /// How hard campaign level [i] plays: E-11, by its place in the chapter
  /// (Easy 1-9, Medium 10-19, Hard 20-24, Boss 25) — the chapter is ordered
  /// by difficulty and its pace climbs, so place and pressure agree.
  static Tier tier(int i) {
    final k = i % kLevelsPerChapter;
    return k == kLevelsPerChapter - 1
        ? Tier.boss
        : k < kEasySlots
            ? Tier.easy
            : k >= kHardFrom
                ? Tier.hard
                : Tier.medium;
  }

  // ===== E-3: LITTLE BOARDS =====
  /// Whether campaign level [i] plays as its little-board twin in [mode]:
  /// Easy mode for its Easy and Medium slots, Normal for the Easy slots,
  /// Hard never (the original boards).
  static bool little(GameMode mode, int i) {
    if (i >= kLevelCount) return false; // H-1: endless chapters have no little twins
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
