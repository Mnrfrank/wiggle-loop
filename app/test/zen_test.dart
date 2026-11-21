// ===== C-4: ZEN =====
// 500 Zen-only levels: made from their own seed space, pinned (identical on
// every device), each with real 0/1/2/3-star routes the snake escapes; the
// random picker covers the whole pool of 1000 and honours the size filter.
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:wiggle_loop/board/board_state.dart';
import 'package:wiggle_loop/board/routes.dart';
import 'package:wiggle_loop/board/snake.dart';
import 'package:wiggle_loop/levels/chapters.dart';
import 'package:wiggle_loop/levels/campaign_order.dart';
import 'package:wiggle_loop/levels/generator.dart';
import 'package:wiggle_loop/meta/zen.dart';

import 'daily_test.dart' show runToEnd;
import 'level_generator_test.dart' show fnv1a;

void main() {
  final table = LevelTable(LevelTable.parsePaintings(
      jsonDecode(File('assets/levels/paintings.json').readAsStringSync()) as Map<String, dynamic>));

  test('500 Zen-only levels: each loads unsolved and escapes with exactly 0, 1, 2 and 3 stars', () {
    final bad = <String>[];
    for (var k = 0; k < kZenLevels; k++) {
      final def = table.zen(k);
      expect(def.grid, kChapters[zenChapter(k)].grid, reason: 'zen $k follows its chapter');
      final b0 = BoardState(def);
      if (b0.solved || b0.connected.length > 1) bad.add('zen $k: live at load');
      final choices = starChoices(def);
      for (final want in const [0, 1, 2, 3]) {
        final take = choices[want];
        if (take == null) {
          bad.add('zen $k: no $want★ route');
          continue;
        }
        final b = BoardState(def);
        applyRoute(b, take);
        final (ph, got) = runToEnd(b);
        if (ph != RunPhase.escaped || got != want) bad.add('zen $k: $want★ -> ${ph.name}/$got');
      }
    }
    expect(bad, isEmpty, reason: bad.take(10).join('\n'));
    // ignore: avoid_print
    print('500/500 Zen-only levels: 0/1/2/3-star routes all escape');
  });

  test('Zen-only levels are pinned and never repeat a campaign level', () {
    // Regenerate after an intended change: WIGGLE_PIN_ZEN=1 flutter test test/zen_test.dart
    final f = File('test/fixtures/zen_hashes.json');
    final hashes = {for (var k = 0; k < kZenLevels; k++) '$k': fnv1a(table.zen(k).canonical())};
    if (Platform.environment['WIGGLE_PIN_ZEN'] == '1') f.writeAsStringSync(const JsonEncoder.withIndent(' ').convert(hashes));
    expect(jsonDecode(f.readAsStringSync()), hashes);
    final campaign = {for (var i = 0; i < kLevelCount; i++) fnv1a(table.level(i).canonical())};
    expect(hashes.values.where(campaign.contains), isEmpty);
    expect(hashes.values.toSet().length, kZenLevels, reason: 'all 500 are different');
  });

  test('the picker: the whole pool of 1000, the size filter, fresh levels first, never the same twice in a row', () {
    final r = math.Random(5);
    final seen = <int>{};
    for (var n = 0; n < 6000; n++) {
      seen.add(pickZen(r));
    }
    expect(seen.length, greaterThan(980), reason: 'random over all 1000');
    for (final g in const [5, 6, 7, 8]) {
      for (var n = 0; n < 50; n++) {
        expect(zenGrid(pickZen(r, grid: g)), g);
      }
    }
    final played = {for (var i = 0; i < kZenPool - 3; i++) i};
    for (var n = 0; n < 30; n++) {
      expect(pickZen(r, played: played), greaterThanOrEqualTo(kZenPool - 3), reason: 'unplayed first');
    }
    for (var n = 0; n < 30; n++) {
      expect(pickZen(r, played: played, not: kZenPool - 1), isNot(kZenPool - 1));
    }
    expect(table.zenPool(3).index, kCampaignOrder[3]); // E-11: the campaign's slot 3 (easy → hard order)
    expect(table.zenPool(kLevelCount + 7).index, zenIndex(7));
  });
}
