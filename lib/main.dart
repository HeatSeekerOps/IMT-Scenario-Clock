import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import 'state/clock_controller.dart';
import 'ui/display_screen.dart';
import 'ui/fullscreen.dart';
import 'ui/theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  LicenseRegistry.addLicense(() async* {
    yield LicenseEntryWithLineBreaks(['Roboto (font)'], await rootBundle.loadString('assets/fonts/OFL.txt'));
  });
  final controller = await ClockController.load();
  runApp(ScenarioClockApp(controller: controller));
  appReady();
  // Keep the screen on: this app is meant to sit on a projector or tablet.
  try {
    await WakelockPlus.enable();
  } catch (_) {}
  await controller.startServices();
}

class ScenarioClockApp extends StatelessWidget {
  ScenarioClockApp({super.key, required this.controller});

  final ClockController controller;

  @override
  Widget build(BuildContext context) {
    // Rebuild the Material theme when the colour theme changes.
    return ValueListenableBuilder<int>(
      valueListenable: controller.themeVersion,
      builder: (context, _, __) => MaterialApp(
        title: 'IMT Scenario Clock',
        debugShowCheckedModeBanner: false,
        theme: buildTheme(),
        home: DisplayScreen(controller: controller),
      ),
    );
  }
}
