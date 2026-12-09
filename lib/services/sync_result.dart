import '../core/ntp.dart';

/// Outcome of a time sync, on phones (USNO over NTP) or on the web (the
/// hosting server's clock over HTTP).
class SyncResult {
  const SyncResult({
    required this.server,
    required this.sample,
    required this.samples,
    required this.source,
  });

  /// Host that answered.
  final String server;
  final NtpSample sample;
  final int samples;

  /// Short label for the display: "USNO" or "SERVER".
  final String source;

  bool get isUsno => source == 'USNO';
}
