import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import '../core/share_codec.dart';

/// web/index.html moves "#IMTC1...." out of the address into window.imtJoin
/// before the app starts (so it never reaches the router or the server).
/// Returns it once, or null.
String? takeLaunchJoinCode() {
  String? text;
  try {
    final v = globalContext['imtJoin']?.dartify();
    if (v is String) text = v;
    globalContext['imtJoin'] = null;
  } catch (_) {}
  text ??= Uri.base.fragment;
  return findShareCode(text);
}
