import 'dart:ui' show FontFeature;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../core/agenda_import.dart';
import '../core/format.dart';
import '../state/clock_controller.dart';
import 'theme.dart';

/// Join QR text lengths: past the first the code gets hard to scan off a
/// projector; past the second it no longer fits in a QR code at all.
const _qrDense = 1800;
const _qrMax = 2900;

/// Paste an agenda into scenario events, with a preview before import.
Future<void> showAgendaImport(BuildContext context, ClockController c) {
  final outer = ScaffoldMessenger.of(context);
  return showDialog<void>(
    context: context,
    builder: (_) => Dialog.fullscreen(
      backgroundColor: Palette.bg,
      // Its own messenger, so notes show above this full-screen dialog.
      child: ScaffoldMessenger(child: _AgendaImport(c: c, outer: outer)),
    ),
  );
}

class _AgendaImport extends StatefulWidget {
  const _AgendaImport({required this.c, required this.outer});

  final ClockController c;

  /// The settings screen's messenger, for the note after the dialog closes.
  final ScaffoldMessengerState outer;

  @override
  State<_AgendaImport> createState() => _AgendaImportState();
}

class _AgendaImportState extends State<_AgendaImport> {
  final _text = TextEditingController();
  late DateTime _date; // for rows before any date
  bool _replace = false;
  AgendaResult _result = AgendaResult([], []);
  int _qrLength = 0;

  ClockController get c => widget.c;

  @override
  void initState() {
    super.initState();
    final now = c.scenarioNow;
    _date = DateTime.utc(now.year, now.month, now.day);
    _compute();
    _text.addListener(_parse);
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _compute() {
    _result = parseAgenda(_text.text, defaultDate: _date, startDate: c.settings.scenarioStart);
    _qrLength = _result.events.isEmpty ? 0 : c.shareQrLengthWith(_result.events, replace: _replace);
  }

  void _parse() => setState(_compute);

  Future<void> _paste() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    if (!mounted) return;
    final t = data?.text ?? '';
    if (t.trim().isEmpty) {
      _snack('The clipboard has no text. Copy the agenda first, or paste into the box.');
      return;
    }
    _text.text = t;
  }

  Future<void> _copyTemplate() async {
    await Clipboard.setData(const ClipboardData(text: agendaTemplate));
    if (!mounted) return;
    _snack('Template copied. Fill it in, then paste it here.');
  }

  void _snack(String m) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));

  Future<void> _pickDate() async {
    final d = await showDatePicker(
      context: context,
      initialDate: DateTime(_date.year, _date.month, _date.day),
      firstDate: DateTime(1990),
      lastDate: DateTime(2100),
      helpText: 'DATE FOR ROWS WITHOUT ONE',
    );
    if (d == null || !mounted) return;
    _date = DateTime.utc(d.year, d.month, d.day);
    _parse();
  }

  void _import() {
    final n = _result.events.length;
    c.eventsImport(_result.events, replace: _replace);
    Navigator.pop(context);
    widget.outer.showSnackBar(SnackBar(content: Text('Added $n event${n == 1 ? '' : 's'}${_replace ? ', replacing the old ones' : ''}.')));
  }

  @override
  Widget build(BuildContext context) {
    final n = _result.events.length;
    final existing = c.events.length;
    return Scaffold(
      backgroundColor: Palette.bg,
      appBar: AppBar(
        backgroundColor: Palette.panelHeader,
        title: Text('PASTE AGENDA'),
        leading: IconButton(icon: Icon(Icons.close), tooltip: 'Cancel', onPressed: () => Navigator.pop(context)),
        actions: [
          Padding(
            padding: EdgeInsets.only(right: 8),
            child: FilledButton(
              onPressed: n == 0 || _qrLength > _qrMax ? null : _import,
              child: Text(n == 0 ? 'IMPORT' : 'IMPORT $n'),
            ),
          ),
        ],
      ),
      body: ListView(padding: EdgeInsets.all(16), children: [
        Text(
          'One event per line: DATE | TIME | ITEM | WHO. Only the time is needed; rows without a date use the '
          'date above them. Tables copied from Word or Excel work too. Everything that is not the date or '
          'time becomes the event name.',
          style: TextStyle(color: Palette.muted),
        ),
        SizedBox(height: 12),
        Wrap(spacing: 8, runSpacing: 8, children: [
          OutlinedButton.icon(icon: Icon(Icons.content_paste), label: Text('PASTE'), onPressed: _paste),
          OutlinedButton.icon(icon: Icon(Icons.description_outlined), label: Text('COPY TEMPLATE'), onPressed: _copyTemplate),
          OutlinedButton.icon(
            icon: Icon(Icons.text_snippet_outlined),
            label: Text('SHOW EXAMPLE'),
            onPressed: () => _text.text = agendaTemplate,
          ),
          if (_text.text.isNotEmpty)
            TextButton.icon(icon: Icon(Icons.clear), label: Text('CLEAR'), onPressed: () => _text.clear()),
        ]),
        SizedBox(height: 12),
        TextField(
          controller: _text,
          minLines: 6,
          maxLines: 14,
          keyboardType: TextInputType.multiline,
          style: TextStyle(fontFamily: 'monospace', fontSize: 14),
          decoration: InputDecoration(
            border: OutlineInputBorder(),
            hintText: 'Day 1\n0800 | Welcome | Course coordinator\n0830-1000 | Unit 1: ICS review | Lead instructor',
          ),
        ),
        SizedBox(height: 8),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: Icon(Icons.event, color: Palette.amber),
          title: Text('Date for rows without one'),
          subtitle: Text('${longDate(_date)}  ·  "Day 1" is ${shortDate(c.settings.scenarioStart)}'),
          onTap: _pickDate,
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text('Replace existing events'),
          subtitle: Text(existing == 0
              ? 'There are no events yet.'
              : _replace
                  ? 'The $existing current event${existing == 1 ? '' : 's'} will be removed.'
                  : 'Off: added to the $existing current event${existing == 1 ? '' : 's'}.'),
          value: _replace,
          onChanged: existing == 0
              ? null
              : (v) {
                  _replace = v;
                  _parse();
                },
        ),
        if (_qrLength > _qrDense)
          Padding(
            padding: EdgeInsets.symmetric(vertical: 8),
            child: Text(
              _qrLength > _qrMax
                  ? 'Too much to share: with these events the join QR code would not fit. Remove rows or '
                      'shorten names (each name can be up to $agendaMaxLabel characters).'
                  : 'Large: the join QR code will be dense and may be hard to scan from a projector. Shorter '
                      'names or fewer events help.',
              style: TextStyle(color: _qrLength > _qrMax ? Colors.redAccent : Palette.amber),
            ),
          ),
        SizedBox(height: 8),
        Text(
          n == 0 ? 'PREVIEW: no events found yet' : 'PREVIEW: $n EVENT${n == 1 ? '' : 'S'}',
          style: TextStyle(fontWeight: FontWeight.w800, letterSpacing: 1.1),
        ),
        Divider(),
        for (final e in _result.events)
          ListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            leading: Text('${shortDate(e.at).substring(0, 6)}\n${hhmm(e.at)}',
                style: TextStyle(fontFeatures: [FontFeature.tabularFigures()], color: Palette.muted)),
            title: Text(e.label),
            subtitle: e.notes.isEmpty
                ? null
                : Text('Line ${e.line}: ${e.notes.join(', ')}', style: TextStyle(color: Palette.amber)),
          ),
        if (_result.skipped.isNotEmpty) ...[
          SizedBox(height: 12),
          Text('SKIPPED (${_result.skipped.length})',
              style: TextStyle(fontWeight: FontWeight.w800, letterSpacing: 1.1, color: Palette.muted)),
          for (final s in _result.skipped)
            Padding(
              padding: EdgeInsets.only(top: 4),
              child: Text('Line ${s.line} (${s.reason}): ${s.text}',
                  maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(color: Palette.muted)),
            ),
        ],
      ]),
    );
  }
}
