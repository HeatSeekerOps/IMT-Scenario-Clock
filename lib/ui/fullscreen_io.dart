import 'package:flutter/services.dart';

void setFullscreen(bool on) {
  SystemChrome.setEnabledSystemUIMode(on ? SystemUiMode.immersiveSticky : SystemUiMode.edgeToEdge);
}

/// Called once the app is running (web: removes the loading message).
void appReady() {}
