// ===== E-8: UHD SNAKE =====
// The studio snake set: every look has a head and a body bead, the eyes come
// in calm and scared, everything is 512 px, and heads/beads are baked white
// (bright but never clipped) so a skin's colour tints them exactly.
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:wiggle_loop/ui/sprites.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('the UHD snake set: head + body for every look, two pairs of eyes, 512 px, tintable white', () async {
    final a = await SpriteAtlas.loadNamed('snake');
    expect(a, isNotNull);
    final want = [
      for (final pre in ['', 'glass_', 'clay_', 'stone_']) ...['${pre}snake_head', '${pre}snake_body'],
      'snake_eyes',
      'snake_eyes_scared',
    ];
    expect(a!.frames.keys.toSet(), want.toSet());
    expect(a.frames.values.every((r) => r.width == 512 && r.height == 512), isTrue);
    expect(a.image.width, lessThanOrEqualTo(4096));
    final bytes = (await a.image.toByteData(format: ImageByteFormat.rawRgba))!;
    int lum(int x, int y) {
      final i = (y * a.image.width + x) * 4;
      return (bytes.getUint8(i) * 299 + bytes.getUint8(i + 1) * 587 + bytes.getUint8(i + 2) * 114) ~/ 1000;
    }

    for (final name in ['snake_head', 'snake_body', 'clay_snake_head', 'clay_snake_body']) {
      final r = a.frames[name]!;
      var top = 0;
      for (var y = r.top.toInt(); y < r.bottom.toInt(); y += 4) {
        for (var x = r.left.toInt(); x < r.right.toInt(); x += 4) {
          final i = (y * a.image.width + x) * 4 + 3;
          if (bytes.getUint8(i) > 250) top = top > lum(x, y) ? top : lum(x, y);
        }
      }
      expect(top, inInclusiveRange(200, 254), reason: '$name: white, bright, never clipped (top $top)');
    }
  });
}
