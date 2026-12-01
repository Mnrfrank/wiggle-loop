// ===== S-1: NEON LOOK + LAYOUT UPGRADES (beta) =====
import 'dart:ui' show Color;
import 'package:flame/components.dart' show Vector2;
import 'package:flame_test/flame_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wiggle_loop/game/wiggle_game.dart';
import 'package:wiggle_loop/meta/board_theme.dart';
import 'package:wiggle_loop/meta/labs.dart';
import 'package:wiggle_loop/scenes/game_scene.dart';
import 'package:wiggle_loop/scenes/home_scene.dart';
import 'package:wiggle_loop/neon/neon_home.dart';
import 'package:wiggle_loop/meta/neon_save.dart';
import 'package:wiggle_loop/board/routes.dart';
import 'package:wiggle_loop/board/snake.dart';
import 'package:wiggle_loop/ui/harmony.dart';

import 'tall_shots_test.dart' show loadFonts, shot;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));
  tearDown(() => labsOverride = false);

  test('Neon is a beta look; stable never offers it', () {
    expect(boardThemes.map((t) => t.id), isNot(contains('neon')));
    expect(themeById('neon').id, 'candy', reason: 'a stable build falls back');
    labsOverride = true;
    expect(boardThemes.last.id, 'neon');
    expect(themeById('neon'), kNeonTheme);
  });

  test('Neon menus read: light ink on dark cards, labels on the actions', () {
    final h = Harmony.of(kNeonTheme);
    expect(h, Harmony.neonMenus);
    expect(Harmony.contrast(h.ink, h.card), greaterThan(8));
    expect(Harmony.contrast(h.inkSoft, h.card), greaterThan(4.6));
    expect(Harmony.contrast(h.playText, h.play), greaterThan(4.5));
    expect(Harmony.contrast(h.nextText, h.next), greaterThan(4.5));
    expect(Harmony.contrast(h.accentInk, h.card), greaterThan(4.6));
    // a player's own mix on Neon goes back to the derived palette
    expect(Harmony.of(kNeonTheme.copyWith(lit: const Color(0xFFFF9A3C))).neon, isFalse);
  });

  testWithGame<WiggleGame>('the new design: every page draws on a tall phone and taps work', WiggleGame.new, (game) async {
    await loadFonts();
    await game.ready();
    labsOverride = true;
    game.onGameResize(Vector2(1080, 2400));
    final p = game.progress
      ..modeChosen = true
      ..seen.add('whatsnew.lab');
    for (var i = 0; i < 37; i++) {
      p.complete(i, i % 4 == 0 ? 2 : 3);
    }
    p.neon.xp = 420;
    game.showHome();
    await game.ready();
    expect(game.scene, isA<NeonHome>());
    expect(game.boardTheme.id, 'neon', reason: 'the first visit dresses the board in Neon');
    final pages = <String, void Function()>{
      'home': game.showHome,
      'mosaics': game.showGallery,
      'zen': game.showZen,
      'shop': game.showShop,
      'profile': game.showProfile,
      'level': () => game.startGame(37),
    };
    for (final MapEntry(key: name, value: open) in pages.entries) {
      open();
      await game.ready();
      if (name == 'level') (game.scene as GameScene).welcome = null;
      await shot(game, 'neon_$name');
      expect(game.scene, isNotNull, reason: name);
    }
    // the play screen: the new frame's keys, undo, ghost path, boost, then a real escape → the victory reveal
    final g = game.scene as GameScene;
    expect(g.neonPlay, isNotNull);
    g.buttons.firstWhere((b) => b.id == 'undo').onTap(); // nothing yet: a toast, no crash
    game.update(0.2);
    expect(g.neonPlay!.turnsMade, 0);
    final hints = game.progress.hints;
    g.buttons.firstWhere((b) => b.id == 'ghost').onTap();
    expect(game.progress.hints, hints - 1, reason: 'the ghost path costs one hint');
    await shot(game, 'neon_ghost');
    applyRoute(g.board, starChoices(g.board.level)[3]!);
    g.board.recompute(0);
    g.buttons.firstWhere((b) => b.id == 'speed15').onTap();
    for (var n = 0; n < 60 * 150 && g.run.phase != RunPhase.escaped; n++) {
      game.update(1 / 60);
      if (g.run.resting) g.run.resting = false;
    }
    expect(g.run.phase, RunPhase.escaped);
    expect(g.neonPlay!.boosted, isTrue);
    expect(game.progress.neon.xp, greaterThan(420), reason: 'an escape gives XP');
    for (var n = 0; n < 120; n++) {
      game.update(1 / 60);
    }
    await shot(game, 'neon_victory');
    final next = g.buttons.firstWhere((b) => b.id == 'next');
    expect(next.visible && next.rect.width > 300, isTrue, reason: 'NEXT LEVEL sits on the victory card');
    // the calm design is one switch away; stable never sees the new one
    game.progress.neon.neonUi = false;
    game.showHome();
    await game.ready();
    expect(game.scene, isA<HomeScene>());
    labsOverride = false;
    game.progress.neon.neonUi = true;
    expect(game.neonUi, isFalse);
  });

  test('XP levels and ranks', () {
    expect(levelOf(0), (1, 0, 50));
    expect(levelOf(50), (2, 0, 100));
    expect(levelOf(149), (2, 99, 100));
    expect(levelOf(150), (3, 0, 150));
    expect(rankTitle(1), 'Den Dweller');
    expect(rankTitle(99), 'Grand Wiggler');
    expect(escapeXp(firstClear: true, newStars: 3), 25);
    expect(escapeXp(firstClear: false, newStars: 0), 2);
    final n = NeonSave()
      ..xp = 7
      ..hapticLevel = 2
      ..zenRules['portals'] = false;
    final m = NeonSave.fromJson(n.toJson());
    expect((m.xp, m.hapticLevel, m.zenRule('portals'), m.zenRule('keys')), (7, 2, false, true));
  });
}
