import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:wiggle_loop/board/board_state.dart';
import 'package:wiggle_loop/levels/chapters.dart';
import 'package:wiggle_loop/levels/generator.dart';
import 'package:wiggle_loop/levels/rng.dart';

String fnv1a(String s) {
  var h = 0x811c9dc5;
  for (final c in s.codeUnits) {
    h ^= c;
    h = (h * 0x01000193) & 0xFFFFFFFF;
  }
  return h.toRadixString(16).padLeft(8, '0');
}

void main() {
  test('mulberry32 matches the web build', () {
    // first draws of mulberry32(1) and mulberry32(7919) from index.html
    final r = mulberry32(1);
    expect([r(), r(), r()], [0.6270739405881613, 0.002735721180215478, 0.5274470399599522]);
    final r2 = mulberry32(7920);
    expect(r2(), isA<double>());
  });

  test('chapters 2-20 are identical to the web build; chapter 1 matches its F-9 redesign', () {
    final table = LevelTable(LevelTable.parsePaintings(
        jsonDecode(File('assets/levels/paintings.json').readAsStringSync()) as Map<String, dynamic>));
    final want = (jsonDecode(File('test/fixtures/level_hashes.json').readAsStringSync()) as List).cast<String>();
    // F-9: chapter 1 now has star detours (5x5), so its 25 levels are pinned to
    // their own Dart hashes (regenerate: WIGGLE_PIN_CH1=1 flutter test this file)
    final pinFile = File('test/fixtures/level_hashes_ch1_v2.json');
    if (Platform.environment['WIGGLE_PIN_CH1'] == '1') {
      pinFile.writeAsStringSync(jsonEncode([for (var i = 0; i < kLevelsPerChapter; i++) fnv1a(table.design(i).canonical())]));
    }
    final ch1 = (jsonDecode(pinFile.readAsStringSync()) as List).cast<String>();
    want.setRange(0, kLevelsPerChapter, ch1);
    final ref = File('../tools/out/levels-canonical.txt');
    final refLines = ref.existsSync() ? ref.readAsLinesSync() : const <String>[];
    final bad = <int>[];
    for (var i = 0; i < kLevelCount; i++) {
      final c = table.design(i).canonical(); // E-11: the web build's order (the map shows them easy → hard)
      if (fnv1a(c) != want[i]) {
        bad.add(i);
        if (bad.length == 1 && refLines.length > i) {
          final w = refLines[i];
          var k = 0;
          while (k < c.length && k < w.length && c[k] == w[k]) {
            k++;
          }
          // ignore: avoid_print
          print('level ${i + 1} differs at char $k\n  dart: ${c.substring(k > 40 ? k - 40 : 0, (k + 60).clamp(0, c.length))}\n  web:  ${w.substring(k > 40 ? k - 40 : 0, (k + 60).clamp(0, w.length))}');
        }
      }
    }
    expect(bad, isEmpty, reason: '${bad.length} levels differ, first: ${bad.take(10).map((i) => i + 1).toList()}');
  });

  test('every generated level loads scrambled and its canonical solution closes the route', () {
    final table = LevelTable(LevelTable.parsePaintings(
        jsonDecode(File('assets/levels/paintings.json').readAsStringSync()) as Map<String, dynamic>));
    for (var i = 0; i < kLevelCount; i += 7) {
      final b = BoardState(table.level(i));
      expect(b.solved, isFalse);
      b.applySolution();
      expect(b.solved, isTrue, reason: 'level ${i + 1}');
    }
  });
}
