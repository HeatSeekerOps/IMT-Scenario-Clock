// SNTP (RFC 4330) packet handling. Pure Dart.

import 'dart:typed_data';

/// Seconds between the NTP epoch (1900-01-01) and the Unix epoch (1970-01-01).
const int ntpUnixEpochDelta = 2208988800;

/// US Naval Observatory public NTP servers, Washington DC first, then the
/// Alternate Master Clock in Colorado Springs.
const List<String> usnoServers = [
  'tick.usno.navy.mil',
  'tock.usno.navy.mil',
  'ntp2.usno.navy.mil',
  'tick.usnogps.navy.mil',
  'tock.usnogps.navy.mil',
];

class NtpSample {
  const NtpSample({required this.offsetUs, required this.rttUs, required this.stratum});

  /// Add to the device clock to get server time.
  final int offsetUs;

  /// Network round trip, excluding server processing time.
  final int rttUs;
  final int stratum;

  /// Worst-case error of [offsetUs].
  int get accuracyUs => rttUs ~/ 2;
}

/// 48-byte client request: LI 0, version 4, mode 3 (client).
Uint8List buildNtpRequest() {
  final p = Uint8List(48);
  p[0] = 0x23;
  return p;
}

/// NTP 64-bit timestamp at [offset] -> microseconds since the Unix epoch.
int ntpTimestampToUnixUs(Uint8List b, int offset) {
  final bd = ByteData.sublistView(b);
  final secs = bd.getUint32(offset);
  final frac = bd.getUint32(offset + 4);
  final fracUs = (frac * 1000000) >> 32;
  return (secs - ntpUnixEpochDelta) * 1000000 + fracUs;
}

/// Writes microseconds since the Unix epoch as an NTP timestamp (for tests).
void writeNtpTimestamp(Uint8List b, int offset, int unixUs) {
  final bd = ByteData.sublistView(b);
  final secs = unixUs ~/ 1000000 + ntpUnixEpochDelta;
  final fracUs = unixUs % 1000000;
  bd.setUint32(offset, secs);
  bd.setUint32(offset + 4, (fracUs << 32) ~/ 1000000);
}

/// Parses a server reply. [t1Us] = device time request sent, [t4Us] = device
/// time reply received. Returns null for anything that is not a valid,
/// synchronised server reply.
NtpSample? parseNtpResponse(Uint8List resp, int t1Us, int t4Us) {
  if (resp.length < 48) return null;
  final mode = resp[0] & 0x07;
  final leap = resp[0] >> 6;
  final stratum = resp[1];
  if (mode != 4) return null; // not a server reply
  if (leap == 3) return null; // server clock not synchronised
  if (stratum == 0 || stratum > 15) return null; // kiss-o'-death / invalid
  final t2 = ntpTimestampToUnixUs(resp, 32); // server receive
  final t3 = ntpTimestampToUnixUs(resp, 40); // server transmit
  if (t3 <= 0) return null;
  final offset = ((t2 - t1Us) + (t3 - t4Us)) ~/ 2;
  var rtt = (t4Us - t1Us) - (t3 - t2);
  if (rtt < 0) rtt = 0;
  return NtpSample(offsetUs: offset, rttUs: rtt, stratum: stratum);
}
