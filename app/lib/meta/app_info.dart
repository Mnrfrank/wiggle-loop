// ===== E-13: APP INFO =====
// The name and version shown in Settings (the owner: the footer said "Wiggle
// Loop 2" with no version). The version matches pubspec.yaml (checked by
// test/release_test.dart); the build number comes from the build command
// (--dart-define=BUILD_NUMBER=N, the same N as --build-number).
const String kAppName = 'Wiggle Loop';
const String kAppVersion = '2.0.0';
const int kBuildNumber = int.fromEnvironment('BUILD_NUMBER');

/// "v2.0.0 (50148)", or "v2.0.0" for a build made without a number.
String get appVersionLabel => kBuildNumber > 0 ? 'v$kAppVersion ($kBuildNumber)' : 'v$kAppVersion';
