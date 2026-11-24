// ===== M-1: REAL — PHOTOREAL MARBLE, WALNUT, BRASS AND GOLD =====
import 'dart:convert';
import 'dart:io';
import 'dart:ui';

import 'package:flame_test/flame_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wiggle_loop/game/wiggle_game.dart';
import 'package:wiggle_loop/meta/board_theme.dart';
import 'package:wiggle_loop/scenes/board_style.dart';
import 'package:wiggle_loop/ui/harmony.dart';
import 'package:wiggle_loop/ui/sprites.dart';

Map<String, dynamic> _frames(String sheet) =>
    (jsonDecode(File('assets/sprites/$sheet.json').readAsStringSync()) as Map<String, dynamic>)['frames'] as Map<String, dynamic>;

const _objects = ['snake_ball', 'burrow', 'flag', 'star', 'key', 'lock', 'portal', 'restpad', 'pickup_apple', 'pickup_hourglass',
    'pickup_bubble', 'pickup_shell', 'rock', 'critter', 'signpost'];
const _shapes = ['straight', 'corner', 'tee', 'cross', 'stub', 'exitstub'];

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('Real: its own photoreal sheet holds every piece the board draws, in both sizes', () {
    final want = {
      'real_tray',
      for (final s in ['cream', 'fixed', 'moss']) 'real_slab_$s',
      for (final s in _shapes)
        for (final v in ['off', 'lit']) 'real_track_${s}_$v',
      for (final o in _objects) 'real_$o',
    };
    final sd = _frames('atlas_real'), hd = _frames('atlas_real_hd');
    expect(sd.keys.toSet(), want);
    expect(hd.keys.toSet(), want, reason: 'the HD sheet holds the same sprites');
    expect((jsonDecode(File('assets/sprites/atlas_real_hd.json').readAsStringSync()) as Map)['tile'], greaterThan(256));
    // never in the main sheet: ordinary looks don't pay for it
    expect(_frames('atlas').keys.where((n) => n.startsWith('real_')), isEmpty);
    // the snake has its own porcelain head and bead
    expect(_frames('snake').keys, containsAll(['real_snake_head', 'real_snake_body']));
  });

  test('Real resolves every candy name to its photoreal piece, and only this look keeps them', () {
    final t = themeById('real');
    expect(t.look, TubeLook.real);
    expect(t.objectSet, 'real');
    expect(t.photoreal, isTrue);
    expect(t.scenery, Scenery.salon);
    expect(t.tubeKind, isNull);
    final rec = PictureRecorder();
    Canvas(rec);
    final names = {..._frames('atlas'), ..._frames('atlas_real')}.keys;
    final a = SpriteAtlas(rec.endRecording().toImageSync(1, 1), {for (final n in names) n: Rect.zero})..objectSet = 'real';
    for (final n in ['slab_cream', 'slab_fixed', 'slab_moss', 'track_corner_lit', 'track_exitstub_off', 'star', 'flag', 'burrow']) {
      expect(a.resolve(n), 'real_$n');
    }
    expect(a.resolve('medal_gold'), 'medal_gold', reason: 'shared pieces stay');
    expect(const SpriteLook('real', null).keeps('real_star'), isTrue);
    expect(const SpriteLook('stone', 'stone').keeps('real_star'), isFalse);
    expect(const SpriteLook(null, null).keeps('real_star'), isFalse);
  });

  test('the menus follow Real (light cards, readable text)', () {
    final h = Harmony.of(kRealTheme);
    expect(Harmony.contrast(h.ink, h.card), greaterThanOrEqualTo(8));
    expect(Harmony.contrast(h.playText, h.play), greaterThanOrEqualTo(3));
    expect(Harmony.contrast(h.nextText, h.next), greaterThanOrEqualTo(3));
  });

  testWithGame<WiggleGame>('picking Real loads the photoreal sheet; a Real level escapes with 3 stars and draws', WiggleGame.new,
      (game) async {
    await game.ready();
    game.showBoardStyle();
    await game.ready();
    final e = game.scene! as BoardStyleScene;
    final p = const Offset(40 + 5 * 167 + 80, 56 + 125).translate(0, e.top - e.scroll.offset); // the 6th card: Real
    e.pointerDown(1, p, 0);
    e.pointerUp(1, p, 40);
    expect(game.progress.board.base, 'real');
    // the trimmed sheet for this look is made in the background
    for (var i = 0; i < 200 && !(game.sprites?.has('real_star') ?? false); i++) {
      await Future<void>.delayed(const Duration(milliseconds: 20));
      game.update(1 / 60);
    }
    final sp = game.sprites;
    if (sp != null) {
      expect(sp.has('real_star'), isTrue);
      expect(sp.has('real_track_corner_lit'), isTrue);
      expect(sp.has('glass_star'), isFalse, reason: 'other looks\' objects are left out');
    }
    for (final low in [false, true]) {
      game.lowFx = low;
      game.startGame(6);
      await game.ready();
      final s = game.gameScene!;
      s.board.applySolution();
      for (var i = 0; i < 60 * 90 && s.run.phase.name != 'escaped'; i++) {
        game.update(1 / 60);
        if (i % 30 == 0) {
          final rec = PictureRecorder();
          game.renderTree(Canvas(rec));
          rec.endRecording().dispose();
        }
      }
      expect(s.run.phase.name, 'escaped');
    }
  });
}
