import 'package:flutter/material.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import 'state/clock_controller.dart';
import 'ui/display_screen.dart';
import 'ui/theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final controller = await ClockController.load();
  runApp(ScenarioClockApp(controller: controller));
  // Keep the screen on: this app is meant to sit on a projector or tablet.
  try {
    await WakelockPlus.enable();
  } catch (_) {}
  await controller.startServices();
}

class ScenarioClockApp extends StatelessWidget {
  const ScenarioClockApp({super.key, required this.controller});

  final ClockController controller;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'IMT Scenario Clock',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(),
      home: DisplayScreen(controller: controller),
    );
  }
}
