# Firebase Test Lab: the game plays itself on real phones

The app has a **Game Loop**: when Test Lab launches it with the `TEST_LOOP`
intent, it plays a scenario through its normal touch path, writes a JSON report
and closes (`app/lib/debug/game_loop.dart`, `MainActivity.kt`). Test Lab adds a
video and, on real phones, FPS / CPU / memory graphs.

| # | Scenario | What it does |
|---|----------|--------------|
| 1 | tour   | levels 1-2 by real taps (3 and 2 stars), pause/resume, map, gallery, skins, settings, board editor |
| 2 | looks  | a chapter-8 level (keys, portals, power-ups) escaped with 3 stars in Candy, Glass, Clay and Stone |
| 3 | stress | an 8×8 chapter-19 finale in focus mode, zoomed while the snake runs, then the daily puzzle |

The same scenarios run headless on every test run (`app/test/game_loop_test.dart`).

## Run it from the Firebase console (no setup beyond a project)
1. https://console.firebase.google.com → **Add project** (the free Spark plan is enough).
2. In the project: **Release & Monitor → Test Lab → Run a test → Run a Game Loop test**.
3. Upload `wiggle-loop-beta.apk`, tick scenarios **1, 2, 3**, pick devices
   (a couple of real phones + a virtual one), **Start**.
4. Open each result: video, logcat, performance; our report is the
   `results_scenario_N.json` file under *Test results*. `"passed": true` means
   every check passed; `frames` has the average FPS, p95 frame time and jank %.

Spark plan quota: about 10 virtual and 5 physical device tests a day (each
scenario on each device counts as one).

## Run it from a terminal
```
gcloud auth login                       # once, on your computer
FIREBASE_PROJECT=<project-id> tools/testlab/run-testlab.sh path/to/app.apk
```
`TESTLAB_DEVICES` picks devices (CI default since K-4: `auto` = a virtual phone on each of Android 14, 15 and 16 + the physical phone with the newest Android up to 16, picked from Test Lab's live catalog; `TESTLAB_SCENARIOS` defaults to `1` in CI, so a build uses 3 virtual + 1 physical test of the free quota. The service account also needs the basic **Editor** role, or the APK upload to Test Lab's bucket is refused with 403); list them with
`gcloud firebase test android models list`.

## In CI (when GitHub Actions runs again)
Set the repository variable `FIREBASE_PROJECT` and the secret `GCP_SA_KEY`
(a service account JSON key with the *Firebase Test Lab Admin* and *Storage
Object Viewer* roles). The `testlab` job in `.github/workflows/flutter-app.yml`
then runs the three scenarios after every build of `main`. It reports only; it
never blocks stable.
