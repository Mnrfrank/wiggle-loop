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
      for (final pre in ['', 'glass_', 'clay_', 'stone_', 'real_']) ...['${pre}snake_head', '${pre}snake_body'], // M-1: + porcelain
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

    for (final name in ['snake_head', 'snake_body', 'clay_snake_head', 'clay_snake_body', 'real_snake_head', 'real_snake_body']) {
      final r = a.frames[name]!;
      final l = <int>[];
      for (var y = r.top.toInt(); y < r.bottom.toInt(); y += 2) {
        for (var x = r.left.toInt(); x < r.right.toInt(); x += 2) {
          final i = (y * a.image.width + x) * 4 + 3;
          if (bytes.getUint8(i) > 250) l.add(lum(x, y));
        }
      }
      l.sort();
      // the tint area is bright white without clipping; only a specular
      // catch-light (a sliver of the sprite) may reach pure white
      final p98 = l[(l.length * 0.98).floor()], clipped = l.where((v) => v >= 255).length / l.length;
      expect(p98, inInclusiveRange(190, 254), reason: '$name: bright, unclipped (p98 $p98)');
      expect(clipped, lessThan(0.01), reason: '$name: ${(clipped * 100).toStringAsFixed(2)} % clipped');
    }
  });
}
