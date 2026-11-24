// ===== O-1: TRAIL PARTY =====
import 'dart:convert';
import 'dart:io';
import 'dart:ui';

import 'package:flame/components.dart' show Vector2;
import 'package:flame_test/flame_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wiggle_loop/board/edges.dart';
import 'package:wiggle_loop/board/snake.dart' show Bumped;
import 'package:wiggle_loop/game/wiggle_game.dart';
import 'package:wiggle_loop/meta/audio.dart';
import 'package:wiggle_loop/meta/party.dart';
import 'package:wiggle_loop/meta/progress.dart';
import 'package:wiggle_loop/scenes/trail_party.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('the beat: bars of four, a phrase every 8 tiles, a drop every 16', () {
    expect([for (var n = 0; n < 8; n++) PartyBeat(n).beat], [0, 1, 2, 3, 0, 1, 2, 3]);
    expect(PartyBeat(0).downbeat, isTrue);
    expect(PartyBeat(8).phrase, isTrue);
    expect(PartyBeat(16).drop, isTrue);
    expect(PartyBeat(0).phrase, isFalse, reason: 'the first tile is a downbeat, not a phrase');
    expect(PartyBeat(16).accent, greaterThan(PartyBeat(8).accent));
    expect(PartyBeat(8).accent, greaterThan(PartyBeat(4).accent));
    expect(PartyBeat(4).accent, greaterThan(PartyBeat(6).accent));
    expect(PartyBeat(6).accent, greaterThan(PartyBeat(5).accent));
    // a glint on every downbeat, the bars climbing through four pitches
    expect([for (var n = 0; n < 20; n += 4) PartyBeat(n).sparkle], [0, 1, 2, 3, 0]);
    expect(PartyBeat(1).sparkle, -1);
  });

  test('colour follows the trail note: 10 distinct colours, warm low notes, cool high notes', () {
    expect(kNoteColours.map((c) => c.toARGB32()).toSet(), hasLength(10));
    for (var n = 0; n < 30; n++) {
      expect(PartyBeat(n).colour, kNoteColours[n % 10], reason: 'tile $n rings sfx_note${n % 10}');
    }
    double hue(Color c) {
      final r = c.r, g = c.g, b = c.b;
      final mx = [r, g, b].reduce((a, b) => a > b ? a : b), mn = [r, g, b].reduce((a, b) => a < b ? a : b);
      if (mx == mn) return 0;
      if (mx == r) return 60 * (((g - b) / (mx - mn)) % 6);
      if (mx == g) return 60 * ((b - r) / (mx - mn) + 2);
      return 60 * ((r - g) / (mx - mn) + 4);
    }

    final h0 = hue(kNoteColours[0]);
    expect(h0 < 60 || h0 > 330, isTrue, reason: 'the lowest note is warm (red wraps round the wheel)');
    expect(hue(kNoteColours[6]), inInclusiveRange(180, 260), reason: 'a high note is cool');
  });

  test('every piece celebrates its own way', () {
    expect(motifOf(TileType.straight), PartyMotif.streak);
    expect(motifOf(TileType.corner), PartyMotif.swoosh);
    expect(motifOf(TileType.tee), PartyMotif.fork);
    expect(motifOf(TileType.cross), PartyMotif.burst);
    expect(motifOf(TileType.den), PartyMotif.burst);
  });

  test('the combo: x2..x8 at 4/8/12/18/24/32/40 tiles, a stall starts it again', () {
    final c = PartyCombo();
    final ups = <int, int>{};
    for (var i = 1; i <= 45; i++) {
      final up = c.tile();
      if (up != null) ups[i] = up;
    }
    expect(ups, {4: 2, 8: 3, 12: 4, 18: 5, 24: 6, 32: 7, 40: 8});
    expect(c.level, 8);
    c.stall();
    expect(c.level, 1);
    expect(PartyCombo.word(2), 'Nice!');
    expect(PartyCombo.word(8), 'Legendary!');
    expect(kComboWords.toSet(), hasLength(kComboWords.length));
  });

  test('how much party: off, calm with reduce effects, lite on a slow phone', () {
    expect(partyLevelFor(enabled: false, reduceFx: false, lowFx: false), PartyLevel.off);
    expect(partyLevelFor(enabled: true, reduceFx: true, lowFx: false), PartyLevel.calm);
    expect(partyLevelFor(enabled: true, reduceFx: false, lowFx: true), PartyLevel.lite);
    expect(partyLevelFor(enabled: true, reduceFx: false, lowFx: false), PartyLevel.full);
    expect(PartyBeat(16).particles(particleScale(PartyLevel.full)), greaterThan(PartyBeat(16).particles(particleScale(PartyLevel.lite))));
    expect(PartyBeat(16).particles(particleScale(PartyLevel.calm)), 0);
  });

  test('the Blender pieces are all in the fx sheet, and every party sound exists', () {
    final j = jsonDecode(File('assets/sprites/fx.json').readAsStringSync()) as Map<String, dynamic>;
    final frames = (j['frames'] as Map).keys.toSet();
    expect(frames, containsAll([...kFxPieces, 'fx_ring', 'fx_jelly']));
    expect(j['tile'], 256);
    for (final s in GameAudio.effects.where((s) => s.startsWith('sfx_sparkle') || s.startsWith('sfx_combo') || s == 'sfx_wave')) {
      expect(File('assets/audio/$s.wav').existsSync(), isTrue, reason: s);
    }
    expect(GameAudio.effects.where((s) => s.startsWith('sfx_combo')), hasLength(7));
  });

  test('the Celebrations switch is saved (on by default) and survives a reset', () {
    expect(Progress().celebrate, isTrue);
    final p = Progress()..celebrate = false;
    expect(Progress.fromJson(jsonDecode(jsonEncode(p.toJson())) as Map<String, dynamic>).celebrate, isFalse);
    p.resetProgress();
    expect(p.celebrate, isFalse);
  });

  for (final (name, enabled, reduce, low) in [
    ('full', true, false, false),
    ('lite', true, false, true),
    ('calm', true, true, false),
    ('off', false, false, false),
  ]) {
    testWithGame<WiggleGame>('a long route parties on every tile ($name) and draws on every look', WiggleGame.new, (game) async {
      await game.ready();
      game.progress
        ..celebrate = enabled
        ..reduceFx = reduce;
      game.lowFx = low;
      for (final look in ['candy', 'real', 'classic']) {
        game.progress.board.pick(look);
        game.boardStyleChanged(save: false);
        game.startGame(350); // a big board: a long route
        await game.ready();
        final s = game.gameScene!;
        s.welcome = null;
        s.board.applySolution();
        var hits = 0, words = 0, maxAlive = 0;
        for (var i = 0; i < 60 * 150 && s.run.phase.name != 'escaped'; i++) {
          final before = s.view.party.lastHit;
          game.update(1 / 60);
          final h = s.view.party.lastHit;
          if (h != null && !identical(h, before)) {
            hits++;
            if (h.comboUp != null) words++;
          }
          final a = s.view.party.alive(s.view.nowMs);
          if (a > maxAlive) maxAlive = a;
          if (i % 10 == 0) {
            final rec = PictureRecorder();
            game.renderTree(Canvas(rec));
            rec.endRecording().dispose();
          }
        }
        expect(s.run.phase.name, 'escaped');
        expect(hits, s.run.cleared.length, reason: 'one party per crossed tile');
        expect(words, greaterThan(0), reason: 'a long unbroken run steps the combo up');
        expect(maxAlive, lessThanOrEqualTo(TrailParty.cap));
        if (!enabled || reduce) expect(maxAlive, 0, reason: 'no flying pieces when off or calm');
        if (enabled && !reduce) expect(maxAlive, greaterThan(0));
      }
    });
  }

  testWithGame<WiggleGame>('a bump ends the chain', WiggleGame.new, (game) async {
    await game.ready();
    game.startGame(40);
    await game.ready();
    final s = game.gameScene!;
    s.view.party.combo.chain = 10;
    s.view.onRunEvent(Bumped());
    expect(s.view.party.combo.chain, 0);
  });

  testWithGame<WiggleGame>('picture: a frame mid-party (WIGGLE_SHOT=1 writes it)', WiggleGame.new, (game) async {
    await game.ready();
    game.onGameResize(Vector2(1080, 1920));
    game.progress.board.pick(Platform.environment['WIGGLE_LOOK'] ?? 'candy');
    game.boardStyleChanged(save: false);
    game.startGame(460);
    await game.ready();
    final s = game.gameScene!;
    s.welcome = null;
    s.board.applySolution();
    var shots = 0;
    for (var i = 0; i < 60 * 150 && s.run.phase.name != 'escaped'; i++) {
      game.update(1 / 60);
      final h = s.view.party.lastHit;
      if (Platform.environment['WIGGLE_SHOT'] == '1' && h != null && h.beat.n == const [4, 8, 16][shots.clamp(0, 2)] && shots < 3 && !identical(h, _shotHit)) {
        _shotHit = h;
        for (var k = 0; k < 12; k++) {
          game.update(1 / 60);
        }
        final rec = PictureRecorder();
        game.renderTree(Canvas(rec));
        final img = await rec.endRecording().toImage(1080, 1920);
        final png = await img.toByteData(format: ImageByteFormat.png);
        File('../tools/out/party_$shots.png')
          ..createSync(recursive: true)
          ..writeAsBytesSync(png!.buffer.asUint8List());
        shots++;
      }
    }
    // ignore: avoid_print
    print('route tiles: ${s.run.cleared.length}, shots: $shots');
    expect(s.run.phase.name, 'escaped');
  });
}

Object? _shotHit;
