import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/app_info.dart';
import '../core/format.dart';
import '../services/desktop_share.dart';
import '../state/clock_controller.dart';
import 'agenda_import_dialog.dart';
import 'sheets.dart';
import 'theme.dart';

class SettingsScreen extends StatefulWidget {
  SettingsScreen({super.key, required this.controller});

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
  late final _joinLink = TextEditingController(text: c.joinLinkSetting ?? '');

  static const _themeLabels = [
    'Background',
    'Panels',
    'Panel headers',
    'Accent (banner, date, highlights)',
    'Text',
    'Secondary text',
  ];
  late final _themeCtl = [
    for (final h in Palette.resolve(c.settings.theme)) TextEditingController(text: '#$h'),
  ];

  void _saveTheme() {
    final list = [
      for (var i = 0; i < 6; i++) Palette.normHex(_themeCtl[i].text) ?? Palette.defaultTheme[i],
    ];
    c.updateSettings((s) => s.theme = list);
  }

  void _resetTheme() {
    for (var i = 0; i < 6; i++) {
      _themeCtl[i].text = '#${Palette.defaultTheme[i]}';
    }
    c.updateSettings((s) => s.theme = null);
  }

  Widget _themeRow(int i) {
    final valid = Palette.normHex(_themeCtl[i].text) != null;
    final shown = Palette.resolve(c.settings.theme)[i];
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      child: Row(children: [
        Expanded(
          child: TextField(
            controller: _themeCtl[i],
            textCapitalization: TextCapitalization.characters,
            inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[#0-9a-fA-F]')), LengthLimitingTextInputFormatter(7)],
            decoration: InputDecoration(
              labelText: _themeLabels[i],
              errorText: valid ? null : 'Use 6 hex digits, e.g. #0A1628',
            ),
            onChanged: (_) {
              setState(() {});
              if (Palette.normHex(_themeCtl[i].text) != null) _saveTheme();
            },
          ),
        ),
        const SizedBox(width: 12),
        Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            color: Color(0xFF000000 | int.parse(shown, radix: 16)),
            borderRadius: BorderRadius.circular(6),
            border: Border.all(color: Palette.muted),
          ),
        ),
      ]),
    );
  }

  static String _num(double v) => v == v.roundToDouble() ? v.toInt().toString() : v.toString();

  @override
  void dispose() {
    for (final t in [_banner, _title, _incident, _opPeriod, _warn, _joinLink, ..._themeCtl]) {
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
        padding: EdgeInsets.fromLTRB(16, 24, 16, 8),
        child: Text(text,
            style: TextStyle(color: Palette.amber, fontWeight: FontWeight.w800, letterSpacing: 1.2)),
      );

  Widget _field(TextEditingController ctl, String label, {String? help, TextInputType? keyboard}) => Padding(
        padding: EdgeInsets.symmetric(horizontal: 16, vertical: 6),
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
      appBar: AppBar(title: Text('SETUP')),
      body: ListenableBuilder(
        listenable: c,
        builder: (context, _) {
          final s = c.settings;
          return ListView(
            padding: EdgeInsets.only(bottom: 40),
            children: [
              if (c.isFollower)
                Container(
                  margin: EdgeInsets.fromLTRB(16, 16, 16, 0),
                  padding: EdgeInsets.all(12),
                  color: Palette.panelHeader,
                  child: Text(
                    'This device is following the lead clock (v${c.rev}). Display text, timers and events '
                    'come from the lead; rescan their QR code after a change. The stopwatch, alarm and time '
                    'settings apply to this device only.',
                    style: TextStyle(color: Palette.light),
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

              _section('THEME (HEX COLOURS)'),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Text(
                  'Coaches who scan the join code get the same colours. Warning amber, running green and '
                  'expired red stay fixed.',
                  style: TextStyle(color: Palette.muted),
                ),
              ),
              for (var i = 0; i < 6; i++) _themeRow(i),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    icon: const Icon(Icons.restart_alt),
                    label: const Text('DEFAULT COLOURS'),
                    onPressed: _resetTheme,
                  ),
                ),
              ),

              _section('SCENARIO CLOCK'),
              ListTile(
                title: Text('Scenario start'),
                subtitle: Text('${shortDate(s.scenarioStart)}  ${hhmm(s.scenarioStart)}  ·  used by RESET'),
                trailing: Icon(Icons.edit_calendar),
                onTap: () async {
                  final t = await pickNaiveDateTime(context, s.scenarioStart, help: 'SCENARIO START DATE');
                  if (t != null) c.updateSettings((x) => x.scenarioStart = t);
                },
              ),
              ListTile(
                title: Text('Clock speed'),
                subtitle: Text(speedLabel(c.scenario.speed)),
                trailing: Icon(Icons.speed),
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
                    icon: Icon(Icons.delete_outline),
                    onPressed: c.timers.length > 1 ? () => c.timerRemove(t) : null,
                  ),
                ),
              if (c.canAddTimer)
                ListTile(
                  leading: Icon(Icons.add, color: Palette.amber),
                  title: Text('Add timer'),
                  onTap: () => editTimerDialog(context, c, null),
                ),
              _field(_warn, 'Warning threshold (minutes)',
                  help: 'Timer turns amber and sounds a warning with this much time left. 0 = off.',
                  keyboard: TextInputType.numberWithOptions(decimal: true)),
              SwitchListTile(
                title: Text('Flash when a timer expires'),
                value: s.flashExpired,
                onChanged: (v) => c.updateSettings((x) => x.flashExpired = v),
              ),

              _section('SCENARIO EVENTS'),
              Padding(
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
                    icon: Icon(Icons.delete_outline),
                    onPressed: () => c.eventRemove(e),
                  ),
                ),
              ListTile(
                leading: Icon(Icons.add_alarm, color: Palette.amber),
                title: Text('Add scenario event'),
                onTap: () => editEventDialog(context, c, null),
              ),
              ListTile(
                leading: Icon(Icons.content_paste_go, color: Palette.amber),
                title: Text('Paste agenda…'),
                subtitle: Text('Make events from a copied agenda or table, with a preview first'),
                onTap: () => showAgendaImport(context, c),
              ),
                  ]),
                ),
              ),

              _section(ClockController.timeSyncEnabled ? 'ALARMS AND TIME' : 'ALARMS'),
              SwitchListTile(
                title: Text('Alarms'),
                subtitle: Text(!c.alarmsSupported
                    ? 'In a web browser, warnings and expiries show on screen only while this page is open. '
                        'Install the phone app for alarms that sound with the screen locked.'
                    : c.exactAlarmsAllowed
                    ? 'Sound when timers warn/expire and at scenario events, even with the phone locked.'
                    : 'Exact alarms are blocked: allow "Alarms & reminders" for this app in Android settings.'),
                value: s.alarmsEnabled,
                onChanged: (v) => c.updateLocal(alarmsEnabled: v),
              ),
              if (ClockController.timeSyncEnabled) ...[
              SwitchListTile(
                title: Text('Sync with the ${ClockController.syncSourceName} at launch'),
                subtitle: Text(c.syncMessage ??
                    (kIsWeb ? 'Checks this device against the server hosting this page.' : 'Uses the USNO public NTP servers (UDP port 123).')),
                value: s.autoSync,
                onChanged: (v) => c.updateLocal(autoSync: v),
              ),
              Padding(
                padding: EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                child: OutlinedButton.icon(
                  icon: Icon(Icons.satellite_alt),
                  label: Text(c.syncStatus == SyncStatus.syncing ? 'SYNCING…' : 'SYNC NOW'),
                  onPressed: c.syncStatus == SyncStatus.syncing ? null : () => c.syncUsno(),
                ),
              ),
              ],

              _section('DESKTOP VERSION (EXCEL)'),
              Padding(
                padding: EdgeInsets.symmetric(horizontal: 16),
                child: Text(
                  'The same scenario clock as an Excel workbook for the classroom computer and projector, '
                  'with its own join QR code so this app can follow it. Windows Excel with macros enabled.',
                  style: TextStyle(color: Palette.muted),
                ),
              ),
              Builder(
                builder: (btnContext) => Padding(
                  padding: EdgeInsets.fromLTRB(16, 8, 16, 0),
                  child: FilledButton.tonalIcon(
                    icon: Icon(Icons.ios_share),
                    label: Text('SHARE EXCEL WORKBOOK'),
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
              Padding(
                padding: EdgeInsets.fromLTRB(16, 6, 16, 0),
                child: Text(
                  'Email, Teams, Drive, Files… On the computer: right-click the file > Properties > Unblock, '
                  'then open it and click Enable Content.',
                  style: TextStyle(color: Palette.muted, fontSize: 12),
                ),
              ),

              _section('SHARING'),
              SwitchListTile(
                title: Text('Show the JOIN tab on the display'),
                subtitle: Text('The tab on the right edge slides out the join QR code; swiping in from '
                    'the right edge also opens it. Coaches tap JOIN in their app and scan it to follow this clock.'),
                value: c.showShareQr,
                onChanged: (v) => c.updateLocal(showQr: v),
              ),
              Padding(
                padding: EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                child: TextField(
                  controller: _joinLink,
                  keyboardType: TextInputType.url,
                  autocorrect: false,
                  decoration: InputDecoration(
                    labelText: 'Join link (web version address)',
                    hintText: kIsWeb ? ClockController.webPageAddress : 'https://example.org/scenario-clock/',
                    helperMaxLines: 4,
                    helperText: kIsWeb
                        ? 'Leave blank to use this page. The QR code becomes a link, so any phone can join by '
                            'scanning it with its own camera app. Enter "none" for a code-only QR.'
                        : 'Optional. Enter where your web version is hosted and the QR code becomes a link, so '
                            'phones without the app can join by scanning it with their own camera app.',
                  ),
                  onChanged: (v) => c.updateLocal(joinLink: v),
                ),
              ),
              if (c.isFollower)
                Padding(
                  padding: EdgeInsets.symmetric(horizontal: 16),
                  child: OutlinedButton.icon(
                    icon: Icon(Icons.link_off),
                    label: Text('STOP FOLLOWING THE LEAD'),
                    onPressed: c.stopFollowing,
                  ),
                ),

              _section('ABOUT'),
              ListTile(
                leading: Icon(Icons.info_outline, color: Palette.amber),
                title: Text('About and licenses'),
                subtitle: Text('Version, license and open-source components'),
                onTap: () => showLicensePage(
                  context: context,
                  applicationName: 'IMT Scenario Clock',
                  applicationVersion: '1.0.0',
                  applicationLegalese: '© 2026 HeatSeekerOps\nLicensed under the Apache License 2.0.\n'
                      'Not affiliated with or endorsed by any government agency.\n'
                      'Support: $kSupportEmail',
                ),
              ),
              ListTile(
                leading: Icon(Icons.mail_outline, color: Palette.amber),
                title: Text('Contact support'),
                subtitle: Text(kSupportEmail),
                onTap: () => _emailSupport(context),
              ),

              if (!c.isFollower) _section('RESET'),
              if (!c.isFollower) Padding(
                padding: EdgeInsets.symmetric(horizontal: 16),
                child: OutlinedButton.icon(
                  icon: Icon(Icons.restart_alt, color: Palette.red),
                  label: Text('RESET SCENARIO CLOCK, STOPWATCH AND ALL TIMERS'),
                  onPressed: () async {
                    final ok = await showDialog<bool>(
                      context: context,
                      builder: (ctx) => AlertDialog(
                        title: Text('Reset everything?'),
                        content: Text('Settings, timer labels and events are kept.'),
                        actions: [
                          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text('CANCEL')),
                          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text('RESET')),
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

/// Opens an email to support; if no mail app opens, copies the address.
Future<void> _emailSupport(BuildContext context) async {
  final messenger = ScaffoldMessenger.of(context);
  final uri = Uri(scheme: 'mailto', path: kSupportEmail, query: 'subject=IMT%20Scenario%20Clock');
  var opened = false;
  try {
    opened = await launchUrl(uri);
  } catch (_) {}
  if (!opened) {
    await Clipboard.setData(const ClipboardData(text: kSupportEmail));
    messenger.showSnackBar(const SnackBar(content: Text('Copied $kSupportEmail')));
  }
}
