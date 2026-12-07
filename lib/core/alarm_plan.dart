// Works out which OS alarms should be scheduled for the current state. Pure Dart.

import 'clock_models.dart';
import 'format.dart';

enum AlarmKind { warning, expiry, scenarioEvent }

class AlarmSpec {
  const AlarmSpec({
    required this.id,
    required this.kind,
    required this.title,
    required this.body,
    required this.trueUs,
  });

  /// Stable notification id.
  final int id;
  final AlarmKind kind;
  final String title;
  final String body;

  /// Fire instant on the corrected (USNO) clock, microseconds since epoch.
  final int trueUs;

  /// Fire instant on the device clock, which is what the OS schedules against.
  int deviceUs(int offsetUs) => trueUs - offsetUs;

  @override
  String toString() => 'AlarmSpec($id, $kind, $title, $trueUs)';
}

/// iOS keeps at most 64 pending notifications per app.
const int maxScheduledAlarms = 60;

List<AlarmSpec> planAlarms({
  required int nowUs,
  required ScenarioClock scenario,
  required List<CountdownModel> timers,
  required List<ScenarioEvent> events,
  required int warnUs,
}) {
  final out = <AlarmSpec>[];
  // Ignore anything due within the next half second; the UI shows it anyway.
  final earliest = nowUs + 500000;

  for (var i = 0; i < timers.length; i++) {
    final t = timers[i];
    if (t.state != RunState.running) continue;
    final warnAt = t.endUs - warnUs;
    if (warnUs > 0 && warnAt > earliest) {
      final mins = (warnUs / 60e6);
      final minsText = mins == mins.roundToDouble() ? mins.toInt().toString() : mins.toStringAsFixed(1);
      out.add(AlarmSpec(
        id: 100 + i * 2,
        kind: AlarmKind.warning,
        title: '${t.label}: $minsText min remaining',
        body: 'Countdown timer warning.',
        trueUs: warnAt,
      ));
    }
    if (t.endUs > earliest) {
      out.add(AlarmSpec(
        id: 101 + i * 2,
        kind: AlarmKind.expiry,
        title: '${t.label}: TIME EXPIRED',
        body: 'Countdown timer has reached zero.',
        trueUs: t.endUs,
      ));
    }
  }

  final sorted = [...events]..sort((a, b) => a.at.compareTo(b.at));
  for (var i = 0; i < sorted.length; i++) {
    final e = sorted[i];
    final fire = scenario.realUsWhenReaches(e.at, nowUs);
    if (fire == null || fire <= earliest) continue;
    out.add(AlarmSpec(
      id: 1000 + i,
      kind: AlarmKind.scenarioEvent,
      title: 'Scenario ${hhmm(e.at)}: ${e.label}',
      body: 'Scenario time ${shortDate(e.at)} ${hhmm(e.at)}.',
      trueUs: fire,
    ));
  }

  out.sort((a, b) => a.trueUs.compareTo(b.trueUs));
  return out.length > maxScheduledAlarms ? out.sublist(0, maxScheduledAlarms) : out;
}
