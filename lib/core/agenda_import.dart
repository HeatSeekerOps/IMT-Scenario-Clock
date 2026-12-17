// Reads a pasted agenda into scenario events. Pure Dart.
//
// One event per line. Cells are split on "|" (the documented format) or on
// tabs (a table copied from Word, Excel or a web page). Lines with neither
// are read as "[date] [time] text".
//
// Per line, the first date-like cell and the first time-like cell set when
// the event happens; every other cell (item, person responsible, room...)
// is joined into the event name. Only the time is required:
//   * A row without a date uses the date above it (a heading line such as
//     "Day 2" or "Tuesday, March 4", or an earlier row), else the default
//     date.
//   * A time range such as 0800-0830 uses its start; the next row's start
//     marks the end anyway.
//   * Times that go backwards on the same day move to the afternoon when
//     written like 1:00 (12-hour style), else to the next day, so overnight
//     operational periods (1800 ... 0200) work without dates.
//   * Durations such as "– 45 min" are timing, not part of the name, and
//     are dropped from it, as are phone numbers (they would fill the
//     name and travel in every join QR code).
// Lines without a time are skipped and listed, except date headings.
// Bullet lines under an item (talking points) are listed as details.

const agendaTemplate = '''# IMT Scenario Clock agenda. One event per line:
#   DATE | TIME | ITEM | WHO
# - DATE is optional. Rows without one use the date above them.
#   A line with only a date starts a new day. Dates: Day 2, 2027-03-04,
#   3/4, 3/4/2027, Mar 4, Tuesday March 4, Tuesday.
# - TIME is the start time: 0800, 08:00, 8:00 AM, 8am. A range such as
#   0800-0830 uses the start.
# - ITEM, WHO and any other cells become the event name. Durations
#   such as "- 45 min" and phone numbers are left out of the name.
# - Lines starting with # are ignored. Tab-separated rows (a table copied
#   from Word or Excel) work too.
Day 1
0800 | Welcome and introductions | Course coordinator
0830-1000 | Unit 1: ICS review | Lead instructor
1000 | Break
1015 | Unit 2: Planning P | Planning cadre
Day 2
0800 | Exercise briefing | Exercise controller
0900 | Exercise starts | All
''';

class AgendaEvent {
  AgendaEvent(this.line, this.at, this.label, this.notes);

  /// 1-based line number in the pasted text.
  final int line;
  final DateTime at; // naive (UTC fields hold wall-clock time)
  final String label;

  /// Assumptions made for this row, e.g. "next day", "PM assumed".
  final List<String> notes;
}

class AgendaSkip {
  AgendaSkip(this.line, this.text, this.reason);

  final int line;
  final String text;
  final String reason;
}

class AgendaResult {
  AgendaResult(this.events, this.skipped);

  final List<AgendaEvent> events;
  final List<AgendaSkip> skipped;
}

const int agendaMaxLabel = 60;

/// [defaultDate]: date for rows before any date is given (only its date part
/// is used). [startDate]: day 1 for "Day N" dates.
AgendaResult parseAgenda(String text, {required DateTime defaultDate, required DateTime startDate}) {
  final events = <AgendaEvent>[];
  final skipped = <AgendaSkip>[];
  var curDate = _day(defaultDate);
  final start = _day(startDate);
  DateTime? prev; // previous event time

  final lines = text.replaceAll('\r\n', '\n').replaceAll('\r', '\n').split('\n');
  for (var i = 0; i < lines.length; i++) {
    final raw = lines[i].trim();
    if (raw.isEmpty || raw.startsWith('#')) continue;
    final row = _readRow(raw, curDate, start);

    if (row.time == null) {
      if (row.date != null) {
        curDate = row.date!; // a date heading
      } else {
        skipped.add(AgendaSkip(i + 1, raw, _bullet.hasMatch(raw) ? 'detail' : 'no time'));
      }
      continue;
    }

    final notes = <String>[];
    if (row.date != null) curDate = row.date!;
    final t = row.time!;
    var at = curDate.add(Duration(minutes: t.minutes));
    if (prev != null && at.isBefore(prev)) {
      // Going backwards on the same day.
      if (t.twelveHourStyle && t.minutes < 12 * 60) {
        final pm = at.add(const Duration(hours: 12));
        if (!pm.isBefore(prev) && _day(pm) == curDate) {
          at = pm;
          notes.add('PM assumed');
        }
      }
      if (at.isBefore(prev) && row.date == null) {
        while (at.isBefore(prev)) {
          at = at.add(const Duration(days: 1));
        }
        curDate = _day(at);
        notes.add('next day');
      }
    }
    prev = at;

    var label = row.text.map(_tidyCell).where((x) => x.isNotEmpty).join(' — ');
    label = label.replaceAll(RegExp(r'\s+'), ' ').trim();
    label = label.replaceFirst(RegExp(r'^[-–—:•*·,]+\s*'), '').trim();
    if (label.isEmpty) label = 'AGENDA ITEM';
    label = label.toUpperCase();
    if (label.length > agendaMaxLabel) label = '${label.substring(0, agendaMaxLabel - 1).trimRight()}…';
    events.add(AgendaEvent(i + 1, at, label, notes));
  }
  return AgendaResult(events, skipped);
}

/// A bullet point line: "· text", "• text", "- text", "o text"...
final _bullet = RegExp(r'^(?:[·•◦▪▫‣⁃●○■□*]|[-–—o](?=\s))');

/// Cell text for an event name: no durations or phone numbers.
String _tidyCell(String s) => _dropDuration(s
    .replaceAll(RegExp(r'\(?\b\d{3}\)?[\s.\-]?\d{3}[\s.\-]\d{4}\b\)?'), '')
    .replaceAll(RegExp(r'\(\s*\)'), ''));

/// "Introduction – 15 min" -> "Introduction". Also "45 minutes", "60 min?",
/// "120+ min", "(30 min)", "1 hr", "1.5 hours".
String _dropDuration(String s) {
  final out = s.replaceAll(
      RegExp(r'\s*[-–—:,]?\s*\(?\s*\d+(?:\.\d+)?\s*\+?\s*(?:minutes?|mins?|hours?|hrs?)\.?\s*\??\s*\)?(?=\s|$|[,;|])',
          caseSensitive: false),
      '');
  return out.replaceFirst(RegExp(r'[\s\-–—:,]+$'), '').trim();
}

// ------------------------------------------------------------------- rows

class _Row {
  DateTime? date;
  AgendaTime? time;
  final List<String> text = [];
}

_Row _readRow(String line, DateTime curDate, DateTime start) {
  final row = _Row();
  final List<String> cells;
  if (line.contains('|')) {
    cells = line.split('|');
  } else if (line.contains('\t')) {
    cells = line.split('\t');
  } else {
    cells = [line];
  }
  final delimited = cells.length > 1;
  for (final c in cells.map((c) => c.trim()).where((c) => c.isNotEmpty)) {
    final words = c.split(RegExp(r'\s+'));
    // Leading date and/or time words.
    DateTime? d;
    AgendaTime? t;
    var k = 0;
    if (row.date == null) {
      for (var n = words.length < 5 ? words.length : 5; n >= 1; n--) {
        d = parseAgendaDate(words.sublist(0, n).join(' '), curDate, start);
        if (d != null) {
          k = n;
          break;
        }
      }
    }
    if (row.time == null) {
      final left = words.length - k;
      for (var n = left < 4 ? left : 4; n >= 1; n--) {
        t = parseAgendaTime(words.sublist(k, k + n).join(' '));
        if (t != null) {
          k += n;
          break;
        }
      }
    }
    final rest = words.sublist(k).join(' ').trim();
    if (delimited && rest.isNotEmpty) {
      // In a table, a cell is a date, a time, both, or text: a text cell
      // such as "Day 1 recap" keeps its words.
      if (row.time != null && d == null && t == null && parseAgendaTime(c) != null) continue; // an end-time column
      row.text.add(c);
      continue;
    }
    if (d != null) row.date = d;
    if (t != null) row.time = t;
    if (rest.isNotEmpty) row.text.add(rest);
  }
  return row;
}

// ------------------------------------------------------------------- times

class AgendaTime {
  AgendaTime(this.minutes, {this.twelveHourStyle = false});

  /// Minutes after midnight (start of a range).
  final int minutes;

  /// Written like 1:30 with no AM/PM, so it may be an afternoon time.
  final bool twelveHourStyle;
}

final _timeRe = RegExp(
    r'^(?:(noon)|(midnight)|(\d{1,2})[:.](\d{2})|(\d{3,4})|(\d{1,2})(?=\s*[ap]))'
    r'\s*(?:([ap])\.?\s*m?\.?)?\s*(?:hrs?\.?|h|l|local)?$');

/// Reads a time or time range such as "0800", "8:00 AM", "8am", "noon",
/// "0800-0830", "8:00 - 9:30 PM", "1300 hrs". Returns the start, or null.
AgendaTime? parseAgendaTime(String s) {
  final t = s.trim().toLowerCase().replaceAll(RegExp('[–—]'), '-');
  if (t.isEmpty) return null;
  final parts = t.split(RegExp(r'\s*(?:-|\bto\b|\buntil\b)\s*'));
  if (parts.length > 2) return null;
  final a = _oneTime(parts[0]);
  if (a == null) return null;
  if (parts.length == 2) {
    final b = _oneTime(parts[1]);
    if (b == null) return null;
    // "8:00 - 9:30 PM": the end's AM/PM applies to an unmarked start.
    if (a.meridiem == null && b.meridiem != null && a.hour >= 1 && a.hour <= 12) {
      final h = _apply(a.hour, b.meridiem!);
      final as24 = h * 60 + a.minute;
      final end = _apply(b.hour, b.meridiem!) * 60 + b.minute;
      // 11:00 - 1:00 PM starts in the morning.
      final start = as24 <= end ? as24 : as24 - 12 * 60;
      return AgendaTime(start < 0 ? as24 : start);
    }
  }
  return a.toAgendaTime();
}

class _T {
  _T(this.hour, this.minute, this.meridiem, this.oneDigitColon);

  final int hour;
  final int minute;
  final String? meridiem; // 'a' or 'p'
  final bool oneDigitColon;

  AgendaTime toAgendaTime() {
    final h = meridiem == null ? hour : _apply(hour, meridiem!);
    return AgendaTime(h * 60 + minute, twelveHourStyle: meridiem == null && oneDigitColon);
  }
}

int _apply(int hour, String meridiem) => meridiem == 'a' ? (hour == 12 ? 0 : hour) : (hour == 12 ? 12 : hour + 12);

_T? _oneTime(String s) {
  final m = _timeRe.firstMatch(s.trim());
  if (m == null) return null;
  final mer = m.group(7);
  int h, mi;
  var oneDigit = false;
  if (m.group(1) != null) return _T(12, 0, null, false);
  if (m.group(2) != null) return _T(0, 0, null, false);
  if (m.group(3) != null) {
    h = int.parse(m.group(3)!);
    mi = int.parse(m.group(4)!);
    oneDigit = m.group(3)!.length == 1;
  } else if (m.group(5) != null) {
    final d = m.group(5)!;
    h = int.parse(d.substring(0, d.length - 2));
    mi = int.parse(d.substring(d.length - 2));
  } else {
    if (mer == null) return null; // a bare number is not a time
    h = int.parse(m.group(6)!);
    mi = 0;
  }
  if (mi > 59) return null;
  if (mer != null ? (h < 1 || h > 12) : h > 23) return null;
  return _T(h, mi, mer, oneDigit);
}

// ------------------------------------------------------------------- dates

const _monthNames = [
  'jan', 'feb', 'mar', 'apr', 'may', 'jun', 'jul', 'aug', 'sep', 'oct', 'nov', 'dec' //
];
const _dayNames = ['mon', 'tue', 'wed', 'thu', 'fri', 'sat', 'sun'];

int? _month(String w) {
  final x = w.replaceAll('.', '');
  if (x.length < 3) return null;
  for (var i = 0; i < 12; i++) {
    final full = const [
      'january', 'february', 'march', 'april', 'may', 'june',
      'july', 'august', 'september', 'october', 'november', 'december'
    ][i];
    if (x == _monthNames[i] || x == full || (x == 'sept' && i == 8)) return i + 1;
  }
  return null;
}

int? _weekday(String w) {
  final x = w.replaceAll('.', '');
  const full = ['monday', 'tuesday', 'wednesday', 'thursday', 'friday', 'saturday', 'sunday'];
  for (var i = 0; i < 7; i++) {
    if (x == _dayNames[i] || (x.length >= 3 && full[i].startsWith(x))) return i + 1;
  }
  return null;
}

/// Reads a date: "Day 2", "2027-03-04", "3/4", "3/4/27", "Mar 4",
/// "4 March 2027", "Tuesday, March 4", "Tuesday", "today", "tomorrow".
/// [context] is the current agenda date (for the year and for weekdays);
/// [start] is day 1. Returns a date at midnight, or null.
DateTime? parseAgendaDate(String s, DateTime context, DateTime start) {
  var t = s.trim().toLowerCase().replaceAll(',', ' ').replaceAll(RegExp(r'\s+'), ' ').trim();
  if (t.isEmpty) return null;
  final ctx = _day(context);

  var m = RegExp(r'^day (\d{1,3})$').firstMatch(t);
  if (m != null) {
    final n = int.parse(m.group(1)!);
    return n >= 1 ? _day(start).add(Duration(days: n - 1)) : null;
  }
  if (t == 'today') return ctx;
  if (t == 'tomorrow') return ctx.add(const Duration(days: 1));

  // A leading weekday name: alone it means the next such day; before a date
  // it is just decoration.
  final words = t.split(' ');
  final wd = _weekday(words.first);
  if (wd != null) {
    if (words.length == 1) {
      var d = ctx;
      while (d.weekday != wd) {
        d = d.add(const Duration(days: 1));
      }
      return d;
    }
    t = words.sublist(1).join(' ');
  }
  t = t.replaceAllMapped(RegExp(r'(\d)(st|nd|rd|th)\b'), (x) => x.group(1)!);

  m = RegExp(r'^(\d{4})-(\d{1,2})-(\d{1,2})$').firstMatch(t);
  if (m != null) return _make(int.parse(m.group(1)!), int.parse(m.group(2)!), int.parse(m.group(3)!));

  m = RegExp(r'^(\d{1,2})/(\d{1,2})(?:/(\d{2}|\d{4}))?$').firstMatch(t);
  if (m != null) return _withYear(int.parse(m.group(1)!), int.parse(m.group(2)!), m.group(3), ctx);

  m = RegExp(r'^([a-z.]+) (\d{1,2})(?: (\d{4}))?$').firstMatch(t);
  if (m != null) {
    final mo = _month(m.group(1)!);
    if (mo != null) return _withYear(mo, int.parse(m.group(2)!), m.group(3), ctx);
  }
  m = RegExp(r'^(\d{1,2}) ([a-z.]+)(?: (\d{4}))?$').firstMatch(t);
  if (m != null) {
    final mo = _month(m.group(2)!);
    if (mo != null) return _withYear(mo, int.parse(m.group(1)!), m.group(3), ctx);
  }
  return null;
}

DateTime? _withYear(int month, int day, String? year, DateTime ctx) {
  if (year != null) {
    var y = int.parse(year);
    if (y < 100) y += 2000;
    return _make(y, month, day);
  }
  final d = _make(ctx.year, month, day);
  if (d == null) return null;
  // No year: an agenda in early January typed in December means next year.
  return ctx.difference(d).inDays > 200 ? _make(ctx.year + 1, month, day) : d;
}

DateTime? _make(int y, int mo, int d) {
  if (mo < 1 || mo > 12 || d < 1 || d > 31) return null;
  final x = DateTime.utc(y, mo, d);
  return x.month == mo && x.day == d ? x : null;
}

DateTime _day(DateTime t) => DateTime.utc(t.year, t.month, t.day);
