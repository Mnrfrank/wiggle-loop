// ===== E-5: EXIT BEACON =====
// The doorway in the tray rim must sit beside the exit: every exit of every
// board the player can meet is on the board's edge.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:wiggle_loop/levels/chapters.dart';
import 'package:wiggle_loop/levels/generator.dart';
import 'package:wiggle_loop/scenes/board_view.dart';

void main() {
  final table = LevelTable(LevelTable.parsePaintings(
      jsonDecode(File('assets/levels/paintings.json').readAsStringSync()) as Map<String, dynamic>));

  test('every exit (campaign, little boards, Zen) is on the board edge', () {
    final defs = [
      for (var i = 0; i < kLevelCount; i++) table.level(i),
      for (var i = 0; i < kLevelCount; i++) ?table.small(i),
      for (var k = 0; k < 500; k += 7) table.zen(k),
    ];
    for (final d in defs) {
      expect(exitSideOfOrNull(d.exit.x, d.exit.y, d.grid), isNotNull, reason: 'level ${d.index}');
    }
  }, timeout: const Timeout(Duration(minutes: 5)));
}
