import 'package:flutter/material.dart';

import '../core/clock_models.dart';
import '../core/format.dart';
import '../services/launch_link.dart';
import '../state/clock_controller.dart';
import 'fullscreen.dart';
import 'settings_screen.dart';
import 'sheets.dart';
import 'share_widgets.dart';
import 'theme.dart';
import 'widgets.dart';

class DisplayScreen extends StatefulWidget {
  DisplayScreen({super.key, required this.controller});

  final ClockController controller;

  @override
  State<DisplayScreen> createState() => _DisplayScreenState();
}

class _DisplayScreenState extends State<DisplayScreen> with WidgetsBindingObserver {
  bool _presenting = false;
  final _scaffoldKey = GlobalKey<ScaffoldState>();

  ClockController get c => widget.controller;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // Web version opened from a join link (e.g. scanned with the phone's own
    // camera app): follow that lead straight away.
    final code = takeLaunchJoinCode();
    if (code != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) applyJoinCode(context, c, code);
      });
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) setState(() {});
  }

  void _setPresenting(bool on) {
    setState(() => _presenting = on);
    setFullscreen(on);
  }

  /// Followers cannot change the clock; explain instead of opening controls.
  void _followerNote() {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Text('Following the lead clock. Changes come from the lead: rescan their QR code (JOIN) after a change. '
            'The stopwatch is yours to use.'),
      ));
  }

  Future<void> _sync() async {
    final messenger = ScaffoldMessenger.of(context);
    messenger.showSnackBar(SnackBar(content: Text('Contacting the ${ClockController.syncSourceName} for the time…')));
    final ok = await c.syncUsno();
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Text(c.syncMessage ?? ''),
        backgroundColor: ok ? Palette.panelHeader : Palette.red,
        duration: Duration(seconds: 6),
      ));
  }

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.of(context).size.width;
    return Scaffold(
      key: _scaffoldKey,
      endDrawer: ShareDrawer(controller: c, width: width > 700 ? 420 : width * 0.88),
      endDrawerEnableOpenDragGesture: true,
      drawerEdgeDragWidth: 32,
      body: SafeArea(
        child: ListenableBuilder(
          listenable: c,
          builder: (context, _) => _buildBody(context),
        ),
      ),
    );
  }

  Widget _buildBody(BuildContext context) {
    final now = c.nowUs;
    final flashOn = (DateTime.now().millisecondsSinceEpoch ~/ 500).isEven;
    final scn = c.scenarioNow;
    final recent = c.recentEvent();

    return LayoutBuilder(builder: (context, box) {
      final landscape = box.maxWidth > box.maxHeight;
      final pad = (box.maxWidth * 0.015).clamp(8.0, 24.0);
      return Padding(
        padding: EdgeInsets.all(pad),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (c.settings.banner.trim().isNotEmpty) _banner(c.settings.banner),
            SizedBox(height: pad * 0.6),
            _header(landscape),
            SizedBox(height: pad * 0.6),
            if (recent != null) ...[
              _eventAlert(recent, flashOn),
              SizedBox(height: pad * 0.5),
            ],
            // The JOIN tab rides alongside the scenario clock so the timer
            // panels below keep the full width.
            Expanded(
              flex: landscape ? 11 : 9,
              child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Expanded(child: _scenarioPanel(scn)),
                if (c.showShareQr) ...[
                  SizedBox(width: pad * 0.5),
                  Center(
                    child: ShareTab(
                      controller: c,
                      faint: _presenting,
                      onTap: () => _scaffoldKey.currentState?.openEndDrawer(),
                    ),
                  ),
                ],
              ]),
            ),
            SizedBox(height: pad),
            Expanded(flex: landscape ? 7 : 10, child: _panels(now, flashOn, landscape, pad)),
            if (!_presenting) ...[SizedBox(height: pad * 0.6), _dock()],
            if (_presenting)
              Align(
                alignment: Alignment.centerRight,
                child: IconButton(
                  tooltip: 'Exit presentation mode',
                  icon: Icon(Icons.fullscreen_exit, color: Palette.muted.withValues(alpha: 0.35)),
                  onPressed: () => _setPresenting(false),
                ),
              ),
          ],
        ),
      );
    });
  }

  // ------------------------------------------------------------------ header

  Widget _banner(String text) => Container(
        color: Palette.amber,
        padding: EdgeInsets.symmetric(vertical: 4, horizontal: 8),
        child: Text(
          text,
          textAlign: TextAlign.center,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(color: Palette.onAccent, fontWeight: FontWeight.w800, letterSpacing: 2),
        ),
      );

  Widget _header(bool landscape) {
    final s = c.settings;
    final title = Text(
      s.title,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(color: Palette.white, fontWeight: FontWeight.w800, fontSize: landscape ? 26 : 20),
    );
    final sub = Text(
      [s.incident, s.opPeriod].where((x) => x.trim().isNotEmpty).join('     |     ').toUpperCase(),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(color: Palette.muted, fontSize: 15),
    );
    final local = c.localNow;
    final clock = Text(
      'LOCAL TIME   ${hms(local)}  ${tzAbbrev(local.timeZoneName)}',
      style: TextStyle(color: Palette.light, fontWeight: FontWeight.w700, fontSize: 16, fontFeatures: tabular),
    );
    final sync = _syncLabel();

    final right = Column(
      crossAxisAlignment: landscape ? CrossAxisAlignment.end : CrossAxisAlignment.start,
      children: [clock, SizedBox(height: 2), sync, SizedBox(height: 2), _roleLabel()],
    );
    final left = Column(crossAxisAlignment: CrossAxisAlignment.start, children: [title, SizedBox(height: 2), sub]);

    return Container(
      padding: EdgeInsets.only(bottom: 6),
      decoration: BoxDecoration(border: Border(bottom: BorderSide(color: Palette.amber, width: 2))),
      child: landscape
          ? Row(crossAxisAlignment: CrossAxisAlignment.end, children: [Expanded(child: left), SizedBox(width: 16), right])
          : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [left, SizedBox(height: 6), right]),
    );
  }

  Widget _syncLabel() {
    String text;
    Color color;
    if (!ClockController.timeSyncEnabled) {
      return Text('DEVICE CLOCK',
          style: TextStyle(color: Palette.muted, fontWeight: FontWeight.w700, fontSize: 11, letterSpacing: 0.6));
    }
    switch (c.syncStatus) {
      case SyncStatus.synced:
        final at = DateTime.fromMicrosecondsSinceEpoch(c.syncedAtUs ?? c.nowUs);
        text = 'SYNCED TO ${ClockController.syncSourceShort} ${hhmm(at)}   ±${((c.syncAccuracyUs ?? 0) / 1e6).toStringAsFixed(3)} s';
        color = Palette.syncGreen;
      case SyncStatus.syncing:
        text = 'SYNCING WITH ${ClockController.syncSourceShort}…';
        color = Palette.warn;
      case SyncStatus.failed:
        text = '${ClockController.syncSourceShort} UNREACHABLE  ·  DEVICE CLOCK';
        color = Palette.muted;
      case SyncStatus.notSynced:
        text = 'DEVICE CLOCK  ·  NOT SYNCED TO ${ClockController.syncSourceShort}';
        color = Palette.muted;
    }
    return Text(text, style: TextStyle(color: color, fontWeight: FontWeight.w700, fontSize: 11, letterSpacing: 0.6));
  }

  Widget _roleLabel() {
    final String text;
    final Color color;
    if (c.isFollower) {
      final at = c.followedAtUs == null ? '' : '  ·  SCANNED ${hhmm(DateTime.fromMicrosecondsSinceEpoch(c.followedAtUs!))}';
      text = 'FOLLOWING LEAD  ·  v${c.rev}$at';
      color = Palette.amber;
    } else {
      text = 'LEAD CLOCK  ·  v${c.rev}';
      color = Palette.muted;
    }
    return Text(text, style: TextStyle(color: color, fontWeight: FontWeight.w700, fontSize: 11, letterSpacing: 0.6));
  }

  Widget _eventAlert(ScenarioEvent e, bool flashOn) => Container(
        color: flashOn ? Palette.amber : Palette.panelHeader,
        padding: EdgeInsets.symmetric(vertical: 6, horizontal: 10),
        child: Text(
          'SCENARIO ${hhmm(e.at)}  ·  ${e.label}',
          textAlign: TextAlign.center,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            color: flashOn ? Palette.onAccent : Palette.amber,
            fontWeight: FontWeight.w800,
            fontSize: 18,
            letterSpacing: 1.2,
          ),
        ),
      );

  // --------------------------------------------------------- scenario clock

  Widget _scenarioPanel(DateTime scn) {
    final running = c.scenario.running;
    final speed = c.scenario.speed;
    final next = c.nextEvent;
    final day = scenarioDay(scn, c.settings.scenarioStart);
    return Material(
      color: Palette.clockPanel,
      child: InkWell(
        onTap: () => c.isFollower ? _followerNote() : showScenarioSheet(context, c, onSync: _sync),
        child: Padding(
          padding: EdgeInsets.fromLTRB(12, 10, 12, 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(children: [
                Flexible(
                  child: Text('SCENARIO TIME',
                      maxLines: 1,
                      overflow: TextOverflow.fade,
                      softWrap: false,
                      style: TextStyle(
                          color: Palette.muted, fontWeight: FontWeight.w800, fontSize: 15, letterSpacing: 1.2)),
                ),
                SizedBox(width: 8),
                // Badges shrink to fit narrow (portrait) screens instead of overflowing.
                Flexible(
                  flex: 2,
                  child: Align(
                    alignment: Alignment.centerRight,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Row(mainAxisSize: MainAxisSize.min, children: [
                        speed == 1
                            ? StatusPill(text: 'REAL TIME  1×', fill: Palette.idle, ink: Palette.white)
                            : StatusPill(
                                text: 'TIME COMPRESSION  ${speedLabel(speed)}', fill: Palette.warn, ink: Palette.ink),
                        SizedBox(width: 8),
                        running
                            ? StatusPill(text: '●  RUNNING', fill: Palette.green, ink: Palette.pure)
                            : StatusPill(text: 'II  PAUSED', fill: Palette.warn, ink: Palette.ink),
                      ]),
                    ),
                  ),
                ),
              ]),
              Expanded(
                child: FitText(
                  hms(scn),
                  style: TextStyle(color: Palette.white, fontWeight: FontWeight.w900, fontSize: 400, height: 1.0),
                ),
              ),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  '${longDate(scn)}     ·     SCENARIO DAY $day',
                  style: TextStyle(color: Palette.amber, fontWeight: FontWeight.w800, fontSize: 22, letterSpacing: 1),
                ),
              ),
              if (next != null) ...[
                SizedBox(height: 4),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    'NEXT  ${hhmm(next.at)}  ${next.label}',
                    style: TextStyle(color: Palette.light, fontWeight: FontWeight.w600, fontSize: 15, letterSpacing: 1),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  // ----------------------------------------------------------------- panels

  Widget _panels(int now, bool flashOn, bool landscape, double gap) {
    final items = <Widget>[
      _stopwatchPanel(now),
      for (final t in c.timers) _timerPanel(t, now, flashOn),
    ];
    final perRow = landscape ? (items.length <= 4 ? items.length : (items.length / 2).ceil()) : 2;
    final rows = <Widget>[];
    for (var i = 0; i < items.length; i += perRow) {
      final slice = items.sublist(i, (i + perRow).clamp(0, items.length));
      while (slice.length < perRow) {
        slice.add(SizedBox.shrink());
      }
      rows.add(Expanded(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (var j = 0; j < slice.length; j++) ...[
              if (j > 0) SizedBox(width: gap),
              Expanded(child: slice[j]),
            ]
          ],
        ),
      ));
    }
    return Column(children: [
      for (var i = 0; i < rows.length; i++) ...[if (i > 0) SizedBox(height: gap), rows[i]],
    ]);
  }

  Widget _stopwatchPanel(int now) {
    final sw = c.stopwatch;
    final StatusPill pill;
    final Color color;
    switch (sw.state) {
      case RunState.running:
        pill = StatusPill(text: '●  RUNNING', fill: Palette.green, ink: Palette.pure);
        color = Palette.white;
      case RunState.paused:
        pill = StatusPill(text: 'STOPPED', fill: Palette.warn, ink: Palette.ink);
        color = Palette.white;
      case RunState.ready:
        pill = StatusPill(text: 'READY', fill: Palette.idle, ink: Palette.white);
        color = Palette.muted;
    }
    return ClockPanel(
      title: 'STOPWATCH',
      time: elapsedHms(sw.elapsedUs(now)),
      timeColor: color,
      pill: pill,
      onTap: () => showStopwatchSheet(context, c),
    );
  }

  Widget _timerPanel(CountdownModel t, int now, bool flashOn) {
    final remaining = t.remaining(now);
    final warnUs = c.settings.warnUs;
    StatusPill pill;
    Color color;
    if (t.isExpired(now)) {
      final flash = c.settings.flashExpired && t.state == RunState.running && flashOn;
      pill = StatusPill(
        text: 'TIME EXPIRED',
        fill: flash ? Palette.pure : Palette.red,
        ink: flash ? Palette.red : Palette.pure,
      );
      color = Palette.red;
    } else if (t.isWarning(now, warnUs)) {
      final mins = c.settings.warnMinutes;
      pill = StatusPill(
        text: 'FINAL ${mins == mins.roundToDouble() ? mins.toInt() : mins} MIN',
        fill: Palette.warn,
        ink: Palette.ink,
      );
      color = Palette.warn;
    } else {
      switch (t.state) {
        case RunState.running:
          pill = StatusPill(text: '●  RUNNING', fill: Palette.green, ink: Palette.pure);
          color = Palette.white;
        case RunState.paused:
          pill = StatusPill(text: 'II  PAUSED', fill: Palette.warn, ink: Palette.ink);
          color = Palette.white;
        case RunState.ready:
          pill = StatusPill(text: 'READY', fill: Palette.idle, ink: Palette.white);
          color = Palette.muted;
      }
    }
    return ClockPanel(
      title: t.label,
      time: countdown(remaining),
      timeColor: color,
      pill: pill,
      onTap: () => c.isFollower ? _followerNote() : showTimerSheet(context, c, t),
    );
  }

  // ------------------------------------------------------------------- dock

  Widget _dock() {
    final running = c.scenario.running;
    Widget btn(String label, IconData icon, VoidCallback onTap, {bool primary = false}) => Padding(
          padding: EdgeInsets.only(right: 8),
          child: primary
              ? FilledButton.icon(onPressed: onTap, icon: Icon(icon), label: Text(label))
              : FilledButton.tonalIcon(onPressed: onTap, icon: Icon(icon), label: Text(label)),
        );
    final settingsBtn = btn('SETUP', Icons.tune, () {
      Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => SettingsScreen(controller: c)));
    });
    if (c.isFollower) {
      return SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(children: [
          btn('RESCAN LEAD', Icons.qr_code_scanner, () => joinFlow(context, c), primary: true),
          if (ClockController.timeSyncEnabled) btn('SYNC ${ClockController.syncSourceShort}', Icons.satellite_alt, _sync),
          settingsBtn,
          btn('PRESENT', Icons.fullscreen, () => _setPresenting(true)),
          btn('STOP FOLLOWING', Icons.link_off, _confirmStopFollowing),
        ]),
      );
    }
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(children: [
        btn(running ? 'PAUSE' : 'START', running ? Icons.pause : Icons.play_arrow, c.scenarioToggle, primary: true),
        btn('-15', Icons.fast_rewind, () => c.scenarioJump(Duration(minutes: -15))),
        btn('+15', Icons.fast_forward, () => c.scenarioJump(Duration(minutes: 15))),
        btn('+60', Icons.skip_next, () => c.scenarioJump(Duration(minutes: 60))),
        btn('NOW', Icons.update, () => scenarioStartNow(context, c)),
        btn('SET TIME', Icons.schedule, () => pickScenarioTime(context, c)),
        btn('SPEED', Icons.speed, () => pickSpeed(context, c)),
        if (ClockController.timeSyncEnabled) btn('SYNC ${ClockController.syncSourceShort}', Icons.satellite_alt, _sync),
        settingsBtn,
        btn('JOIN', Icons.qr_code_scanner, () => joinFlow(context, c)),
        btn('PRESENT', Icons.fullscreen, () => _setPresenting(true)),
      ]),
    );
  }

  Future<void> _confirmStopFollowing() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Stop following the lead?'),
        content: Text(
            'This device keeps the current clock but runs it on its own. Changes by the lead will no longer apply, '
            'and this device gets its own QR code.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text('CANCEL')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text('STOP FOLLOWING')),
        ],
      ),
    );
    if (ok == true) c.stopFollowing();
  }
}
