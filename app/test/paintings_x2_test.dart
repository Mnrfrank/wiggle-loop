// ===== X-2: HEAVENLY PAINTINGS + PAGE POLISH =====
// The same chapter pictures in a new look: each sits on its own little heaven
// (dawn gradient, sunburst, rays, clouds, stardust), the unpainted outline is
// a dotted thread, the painted part a glowing trail → gold → rose ribbon,
// a finished one gilded. Checks every chapter painting draws at every stage,
// both looks, still and animated, and the audit's glyph fix.
import 'dart:io';
import 'dart:ui';

import 'package:flame_test/flame_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wiggle_loop/game/wiggle_game.dart';
import 'package:wiggle_loop/meta/skins.dart';
import 'package:wiggle_loop/ui/kit.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWithGame<WiggleGame>('every chapter painting draws at every stage, both looks', WiggleGame.new, (game) async {
    await game.ready();
    for (final c in [for (var i = 0; i < 20; i++) i, 20, 57, 999]) {
      final pts = game.table.chapterPainting(c);
      expect(pts, isNotNull, reason: 'chapter $c');
      for (final f in [0.0, 0.04, 0.5, 1.0]) {
        for (final sky in [true, false]) {
          final rec = PictureRecorder();
          final canvas = Canvas(rec);
          drawPainting(canvas, const Rect.fromLTWH(10, 10, 300, 300), pts!, f, kSkins[c % kSkins.length].trail, sky: sky, pad: sky ? 24 : 0);
          drawPainting(canvas, const Rect.fromLTWH(10, 10, 100, 100), pts, f, kSkins.first.trail, still: false, sky: sky, pad: 8);
          paintingShine(canvas, RRect.fromRectXY(const Rect.fromLTWH(10, 10, 300, 300), 20, 20), c * 0.7);
          rec.endRecording().dispose();
        }
      }
    }
  });

  testWithGame<WiggleGame>('X-3: round heavenly windows draw (the chapter welcome), still and growing', WiggleGame.new, (game) async {
    await game.ready();
    for (final c in [0, 5, 13, 19, 400]) {
      final pts = game.table.chapterPainting(c)!;
      for (final f in [0.0, 0.3, 1.0]) {
        final rec = PictureRecorder();
        drawPainting(Canvas(rec), Rect.fromCircle(center: const Offset(540, 600), radius: 230), pts, f, kSkins.first.trail,
            pad: 74, round: true, still: f >= 1);
        rec.endRecording().dispose();
      }
    }
  });

  test('heaven tones stay pastel and the ribbon ends warm on every skin', () {
    for (final s in kSkins) {
      final (top, mid, low, rose) = heavenTones(s.trail);
      for (final col in [top, mid, low]) {
        expect(col.computeLuminance(), greaterThan(0.55), reason: '${s.id} sky is light');
      }
      expect(rose.r, greaterThan(rose.b * 0.9), reason: '${s.id} rose leans warm');
    }
  });

  test('audit: on-screen world text uses words, not a ★ glyph the fonts lack', () {
    final src = File('lib/scenes/board_style.dart').readAsStringSync();
    expect(RegExp(r"'[^'\n]*★[^'\n]*'").hasMatch(src), isFalse);
  });

  // ===== X-4: LIVING PAINTINGS =====
  test('X-4: a painting traces itself in once, eased, and calm skips it', () {
    final seen = <int, double>{};
    expect(paintingReveal(seen, 3, 10), 0); // first sight: starts now
    final mid = paintingReveal(seen, 3, 10.9);
    expect(mid, inExclusiveRange(0.5, 1)); // ease-out: past half by mid-way
    expect(paintingReveal(seen, 3, 12), 1);
    expect(paintingReveal(seen, 3, 99), 1); // stays drawn
    expect(paintingReveal(<int, double>{}, 1, 0, calm: true), 1);
    // the rim draws without error, still or turning
    final rec = PictureRecorder();
    final c = Canvas(rec);
    final w = RRect.fromRectAndRadius(const Rect.fromLTWH(0, 0, 300, 300), const Radius.circular(30));
    goldenRim(c, w, 2.5, glow: 0.5);
    goldenRim(c, w, 2.5, calm: true);
    goldenRim(c, w, 2.5, glow: 0); // nothing painted: no rim
    rec.endRecording().dispose();
  });
}
