// ===== C-2: CALM MAP =====
// Draws the home map through the whole day of the journey in every board look.
// A drawing error here (like a gradient a phone's renderer rejects) breaks the
// frame on a real phone, so it must fail the tests instead.
import 'dart:ui';

import 'package:flame_test/flame_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wiggle_loop/game/wiggle_game.dart';
import 'package:wiggle_loop/meta/board_theme.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWithGame<WiggleGame>('the calm map draws cleanly from dawn to night in every look, while scrolling', WiggleGame.new,
      (game) async {
    await game.ready();
    for (final t in kBoardThemes) {
      game.progress.board.pick(t.id);
      game.boardStyleChanged(save: false);
      for (final done in [0, 160, 330, 499]) {
        game.debugCommand('complete:$done');
        game.showHome();
        await game.ready();
        for (var f = 0; f < 40; f++) {
          game.update(1 / 60);
          final rec = PictureRecorder();
          game.render(Canvas(rec)); // throws if any draw is invalid
          rec.endRecording().dispose();
        }
        expect(game.sceneId, 'home');
      }
    }
  });
}
