import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../core/format.dart';
import '../core/share_codec.dart';
import '../services/desktop_share.dart';
import '../state/clock_controller.dart';
import 'theme.dart';

String _revLine(ClockController c) =>
    'v${c.rev}  ·  ${hhmm(DateTime.fromMicrosecondsSinceEpoch(c.revIssuedUs))}';

/// Small tab on the right edge of the display that opens the join panel.
class ShareTab extends StatelessWidget {
  ShareTab({super.key, required this.controller, required this.onTap, this.faint = false});

  final ClockController controller;
  final VoidCallback onTap;

  /// Presentation mode: keep it visible but quiet.
  final bool faint;

  @override
  Widget build(BuildContext context) {
    return Opacity(
      opacity: faint ? 0.55 : 1,
      child: Material(
        color: Palette.panelHeader,
        elevation: 4,
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(10),
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: 6, vertical: 14),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Icon(Icons.qr_code_2, color: Palette.amber, size: 26),
              SizedBox(height: 8),
              RotatedBox(
                quarterTurns: 3,
                child: Text(
                  'JOIN  ·  v${controller.rev}',
                  style: TextStyle(
                      color: Palette.white, fontWeight: FontWeight.w800, fontSize: 13, letterSpacing: 1.4),
                ),
              ),
              SizedBox(height: 6),
              Icon(Icons.chevron_left, color: Palette.muted, size: 20),
            ]),
          ),
        ),
      ),
    );
  }
}

/// Panel that slides in from the right with the join QR code.
class ShareDrawer extends StatelessWidget {
  ShareDrawer({super.key, required this.controller, required this.width});

  final ClockController controller;
  final double width;

  @override
  Widget build(BuildContext context) {
    final c = controller;
    return Drawer(
      width: width,
      backgroundColor: Palette.panel,
      shape: RoundedRectangleBorder(),
      child: SafeArea(
        child: ListenableBuilder(
          listenable: c,
          builder: (context, _) => Padding(
            padding: EdgeInsets.fromLTRB(20, 16, 20, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(children: [
                  Expanded(
                    child: Text('SCAN TO JOIN',
                        style: TextStyle(fontWeight: FontWeight.w800, fontSize: 20, letterSpacing: 1.4)),
                  ),
                  IconButton(
                    tooltip: 'Close',
                    icon: Icon(Icons.chevron_right),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ]),
                Text(
                  c.isFollower
                      ? 'Relaying the lead clock. Other devices can scan this to follow the same lead.'
                      : 'Coaches: in IMT Scenario Clock tap JOIN and scan this code to follow this clock.',
                  style: TextStyle(color: Palette.muted),
                ),
                SizedBox(height: 16),
                Expanded(child: Center(child: _QrBox(data: c.shareQrText))),
                SizedBox(height: 12),
                Text(
                  _revLine(c),
                  textAlign: TextAlign.center,
                  style: TextStyle(
                      color: Palette.amber, fontWeight: FontWeight.w800, fontSize: 22, fontFeatures: tabular),
                ),
                SizedBox(height: 4),
                Text(
                  'The version goes up whenever the clock changes. Rescan if your screen shows an older one.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Palette.muted, fontSize: 12),
                ),
                SizedBox(height: 12),
                OutlinedButton.icon(
                  icon: Icon(Icons.fullscreen),
                  label: Text('ENLARGE'),
                  onPressed: () => showBigQr(context, c),
                ),
                SizedBox(height: 8),
                Builder(
                  builder: (btnContext) => TextButton.icon(
                    icon: Icon(Icons.table_chart_outlined),
                    label: Text('SEND EXCEL VERSION FOR THE CLASSROOM PC'),
                    onPressed: () async {
                      final box = btnContext.findRenderObject() as RenderBox?;
                      final origin = box == null ? null : box.localToGlobal(Offset.zero) & box.size;
                      final messenger = ScaffoldMessenger.of(context);
                      try {
                        await DesktopWorkbook.share(origin: origin);
                      } catch (e) {
                        messenger.showSnackBar(SnackBar(content: Text('Could not share the workbook: $e')));
                      }
                    },
                  ),
                ),
              ],
            ),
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
    // Larger codes use lower error correction so modules stay big enough to
    // scan off a projector.
    final ecl = data.length < 700 ? QrErrorCorrectLevel.M : QrErrorCorrectLevel.L;
    final check = QrValidator.validate(data: data, version: QrVersions.auto, errorCorrectionLevel: ecl);
    if (!check.isValid) {
      return AspectRatio(
        aspectRatio: 1,
        child: Container(
          color: Colors.white,
          padding: EdgeInsets.all(16),
          alignment: Alignment.center,
          child: Text(
            'Too much to fit in a QR code. Remove some scenario events or shorten their names.',
            textAlign: TextAlign.center,
            style: TextStyle(color: Colors.black, fontWeight: FontWeight.w700),
          ),
        ),
      );
    }
    final modules = check.qrCode?.moduleCount ?? 57;
    return AspectRatio(
      aspectRatio: 1,
      child: LayoutBuilder(builder: (context, box) {
        final side = box.biggest.shortestSide;
        // Scanners need a white quiet zone of 4 modules around the code; without
        // it the dark panel merges with the edge modules and phones can't find
        // the corner markers.
        final quiet = side * 4 / (modules + 8);
        return Container(
          color: Colors.white,
          padding: EdgeInsets.all(quiet),
          child: QrImageView(
            data: data,
            version: QrVersions.auto,
            errorCorrectionLevel: ecl,
            backgroundColor: Colors.white,
            padding: EdgeInsets.zero,
            gapless: true,
          ),
        );
      }),
    );
  }
}

void showBigQr(BuildContext context, ClockController c) {
  showDialog<void>(
    context: context,
    builder: (ctx) => Dialog(
      backgroundColor: Palette.panel,
      insetPadding: EdgeInsets.all(16),
      child: Padding(
        padding: EdgeInsets.all(16),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text('SCAN TO JOIN THIS CLOCK',
              style: TextStyle(fontWeight: FontWeight.w800, fontSize: 18, letterSpacing: 1.2)),
          SizedBox(height: 4),
          Text('In IMT Scenario Clock on the other device, tap JOIN.',
              textAlign: TextAlign.center, style: TextStyle(color: Palette.muted)),
          SizedBox(height: 12),
          ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: MediaQuery.of(ctx).size.shortestSide * 0.8,
              maxHeight: MediaQuery.of(ctx).size.shortestSide * 0.8,
            ),
            child: _QrBox(data: c.shareQrText),
          ),
          SizedBox(height: 12),
          Text(_revLine(c), style: TextStyle(color: Palette.amber, fontWeight: FontWeight.w800, fontSize: 16)),
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text('CLOSE')),
        ]),
      ),
    ),
  );
}

/// Full-screen camera that returns the first IMT Scenario Clock code it sees.
class ScanScreen extends StatefulWidget {
  ScanScreen({super.key});

  @override
  State<ScanScreen> createState() => _ScanScreenState();
}

class _ScanScreenState extends State<ScanScreen> {
  final _controller = MobileScannerController(formats: [BarcodeFormat.qrCode]);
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
      final code = findShareCode(v);
      if (code != null) {
        _done = true;
        Navigator.of(context).pop(code);
        return;
      }
      setState(() => _hint = 'That QR code is not an IMT Scenario Clock code.');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text("SCAN THE LEAD'S CLOCK")),
      body: Stack(children: [
        MobileScanner(
          controller: _controller,
          onDetect: _onDetect,
          errorBuilder: (context, error) => Center(
            child: Padding(
              padding: EdgeInsets.all(24),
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
            padding: EdgeInsets.all(16),
            child: Text(
              _hint ?? 'Point the camera at the QR code on the lead instructor\'s display.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 16),
            ),
          ),
        ),
      ]),
    );
  }
}

/// Scan, decide and apply. Shows the outcome as a snackbar.
Future<void> joinFlow(BuildContext context, ClockController c) async {
  final code = await Navigator.of(context).push<String>(
    MaterialPageRoute(builder: (_) => ScanScreen()),
  );
  if (code == null || !context.mounted) return;
  await applyJoinCode(context, c, code);
}

/// Decide and apply a code that was scanned or arrived in a join link.
Future<void> applyJoinCode(BuildContext context, ClockController c, String code) async {
  final messenger = ScaffoldMessenger.of(context);
  void say(String m, {bool error = false}) => messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(
      content: Text(m),
      backgroundColor: error ? Palette.red : Palette.panelHeader,
      duration: Duration(seconds: 5),
    ));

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
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text('CANCEL')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text('FOLLOW')),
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
