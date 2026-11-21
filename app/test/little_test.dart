// ===== E-3: LITTLE BOARDS =====
// Every campaign slot but the finale has a small-board twin (4x4, or 5x5 when
// the chapter's ideas need the room): pinned, smaller than the original, each
// with real 0/1/2/3-star routes the snake escapes; the game mode decides who
// plays them, and a twin is never under more time pressure than its slot.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:wiggle_loop/board/board_state.dart';
import 'package:wiggle_loop/board/routes.dart';
import 'package:wiggle_loop/board/snake.dart';
import 'package:wiggle_loop/levels/chapters.dart';
import 'package:wiggle_loop/levels/campaign_order.dart';
import 'package:wiggle_loop/levels/generator.dart';
import 'package:wiggle_loop/meta/medals.dart';
import 'package:wiggle_loop/meta/pace.dart';

import 'daily_test.dart' show runToEnd;
import 'level_generator_test.dart' show fnv1a;

void main() {
  final table = LevelTable(LevelTable.parsePaintings(
      jsonDecode(File('assets/levels/paintings.json').readAsStringSync()) as Map<String, dynamic>));

  test('every twin is smaller, loads unsolved and escapes with exactly 0, 1, 2 and 3 stars', () {
    final bad = <String>[];
    final sizes = <int, int>{};
    var twins = 0;
    for (var i = 0; i < kLevelCount; i++) {
      final def = table.small(i);
      if (i % kLevelsPerChapter == kLevelsPerChapter - 1) {
        expect(def, isNull, reason: 'finales stay as made');
        continue;
      }
      if (def == null) continue;
      twins++;
      sizes[def.grid] = (sizes[def.grid] ?? 0) + 1;
      final c = i ~/ kLevelsPerChapter;
      if (def.grid >= kChapters[c].grid || def.grid < 4) bad.add('$i: ${def.grid}x${def.grid} in a ${kChapters[c].grid}x chapter');
      if (def.chapter != table.level(i).chapter || def.level != table.level(i).level) bad.add('$i: wrong slot');
      final b0 = BoardState(def);
      if (b0.solved || b0.connected.length > 1) bad.add('$i: live at load');
      final choices = starChoices(def);
      for (final want in const [0, 1, 2, 3]) {
        final take = choices[want];
        if (take == null) {
          bad.add('$i: no $want★ route');
          continue;
        }
        final b = BoardState(def);
        applyRoute(b, take);
        final (ph, got) = runToEnd(b);
        if (ph != RunPhase.escaped || got != want) bad.add('$i: $want★ -> ${ph.name}/$got');
      }
    }
    expect(bad, isEmpty, reason: bad.take(10).join('\n'));
    expect(twins, greaterThanOrEqualTo(470), reason: 'nearly every slot has a twin');
    expect(sizes[4]! > sizes[5]!, isTrue, reason: 'mostly 4x4');
    // the ramp: the first chapters are 4x4, the last mostly 5x5
    final early = [for (var i = 0; i < 4 * 25; i++) table.small(i)?.grid].whereType<int>();
    final late = [for (var i = 17 * 25; i < kLevelCount; i++) table.small(i)?.grid].whereType<int>();
    expect(early.every((g) => g == 4), isTrue);
    expect(late.where((g) => g == 5).length, greaterThan(late.length ~/ 2));
    // ignore: avoid_print
    print('$twins little twins ($sizes): 0/1/2/3-star routes all escape');
  }, timeout: const Timeout(Duration(minutes: 5)));

  test('twins are pinned and never repeat another level', () {
    // Regenerate after an intended change: WIGGLE_PIN_LITTLE=1 flutter test test/little_test.dart
    final f = File('test/fixtures/little_hashes.json');
    final hashes = {
      for (var i = 0; i < kLevelCount; i++)
        // E-11: a twin belongs to its generated level: pinned by design index
        if (table.small(kCampaignSlot[i]) != null) '$i': fnv1a(table.small(kCampaignSlot[i])!.canonical())
    };
    if (Platform.environment['WIGGLE_PIN_LITTLE'] == '1') f.writeAsStringSync(const JsonEncoder.withIndent(' ').convert(hashes));
    expect(jsonDecode(f.readAsStringSync()), hashes);
    final campaign = {for (var i = 0; i < kLevelCount; i++) fnv1a(table.level(i).canonical())};
    expect(hashes.values.where(campaign.contains), isEmpty);
    expect(hashes.values.toSet().length, hashes.length);
  });

  test('the game mode decides who plays them; easier modes get more', () {
    var easy = 0, normal = 0;
    for (var i = 0; i < kLevelCount; i++) {
      final t = Pace.tier(i);
      expect(Pace.little(GameMode.hard, i), isFalse, reason: 'Hard plays the originals');
      expect(Pace.little(GameMode.normal, i), t == Tier.easy);
      expect(Pace.little(GameMode.easy, i), t == Tier.easy || t == Tier.medium);
      if (Pace.little(GameMode.easy, i)) easy++;
      if (Pace.little(GameMode.normal, i)) normal++;
      if (t == Tier.hard || t == Tier.boss) expect(Pace.little(GameMode.easy, i), isFalse, reason: 'Hard + Boss slots stay big');
    }
    expect(easy, greaterThan(normal));
    expect(normal, 20 * 9);
  });

  test('a twin is never under more time pressure than its slot, at any mode', () {
    for (var i = 0; i < kLevelCount; i++) {
      final def = table.small(i);
      if (def == null) continue;
      final m = medalTimes(def);
      final s = Pace.littleCurve(i, m.taps, m.travel);
      expect(s, inInclusiveRange(Pace.kLittleMin, 1.0));
      expect(pressure(m.taps, m.travel, s), lessThanOrEqualTo(Pace.designed(i) + 1e-9), reason: 'slot $i');
      for (final mode in const [GameMode.easy, GameMode.normal]) {
        final play = Pace.scale(mode: mode, campaign: i, base: s);
        expect(play, lessThanOrEqualTo(s + 1e-9), reason: 'modes only calm a twin ($mode, $i)');
      }
    }
  }, timeout: const Timeout(Duration(minutes: 5)));
}
