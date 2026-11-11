// ===== F-1: APP ENTRY =====
// Wiggle Loop 2 — Flutter + Flame. One codebase for Android and iOS.
import 'package:flame/game.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'game/wiggle_game.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
  runApp(const WiggleApp());
}

class WiggleApp extends StatelessWidget {
  const WiggleApp({super.key});

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.ltr,
      child: GameWidget<WiggleGame>.controlled(gameFactory: WiggleGame.new),
    );
  }
}
