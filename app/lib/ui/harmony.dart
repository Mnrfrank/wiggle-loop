// ===== G-2: MENUS IN HARMONY WITH THE BOARD =====
// The menus have no fixed look of their own: they wear the player's board.
// One calm palette is derived from the board theme (Candy, Glass, Clay, Stone
// or the player's own mix) and every menu surface reads it at draw time — the
// level map, its cards and nodes, the daily/event cards, gallery, skins,
// settings, the board editor, the buttons and the glass. Change the board and
// the whole game follows at once.
//
// Rules: Candy gives back the original candy palette exactly. Every other look
// is derived from the board's own colours — cards from its tiles, text from its
// tray, the "done" colour from its joined track, the main action from its loose
// track (or a calm counterpart when that is too pale) — with soft contrast and
// text that always reads (tested on every preset and every swatch mix).
import 'dart:ui';

import 'package:flutter/painting.dart' show HSLColor;

import '../meta/board_theme.dart';
import 'theme.dart';

/// Which solid key a CandyButton is: the main action, the "go on" action, or a
/// plain white key. Resolved against [harmony] each time it is drawn.
enum Tone { play, next, key }

class Harmony {
  const Harmony({
    required this.ink,
    required this.inkSoft,
    required this.card,
    required this.cardLip,
    required this.play,
    required this.playLip,
    required this.next,
    required this.nextLip,
    required this.nodeLocked,
    required this.nodeLockedLip,
    required this.road,
    required this.roadLip,
    required this.smoke,
    required this.sheet,
    this.playText = Palette.white,
    this.nextText = Palette.white,
    required this.accentInk,
    this.rim = const Color(0xD9FFFFFF),
    this.neon = false,
  });

  /// S-1: the bright edge of frosted cards (white; electric cyan on Neon).
  final Color rim;

  /// S-1: the dark neon menus (cards are dark, text light).
  final bool neon;

  final Color ink, inkSoft; // text on cards
  final Color card, cardLip; // cards, white keys, nodes
  final Color play, playLip; // the ONE main action (PLAY)
  final Color next, nextLip; // done / go on (NEXT, RESUME, cleared nodes)
  final Color nodeLocked, nodeLockedLip;
  final Color road, roadLip; // the level map's road
  final Color smoke, sheet; // glass panels / a sheet over the frost
  // C-1: labels ON the PLAY / NEXT colours (white, or deep ink on a soft colour)
  final Color playText, nextText;
  final Color accentInk; // the main-action colour as TEXT on a card (prices, counts)

  // the names menus already use (one token per role)
  Color get hudBtn => card;
  Color get hudBtnLip => cardLip;
  Color get node => card;
  Color get nodeDone => next;
  Color get nodeDoneLip => nextLip;
  Color get overlay => ink.withValues(alpha: 0.6);

  Color face(Tone t) => switch (t) { Tone.play => play, Tone.next => next, Tone.key => card };
  Color lip(Tone t) => switch (t) { Tone.play => playLip, Tone.next => nextLip, Tone.key => cardLip };
  Color text(Tone t) => switch (t) { Tone.play => playText, Tone.next => nextText, Tone.key => ink };

  /// The original candy menus, unchanged.
  static const Harmony candy = Harmony(
    ink: Palette.ink,
    inkSoft: Palette.inkSoft,
    card: Palette.card,
    cardLip: Palette.cardLip,
    play: Palette.play,
    playLip: Palette.playLip,
    next: Palette.next,
    nextLip: Palette.nextLip,
    nodeLocked: Palette.nodeLocked,
    nodeLockedLip: Palette.nodeLockedLip,
    road: Palette.road,
    roadLip: Palette.roadLip,
    smoke: Color(0xB3161B2E),
    sheet: Color(0x9E161B2E),
    accentInk: Palette.playLip,
  );

  // ===== S-1: NEON MENUS =====
  /// Dark obsidian cards, light text, electric cyan for the main action and
  /// hot magenta for done / go on, gold stays for stars.
  static const Harmony neonMenus = Harmony(
    ink: Color(0xFFE6E8FA),
    inkSoft: Color(0xFFA9B4C8),
    card: Color(0xFF1C1F2F),
    cardLip: Color(0xFF0A0D1D),
    play: Color(0xFF00F5D4),
    playLip: Color(0xFF00A38D),
    next: Color(0xFFE20476),
    nextLip: Color(0xFF8E0048),
    nodeLocked: Color(0xFF26293A),
    nodeLockedLip: Color(0xFF14172A),
    road: Color(0xFF313445),
    roadLip: Color(0xFF1C1F2F),
    smoke: Color(0xCC0A0D1D),
    sheet: Color(0xB80A0D1D),
    playText: Color(0xFF00201A),
    nextText: Color(0xFFFFFFFF),
    accentInk: Color(0xFF26FEDC),
    rim: Color(0x9900F5D4),
    neon: true,
  );

  static double contrast(Color a, Color b) {
    final la = a.computeLuminance(), lb = b.computeLuminance();
    return ((la > lb ? la : lb) + 0.05) / ((la > lb ? lb : la) + 0.05);
  }

  static double _hueGap(double a, double b) {
    final d = (a - b).abs() % 360;
    return d > 180 ? 360 - d : d;
  }

  /// C-1: a calm, soft key colour of [hue] — never darkened toward red/navy
  /// to suit white text (that made every mix red or blue); a light key gets
  /// deep ink text instead.
  static Color _soft(double hue, double sat) => HSLColor.fromAHSL(1, hue, sat.clamp(0.36, 0.56), 0.63).toColor();

  /// White on [face] when it reads (large display text, >= 3:1), else [ink].
  static Color _label(Color face, Color ink) => contrast(Palette.white, face) >= 3 ? Palette.white : ink;

  /// How colourful a colour really is (HSL saturation calls near-white pale
  /// blues "fully saturated"; chroma doesn't).
  static double _chroma(Color c) {
    final v = [c.r, c.g, c.b]..sort();
    return v[2] - v[0];
  }

  static Color _lipOf(Color c) {
    final h = HSLColor.fromColor(c);
    return h.withLightness((h.lightness - 0.13).clamp(0.0, 1.0)).toColor();
  }

  /// The menus for a board [t].
  static Harmony of(BoardTheme t) {
    final c = kCandyTheme;
    final n = kNeonTheme;
    if (t.id == n.id && t.tray == n.tray && t.tile == n.tile && t.off == n.off && t.lit == n.lit) return neonMenus;
    if (t.tray == c.tray && t.tile == c.tile && t.off == c.off && t.lit == c.lit) return candy;
    final tray = HSLColor.fromColor(t.tray);
    final hue = tray.hue, sat = tray.saturation.clamp(0.18, 0.42);

    // cards: the board's tiles, lifted toward white (a dark tile gives light cards)
    final tileDark = t.tile.computeLuminance() < 0.35;
    final card = tileDark
        ? HSLColor.fromAHSL(1, hue, 0.25, 0.96).toColor()
        : Color.lerp(t.tile, Palette.white, 0.55)!;
    final cardLip = HSLColor.fromAHSL(1, hue, sat, 0.84).toColor();

    // text: the tray's own hue, deep enough to read anywhere on the cards
    var inkH = HSLColor.fromAHSL(1, hue, sat, 0.22);
    while (contrast(inkH.toColor(), card) < 8 && inkH.lightness > 0.08) {
      inkH = inkH.withLightness(inkH.lightness - 0.02);
    }
    final ink = inkH.toColor();
    var soft = 0.42;
    var inkSoft = Color.lerp(ink, card, soft)!;
    while (contrast(inkSoft, card) < 4.6 && soft > 0.1) {
      soft -= 0.04;
      inkSoft = Color.lerp(ink, card, soft)!;
    }

    // done / go on: the joined track's own colour, soft
    final lit = HSLColor.fromColor(t.lit);
    final next = _soft(lit.hue, lit.saturation);

    // the main action: the loose track's own colour when it has one (clay's
    // rose, stone's sand); a pale track borrows the tray's neighbouring hue —
    // never the opposite of "done" (that was red for every blue board)
    final off = HSLColor.fromColor(t.off);
    final own = _chroma(t.off) >= 0.12;
    var playHue = own ? off.hue : (hue + 35) % 360;
    var playSat = own ? off.saturation : 0.5;
    if (_hueGap(playHue, lit.hue) < 40) {
      playHue = own ? (hue + 35) % 360 : (hue - 35) % 360;
      playSat = 0.5;
    }
    if (_hueGap(playHue, lit.hue) < 40) playHue = (lit.hue + 120) % 360;
    final play = _soft(playHue, playSat);
    var acc = HSLColor.fromColor(play);
    while (contrast(acc.toColor(), card) < 4.6 && acc.lightness > 0.1) {
      acc = acc.withLightness(acc.lightness - 0.02);
    }

    final road = tileDark ? card : Color.lerp(t.tile, Palette.white, 0.3)!;
    return Harmony(
      ink: ink,
      inkSoft: inkSoft,
      card: card,
      cardLip: cardLip,
      play: play,
      playLip: _lipOf(play),
      next: next,
      nextLip: _lipOf(next),
      playText: _label(play, ink),
      nextText: _label(next, ink),
      accentInk: acc.toColor(),
      nodeLocked: HSLColor.fromAHSL(1, hue, sat, 0.8).toColor(),
      nodeLockedLip: HSLColor.fromAHSL(1, hue, sat, 0.64).toColor(),
      road: road,
      roadLip: Color.lerp(road, t.tray, 0.28)!,
      smoke: HSLColor.fromAHSL(0.7, hue, sat, 0.12).toColor(),
      sheet: HSLColor.fromAHSL(0.62, hue, sat, 0.12).toColor(),
    );
  }
}

/// The menus' palette right now (WiggleGame sets it whenever the board's look
/// changes; tests and tools start on candy).
Harmony harmony = Harmony.candy;
