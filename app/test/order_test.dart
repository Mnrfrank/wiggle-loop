// ===== E-11: EASY → MEDIUM → HARD =====
// The owner: every chapter runs from easy to hard. The 500 levels are the same
// (web-build hashes, proven 0/1/2/3-star routes); only their order on the map
// changes. Pinned: regenerate after an intended change with
//   WIGGLE_PIN_ORDER=1 flutter test test/order_test.dart
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:wiggle_loop/levels/campaign_order.dart';
import 'package:wiggle_loop/levels/chapters.dart';
import 'package:wiggle_loop/levels/pace_table.dart';
import 'package:wiggle_loop/meta/pace.dart';
import 'package:wiggle_loop/meta/progress.dart';

double _spearman(List<num> v) {
  final n = v.length;
  final o = [for (var i = 0; i < n; i++) i]..sort((a, b) => v[a].compareTo(v[b]));
  final r = List<int>.filled(n, 0);
  for (var k = 0; k < n; k++) {
    r[o[k]] = k;
  }
  var d2 = 0.0;
  for (var i = 0; i < n; i++) {
    d2 += (r[i] - i) * (r[i] - i);
  }
  return 1 - 6 * d2 / (n * (n * n - 1));
}

void main() {
  test('the order is pinned and only re-arranges levels inside their own chapter; finales stay last', () {
    final f = File('test/fixtures/campaign_order.json');
    if (Platform.environment['WIGGLE_PIN_ORDER'] == '1') f.writeAsStringSync(jsonEncode(kCampaignOrder));
    expect(jsonDecode(f.readAsStringSync()), kCampaignOrder);
    expect(kCampaignOrder.toSet().length, kLevelCount, reason: 'every level exactly once');
    for (var slot = 0; slot < kLevelCount; slot++) {
      final d = kCampaignOrder[slot];
      expect(d ~/ kLevelsPerChapter, slot ~/ kLevelsPerChapter, reason: 'slot $slot stays in its chapter');
      if (slot % kLevelsPerChapter == kLevelsPerChapter - 1) expect(d, slot, reason: 'the finale stays last');
      expect(kCampaignSlot[d], slot);
    }
  });

  test('inside every chapter both the time pressure and the taps climb', () {
    final rows = <String>[];
    for (var c = 0; c < kLevelCount ~/ kLevelsPerChapter; c++) {
      final slots = [for (var k = 0; k < kLevelsPerChapter - 1; k++) c * kLevelsPerChapter + k];
      final raw = [for (final s in slots) pressure(effortAt(s).$1, effortAt(s).$2)];
      final taps = [for (final s in slots) effortAt(s).$1];
      final paced = [for (final s in slots) Pace.designed(s)];
      // before E-11 these ran from -0.57 to +0.30 (random)
      expect(_spearman(raw), greaterThan(0.65), reason: 'chapter ${c + 1}: pressure climbs');
      expect(_spearman(taps), greaterThan(0.65), reason: 'chapter ${c + 1}: puzzles grow');
      expect(_spearman(paced), greaterThan(0.98), reason: 'chapter ${c + 1}: as played');
      // the first level of a chapter is one of its gentlest
      final sorted = [...raw]..sort();
      expect(raw.first, lessThanOrEqualTo(sorted[3]), reason: 'chapter ${c + 1} opens with an easy one');
      rows.add('ch${c + 1}: pressure ${_spearman(raw).toStringAsFixed(2)}, taps ${_spearman(taps).toStringAsFixed(2)}, played ${_spearman(paced).toStringAsFixed(3)}');
    }
    // ignore: avoid_print
    print(rows.join('\n'));
  });

  test('chapter 1 opens with the smallest puzzle (the tap coach level)', () {
    final taps = [for (var d = 0; d < kLevelsPerChapter - 1; d++) kLevelEffort[d].$1];
    expect(effortAt(0).$1, taps.reduce((a, b) => a < b ? a : b));
  });

  test('an old save moves each record with its level; a new save is read as it is', () {
    final old = Progress();
    old.best[0] = 3; // the generated level 0 ...
    old.best[4] = 1;
    old.bestMs[4] = 21000;
    old.medal[4] = 2;
    old.zenPlayed.addAll([4, 700]);
    old.unlocked = 6;
    final j = old.toJson()..remove('order'); // as written before E-11
    final p = Progress.fromJson(jsonDecode(jsonEncode(j)) as Map<String, dynamic>);
    expect(p.best[kCampaignSlot[0]], 3, reason: '... is found at its new slot');
    expect(p.best[kCampaignSlot[4]], 1);
    expect(p.bestMs[kCampaignSlot[4]], 21000);
    expect(p.medal[kCampaignSlot[4]], 2);
    expect(p.zenPlayed, {kCampaignSlot[4], 700});
    expect(p.best.length, 2);
    for (final s in p.best.keys) {
      expect(p.isUnlocked(s), isTrue, reason: 'a cleared level stays open');
    }
    expect(p.unlocked, greaterThanOrEqualTo(6));
    // written again (with the order mark), it reads back unchanged
    final again = Progress.fromJson(jsonDecode(jsonEncode(p.toJson())) as Map<String, dynamic>);
    expect(again.best, p.best);
    expect(again.bestMs, p.bestMs);
    expect(again.zenPlayed, p.zenPlayed);
  });
}
