# IMT Scenario Clock – Privacy Policy

_Effective: 9 December 2026 · Publisher: HeatSeekerOps · Covers the phone app
(Android, iOS), the web version and the WordPress plugin._

IMT Scenario Clock collects no personal information, in the phone app or the
web version. It has no accounts, no analytics, no advertising and no
third-party tracking, and it does not sell or share data. Clock data stays on
your device or in your browser.

## What stays on your device

- **Clock setup and state** (course title, incident name, colour theme, timer
  labels and durations, scenario events, clock and timer times) is saved on the
  device so the clock survives the app being closed. In the web version it is
  saved in the browser's local storage. It leaves the device only as described
  under QR sharing.
- **Camera.** Used only when you tap JOIN, to scan another instructor's QR
  code. Images are processed on the device and are not saved or sent anywhere.
- **Notifications and alarms.** In the phone app, alarms are scheduled with the
  device's own notification system. The web version shows warnings on screen
  only.

## QR sharing

The QR code contains the clock setup listed above (no names, contact details
or device identifiers). Anyone who scans it receives that setup. Only display
what you are comfortable sharing in the room.

## Time synchronisation

- **Phone app:** Sync USNO (or automatic sync) sends a standard NTP time
  request to the US Naval Observatory's public time servers. This reveals your
  IP address to those servers; the request contains no personal information.
- **Web version:** the clock asks the server hosting the page for the current
  time (the WordPress plugin's time endpoint or `time.php`). The request
  carries only a random cache-busting number; nothing about your clock is sent.

## Web version and WordPress plugin

- **Nothing is stored on the web server.** No accounts, database tables,
  settings records or uploaded files. Each browser keeps its own clock;
  clearing the browser's site data erases it.
- **What the hosting server receives** is the same as for any web page:
  requests for the app's files and the time checks above. If the website keeps
  access logs, those requests appear there (IP address, browser type, time).
  Those logs belong to the organisation running the website and follow its own
  policies; IMT Scenario Clock adds no personal information to them.
- **Outside requests.** The web engine may try to download a fallback font
  from Google's font servers, and the QR scanner may load its decoding code
  from a public content delivery network the first time the camera is opened.
  These reveal the browser's IP address to those providers; no clock data is
  sent with them.
- **Camera.** The browser asks permission before the JOIN scanner can use the
  camera. Images are processed in the browser and are not saved or sent.

## Excel workbook

The phone app can send the Excel workbook through the device's share menu; the
web version offers it as a download. What happens to it after that is governed
by the service or device you choose. The workbook stores its setup inside the
file itself.

## Children

The app is a professional training tool and is not directed at children.

## Changes and contact

Changes to this policy will be posted at this address with a new effective
date. Questions can be sent to HeatSeekerOps through the contact address listed
on the app's store page.
