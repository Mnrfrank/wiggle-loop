# Connect Wiggle Loop to Firebase (Crashlytics)

The game already contains everything Firebase needs (module **J-1**). What it
does not have yet is *your* Firebase project. Until you connect one, the game
runs exactly as before, just without crash reports. Once it's connected:

- every crash and uncaught error on a player's phone shows up in the
  Firebase console (**Crashlytics**), with:
  - the level they were on;
  - the build number;
  - the last game events before it happened.
- caught problems, such as a level that failed to prepare in the background,
  are reported as **non-fatal** issues;
- reports come only from **release** builds (beta APKs, Play Store builds);
  your debug runs, the web build and tests never send anything.

The same Firebase project also runs **Test Lab** (the self-playing game loop,
`docs/testlab.md`), so you set it up once for both.

It takes about 20 minutes. You need a Google account and a computer (Windows,
macOS or Linux).

---

## Step 1 — Create the Firebase project (browser, ~3 min)

1. Open **https://console.firebase.google.com** and sign in with your Google account.
2. Click **Create a project** (or **Add project**).
3. Name: `Wiggle Loop` → **Continue**. Firebase picks a project ID like
   `wiggle-loop-1a2b3`. **Write this project ID down**: you need it in steps 4 and 8.
4. **Google Analytics:** switch it **off** (we only use Crashlytics, and the game
   then needs no analytics consent screen) → **Create project** → **Continue**.

## Step 2 — Install the tools on your computer (~10 min, once)

You need: **Node.js**, the **Firebase CLI**, **Flutter**, and the **FlutterFire CLI**.

1. **Node.js (LTS):** download it from https://nodejs.org and install it with
   the defaults. Check it in a terminal (Windows: *PowerShell*; macOS:
   *Terminal*):
   ```
   node --version
   ```
2. **Firebase CLI**, then sign in. A browser window opens; use the same Google account:
   ```
   npm install -g firebase-tools
   firebase login
   ```
3. **Flutter 3.47.9**, the version the project pins. Follow
   https://docs.flutter.dev/get-started/install for your system, then check:
   ```
   flutter --version
   ```
   It should say `Flutter 3.47.9`. If it shows another version: `flutter
   version 3.47.9`, or check out that tag in your Flutter folder.
4. **FlutterFire CLI:**
   ```
   dart pub global activate flutterfire_cli
   ```
   If the terminal warns that the "pub cache bin" folder isn't on your PATH,
   follow the one line it prints, then open a new terminal.

## Step 3 — Get the code (~2 min)

```
git clone https://github.com/Mnrfrank/wiggle-loop.git
cd wiggle-loop
git checkout -b firebase-setup
cd app
flutter pub get
```

## Step 4 — Connect the app to your project (~2 min)

Still in the `app` folder, run (replace `YOUR-PROJECT-ID` with the ID from
step 1):

```
flutterfire configure --project=YOUR-PROJECT-ID --platforms=android,ios --android-package-name=com.wiggle.loop --ios-bundle-id=com.wiggle.loop
```

- If it asks whether to **create** the Android and iOS apps in Firebase, answer **yes**.
- If it asks to **overwrite `lib/firebase_options.dart`**, answer **yes**. The
  file in the repo is only a placeholder.
- If it asks about **Gradle plugins**, either answer is fine. The project
  already declares them and applies them only when the config file is present.

It writes these files (check they exist):

| File | What it is |
|---|---|
| `app/lib/firebase_options.dart` | your project's options for the Dart code (replaces the placeholder) |
| `app/android/app/google-services.json` | the Android config (switches on the Firebase Gradle plugins) |
| `app/ios/Runner/GoogleService-Info.plist` | the iPhone config |

> **Are these secret?** No. Firebase config files only identify your
> project, and Google's own guidance is that they may be committed. Access is
> protected by the app id and by Firebase's rules, not by hiding these files.
> (Never commit the *upload keystore* or a *service-account key*; those are
> real secrets and go into GitHub secrets.)

## Step 5 — Commit and push (~1 min)

```
cd ..
git status
```

`git status` should list only files under `app/`:

- the three config files from the table above;
- possibly `app/ios/firebase_app_id_file.json`;
- possibly `app/ios/Runner.xcodeproj/project.pbxproj` (FlutterFire adds the
  iOS config file to the Xcode project);
- possibly the two Gradle files.

That is all expected. Then:

```
git add app
git commit -m "Connect Firebase (Crashlytics)"
git push -u origin firebase-setup
```

Then open a **pull request** from `firebase-setup` into `main` on GitHub and
merge it. Or tell me in a Claude session: "Firebase files are on branch
firebase-setup, run the gate and merge". I'll run the full local check first,
as with every change.

## Step 6 — Turn Crashlytics on in the console (~1 min)

1. Firebase console → your project → left menu **Run → Crashlytics**
   (or **Build → Crashlytics**, depending on the console version).
2. Pick the **Android app `com.wiggle.loop`** and click **Enable Crashlytics**.
3. The page then says it's *waiting for your app to send its first report*.

## Step 7 — Send a test report (~3 min)

1. Install the next beta APK built after step 5. That's the one I send you, or
   the `flutter-apk` release once Actions runs again.
2. Open the game. The first launch registers the app with Crashlytics.
3. Go to **Settings**, scroll to the very bottom and **tap the version line
   ("Wiggle Loop · v2.0.0 …") 7 times**.
   - It changes to *"Test report sent — it shows in Firebase → Crashlytics
     within minutes"*.
   - If it says *"Crash reports are off"*, the APK was built without the
     files from step 4, or it's a debug build.
4. **Close the game completely** (swipe it away) and open it again.
   Crashlytics sends reports when the app next starts.
5. Within about 5 minutes, Firebase → Crashlytics shows the issue
   **"Test report from Settings (not a real crash)"** under *Non-fatals*.
   That proves the connection.

## Step 8 — Read the store build's crashes (Play Store builds only)

The Google Play build is **obfuscated** (E-13), so its stack traces need the
build's symbols to be readable. Every CI store build keeps them as the artifact
`wiggle-loop-play-symbols-<build>`. After you publish a store build, download
that artifact, unzip it, and run:

```
firebase crashlytics:symbols:upload --app=YOUR-ANDROID-APP-ID path/to/debug-info
```

`YOUR-ANDROID-APP-ID` looks like `1:123456789012:android:abc123…`. You'll find it
in Firebase → Project settings → Your apps → Android → **App ID**. Beta APKs
aren't obfuscated and need nothing.

## Step 9 — Privacy (before the store release)

Crashlytics collects crash logs, device type, OS version and an installation
id (no names, no emails, no location). Two things to keep straight:

1. **Privacy policy:** add a line such as *"The game sends anonymous crash
   reports (Firebase Crashlytics by Google) so we can fix problems: the
   device model, OS version, the time and the error. No personal information
   is collected."*
2. **Play Console → App content → Data safety:** declare **Crash logs** and
   **Diagnostics** under *App info and performance*: collected, **not
   shared**, used for **App functionality / Analytics** (crash diagnosis), not
   optional. (`docs/store-checklist.md` has the full store list.)

## Step 10 (optional) — Test Lab on real phones, same project

Firebase Test Lab plays the game on real phones by itself (3 scenarios).
`docs/testlab.md` explains it; in short:

1. Firebase console → **Test Lab** → upload `wiggle-loop-beta.apk` → **Game
   Loop** → scenarios 1, 2, 3. No setup is needed for manual runs.
2. For CI runs, set:
   - the repository **variable** `FIREBASE_PROJECT` = your project ID;
   - the **secret** `GCP_SA_KEY` = a service-account key with the role
     *Firebase Test Lab Admin* (`docs/testlab.md`, "CI").

---

## What changed in the code (J-1), for reference

- `app/pubspec.yaml`: `firebase_core`, `firebase_crashlytics`.
- `app/lib/meta/crash_reports.dart`: starts Firebase (≤ 4 s, never blocks the
  first screen). It sends uncaught Flutter and platform errors as crashes,
  `gameLog` lines as breadcrumbs, the level as a custom key, and caught
  problems as non-fatals.
  - It is off in debug builds, on the web and in tests, and stays silently off
    while `lib/firebase_options.dart` is the placeholder.
- `app/android/settings.gradle.kts` + `app/android/app/build.gradle.kts`: the
  Google Services and Crashlytics Gradle plugins. They are applied **only when**
  `android/app/google-services.json` exists, so builds without it still work.
- Settings → version line × 7: the test report from step 7.
