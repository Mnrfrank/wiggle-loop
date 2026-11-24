// ===== O-1: TRAIL PARTY (what each crossed tile celebrates) =====
// The owner: "when the snake passes through tiles it makes little celebration
// popups ... arranged in a rhythm, colour coded to match the feel". This is
// the pure plan (tested in test/party_test.dart); lib/scenes/trail_party.dart
// draws it.
//
// Rhythm: the tiles a snake crosses are counted in bars of four. The first
// beat of each bar is the strong one (a pop ring, a glint sound, a firmer
// tick), every 8th tile opens a phrase (gems + confetti) and every 16th is a
// drop (a shimmer wave runs back along the trail). The beat strength sizes
// every burst, so a long route pulses like music.
//
// Colour: each tile takes the colour of the trail NOTE it rings (the snake's
// rising pentatonic, sfx_note0..9): low notes warm (coral → gold), high notes
// cool (mint → violet → pink), so what you hear and what you see climb
// together. Shape carries the beat too (rings, gems, a word), never hue alone.
//
// Shape: each piece celebrates its own way — a straight shoots streaks out of
// both ends, a corner flings a swoosh off its outer curve, a tee forks three
// ways, a cross / den / portal bursts all round.
//
// Combo: tiles crossed without the snake once waiting at a dead edge build a
// chain; at 4, 8, 12, 18, 24, 32 and 40 tiles it steps up ×2 … ×8 with a word
// and a rising sound. A bump (or a step back) ends the chain.
import 'dart:ui' show Color;

import '../board/edges.dart' show TileType;

/// How a piece throws its party.
enum PartyMotif { streak, swoosh, fork, burst }

PartyMotif motifOf(TileType t) => switch (t) {
      TileType.straight => PartyMotif.streak,
      TileType.corner => PartyMotif.swoosh,
      TileType.tee => PartyMotif.fork,
      _ => PartyMotif.burst,
    };

/// One colour per trail note (sfx_note0..9), warm → cool as the notes climb.
const List<Color> kNoteColours = [
  Color(0xFFFF6F7D), // coral
  Color(0xFFFF9A3C), // orange
  Color(0xFFF7C531), // gold
  Color(0xFFA8E05A), // lime
  Color(0xFF3CE0A8), // mint
  Color(0xFF22C8DC), // aqua
  Color(0xFF4FA9E0), // sky
  Color(0xFF8F7BF5), // violet
  Color(0xFFD56FE6), // orchid
  Color(0xFFFF84C6), // pink
];

/// The beat of the [n]th crossed tile (0 = the first tile out of the den).
class PartyBeat {
  PartyBeat(this.n)
      : beat = n % 4,
        phrase = n > 0 && n % 8 == 0,
        drop = n > 0 && n % 16 == 0,
        colour = kNoteColours[n % 10];

  final int n;

  /// 0..3 inside the bar (0 = the downbeat).
  final int beat;

  /// Every 8th tile opens a phrase; every 16th is a drop.
  final bool phrase, drop;
  final Color colour;

  bool get downbeat => beat == 0;

  /// Burst strength: downbeat 1, the "and" of the bar 0.7, the rest 0.5;
  /// phrases and drops push past 1.
  double get accent => drop
      ? 1.7
      : phrase
          ? 1.35
          : const [1.0, 0.5, 0.7, 0.5][beat];

  /// Which glint sound rings on a downbeat (the bars climb through four), or -1.
  int get sparkle => downbeat ? (n ~/ 4) % 4 : -1;

  /// Particles this beat throws at full effects ([scale]: 1 full, ~0.45 on a
  /// slow phone, 0 with reduce effects).
  int particles(double scale) => (scale * (8 + 10 * accent)).round();
}

/// The combo levels (×2 … ×8): tiles in the chain to reach each.
const List<int> kComboAt = [4, 8, 12, 18, 24, 32, 40];

/// The word each new level shouts (our own words).
const List<String> kComboWords = ['Nice!', 'Smooth!', 'Groovy!', 'Wiggly!', 'Unstoppable!', 'Dazzling!', 'Legendary!'];

/// The chain of tiles crossed without a stall.
class PartyCombo {
  int chain = 0;

  /// 1 (no combo yet) .. 8.
  int get level {
    var l = 1;
    for (final at in kComboAt) {
      if (chain >= at) l++;
    }
    return l;
  }

  /// One more tile crossed; returns the NEW level when the chain just stepped
  /// up (2..8), else null.
  int? tile() {
    final before = level;
    chain++;
    final now = level;
    return now > before ? now : null;
  }

  /// The snake waited at a dead edge / stepped back: the chain starts again.
  void stall() => chain = 0;

  static String word(int level) => kComboWords[(level - 2).clamp(0, kComboWords.length - 1)];
}

/// How much party the player gets.
enum PartyLevel {
  /// every particle, word and wave
  full,

  /// a slow phone (lowFx): fewer particles, no shimmer wave
  lite,

  /// reduce effects: the tile glaze and pipe flash only (no flying pieces,
  /// no words), still on the beat
  calm,

  /// the player switched celebrations off: the old white ring
  off,
}

PartyLevel partyLevelFor({required bool enabled, required bool reduceFx, required bool lowFx}) => !enabled
    ? PartyLevel.off
    : reduceFx
        ? PartyLevel.calm
        : lowFx
            ? PartyLevel.lite
            : PartyLevel.full;

double particleScale(PartyLevel l) => switch (l) {
      PartyLevel.full => 1.0,
      PartyLevel.lite => 0.45,
      _ => 0.0,
    };
