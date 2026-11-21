// ===== E-11: EASY → MEDIUM → HARD =====
// The owner: arrange every chapter from easy to hard. The 500 generated
// levels stay exactly as made (pinned to the web build, every one with real
// 0/1/2/3-star routes the snake escapes); only the ORDER in which a chapter
// presents them changes. Inside each chapter the 24 levels before the finale
// are ranked by difficulty — time pressure at the chapter speed (the V2-6
// model) plus the taps their 3-star route needs, each as a rank in the
// chapter so neither swamps the other (ties: lower pressure, then the
// generator's order) — and the finale stays last.
//
// A map SLOT (what the player sees: level 1..500, saves, medals) holds the
// generated level kCampaignOrder[slot] (the web build's index, "design").
// Derived from the pinned effort table, so it is the same on every device;
// pinned again in test/fixtures/campaign_order.json.
import '../meta/pace.dart' show pressure;
import 'chapters.dart' show kLevelCount, kLevelsPerChapter;
import 'pace_table.dart';

/// Slot → design index (the generated level that slot plays).
final List<int> kCampaignOrder = _order();

/// Design index → slot (where a generated level sits on the map).
final List<int> kCampaignSlot = () {
  final s = List<int>.filled(kLevelCount, 0);
  for (var slot = 0; slot < kLevelCount; slot++) {
    s[kCampaignOrder[slot]] = slot;
  }
  return s;
}();

/// Difficulty score of each design level inside its chapter (finale excluded).
List<int> _order() {
  final out = <int>[];
  for (var c = 0; c < kLevelCount ~/ kLevelsPerChapter; c++) {
    final first = c * kLevelsPerChapter;
    final ids = [for (var k = 0; k < kLevelsPerChapter - 1; k++) first + k];
    double p(int d) => pressure(kLevelEffort[d].$1, kLevelEffort[d].$2);
    Map<int, int> rankBy(num Function(int) f) {
      final o = [...ids]..sort((a, b) {
          final x = f(a).compareTo(f(b));
          return x != 0 ? x : a.compareTo(b);
        });
      return {for (var r = 0; r < o.length; r++) o[r]: r};
    }

    final rp = rankBy(p), rt = rankBy((d) => kLevelEffort[d].$1);
    ids.sort((a, b) {
      final x = (rp[a]! + rt[a]!).compareTo(rp[b]! + rt[b]!);
      if (x != 0) return x;
      final y = p(a).compareTo(p(b));
      return y != 0 ? y : a.compareTo(b);
    });
    out
      ..addAll(ids)
      ..add(first + kLevelsPerChapter - 1); // the finale stays last
  }
  return out;
}
