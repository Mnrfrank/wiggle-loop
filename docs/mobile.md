# Running Wiggle Loop from your phone

Everything now runs by itself. You only need your phone to start things,
watch them and install the result. Nothing has to be done on a computer.

## What happens automatically

Every time a change lands on `main` (a merged pull request, or one of
Claude's merges), GitHub starts **Flutter app (Android + iOS)** on its own.
Most of it runs on your Oracle server:

| Job | Where | What it does |
|---|---|---|
| test | Oracle server | analyze + all 199 tests and the level batteries |
| playtest | Oracle server | a real-tap play-through of every screen + a 300-tap random test |
| android | Oracle server (`ORACLE_BUILDS`) | builds the APK and publishes it as **BETA** |
| smoke | Oracle server | installs the APK on Android 14 (in a container there) and plays level 1 by real taps: 3 stars, NEXT, save survives a restart |
| testlab | Google's Firebase Test Lab (started from the Oracle server) | the game plays itself on real Google devices: virtual phones on Android 14, 15 and 16 + a real Pixel on Android 16; results + videos in Firebase → Test Lab (reports only) |
| ios | GitHub's Mac | iPhone compile check (skipped when `RUN_IOS` = `false`) |
| promote | Oracle server | when everything that ran is green, the build becomes **STABLE** |

## On your phone

### 1. Install the GitHub app (once)
**GitHub** from the Play Store / App Store. Sign in as `Mnrfrank`.
Turn on notifications: **Profile → Settings → Notifications → Actions**.
GitHub then tells you when a build fails.

### 2. Start a build by hand (rarely needed)
GitHub app → **wiggle-loop** → **Actions** → **Flutter app (Android + iOS)**
→ **⋯ / Run workflow** → branch `main` → **Run**.
(If the app doesn't show "Run workflow", open the same page in Chrome at
github.com, tap **⋯ → Desktop site**, then **Run workflow**.)

> Use **Flutter app (Android + iOS)**, not **Build Android APK**. The second
> one is the old v1 web-game build.

### 3. Watch it
**Actions** → the newest run. Green ✓ = passed, red ✗ = failed (tap it to see
which step). A run usually takes 10–20 minutes on the Oracle server.

### 4. Install the newest game
In Chrome on your phone (signed in to GitHub, because the repository is
private):
- **Beta** (the newest build, may have rough edges):
  `https://github.com/Mnrfrank/wiggle-loop/releases/download/flutter-apk/wiggle-loop-beta.apk`
- **Stable** (the last build that passed every check that ran):
  `https://github.com/Mnrfrank/wiggle-loop/releases/download/stable/wiggle-loop-stable.apk`

Or: GitHub app → **wiggle-loop** → **Releases** → pick one → tap the `.apk`.
Open the download and allow "Install unknown apps" for Chrome once. Beta and
stable share the same app id, so either installs over the other and your
progress stays.

### 5. Ask Claude for changes
Open **claude.ai** (or the Claude app) → Code. Describe the change, as in
this conversation. Claude makes it, runs the full check and merges it, and the
steps above then build and publish it automatically.

### 6. Crash reports
**Firebase console** in Chrome (console.firebase.google.com) → *wiggle-loop* →
**Crashlytics**. It lists every crash from players' phones, with the level and
build.

### 7. The Oracle server
You rarely need it. If builds stop starting:
- GitHub app → wiggle-loop → **Settings** (Desktop site) → **Actions → Runners**
  shows whether **oracle-wiggle-runner** is *Idle* (good) or *Offline*.
- If it's Offline: the **OCI** app (Oracle Cloud Infrastructure) → Compute →
  Instances → wiggle-runner → **Reboot**. The runner starts again by itself.

## The switches (repository variables)

GitHub → **Settings → Secrets and variables → Actions → Variables**:

| Variable | Value | Effect |
|---|---|---|
| `ORACLE_TESTS` | `true` | tests, play-throughs (web + Android 14) and stable promotion run on the Oracle server |
| `ORACLE_BUILDS` | `true` | the Android APK and Play bundle build on the Oracle server |
| `RUN_IOS` | `false` | stand the iPhone check aside while GitHub's Macs are blocked (billing); stable notes say it didn't run. Delete it once billing works again |
| `RUN_EMULATOR` | `true` | only matters without the Oracle server: the Android emulator play-test on GitHub's machines (needs GitHub minutes) |
