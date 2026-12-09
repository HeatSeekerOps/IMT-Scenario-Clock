// Display formatting helpers. Pure Dart.

const _days = ['MONDAY', 'TUESDAY', 'WEDNESDAY', 'THURSDAY', 'FRIDAY', 'SATURDAY', 'SUNDAY'];
const _months = [
  'JANUARY', 'FEBRUARY', 'MARCH', 'APRIL', 'MAY', 'JUNE',
  'JULY', 'AUGUST', 'SEPTEMBER', 'OCTOBER', 'NOVEMBER', 'DECEMBER'
];

String two(int n) => n.toString().padLeft(2, '0');

/// 24-hour HH:MM:SS from a naive scenario DateTime.
String hms(DateTime t) => '${two(t.hour)}:${two(t.minute)}:${two(t.second)}';

/// 24-hour HHMM.
String hhmm(DateTime t) => '${two(t.hour)}${two(t.minute)}';

/// "FRIDAY  14 AUGUST 2026"
String longDate(DateTime t) => '${_days[t.weekday - 1]}  ${two(t.day)} ${_months[t.month - 1]} ${t.year}';

/// "14 AUG 2026"
String shortDate(DateTime t) => '${two(t.day)} ${_months[t.month - 1].substring(0, 3)} ${t.year}';

/// Whole seconds, rounded down for positive values (so 29:59.6 shows 29:59).
int _wholeSeconds(int us) => (us.abs() ~/ 1000000);

/// Elapsed time as HH:MM:SS (stopwatch).
String elapsedHms(int us) {
  final s = _wholeSeconds(us);
  return '${two(s ~/ 3600)}:${two((s % 3600) ~/ 60)}:${two(s % 60)}';
}

/// Countdown: MM:SS under an hour, H:MM:SS above; overtime is "+MM:SS".
/// Remaining time is rounded up so a fresh 30:00 timer shows 30:00, not 29:59,
/// and it reads 00:00 only at expiry.
String countdown(int remainingUs) {
  final over = remainingUs <= 0;
  final s = over ? _wholeSeconds(remainingUs) : ((remainingUs + 999999) ~/ 1000000);
  final h = s ~/ 3600, m = (s % 3600) ~/ 60, sec = s % 60;
  final body = h > 0 ? '${two(h)}:${two(m)}:${two(sec)}' : '${two(m)}:${two(sec)}';
  return over ? '+$body' : body;
}

/// Speed multiplier label: 1 -> "1×", 2.5 -> "2.5×".
String speedLabel(double speed) {
  final s = speed == speed.roundToDouble()
      ? speed.toInt().toString()
      : speed.toStringAsFixed(2).replaceFirst(RegExp(r'0+$'), '').replaceFirst(RegExp(r'\.$'), '');
  return '$s×';
}

/// Scenario day number, counted from the scenario start date (day 1).
int scenarioDay(DateTime current, DateTime start) {
  final a = DateTime.utc(current.year, current.month, current.day);
  final b = DateTime.utc(start.year, start.month, start.day);
  return a.difference(b).inDays + 1;
}

/// Short time-zone label. Phones report "CST"; browsers often report
/// "Central Standard Time", which becomes "CST".
String tzAbbrev(String name) {
  final n = name.trim();
  if (!n.contains(' ')) return n;
  if (n == 'Coordinated Universal Time') return 'UTC';
  return n.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).map((w) => w[0].toUpperCase()).join();
}
