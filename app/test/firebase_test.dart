// ===== J-1 / J-2: FIREBASE CRASHLYTICS + ORACLE RUNNER WIRING =====
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:wiggle_loop/meta/crash_reports.dart';

void main() {
  test('crash reports stay off in tests and never throw', () async {
    await CrashReports.init();
    expect(CrashReports.on, isFalse);
    CrashReports.log('breadcrumb');
    CrashReports.key('level', 3);
    CrashReports.caught(StateError('x'), StackTrace.current);
  });

  test('the Firebase Gradle plugins only join the build with a google-services.json', () {
    final app = File('android/app/build.gradle.kts').readAsStringSync();
    expect(app, contains('if (file("google-services.json").exists())'));
    expect(app, contains('com.google.firebase.crashlytics'));
    final settings = File('android/settings.gradle.kts').readAsStringSync();
    expect(settings, contains('id("com.google.gms.google-services")'));
    expect(settings, contains('apply false'));
  });

  test('CI jobs can run on the Oracle runner, the iPhone check stays on GitHub', () {
    final wf = File('../.github/workflows/flutter-app.yml').readAsStringSync();
    expect(RegExp(r"vars\.ORACLE_TESTS == 'true'").allMatches(wf).length, 6, reason: 'test + promote + the K-1 playtest job + the K-3 smoke (if + runs-on) + the K-4 Test Lab job');
    expect(File('../tools/testlab/run-testlab.sh').readAsStringSync(), contains("for v in ('34', '35', '36')"), reason: 'K-4: Android 14/15/16');
    expect(wf, contains('bash .github/scripts/redroid.sh start'), reason: 'K-3: Android 14 in a container on the Oracle server');
    expect(wf, contains('wiggle-apk/'), reason: 'K-3: the APK handed over on the runner, not through artifact storage');
    expect(File('../.github/scripts/redroid.sh').readAsStringSync(), contains('binder_linux'));
    expect(wf, contains("if: vars.RUN_IOS != 'false'"), reason: 'K-1: the owner can stand the iPhone check aside');
    expect(wf, contains("needs.ios.result == 'skipped' && vars.RUN_IOS == 'false'"), reason: 'stable only without iOS when the owner chose so');
    expect(RegExp(r"vars\.ORACLE_BUILDS == 'true'").allMatches(wf).length, 2, reason: 'android + bundle');
    expect(wf, contains('runs-on: macos-latest'));
    expect(File('../tools/oracle/setup-runner.sh').existsSync(), isTrue);
    expect(File('../tools/oracle/ensure-flutter.sh').readAsStringSync(), contains('GITHUB_PATH'));
  });
}
