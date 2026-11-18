// ===== F-11: SPEED MEDALS =====
// Bronze / silver / gold time targets for every campaign level, derived (not
// tuned by hand) from the level itself: how long the snake takes to run the
// 3-star route, plus a per-tap allowance for building it. So gold is always
// reachable WITH 3 stars, and shortcuts — fewer stars — are faster still: a
// real choice between speed and stars. Deterministic: pure simulation in
// fixed 1/120 s steps, identical on every device.
import 'dart:isolate';
import 'dart:math' as math;

import '../board/board_state.dart';
import '../board/edges.dart';
import '../board/level_def.dart';
import '../board/routes.dart';
import '../board/snake.dart';
import '../levels/generator.dart';

enum Medal {
  none,
  bronze,
  silver,
  gold;

  String get label => switch (this) { none => '', bronze => 'Bronze', silver => 'Silver', gold => 'Gold' };
  String get sprite => 'medal_$name';
}

/// Per-tap building allowance (s) and fixed slack (s) for each medal.
const double kGoldPerTap = 0.45, kSilverPerTap = 0.9, kBronzePerTap = 1.6;
const double kSilverSlack = 2, kBronzeSlack = 6;

class MedalTimes {
  const MedalTimes(this.gold, this.silver, this.bronze, {required this.travel, required this.taps});
  final double gold, silver, bronze; // seconds, rounded up to 0.5 s
  final double travel; // snake time on the 3-star route (den joined -> swallowed)
  final int taps; // fewest taps (a hold counts as one) from the scramble to that route

  // 1 ms tolerance: the clock sums 1/120 s steps, the targets are 0.5 s marks
  Medal of(double seconds) => (seconds -= 0.001) <= gold
      ? Medal.gold
      : seconds <= silver
          ? Medal.silver
          : seconds <= bronze
              ? Medal.bronze
              : Medal.none;

  /// D-1: the targets for a snake running at [pace] × the chapter speed: the
  /// travel part stretches (or tightens) with the snake, the tap allowance stays.
  MedalTimes paced(double pace) {
    if (pace == 1) return this;
    final t = travel / pace;
    return MedalTimes(_upHalf(t + kGoldPerTap * taps), _upHalf(t + kSilverPerTap * taps + kSilverSlack),
        _upHalf(t + kBronzePerTap * taps + kBronzeSlack), travel: t, taps: taps);
  }

  /// The best medal still reachable at [seconds] (for the live timer chip).
  Medal reachable(double seconds) => of(seconds);
}

double _upHalf(double s) => (s * 2).ceil() / 2;

/// Fewest taps from the board as it loads to [target]: k clockwise taps, or one
/// counter-clockwise hold for k = 3.
int tapsTo(BoardState fresh, Map<Tile, int> target) {
  var n = 0;
  target.forEach((t, want) {
    var k = 0;
    while (k < 4 && !sameEdges(t.type, t.turns + k, want)) {
      k++;
    }
    if (k < 4) n += k == 3 ? 1 : k;
  });
  return n;
}

/// Seconds the snake needs once the route [take] is built: the 650 ms wind-up,
/// the run, the gulp into the flag. Rest pads are skipped (the medal timer
/// pauses while the snake coils).
double travelSeconds(LevelDef l, Set<int> take) {
  final b = BoardState(l);
  applyRoute(b, take);
  final run = SnakeRun(b);
  var ms = 0.0;
  for (var n = 0; n < 120 * 900 && run.phase != RunPhase.escaped && run.phase != RunPhase.failed; n++) {
    if (run.resting) {
      run.resting = false; // the medal clock stops while the snake rests
      continue;
    }
    run.step(1000 / 120);
    ms += 1000 / 120;
  }
  return (ms - run.bonusMs) / 1000; // apples take time off (F-12)
}

MedalTimes medalTimes(LevelDef l) {
  final all = {for (var k = 0; k < l.meta!.detours.length; k++) k};
  final fresh = BoardState(l);
  final taps = tapsTo(fresh, routeTurns(fresh, all));
  final travel = travelSeconds(l, all);
  return MedalTimes(
    _upHalf(travel + kGoldPerTap * taps),
    _upHalf(travel + kSilverPerTap * taps + kSilverSlack),
    _upHalf(travel + kBronzePerTap * taps + kBronzeSlack),
    travel: travel,
    taps: taps,
  );
}

/// "12.3 s" / "1:04.5".
String formatTime(double seconds) {
  final s = math.max(0.0, seconds);
  if (s < 60) return '${s.toStringAsFixed(1)} s';
  final m = s ~/ 60;
  final r = s - m * 60;
  return '$m:${r.toStringAsFixed(1).padLeft(4, '0')}';
}

/// Campaign level [index] and its medal targets, made on a background isolate
/// (a finale's picture search and the medal simulation would otherwise stall
/// the frame that opens it). TOP-LEVEL on purpose: the closure may capture
/// only [paintings] and [index] — one made inside an instance method can drag
/// `this` (the whole game) into the isolate message, which Android rejects.
/// E-3: the little-board twin of campaign level [index] and its medals,
/// made on a background isolate (null when the slot has no twin).
Future<(LevelDef, MedalTimes)?> prepareLittleInBackground(int index) => Isolate.run(() {
      final l = LevelTable.generateSmall(index);
      return l == null ? null : (l, medalTimes(l));
    });

Future<(LevelDef, MedalTimes)> prepareInBackground(Paintings paintings, int index) => Isolate.run(() {
      final l = LevelTable.generateIn(paintings, index);
      return (l, medalTimes(l));
    });
