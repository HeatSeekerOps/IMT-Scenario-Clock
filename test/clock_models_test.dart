import 'package:flutter_test/flutter_test.dart';
import 'package:imt_scenario_clock/core/clock_models.dart';

const sec = 1000000;
const minute = 60 * sec;

void main() {
  final start = DateTime.utc(2026, 8, 14, 6);

  group('ScenarioClock', () {
    test('paused clock holds its time', () {
      final c = ScenarioClock(base: start);
      expect(c.at(0), start);
      expect(c.at(10 * minute), start);
    });

    test('runs at real time', () {
      final c = ScenarioClock(base: start)..start(1000);
      expect(c.at(1000 + 90 * sec), start.add(const Duration(seconds: 90)));
    });

    test('startAt shows the given time and runs at real time', () {
      final c = ScenarioClock(base: start, speed: 4)..start(0);
      final now = DateTime.utc(2026, 12, 12, 14, 5);
      c.startAt(now, 30 * minute);
      expect(c.running, isTrue);
      expect(c.speed, 1.0);
      expect(c.at(30 * minute), now);
      expect(c.at(40 * minute), now.add(const Duration(minutes: 10)));
    });

    test('pause then resume keeps elapsed time', () {
      final c = ScenarioClock(base: start)..start(0);
      c.pause(10 * minute);
      expect(c.at(50 * minute), start.add(const Duration(minutes: 10)));
      c.start(60 * minute);
      expect(c.at(65 * minute), start.add(const Duration(minutes: 15)));
    });

    test('speed change mid-run does not jump', () {
      final c = ScenarioClock(base: start)..start(0);
      final before = c.at(10 * minute);
      c.setSpeed(4, 10 * minute);
      expect(c.at(10 * minute), before);
      expect(c.at(11 * minute), before.add(const Duration(minutes: 4)));
    });

    test('jump moves forward and back', () {
      final c = ScenarioClock(base: start)..start(0);
      c.jump(const Duration(minutes: 15), 5 * minute);
      expect(c.at(5 * minute), start.add(const Duration(minutes: 20)));
      c.jump(const Duration(minutes: -15), 5 * minute);
      expect(c.at(5 * minute), start.add(const Duration(minutes: 5)));
    });

    test('realUsWhenReaches accounts for speed', () {
      final c = ScenarioClock(base: start, speed: 2)..start(0);
      final target = start.add(const Duration(hours: 1));
      expect(c.realUsWhenReaches(target, 0), 30 * minute);
      expect(c.realUsWhenReaches(start, 0), isNull, reason: 'already reached');
      c.pause(minute);
      expect(c.realUsWhenReaches(target, minute), isNull, reason: 'paused');
    });

    test('rejects zero speed', () {
      expect(() => ScenarioClock(base: start).setSpeed(0, 0), throwsArgumentError);
    });

    test('shiftReal keeps a running clock steady', () {
      final c = ScenarioClock(base: start)..start(0);
      final t = c.at(5 * minute);
      c.shiftReal(2 * sec);
      expect(c.at(5 * minute + 2 * sec), t);
    });

    test('json round trip', () {
      final c = ScenarioClock(base: start, speed: 3)..start(42);
      final r = ScenarioClock.fromJson(c.toJson());
      expect(r.at(42 + minute), c.at(42 + minute));
      expect(r.speed, 3);
      expect(r.running, isTrue);
    });
  });

  group('StopwatchModel', () {
    test('accumulates across stops', () {
      final s = StopwatchModel();
      expect(s.state, RunState.ready);
      s.toggle(0);
      expect(s.elapsedUs(5 * sec), 5 * sec);
      s.toggle(5 * sec);
      expect(s.state, RunState.paused);
      s.toggle(100 * sec);
      expect(s.elapsedUs(103 * sec), 8 * sec);
      s.reset();
      expect(s.elapsedUs(200 * sec), 0);
    });
  });

  group('CountdownModel', () {
    CountdownModel make() => CountdownModel(id: 'a', label: 'BRIEFING', durationUs: 30 * minute);

    test('ready shows full duration', () {
      final t = make();
      expect(t.remaining(999), 30 * minute);
      expect(t.isExpired(999), isFalse);
    });

    test('counts down, pauses and resumes', () {
      final t = make()..toggle(0);
      expect(t.remaining(10 * minute), 20 * minute);
      t.toggle(10 * minute);
      expect(t.state, RunState.paused);
      expect(t.remaining(25 * minute), 20 * minute);
      t.toggle(30 * minute);
      expect(t.remaining(35 * minute), 15 * minute);
    });

    test('warning and expiry with overtime', () {
      final t = make()..toggle(0);
      expect(t.isWarning(26 * minute, 5 * minute), isTrue);
      expect(t.isWarning(20 * minute, 5 * minute), isFalse);
      expect(t.isExpired(30 * minute), isTrue);
      expect(t.remaining(32 * minute), -2 * minute);
      expect(t.isWarning(32 * minute, 5 * minute), isFalse);
    });

    test('reset restores duration', () {
      final t = make()..toggle(0);
      t.reset();
      expect(t.state, RunState.ready);
      expect(t.remaining(40 * minute), 30 * minute);
    });

    test('setDuration applies immediately when ready', () {
      final t = make()..setDuration(const Duration(minutes: 45));
      expect(t.remaining(0), 45 * minute);
    });

    test('json round trip', () {
      final t = make()..toggle(5);
      final r = CountdownModel.fromJson(t.toJson());
      expect(r.remaining(10 * minute), t.remaining(10 * minute));
      expect(r.label, 'BRIEFING');
    });
  });

  group('ClockSettings', () {
    test('json round trip', () {
      final s = ClockSettings(speed: 2, warnMinutes: 2.5, title: 'X');
      final r = ClockSettings.fromJson(s.toJson());
      expect(r.speed, 2);
      expect(r.warnMinutes, 2.5);
      expect(r.warnUs, 150 * sec);
      expect(r.title, 'X');
      expect(r.scenarioStart, s.scenarioStart);
    });
  });
}
