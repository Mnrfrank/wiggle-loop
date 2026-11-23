// ===== F-13: BOSS FINALES tests =====
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:wiggle_loop/board/board_state.dart';
import 'package:wiggle_loop/board/snake.dart';
import 'package:wiggle_loop/levels/chapters.dart';
import 'package:wiggle_loop/levels/generator.dart';
import 'package:wiggle_loop/meta/medals.dart';
import 'package:wiggle_loop/meta/progress.dart';
import 'package:wiggle_loop/meta/rival.dart';

import 'medals_test.dart' show playBuildFirst;

void main() {
  final table = LevelTable(LevelTable.parsePaintings(
      jsonDecode(File('assets/levels/paintings.json').readAsStringSync()) as Map<String, dynamic>));

  test('exactly the 20 chapter finales are boss races, with a tougher pace later on', () {
    final bosses = [for (var i = 0; i < kLevelCount; i++) if (isBossLevel(table.level(i))) i];
    expect(bosses, [for (var c = 0; c < kChapters.length; c++) c * kLevelsPerChapter + kLevelsPerChapter - 1]);
    expect(rivalPace(1), Medal.bronze);
    expect(rivalPace(8), Medal.silver);
    expect(rivalPace(20), Medal.gold);
  });

  test('every Beetle can be beaten WITH 3 stars (build-first player at the gold pace)', () {
    for (var c = 0; c < kChapters.length; c++) {
      final l = table.level(c * kLevelsPerChapter + kLevelsPerChapter - 1);
      final m = medalTimes(l);
      final rival = rivalSeconds(m, l.chapter);
      expect(rival, greaterThanOrEqualTo(m.gold));
      final (ph, stars, sec) = playBuildFirst(BoardState(l), kGoldPerTap);
      expect((ph, stars), (RunPhase.escaped, 3), reason: 'chapter ${c + 1} finale');
      expect(sec, lessThanOrEqualTo(rival + 0.001), reason: 'chapter ${c + 1}: ${sec.toStringAsFixed(2)} s vs Beetle $rival s');
    }
  });

  test('trophies survive a save; junk is ignored', () {
    final p = Progress()..trophies.addAll({0, 7});
    final back = Progress.fromJson(jsonDecode(jsonEncode(p.toJson())) as Map<String, dynamic>);
    expect(back.trophies, {0, 7});
    expect(Progress.fromJson({'trophies': [3, 99, 1000, 'x', -1]}).trophies, {3, 99}); // H-1: 1000 chapters
  });
}
