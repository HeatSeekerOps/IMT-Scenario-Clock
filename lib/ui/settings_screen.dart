import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/format.dart';
import '../services/desktop_share.dart';
import '../state/clock_controller.dart';
import 'sheets.dart';
import 'theme.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key, required this.controller});

  final ClockController controller;

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  ClockController get c => widget.controller;

  late final _banner = TextEditingController(text: c.settings.banner);
  late final _title = TextEditingController(text: c.settings.title);
  late final _incident = TextEditingController(text: c.settings.incident);
  late final _opPeriod = TextEditingController(text: c.settings.opPeriod);
  late final _warn = TextEditingController(text: _num(c.settings.warnMinutes));

  static String _num(double v) => v == v.roundToDouble() ? v.toInt().toString() : v.toString();

  @override
  void dispose() {
    for (final t in [_banner, _title, _incident, _opPeriod, _warn]) {
      t.dispose();
    }
    super.dispose();
  }

  void _saveText() {
    c.updateSettings((s) {
      s.banner = _banner.text;
      s.title = _title.text;
      s.incident = _incident.text;
      s.opPeriod = _opPeriod.text;
      final w = double.tryParse(_warn.text);
      if (w != null && w >= 0) s.warnMinutes = w;
    });
  }

  Widget _section(String text) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 24, 16, 8),
        child: Text(text,
            style: const TextStyle(color: Palette.amber, fontWeight: FontWeight.w800, letterSpacing: 1.2)),
      );

  Widget _field(TextEditingController ctl, String label, {String? help, TextInputType? keyboard}) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        child: TextField(
          controller: ctl,
          keyboardType: keyboard,
          inputFormatters:
              keyboard == null ? null : [FilteringTextInputFormatter.allow(RegExp(r'[0-9.]'))],
          decoration: InputDecoration(labelText: label, helperText: help),
          onChanged: (_) => _saveText(),
        ),
      );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('SETUP')),
      body: ListenableBuilder(
        listenable: c,
        builder: (context, _) {
          final s = c.settings;
          return ListView(
            padding: const EdgeInsets.only(bottom: 40),
            children: [
              if (c.isFollower)
                Container(
                  margin: const EdgeInsets.fromLTRB(16, 16, 16, 0),
                  padding: const EdgeInsets.all(12),
                  color: Palette.panelHeader,
                  child: Text(
                    'This device is following the lead clock (v${c.rev}). Display text, timers and events '
                    'come from the lead; rescan their QR code after a change. The stopwatch, alarm and time '
                    'settings apply to this device only.',
                    style: const TextStyle(color: Palette.light),
                  ),
                ),
              IgnorePointer(
                ignoring: c.isFollower,
                child: Opacity(
                  opacity: c.isFollower ? 0.45 : 1,
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              _section('DISPLAY TEXT'),
              _field(_banner, 'Banner', help: 'Amber strip across the top. Leave blank to hide.'),
              _field(_title, 'Course / exercise title'),
              _field(_incident, 'Incident name'),
              _field(_opPeriod, 'Operational period'),

              _section('SCENARIO CLOCK'),
              ListTile(
                title: const Text('Scenario start'),
                subtitle: Text('${shortDate(s.scenarioStart)}  ${hhmm(s.scenarioStart)}  ·  used by RESET'),
                trailing: const Icon(Icons.edit_calendar),
                onTap: () async {
                  final t = await pickNaiveDateTime(context, s.scenarioStart, help: 'SCENARIO START DATE');
                  if (t != null) c.updateSettings((x) => x.scenarioStart = t);
                },
              ),
              ListTile(
                title: const Text('Clock speed'),
                subtitle: Text(speedLabel(c.scenario.speed)),
                trailing: const Icon(Icons.speed),
                onTap: () => pickSpeed(context, c),
              ),

              _section('COUNTDOWN TIMERS'),
              for (final t in c.timers)
                ListTile(
                  title: Text(t.label),
                  subtitle: Text(countdown(t.durationUs)),
                  onTap: () => editTimerDialog(context, c, t),
                  trailing: IconButton(
                    tooltip: 'Remove timer',
                    icon: const Icon(Icons.delete_outline),
                    onPressed: c.timers.length > 1 ? () => c.timerRemove(t) : null,
                  ),
                ),
              if (c.canAddTimer)
                ListTile(
                  leading: const Icon(Icons.add, color: Palette.amber),
                  title: const Text('Add timer'),
                  onTap: () => editTimerDialog(context, c, null),
                ),
              _field(_warn, 'Warning threshold (minutes)',
                  help: 'Timer turns amber and sounds a warning with this much time left. 0 = off.',
                  keyboard: const TextInputType.numberWithOptions(decimal: true)),
              SwitchListTile(
                title: const Text('Flash when a timer expires'),
                value: s.flashExpired,
                onChanged: (v) => c.updateSettings((x) => x.flashExpired = v),
              ),

              _section('SCENARIO EVENTS'),
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 16),
                child: Text(
                  'Alarms that fire when the scenario clock reaches a set time (injects, op period changes, '
                  'briefings). They follow clock speed and pauses automatically.',
                  style: TextStyle(color: Palette.muted),
                ),
              ),
              for (final e in c.sortedEvents)
                ListTile(
                  title: Text(e.label),
                  subtitle: Text('${shortDate(e.at)}  ${hhmm(e.at)}'),
                  onTap: () => editEventDialog(context, c, e),
                  trailing: IconButton(
                    tooltip: 'Remove event',
                    icon: const Icon(Icons.delete_outline),
                    onPressed: () => c.eventRemove(e),
                  ),
                ),
              ListTile(
                leading: const Icon(Icons.add_alarm, color: Palette.amber),
                title: const Text('Add scenario event'),
                onTap: () => editEventDialog(context, c, null),
              ),
                  ]),
                ),
              ),

              _section('ALARMS AND TIME'),
              SwitchListTile(
                title: const Text('Alarms'),
                subtitle: Text(c.exactAlarmsAllowed
                    ? 'Sound when timers warn/expire and at scenario events, even with the phone locked.'
                    : 'Exact alarms are blocked: allow "Alarms & reminders" for this app in Android settings.'),
                value: s.alarmsEnabled,
                onChanged: (v) => c.updateLocal(alarmsEnabled: v),
              ),
              SwitchListTile(
                title: const Text('Sync with US Naval Observatory at launch'),
                subtitle: Text(c.syncMessage ?? 'Uses the USNO public NTP servers (UDP port 123).'),
                value: s.autoSync,
                onChanged: (v) => c.updateLocal(autoSync: v),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                child: OutlinedButton.icon(
                  icon: const Icon(Icons.satellite_alt),
                  label: Text(c.syncStatus == SyncStatus.syncing ? 'SYNCING…' : 'SYNC NOW'),
                  onPressed: c.syncStatus == SyncStatus.syncing ? null : () => c.syncUsno(),
                ),
              ),

              _section('DESKTOP VERSION (EXCEL)'),
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 16),
                child: Text(
                  'The same scenario clock as an Excel workbook for the classroom computer and projector, '
                  'with its own join QR code so this app can follow it. Windows Excel with macros enabled.',
                  style: TextStyle(color: Palette.muted),
                ),
              ),
              Builder(
                builder: (btnContext) => Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                  child: FilledButton.tonalIcon(
                    icon: const Icon(Icons.ios_share),
                    label: const Text('SHARE EXCEL WORKBOOK'),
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
              ),
              const Padding(
                padding: EdgeInsets.fromLTRB(16, 6, 16, 0),
                child: Text(
                  'Email, Teams, Drive, Files… On the computer: right-click the file > Properties > Unblock, '
                  'then open it and click Enable Content.',
                  style: TextStyle(color: Palette.muted, fontSize: 12),
                ),
              ),

              _section('SHARING'),
              SwitchListTile(
                title: const Text('Show the JOIN tab on the display'),
                subtitle: const Text('The tab on the right edge slides out the join QR code; swiping in from '
                    'the right edge also opens it. Coaches tap JOIN in their app and scan it to follow this clock.'),
                value: c.showShareQr,
                onChanged: (v) => c.updateLocal(showQr: v),
              ),
              if (c.isFollower)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: OutlinedButton.icon(
                    icon: const Icon(Icons.link_off),
                    label: const Text('STOP FOLLOWING THE LEAD'),
                    onPressed: c.stopFollowing,
                  ),
                ),

              _section('ABOUT'),
              ListTile(
                leading: const Icon(Icons.info_outline, color: Palette.amber),
                title: const Text('About and licenses'),
                subtitle: const Text('Version, license and open-source components'),
                onTap: () => showLicensePage(
                  context: context,
                  applicationName: 'IMT Scenario Clock',
                  applicationVersion: '1.0.0',
                  applicationLegalese: '© 2026 HeatSeekerOps\nLicensed under the Apache License 2.0.\n'
                      'Not affiliated with or endorsed by any government agency.',
                ),
              ),

              if (!c.isFollower) _section('RESET'),
              if (!c.isFollower) Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: OutlinedButton.icon(
                  icon: const Icon(Icons.restart_alt, color: Palette.red),
                  label: const Text('RESET SCENARIO CLOCK, STOPWATCH AND ALL TIMERS'),
                  onPressed: () async {
                    final ok = await showDialog<bool>(
                      context: context,
                      builder: (ctx) => AlertDialog(
                        title: const Text('Reset everything?'),
                        content: const Text('Settings, timer labels and events are kept.'),
                        actions: [
                          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('CANCEL')),
                          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('RESET')),
                        ],
                      ),
                    );
                    if (ok == true) c.resetAll();
                  },
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
