// ===== J-1: CRASH REPORTS (Firebase Crashlytics) =====
// Crashes and uncaught errors from players' phones go to the Firebase console
// (Crashlytics), with the last game events as breadcrumbs (every gameLog line)
// and the level being played as a custom key, so a report says where it
// happened. Off until the project is connected (lib/firebase_options.dart from
// `flutterfire configure`), never on the web, in tests or in debug builds
// (debug errors stay in the console). Never throws: a phone where Firebase
// can't start just plays on without reports.
import 'dart:async';
import 'dart:io' show Platform;

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:flutter/foundation.dart';

import '../firebase_options.dart';
import 'app_info.dart';

abstract final class CrashReports {
  /// True once Firebase started and reports are being collected.
  static bool on = false;

  static bool get _possible => !kIsWeb && !Platform.environment.containsKey('FLUTTER_TEST');

  /// Starts Firebase and routes every uncaught error to Crashlytics. Waits at
  /// most a few seconds (a slow start never holds the first screen back).
  static Future<void> init() async {
    if (!_possible) return;
    try {
      await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform).timeout(const Duration(seconds: 4));
      final c = FirebaseCrashlytics.instance;
      await c.setCrashlyticsCollectionEnabled(kReleaseMode);
      await c.setCustomKey('build', appVersionLabel);
      on = kReleaseMode;
      final previous = FlutterError.onError;
      FlutterError.onError = (details) {
        if (on) c.recordFlutterFatalError(details);
        previous?.call(details);
      };
      PlatformDispatcher.instance.onError = (error, stack) {
        if (on) c.recordError(error, stack, fatal: true);
        return true; // handled: the game keeps running where it can
      };
    } catch (e) {
      debugPrint('[crash] Firebase not connected ($e) — playing without crash reports');
    }
  }

  /// A breadcrumb (the last ~64 kB of them ride along with a crash report).
  static void log(String message) {
    if (on) FirebaseCrashlytics.instance.log(message);
  }

  /// Where the player is (shown on every report).
  static void key(String name, Object value) {
    if (on) FirebaseCrashlytics.instance.setCustomKey(name, value);
  }

  /// An error the game caught and survived (background level preparation,
  /// a sprite sheet that failed to load…): reported, not fatal.
  static void caught(Object error, StackTrace? stack, {String? reason}) {
    if (on) FirebaseCrashlytics.instance.recordError(error, stack, reason: reason);
  }
}
