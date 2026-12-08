import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:imt_scenario_clock/core/clock_models.dart';
import 'package:imt_scenario_clock/core/share_codec.dart';
import 'package:imt_scenario_clock/ui/theme.dart';

ShareSnapshot snap(List<String>? theme) => ShareSnapshot(
      session: 'ABC234',
      rev: 3,
      issuedUs: 1796654400000000,
      settings: ClockSettings(theme: theme),
      scenario: ScenarioClock(base: DateTime.utc(2026, 8, 14, 6)),
      stopwatch: StopwatchModel(),
      timers: const [],
      events: const [],
    );

void main() {
  tearDown(() => Palette.apply(null));

  test('normHex accepts # and lower case, rejects junk', () {
    expect(Palette.normHex('#0a1628'), '0A1628');
    expect(Palette.normHex('0B3D2E'), '0B3D2E');
    expect(Palette.normHex('#12345'), isNull);
    expect(Palette.normHex('GG0000'), isNull);
    expect(Palette.normHex(null), isNull);
  });

  test('resolve fills invalid or missing entries with the default', () {
    expect(Palette.resolve(null), Palette.defaultTheme);
    expect(Palette.resolve(['#000000', 'bad'])[0], '000000');
    expect(Palette.resolve(['#000000', 'bad'])[1], Palette.defaultTheme[1]);
    expect(Palette.isDefault(['#0a1628', '13243b', '1C3556', 'F2A900', 'ffffff', '8FA3BF']), isTrue);
  });

  test('apply sets themeable colours and keeps status colours fixed', () {
    Palette.apply(['0B3D2E', '14532D', '166534', 'FACC15', 'F8FAFC', 'A7F3D0']);
    expect(Palette.bg, const Color(0xFF0B3D2E));
    expect(Palette.amber, const Color(0xFFFACC15));
    expect(Palette.onAccent, Palette.ink, reason: 'dark text on a light accent');
    expect(Palette.warn, const Color(0xFFF2A900));
    expect(Palette.green, const Color(0xFF2EA043));
    Palette.apply(['FFFFFF', 'F1F5F9', 'E2E8F0', '1D4ED8', '0F172A', '475569']);
    expect(Palette.onAccent, Palette.pure, reason: 'white text on a dark accent');
  });

  test('custom theme travels in the join code; default adds nothing', () {
    final custom = ['0B3D2E', '14532D', '166534', 'FACC15', 'F8FAFC', 'A7F3D0'];
    final r = decodeSnapshot(encodeSnapshot(snap(custom)));
    expect(r.settings.theme, custom);
    expect(decodeSnapshot(encodeSnapshot(snap(null))).settings.theme, isNull);
    expect(encodeSnapshot(snap(custom)).length, greaterThan(encodeSnapshot(snap(null)).length));
  });

  test('settings json keeps the theme', () {
    final s = ClockSettings(theme: ['0B3D2E', '14532D', '166534', 'FACC15', 'F8FAFC', 'A7F3D0']);
    expect(ClockSettings.fromJson(s.toJson()).theme, s.theme);
    expect(ClockSettings.fromJson(ClockSettings().toJson()).theme, isNull);
  });
}
