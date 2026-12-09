import 'dart:convert';

import 'package:http/http.dart' as http;

import '../core/ntp.dart';
import 'sync_result.dart';

/// Browsers cannot use NTP, so the web build checks its clock against the
/// server that hosts it: the WordPress plugin's REST endpoint (passed in the
/// page address as ?time=...) or time.php beside index.html. That server
/// normally keeps its own time with NTP (point it at the USNO servers for a
/// USNO-traceable clock).
class NtpService {
  const NtpService({this.timeout = const Duration(milliseconds: 2500)});

  final Duration timeout;

  static const sourceName = 'site server';

  Uri get _endpoint {
    final q = Uri.base.queryParameters['time'];
    return q != null && q.isNotEmpty ? Uri.base.resolve(q) : Uri.base.resolve('time.php');
  }

  Future<NtpSample?> _query(Uri url) async {
    try {
      final t1 = DateTime.now().microsecondsSinceEpoch;
      final r = await http.get(url.replace(queryParameters: {
        ...url.queryParameters,
        '_': '$t1', // defeat caches
      })).timeout(timeout);
      final t4 = DateTime.now().microsecondsSinceEpoch;
      if (r.statusCode != 200) return null;
      final j = jsonDecode(r.body);
      final ms = (j is Map ? j['ms'] : null);
      if (ms is! num) return null;
      final serverUs = (ms * 1000).round();
      final rtt = t4 - t1;
      final offset = serverUs - (t1 + t4) ~/ 2;
      return NtpSample(offsetUs: offset, rttUs: rtt, stratum: 2);
    } catch (_) {
      return null;
    }
  }

  Future<SyncResult?> syncUsno({int samplesPerServer = 4, int maxServers = 1}) async {
    final url = _endpoint;
    NtpSample? best;
    var got = 0;
    for (var i = 0; i < samplesPerServer; i++) {
      final s = await _query(url);
      if (s == null) {
        if (got == 0) break;
        continue;
      }
      got++;
      if (best == null || s.rttUs < best.rttUs) best = s;
    }
    if (best == null) return null;
    return SyncResult(server: url.host, sample: best, samples: got, source: 'SERVER');
  }
}
