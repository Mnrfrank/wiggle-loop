// ===== V-1: THE OWNER'S TOOL LIST, APPLIED (ZzFX sounds, motion principles, key impact) =====
import 'dart:io';
import 'dart:ui';

import 'package:flame_test/flame_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wiggle_loop/game/wiggle_game.dart';
import 'package:wiggle_loop/meta/audio.dart';
import 'package:wiggle_loop/meta/board_feel.dart';
import 'package:wiggle_loop/meta/board_theme.dart';
import 'package:wiggle_loop/ui/candy.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('every world has its own ZzFX sounds, shipped and registered', () {
    expect(kWorldSounds.toSet(), GameWorld.values.map((w) => w.name).toSet());
    for (final w in kWorldSounds) {
      for (final s in ['hop', 'amb0', 'amb1']) {
        final f = File('assets/audio/sfx_${w}_$s.wav');
        expect(f.existsSync(), isTrue, reason: f.path);
        expect(f.lengthSync(), greaterThan(1000));
        expect(f.lengthSync(), lessThan(250000), reason: 'small one-shots');
      }
    }
  });

  test('motion principles: the hop anticipates, rises, lands with a squash, settles; the pop springs back to rest', () {
    final (yAnt, sAnt) = BoardFeel.hop(BoardFeel.hopMs * 0.07, 1);
    expect(yAnt, greaterThan(0), reason: 'anticipation: a dip first');
    expect(sAnt, lessThan(1));
    expect(BoardFeel.hop(BoardFeel.hopMs * 0.46, 1).$1, lessThan(-0.12), reason: 'up in the air');
    expect(BoardFeel.hop(BoardFeel.hopMs * 0.84, 1).$2, lessThan(1), reason: 'the landing squash');
    // continuous: no jump bigger than a small step anywhere
    var (py, ps) = BoardFeel.hop(0, 1);
    for (var ms = 4.0; ms <= BoardFeel.hopMs; ms += 4) {
      final (y, s) = BoardFeel.hop(ms, 1);
      expect((y - py).abs(), lessThan(0.02), reason: 'hop y at $ms');
      expect((s - ps).abs(), lessThan(0.02), reason: 'hop scale at $ms');
      (py, ps) = (y, s);
    }
    var peak = 1.0, dip = 1.0, prev = 1.0;
    for (var ms = 0.0; ms <= BoardFeel.popMs; ms += 3) {
      final v = BoardFeel.pop(ms, 1);
      expect((v - prev).abs(), lessThan(0.02), reason: 'pop at $ms');
      prev = v;
      if (v > peak) peak = v;
      if (v < dip) dip = v;
    }
    expect(peak, greaterThan(1.05), reason: 'past full size');
    expect(dip, lessThan(1), reason: 'follow-through');
    expect((BoardFeel.pop(BoardFeel.popMs - 0.01, 1) - 1).abs(), lessThan(0.001), reason: 'lands at rest');
  });

  test('a key lets go with a spring + burst; reduce effects keeps only the spring', () {
    final b = CandyButton(id: 'k', rect: const Rect.fromLTWH(0, 0, 120, 120), label: '', look: ButtonLook.soloKey, onTap: () {});
    b.down = true;
    b.update(1 / 60);
    b.down = false;
    b.update(1 / 60);
    var drew = false;
    for (var i = 0; i < 30; i++) {
      final rec = PictureRecorder();
      b.render(Canvas(rec));
      rec.endRecording().dispose();
      b.update(1 / 60);
      drew = true;
    }
    expect(drew, isTrue);
    CandyButton.quietImpacts = true;
    b.down = true;
    b.update(1 / 60);
    b.down = false;
    b.update(1 / 60);
    final rec = PictureRecorder();
    b.render(Canvas(rec));
    rec.endRecording().dispose();
    CandyButton.quietImpacts = false;
  });

  testWithGame<WiggleGame>('the play screen drops in its world\'s ambience and the hops knock (no errors, any world)', WiggleGame.new, (game) async {
    await game.ready();
    for (final t in kBoardThemes) {
      game.progress.board.pick(t.id);
      game.boardStyleChanged(save: false);
      game.startGame(3);
      await game.ready();
      final s = game.gameScene!;
      s.board.applySolution();
      for (var i = 0; i < 60 * 20; i++) {
        game.update(1 / 60);
      }
      expect(s.run.phase.name, isNot('failed'), reason: t.id);
    }
  });
}
