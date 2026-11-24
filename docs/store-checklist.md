# Wiggle Loop 2: store checklist (Google Play + App Store)

Everything in the code is ready. These are the steps that need **your**
accounts, keys and decisions. Work through them in order.

## 1. AdMob (ads)
1. Create an AdMob account at admob.google.com, and add two apps: **Wiggle Loop (Android)** and **Wiggle Loop (iOS)**.
2. In each app, create two ad units: **Rewarded** and **Interstitial**.
3. Give the **store build** your ids. Nothing in the code needs editing: the ids go into the build, and only the store build uses them (E-13). Every other build, including the beta APKs you sideload and Test Lab runs, keeps Google's test ids. That way you can never tap your own real ads.
   - **Android:** in GitHub → Settings → Secrets and variables → Actions → **Variables**, add:
     - `ADMOB_APP_ID_ANDROID`: the app id, `ca-app-pub-…~…`;
     - `ADMOB_REWARDED_ANDROID`: the rewarded unit, `ca-app-pub-…/…`;
     - `ADMOB_INTERSTITIAL_ANDROID`: the interstitial unit, `ca-app-pub-…/…`.

     CI's `bundle` job builds with them (`WIGGLE_PLAY_STORE=true`). It refuses to build if any id is missing, so a store build can never ship test ids.
   - **iOS (when you ship there):** put the app id in `app/ios/Runner/Info.plist` (`GADApplicationIdentifier`), and pass `--dart-define=PLAY_STORE=true --dart-define=ADMOB_REWARDED_IOS=… --dart-define=ADMOB_INTERSTITIAL_IOS=…` to the release build.
4. Building the store bundle by hand:
   ```
   WIGGLE_PLAY_STORE=true WIGGLE_ADMOB_APP_ID=ca-app-pub-…~… \
   flutter build appbundle --release --dart-define=PLAY_STORE=true \
     --dart-define=ADMOB_REWARDED_ANDROID=… --dart-define=ADMOB_INTERSTITIAL_ANDROID=… \
     --dart-define=PRIVACY_POLICY_URL=https://… --dart-define=SUPPORT_EMAIL=… \
     --obfuscate --split-debug-info=build/debug-info
   ```
   - **What the store build changes:** it drops the Firebase Test Lab game-loop hooks from the manifest and the code. Its Dart code is obfuscated. Keep `build/debug-info`: CI saves it as the `wiggle-loop-play-symbols-N` artifact, and you need it to read crash stack traces (`flutter symbolize`).
   - **Help links:** add the repository variables `PRIVACY_POLICY_URL` and `SUPPORT_EMAIL` too. Settings → Help then shows "Privacy policy" and "Contact support" rows; Google Play wants both in apps with ads and purchases. Since N-1 the store bundle job refuses to build without them.
5. **Never ship to the store with test ids, and never tap your own real ads.**

## 2. Google Play
1. Create a Play Console developer account (one-time $25).
2. **Create the upload key** on your own computer, and keep it safe forever:
   ```bash
   keytool -genkeypair -v -keystore wiggle-upload.jks -alias upload \
     -keyalg RSA -keysize 2048 -validity 10000
   ```
3. Add these **repository secrets** in GitHub (Settings → Secrets and variables → Actions):
   | secret | value |
   |---|---|
   | `WIGGLE_UPLOAD_KEYSTORE_BASE64` | `base64 -w0 wiggle-upload.jks` |
   | `WIGGLE_UPLOAD_STORE_PASSWORD` | keystore password |
   | `WIGGLE_UPLOAD_KEY_ALIAS` | `upload` |
   | `WIGGLE_UPLOAD_KEY_PASSWORD` | key password |

   From then on, every push to `main` builds a signed **app bundle** (`wiggle-loop-play-bundle-N` artifact, job `bundle`) ready for upload.
4. Create the app in Play Console with package name **`com.wiggle.loop`**, and turn on **Play App Signing**.
5. Create the **in-app products** (Monetize → Products), with ids exactly as in `monetization_config.dart`:
   | id | type | price |
   |---|---|---|
   | `remove_ads` | one-time (non-consumable) | $2.99 |
   | `skin_aurora` | one-time | $0.99 |
   | `skin_gilded` | one-time | $1.99 |
   | `hints_10` | consumable | $0.99 |
6. **Testing:** upload the bundle to the *Internal testing* track and add yourself as a license tester. Purchases only work in a build installed from Play.
7. **Policy forms:**
   - **Privacy policy URL:** required because of ads. It must say that AdMob may collect device identifiers.
   - **Data safety:** declare Device or other IDs (advertising, via AdMob) and Purchase history (in-app purchases). Data is collected and shared for advertising, and encrypted in transit.
   - **Ads:** answer "Yes, contains ads".
   - **Target audience:** choose 13+, *or* opt into the Families programme and set AdMob's child-directed treatment. Don't target children without the Families setup.
   - **Content rating (IARC):** no violence, no gambling → *Everyone*.
8. **Store listing:**
   - icon 512×512 (`resources/icon.png` → resize);
   - feature graphic 1024×500 and phone screenshots (≥2), both in `store/`;
   - texts in `store/listing.md`.

## 3. Apple App Store
1. Join the Apple Developer Program ($99/year).
2. Create the bundle id **`com.wiggle.loop`** in Certificates, Identifiers & Profiles. Then create the app in **App Store Connect**.
3. Create the same in-app purchases as on Google Play:
   - `remove_ads`, `skin_aurora` and `skin_gilded` as **Non-Consumable**;
   - `hints_10` as **Consumable**.
4. Signing needs a Mac with Xcode, or a CI signing setup using Fastlane match plus App Store Connect API key secrets:
   ```bash
   cd app && flutter build ipa --release
   ```
   CI already compiles the iOS app unsigned on every build (`ios` job).
5. **App Privacy:** declare *Identifiers → Device ID* (third-party advertising, via AdMob) and *Purchases*. The app doesn't ask for tracking permission, so AdMob serves non-personalised ads on iOS.

## 4. Before every release
- [ ] CI green: analyze, tests, the 500-level parity and battery, the Android emulator play-test (`smoke`), and the iOS compile.
- [ ] Real ad ids configured (§1); `kAdsEnabled = true`.
- [ ] Version: `version:` in `app/pubspec.yaml` (CI sets the build number).
- [ ] Play the first 3 levels on a real phone. Check sound, haptics, and that progress survives a restart.
