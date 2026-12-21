// ===== R-1: THE CANVAS REDESIGN (beta) + TEXTURE DETAIL =====

import 'package:flame/components.dart' show Vector2;
import 'package:flame_test/flame_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wiggle_loop/game/wiggle_game.dart';
import 'package:wiggle_loop/meta/board_theme.dart';
import 'package:wiggle_loop/meta/labs.dart';
import 'package:wiggle_loop/meta/progress.dart';
import 'package:wiggle_loop/meta/texture_tier.dart';
import 'package:wiggle_loop/scenes/home_scene.dart';
import 'package:wiggle_loop/scenes/slide_map_scene.dart';
import 'package:wiggle_loop/scenes/slide_scene.dart';
import 'package:wiggle_loop/scenes/whats_new.dart';
import 'package:wiggle_loop/ui/sprites.dart';

import 'tall_shots_test.dart' show loadFonts, shot;

void tap(HomeScene h, Offset p) {
  h.pointerDown(1, p, 0);
  h.pointerUp(1, p, 0.05);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));
  tearDown(() => labsOverride = false);
  labShots();

  group('texture tier', () {
    const flagship = DeviceClass(ramMb: 11500), mid = DeviceClass(ramMb: 3700), old = DeviceClass(ramMb: 1900);
    SpriteTier auto(double s, DeviceClass d, {bool beta = true, bool lowFx = false}) =>
        pickTier(choice: TextureChoice.auto, scale: s, device: d, beta: beta, lowFx: lowFx);

    test('auto follows the screen and the memory', () {
      expect(auto(1.0, flagship), SpriteTier.standard, reason: 'an ordinary screen never needs more');
      expect(auto(1.33, flagship), SpriteTier.ultra, reason: 'QHD+ flagship');
      expect(auto(1.33, mid), SpriteTier.hd, reason: 'sharp screen, not enough memory for Ultra');
      expect(auto(1.33, old), SpriteTier.standard, reason: 'U-3: a low-grade phone keeps the light set');
      expect(auto(1.33, const DeviceClass(ramMb: 8000, lowRam: true)), SpriteTier.standard, reason: 'U-3: a low-RAM phone too');
      expect(auto(1.33, DeviceClass.unknown), SpriteTier.hd, reason: 'unknown memory: never Ultra on a guess');
      expect(auto(2.4, flagship), SpriteTier.ultra, reason: 'deep focus zoom');
      expect(auto(1.33, flagship, lowFx: true), SpriteTier.hd, reason: 'a struggling phone steps down');
    });

    test('Ultra is beta only; manual choices win', () {
      expect(auto(1.33, flagship, beta: false), SpriteTier.hd, reason: 'stable keeps the E-6 behaviour');
      expect(auto(1.0, flagship, beta: false), SpriteTier.standard);
      for (final b in [true, false]) {
        expect(pickTier(choice: TextureChoice.standard, scale: 3, device: flagship, beta: b), SpriteTier.standard);
        expect(pickTier(choice: TextureChoice.hd, scale: 1, device: old, beta: b), SpriteTier.hd);
      }
      expect(pickTier(choice: TextureChoice.ultra, scale: 1, device: old, beta: true), SpriteTier.ultra);
      expect(pickTier(choice: TextureChoice.ultra, scale: 1, device: flagship, beta: false), SpriteTier.hd);
    });

    // ===== U-3: THE PHONE'S GRADE =====
    test('U-3: the phone\'s grade picks the set; flagships get Ultra everywhere', () {
      const top = DeviceClass(ramMb: 11500, cores: 8, perfClass: 33, sdk: 35, maxHz: 120);
      const high = DeviceClass(ramMb: 5900, cores: 8);
      const budget = DeviceClass(ramMb: 3800, cores: 4);
      expect(top.grade, DeviceGrade.top);
      expect(high.grade, DeviceGrade.high);
      expect(budget.grade, DeviceGrade.low, reason: '4 cores');
      expect(DeviceClass.unknown.grade, DeviceGrade.mid, reason: 'never guess an extreme');
      expect(auto(1.0, top), SpriteTier.ultra, reason: 'a flagship shows the studio set even on an ordinary screen');
      expect(auto(1.0, top, lowFx: true), SpriteTier.standard, reason: 'a struggling phone steps back down');
      expect(auto(1.0, high), SpriteTier.standard);
      expect(auto(1.33, high), SpriteTier.ultra);
      expect(auto(1.33, budget), SpriteTier.standard);
      expect(auto(1.33, budget, lowFx: true), SpriteTier.standard, reason: 'lowFx never lifts a low-grade phone to HD');
      expect(DeviceClass.fromMap({'ramMb': 11500, 'cores': 8, 'perfClass': 33, 'maxHz': 120.0, 'soc': 'SM8650'}).grade, DeviceGrade.top);
    });

    test('the choice cycles and saves', () {
      expect(TextureChoice.parse(null), TextureChoice.auto);
      expect(TextureChoice.parse('nonsense'), TextureChoice.auto);
      var c = TextureChoice.auto;
      final seen = <TextureChoice>[];
      for (var i = 0; i < 4; i++) {
        seen.add(c);
        c = c.next;
      }
      expect(seen.toSet().length, 4);
      expect(c, TextureChoice.auto);
      final p = Progress()..textures = 'ultra';
      expect(Progress.fromJson(p.toJson()).textures, 'ultra');
    });
  });

  group('Ultra sheets', () {
    // every look loads its own 512 px pages into ONE texture within 4096 px
    for (final t in kBoardThemes) {
      test('${t.id}: one sheet, every sprite the look draws', () async {
        final look = SpriteLook(t.objectSet);
        final std = await SpriteAtlas.load(look: look);
        final u = await SpriteAtlas.load(tier: SpriteTier.ultra, look: look);
        expect(std, isNotNull);
        expect(u, isNotNull);
        expect(u!.tier, SpriteTier.ultra, reason: 'the Ultra pages are shipped');
        expect(u.image.width, lessThanOrEqualTo(SpriteAtlas.kMaxSheet));
        expect(u.image.height, lessThanOrEqualTo(SpriteAtlas.kMaxSheet));
        // the same sprites as the standard sheet for this look (Real adds its own)
        expect(u.frames.keys.toSet(), containsAll(std!.frames.keys));
        // sharper than HD: frames are at least ~440 px (512, or a little less when the look holds many)
        final side = u.frames.values.map((r) => r.width).reduce((a, b) => a < b ? a : b);
        expect(side, greaterThan(440));
        std.image.dispose();
        u.image.dispose();
      });
    }
  });

  testWithGame<WiggleGame>('beta home: What\'s new once, TRY IT opens Slide Lab, the banner and NEW tag go', WiggleGame.new, (game) async {
    await loadFonts();
    await game.ready();
    labsOverride = true;
    game.onGameResize(Vector2(1080, 2400));
    game.progress.modeChosen = true;
    game.showHome();
    await game.ready();
    var home = game.scene as HomeScene;
    expect(home.whatsNew.open, isTrue, reason: 'the first beta map announces the update');
    expect(home.labBannerOn, isTrue);
    expect(home.labIsNew, isTrue);
    await shot(game, 'whatsnew');
    // Later closes it; it never comes back
    tap(home, kWhatsNewLater.center.translate(0, home.dockShift));
    expect(home.whatsNew.open, isFalse);
    await shot(game, 'home_beta');
    game.showHome();
    await game.ready();
    home = game.scene as HomeScene;
    expect(home.whatsNew.open, isFalse, reason: 'once only');
    expect(home.labBannerOn, isTrue, reason: 'the banner waits until Slide Lab is opened');
    // the banner opens Slide Lab
    tap(home, kLabBanner.center.translate(-200, -home.headerShift));
    await game.ready();
    expect(game.scene, isA<SlideMapScene>());
    game.showHome();
    await game.ready();
    home = game.scene as HomeScene;
    expect(home.labBannerOn, isFalse);
    expect(home.labIsNew, isFalse);
  });

  testWithGame<WiggleGame>('TRY IT and the banner ×', WiggleGame.new, (game) async {
    await game.ready();
    labsOverride = true;
    game.progress.modeChosen = true;
    game.showHome();
    await game.ready();
    var home = game.scene as HomeScene;
    tap(home, kWhatsNewTry.center.translate(0, home.dockShift));
    await game.ready();
    expect(game.scene, isA<SlideMapScene>());
    game.progress.seen.remove('lab.opened');
    game.showHome();
    await game.ready();
    home = game.scene as HomeScene;
    expect(home.labBannerOn, isTrue);
    expect(home.labNewTagOn, isFalse, reason: 'Y-2: one Lab promo at a time — the banner, not the tag too');
    tap(home, kLabBannerClose.center.translate(0, -home.headerShift));
    expect(home.labBannerOn, isFalse, reason: '× hides the banner');
    expect(game.scene, isA<HomeScene>());
    expect(home.labIsNew, isTrue, reason: 'the NEW tag stays until Slide Lab is opened');
    expect(home.labNewTagOn, isTrue, reason: 'with the banner gone the key carries the news');
  });

  testWithGame<WiggleGame>('stable build: no splash, no banner, three dock keys', WiggleGame.new, (game) async {
    await game.ready();
    game.progress.modeChosen = true;
    game.showHome();
    await game.ready();
    final home = game.scene as HomeScene;
    expect(home.whatsNew.open, isFalse);
    expect(home.labBannerOn, isFalse);
    expect(home.buttonsForTest.where((b) => ['gallery', 'zen', 'skins', 'labs'].contains(b.id)).length, 3);
    expect(game.progress.seen.contains('whatsnew.lab'), isFalse, reason: 'a later beta still shows it');
  });

  testWithGame<WiggleGame>('the splash waits for the pace picker / daily card, and Back closes it', WiggleGame.new, (game) async {
    await game.ready();
    labsOverride = true;
    game.showHome(pickPaceFor: 0);
    await game.ready();
    expect((game.scene as HomeScene).whatsNew.open, isFalse);
    game.showHome();
    await game.ready();
    final home = game.scene as HomeScene;
    expect(home.whatsNew.open, isTrue);
    expect(home.onBack(), isTrue);
    expect(home.whatsNew.open, isFalse);
  });

  testWithGame<WiggleGame>('Settings → Texture detail steps through the choices and reloads', WiggleGame.new, (game) async {
    await game.ready();
    labsOverride = true;
    expect(game.sprites, isNotNull);
    game.progress.textures = 'ultra';
    game.texturesChanged();
    for (var i = 0; i < 40 && game.sprites?.tier != SpriteTier.ultra; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }
    expect(game.sprites!.tier, SpriteTier.ultra);
    game.progress.textures = 'standard';
    game.texturesChanged();
    for (var i = 0; i < 40 && game.sprites?.tier != SpriteTier.standard; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }
    expect(game.sprites!.tier, SpriteTier.standard);
  });
}

// R-1: the Lab screens in the redesign (screenshots with WIGGLE_SHOT=1)
void labShots() {
  testWithGame<WiggleGame>('Lab map, Lab play (booster dock) and the super blast moment draw on a tall phone', WiggleGame.new, (game) async {
    await loadFonts();
    await game.ready();
    labsOverride = true;
    game.onGameResize(Vector2(1080, 2400));
    game.progress.modeChosen = true;
    game.showSlideMap();
    await game.ready();
    await shot(game, 'r1_labmap');
    game.progress.seen.add('slide.4');
    game.startSlide(4);
    await game.ready();
    await shot(game, 'r1_labplay');
    (game.scene as SlideScene).showBlastForTest('Solar flare!', 7);
    for (var i = 0; i < 25; i++) {
      game.update(1 / 60);
    }
    await shot(game, 'r1_blast');
    expect(game.scene, isA<SlideScene>());
  });

  test('Y-2: the map fades out under the header keys / banner, not further', () {
    for (final up in [0.0, 226.0]) {
      final (s0, e0) = headerFade(up, banner: false);
      expect(s0, greaterThanOrEqualTo(204 - up), reason: 'the map is gone behind the star chip / keys');
      expect(e0, greaterThan(s0));
      final (s1, e1) = headerFade(up, banner: true);
      expect(s1, greaterThan(kLabBanner.top - up), reason: 'gone behind the banner');
      expect(e1, greaterThan(kLabBanner.bottom - up), reason: 'faded only below the banner');
      expect(e1 - (kLabBanner.bottom - up), lessThan(160), reason: 'never eats the map');
    }
  });
}
