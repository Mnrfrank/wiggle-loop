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

class WiggleApp extends StatefulWidget {
  const WiggleApp({super.key});

  @override
  State<WiggleApp> createState() => _WiggleAppState();
}

class _WiggleAppState extends State<WiggleApp> {
  final WiggleGame game = WiggleGame();

  @override
  Widget build(BuildContext context) {
    // Raw pointers carry the touch's hardware timestamp: the board decides tap
    // vs hold from those, never from frame/timer order.
    return Directionality(
      textDirection: TextDirection.ltr,
      child: Listener(
        behavior: HitTestBehavior.translucent,
        onPointerDown: (e) => game.pointerDown(e.pointer, e.localPosition, e.timeStamp),
        onPointerUp: (e) => game.pointerUp(e.pointer, e.localPosition, e.timeStamp),
        onPointerCancel: (e) => game.pointerCancel(e.pointer),
        child: GameWidget<WiggleGame>(game: game),
      ),
    );
  }
}
