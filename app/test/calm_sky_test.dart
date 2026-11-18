// E-2: the misty ridges move smoothly through every scroll, including the
// bounce past a page's top (negative scroll) where they used to jump.
import 'package:flutter_test/flutter_test.dart';
import 'package:wiggle_loop/meta/progress.dart';
import 'package:wiggle_loop/meta/sky_mode.dart';
import 'package:wiggle_loop/ui/calm_sky.dart';

void main() {
  test('ridge bands are continuous through 0 and across band wraps', () {
    for (final (k, period) in [(0.12, 760.0), (0.3, 980.0), (0.55, 1240.0), (0.22, 760.0)]) {
      // the same ridge shape must sit at the same place a hair either side of
      // any scroll: collect (y -> shape) for bands -2..6 and compare
      Map<int, int> at(double s) => {for (var b = -2; b < 7; b++) ridgeBand(s * k, period, b).$1.round(): ridgeBand(s * k, period, b).$2};
      for (var s = -400.0; s <= 6000; s += 0.5) {
        final a = at(s), c = at(s + 0.5);
        var matched = 0;
        a.forEach((y, shape) {
          for (final d in [0, 1, -1]) {
            if (c[y + d] != null) {
              expect(c[y + d], shape, reason: 'k=$k s=$s y=$y');
              matched++;
              return;
            }
          }
        });
        expect(matched, greaterThanOrEqualTo(7), reason: 'k=$k s=$s');
      }
    }
  });

  test('E-2: the four skies are distinct, the clock follows the day', () {
    for (final t in [0.0, 0.3, 0.6, 0.9]) {
      final seen = {for (final m in SkyMode.values) skyAt(t, mode: m).$1.toARGB32()};
      expect(seen.length, greaterThanOrEqualTo(3), reason: 'calm/vivid/board differ at t=$t');
    }
    expect(clockJourney(2), 1.0); // night
    expect(clockJourney(6.5), 0.0); // dawn
    expect(clockJourney(13), closeTo(0.4, 1e-9)); // noon
    expect(clockJourney(19), closeTo(0.8, 1e-9)); // dusk
    expect(nightAt(clockJourney(23)), closeTo(1.0, 1e-9));
    for (var h = 0.0; h < 24; h += 0.25) {
      expect(clockJourney(h), inInclusiveRange(0.0, 1.0));
    }
  });

  test('E-2: the sky choice is saved', () {
    final p = Progress()..sky = SkyMode.vivid;
    expect(Progress.fromJson(p.toJson()).sky, SkyMode.vivid);
    expect(Progress.fromJson(Progress().toJson()).sky, SkyMode.calm);
  });
}
