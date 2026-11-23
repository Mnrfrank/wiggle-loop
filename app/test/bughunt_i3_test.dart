// ===== I-3: BUG HUNT REGRESSIONS =====
import 'dart:convert';
import 'dart:io';

import 'package:flame_test/flame_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wiggle_loop/game/wiggle_game.dart';
import 'package:wiggle_loop/levels/campaign_order.dart';
import 'package:wiggle_loop/levels/generator.dart';
import 'package:wiggle_loop/meta/pace.dart';
import 'package:wiggle_loop/scenes/game_scene.dart';
import 'package:wiggle_loop/scenes/home_scene.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('the map reaches the furthest OPEN level (a level left behind no longer cuts it off)', () {
    expect(mapLastShown(0), 499, reason: 'all 500 designed levels, as before the endless campaign');
    expect(mapLastShown(530), 574);
  });

  test('only a few endless chapters stay in memory, most recently used last', () {
    final table = LevelTable(LevelTable.parsePaintings(
        jsonDecode(File('assets/levels/paintings.json').readAsStringSync()) as Map<String, dynamic>));
    final some = [table.level(0)];
    for (var c = 20; c < 40; c++) {
      table.storeEndless(c, some);
    }
    expect(table.isEndlessCached(39), isTrue);
    expect(table.isEndlessCached(20), isFalse);
    var kept = 0;
    for (var c = 20; c < 40; c++) {
      if (table.isEndlessCached(c)) kept++;
    }
    expect(kept, LevelTable.kEndlessKept);
  });

  testWithGame<WiggleGame>('the "build ahead" tip opens the measured tight levels in their new place', WiggleGame.new, (game) async {
    await game.ready();
    game.progress
      ..modeChosen = true
      ..coached = true
      ..mode = GameMode.hard // the original boards (no little twins)
      ..unlocked = 500;
    final slot = kCampaignSlot[208];
    game.startGame(slot);
    await game.ready();
    expect((game.scene as GameScene).tip, isTrue, reason: 'generated level 209 lives at slot ${slot + 1} now');
    if (!kTightStarts.contains(kCampaignOrder[208])) {
      game.startGame(208);
      await game.ready();
      expect((game.scene as GameScene).tip, isFalse);
    }
  });

  testWithGame<WiggleGame>('a Zen level never prefetches campaign levels', WiggleGame.new, (game) async {
    await game.ready();
    game.startGame(742, zen: true);
    await game.ready();
    final s = game.scene as GameScene;
    s.buttons.firstWhere((b) => b.id == 'restart').onTap();
    expect(game.table.isEndlessCached(29), isFalse, reason: 'no endless chapter was made for a Zen pool index');
  });
}
