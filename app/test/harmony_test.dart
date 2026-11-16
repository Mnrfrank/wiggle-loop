// ===== G-2: MENUS IN HARMONY WITH THE BOARD =====
import 'dart:ui';

import 'package:flame_test/flame_test.dart';
import 'package:flutter/painting.dart' show HSLColor;
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wiggle_loop/game/wiggle_game.dart';
import 'package:wiggle_loop/meta/board_theme.dart';
import 'package:wiggle_loop/ui/candy.dart';
import 'package:wiggle_loop/ui/glass.dart';
import 'package:wiggle_loop/ui/theme.dart';

double _gap(Color a, Color b) {
  final d = (HSLColor.fromColor(a).hue - HSLColor.fromColor(b).hue).abs() % 360;
  return d > 180 ? 360 - d : d;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    harmony = Harmony.candy;
  });

  test('candy keeps the original candy menus exactly', () {
    final h = Harmony.of(kCandyTheme);
    expect(identical(h, Harmony.candy), isTrue);
    expect(h.ink, Palette.ink);
    expect(h.card, Palette.card);
    expect(h.play, Palette.play);
    expect(h.next, Palette.next);
    expect(h.nodeLocked, Palette.nodeLocked);
    expect(h.road, Palette.road);
    // a candy board with another texture or scenery still keeps candy menus
    expect(identical(Harmony.of(kCandyTheme.copyWith(look: TubeLook.stone, scenery: Scenery.studio)), Harmony.candy), isTrue);
  });

  test('every preset and every swatch mix: calm, readable, two distinct actions', () {
    final sw = kThemeSwatches;
    var mixes = 0;
    for (final base in kBoardThemes) {
      for (final tray in sw['tray']!) {
        for (final tile in sw['tile']!) {
          for (final off in sw['off']!) {
            for (final lit in sw['lit']!) {
              final t = base.copyWith(tray: tray, tile: tile, off: off, lit: lit);
              final h = Harmony.of(t);
              final why = '${base.id} tray=$tray tile=$tile off=$off lit=$lit';
              if (identical(h, Harmony.candy)) continue;
              mixes++;
              expect(Harmony.contrast(h.ink, h.card), greaterThanOrEqualTo(7), reason: 'title text: $why');
              expect(Harmony.contrast(h.inkSoft, h.card), greaterThanOrEqualTo(4.5), reason: 'small text: $why');
              expect(Harmony.contrast(h.ink, h.cardLip), greaterThanOrEqualTo(4.5), reason: 'text on a card lip: $why');
              expect(Harmony.contrast(Palette.white, h.play), greaterThanOrEqualTo(2.5), reason: 'PLAY label: $why');
              expect(Harmony.contrast(Palette.white, h.next), greaterThanOrEqualTo(2.5), reason: 'NEXT label: $why');
              expect(_gap(h.play, h.next), greaterThanOrEqualTo(35), reason: 'main action vs done: $why');
              // calm: no neon — the solid keys stay below full saturation
              expect(HSLColor.fromColor(h.play).saturation, lessThanOrEqualTo(0.8), reason: why);
              expect(HSLColor.fromColor(h.next).saturation, lessThanOrEqualTo(0.8), reason: why);
              expect(h.card.computeLuminance(), greaterThan(0.7), reason: 'cards stay light: $why');
            }
          }
        }
      }
    }
    expect(mixes, greaterThan(16000));
  });

  test('the presets look like their boards: clay plays pink, the cards come from the tiles', () {
    final clay = Harmony.of(themeById('clay'));
    expect(_gap(clay.play, themeById('clay').off), lessThan(10), reason: 'pink track -> pink PLAY');
    expect(_gap(clay.next, themeById('clay').lit), lessThan(10), reason: 'blue joined track -> blue NEXT');
    expect(_gap(clay.ink, themeById('clay').tray), lessThan(10), reason: 'text in the tray colour');
    for (final id in ['glass', 'clay', 'stone']) {
      expect(identical(Harmony.of(themeById(id)), Harmony.candy), isFalse, reason: id);
    }
  });

  testWithGame<WiggleGame>('changing the board recolours the menus at once, even the screen already open', WiggleGame.new,
      (game) async {
    await game.ready();
    game.showBoardStyle();
    await game.ready();
    final key = CandyButton(id: 'k', rect: const Rect.fromLTWH(0, 0, 100, 100), label: 'x', tone: Tone.next, onTap: () {});
    expect(key.face, Palette.next);
    game.progress.board.pick('clay');
    game.boardStyleChanged();
    final clay = Harmony.of(themeById('clay'));
    expect(harmony.play, clay.play);
    expect(key.face, clay.next, reason: 'a button already on screen follows');
    expect(Glass.smoke, clay.smoke, reason: 'the glass is smoked in the board hue');
    game.progress.board.lit = kThemeSwatches['lit']![3];
    game.boardStyleChanged();
    expect(key.face, isNot(clay.next), reason: "the player's own colours carry through too");
    game.progress.board.pick('candy');
    game.boardStyleChanged();
    expect(identical(harmony, Harmony.candy), isTrue);
    expect(key.face, Palette.next);
  });
}
