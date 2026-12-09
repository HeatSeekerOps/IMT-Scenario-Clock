// Lead -> follower sharing. The whole exercise state is packed into a short
// string that fits in a QR code. Because all clocks are calculated from stored
// instants, a follower that receives one snapshot keeps running in step with
// the lead on its own; it only needs a new snapshot after the lead changes
// something (pause, jump, timer start, new event...).
//
// Format: "IMTC1." + base64url( raw-deflate( UTF-8 JSON ) ), no padding.
// The QR may carry it bare or as a web link: https://site/clock/#IMTC1.xxx
// (a link lets any phone's own camera app open the web version and join).
// Times are milliseconds to keep it compact.

import 'dart:convert';
import 'dart:math';

import 'package:archive/archive.dart' show Deflate, Inflate;

import 'clock_models.dart';

const sharePrefix = 'IMTC1.';

/// Everything a follower needs. Device-local preferences (alarms on/off,
/// auto-sync, QR visibility) are deliberately not included.
class ShareSnapshot {
  ShareSnapshot({
    required this.session,
    required this.rev,
    required this.issuedUs,
    required this.settings,
    required this.scenario,
    required this.stopwatch,
    required this.timers,
    required this.events,
  });

  /// Identifies one lead's exercise; a follower only accepts newer revs of it
  /// without asking.
  final String session;

  /// Increments every time the lead changes shared state.
  final int rev;

  /// When the lead made this revision (corrected clock, µs).
  final int issuedUs;
  final ClockSettings settings;
  final ScenarioClock scenario;
  final StopwatchModel stopwatch;
  final List<CountdownModel> timers;
  final List<ScenarioEvent> events;
}

int _ms(int us) => (us / 1000).round();
int _us(Object? ms) => ((ms as num?) ?? 0).toInt() * 1000;

String encodeSnapshot(ShareSnapshot s) {
  final j = <String, dynamic>{
    's': s.session,
    'r': s.rev,
    'i': _ms(s.issuedUs),
    'g': {
      'b': s.settings.banner,
      't': s.settings.title,
      'n': s.settings.incident,
      'o': s.settings.opPeriod,
      's': _ms(s.settings.scenarioStart.microsecondsSinceEpoch),
      'w': s.settings.warnMinutes,
      'f': s.settings.flashExpired ? 1 : 0,
      if (s.settings.theme != null) 'th': s.settings.theme,
    },
    'c': [
      _ms(s.scenario.base.microsecondsSinceEpoch),
      s.scenario.running ? 1 : 0,
      _ms(s.scenario.baseRealUs),
      s.scenario.speed,
    ],
    'w': [s.stopwatch.running ? 1 : 0, _ms(s.stopwatch.startUs), _ms(s.stopwatch.accumulatedUs)],
    't': [
      for (final t in s.timers)
        [t.id, t.label, _ms(t.durationUs), t.state.index, _ms(t.endUs), _ms(t.remainingUs)],
    ],
    'e': [
      for (final e in s.events) [e.id, e.label, _ms(e.at.microsecondsSinceEpoch)],
    ],
  };
  final raw = utf8.encode(jsonEncode(j));
  // raw DEFLATE (pure Dart, so the same code runs on phones and in browsers)
  final packed = Deflate(raw, level: 9).getBytes();
  return sharePrefix + base64Url.encode(packed).replaceAll('=', '');
}

/// Finds a share code in scanned text: the bare code, or a join link that
/// carries it after '#'. Returns null if there is none.
String? findShareCode(String text) {
  final i = text.indexOf(sharePrefix);
  if (i < 0) return null;
  final rest = text.substring(i + sharePrefix.length);
  final m = RegExp(r'^[A-Za-z0-9_-]*').firstMatch(rest)!;
  return sharePrefix + m.group(0)!;
}

/// What goes in the QR: a join link when [linkBase] is set, else the bare code.
String joinQrText(String code, String linkBase) {
  final base = linkBase.trim().split('#').first;
  return base.isEmpty ? code : '$base#$code';
}

/// Throws [FormatException] if [code] is not a valid snapshot. Accepts a
/// join link as well as the bare code.
ShareSnapshot decodeSnapshot(String code) {
  final trimmed = findShareCode(code);
  if (trimmed == null) {
    throw const FormatException('Not an IMT Scenario Clock code');
  }
  try {
    var b64 = trimmed.substring(sharePrefix.length);
    b64 = b64.padRight((b64.length + 3) ~/ 4 * 4, '=');
    final raw = Inflate(base64Url.decode(b64)).getBytes();
    final j = jsonDecode(utf8.decode(raw)) as Map<String, dynamic>;
    final g = j['g'] as Map<String, dynamic>;
    final c = j['c'] as List;
    final w = j['w'] as List;
    final speed = (c[3] as num).toDouble();
    if (speed <= 0) throw const FormatException('bad speed');
    return ShareSnapshot(
      session: j['s'] as String,
      rev: (j['r'] as num).toInt(),
      issuedUs: _us(j['i']),
      settings: ClockSettings(
        banner: g['b'] as String? ?? '',
        title: g['t'] as String? ?? '',
        incident: g['n'] as String? ?? '',
        opPeriod: g['o'] as String? ?? '',
        scenarioStart: DateTime.fromMicrosecondsSinceEpoch(_us(g['s']), isUtc: true),
        speed: speed,
        warnMinutes: (g['w'] as num?)?.toDouble() ?? 5,
        flashExpired: (g['f'] as num?) != 0,
        theme: (g['th'] as List?)?.map((e) => e.toString()).toList(),
      ),
      scenario: ScenarioClock(
        base: DateTime.fromMicrosecondsSinceEpoch(_us(c[0]), isUtc: true),
        running: c[1] == 1,
        baseRealUs: _us(c[2]),
        speed: speed,
      ),
      stopwatch: StopwatchModel(running: w[0] == 1, startUs: _us(w[1]), accumulatedUs: _us(w[2])),
      timers: [
        for (final t in (j['t'] as List).cast<List>())
          CountdownModel(
            id: t[0] as String,
            label: t[1] as String,
            durationUs: _us(t[2]),
            state: RunState.values[(t[3] as num).toInt().clamp(0, RunState.values.length - 1)],
            endUs: _us(t[4]),
            remainingUs: _us(t[5]),
          ),
      ],
      events: [
        for (final e in (j['e'] as List).cast<List>())
          ScenarioEvent(
            id: e[0] as String,
            label: e[1] as String,
            at: DateTime.fromMicrosecondsSinceEpoch(_us(e[2]), isUtc: true),
          ),
      ],
    );
  } on FormatException {
    rethrow;
  } catch (e) {
    throw FormatException('Damaged or incompatible code: $e');
  }
}

/// What to do with a scanned snapshot.
enum JoinDecision {
  /// First join, or switching from this device's own clock: ask first.
  confirmReplace,

  /// Following a different lead: ask first.
  confirmSwitchLead,

  /// Newer revision of the clock being followed: apply straight away.
  update,

  /// Same revision already loaded.
  alreadyCurrent,

  /// Older revision than the one loaded (someone showed a stale code).
  older,

  /// This device is the lead that made the code.
  ownCode,
}

JoinDecision classifyJoin({
  required bool isFollower,
  required String currentSession,
  required int currentRev,
  required ShareSnapshot incoming,
}) {
  if (incoming.session == currentSession) {
    if (!isFollower) return JoinDecision.ownCode;
    if (incoming.rev > currentRev) return JoinDecision.update;
    if (incoming.rev == currentRev) return JoinDecision.alreadyCurrent;
    return JoinDecision.older;
  }
  return isFollower ? JoinDecision.confirmSwitchLead : JoinDecision.confirmReplace;
}

/// Short random session id (unambiguous characters).
String newSessionId([Random? rng]) {
  const chars = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
  final r = rng ?? Random.secure();
  return List.generate(6, (_) => chars[r.nextInt(chars.length)]).join();
}
