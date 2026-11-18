// ===== E-4: CHOOSE YOUR PACE =====
// Before the first level the player picks Easy · Medium · Hard; one tap picks
// and starts; the picker never returns; Settings keeps the choice.
import 'package:flame_test/flame_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wiggle_loop/game/wiggle_game.dart';
import 'package:wiggle_loop/meta/pace.dart';
import 'package:wiggle_loop/meta/progress.dart';
import 'package:wiggle_loop/scenes/home_scene.dart';
import 'package:wiggle_loop/scenes/mode_panel.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  Future<void> tap(WiggleGame game, Offset p) async {
    game.scene!.pointerDown(1, p, 0);
    game.scene!.pointerUp(1, p, 0.05);
    await game.ready();
  }

  for (final (row, mode) in [(0, GameMode.easy), (1, GameMode.normal), (2, GameMode.hard)]) {
    testWithGame<WiggleGame>('first PLAY asks for a pace: ${mode.label} picks and starts level 1', WiggleGame.new, (game) async {
      await game.ready();
      expect(game.progress.modeChosen, isFalse);
      await tap(game, const Offset(540, 1660)); // PLAY
      final home = game.scene as HomeScene;
      expect(home.modes.open, isTrue, reason: 'the picker, not the level');
      await tap(game, modeRow(row).center);
      expect(game.sceneId, 'game');
      expect(game.gameScene!.index, 0);
      expect(game.progress.mode, mode);
      expect(game.progress.modeChosen, isTrue);
      // little boards follow at once (level 1 is an Easy slot)
      expect(game.gameScene!.little, mode != GameMode.hard);
      // never asked again
      game.showHome();
      await game.ready();
      await tap(game, const Offset(540, 1660));
      expect(game.sceneId, 'game');
    });
  }

  testWithGame<WiggleGame>('tapping outside or back closes the picker without choosing', WiggleGame.new, (game) async {
    await game.ready();
    await tap(game, const Offset(540, 1660));
    final home = game.scene as HomeScene;
    expect(home.modes.open, isTrue);
    await tap(game, const Offset(540, 200)); // outside the card
    expect(home.modes.open, isFalse);
    expect(game.progress.modeChosen, isFalse);
    await tap(game, const Offset(540, 1660));
    expect(home.modes.open, isTrue);
    expect(game.handleBack(), isTrue);
    expect(home.modes.open, isFalse);
    expect(game.sceneId, 'home');
  });

  test('the choice is saved; the mode reads Medium', () {
    final p = Progress()..modeChosen = true;
    expect(Progress.fromJson(p.toJson()).modeChosen, isTrue);
    expect(Progress.fromJson(Progress().toJson()).modeChosen, isFalse);
    expect([for (final m in GameMode.values) m.label], ['Easy', 'Medium', 'Hard']);
  });
}
