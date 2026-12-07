import 'dart:ui' show FontFeature;

import 'package:flutter/material.dart';

class Palette {
  static const bg = Color(0xFF0A1628);
  static const panel = Color(0xFF13243B);
  static const panelHeader = Color(0xFF1C3556);
  static const clockPanel = Color(0xFF0F1F35);
  static const white = Color(0xFFFFFFFF);
  static const muted = Color(0xFF8FA3BF);
  static const light = Color(0xFFC9D6E8);
  static const amber = Color(0xFFF2A900);
  static const green = Color(0xFF2EA043);
  static const syncGreen = Color(0xFF57AB5A);
  static const red = Color(0xFFDA3633);
  static const idle = Color(0xFF344863);
  static const ink = Color(0xFF0A1628);
}

/// Digits that do not shift width as they change.
const tabular = [FontFeature.tabularFigures()];

ThemeData buildTheme() {
  final base = ThemeData(
    useMaterial3: true,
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
    appBarTheme: const AppBarTheme(
      backgroundColor: Palette.bg,
      foregroundColor: Palette.white,
      elevation: 0,
      centerTitle: false,
    ),
    bottomSheetTheme: const BottomSheetThemeData(backgroundColor: Palette.panel),
    // Message bars: light text on a dark bar (the default assumes a light bar).
    snackBarTheme: const SnackBarThemeData(
      backgroundColor: Palette.panelHeader,
      contentTextStyle: TextStyle(color: Palette.white, fontSize: 15, fontWeight: FontWeight.w600),
      actionTextColor: Palette.amber,
      behavior: SnackBarBehavior.floating,
    ),
    dialogTheme: const DialogThemeData(backgroundColor: Palette.panel),
    inputDecorationTheme: const InputDecorationTheme(
      border: OutlineInputBorder(),
      isDense: true,
    ),
  );
}
