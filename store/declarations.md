# Store declarations (answers to copy into the consoles)

## Google Play – App content

| Section | Answer |
|---|---|
| Privacy policy | URL of the published PRIVACY.md page |
| Ads | No ads |
| App access | All functionality available without special access (no login) |
| Content rating | Questionnaire: Utility/productivity; "No" to all content questions → Everyone |
| Target audience | 18 and over (professional training tool); not designed for children |
| News app | No |
| Data safety | **No data collected, no data shared.** Data is processed only on the device. The NTP time request carries no user data. |
| Government app | No (published by HeatSeekerOps, not on behalf of a government) |
| Financial features | None |
| Health | None |

### Sensitive permissions

| Permission | Why the app needs it | Console declaration |
|---|---|---|
| `USE_FULL_SCREEN_INTENT` | Countdown expiry and scenario-event **alarms** must show over the lock screen, like an alarm clock. | Full-screen intent declaration: core functionality = **alarm** |
| `SCHEDULE_EXACT_ALARM` | Timer warnings, expiries and scenario events must fire at the exact second, also when the app is closed. | None required for this permission (the user can revoke it in *Alarms & reminders*; the app falls back to inexact alarms) |
| `POST_NOTIFICATIONS` | To show the alarms. | Runtime permission prompt |
| `CAMERA` | Scan the lead instructor's QR code (JOIN). | Runtime permission prompt |
| `RECEIVE_BOOT_COMPLETED` | Restore scheduled alarms after a restart. | None |
| `INTERNET` | US Naval Observatory time sync (NTP). | None |
| `VIBRATE`, `WAKE_LOCK` | Alarm vibration; keep the screen awake on a display. | None |

No foreground services, no location, contacts, photos, microphone or SMS.

## Apple App Store Connect

| Section | Answer |
|---|---|
| App Privacy ("nutrition label") | **Data Not Collected** |
| Tracking (ATT) | No tracking |
| Export compliance | No custom encryption (`ITSAppUsesNonExemptEncryption = NO` is set in the app) |
| Age rating | 4+ |
| Sign-in required | No |
| Review notes | "Tap START to run the scenario clock; tap a timer panel to start it. JOIN scans another device's QR code – a second device is not needed for review; the QR code is visible from the JOIN tab beside the clock. Alarms use standard local notifications." |
| Camera usage text | "The camera scans the lead instructor's QR code so this device can follow their scenario clock." (already in the app) |
