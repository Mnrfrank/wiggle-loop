// ===== F-1: APP ENTRY =====
// Wiggle Loop 2 — Flutter + Flame. One codebase for Android and iOS.
import 'package:flame/game.dart';
import 'package:flutter/gestures.dart' show PointerScrollEvent;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'debug/game_loop.dart' show gameLoopLoud;
import 'game/wiggle_game.dart';
import 'meta/crash_reports.dart';
import 'meta/monetization_config.dart' show kPlayStore;

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
  await CrashReports.init(); // J-1: Firebase Crashlytics (off until the project is connected)
  // K-3: the emulator play-test asks for the '[wiggle]' log (never in the store build)
  if (!kPlayStore && await gameLoopLoud()) gameLogLoud = true;
  runApp(const WiggleApp());
}

/// U-1: luminance-weighted greyscale (Black & White world).
const List<double> kGreyscale = [
  0.2126, 0.7152, 0.0722, 0, 0, //
  0.2126, 0.7152, 0.0722, 0, 0, //
  0.2126, 0.7152, 0.0722, 0, 0, //
  0, 0, 0, 1, 0,
];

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
    _claimBack();
  }

  // ===== E-10: BACK STAYS IN THE GAME =====
  // There is no Navigator here, so nothing would tell Android that the game
  // handles Back itself. With predictive back (Android 13+, default when
  // targeting 16) the system then closed the app from any screen. Claiming
  // Back sends every press to [didPopRoute]; on Home (the root) the game
  // returns false and Flutter pops the app as usual.
  void _claimBack() => SystemNavigator.setFrameworkHandlesBack(true);

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  // backgrounding mid-run pauses the level
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _claimBack(); // E-10: kept after the activity is recreated
      game.onAppShown();
    } else {
      game.onAppHidden();
    }
  }

  // N-1: bars / cutouts can change the safe area without resizing the widget
  @override
  void didChangeMetrics() => game.refit();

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
        // U-1: Black & White shows everything in greys — one colour filter
        // over the whole game (Rec. 709 luminance), applied by the GPU
        child: ValueListenableBuilder<bool>(
          valueListenable: monoScreen,
          builder: (_, mono, child) => mono ? ColorFiltered(colorFilter: const ColorFilter.matrix(kGreyscale), child: child) : child!,
          child: GameWidget<WiggleGame>(game: game),
        ),
      ),
    );
  }
}
