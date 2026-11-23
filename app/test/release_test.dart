// ===== E-13: RELEASE SAFETY =====
// The owner's release checklist: the store build must never ship Google's
// test ad ids or the Test Lab hooks; every other build must never show real
// ads (AdMob suspends developers who tap their own); the version shown in
// Settings matches the app's.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:wiggle_loop/meta/app_info.dart';
import 'package:wiggle_loop/meta/monetization_config.dart';

void main() {
  test('the version in Settings is the app version (pubspec)', () {
    final v = RegExp(r'^version:\s*([0-9.]+)', multiLine: true).firstMatch(File('pubspec.yaml').readAsStringSync())!.group(1);
    expect(kAppVersion, v);
    expect(appVersionLabel, startsWith('v$kAppVersion'));
    expect(kAppName, 'Wiggle Loop', reason: 'the name on the launcher');
  });

  test('a test build (not the store build) only ever uses Google\'s test ad units', () {
    expect(kPlayStore, isFalse);
    expect(usesProductionAds, isFalse);
    expect(rewardedUnitId, startsWith('ca-app-pub-3940256099942544/'));
    expect(interstitialUnitId, startsWith('ca-app-pub-3940256099942544/'));
  });

  test('Android: the AdMob app id is a placeholder the store build fills; it refuses to build without one', () {
    final manifest = File('android/app/src/main/AndroidManifest.xml').readAsStringSync();
    expect(manifest, contains(r'android:value="${admobAppId}"'));
    expect(manifest, isNot(contains('ca-app-pub-3940256099942544~')), reason: 'no hard-coded app id left in the manifest');
    final gradle = File('android/app/build.gradle.kts').readAsStringSync();
    expect(gradle, contains('WIGGLE_PLAY_STORE'));
    expect(gradle, contains('throw GradleException("WIGGLE_PLAY_STORE=true needs WIGGLE_ADMOB_APP_ID'));
    expect(gradle, contains('"ca-app-pub-3940256099942544~3347511713"'), reason: 'every other build: the test app id');
  });

  test('the Test Lab hooks stay in beta builds and are removed from the store build', () {
    final main = File('android/app/src/main/AndroidManifest.xml').readAsStringSync();
    expect(main, contains('com.google.intent.action.TEST_LOOP'));
    final store = File('android/app/src/playStore/AndroidManifest.xml').readAsStringSync();
    expect(store, contains('com.google.intent.action.TEST_LOOP'));
    for (final m in ['com.google.test.loops"', 'com.google.test.loops.tour"', 'com.google.test.loops.looks"', 'com.google.test.loops.stress"']) {
      expect(store, contains('android:name="$m tools:node="remove"'), reason: m);
    }
    expect(RegExp(r'<intent-filter tools:node="remove">').hasMatch(store), isTrue);
    // the CI store build is obfuscated and keeps its symbols
    final ci = File('../.github/workflows/flutter-app.yml').readAsStringSync();
    expect(ci, contains('--obfuscate --split-debug-info=build/debug-info'));
    expect(ci, contains('--dart-define=PLAY_STORE=true'));
  });

  test('Help links open outside the game (Android 11+ needs the queries)', () {
    final manifest = File('android/app/src/main/AndroidManifest.xml').readAsStringSync();
    expect(manifest, contains('android:scheme="https"'));
    expect(manifest, contains('android:scheme="mailto"'));
  });
}
