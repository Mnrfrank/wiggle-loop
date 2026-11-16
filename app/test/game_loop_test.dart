// ===== TEST LAB: GAME LOOP =====
// The three Firebase Test Lab scenarios, played headless through the real input
// path: each must pass every check with no error before it goes to real phones.
import 'dart:convert';

import 'package:flame_test/flame_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wiggle_loop/debug/game_loop.dart';
import 'package:wiggle_loop/game/wiggle_game.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  for (final n in GameLoop.names.keys) {
    testWithGame<WiggleGame>('Test Lab scenario $n (${GameLoop.names[n]}) plays through and passes', WiggleGame.new, (game) async {
      await game.ready();
      final run = game.startGameLoop(n, close: false);
      for (var i = 0; i < 60 * 60 * 12 && !game.gameLoop!.done; i++) {
        game.update(1 / 60);
        await Future<void>.delayed(Duration.zero);
        await game.ready();
      }
      await run;
      final r = jsonDecode(game.gameLoop!.report!) as Map<String, dynamic>;
      final failed = [for (final c in r['checks'] as List) if (c['ok'] != true) c];
      expect(failed, isEmpty, reason: '${r['checks']}');
      expect(r['errors'], isEmpty);
      expect(r['passed'], isTrue);
      expect((r['checks'] as List).length, greaterThan(2));
    }, timeout: const Timeout(Duration(minutes: 10)));
  }
}
