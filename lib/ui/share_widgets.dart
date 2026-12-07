import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../core/format.dart';
import '../core/share_codec.dart';
import '../state/clock_controller.dart';
import 'theme.dart';

String _revLine(ClockController c) =>
    'v${c.rev}  ·  ${hhmm(DateTime.fromMicrosecondsSinceEpoch(c.revIssuedUs))}';

/// The join code, always on the display. Tap to enlarge.
class ShareQrPanel extends StatelessWidget {
  const ShareQrPanel({super.key, required this.controller});

  final ClockController controller;

  @override
  Widget build(BuildContext context) {
    final c = controller;
    return Material(
      color: Palette.panel,
      child: InkWell(
        onTap: () => showBigQr(context, c),
        child: Padding(
          padding: const EdgeInsets.all(8),
          child: Column(
            children: [
              Text(
                c.isFollower ? 'LEAD CLOCK  ·  SCAN TO JOIN' : 'SCAN TO JOIN',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                    color: Palette.white, fontWeight: FontWeight.w800, fontSize: 13, letterSpacing: 1.1),
              ),
              const SizedBox(height: 6),
              Expanded(child: Center(child: _QrBox(data: c.shareCode))),
              const SizedBox(height: 6),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(_revLine(c),
                    style: const TextStyle(
                        color: Palette.amber, fontWeight: FontWeight.w800, fontSize: 14, fontFeatures: tabular)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _QrBox extends StatelessWidget {
  const _QrBox({required this.data});

  final String data;

  @override
  Widget build(BuildContext context) {
    return AspectRatio(
      aspectRatio: 1,
      child: Container(
        color: Colors.white,
        padding: const EdgeInsets.all(6),
        child: QrImageView(
          data: data,
          version: QrVersions.auto,
          // Larger codes use lower error correction so modules stay big
          // enough to scan off a projector.
          errorCorrectionLevel: data.length < 700 ? QrErrorCorrectLevel.M : QrErrorCorrectLevel.L,
          backgroundColor: Colors.white,
          padding: EdgeInsets.zero,
          gapless: true,
        ),
      ),
    );
  }
}

void showBigQr(BuildContext context, ClockController c) {
  showDialog<void>(
    context: context,
    builder: (ctx) => Dialog(
      backgroundColor: Palette.panel,
      insetPadding: const EdgeInsets.all(16),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const Text('SCAN TO JOIN THIS CLOCK',
              style: TextStyle(fontWeight: FontWeight.w800, fontSize: 18, letterSpacing: 1.2)),
          const SizedBox(height: 4),
          const Text('In IMT Scenario Clock on the other device, tap JOIN.',
              textAlign: TextAlign.center, style: TextStyle(color: Palette.muted)),
          const SizedBox(height: 12),
          ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: MediaQuery.of(ctx).size.shortestSide * 0.8,
              maxHeight: MediaQuery.of(ctx).size.shortestSide * 0.8,
            ),
            child: _QrBox(data: c.shareCode),
          ),
          const SizedBox(height: 12),
          Text(_revLine(c), style: const TextStyle(color: Palette.amber, fontWeight: FontWeight.w800, fontSize: 16)),
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('CLOSE')),
        ]),
      ),
    ),
  );
}

/// Full-screen camera that returns the first IMT Scenario Clock code it sees.
class ScanScreen extends StatefulWidget {
  const ScanScreen({super.key});

  @override
  State<ScanScreen> createState() => _ScanScreenState();
}

class _ScanScreenState extends State<ScanScreen> {
  final _controller = MobileScannerController(formats: const [BarcodeFormat.qrCode]);
  bool _done = false;
  String? _hint;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _onDetect(BarcodeCapture capture) {
    if (_done) return;
    for (final b in capture.barcodes) {
      final v = b.rawValue;
      if (v == null) continue;
      if (v.startsWith(sharePrefix)) {
        _done = true;
        Navigator.of(context).pop(v);
        return;
      }
      setState(() => _hint = 'That QR code is not an IMT Scenario Clock code.');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text("SCAN THE LEAD'S CLOCK")),
      body: Stack(children: [
        MobileScanner(
          controller: _controller,
          onDetect: _onDetect,
          errorBuilder: (context, error) => Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Text(
                'Camera unavailable (${error.errorCode.name}).\n'
                'Allow camera access for IMT Scenario Clock in your phone settings.',
                textAlign: TextAlign.center,
              ),
            ),
          ),
        ),
        Align(
          alignment: Alignment.bottomCenter,
          child: Container(
            width: double.infinity,
            color: Palette.bg.withValues(alpha: 0.8),
            padding: const EdgeInsets.all(16),
            child: Text(
              _hint ?? 'Point the camera at the QR code on the lead instructor\'s display.',
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 16),
            ),
          ),
        ),
      ]),
    );
  }
}

/// Scan, decide and apply. Shows the outcome as a snackbar.
Future<void> joinFlow(BuildContext context, ClockController c) async {
  final messenger = ScaffoldMessenger.of(context);
  void say(String m, {bool error = false}) => messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(
      content: Text(m),
      backgroundColor: error ? Palette.red : Palette.panelHeader,
      duration: const Duration(seconds: 5),
    ));

  final code = await Navigator.of(context).push<String>(
    MaterialPageRoute(builder: (_) => const ScanScreen()),
  );
  if (code == null || !context.mounted) return;

  final JoinCheck check;
  try {
    check = c.checkCode(code);
  } on FormatException catch (e) {
    say('Could not read that code: ${e.message}', error: true);
    return;
  }
  final snap = check.snapshot;

  Future<bool> ask(String title, String body) async =>
      await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(title),
          content: Text(body),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('CANCEL')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('FOLLOW')),
          ],
        ),
      ) ??
      false;

  final title = snap.settings.title.isEmpty ? 'this clock' : snap.settings.title;
  switch (check.decision) {
    case JoinDecision.update:
      c.follow(snap);
      say('Updated to the lead\'s v${snap.rev}.');
    case JoinDecision.alreadyCurrent:
      say('Already up to date (v${snap.rev}).');
    case JoinDecision.older:
      say('That code is older (v${snap.rev}) than the one loaded (v${c.rev}). Nothing changed.', error: true);
    case JoinDecision.ownCode:
      say('That is this device\'s own clock.');
    case JoinDecision.confirmReplace:
      if (await ask('Follow $title?',
          'This device will show the lead\'s scenario clock, timers and events and sound the same alarms. '
          'Its own setup will be replaced. You can stop following at any time.')) {
        c.follow(snap);
        say('Following the lead (v${snap.rev}). Rescan their display after changes.');
      }
    case JoinDecision.confirmSwitchLead:
      if (await ask('Follow a different lead?',
          'This code is from a different lead clock ($title). Switch to it?')) {
        c.follow(snap);
        say('Now following $title (v${snap.rev}).');
      }
  }
}
