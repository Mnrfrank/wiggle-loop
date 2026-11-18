// ===== E-1: NAVIGATION =====
// Back (the title-bar key and the system button) returns to the page that
// opened a sub-page — the owner's reports: the board editor opened from
// Settings went back to Skins, and Skins opened from Settings went home.
import 'package:flame_test/flame_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wiggle_loop/game/wiggle_game.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWithGame<WiggleGame>('back returns to where you came from, through every route to the sub-pages', WiggleGame.new,
      (game) async {
    await game.ready();
    Future<void> go(void Function() f) async {
      f();
      await game.ready();
    }

    Future<String?> back() async {
      expect(game.handleBack(), isTrue);
      await game.ready();
      return game.sceneId;
    }

    // Settings -> Board look -> back = Settings (was: Skins)
    await go(game.showSettings);
    await go(game.showBoardStyle);
    expect(await back(), 'settings');
    expect(await back(), 'home');
    // Settings -> Skins -> back = Settings (was: Home)
    await go(game.showSettings);
    await go(game.showSkins);
    expect(await back(), 'settings');
    expect(await back(), 'home');
    // Home -> Skins -> back = Home
    await go(game.showSkins);
    expect(await back(), 'home');
    // Settings -> Skins -> Board look -> back -> back -> back = Skins, Settings, Home
    await go(game.showSettings);
    await go(game.showSkins);
    await go(game.showBoardStyle);
    expect(await back(), 'skins');
    expect(await back(), 'settings');
    expect(await back(), 'home');
    // Home -> Skins -> Board look: back = Skins, then Home
    await go(game.showSkins);
    await go(game.showBoardStyle);
    expect(await back(), 'skins');
    expect(await back(), 'home');
    // a sub-page never sends you back into a level
    await go(() => game.startGame(3));
    await go(game.showSettings);
    expect(await back(), 'home');
  });
}
