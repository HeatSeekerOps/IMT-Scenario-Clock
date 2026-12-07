import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import '../core/ntp.dart';

class SyncResult {
  const SyncResult({required this.server, required this.sample, required this.samples});
  final String server;
  final NtpSample sample;
  final int samples;
}

/// Queries the US Naval Observatory NTP servers over UDP port 123.
class NtpService {
  const NtpService({this.timeout = const Duration(milliseconds: 1500)});

  final Duration timeout;

  static int _deviceNowUs() => DateTime.now().microsecondsSinceEpoch;

  Future<NtpSample?> query(String host) async {
    RawDatagramSocket? socket;
    try {
      final addresses = await InternetAddress.lookup(host, type: InternetAddressType.IPv4)
          .timeout(timeout);
      if (addresses.isEmpty) return null;
      socket = await RawDatagramSocket.bind(InternetAddress.anyIPv4, 0);
      final completer = Completer<NtpSample?>();
      late int t1;
      final sub = socket.listen((event) {
        if (event != RawSocketEvent.read || completer.isCompleted) return;
        final dg = socket!.receive();
        if (dg == null) return;
        final t4 = _deviceNowUs();
        completer.complete(parseNtpResponse(Uint8List.fromList(dg.data), t1, t4));
      });
      t1 = _deviceNowUs();
      final sent = socket.send(buildNtpRequest(), addresses.first, 123);
      if (sent != 48) {
        await sub.cancel();
        return null;
      }
      final result = await completer.future.timeout(timeout, onTimeout: () => null);
      await sub.cancel();
      return result;
    } catch (_) {
      return null;
    } finally {
      socket?.close();
    }
  }

  /// Tries each USNO server in turn; takes up to [samplesPerServer] samples from
  /// the first one that answers and keeps the one with the shortest round trip.
  Future<SyncResult?> syncUsno({int samplesPerServer = 4, int maxServers = 5}) async {
    for (final host in usnoServers.take(maxServers)) {
      NtpSample? best;
      var got = 0;
      for (var i = 0; i < samplesPerServer; i++) {
        final s = await query(host);
        if (s == null) {
          if (got == 0) break; // no answer: move on to the next server
          continue;
        }
        got++;
        if (best == null || s.rttUs < best.rttUs) best = s;
        await Future<void>.delayed(const Duration(milliseconds: 150));
      }
      if (best != null) return SyncResult(server: host, sample: best, samples: got);
    }
    return null;
  }
}
