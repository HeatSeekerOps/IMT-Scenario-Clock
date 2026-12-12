import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/clock_models.dart';
import '../core/format.dart';
import '../state/clock_controller.dart';
import 'theme.dart';

const speedChoices = <double>[0.5, 1, 2, 3, 4, 6, 12, 24, 60];

Widget _sheetTitle(String text) => Padding(
      padding: EdgeInsets.fromLTRB(20, 16, 20, 8),
      child: Text(text,
          style: TextStyle(color: Palette.white, fontWeight: FontWeight.w800, fontSize: 18, letterSpacing: 1)),
    );

Widget _action(BuildContext context, IconData icon, String label, VoidCallback onTap) => ListTile(
      leading: Icon(icon, color: Palette.amber),
      title: Text(label, style: TextStyle(fontWeight: FontWeight.w600)),
      onTap: () {
        Navigator.of(context).pop();
        onTap();
      },
    );

Future<bool> _confirm(BuildContext context, String title, String body) async {
  final r = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: Text(body),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text('CANCEL')),
        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text('RESET')),
      ],
    ),
  );
  return r ?? false;
}

// ------------------------------------------------------------------ scenario

void showScenarioSheet(BuildContext context, ClockController c, {required VoidCallback onSync}) {
  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (ctx) => SafeArea(
      child: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          _sheetTitle('SCENARIO CLOCK'),
          _action(ctx, c.scenario.running ? Icons.pause : Icons.play_arrow,
              c.scenario.running ? 'Pause' : 'Start', c.scenarioToggle),
          _action(ctx, Icons.fast_rewind, 'Back 15 minutes', () => c.scenarioJump(Duration(minutes: -15))),
          _action(ctx, Icons.fast_forward, 'Forward 15 minutes', () => c.scenarioJump(Duration(minutes: 15))),
          _action(ctx, Icons.skip_next, 'Forward 60 minutes', () => c.scenarioJump(Duration(minutes: 60))),
          _action(ctx, Icons.update, 'Use current time and start now', () => scenarioStartNow(context, c)),
          _action(ctx, Icons.schedule, 'Set scenario date and time…', () => pickScenarioTime(context, c)),
          _action(ctx, Icons.speed, 'Clock speed (${speedLabel(c.scenario.speed)})…', () => pickSpeed(context, c)),
          if (ClockController.timeSyncEnabled)
            _action(ctx, Icons.satellite_alt, 'Sync with the ${ClockController.syncSourceName}', onSync),
          _action(ctx, Icons.restart_alt, 'Reset to start time (${hhmm(c.settings.scenarioStart)})', () async {
            if (!c.scenario.running ||
                await _confirm(context, 'Reset scenario clock?',
                    'The clock goes back to ${shortDate(c.settings.scenarioStart)} ${hhmm(c.settings.scenarioStart)} and pauses.')) {
              c.scenarioReset();
            }
          }),
          SizedBox(height: 8),
        ]),
      ),
    ),
  );
}

/// 24-hour pickers for a naive scenario date and time.
Future<DateTime?> pickNaiveDateTime(BuildContext context, DateTime initial, {String? help}) async {
  final date = await showDatePicker(
    context: context,
    initialDate: DateTime(initial.year, initial.month, initial.day),
    firstDate: DateTime(1990),
    lastDate: DateTime(2100),
    helpText: help ?? 'SCENARIO DATE',
  );
  if (date == null || !context.mounted) return null;
  final time = await showTimePicker(
    context: context,
    initialTime: TimeOfDay(hour: initial.hour, minute: initial.minute),
    helpText: 'SCENARIO TIME (24 H)',
    builder: (ctx, child) => MediaQuery(
      data: MediaQuery.of(ctx).copyWith(alwaysUse24HourFormat: true),
      child: child!,
    ),
  );
  if (time == null) return null;
  return DateTime.utc(date.year, date.month, date.day, time.hour, time.minute);
}

/// "Use current time and start now". Asks first if the scenario is running,
/// since its current time would be replaced.
Future<void> scenarioStartNow(BuildContext context, ClockController c) async {
  if (c.scenario.running &&
      !await _confirm(context, 'Use the current time?',
          'The scenario clock jumps to the current local time and runs at real time (1×). '
          'Events then alert at their real times.')) {
    return;
  }
  c.scenarioStartNow();
}

Future<void> pickScenarioTime(BuildContext context, ClockController c) async {
  final t = await pickNaiveDateTime(context, c.scenarioNow);
  if (t != null) c.scenarioSetTime(t);
}

Future<void> pickSpeed(BuildContext context, ClockController c) async {
  final s = await showModalBottomSheet<double>(
    context: context,
    builder: (ctx) => SafeArea(
      child: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          _sheetTitle('CLOCK SPEED'),
          Padding(
            padding: EdgeInsets.fromLTRB(20, 0, 20, 8),
            child: Text('Scenario minutes per real minute. Changing speed never makes the clock jump.',
                style: TextStyle(color: Palette.muted)),
          ),
          for (final v in speedChoices)
            ListTile(
              title: Text(v == 1 ? '1×   real time' : speedLabel(v)),
              trailing: v == c.scenario.speed ? Icon(Icons.check, color: Palette.amber) : null,
              onTap: () => Navigator.pop(ctx, v),
            ),
        ]),
      ),
    ),
  );
  if (s != null) c.setSpeed(s);
}

// ----------------------------------------------------------------- stopwatch

void showStopwatchSheet(BuildContext context, ClockController c) {
  showModalBottomSheet<void>(
    context: context,
    builder: (ctx) => SafeArea(
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        _sheetTitle('STOPWATCH'),
        _action(ctx, c.stopwatch.running ? Icons.stop : Icons.play_arrow,
            c.stopwatch.running ? 'Stop' : 'Start', c.stopwatchToggle),
        _action(ctx, Icons.restart_alt, 'Reset', c.stopwatchReset),
        SizedBox(height: 8),
      ]),
    ),
  );
}

// -------------------------------------------------------------------- timers

void showTimerSheet(BuildContext context, ClockController c, CountdownModel t) {
  showModalBottomSheet<void>(
    context: context,
    builder: (ctx) => SafeArea(
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        _sheetTitle(t.label),
        _action(ctx, t.state == RunState.running ? Icons.pause : Icons.play_arrow,
            t.state == RunState.running ? 'Pause' : (t.state == RunState.paused ? 'Resume' : 'Start'),
            () => c.timerToggle(t)),
        _action(ctx, Icons.restart_alt, 'Reset to ${countdown(t.durationUs)}', () => c.timerReset(t)),
        _action(ctx, Icons.edit, 'Edit label and duration…', () => editTimerDialog(context, c, t)),
        SizedBox(height: 8),
      ]),
    ),
  );
}

/// Add ([t] == null) or edit a countdown timer.
Future<void> editTimerDialog(BuildContext context, ClockController c, CountdownModel? t) async {
  final label = TextEditingController(text: t?.label ?? '');
  final total = t?.duration ?? Duration(minutes: 15);
  final mins = TextEditingController(text: total.inMinutes.toString());
  final secs = TextEditingController(text: (total.inSeconds % 60).toString());
  final formKey = GlobalKey<FormState>();

  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(t == null ? 'Add countdown timer' : 'Edit countdown timer'),
      content: Form(
        key: formKey,
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          TextFormField(
            controller: label,
            textCapitalization: TextCapitalization.characters,
            decoration: InputDecoration(labelText: 'Label', hintText: 'e.g. PLANNING MEETING'),
            validator: (v) => (v == null || v.trim().isEmpty) ? 'Enter a label' : null,
          ),
          SizedBox(height: 12),
          Row(children: [
            Expanded(
              child: TextFormField(
                controller: mins,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: InputDecoration(labelText: 'Minutes'),
              ),
            ),
            SizedBox(width: 12),
            Expanded(
              child: TextFormField(
                controller: secs,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: InputDecoration(labelText: 'Seconds'),
                validator: (v) {
                  final m = int.tryParse(mins.text) ?? 0;
                  final s = int.tryParse(v ?? '') ?? 0;
                  if (s > 59) return '0–59';
                  if (m == 0 && s == 0) return 'Must be > 0';
                  return null;
                },
              ),
            ),
          ]),
          if (t != null && t.state != RunState.ready)
            Padding(
              padding: EdgeInsets.only(top: 12),
              child: Text('Saving resets this timer.', style: TextStyle(color: Palette.muted)),
            ),
        ]),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text('CANCEL')),
        FilledButton(
          onPressed: () {
            if (formKey.currentState!.validate()) Navigator.pop(ctx, true);
          },
          child: Text('SAVE'),
        ),
      ],
    ),
  );
  if (ok != true) return;
  final d = Duration(minutes: int.tryParse(mins.text) ?? 0, seconds: int.tryParse(secs.text) ?? 0);
  if (t == null) {
    c.timerAdd(label: label.text, duration: d);
  } else {
    c.timerEdit(t, label: label.text, duration: d);
  }
}

// -------------------------------------------------------------------- events

/// Add ([e] == null) or edit a scenario event.
Future<void> editEventDialog(BuildContext context, ClockController c, ScenarioEvent? e) async {
  final label = TextEditingController(text: e?.label ?? '');
  var at = e?.at ?? c.scenarioNow.add(Duration(hours: 1));
  at = DateTime.utc(at.year, at.month, at.day, at.hour, at.minute);

  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setLocal) => AlertDialog(
        title: Text(e == null ? 'Add scenario event' : 'Edit scenario event'),
        content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          TextField(
            controller: label,
            textCapitalization: TextCapitalization.characters,
            decoration: InputDecoration(labelText: 'Event', hintText: 'e.g. OP PERIOD CHANGE'),
          ),
          SizedBox(height: 12),
          OutlinedButton.icon(
            icon: Icon(Icons.event),
            label: Text('${shortDate(at)}  ${hhmm(at)}'),
            onPressed: () async {
              final picked = await pickNaiveDateTime(ctx, at, help: 'EVENT DATE');
              if (picked != null) setLocal(() => at = picked);
            },
          ),
          SizedBox(height: 8),
          Text('Alarms when the scenario clock reaches this time.', style: TextStyle(color: Palette.muted)),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text('CANCEL')),
          FilledButton(
            onPressed: () {
              if (label.text.trim().isNotEmpty) Navigator.pop(ctx, true);
            },
            child: Text('SAVE'),
          ),
        ],
      ),
    ),
  );
  if (ok != true) return;
  if (e == null) {
    c.eventAdd(label.text, at);
  } else {
    c.eventUpdate(e, label.text, at);
  }
}
