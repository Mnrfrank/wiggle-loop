// ===== F-3: TEST BRIDGE =====
// On the web build only, exposes `window.wiggle2()` returning the game state as
// JSON, so browser/emulator play-test drivers can check what happened (the
// Flutter twin of index.html's window.WIGGLE). No-op on Android/iOS.
export 'bridge_stub.dart' if (dart.library.js_interop) 'bridge_web.dart';
