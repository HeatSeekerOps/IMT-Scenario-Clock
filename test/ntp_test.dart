import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:imt_scenario_clock/core/ntp.dart';

const ms = 1000;

Uint8List reply({required int t2, required int t3, int mode = 4, int stratum = 1, int leap = 0}) {
  final b = Uint8List(48);
  b[0] = (leap << 6) | (4 << 3) | mode;
  b[1] = stratum;
  writeNtpTimestamp(b, 32, t2);
  writeNtpTimestamp(b, 40, t3);
  return b;
}

void main() {
  test('request is a 48-byte version 4 client packet', () {
    final p = buildNtpRequest();
    expect(p.length, 48);
    expect(p[0] & 0x07, 3);
    expect((p[0] >> 3) & 0x07, 4);
  });

  test('timestamp round trip keeps microseconds', () {
    final b = Uint8List(48);
    const us = 1796654400123456; // late 2026
    writeNtpTimestamp(b, 40, us);
    expect((ntpTimestampToUnixUs(b, 40) - us).abs(), lessThanOrEqualTo(1));
  });

  test('device clock 2 s slow, 40 ms symmetric round trip', () {
    const t1 = 1796654400000000; // device send
    const trueSend = t1 + 2000 * ms;
    const t2 = trueSend + 20 * ms; // server receive
    const t3 = t2 + 1 * ms; // server transmit
    const t4 = t1 + 41 * ms; // device receive
    final s = parseNtpResponse(reply(t2: t2, t3: t3), t1, t4)!;
    expect((s.offsetUs - 2000 * ms).abs(), lessThanOrEqualTo(1));
    expect((s.rttUs - 40 * ms).abs(), lessThanOrEqualTo(1));
    expect(s.accuracyUs, closeTo(20 * ms, 1));
    expect(s.stratum, 1);
  });

  test('device clock fast gives a negative offset', () {
    const t1 = 1796654400000000;
    const t2 = t1 - 500 * ms + 10 * ms;
    const t3 = t2;
    const t4 = t1 + 20 * ms;
    final s = parseNtpResponse(reply(t2: t2, t3: t3), t1, t4)!;
    expect((s.offsetUs + 500 * ms).abs(), lessThanOrEqualTo(1));
  });

  test('rejects invalid replies', () {
    const t = 1796654400000000;
    expect(parseNtpResponse(Uint8List(20), t, t), isNull, reason: 'short');
    expect(parseNtpResponse(reply(t2: t, t3: t, mode: 3), t, t), isNull, reason: 'not server mode');
    expect(parseNtpResponse(reply(t2: t, t3: t, stratum: 0), t, t), isNull, reason: 'kiss of death');
    expect(parseNtpResponse(reply(t2: t, t3: t, leap: 3), t, t), isNull, reason: 'unsynchronised');
  });

  test('USNO servers listed, Washington first', () {
    expect(usnoServers.first, 'tick.usno.navy.mil');
    expect(usnoServers, contains('tock.usnogps.navy.mil'));
  });
}
