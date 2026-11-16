// ===== G-4: TOUCH + SOUND =====
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:wiggle_loop/board/board_state.dart';
import 'package:wiggle_loop/board/edges.dart';
import 'package:wiggle_loop/levels/generator.dart';
import 'package:wiggle_loop/meta/audio.dart';
import 'package:wiggle_loop/meta/feel.dart';
import 'package:wiggle_loop/meta/progress.dart';

void main() {
  test('every piece has its own click, a turn back sits lower', () {
    final names = {
      for (final t in [TileType.corner, TileType.straight, TileType.tee, TileType.cross]) Feel.rotateSound(t, 1),
    };
    expect(names.length, 4);
    expect(Feel.rotateSound(TileType.tee, -1), 'sfx_rot_tee_ccw');
    expect(Feel.rotateSound(TileType.straight, 2), 'sfx_rot_straight');
  });

  test('joint sounds: chime climbs with the route, chord on the exit, clack for loose joints', () {
    Touch f(int b, int a, {bool fresh = true, bool sb = false, bool sa = false}) =>
        Feel.afterRotate(before: b, after: a, fresh: fresh, solvedBefore: sb, solvedAfter: sa);
    expect(f(1, 2).sound, 'sfx_chime0', reason: 'first piece on the den: the lowest note');
    expect(f(5, 7).sound, 'sfx_chime5');
    expect(
      [for (var n = 16; n < 22; n++) Feel.chimeIndex(n)],
      [14, 10, 11, 12, 13, 14],
      reason: 'past the top note a long route ripples through the top octave',
    );
    expect(f(7, 9, sa: true).sound, 'sfx_sealed');
    expect(f(9, 9, sb: true, sa: true).sound, 'sfx_link', reason: 'the chord only on the turn that closes it');
    expect(f(3, 3).sound, 'sfx_link');
    expect(f(3, 3).buzz, Buzz.tick);
    expect(f(6, 2, fresh: false).sound, 'sfx_unlink');
    expect(f(3, 3, fresh: false).sound, isNull);
    expect(Feel.switched(true).sound, isNot(Feel.switched(false).sound));
  });

  test('building a real route plays a rising tune that ends in the chord', () {
    final table = LevelTable(
      LevelTable.parsePaintings(jsonDecode(File('assets/levels/paintings.json').readAsStringSync()) as Map<String, dynamic>),
    );
    for (final i in [0, 24, 60, 130, 260, 499]) {
      final b = BoardState(table.level(i));
      final chimes = <int>[];
      var sealed = 0;
      for (final c in b.level.meta!.path) {
        final t = b.at(c.x, c.y);
        if (!t.canRotate || t.def.solvedRot == null) continue;
        while (!sameEdges(t.type, t.turns, t.def.solvedRot!)) {
          final before = b.connected.length, sb = b.solved;
          final (_, fresh) = b.rotate(t, 1, 0, t.turns.toDouble());
          final s = Feel.afterRotate(
            before: before,
            after: b.connected.length,
            fresh: fresh.isNotEmpty,
            solvedBefore: sb,
            solvedAfter: b.solved,
          ).sound;
          if (s == 'sfx_sealed') sealed++;
          if (s != null && s.startsWith('sfx_chime')) chimes.add(int.parse(s.substring(9)));
        }
      }
      expect(sealed, greaterThanOrEqualTo(1), reason: 'level ${i + 1}: the chord when the route reaches the exit');
      expect(b.solved, isTrue);
      expect(chimes.length, greaterThan(2), reason: 'level ${i + 1}');
      // every growing joint rings the note of the route's new length (a turn
      // that passes a loose branch may break it and start lower again), so
      // building a whole route climbs well up the scale
      expect(chimes.reduce(math.max), greaterThanOrEqualTo(8), reason: 'level ${i + 1}: $chimes');
    }
  });

  test('every sound and loop the game loads is in the assets', () {
    for (final s in [...GameAudio.effects, ...Feel.sounds]) {
      expect(File('assets/audio/$s.wav').existsSync(), isTrue, reason: s);
    }
    for (final m in GameAudio.tracks) {
      expect(File('assets/audio/$m').existsSync(), isTrue, reason: m);
    }
    expect(GameAudio.tracks.length, kTrackCount);
    expect(GameAudio.trackNames.length, kTrackCount);
    expect(GameAudio.trackNames[kCalmTrack], 'Still');
    expect(Progress().track, kCalmTrack, reason: 'new players start on the calmest loop');
  });
}
