// ===== C-3: SETTINGS =====
import 'dart:ui';

import 'package:flame_test/flame_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wiggle_loop/game/wiggle_game.dart';
import 'package:wiggle_loop/meta/progress.dart';
import 'package:wiggle_loop/scenes/settings_scene.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWithGame<WiggleGame>('settings: switches, track chips and volume dots change and save; every row draws', WiggleGame.new,
      (game) async {
    await game.ready();
    game.showSettings();
    await game.ready();
    final s = game.scene! as SettingsScene;
    void tapRow(String id, {double x = 540}) => s.tapContent(Offset(x, s.rowCenter(id)));
    final p = game.progress;
    // the play-test's screen positions are these rows (330 + centre)
    expect([for (final id in ['music', 'sound', 'haptics', 'reduceFx']) (330 + s.rowCenter(id)).round()], [478, 854, 1222, 1350]);
    expect((330 + s.rowCenter('tracks')).round(), 608);
    expect((330 + s.rowCenter('musicLevel')).round(), 732);

    for (final (id, get) in [
      ('music', () => p.music),
      ('sound', () => p.sound),
      ('haptics', () => p.haptics),
      ('reduceFx', () => p.reduceFx),
      ('focus', () => p.focus),
    ]) {
      final was = get();
      tapRow(id);
      expect(get(), !was, reason: id);
      tapRow(id);
      expect(get(), was, reason: id);
    }
    tapRow('tracks', x: 192 + 2 * 232);
    expect(p.track, 2);
    tapRow('musicLevel', x: 560 + 2 * 108);
    expect(p.musicLevel, 2);
    expect(game.audio.musicLevel, 0.5);
    tapRow('musicLevel', x: 560 + 2 * 108); // the lit top dot again: off
    expect(p.musicLevel, 0);
    tapRow('sfxLevel', x: 560 + 3 * 108);
    expect(p.sfxLevel, 3);
    // saved: a fresh load reads them back
    final back = Progress.fromJson(p.toJson());
    expect((back.track, back.musicLevel, back.sfxLevel), (2, 0, 3));
    // every row draws, the whole page, scrolled to the end too
    for (final off in [0.0, s.scroll.max]) {
      s.scroll.jumpTo(off);
      for (var f = 0; f < 10; f++) {
        game.update(1 / 60);
        final rec = PictureRecorder();
        game.render(Canvas(rec));
        rec.endRecording().dispose();
      }
    }
    // the look rows open their pages
    s.tapContent(Offset(540, s.rowCenter('board')));
    await game.ready();
    expect(game.sceneId, 'boardstyle');
  });
}
