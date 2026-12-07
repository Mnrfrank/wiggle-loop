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

  // U-1: the menus are derived from the WORLD's colours (the colour editor is gone)
  test('every world: calm, readable menus with two distinct actions', () {
    for (final base in kBoardThemes) {
      final h = Harmony.of(base);
      final why = base.id;
      expect(Harmony.contrast(h.ink, h.card), greaterThanOrEqualTo(7), reason: 'title text: $why');
      expect(Harmony.contrast(h.inkSoft, h.card), greaterThanOrEqualTo(4.5), reason: 'small text: $why');
      expect(Harmony.contrast(h.ink, h.cardLip), greaterThanOrEqualTo(4.5), reason: 'text on a card lip: $why');
      expect(Harmony.contrast(h.playText, h.play), greaterThanOrEqualTo(3), reason: 'PLAY label: $why');
      expect(Harmony.contrast(h.nextText, h.next), greaterThanOrEqualTo(3), reason: 'NEXT label: $why');
      expect(Harmony.contrast(h.accentInk, h.card), greaterThanOrEqualTo(4.5), reason: 'accent text: $why');
      if (!base.mono) expect(_gap(h.play, h.next), greaterThanOrEqualTo(35), reason: 'main action vs done: $why');
      expect(HSLColor.fromColor(h.play).saturation, lessThanOrEqualTo(0.8), reason: why);
      expect(h.card.computeLuminance(), greaterThan(0.7), reason: 'cards stay light: $why');
    }
  });

  test('each world has its own menu colours', () {
    final plays = [for (final t in kBoardThemes) Harmony.of(t).play];
    expect(_gap(plays[0], plays[1]), greaterThanOrEqualTo(20), reason: 'Day vs Night PLAY');
  });

  testWithGame<WiggleGame>('changing the world recolours the menus at once, even the screen already open', WiggleGame.new,
      (game) async {
    await game.ready();
    game.showBoardStyle();
    await game.ready();
    final key = CandyButton(id: 'k', rect: const Rect.fromLTWH(0, 0, 100, 100), label: 'x', tone: Tone.next, onTap: () {});
    game.progress.board.pick('night');
    game.boardStyleChanged();
    final night = Harmony.of(themeById('night'));
    expect(harmony.play, night.play);
    expect(key.face, night.next, reason: 'a button already on screen follows');
    expect(Glass.smoke, night.smoke, reason: 'the glass is smoked in the world hue');
    game.progress.board.pick('day');
    game.boardStyleChanged();
    expect(key.face, Harmony.of(themeById('day')).next);
  });
}
