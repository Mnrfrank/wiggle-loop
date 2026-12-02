// ===== S-1: THE NEW DESIGN'S RECORDS (beta) =====
// What the Neon design (the owner's mock-ups) keeps beside the campaign: the
// player's XP and rank (local, no servers), the longest combo, the haptic
// strength (Soft / Crisp / Heavy), whether the new design is on, and the Zen
// practice room's element filters. No currency (the owner: no gems). Pure:
// tested in test/neon_test.dart.
import 'dart:math' as math;

class NeonSave {
  int xp = 0;
  int bestCombo = 0;
  int hapticLevel = 1; // 0 Soft · 1 Crisp · 2 Heavy
  bool neonUi = true; // the new design (beta); off = the calm design
  final Map<String, bool> zenRules = {}; // Zen practice element filters (missing = on)
  int boosts = 0; // escapes with the boost held at some point

  bool zenRule(String id) => zenRules[id] ?? true;

  Map<String, Object> toJson() => {
        'xp': xp,
        'bestCombo': bestCombo,
        'haptic': hapticLevel,
        'ui': neonUi,
        'zen': zenRules,
        'boosts': boosts,
      };

  static NeonSave fromJson(Object? j) {
    final s = NeonSave();
    if (j is! Map) return s;
    int i(Object? v, int d) => v is int ? v : d;
    s.xp = math.max(0, i(j['xp'], 0));
    s.bestCombo = math.max(0, i(j['bestCombo'], 0));
    s.hapticLevel = i(j['haptic'], 1).clamp(0, 2);
    if (j['ui'] is bool) s.neonUi = j['ui'] as bool;
    s.boosts = math.max(0, i(j['boosts'], 0));
    final z = j['zen'];
    if (z is Map) {
      for (final e in z.entries) {
        if (e.value is bool) s.zenRules['${e.key}'] = e.value as bool;
      }
    }
    return s;
  }

  void copyFrom(NeonSave o) {
    xp = o.xp;
    bestCombo = o.bestCombo;
    hapticLevel = o.hapticLevel;
    neonUi = o.neonUi;
    boosts = o.boosts;
    zenRules
      ..clear()
      ..addAll(o.zenRules);
  }
}

// ===== XP + RANK (local) =====
const int kXpClear = 10, kXpReplay = 2, kXpPerStar = 5;

/// XP for one escape: a first clear, a replay, and each star beyond the best.
int escapeXp({required bool firstClear, required int newStars}) => (firstClear ? kXpClear : kXpReplay) + math.max(0, newStars) * kXpPerStar;

/// Player level from XP: each level needs a little more (50, 100, 150, …).
int playerLevel(int xp) => levelOf(xp).$1;

/// (level, XP into it, XP it needs).
(int, int, int) levelOf(int xp) {
  var lv = 1, need = 50, acc = 0;
  while (xp >= acc + need) {
    acc += need;
    lv++;
    need += 50;
  }
  return (lv, xp - acc, need);
}

const List<String> kRanks = [
  'Den Dweller', 'Track Turner', 'Loop Weaver', 'Circuit Runner', 'Star Chaser',
  'Gate Keeper', 'Portal Walker', 'Mosaic Maker', 'Celestial Navigator', 'Grand Wiggler',
];

String rankTitle(int level) => kRanks[math.min(kRanks.length - 1, (level - 1) ~/ 3)];
