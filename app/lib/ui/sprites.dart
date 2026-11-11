// ===== F-5: BLENDER SPRITE ATLAS =====
// Sprites baked by tools/blender/bake_sprites.py (headless Blender, Cycles):
// one 256 px tile-sized frame per piece in assets/sprites/atlas.png, rects in
// atlas.json. Every frame is drawn at tile size, centred on its tile.
import 'dart:convert';
import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/services.dart' show rootBundle;

class SpriteAtlas {
  SpriteAtlas(this.image, this.frames);

  final Image image;
  final Map<String, Rect> frames;

  static Future<SpriteAtlas?> load() async {
    try {
      final json = jsonDecode(await rootBundle.loadString('assets/sprites/atlas.json')) as Map<String, dynamic>;
      final bytes = await rootBundle.load('assets/sprites/atlas.png');
      final codec = await instantiateImageCodec(bytes.buffer.asUint8List());
      final image = (await codec.getNextFrame()).image;
      final frames = <String, Rect>{
        for (final e in (json['frames'] as Map<String, dynamic>).entries)
          e.key: () {
            final r = (e.value as List).cast<num>();
            return Rect.fromLTWH(r[0].toDouble(), r[1].toDouble(), r[2].toDouble(), r[3].toDouble());
          }(),
      };
      return SpriteAtlas(image, frames);
    } catch (_) {
      return null; // procedural fallback (e.g. a test without the asset)
    }
  }

  final Paint _paint = Paint()..filterQuality = FilterQuality.medium;

  bool has(String name) => frames.containsKey(name);

  /// Draws [name] at tile size [size], centred on [center], rotated by [angle]
  /// radians and optionally tinted (modulate) or faded.
  void draw(Canvas c, String name, Offset center, double size,
      {double angle = 0, double scale = 1, Color? tint, double opacity = 1}) {
    final src = frames[name];
    if (src == null) return;
    final p = _paint
      ..colorFilter = tint == null ? null : ColorFilter.mode(tint, BlendMode.modulate)
      ..color = Color.fromRGBO(255, 255, 255, opacity);
    final s = size * scale;
    if (angle == 0) {
      c.drawImageRect(image, src, Rect.fromCenter(center: center, width: s, height: s), p);
      return;
    }
    c.save();
    c.translate(center.dx, center.dy);
    c.rotate(angle);
    c.drawImageRect(image, src, Rect.fromCenter(center: Offset.zero, width: s, height: s), p);
    c.restore();
  }
}

/// Quarter turns -> radians.
double turnsToAngle(double turns) => turns * math.pi / 2;
