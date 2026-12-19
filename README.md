# IMT Scenario Clock

A scenario clock for running incident management team courses and exercises
on a big screen: a scenario clock, a stopwatch and countdown timers, scheduled
scenario events, and peer-to-peer sharing from the lead instructor to coaches
by QR code. One Flutter code base runs as an Android and iOS app (alarms that
sound with the phone locked, time synchronised to the US Naval Observatory
master clock), in a browser, and as a WordPress plugin; an Excel workbook
covers the classroom PC.

**Try it in a browser:** https://clock.droppointone.app

## Features

- **Scenario clock** – start, pause, reset, jump −15 / +15 / +60 minutes, set
  any scenario date and time, and run faster than real time (0.5× – 60×).
  Changing speed never makes the clock jump. Shows the scenario date and
  SCENARIO DAY count. **NOW** sets the clock to the current local time and
  runs it at real time, to time a real session (room changes, breaks) with
  the event alerts.
- **Stopwatch** – start / stop / reset.
- **Countdown timers** – up to six, each with its own label and duration.
  Amber in the final minutes (threshold set in Setup), then red, flashing and
  counting overtime (+MM:SS) once expired.
- **Alarms** – scheduled with the operating system, so they fire with the app
  in the background, the screen locked or the app closed:
  - timer warning (final N minutes) and expiry; expiry alarms repeat until
    dismissed on Android and use the alarm audio stream;
  - **scenario events** (injects, op-period changes, briefings) that fire when
    the *scenario* clock reaches a set time, following speed and pauses.
    Events can be typed in one by one or made from a pasted agenda (see
    [Pasting an agenda](#pasting-an-agenda)).
- **US Naval Observatory time sync** – queries the USNO public NTP servers
  (tick/tock.usno.navy.mil, ntp2.usno.navy.mil, then the Colorado Springs
  alternate master clock) and corrects the displayed local time to UTC(USNO).
  Takes four samples and keeps the shortest round trip; the display shows the
  last sync and its accuracy. Running clocks and timers are not disturbed.
- **Instructor / coach sharing (QR code)** – a JOIN tab on the right edge of
  the display (or a swipe in from the right) slides out the join code. Coaches tap **JOIN** and scan it; their device then *follows* the
  lead: same scenario clock, timers and events, with its own alarms, but no
  controls (except the stopwatch, which is always each device's own). Peer to peer and offline: no server, no pairing, no network
  needed. After the lead changes something (pause, jump, timer, event) the
  code's version number goes up (`v12 · 1032`); coaches compare it with the
  `FOLLOWING LEAD · v12` line on their screen and rescan if it differs.
  Followers show the same code, so a coach's tablet in a breakout room can
  pass it on.
- **Desktop version included** – the Excel workbook for the classroom PC is
  bundled in the app: Setup → *Share Excel workbook* (or *Send Excel version*
  in the JOIN panel) sends it by email, Teams, Drive or Files. It shows the
  same join QR code, so phones can follow the classroom computer.
- **Custom colours** – six hex colours in Setup (background, panels, panel
  headers, accent, text, secondary text), in the app and the Excel workbook.
  The theme travels in the join QR code, so coach devices match the lead.
  Warning, running and expired colours stay fixed.
- **Web version and WordPress plugin** – the same app runs in a browser: use
  the hosted copy at https://clock.droppointone.app, unzip
  `IMT-Scenario-Clock-web.zip` into any web-server folder, or install
  `imt-scenario-clock-wordpress.zip` and use the `[imt_scenario_clock]`
  shortcode. Browsers can lead or follow by QR code like the phones. In a
  browser, alarms show on screen only, and time is checked against the hosting
  server rather than USNO directly (the hosted copy uses the device clock).
  After an update the page reloads itself once to show the new version.
- **Presentation mode** – full screen, screen kept awake, sized for a
  projector or TV (landscape) or a tablet (portrait). Tap any panel for its
  controls.
- **Nothing is lost** – all times are calculated from stored instants, not
  counted, and state is saved continuously, so closing the app, a dead battery
  swap or a reboot does not lose time.

## Using it

| Do this | How |
|---|---|
| Start / pause the scenario | **START** in the control bar, or tap the clock |
| Set scenario time | **SET TIME**, or tap the clock |
| Time a real session | **NOW**: scenario clock = current time, running at 1× |
| Timer or stopwatch controls | Tap the panel |
| Labels, durations, events, banner text | **SETUP** |
| Load events from an agenda | **SETUP** → Scenario events → **Paste agenda…** |
| Sync time | **SYNC USNO** (also runs at launch unless turned off) |
| Follow the lead instructor | **JOIN**, scan the code on their display; **RESCAN LEAD** after changes |
| Show the join code | Tap the **JOIN** tab on the right edge, or swipe in from the right; **ENLARGE** for full screen. Hide the tab in Setup → Sharing |
| Big screen | **PRESENT**; exit with the faint icon bottom-right |

On first launch the app asks for notification permission (and on Android 14+,
**Alarms & reminders**). Both are needed for alarms. If exact alarms are
refused, alarms still fire but Android may delay them by several minutes;
Setup shows a warning.

## Project layout

```
lib/core/      pure-Dart timing models, formatting, NTP packets, alarm planning (unit tested)
lib/services/  USNO NTP client (UDP 123) and OS alarm scheduling
lib/state/     ClockController: state, persistence, alarm rescheduling, sync
lib/ui/        display screen, action sheets, setup screen
test/          unit tests
tool/          platform setup scripts used by CI
web/           web shell (index.html, manifest, icons)
wordpress/     WordPress plugin (PHP); web_extra/ standalone extras (time.php)
desktop/       Excel version: VBA sources and build scripts (see desktop/README.md)
assets/        bundled Excel workbook
store/         store listing text, privacy policy, declarations, graphics, PUBLISHING.md
```

### Branches

| Branch | What it is |
|---|---|
| `main` | The app. Every push builds and publishes a GitHub Release: APK, unsigned iOS build, web zip, WordPress plugin, Excel workbook. |
| `railway-web` | `main` plus the hosted-web differences: built with `--dart-define=TIME_SYNC=false` (static hosting has no `time.php`). Changes are copied over from `main`. See `RAILWAY.md` on that branch. |
| `railway-site` | Build output only, force-pushed by CI from `railway-web`. Railway serves it at https://clock.droppointone.app. Don't edit it by hand. |

## Pasting an agenda

Setup → Scenario events → **Paste agenda…** turns a copied agenda into scenario
events, with a preview before anything is added. One event per line:

```
DATE | TIME | ITEM | WHO
```

Only the time is required. Rows without a date use the date above them, and a
line with only a date (such as `Day 2` or `Tuesday, March 4`) starts a new day.
A range such as `0800-0830` uses its start. Everything that is not the date or
time becomes the event name. Tables copied from Word or Excel (tab-separated)
work too. The template is in the app (COPY TEMPLATE) and in
[`web/agenda-template.txt`](web/agenda-template.txt).

## Support

Questions or problems: support@droppointone.com

## Building

Requires Flutter 3.32 or later.

```bash
tool/ensure_platforms.sh   # only needed if android/ or ios/ are missing
flutter pub get
flutter test
flutter run                # on a connected device
flutter build apk --release
flutter build ipa          # needs an Apple developer account for signing
```

CI (GitHub Actions) analyses, runs the tests and builds a release APK and an
unsigned iOS build. Every build of `main` publishes the APK as a GitHub
Release: **Releases → latest → IMT-Scenario-Clock.apk** is the easiest way to
install it on a phone.

## Limitations

- **Following is by snapshot.** A follower does not see the lead's changes
  until it rescans; between changes the devices stay in step on their own.
  Agreement depends on device clocks: phones set their time automatically
  to well under a second, and USNO sync on both devices tightens it.
- **USNO sync needs outbound UDP port 123.** Agency networks often block it;
  the app then runs on the device clock and says so. A phone hotspot usually
  works.
- **iOS** cannot repeat a notification sound until dismissed, and alarms do
  not override silent mode (that needs Apple's Critical Alerts entitlement).
  iOS also caps pending notifications at 64; the app schedules the next 60.
- Until an upload key is set up, the Android APK from CI is signed with a
  debug key that changes with every build: fine for sideloading and testing,
  but each new APK needs the old app uninstalled first, and it can't go to the
  Play Store. Adding the repository secrets `ANDROID_UPLOAD_KEYSTORE_BASE64`,
  `ANDROID_UPLOAD_KEYSTORE_PASSWORD`, `ANDROID_UPLOAD_KEY_ALIAS` and
  `ANDROID_UPLOAD_KEY_PASSWORD` makes CI sign with your key instead (see
  `store/PUBLISHING.md`). Never commit the keystore itself. iOS distribution
  needs signing through an Apple developer account (TestFlight or MDM).

## License

Copyright 2026 HeatSeekerOps. Licensed under the [Apache License 2.0](LICENSE);
see [NOTICE](NOTICE). Third-party package licenses are listed in the app under
Setup → About and licenses.
