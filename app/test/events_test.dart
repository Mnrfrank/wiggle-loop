// ===== F-14: CHAPTER EVENTS tests =====
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:wiggle_loop/board/board_state.dart';
import 'package:wiggle_loop/board/routes.dart';
import 'package:wiggle_loop/board/snake.dart';
import 'package:wiggle_loop/levels/generator.dart';
import 'package:wiggle_loop/meta/daily.dart';
import 'package:wiggle_loop/meta/events.dart';
import 'package:wiggle_loop/meta/progress.dart';
import 'package:wiggle_loop/meta/skins.dart';

import 'level_generator_test.dart' show fnv1a;

int day(int y, int m, int d) => dayNumber(DateTime(y, m, d));

void main() {
  final table = LevelTable(LevelTable.parsePaintings(
      jsonDecode(File('assets/levels/paintings.json').readAsStringSync()) as Map<String, dynamic>));

  test('calendar: four yearly windows, across new year too', () {
    expect(activeEvent(day(2026, 11, 12))?.id, 'pumpkin');
    expect(activeEvent(day(2026, 10, 14)), isNull);
    expect(activeEvent(day(2026, 11, 15))?.id, 'pumpkin');
    expect(activeEvent(day(2026, 11, 16)), isNull);
    expect(activeEvent(day(2026, 12, 31))?.id, 'snow');
    expect(activeEvent(day(2027, 1, 10))?.id, 'snow');
    expect(eventById('snow').seasonOf(day(2027, 1, 5)), 2026, reason: 'one season spans the new year');
    expect(activeEvent(day(2027, 4, 1))?.id, 'blossom');
    expect(activeEvent(day(2027, 7, 31))?.id, 'sunny');
    final (n, start) = nextEvent(day(2027, 2, 1));
    expect(n.id, 'blossom');
    expect(start, day(2027, 3, 20));
    for (var d = day(2026, 1, 1); d < day(2028, 1, 1); d++) {
      expect(kEvents.where((e) => e.windowAt(d) != null).length, lessThanOrEqualTo(1), reason: 'events never overlap');
    }
  });

  test('every event level (4 events x 10 x two seasons) loads unsolved and escapes with 0, 1, 2 and 3 stars', () {
    final bad = <String>[];
    final hashes = <String>{};
    for (final e in kEvents) {
      for (final season in const [2026, 2027]) {
        for (var i = 0; i < kEventLevels; i++) {
          final l = table.event(e, season, i);
          hashes.add(fnv1a(l.canonical()));
          if (BoardState(l).connected.length > 1) bad.add('${e.id} $season ${i + 1}: live at load');
          final ch = starChoices(l);
          for (final want in const [0, 1, 2, 3]) {
            final take = ch[want];
            if (take == null) {
              bad.add('${e.id} $season ${i + 1}: no $want★ route');
              continue;
            }
            final b = BoardState(l);
            applyRoute(b, take);
            final run = SnakeRun(b);
            for (var n = 0; n < 120 * 600 && run.phase != RunPhase.escaped && run.phase != RunPhase.failed; n++) {
              run.step(1000 / 120);
              run.resting = false;
            }
            if (run.phase != RunPhase.escaped || run.starsCollected != want) {
              bad.add('${e.id} $season ${i + 1}: $want★ -> ${run.phase.name}/${run.starsCollected}');
            }
          }
        }
      }
    }
    expect(bad, isEmpty, reason: bad.take(10).join('\n'));
    expect(hashes.length, 80, reason: 'every event level is its own level, season to season');
    // ignore: avoid_print
    print('80/80 event levels: 0/1/2/3-star routes all escape');
  });

  test('finishing all 10 levels wins the skin (once); replays only improve stars; saved', () {
    final p = Progress();
    final e = eventById('pumpkin');
    final skin = skinById(e.skin);
    expect(p.owns(skin), isFalse);
    Skin? won;
    for (var i = 0; i < kEventLevels; i++) {
      won = p.completeEvent(e, 2026, i, i % 4);
      if (i < kEventLevels - 1) expect(won, isNull);
    }
    expect(won?.id, 'pumpkin');
    expect(p.owns(skin), isTrue);
    expect(p.completeEvent(e, 2026, 3, 3), isNull, reason: 'won only once');
    expect(p.eventBest[eventKey(e, 2026, 3)], 3);
    final back = Progress.fromJson(jsonDecode(jsonEncode(p.toJson())) as Map<String, dynamic>);
    expect(back.owns(skin), isTrue);
    expect(back.eventDone(e, 2026), kEventLevels);
    expect(back.eventDone(e, 2027), 0, reason: 'next year is a fresh run');
  });
}
