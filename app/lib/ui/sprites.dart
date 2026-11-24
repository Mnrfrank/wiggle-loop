// ===== F-5: BLENDER SPRITE ATLAS =====
// Sprites baked by tools/blender/bake_sprites.py (headless Blender, Cycles):
// one 256 px tile-sized frame per piece in assets/sprites/atlas.webp, rects in
// atlas.json. Every frame is drawn at tile size, centred on its tile.
import 'dart:convert' show jsonDecode;
import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/services.dart' show rootBundle;

class SpriteAtlas {
  SpriteAtlas(this.image, this.frames);

  final Image image;
  final Map<String, Rect> frames;

  /// [hd]: the 360 px set (E-6) for sharp screens and zoom; falls back to the
  /// 256 px set when it is missing.
  ///
  /// E-13 [look]: keep only what one board look draws — the shared sprites
  /// plus that look's object set and tube kind (the full sheet holds all four
  /// looks: 29.7 MB of texture at 256 px; one look needs 11-17 MB). Null keeps
  /// everything.
  static Future<SpriteAtlas?> load({bool hd = false, SpriteLook? look}) async {
    SpriteAtlas? a;
    if (hd) {
      a = await _load('atlas_hd');
      a?.hd = true;
    }
    a ??= await _load('atlas');
    if (a == null || look == null) return a;
    // M-1: the Real look's photoreal sprites live in their own sheet, merged
    // in only while that look is on (ordinary looks never load it)
    SpriteAtlas? extra;
    if (look.objectSet == 'real') {
      if (a.hd) extra = await _load('atlas_real_hd');
      extra ??= await _load('atlas_real');
    }
    return a._trimmedTo(look, extra: extra);
  }

  /// The look this sheet was trimmed for (null: it holds every look).
  SpriteLook? look;

  /// Whether this sheet has the sprites [l] draws.
  bool covers(SpriteLook l) => look == null || look == l;

  SpriteAtlas _trimmedTo(SpriteLook l, {SpriteAtlas? extra}) {
    final keep = [
      for (final n in frames.keys)
        if (l.keeps(n)) n,
      ...?extra?.frames.keys,
    ]..sort();
    if (extra == null && keep.length == frames.length) return this..look = l;
    Rect frameOf(String n) => frames[n] ?? extra!.frames[n]!;
    var cell = 0.0;
    for (final n in keep) {
      cell = math.max(cell, math.max(frameOf(n).width, frameOf(n).height));
    }
    const pad = 2.0;
    final cols = math.sqrt(keep.length).ceil(), rows = (keep.length / cols).ceil();
    final step = cell + pad * 2;
    final rec = PictureRecorder();
    final c = Canvas(rec);
    final paint = Paint()..filterQuality = FilterQuality.none; // 1:1 copies
    final out = <String, Rect>{};
    for (var i = 0; i < keep.length; i++) {
      final fromExtra = !frames.containsKey(keep[i]);
      final src = frameOf(keep[i]);
      final dst = Rect.fromLTWH((i % cols) * step + pad, (i ~/ cols) * step + pad, src.width, src.height);
      c.drawImageRect(fromExtra ? extra!.image : image, src, dst, paint);
      out[keep[i]] = dst;
    }
    final pic = rec.endRecording();
    final img = pic.toImageSync((cols * step).ceil(), (rows * step).ceil());
    pic.dispose(); // N-1: the recording isn't needed once it is an image
    image.dispose(); // the full sheet goes
    extra?.image.dispose();
    return SpriteAtlas(img, out)
      ..hd = hd
      ..decodeScale = decodeScale
      ..look = l;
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
      // E-13: decode straight at the size needed (a 0.5 scale is a quarter of
      // the memory). instantiateImageCodecWithSize works on every platform
      // (ImageDescriptor doesn't exist on the web)
      final k = scale.clamp(0.1, 1.0);
      var w0 = 0, h0 = 0;
      final Codec codec;
      if (k < 1) {
        final buffer = await ImmutableBuffer.fromUint8List(bytes.buffer.asUint8List());
        codec = await instantiateImageCodecWithSize(buffer, getTargetSize: (w, h) {
          w0 = w;
          h0 = h;
          return TargetImageSize(width: (w * k).round(), height: (h * k).round());
        });
      } else {
        codec = await instantiateImageCodec(bytes.buffer.asUint8List());
      }
      final image = (await codec.getNextFrame()).image;
      final sx = k < 1 && w0 > 0 ? image.width / w0 : 1.0, sy = k < 1 && h0 > 0 ? image.height / h0 : 1.0;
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

// ===== E-13: ONE LOOK AT A TIME =====
/// What one board look draws from the sprite sheet: the shared sprites (candy
/// objects, slabs, candy track, medals, emblems, the snake ball...), its own
/// object set ('glass_' / 'clay_' / 'stone_' prefixed) and its tube kind
/// (`tube_SHAPE_KIND`).
class SpriteLook {
  const SpriteLook(this.objectSet, this.tubeKind);
  final String? objectSet, tubeKind;

  static const _sets = ['glass_', 'clay_', 'stone_', 'real_'];
  static const _tubes = ['_matte', '_stone', '_gloss'];

  bool keeps(String name) {
    for (final p in _sets) {
      if (name.startsWith(p)) return objectSet != null && p == '${objectSet}_';
    }
    if (name.startsWith('tube_')) {
      for (final t in _tubes) {
        if (name.endsWith(t)) return tubeKind != null && t == '_$tubeKind';
      }
    }
    return true;
  }

  @override
  bool operator ==(Object other) => other is SpriteLook && other.objectSet == objectSet && other.tubeKind == tubeKind;
  @override
  int get hashCode => Object.hash(objectSet, tubeKind);
}
