import 'package:flutter_test/flutter_test.dart';
import 'package:imt_scenario_clock/core/alarm_plan.dart';
import 'package:imt_scenario_clock/core/clock_models.dart';
import 'package:imt_scenario_clock/core/format.dart';

const sec = 1000000;
const minute = 60 * sec;

void main() {
  group('format', () {
    test('hms and dates', () {
      final t = DateTime.utc(2026, 8, 14, 6, 5, 9);
      expect(hms(t), '06:05:09');
      expect(hhmm(t), '0605');
      expect(longDate(t), 'FRIDAY  14 AUGUST 2026');
      expect(shortDate(t), '14 AUG 2026');
    });

    test('countdown rounds remaining time up', () {
      expect(countdown(30 * minute), '30:00');
      expect(countdown(30 * minute - 1), '30:00');
      expect(countdown(29 * minute + 59 * sec + 1), '30:00');
      expect(countdown(1), '00:01');
      expect(countdown(0), '+00:00');
      expect(countdown(-61 * sec), '+01:01');
      expect(countdown(90 * minute), '01:30:00');
    });

    test('elapsed', () {
      expect(elapsedHms(0), '00:00:00');
      expect(elapsedHms(3723 * sec + 999999), '01:02:03');
    });

    test('speed labels', () {
      expect(speedLabel(1), '1×');
      expect(speedLabel(4), '4×');
      expect(speedLabel(0.5), '0.5×');
      expect(speedLabel(2.25), '2.25×');
    });

    test('time zone labels', () {
      expect(tzAbbrev('CST'), 'CST');
      expect(tzAbbrev('Central Standard Time'), 'CST');
      expect(tzAbbrev('Mountain Daylight Time'), 'MDT');
      expect(tzAbbrev('Coordinated Universal Time'), 'UTC');
      expect(tzAbbrev('GMT-06:00'), 'GMT-06:00');
    });

    test('scenario day', () {
      final start = DateTime.utc(2026, 8, 14, 6);
      expect(scenarioDay(DateTime.utc(2026, 8, 14, 23, 59), start), 1);
      expect(scenarioDay(DateTime.utc(2026, 8, 15, 0, 1), start), 2);
    });
  });

  group('planAlarms', () {
    final start = DateTime.utc(2026, 8, 14, 6);

    test('running timer gets warning and expiry alarms', () {
      final t = CountdownModel(id: 'a', label: 'BRIEFING', durationUs: 30 * minute)..toggle(0);
      final plan = planAlarms(
        nowUs: 0,
        scenario: ScenarioClock(base: start),
        timers: [t],
        events: const [],
        warnUs: 5 * minute,
      );
      expect(plan.map((a) => a.kind), [AlarmKind.warning, AlarmKind.expiry]);
      expect(plan[0].trueUs, 25 * minute);
      expect(plan[1].trueUs, 30 * minute);
      expect(plan[0].title, 'BRIEFING: 5 min remaining');
    });

    test('paused and ready timers get nothing; past warning skipped', () {
      final paused = CountdownModel(id: 'p', label: 'P', durationUs: 10 * minute)
        ..toggle(0)
        ..toggle(minute);
      final ready = CountdownModel(id: 'r', label: 'R', durationUs: 10 * minute);
      final overdue = CountdownModel(id: 'l', label: 'L', durationUs: 10 * minute)..toggle(0);
      final plan = planAlarms(
        nowUs: 7 * minute,
        scenario: ScenarioClock(base: start),
        timers: [paused, ready, overdue],
        events: const [],
        warnUs: 5 * minute,
      );
      expect(plan.length, 1);
      expect(plan.single.kind, AlarmKind.expiry);
    });

    test('scenario events follow speed and skip when paused', () {
      final scn = ScenarioClock(base: start, speed: 4)..start(0);
      final events = [
        ScenarioEvent(id: 'e1', label: 'OP PERIOD CHANGE', at: DateTime.utc(2026, 8, 14, 7)),
        ScenarioEvent(id: 'e0', label: 'PAST', at: DateTime.utc(2026, 8, 14, 5)),
      ];
      final plan = planAlarms(nowUs: 0, scenario: scn, timers: const [], events: events, warnUs: 0);
      expect(plan.length, 1);
      expect(plan.single.trueUs, 15 * minute);
      expect(plan.single.title, 'Scenario 0700: OP PERIOD CHANGE');

      scn.pause(minute);
      expect(planAlarms(nowUs: minute, scenario: scn, timers: const [], events: events, warnUs: 0), isEmpty);
    });

    test('device time applies the sync offset', () {
      const a = AlarmSpec(id: 1, kind: AlarmKind.expiry, title: '', body: '', trueUs: 1000 * sec);
      expect(a.deviceUs(2 * sec), 998 * sec);
    });

    test('caps the number of alarms', () {
      final scn = ScenarioClock(base: start)..start(0);
      final events = [
        for (var i = 1; i <= 100; i++)
          ScenarioEvent(id: 'e$i', label: 'E$i', at: start.add(Duration(minutes: i))),
      ];
      final plan = planAlarms(nowUs: 0, scenario: scn, timers: const [], events: events, warnUs: 0);
      expect(plan.length, maxScheduledAlarms);
      expect(plan.first.title, 'Scenario 0601: E1');
      expect(plan.map((a) => a.id).toSet().length, plan.length, reason: 'ids unique');
    });
  });
}
