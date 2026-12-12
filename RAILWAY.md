# Hosting the web clock on Railway

This branch (`railway-web`) builds the web version for static hosts such as
Railway Websites. It is the same app with time sync turned off at build time
(`--dart-define=TIME_SYNC=false`):

- no requests to USNO, `time.php` or any time endpoint;
- the header shows **DEVICE CLOCK**, and the SYNC buttons and the sync
  settings are hidden;
- everything else (scenario clock, stopwatch, timers, on-screen alerts, QR
  lead/follow, Excel download) works as before.

The phone apps and the WordPress plugin are unchanged: without the flag,
`TIME_SYNC` defaults to on.

## How the build gets to Railway

Railway's builder (Railpack) does not build Flutter, so GitHub Actions does:

1. Push to `railway-web` (or run **Actions → Railway site → Run workflow**).
2. `.github/workflows/railway-site.yml` runs analyze and tests, builds the web
   app, adds `web_railway/_headers`, and force-pushes the finished files to
   the **`railway-site`** branch (plain HTML/JS, nothing else).
3. Railway serves `railway-site` as a static website. No containers run, so
   static hosting costs nothing.

## One-time Railway setup

1. railway.com/new → **Website** → pick `HeatSeekerOps/IMT-Scenario-Clock`.
2. In the service **Settings**, set the source branch to **`railway-site`**.
   Leave the output directory empty (the files are at the branch root) and
   don't set a start command, so the site stays static.
3. **Networking** → generate a `*.up.railway.app` domain, or add a custom
   domain. Railway gives it HTTPS, which the JOIN camera scanner needs.

Each later push to `railway-web` redeploys automatically.

## Notes

- Join links use the `#` part of the address, so no rewrite rules are needed.
- `_headers` stops browsers caching `index.html`, the bootstrap script and the
  service worker, so a new build shows up on the next reload.
- The clock is only as accurate as each device's own clock. Phones and
  computers normally set their time from the network automatically.
- To keep this branch current with `main`: `git merge main` into
  `railway-web` and push.
