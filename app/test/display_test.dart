// ===== E-6: SHARP + SMOOTH DISPLAYS =====
import 'package:flutter_test/flutter_test.dart';
import 'package:wiggle_loop/game/wiggle_game.dart';
import 'package:wiggle_loop/meta/progress.dart';
import 'package:wiggle_loop/meta/sky_mode.dart';
import 'package:wiggle_loop/scenes/board_view.dart';
import 'package:wiggle_loop/ui/calm_sky.dart';
import 'package:wiggle_loop/ui/sprites.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('HD sprites only where the screen would stretch the 256 px set', () {
    expect(WiggleGame.wantsHdSprites(0.67), isFalse); // 720p phone
    expect(WiggleGame.wantsHdSprites(1.0), isFalse); // 1080p phone
    expect(WiggleGame.wantsHdSprites(1.33), isTrue); // 1440p phone
    expect(WiggleGame.wantsHdSprites(2.0), isTrue); // 4K-class tablet
  });

  test('the HD atlas: every sprite of the 256 set, 360 px, within one 4096 texture (U-1: per world)', () async {
    for (final w in ['day', 'night', 'mono']) {
      final sd = await SpriteAtlas.load(look: SpriteLook(w));
      final hd = await SpriteAtlas.load(hd: true, look: SpriteLook(w));
      expect(sd, isNotNull);
      expect(hd, isNotNull);
      expect(hd!.hd, isTrue);
      expect(sd!.hd, isFalse);
      expect(hd.frames.keys.toSet(), sd.frames.keys.toSet(), reason: '$w: same pieces in both sets');
      expect(hd.frames.values.every((r) => r.width == 360 && r.height == 360), isTrue);
      expect(hd.image.width, lessThanOrEqualTo(4096));
      expect(hd.image.height, lessThanOrEqualTo(4096));
      sd.image.dispose();
      hd.image.dispose();
    }
  });

  test('the board bakes at the pixels it covers: zoom-sharp, 0.25 steps, one texture at most', () {
    expect(boardBakeScale(1, 1), 1);
    expect(boardBakeScale(1.33, 1), 1.5);
    expect(boardBakeScale(1, 2.6), 2.75);
    expect(boardBakeScale(3, 3.5), closeTo(kMaxBakePx / (kBoardPx + 96), 1e-9), reason: 'capped');
    expect(boardBakeScale(3, 3.5) * (kBoardPx + 96), lessThanOrEqualTo(kMaxBakePx + 1e-6));
  });

  test('the AMOLED sky is true black, always night, and saved', () {
    final (top, bottom) = skyAt(0.3, mode: SkyMode.amoled);
    expect(top.toARGB32(), 0xFF000000);
    expect(bottom.computeLuminance(), lessThan(0.02));
    expect(nightFor(SkyMode.amoled, 0), 1.0);
    expect(nightFor(SkyMode.calm, 0), 0.0);
    final p = Progress()
      ..sky = SkyMode.amoled
      ..highRefresh = false;
    final q = Progress.fromJson(p.toJson());
    expect(q.sky, SkyMode.amoled);
    expect(q.highRefresh, isFalse);
    expect(Progress.fromJson(Progress().toJson()).highRefresh, isTrue, reason: 'smooth by default');
  });
}
