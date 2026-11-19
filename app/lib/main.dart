// ===== F-1: APP ENTRY =====
// Wiggle Loop 2 — Flutter + Flame. One codebase for Android and iOS.
import 'package:flame/game.dart';
import 'package:flutter/gestures.dart' show PointerScrollEvent;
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

class _WiggleAppState extends State<WiggleApp> with WidgetsBindingObserver {
  final WiggleGame game = WiggleGame()..backgroundPrep = true; // E-9

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  // backgrounding mid-run pauses the level
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      game.onAppShown();
    } else {
      game.onAppHidden();
    }
  }

  // Android back button / gesture: the current screen decides
  @override
  Future<bool> didPopRoute() async => game.handleBack();

  @override
  Widget build(BuildContext context) {
    // Raw pointers carry the touch's hardware timestamp: the board decides tap
    // vs hold from those, never from frame/timer order.
    return Directionality(
      textDirection: TextDirection.ltr,
      child: Listener(
        behavior: HitTestBehavior.translucent,
        onPointerDown: (e) => game.pointerDown(e.pointer, e.localPosition, e.timeStamp),
        onPointerMove: (e) => game.pointerMove(e.pointer, e.localPosition, e.timeStamp),
        onPointerUp: (e) => game.pointerUp(e.pointer, e.localPosition, e.timeStamp),
        onPointerCancel: (e) => game.pointerCancel(e.pointer),
        // mouse wheel / trackpad: zooms the board in focus mode
        onPointerSignal: (e) {
          if (e is PointerScrollEvent) game.pointerScroll(e.localPosition, e.scrollDelta.dy);
        },
        child: GameWidget<WiggleGame>(game: game),
      ),
    );
  }
}
