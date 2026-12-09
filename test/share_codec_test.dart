import 'dart:convert';
import 'dart:io' show ZLibCodec;
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:imt_scenario_clock/core/clock_models.dart';
import 'package:imt_scenario_clock/core/share_codec.dart';

const sec = 1000000;
const minute = 60 * sec;
const now = 1796654400000000; // late 2026, µs

ShareSnapshot sample({int timers = 3, int events = 2, int rev = 7, String session = 'ABC234'}) {
  final start = DateTime.utc(2026, 8, 14, 6);
  final scenario = ScenarioClock(base: start, speed: 4)..start(now - 10 * minute);
  final ts = [
    for (var i = 0; i < timers; i++)
      CountdownModel(id: 't$i', label: 'PLANNING MEETING $i', durationUs: (30 + i) * minute),
  ];
  if (ts.isNotEmpty) ts.first.toggle(now - 5 * minute);
  if (ts.length > 1) {
    ts[1]
      ..toggle(now - 5 * minute)
      ..toggle(now - 2 * minute);
  }
  return ShareSnapshot(
    session: session,
    rev: rev,
    issuedUs: now,
    settings: ClockSettings(title: 'ALL-HAZARDS IMT COURSE — FUNCTIONAL EXERCISE', warnMinutes: 2.5),
    scenario: scenario,
    stopwatch: StopwatchModel()..toggle(now - 90 * sec),
    timers: ts,
    events: [
      for (var i = 0; i < events; i++)
        ScenarioEvent(id: 'e$i', label: 'OP PERIOD CHANGE $i', at: start.add(Duration(hours: i + 1))),
    ],
  );
}

void main() {
  test('round trip keeps what the follower displays', () {
    final s = sample();
    final code = encodeSnapshot(s);
    expect(code, startsWith(sharePrefix));
    final r = decodeSnapshot(code);

    expect(r.session, 'ABC234');
    expect(r.rev, 7);
    expect(r.settings.title, s.settings.title);
    expect(r.settings.warnMinutes, 2.5);
    expect(r.scenario.speed, 4);
    expect(r.scenario.running, isTrue);
    for (final t in [now, now + 37 * minute]) {
      expect(r.scenario.at(t), s.scenario.at(t));
      expect(r.stopwatch.elapsedUs(t), s.stopwatch.elapsedUs(t));
      for (var i = 0; i < s.timers.length; i++) {
        expect(r.timers[i].remaining(t), s.timers[i].remaining(t));
        expect(r.timers[i].state, s.timers[i].state);
        expect(r.timers[i].label, s.timers[i].label);
      }
    }
    expect(r.events.map((e) => e.at), s.events.map((e) => e.at));
    expect(r.events.first.label, 'OP PERIOD CHANGE 0');
  });

  test('stable: same state gives the same code', () {
    expect(encodeSnapshot(sample()), encodeSnapshot(sample()));
  });

  test('a full course setup still fits comfortably in a QR code', () {
    final code = encodeSnapshot(sample(timers: 6, events: 20));
    // QR version 40 at error correction L holds 2953 bytes.
    expect(code.length, lessThan(1500), reason: 'code is ${code.length} characters');
  });

  test('rejects foreign and damaged codes', () {
    expect(() => decodeSnapshot('https://example.com'), throwsFormatException);
    expect(() => decodeSnapshot('${sharePrefix}not-base64!!'), throwsFormatException);
    final code = encodeSnapshot(sample());
    expect(() => decodeSnapshot(code.substring(0, code.length ~/ 2)), throwsFormatException);
  });

  group('classifyJoin', () {
    final snap = sample(rev: 7, session: 'ABC234');

    test('lead device asks before replacing its own clock', () {
      expect(classifyJoin(isFollower: false, currentSession: 'ZZZ999', currentRev: 3, incoming: snap),
          JoinDecision.confirmReplace);
    });

    test('lead scanning its own code', () {
      expect(classifyJoin(isFollower: false, currentSession: 'ABC234', currentRev: 7, incoming: snap),
          JoinDecision.ownCode);
    });

    test('follower updates, ignores same or older', () {
      expect(classifyJoin(isFollower: true, currentSession: 'ABC234', currentRev: 5, incoming: snap),
          JoinDecision.update);
      expect(classifyJoin(isFollower: true, currentSession: 'ABC234', currentRev: 7, incoming: snap),
          JoinDecision.alreadyCurrent);
      expect(classifyJoin(isFollower: true, currentSession: 'ABC234', currentRev: 9, incoming: snap),
          JoinDecision.older);
    });

    test('follower asks before switching lead', () {
      expect(classifyJoin(isFollower: true, currentSession: 'QQQ777', currentRev: 1, incoming: snap),
          JoinDecision.confirmSwitchLead);
    });
  });

  test('session ids are 6 unambiguous characters', () {
    final id = newSessionId(Random(1));
    expect(id.length, 6);
    expect(RegExp(r'^[A-HJ-NP-Z2-9]{6}$').hasMatch(id), isTrue);
  });

  group('codes from other builds still read', () {
    String payload() {
      final code = encodeSnapshot(sample());
      var b64 = code.substring(sharePrefix.length);
      b64 = b64.padRight((b64.length + 3) ~/ 4 * 4, '=');
      final raw = ZLibCodec(raw: true).decode(base64Url.decode(b64));
      return utf8.decode(raw);
    }

    test('earlier app builds (dart:io raw deflate)', () {
      final packed = ZLibCodec(raw: true, level: 9).encode(utf8.encode(payload()));
      final code = sharePrefix + base64Url.encode(packed).replaceAll('=', '');
      expect(decodeSnapshot(code).rev, 7);
    });

    test('Excel workbook (stored deflate block)', () {
      final data = utf8.encode(payload());
      final n = data.length;
      final stored = [1, n & 255, n >> 8, (~n) & 255, ((~n) >> 8) & 255, ...data];
      final code = sharePrefix + base64Url.encode(stored).replaceAll('=', '');
      final r = decodeSnapshot(code);
      expect(r.session, 'ABC234');
      expect(r.settings.title, startsWith('ALL-HAZARDS'));
    });
  });

  group('join links', () {
    test('QR text is the bare code without a link, a link with one', () {
      final code = encodeSnapshot(sample());
      expect(joinQrText(code, ''), code);
      expect(joinQrText(code, '  '), code);
      expect(joinQrText(code, 'https://example.org/scenario-clock/'),
          'https://example.org/scenario-clock/#$code');
      // an old fragment on the address is replaced
      expect(joinQrText(code, 'https://example.org/clock/?time=/t#/'), 'https://example.org/clock/?time=/t#$code');
    });

    test('scanned links and bare codes both decode', () {
      final code = encodeSnapshot(sample());
      expect(findShareCode(code), code);
      expect(findShareCode('https://example.org/clock/index.html?v=3&time=x#$code'), code);
      expect(findShareCode('https://example.org/'), isNull);
      expect(decodeSnapshot('https://example.org/scenario-clock/#$code').rev, 7);
      expect(decodeSnapshot('  $code\n').session, 'ABC234');
    });
  });
}
