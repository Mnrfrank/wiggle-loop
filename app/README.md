# Wiggle Loop 2 — Flutter + Flame

One codebase for Android and iOS. Rotate the track, race the snake, reveal the picture.

```bash
cd app
flutter pub get
flutter test            # unit + widget tests
flutter run             # on a connected phone or emulator
flutter build apk       # Android (signed with the stable test key)
flutter build ios --no-codesign   # iOS compile check (signing needs an Apple account)
```

The v1 web build (`../index.html`) is the reference implementation; the roadmap
and rules live in `../CLAUDE.md`. CI: `../.github/workflows/flutter-app.yml`.
