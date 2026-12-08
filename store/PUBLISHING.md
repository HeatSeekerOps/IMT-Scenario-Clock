# Publishing IMT Scenario Clock (HeatSeekerOps, public)

Store identity (permanent – do not change after the first upload):

| | |
|---|---|
| Android application ID | `com.heatseekerops.imt_scenario_clock` |
| iOS bundle ID | `com.heatseekerops.imtScenarioClock` |
| Version | `1.0.0`; build number = GitHub Actions run number (always increases) |

Everything for the listings is in this folder: `listing.md` (text),
`declarations.md` (console answers), `PRIVACY.md` (privacy policy),
`graphics/` (512 px Play icon, 1024 px App Store icon, Play feature graphic).

**Privacy policy URL:** a hosted copy of `privacy.html` is at
https://claude.ai/artifact/2UKDUX1vEaTQFFh9rvEYyP – open it, use Share →
public link, and paste that link into both consoles. (Any public web host
works too; the stores only need a public URL.)

---

## 1. Accounts (HeatSeekerOps)

**Google Play Console** – play.google.com/console, US$25 one-time.
- *Organization* account: needs a D-U-N-S number for HeatSeekerOps; no
  mandatory 14-day test.
- *Personal* account: faster to open, but a closed test with **12 testers
  opted in for 14 days** is required before production.

**Apple Developer Program** – developer.apple.com/programs, US$99/year.
- Enroll as an *organization* (needs a D-U-N-S number, a website on the
  organization's domain and legal authority) so "HeatSeekerOps" shows as the
  seller; or as an *individual* (your name shows as the seller).

## 2. Android release signing (once)

Create an **upload key** (needs a JDK; Android Studio includes one):

```bash
keytool -genkeypair -v -keystore upload-keystore.jks -alias upload \
  -keyalg RSA -keysize 2048 -validity 10000
```

Back the `.jks` file and its password up somewhere safe. Then add four
GitHub repository secrets (Settings → Secrets and variables → Actions):

| Secret | Value |
|---|---|
| `ANDROID_UPLOAD_KEYSTORE_BASE64` | `base64 -w0 upload-keystore.jks` (PowerShell: `[Convert]::ToBase64String([IO.File]::ReadAllBytes("upload-keystore.jks"))`) |
| `ANDROID_UPLOAD_KEYSTORE_PASSWORD` | keystore password |
| `ANDROID_UPLOAD_KEY_ALIAS` | `upload` |
| `ANDROID_UPLOAD_KEY_PASSWORD` | key password (same as keystore password if you used one) |

From the next push, each GitHub Release carries a signed
`IMT-Scenario-Clock.aab` and the release notes say "Signed with: upload key".
Google Play App Signing holds the real app-signing key; if the upload key is
ever lost, Google can reset it.

## 3. Google Play

1. Create app → name *IMT Scenario Clock*, App, Free.
2. **App content**: fill every section from `declarations.md`, including the
   full-screen intent declaration (alarm) and Data safety (no data collected).
3. **Store listing**: text from `listing.md`, icon `graphics/play-icon-512.png`,
   feature graphic `graphics/play-feature-graphic-1024x500.png`, screenshots.
4. **Testing → Internal testing**: upload the latest signed `.aab` from
   GitHub Releases; add yourself; install from the Play link and check alarms.
5. **Closed testing** (personal account: ≥12 testers, 14 days) → then
   **Production** → submit for review.

## 4. Apple App Store

Apple builds need signing with HeatSeekerOps' Apple certificates. Two ways:

- **With a Mac:** open `ios/Runner.xcworkspace` in Xcode, select the
  HeatSeekerOps team (Signing & Capabilities), Product → Archive →
  Distribute → App Store Connect.
- **From GitHub Actions (no Mac needed):** create an App Store Connect API key
  (Users and Access → Integrations) and add it as secrets; the CI can then
  sign and upload to TestFlight automatically. (Workflow to be added once the
  Apple account exists.)

Then in App Store Connect:
1. Create the app with bundle ID `com.heatseekerops.imtScenarioClock`.
2. App Privacy → *Data Not Collected*; age rating 4+; text and keywords from
   `listing.md`; review notes from `declarations.md`.
3. TestFlight: test alarms on a real iPhone/iPad.
4. Submit for review.

## 5. Every release after that

Push to `main` → CI builds and publishes a GitHub Release with the signed
`.aab` (and the APK) → upload the `.aab` to Play; archive/upload for iOS.
Bump `version:` in `pubspec.yaml` (e.g. 1.0.1) for user-visible releases.
