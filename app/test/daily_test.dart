// ===== F-10: DAILY PUZZLE tests =====
// Pure rules (dates, weekday ladder, streaks, rewards, save) and a battery
// over a whole year of daily puzzles: every one generates, loads unsolved and
// is escaped by the real snake with exactly 0, 1, 2 and 3 stars.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:wiggle_loop/board/board_state.dart';
import 'package:wiggle_loop/board/routes.dart';
import 'package:wiggle_loop/board/snake.dart';
import 'package:wiggle_loop/levels/generator.dart';
import 'package:wiggle_loop/meta/daily.dart';
import 'package:wiggle_loop/meta/progress.dart';

import 'level_generator_test.dart' show fnv1a;

(RunPhase, int) runToEnd(BoardState b) {
  final run = SnakeRun(b);
  for (var n = 0; n < 120 * 600 && (run.phase == RunPhase.build || run.phase == RunPhase.run); n++) {
    run.step(1000 / 120);
    if (run.resting) run.resting = false;
  }
  return (run.phase, run.starsCollected);
}

void main() {
  final table = LevelTable(LevelTable.parsePaintings(
      jsonDecode(File('assets/levels/paintings.json').readAsStringSync()) as Map<String, dynamic>));

  test('days: the player\'s calendar date maps to one day number and back', () {
    expect(dayNumber(DateTime(2026, 1, 1)), 0);
    expect(dayNumber(DateTime(2026, 11, 12, 23, 59)), dayNumber(DateTime(2026, 11, 12, 0, 1)));
    expect(dayNumber(DateTime(2026, 11, 13)) - dayNumber(DateTime(2026, 11, 12)), 1);
    final d = dayNumber(DateTime(2027, 3, 28)); // across a daylight-saving change
    expect(dayDate(d).month, 3);
    expect(dayDate(d).day, 28);
  });

  test('weekday ladder: Monday is easy, Sunday is hard, recipes are deterministic', () {
    final monday = dayNumber(DateTime(2026, 11, 9)), sunday = dayNumber(DateTime(2026, 11, 15));
    expect(dailySpec(monday).weekdayName, 'Monday');
    expect(dailySpec(monday).label, 'Easy');
    expect(dailySpec(monday).chapter, lessThanOrEqualTo(1));
    expect(dailySpec(sunday).label, 'Hard');
    expect(dailySpec(sunday).chapter, greaterThanOrEqualTo(7));
    for (var d = 300; d < 400; d++) {
      final a = dailySpec(d), b = dailySpec(d);
      expect((a.chapter, a.level), (b.chapter, b.level));
      expect(a.level, inInclusiveRange(6, 22), reason: 'never the gentle opening, never a finale');
    }
  });

  test('streaks: consecutive days grow it, a missed day resets it, replays never pay twice', () {
    final log = DailyLog();
    final r1 = log.complete(100, 2, 100);
    expect((r1.firstToday, r1.streak, r1.hints), (true, 1, kDailyHint));
    final again = log.complete(100, 3, 100);
    expect((again.firstToday, again.hints), (false, 0), reason: 'a replay only improves the stars');
    expect(log.best[100], 3);
    expect(log.complete(101, 1, 101).streak, 2);
    expect(log.streakOn(102), 2, reason: 'the streak survives until the end of the next day');
    expect(log.streakOn(103), 0, reason: 'a missed day breaks it');
    expect(log.complete(103, 1, 103).streak, 1);
    expect(log.bestStreak, 2);
  });

  test('streaks: every 7th day pays the bonus; a puzzle finished after midnight still counts', () {
    final log = DailyLog();
    var hints = 0;
    for (var d = 10; d < 17; d++) {
      hints += log.complete(d, 3, d).hints;
    }
    expect(log.streak, 7);
    expect(hints, 7 * kDailyHint + kStreakBonus);
    // started on day 17, escaped at 00:01 on day 18
    expect(log.complete(17, 2, 18).streak, 8);
    // an old day (cheating the clock backwards a week) earns nothing
    expect(log.complete(5, 3, 18).hints, 0);
  });

  test('save: the daily log survives a JSON round trip and corrupt data', () {
    final p = Progress();
    p.daily.complete(200, 2, 200);
    p.daily.complete(201, 3, 201);
    final back = Progress.fromJson(jsonDecode(jsonEncode(p.toJson())) as Map<String, dynamic>);
    expect(back.daily.best, {200: 2, 201: 3});
    expect(back.daily.streakOn(201), 2);
    expect(back.daily.bestStreak, 2);
    final bad = Progress.fromJson({'daily': {'best': 'nope', 'streak': 'x'}});
    expect(bad.daily.best, isEmpty);
    expect(bad.daily.streak, 0);
    expect(Progress().dailyOpen, isFalse);
  });

  test('a year of daily puzzles: each loads unsolved and escapes with exactly 0, 1, 2 and 3 stars', () {
    final start = dayNumber(DateTime(2026, 11, 1));
    final bad = <String>[];
    for (var day = start; day < start + 366; day++) {
      final def = table.daily(day);
      final b0 = BoardState(def);
      if (b0.solved || b0.connected.length > 1) bad.add('day $day: live at load');
      final choices = starChoices(def);
      for (final want in const [0, 1, 2, 3]) {
        final take = choices[want];
        if (take == null) {
          bad.add('day $day: no $want★ route');
          continue;
        }
        final b = BoardState(def);
        applyRoute(b, take);
        final (ph, got) = runToEnd(b);
        if (ph != RunPhase.escaped || got != want) bad.add('day $day: $want★ -> ${ph.name}/$got');
      }
    }
    expect(bad, isEmpty, reason: bad.take(10).join('\n'));
    // ignore: avoid_print
    print('366/366 daily puzzles: 0/1/2/3-star routes all escape');
  });

  test('daily puzzles are pinned: the same date gives the same level on every device', () {
    // Regenerate after an intended change: WIGGLE_PIN_DAILY=1 flutter test test/daily_test.dart
    final f = File('test/fixtures/daily_hashes.json');
    final first = dayNumber(DateTime(2026, 11, 9));
    final hashes = {for (var d = first; d < first + 28; d++) '$d': fnv1a(table.daily(d).canonical())};
    if (Platform.environment['WIGGLE_PIN_DAILY'] == '1') f.writeAsStringSync(const JsonEncoder.withIndent(' ').convert(hashes));
    expect(jsonDecode(f.readAsStringSync()), hashes);
    // and the daily never repeats a campaign level
    final campaign = {for (var i = 0; i < 500; i += 1) fnv1a(table.level(i).canonical())};
    expect(hashes.values.where(campaign.contains), isEmpty);
  });
}
