import 'package:web/web.dart' as web;

/// Browser full screen (no-op where the browser refuses, e.g. inside a frame
/// that does not allow it).
void setFullscreen(bool on) {
  try {
    if (on) {
      if (web.document.fullscreenElement == null) web.document.documentElement?.requestFullscreen();
    } else if (web.document.fullscreenElement != null) {
      web.document.exitFullscreen();
    }
  } catch (_) {}
}

/// Called once the app is running: removes the page's loading message.
void appReady() {
  try {
    web.document.getElementById('loading')?.remove();
  } catch (_) {}
}
