// ===== T-1: THE TWIN POD + THE GLASS BLOOM (beta) =====

import 'dart:io';
import 'dart:ui';

import 'package:flame/components.dart' show Vector2;
import 'package:flame_test/flame_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wiggle_loop/game/wiggle_game.dart';
import 'package:wiggle_loop/meta/labs.dart';
import 'package:wiggle_loop/scenes/home_scene.dart';
import 'package:wiggle_loop/scenes/settings_scene.dart';
import 'package:wiggle_loop/scenes/slide_map_scene.dart';
import 'package:wiggle_loop/ui/tapestry.dart';

import 'tall_shots_test.dart' show loadFonts, shot;

void tap(HomeScene h, Offset p) {
  h.pointerDown(1, p, 0);
  h.pointerUp(1, p, 0.05);
}

Future<void> still(WiggleGame game, String name) async {
  final rec = PictureRecorder();
  game.renderTree(Canvas(rec));
  final pic = rec.endRecording();
  if (Platform.environment['WIGGLE_SHOT'] == '1') {
    final png = await (await pic.toImage(1080, 2400)).toByteData(format: ImageByteFormat.png);
    File('../tools/out/tall_$name.png').writeAsBytesSync(png!.buffer.asUint8List());
  }
  pic.dispose();
}

Rect key(HomeScene h, String id) => h.buttonsForTest.firstWhere((b) => b.id == id).rect;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));
  tearDown(() => labsOverride = false);

  testWithGame<WiggleGame>('beta: Lab + Settings share the pod; Settings blooms open, then settles', WiggleGame.new, (game) async {
    await loadFonts();
    await game.ready();
    labsOverride = true;
    game.onGameResize(Vector2(1080, 2400));
    game.progress.modeChosen = true;
    game.progress.seen.add('whatsnew.lab');
    game.showHome();
    await game.ready();
    var home = game.scene as HomeScene;
    for (var i = 0; i < 30; i++) {
      game.update(1 / 60);
    }
    await shot(game, 't1_pod');
    // Settings: the page opens with a bloom from the gear
    final gear = key(home, 'settings').center;
    tap(home, gear);
    await game.ready();
    final s = game.scene as SettingsScene;
    expect(s.bloom, isNotNull);
    expect(s.bloom!.origin, gear, reason: 'it blooms out of the key that was pressed');
    for (var f in [12, 24, 36]) {
      while (game.scene is SettingsScene && s.t < f / 60) {
        game.update(1 / 60);
      }
      await still(game, 't1_bloom_$f'); // no extra frames: the bloom as it is now
    }
    expect(s.bloom, isNotNull, reason: 'still opening at ~0.37 s');
    for (var i = 0; i < 60; i++) {
      game.update(1 / 60);
    }
    expect(s.bloom, isNull, reason: 'done in about a second, then a plain page');
    await shot(game, 't1_settings');
    // the Lab key opens Slide Lab
    game.showHome();
    await game.ready();
    home = game.scene as HomeScene;
    tap(home, key(home, 'labs').center);
    await game.ready();
    expect(game.scene, isA<SlideMapScene>());
  });

  testWithGame<WiggleGame>('stable: no Lab key, Settings where it was, no bloom', WiggleGame.new, (game) async {
    await game.ready();
    game.progress.modeChosen = true;
    game.showHome();
    await game.ready();
    final home = game.scene as HomeScene;
    expect(home.buttonsForTest.any((b) => b.id == 'labs'), isFalse);
    expect(key(home, 'settings'), const Rect.fromLTWH(918, 96, 120, 116));
    tap(home, key(home, 'settings').center);
    await game.ready();
    expect((game.scene as SettingsScene).bloom, isNull);
  });

  test('the bloom: covers the screen, cards rise in order, calm is quick and still', () {
    const view = Rect.fromLTWH(0, 0, 1080, 1920);
    final b = GlassBloom(const Offset(984, 154), own: const Color(0xFF3BA7FF));
    expect(b.radius(view), lessThan(10));
    b.update(0.3);
    final r0 = b.card(0).$1, r3 = b.card(3).$1;
    expect(r3, greaterThan(r0), reason: 'lower cards follow the ones above');
    b.update(1);
    expect(b.done, isTrue);
    expect(b.radius(view), greaterThan(const Offset(984, 154).distanceTo(view.bottomLeft)));
    expect(b.card(5), (0.0, 1.0));
    final calm = GlassBloom(Offset.zero, own: const Color(0xFF3BA7FF), calm: true);
    expect(calm.length, lessThan(0.5));
    expect(calm.card(2), (0.0, 1.0), reason: 'reduce effects: no moving cards');
  });
}

extension on Offset {
  double distanceTo(Offset o) => (this - o).distance;
}
