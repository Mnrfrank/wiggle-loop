// ===== E-10: BACK STAYS IN THE GAME =====
// The owner's report: Back from a menu or the gallery closed the app (Android
// predictive back never reached the game), and the gallery's swipe to Zen
// didn't work (an edge swipe is the phone's own Back gesture).
import 'package:flame_test/flame_test.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wiggle_loop/game/wiggle_game.dart';
import 'package:wiggle_loop/scenes/daily_panel.dart';
import 'package:wiggle_loop/scenes/event_panel.dart';
import 'package:wiggle_loop/scenes/home_scene.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWithGame<WiggleGame>('Back from every menu goes home; Back on home lets the system close the app', WiggleGame.new,
      (game) async {
    await game.ready();
    for (final open in [game.showGallery, game.showZen, game.showSkins, game.showSettings, game.showBoardStyle]) {
      open();
      await game.ready();
      expect(game.handleBack(), isTrue, reason: '${game.sceneId}: the game takes Back');
      await game.ready();
      expect(game.sceneId, 'home');
    }
    expect(game.handleBack(), isFalse, reason: 'home is the root');
  });

  testWithGame<WiggleGame>('no swipes between the gallery and Zen any more', WiggleGame.new, (game) async {
    await game.ready();
    game.showGallery();
    await game.ready();
    final g = game.scene!;
    g.pointerDown(1, const Offset(1000, 1000), 0); // in from the right edge (the phone's Back gesture)
    for (var k = 1; k <= 8; k++) {
      g.pointerMove(1, Offset(1000 - k * 100.0, 1000), k * 0.016);
    }
    g.pointerUp(1, const Offset(200, 1000), 0.15);
    await game.ready();
    expect(game.sceneId, 'gallery');
    game.showZen();
    await game.ready();
    final z = game.scene!;
    z.pointerDown(1, const Offset(100, 1000), 0);
    z.pointerUp(1, const Offset(900, 1000), 0.15);
    await game.ready();
    expect(game.sceneId, 'zen');
  });

  test('the home dock has room between its keys', () {
    const nav = [180.0, 540.0, 900.0];
    final keys = [for (final cx in nav) Rect.fromCenter(center: Offset(cx, kNavY), width: 240, height: 112)];
    expect(keys.first.top - kPlayRect.bottom, greaterThanOrEqualTo(44), reason: 'PLAY to the nav row');
    expect(kPlayRect.top - kDockTop, greaterThanOrEqualTo(30), reason: 'PLAY to the dock rim');
    expect(1904 - keys.first.bottom, greaterThanOrEqualTo(40), reason: 'nav row to the dock rim');
    expect(kPlayRect.left - (kEventBadge.dx + kEventBadgeR), greaterThanOrEqualTo(60), reason: 'event badge to PLAY');
    expect((kDailyBadge.dx - kDailyBadgeR) - kPlayRect.right, greaterThanOrEqualTo(60), reason: 'PLAY to daily badge');
    for (var i = 0; i + 1 < keys.length; i++) {
      expect(keys[i + 1].left - keys[i].right, greaterThanOrEqualTo(100));
    }
    expect(kEventBadge.dy + kEventBadgeR, lessThan(keys.first.top), reason: 'badges above the nav row');
  });
}
