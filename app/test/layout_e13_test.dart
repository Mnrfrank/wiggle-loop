// ===== E-13: LAYOUT FIXES (the owner's checklist, seen on a 1080x2400 phone) =====
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:wiggle_loop/levels/chapters.dart';
import 'package:wiggle_loop/scenes/board_view.dart';
import 'package:wiggle_loop/scenes/home_scene.dart';
import 'package:wiggle_loop/ui/candy.dart' show plainCopy;

void main() {
  test('the exit chevron stays on screen on every board size (it clipped on 4x4)', () {
    for (final g in [4, 5, 6, 7, 8]) {
      final T = kBoardPx / g;
      // the exit tile at the right edge: its centre is half a tile in from the board edge
      final right = kBoardX + (g - 0.5) * T + exitChevronReach(T);
      final left = kBoardX + 0.5 * T - exitChevronReach(T);
      expect(right, lessThanOrEqualTo(1080 - 4), reason: '${g}x$g right');
      expect(left, greaterThanOrEqualTo(4), reason: '${g}x$g left');
    }
  });

  test('home map: the lowest chapter card clears the dock, level 1\'s stars clear the card', () {
    // screen y = kMapBottom - contentY at the lowest scroll
    final cardBottom = kMapBottom - (headerContentY(0) - 100);
    expect(kDockTop - cardBottom, greaterThanOrEqualTo(60), reason: 'card to dock');
    final cardTop = kMapBottom - (headerContentY(0) + 100);
    final starsBottom = kMapBottom - nodeContentY(0) + 58 + 26 + 16; // pebble radius + star row + star size
    expect(cardTop - starsBottom, greaterThanOrEqualTo(30), reason: 'stars to card');
  });

  test('the first hint reads "Tap = rotate clockwise · Hold = rotate back"', () {
    expect(plainCopy(kChapters[0].hints.first), 'Tap = rotate clockwise · Hold = rotate back');
  });

  // ===== E-14: THE MAP SNAKE NEVER COVERS ANOTHER LEVEL =====
  test('the snake on the current level clears the next and previous pebbles, and stays on screen', () {
    for (var i = 0; i < kLevelCount; i++) {
      final (side, _) = snakePerch(i);
      expect(side.distance, closeTo(1, 1e-9));
      Offset at(int k) => Offset(nodeX(k), -nodeContentY(k));
      // the furthest the bobbing head reaches: pebble 73 + 26 + 5
      final head = at(i) + side * (73 + 31);
      for (final k in [i - 1, i + 1]) {
        if (k < 0 || k >= kLevelCount) continue;
        // a neighbour pebble (58) + the head (~46) + breathing room
        expect((head - at(k)).distance, greaterThanOrEqualTo(58 + 46 + 12), reason: 'level ${i + 1} vs ${k + 1}');
      }
      expect(head.dx, inInclusiveRange(60, 1020), reason: 'level ${i + 1} on screen');
    }
  });
}
