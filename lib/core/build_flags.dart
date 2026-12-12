/// Compile-time switches, set with --dart-define.
library;

/// Time sync with USNO (phones, over NTP) or the hosting server (web, over
/// HTTP). On by default. Build with `--dart-define=TIME_SYNC=false` for hosts
/// that only serve static files (Railway Websites, GitHub Pages, S3): the
/// clock then runs on the device's own time and makes no time requests.
const bool kTimeSync = bool.fromEnvironment('TIME_SYNC', defaultValue: true);
