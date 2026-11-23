// ===== F-5: BLENDER SPRITE ATLAS =====
// Sprites baked by tools/blender/bake_sprites.py (headless Blender, Cycles):
// one 256 px tile-sized frame per piece in assets/sprites/atlas.webp, rects in
// atlas.json. Every frame is drawn at tile size, centred on its tile.
import 'dart:convert';
import 'dart:ui';

import 'package:flutter/services.dart' show rootBundle;

class SpriteAtlas {
  SpriteAtlas(this.image, this.frames);

  final Image image;
  final Map<String, Rect> frames;

  /// [hd]: the 360 px set (E-6) for sharp screens and zoom; falls back to the
  /// 256 px set when it is missing.
  static Future<SpriteAtlas?> load({bool hd = false}) async {
    if (hd) {
      final a = await _load('atlas_hd');
      if (a != null) return a..hd = true;
    }
    return _load('atlas');
  }

  /// E-8: any other sprite sheet by name (e.g. 'snake', the UHD snake set).
  /// [scale] < 1 decodes it smaller (E-13: less memory where the full size
  /// would never be seen); every frame rect follows.
  static Future<SpriteAtlas?> loadNamed(String name, {double scale = 1}) => _load(name, scale: scale);

  /// Whether this is the 360 px HD set.
  bool hd = false;

  /// E-13: how this sheet was decoded (1 = full size).
  double decodeScale = 1;

  static Future<SpriteAtlas?> _load(String name, {double scale = 1}) async {
    try {
      final json = jsonDecode(await rootBundle.loadString('assets/sprites/$name.json')) as Map<String, dynamic>;
      final bytes = await rootBundle.load('assets/sprites/$name.webp'); // E-9: WebP (smaller APK)
      // E-13: decode straight at the size needed (a 0.5 scale is a quarter of the memory)
      final buffer = await ImmutableBuffer.fromUint8List(bytes.buffer.asUint8List());
      final desc = await ImageDescriptor.encoded(buffer);
      final k = scale.clamp(0.1, 1.0);
      final codec = await desc.instantiateCodec(
          targetWidth: k < 1 ? (desc.width * k).round() : null, targetHeight: k < 1 ? (desc.height * k).round() : null);
      final image = (await codec.getNextFrame()).image;
      final sx = image.width / desc.width, sy = image.height / desc.height;
      desc.dispose();
      buffer.dispose();
      final frames = <String, Rect>{
        for (final e in (json['frames'] as Map<String, dynamic>).entries)
          e.key: () {
            final r = (e.value as List).cast<num>();
            return Rect.fromLTWH(r[0] * sx, r[1] * sy, r[2] * sx, r[3] * sy);
          }(),
      };
      return SpriteAtlas(image, frames)..decodeScale = sx;
    } catch (_) {
      return null; // procedural fallback (e.g. a test without the asset)
    }
  }

  final Paint _paint = Paint()..filterQuality = FilterQuality.medium;

  bool has(String name) => frames.containsKey(name);

  // ===== G-3b: THEMED BOARD OBJECTS =====
  /// The board look's object set ('glass', 'clay', 'stone'; null = candy).
  /// Every lookup then prefers '[set]_[name]' (glass den, clay star, stone
  /// bead...) and falls back to the candy sprite when the set has no such piece.
  String? get objectSet => _set;
  set objectSet(String? v) {
    if (v == _set) return;
    _set = v;
    _alias.clear();
  }

  String? _set;
  final Map<String, String> _alias = {};
  String resolve(String name) {
    final s = _set;
    if (s == null) return name;
    return _alias.putIfAbsent(name, () => frames.containsKey('${s}_$name') ? '${s}_$name' : name);
  }

  /// Draws [name] at tile size [size], centred on [center], rotated by [angle]
  /// radians and optionally tinted (modulate) or faded.
  void draw(Canvas c, String name, Offset center, double size,
      {double angle = 0, double scale = 1, Color? tint, double opacity = 1}) {
    final src = frames[resolve(name)];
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

/// Many sprites in ONE draw call (Canvas.drawAtlas): the snake's body balls,
/// every track piece. Collect with [add], then [flush]; tints modulate like
/// [SpriteAtlas.draw]'s tint.
class SpriteBatch {
  SpriteBatch(this.atlas);
  final SpriteAtlas atlas;
  final List<RSTransform> _xf = [];
  final List<Rect> _src = [];
  final List<Color> _tint = [];
  final Paint _paint = Paint()..filterQuality = FilterQuality.medium;

  void add(String name, Offset center, double size, {double angle = 0, Color tint = const Color(0xFFFFFFFF)}) {
    final src = atlas.frames[atlas.resolve(name)];
    if (src == null) return;
    _xf.add(RSTransform.fromComponents(
        rotation: angle, scale: size / src.width, anchorX: src.width / 2, anchorY: src.height / 2, translateX: center.dx, translateY: center.dy));
    _src.add(src);
    _tint.add(tint);
  }

  void flush(Canvas c) {
    if (_xf.isEmpty) return;
    c.drawAtlas(atlas.image, _xf, _src, _tint, BlendMode.modulate, null, _paint);
    _xf.clear();
    _src.clear();
    _tint.clear();
  }
}
