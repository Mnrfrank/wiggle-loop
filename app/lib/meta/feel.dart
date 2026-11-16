// ===== G-4: TOUCH + SOUND =====
// What every touch on the board sounds and feels like. Pure (no audio, no
// platform), so it is unit-tested; GameAudio plays the names, WiggleGame turns
// the Buzz into the phone's haptics.
//
//  * each rotatable piece has its own wooden click (corner light and high, the
//    cross deep), a turn back (counter-clockwise) a step lower;
//  * a joint that grows the den's route rings a glass chime that climbs a
//    pentatonic scale with the route's length, so building a long route plays
//    a rising tune; closing the route to the exit blooms a soft chord;
//  * a joint that joins loose pieces (not yet the den's route) gives a small
//    wooden "clack"; breaking the route lets a note slide down;
//  * a tile that will not turn (fixed, or under the snake) gives a dull thud.
// The joint sounds carry a short lead-in, so they land with the ~120 ms snap.
import 'dart:math' as math;

import '../board/edges.dart';

/// Haptic strength, lightest first (mapped to HapticFeedback in WiggleGame).
enum Buzz { none, tick, light, medium, heavy }

/// A sound to play (or none) and the haptic that goes with it.
typedef Touch = ({String? sound, Buzz buzz});

class Feel {
  /// Chain chimes in the asset set (sfx_chime0..14).
  static const chimes = 15;

  /// The click of [type] turning by [dir] quarter turns (+ is clockwise).
  static String rotateSound(TileType type, int dir) {
    final piece = switch (type) {
      TileType.straight => 'straight',
      TileType.tee => 'tee',
      TileType.cross => 'cross',
      _ => 'corner',
    };
    return 'sfx_rot_$piece${dir < 0 ? '_ccw' : ''}';
  }

  /// The chime for a den route [length] tiles long (the den itself counts as
  /// one, so the first piece joined to it rings the lowest note). Past the top
  /// note a long route keeps rippling through the top octave instead of
  /// repeating one note.
  static int chimeIndex(int length) {
    final i = math.max(0, length - 2);
    return i < chimes ? i : chimes - 5 + (i - chimes) % 5;
  }

  /// What a rotation that has just landed adds on top of its click.
  /// [before]/[after]: tiles joined to the den before and after the turn,
  /// [fresh]: the turn made at least one new joint.
  static Touch afterRotate({
    required int before,
    required int after,
    required bool fresh,
    required bool solvedBefore,
    required bool solvedAfter,
  }) {
    if (solvedAfter && !solvedBefore) return (sound: 'sfx_sealed', buzz: Buzz.medium);
    if (after > before) return (sound: 'sfx_chime${chimeIndex(after)}', buzz: Buzz.light);
    if (fresh) return (sound: 'sfx_link', buzz: Buzz.tick);
    if (after < before) return (sound: 'sfx_unlink', buzz: Buzz.none);
    return (sound: null, buzz: Buzz.none);
  }

  /// A turn that is refused (fixed piece, or the snake is on it).
  static const Touch refused = (sound: 'sfx_locked', buzz: Buzz.medium);

  /// A switch flipped on or off.
  static Touch switched(bool on) => (sound: on ? 'sfx_switch_on' : 'sfx_switch_off', buzz: Buzz.tick);

  /// Every sound effect G-4 adds (the audio preloads them; a test checks the files).
  static List<String> get sounds => [
    for (final p in const ['corner', 'straight', 'tee', 'cross']) ...['sfx_rot_$p', 'sfx_rot_${p}_ccw'],
    for (var i = 0; i < chimes; i++) 'sfx_chime$i',
    'sfx_link',
    'sfx_unlink',
    'sfx_sealed',
    'sfx_locked',
    'sfx_keydown',
    'sfx_keyup',
    'sfx_switch_on',
    'sfx_switch_off',
  ];
}
