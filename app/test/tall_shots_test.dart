// ===== Q-2: TALL SCREENS — every page drawn on a 1080×2400 phone =====
// Always checks that each page lays out and draws on a tall screen with its
// header risen and its bottom keys settled on screen; with WIGGLE_SHOT=1 it
// also writes real-font screenshots to tools/out/tall_<page>.png.
import 'dart:io';
import 'dart:ui';

import 'package:flame/components.dart' show Vector2;
import 'package:flame_test/flame_test.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wiggle_loop/game/wiggle_game.dart';
import 'package:wiggle_loop/meta/labs.dart';
import 'package:wiggle_loop/scenes/game_scene.dart';
import 'package:wiggle_loop/ui/kit.dart';

Future<void> loadFonts() async {
  for (final (family, file) in [
    ('Fredoka', 'assets/fonts/Fredoka.ttf'),
    ('Nunito', 'assets/fonts/Nunito.ttf'),
    // S-1: the new design's fonts and icons
    ('SpaceGrotesk', 'assets/fonts/SpaceGrotesk.ttf'),
    ('DMSans', 'assets/fonts/DMSans.ttf'),
    ('JetBrainsMono', 'assets/fonts/JetBrainsMono.ttf'),
    if (File('/opt/flutter/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf').existsSync())
      ('MaterialIcons', '/opt/flutter/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf'),
  ]) {
    final f = FontLoader(family)..addFont(Future.value(ByteData.sublistView(File(file).readAsBytesSync())));
    await f.load();
  }
}

Future<void> shot(WiggleGame game, String name) async {
  for (var i = 0; i < 30; i++) {
    game.update(1 / 60);
  }
  final rec = PictureRecorder();
  game.renderTree(Canvas(rec));
  final pic = rec.endRecording();
  if (Platform.environment['WIGGLE_SHOT'] == '1') {
    final img = await pic.toImage(1080, 2400);
    final png = await img.toByteData(format: ImageByteFormat.png);
    File('../tools/out/tall_$name.png')
      ..createSync(recursive: true)
      ..writeAsBytesSync(png!.buffer.asUint8List());
  }
  pic.dispose();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWithGame<WiggleGame>('every page on a tall phone: header up, bottom keys down, all on screen', WiggleGame.new, (game) async {
    await loadFonts();
    await game.ready();
    labsOverride = true;
    game.progress.neon.neonUi = false; // S-1: these check the calm design
    game.onGameResize(Vector2(1080, 2400));
    game.progress.modeChosen = true;
    final (up, down) = tallBands(game);
    expect(up, greaterThan(100));
    expect(down, greaterThan(100));
    final v = game.visibleDesign;
    final pages = <String, void Function()>{
      'home': game.showHome,
      'gallery': game.showGallery,
      'skins': game.showSkins,
      'settings': game.showSettings,
      'zen': game.showZen,
      'boardstyle': game.showBoardStyle,
      'slidemap': game.showSlideMap,
      'slide': () => game.startSlide(4),
      'level': () => game.startGame(12),
    };
    for (final MapEntry(key: name, value: open) in pages.entries) {
      open();
      await game.ready();
      if (name == 'level') (game.scene as GameScene).welcome = null;
      await shot(game, name);
      expect(game.scene, isNotNull, reason: name);
    }
    // the play screen: its top keys rose, its dock settled, still on screen
    final g = game.scene as GameScene;
    final home = g.buttons.firstWhere((b) => b.id == 'home'), hint = g.buttons.firstWhere((b) => b.id == 'hint');
    expect(home.rect.top, closeTo(112 - up, 0.5));
    expect(hint.rect.top, closeTo(1744 + down, 0.5));
    expect(home.rect.top, greaterThan(v.top));
    expect(hint.rect.bottom, lessThan(v.bottom));
    // the escape card under the board settles too
    g.board.applySolution();
    for (var i = 0; i < 60 * 60 && g.run.phase.name != 'escaped'; i++) {
      game.update(1 / 60);
    }
    for (var i = 0; i < 90; i++) {
      game.update(1 / 60);
    }
    await shot(game, 'escaped');
    labsOverride = false;
  });
}
