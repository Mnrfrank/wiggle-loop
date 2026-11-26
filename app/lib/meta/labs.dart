// ===== Q-1: LABS (test modes for the beta app only) =====
// Built with `--dart-define=LABS=true` (CI's beta APK and tools/local-release.sh);
// the stable APK is built without it, so Slide Lab never reaches stable.
const bool kLabs = bool.fromEnvironment('LABS');

/// Tests (and the web play-through) may switch Labs on without a rebuild.
bool labsOverride = false;
bool get labsOn => kLabs || labsOverride;
