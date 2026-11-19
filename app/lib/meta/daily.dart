// ===== F-10: DAILY PUZZLE =====
// One puzzle a day, the same for every player and fully offline: the level is
// generated from the calendar date (attempt counts, never time, like every
// level). The week ramps up: Monday is gentle, Sunday is the hardest. A streak
// grows for every consecutive day cleared; a clear earns a hint, every 7th
// day of a streak earns 3 more.
import 'dart:math' as math;

import '../levels/rng.dart';

/// The daily puzzle opens once the player has cleared this many campaign levels.
const int kDailyUnlockAfter = 10;

/// Hints granted for the first clear of a day, and the bonus every 7 streak days.
const int kDailyHint = 1, kStreakBonus = 3, kStreakEvery = 7;

/// Day numbers count from 2026-01-01 (day 0), on the player's own calendar.
final DateTime _epoch = DateTime.utc(2026, 1, 1);

int dayNumber(DateTime local) => DateTime.utc(local.year, local.month, local.day).difference(_epoch).inDays;

DateTime dayDate(int day) => _epoch.add(Duration(days: day));

const _weekdays = ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];
const _months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];

/// Which chapter's rules a weekday draws from (0-based), and its label.
/// Monday = chapters 1-2 … Sunday = chapters 8-10.
const List<(List<int>, String)> _tiers = [
  ([0, 1], 'Easy'),
  ([1, 2], 'Easy'),
  ([2, 3], 'Medium'),
  ([3, 4], 'Medium'),
  ([4, 5, 6], 'Tricky'),
  ([5, 6, 7], 'Tricky'),
  ([7, 8, 9], 'Hard'),
];

class DailySpec {
  const DailySpec(this.day, this.chapter, this.level, this.label);
  final int day;
  final int chapter; // 0-based chapter whose rules the puzzle uses
  final int level; // 0-based level slot inside that chapter (never the finale)
  final String label; // Easy / Medium / Tricky / Hard

  DateTime get date => dayDate(day);
  int get weekday => date.weekday; // 1 = Monday … 7 = Sunday
  String get weekdayName => _weekdays[weekday - 1];
  String get shortDate => '${_months[date.month - 1]} ${date.day}';
}

/// The deterministic puzzle recipe for [day].
DailySpec dailySpec(int day) {
  final wd = dayDate(day).weekday;
  final (chapters, label) = _tiers[wd - 1];
  final r = mulberry32(5 + day * 31);
  final ch = chapters[(r() * chapters.length).floor()];
  final li = 6 + (r() * 17).floor(); // levels 7..23 of that chapter: past the gentle opening, not the finale
  return DailySpec(day, ch, li, label);
}

/// Seed space of daily attempts (disjoint from the campaign's 1 + index*7919…).
int dailySeed(int day, int attempt) => 900001 + day * 7919 + attempt * 104729;

/// Campaign-style level index used for the daily puzzle's logs and per-level
/// session maps (never stored in campaign progress).
int dailyIndex(int day) => 100000 + day;

class DailyResult {
  DailyResult({required this.firstToday, required this.streak, required this.hints, required this.milestone});
  final bool firstToday;
  final int streak; // after this clear
  final int hints; // hints granted by this clear
  final bool milestone; // a 7-day streak step
}

/// Daily records: best stars per day, the current streak and its best.
class DailyLog {
  final Map<int, int> best = {}; // day -> best stars (a key once cleared)
  int streak = 0, bestStreak = 0;
  int last = -1000; // last day cleared

  static const int keepDays = 120; // older days are trimmed from the save

  bool done(int day) => best.containsKey(day);

  /// The streak as it stands today: it survives until the end of tomorrow.
  int streakOn(int today) => last >= today - 1 ? streak : 0;

  /// Records a clear of [day], finished on [today].
  DailyResult complete(int day, int stars, int today) {
    final first = !best.containsKey(day);
    best[day] = math.max(best[day] ?? 0, stars);
    // a puzzle started just before midnight still counts (day = today - 1)
    if (!first || day < today - 1 || day > today) {
      return DailyResult(firstToday: false, streak: streakOn(today), hints: 0, milestone: false);
    }
    // E-9: an older day finished after a newer one (yesterday's puzzle just
    // after midnight, a time-zone change) counts, but never rewinds the streak
    if (day <= last) {
      return DailyResult(firstToday: false, streak: streakOn(today), hints: kDailyHint, milestone: false);
    }
    streak = last == day - 1 ? streak + 1 : 1;
    last = day;
    bestStreak = math.max(bestStreak, streak);
    final milestone = streak % kStreakEvery == 0;
    best.removeWhere((d, _) => d < day - keepDays);
    return DailyResult(firstToday: true, streak: streak, hints: kDailyHint + (milestone ? kStreakBonus : 0), milestone: milestone);
  }

  /// The 7 days of [today]'s week (Monday first): day number, cleared?, stars.
  List<(int, bool, int)> week(int today) {
    final monday = today - (dayDate(today).weekday - 1);
    return [for (var d = monday; d < monday + 7; d++) (d, done(d), best[d] ?? 0)];
  }

  Map<String, Object> toJson() => {
        'best': {for (final e in best.entries) '${e.key}': e.value},
        'streak': streak,
        'bestStreak': bestStreak,
        'last': last,
      };

  void readJson(Object? j) {
    if (j is! Map) return;
    final b = j['best'];
    if (b is Map) {
      for (final e in b.entries) {
        final d = int.tryParse('${e.key}'), s = e.value;
        if (d != null && s is num) best[d] = s.toInt().clamp(0, 3);
      }
    }
    if (j['streak'] is num) streak = (j['streak'] as num).toInt().clamp(0, 100000);
    if (j['bestStreak'] is num) bestStreak = (j['bestStreak'] as num).toInt().clamp(0, 100000);
    if (j['last'] is num) last = (j['last'] as num).toInt();
  }

  void copyFrom(DailyLog o) {
    best
      ..clear()
      ..addAll(o.best);
    streak = o.streak;
    bestStreak = o.bestStreak;
    last = o.last;
  }
}
