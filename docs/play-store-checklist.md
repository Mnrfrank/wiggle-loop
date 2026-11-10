# Wiggle Loop — Google Play release checklist

The repo ships a complete Capacitor Android wrap. Everything below runs on a
machine with Android Studio (or at least the Android SDK + JDK 17) installed.

## 0. One-time setup

- [ ] Install Android Studio (bundles SDK + emulator) and JDK 17.
- [ ] `npm install` in the repo root.
- [ ] Create a Play Console developer account ($25 one-time).
- [ ] Create an AdMob account and link it to the Play Console.

## 1. Build & run locally

```bash
npm run sync          # copies index.html into www/ and syncs android/
npm run open          # opens the project in Android Studio
```

- [ ] Run on a real low-end device: hold 60 fps, tap/long-press feel, haptics.
- [ ] Verify portrait lock, safe-area behaviour on a notched device, and that
      audio starts after the first tap (webview autoplay policy).
- [ ] Back-gesture behaviour: optionally add `@capacitor/app` and map the
      hardware back button to the in-game back button.

## 2. Icons & splash

Source art lives in `resources/` (generated procedurally — regenerate any time):
`icon.png` (1024), `icon-foreground.png` / `icon-background.png` (adaptive),
`splash.png` / `splash-dark.png` (2732).

- [ ] `npm i -D @capacitor/assets && npm run assets` — writes every Android
      density into `android/`.
- [ ] Check the adaptive icon in the launcher (round + squircle masks).

## 3. AdMob (real ids)

The game code and manifest currently carry **Google's official test ids**.

- [ ] In AdMob create the app + two ad units: one **rewarded**, one
      **interstitial**.
- [ ] Replace the application id in
      `android/app/src/main/AndroidManifest.xml`
      (`com.google.android.gms.ads.APPLICATION_ID`).
- [ ] Replace `Ads.ids.rewarded` / `Ads.ids.interstitial` in `index.html`.
- [ ] `npm i @capacitor-community/admob && npx cap sync`, then implement the
      real calls inside `Ads.showRewarded` / `Ads.showInterstitial`
      (keep the stub path for the browser) and set `Ads.enabled = true`.
- [ ] Frequency rules are already enforced in code: interstitial only after
      every 3rd win, ≥90 s apart, never after a fail — do not loosen them.
- [ ] Test with test ids on-device; real ids only in the release build.

## 4. Play Billing (Remove Ads / skins / hint bundles)

- [ ] Create in-app products in Play Console: `remove_ads` ($2.99),
      `skin_aurora` ($0.99), `skin_gilded` ($1.99), hint bundles. The skin
      SKUs are already referenced in `SKINS` in `index.html`.
- [ ] Wire a Capacitor billing plugin into the `IAP` stub in `index.html`
      (`purchase(sku, onGrant)`, `restore`), set `IAP.enabled = true`. The dev
      stub grants immediately; the real one must call `onGrant` only after
      Play confirms the purchase, and `restore` must re-add owned skins to
      `progress.owned`.
- [ ] `remove_ads` must set a persisted flag that skips every `Ads.*` call.

## 5. Release build

- [ ] Bump `versionCode` / `versionName` in `android/app/build.gradle`.
- [ ] Create an upload keystore; **never commit it** (`.gitignore` already
      excludes `*.keystore`); configure signing in Android Studio.
- [ ] Build → Generate Signed Bundle (`.aab`).

## 6. Play Console listing

- [ ] App name "Wiggle Loop", short + full description.
- [ ] Screenshots: portrait phone (min 2) — title, mid-run Live level with
      the snake, a chapter painting igniting in the gallery.
- [ ] Feature graphic 1024×500 (compose from `resources/splash.png` art).
- [ ] Privacy policy: host `docs/privacy-policy.md` at a public URL and link
      it (required because of AdMob).
- [ ] Data safety form: no data collected by the app itself; declare AdMob's
      collection (advertising ID) per Google's AdMob data-safety guidance.
- [ ] Content rating questionnaire (casual puzzle, no user content → E).
- [ ] Ads declaration: yes, contains ads.
- [ ] App category: Game → Puzzle. Add "Wiggle Out" cross-promo links later.

## 7. Rollout

- [ ] Internal testing track first; check crashes/ANRs in pre-launch report.
- [ ] Closed testing (Play requires 12+ testers for new personal accounts).
- [ ] Production rollout, staged 20% → 100%.
