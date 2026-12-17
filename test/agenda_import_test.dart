import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:imt_scenario_clock/core/agenda_import.dart';

void main() {
  final today = DateTime.utc(2027, 3, 3); // a Wednesday
  final start = DateTime.utc(2027, 3, 1); // day 1

  AgendaResult parse(String s) => parseAgenda(s, defaultDate: today, startDate: start);
  DateTime at(int d, int h, [int m = 0]) => DateTime.utc(2027, 3, d, h, m);

  group('times', () {
    int? mins(String s) => parseAgendaTime(s)?.minutes;

    test('24-hour forms', () {
      expect(mins('0800'), 8 * 60);
      expect(mins('08:00'), 8 * 60);
      expect(mins('1330'), 13 * 60 + 30);
      expect(mins('1300 hrs'), 13 * 60);
      expect(mins('830'), 8 * 60 + 30);
      expect(mins('0000'), 0);
    });

    test('12-hour forms', () {
      expect(mins('8:00 AM'), 8 * 60);
      expect(mins('8am'), 8 * 60);
      expect(mins('1:30 p.m.'), 13 * 60 + 30);
      expect(mins('12:00 PM'), 12 * 60);
      expect(mins('12 am'), 0);
      expect(mins('noon'), 12 * 60);
    });

    test('ranges use the start', () {
      expect(mins('0800-0830'), 8 * 60);
      expect(mins('0800 – 0830'), 8 * 60);
      expect(mins('8:00 - 9:30 PM'), 20 * 60);
      expect(mins('11:00 - 1:00 PM'), 11 * 60);
      expect(mins('9 to 10 am'), null); // bare 9 is not a time
      expect(mins('9am to 10am'), 9 * 60);
    });

    test('not times', () {
      for (final s in ['Break', '10', '2500', '0860', '13 pm', '3/4', '2027-03-04', '1. Welcome']) {
        expect(parseAgendaTime(s), isNull, reason: s);
      }
    });

    test('1:00 with no AM/PM is marked as possibly afternoon', () {
      expect(parseAgendaTime('1:00')!.twelveHourStyle, isTrue);
      expect(parseAgendaTime('0100')!.twelveHourStyle, isFalse);
      expect(parseAgendaTime('1:00 pm')!.twelveHourStyle, isFalse);
    });
  });

  group('dates', () {
    DateTime? d(String s) => parseAgendaDate(s, today, start);

    test('formats', () {
      expect(d('Day 2'), DateTime.utc(2027, 3, 2));
      expect(d('2027-03-04'), DateTime.utc(2027, 3, 4));
      expect(d('3/4'), DateTime.utc(2027, 3, 4));
      expect(d('3/4/27'), DateTime.utc(2027, 3, 4));
      expect(d('Mar 4'), DateTime.utc(2027, 3, 4));
      expect(d('March 4th, 2027'), DateTime.utc(2027, 3, 4));
      expect(d('4 March 2027'), DateTime.utc(2027, 3, 4));
      expect(d('Thursday, March 4'), DateTime.utc(2027, 3, 4));
      expect(d('Thu 3/4'), DateTime.utc(2027, 3, 4));
      expect(d('Friday'), DateTime.utc(2027, 3, 5));
      expect(d('Wednesday'), DateTime.utc(2027, 3, 3)); // the same day
      expect(d('tomorrow'), DateTime.utc(2027, 3, 4));
    });

    test('a date without a year rolls into next year when needed', () {
      expect(parseAgendaDate('Jan 5', DateTime.utc(2026, 12, 20), start), DateTime.utc(2027, 1, 5));
    });

    test('not dates', () {
      for (final s in ['Break', '2/30', 'May', 'Day 0', '0800', 'Sundae social']) {
        expect(d(s), isNull, reason: s);
      }
    });
  });

  group('agenda', () {
    test('pipe format with day headings, header row and comments', () {
      final r = parse('''
# comment
DATE | TIME | ITEM | WHO
Day 1
0800 | Welcome | Smith
0830-1000 | Unit 1: ICS review | Jones
Day 2
0800 | Exercise briefing | Lee
''');
      expect(r.events.map((e) => e.at), [at(1, 8), at(1, 8, 30), at(2, 8)]);
      expect(r.events.map((e) => e.label), ['WELCOME — SMITH', 'UNIT 1: ICS REVIEW — JONES', 'EXERCISE BRIEFING — LEE']);
      expect(r.skipped.single.reason, 'no time'); // the header row
      expect(r.skipped.single.line, 2); // a ''' string drops its first newline
    });

    test('rows without dates use the default date', () {
      final r = parse('0900 | Start\n1000 | Next');
      expect(r.events.map((e) => e.at), [at(3, 9), at(3, 10)]);
    });

    test('date column on some rows only', () {
      final r = parse('3/4 | 0800 | Day two start\n | 0900 | Still day two\n3/5 | 0800 | Day three');
      expect(r.events.map((e) => e.at), [at(4, 8), at(4, 9), at(5, 8)]);
      expect(r.events[1].label, 'STILL DAY TWO');
    });

    test('tab-separated table with an end-time column', () {
      final r = parse('Start\tEnd\tSession\tLead\n0800\t0830\tWelcome\tSmith\n0830\t1000\tUnit 1\tJones');
      expect(r.events.map((e) => e.at), [at(3, 8), at(3, 8, 30)]);
      expect(r.events.map((e) => e.label), ['WELCOME — SMITH', 'UNIT 1 — JONES']);
    });

    test('a date and time in one cell', () {
      final r = parse('Thu 3/4 0800 | Welcome');
      expect(r.events.single.at, at(4, 8));
    });

    test('text cells keep date-like words', () {
      final r = parse('0800 | Day 1 recap | May 5 deadline');
      expect(r.events.single.at, at(3, 8));
      expect(r.events.single.label, 'DAY 1 RECAP — MAY 5 DEADLINE');
    });

    test('plain lines: date heading, then time and text', () {
      final r = parse('Thursday, March 4\n8:00 AM Welcome - Smith\n8:30-10:00 AM Unit 1');
      expect(r.events.map((e) => e.at), [at(4, 8), at(4, 8, 30)]);
      expect(r.events[0].label, 'WELCOME - SMITH');
    });

    test('12-hour times without AM/PM move to the afternoon', () {
      final r = parse('8:00 | Start\n11:30 | Late morning\n12:00 | Lunch\n1:00 | Afternoon\n4:30 | Wrap up');
      expect(r.events.map((e) => e.at), [at(3, 8), at(3, 11, 30), at(3, 12), at(3, 13), at(3, 16, 30)]);
      expect(r.events[3].notes, ['PM assumed']);
    });

    test('an overnight operational period rolls into the next day', () {
      final r = parse('1800 | OP 1 begins\n2200 | Night briefing\n0200 | Shift check\n0600 | OP 1 ends');
      expect(r.events.map((e) => e.at), [at(3, 18), at(3, 22), at(4, 2), at(4, 6)]);
      expect(r.events[2].notes, ['next day']);
      expect(r.events[3].notes, isEmpty);
    });

    test('an explicit earlier date is kept, not rolled forward', () {
      final r = parse('3/5 | 0900 | Later\n3/4 | 0800 | Earlier');
      expect(r.events.map((e) => e.at), [at(5, 9), at(4, 8)]);
    });

    test('rows without a time are listed as skipped', () {
      final r = parse('0800 | Welcome\nContinued notes for the welcome\n0900 | Next');
      expect(r.events.length, 2);
      expect(r.skipped.single.text, 'Continued notes for the welcome');
    });

    test('names: trimmed, upper-case, capped, never empty', () {
      final r = parse('0800 |  - Welcome   all  |\n0900 |\n1000 | ${'x' * 100}');
      expect(r.events[0].label, 'WELCOME ALL');
      expect(r.events[1].label, 'AGENDA ITEM');
      expect(r.events[2].label.length, agendaMaxLabel);
      expect(r.events[2].label.endsWith('…'), isTrue);
    });

    test('a real meeting agenda: day headings, durations, bullets, plain lines', () {
      final r = parse(_meeting);
      expect(r.events.length, 32);
      expect(r.skipped.where((s) => s.reason == 'detail').length, 10);
      expect(r.skipped.where((s) => s.reason != 'detail'), isEmpty);
      final day = {for (final e in r.events) e.at.day};
      expect(day, {17, 18, 19});
      expect(r.events.first.at, DateTime.utc(2026, 2, 17, 10));
      expect(r.events.first.label, 'INTRODUCTION — SPEAKER A');
      expect(r.events[4].label, 'LUNCH');
      expect(r.events.firstWhere((e) => e.label.startsWith('AVIATION')).label, 'AVIATION — SPEAKER G, ET. AL');
      final d2 = r.events.where((e) => e.at.day == 18).toList();
      expect(d2[1].at, DateTime.utc(2026, 2, 18, 9)); // 9:00 Break, after 08:00
      expect(d2[1].label, 'BREAK');
      expect(d2.firstWhere((e) => e.at.hour == 13).label, 'PREDICTIVE SERVICES – (CONTINUED) — SPEAKER L');
      expect(r.events.firstWhere((e) => e.label.startsWith('REGIONAL BREAKOUTS-CHECK')).label, 'REGIONAL BREAKOUTS-CHECK IN');
      expect(r.events.firstWhere((e) => e.label.startsWith('FIREWISE')).label, 'FIREWISE — SPEAKER M/SPEAKER N');
      expect(r.events.last.at, DateTime.utc(2026, 2, 19, 13));
      expect(r.events.last.label, 'RX PORTAL INTRODUCTION (OPTIONAL)');
      expect(r.events.every((e) => e.notes.isEmpty), isTrue);
    });

    test('a course schedule copied from Word tables: tabs, "to" ranges, phone numbers', () {
      final r = parse(_course);
      expect(r.skipped, isEmpty);
      expect(r.events.length, 21);
      expect({for (final e in r.events) e.at.day}, {5, 6, 7, 8});
      expect(r.events.first.at, DateTime.utc(2017, 6, 5, 8));
      expect(r.events.first.label, 'UNIT 0 – INTRODUCTION — INSTRUCTOR A');
      expect(r.events[3].label, 'LUNCH');
      expect(r.events[4].label, 'UNIT 4 – BASIC WEATHER PROCESSES — INSTRUCTOR C');
      expect(r.events.every((e) => !RegExp(r'\d{3}\.\d{3}').hasMatch(e.label)), isTrue);
      expect(r.events.every((e) => e.label.length <= agendaMaxLabel), isTrue);
      expect(r.events.last.at, DateTime.utc(2017, 6, 8, 14, 30));
      expect(r.events.last.label, 'FINAL EXAM (LEAD INSTRUCTOR) — INSTRUCTOR A / INSTRUCTOR H');
      expect(r.events.every((e) => e.notes.isEmpty), isTrue);
    });

    test('the built-in template reads cleanly', () {
      final r = parse(agendaTemplate);
      expect(r.skipped, isEmpty);
      expect(r.events.length, 6);
      expect(r.events.first.at, at(1, 8));
      expect(r.events.last.at, at(2, 9));
      expect(r.events.last.label, 'EXERCISE STARTS — ALL');
    });
  });

  test('web/agenda-template.txt matches the in-app template', () {
    expect(File('web/agenda-template.txt').readAsStringSync(), agendaTemplate);
  });
}

// Structure of a real 3-day meeting agenda (names replaced). Lines with
// only a non-breaking space separate the days, as pasted from Word.
const _meeting = r'''February 17, 2026
10:00 | Introduction – 15 min | Speaker A
10:15 | State of the States – 45 min | Speaker B
·         Minnesota and national perspectives
11:00 | Administrative Updates – 45 min | Speaker C/Speaker A
·         Business Management Manual/Rates
·         Standards for Operations – Final Draft
11:45 | Center Logistics Updates – 15 min | Speaker D
12:00 Lunch
13:00 | Training Program – 60 min | Speaker E
14:00 | Center Updates – 30 min | Speaker F
14:30 | Aviation – 90 min | Speaker G, et. Al
·         Program Overview/Contracts
·         Patrol
·         UAS
16:00 | Rx Burn Portal
16:30 Adjourn
 
February 18, 2026
08:00 | Burning Permits – 60 min | Speaker H
·         Permit System
·         Training
9:00 Break
9:15 | Cache/Logistics – 45 min | Speaker I
10:00 | Radio Communications – 30 min | Speaker J
10:30 | Rural Fire Program/Agreements – 45 min | Speaker K, et. Al
11:15 Break
11:30 | Predictive Services – 60 min | Speaker L
12:00 Lunch
 
13:00 | Predictive Services – (Continued) | Speaker L
13:30 | Regional Breakouts-Leaders Intent – 30 min | Speaker A
14:00 | Region Breakouts – 120+ min | Region Specialists
16:30 | Recap Regional Breakouts | Speaker A
17:00 | Adjourn
 
February 19, 2026
08:00 | Regional Breakouts-Check in – 60 min?
09:00 | Logistics/Equipment – 30 min | Speaker C
·         Equipment Edition
09:30 | Firewise – 15min | Speaker M/Speaker N
·         Applications/Tools
09:45 Break
10:00 | Prevention – 30 min | Speaker O
10:30 | Public Information – 30 min | Speaker P
11:00 | Open Discussion and Final Comments – 60 min | Speaker B
12:00 Lunch
13:00 | Rx Portal Introduction (Optional)
''';

// A course schedule copied from Word tables (names and numbers replaced).
const _course = '''Monday, June 05, 2017
08:00 to 09:15\tUnit 0 – Introduction\tInstructor A (555.244.0175)
09:15 to 10:30\tUnit 1 – The Fire Environment \tInstructor B  (555.395.0130)
10:30 to 12:00\tUnit 2 – Topographic Influences on Wildland Fire Behavior \tInstructor B  
12:00 to 13:00\tLUNCH\t
13:00 to 15:00\tUnit 4 – Basic Weather Processes \tInstructor C (555.740.0192\t
15:00 to 16:30\tUnit 5 – Temperature and Humidity Relationships \tInstructor C 
Tuesday, June 06, 2017
08:00 to 10:30\tUnit 6 – Atmospheric Stability \tInstructor D\t
10:30 to 12:00\tUnit 7 – Wind Systems \tInstructor D\t
12:00 to 13:00\tLUNCH\t
13:00 to 15:00\tUpper Air Observations demonstration\tInstructor D / Instructor C
15:00 to 16:30\tUnit 9 – Observing the Weather Review (Field Exercises with Units 4-7)\t Instructor E  (555.206.0143)
Wednesday, June 07, 2017
08:00 to 09:30\tUnit 3 – Fuels\tInstructor F  (555.304.0177)
09:30 to 10:45\tUnit 8 – Keeping Current with the Weather\tInstructor E  
10:45 to 12:00\tUnit 10 – Fuel Moisture\tInstructor G  (555.766.0125)
12:00 to 13:00\tLUNCH\t
13:00 to 14:30\tUnit 10 – Fuel Moisture (cont’d)\tInstructor G  
14:30 to 16:30\tUnit 11 – Extreme Fire Behavior \tInstructor F
Thursday, June 08, 2017
08:00 to 12:00\tUnit 12 – Gauging Fire Behavior and Guiding Fireline Decisions using CFFDRS\tInstructor A
12:00 to 13:00\tLUNCH\t
13:00 to 14:30\tUnit 12 – Gauging Fire Behavior and Guiding Fireline Decisions using CFFDRS (cont.)\tInstructor A
14:30 to 16:30\tFinal Exam (Lead Instructor)\tInstructor A / Instructor H
''';
