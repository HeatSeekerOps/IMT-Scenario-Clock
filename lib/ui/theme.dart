import 'dart:ui' show FontFeature;

import 'package:flutter/material.dart';

/// App colours. Six are themeable (hex codes in Setup, shared through the join
/// QR code); the rest are derived from them or fixed so status colours always
/// mean the same thing.
class Palette {
  /// Default theme, in the order: background, panel, panel header, accent,
  /// text, secondary text.
  static const defaultTheme = ['0A1628', '13243B', '1C3556', 'F2A900', 'FFFFFF', '8FA3BF'];

  // ---- themeable
  static Color bg = const Color(0xFF0A1628);
  static Color panel = const Color(0xFF13243B);
  static Color panelHeader = const Color(0xFF1C3556);
  static Color amber = const Color(0xFFF2A900); // accent
  static Color white = const Color(0xFFFFFFFF); // text
  static Color muted = const Color(0xFF8FA3BF); // secondary text

  // ---- derived
  static Color clockPanel = const Color(0xFF0F1F35);
  static Color light = const Color(0xFFC9D6E8);
  static Color idle = const Color(0xFF344863);
  static Color onAccent = const Color(0xFF0A1628);

  // ---- fixed
  static const warn = Color(0xFFF2A900);
  static const green = Color(0xFF2EA043);
  static const syncGreen = Color(0xFF57AB5A);
  static const red = Color(0xFFDA3633);
  static const pure = Color(0xFFFFFFFF);
  static const ink = Color(0xFF0A1628);

  /// "#0a1628" / "0A1628" -> "0A1628", or null if not a 6-digit hex colour.
  static String? normHex(String? v) {
    if (v == null) return null;
    var s = v.trim().toUpperCase();
    if (s.startsWith('#')) s = s.substring(1);
    return RegExp(r'^[0-9A-F]{6}$').hasMatch(s) ? s : null;
  }

  static Color _hex(String h) => Color(0xFF000000 | int.parse(h, radix: 16));

  /// The six hex values in effect (invalid or missing entries use the default).
  static List<String> resolve(List<String>? theme) => [
        for (var i = 0; i < 6; i++)
          normHex(theme != null && i < theme.length ? theme[i] : null) ?? defaultTheme[i],
      ];

  static bool isDefault(List<String>? theme) {
    final r = resolve(theme);
    for (var i = 0; i < 6; i++) {
      if (r[i] != defaultTheme[i]) return false;
    }
    return true;
  }

  static void apply(List<String>? theme) {
    final r = resolve(theme).map(_hex).toList();
    bg = r[0];
    panel = r[1];
    panelHeader = r[2];
    amber = r[3];
    white = r[4];
    muted = r[5];
    clockPanel = Color.lerp(bg, panel, 0.5)!;
    light = Color.lerp(muted, white, 0.5)!;
    idle = Color.lerp(panelHeader, white, 0.12)!;
    onAccent = amber.computeLuminance() > 0.35 ? ink : pure;
  }
}

/// Digits that do not shift width as they change.
const tabular = [FontFeature.tabularFigures()];

ThemeData buildTheme() {
  final base = ThemeData(
    useMaterial3: true,
    fontFamily: 'AppSans',
    brightness: Brightness.dark,
    colorScheme: ColorScheme.fromSeed(
      seedColor: Palette.amber,
      brightness: Brightness.dark,
      surface: Palette.panel,
      primary: Palette.amber,
      onPrimary: Palette.ink,
    ),
    scaffoldBackgroundColor: Palette.bg,
  );
  return base.copyWith(
    appBarTheme: AppBarTheme(
      backgroundColor: Palette.bg,
      foregroundColor: Palette.white,
      elevation: 0,
      centerTitle: false,
    ),
    bottomSheetTheme: BottomSheetThemeData(backgroundColor: Palette.panel),
    // Message bars: light text on a dark bar (the default assumes a light bar).
    snackBarTheme: SnackBarThemeData(
      backgroundColor: Palette.panelHeader,
      contentTextStyle: TextStyle(color: Palette.white, fontSize: 15, fontWeight: FontWeight.w600),
      actionTextColor: Palette.amber,
      behavior: SnackBarBehavior.floating,
    ),
    dialogTheme: DialogThemeData(backgroundColor: Palette.panel),
    inputDecorationTheme: InputDecorationTheme(
      border: OutlineInputBorder(),
      isDense: true,
    ),
  );
}
