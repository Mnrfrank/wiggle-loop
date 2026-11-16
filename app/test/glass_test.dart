// ===== G-1: GLASS HUD =====
import 'dart:ui';

import 'package:flame_test/flame_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wiggle_loop/game/wiggle_game.dart';
import 'package:wiggle_loop/scenes/game_scene.dart';
import 'package:wiggle_loop/ui/candy.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  Future<GameScene> open(WiggleGame game) async {
    await game.ready();
    game.startGame(30);
    await game.ready();
    return game.gameScene!;
  }

  void tap(GameScene s, Offset p) {
    s.pointerDown(9, p, 0);
    s.pointerUp(9, p, 50);
  }

  testWithGame<WiggleGame>('the dock holds hint, focus and restart as glass keys; the main actions stay candy', WiggleGame.new,
      (game) async {
    final s = await open(game);
    CandyButton b(String id) => s.buttons.firstWhere((x) => x.id == id);
    for (final id in ['home', 'pause', 'hint', 'focus', 'restart']) {
      expect(b(id).visible, isTrue, reason: id);
      expect(b(id).look, ButtonLook.key, reason: id);
    }
    expect(b('hint').caption, 'Hint');
    expect(b('next').look, ButtonLook.candy);
    expect(b('retry').look, ButtonLook.candy);
    // every dock key is a comfortable touch target and they do not overlap
    final dock = [b('hint'), b('focus'), b('restart'), b('slowmo')];
    for (var i = 0; i < dock.length; i++) {
      expect(dock[i].rect.width, greaterThanOrEqualTo(150));
      if (i > 0) expect(dock[i].rect.left, greaterThanOrEqualTo(dock[i - 1].rect.right));
    }
    // restart from the dock reloads the level
    s.board.applySolution();
    tap(s, b('restart').rect.center);
    expect(s.board.solved, isFalse);
  });

  testWithGame<WiggleGame>('the pause sheet: resume, and three switches that change and save the settings', WiggleGame.new,
      (game) async {
    final s = await open(game);
    tap(s, s.buttons.firstWhere((x) => x.id == 'pause').rect.center);
    expect(s.paused, isTrue);
    // paused: only the sheet's buttons answer
    final hintsBefore = game.progress.hints;
    tap(s, s.buttons.firstWhere((x) => x.id == 'hint').rect.center);
    expect(game.progress.hints, hintsBefore);
    expect(game.progress.sound, isTrue);
    // (the switches sit at slots 0..2 of the sheet's bottom row)
    tap(s, const Offset(330, 1322));
    expect(game.progress.sound, isFalse);
    expect(game.audio.sound, isFalse);
    tap(s, const Offset(750, 1322));
    expect(game.progress.haptics, isFalse);
    tap(s, const Offset(330, 1322));
    expect(game.progress.sound, isTrue);
    tap(s, const Offset(540, 845)); // RESUME
    expect(s.paused, isFalse);
    // rendering the HUD (bar, chips, dock, sheet) into a picture never throws
    final rec = PictureRecorder();
    s.pause();
    s.renderTree(Canvas(rec));
    rec.endRecording().dispose();
  });
}
