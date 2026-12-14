import sys, datetime
import xlsxwriter

VBA_BIN, OUT = sys.argv[1], sys.argv[2]

wb = xlsxwriter.Workbook(OUT)
wb.set_vba_name('ThisWorkbook')
wb.add_vba_project(VBA_BIN)
wb.set_properties({'title': 'IMT Scenario Clock', 'subject': 'Exercise scenario clock, stopwatch and countdown timers'})

# ---------------------------------------------------------------- palette
BG, PANEL, PANEL_HDR, CLOCK_PANEL = '#0A1628', '#13243B', '#1C3556', '#0F1F35'
WHITE, MUTED, LIGHT, AMBER, GREEN, IDLE, INK = '#FFFFFF', '#8FA3BF', '#C9D6E8', '#F2A900', '#2EA043', '#344863', '#0A1628'
FONT = 'Arial'

def F(**kw):
    base = {'font_name': FONT, 'bg_color': BG, 'font_color': WHITE, 'valign': 'vcenter', 'num_format': '@'}
    base.update(kw)
    return wb.add_format(base)

bg = F()

clock = wb.add_worksheet('Clock'); clock.set_vba_name('Sheet1')
setup = wb.add_worksheet('Setup'); setup.set_vba_name('Sheet2')
eng = wb.add_worksheet('Engine'); eng.set_vba_name('Sheet3')

# ================================================================ SETUP
S = {'font_name': FONT, 'valign': 'vcenter'}
s_title = wb.add_format({**S, 'bold': True, 'font_size': 18, 'font_color': INK})
s_sub = wb.add_format({**S, 'font_size': 10, 'font_color': '#4A5A70', 'italic': True})
s_sec = wb.add_format({**S, 'bold': True, 'font_size': 11, 'font_color': WHITE, 'bg_color': '#1C3556', 'indent': 1})
s_lbl = wb.add_format({**S, 'font_size': 10, 'bold': True, 'font_color': INK, 'indent': 1, 'bottom': 1, 'bottom_color': '#D5DCE6'})
inp = {**S, 'font_size': 11, 'font_color': '#0000FF', 'bg_color': '#FFF5CC', 'border': 1, 'border_color': '#C9B458', 'indent': 1}
s_in = wb.add_format(inp)
s_in_date = wb.add_format({**inp, 'num_format': 'dd mmm yyyy', 'align': 'left'})
s_in_time = wb.add_format({**inp, 'num_format': 'hh:mm', 'align': 'left'})
s_in_num = wb.add_format({**inp, 'num_format': 'General', 'align': 'left'})
s_note = wb.add_format({**S, 'font_size': 9, 'font_color': '#4A5A70', 'text_wrap': True, 'indent': 1, 'bottom': 1, 'bottom_color': '#D5DCE6'})
s_body = wb.add_format({**S, 'font_size': 10, 'font_color': INK, 'text_wrap': True, 'valign': 'top', 'indent': 1})
s_key = wb.add_format({**S, 'font_size': 10, 'bold': True, 'font_color': INK, 'valign': 'top', 'indent': 1})

setup.hide_gridlines(2)
setup.set_column('A:A', 2)
setup.set_column('B:B', 32)
setup.set_column('C:C', 58)
setup.set_column('D:D', 62)
setup.set_column('E:E', 6)
setup.set_row(1, 30)
setup.write('B2', 'SCENARIO CLOCK  —  SETUP', s_title)
setup.write('B3', 'Edit the yellow cells. The Clock sheet picks up changes within a second, even while the clock is running.', s_sub)

names = {}
row = 4
def section(title):
    global row
    row += 1
    setup.merge_range(row, 1, row, 3, title, s_sec)
    setup.set_row(row, 22)
    row += 1

def field(name, label, value, fmt, note):
    global row
    setup.set_row(row, 24)
    setup.write(row, 1, label, s_lbl)
    if isinstance(value, datetime.datetime):
        setup.write_datetime(row, 2, value, fmt)
    else:
        setup.write(row, 2, value, fmt)
    setup.write(row, 3, note, s_note)
    wb.define_name(name, f"=Setup!$C${row + 1}")
    names[name] = row
    row += 1

section('DISPLAY TEXT')
field('sBanner', 'Banner text', 'EXERCISE  ·  EXERCISE  ·  NO ACTUAL CONFETTI WAS HARMED', s_in, 'Amber strip across the top of the clock. Clear it to show a plain bar.')
field('sTitle', 'Course / exercise title', "NEW YEAR'S EVE IMT  —  FUNCTIONAL PARTY EXERCISE", s_in, 'Large heading. Example value — replace with your course name.')
field('sIncident', 'Incident name', 'GREAT CONFETTI COMPLEX', s_in, 'Example value. Shown under the title.')
field('sOpPeriod', 'Operational period', 'OPERATIONAL PERIOD 1  ·  1800–0100', s_in, 'Free text shown next to the incident name.')
field('sTZ', 'Local time zone label', 'CST', s_in, 'Label for the real-world clock (e.g. CST, CDT, MST).')
field('sAutoSync', 'Sync with USNO on open', 'Yes', s_in, 'Yes / No. Checks this PC against the US Naval Observatory master clock when the workbook opens.')

section('SCENARIO CLOCK')
field('sStartDate', 'Scenario start date', datetime.datetime(2026, 12, 31), s_in_date, 'Date the scenario begins. SCENARIO DAY counts from here.')
field('sStartTime', 'Scenario start time (24 h)', datetime.datetime(1899, 12, 31, 18, 0), s_in_time, 'Time the clock shows after RESET. Type 06:00, 18:30, etc.')
field('sSpeed', 'Clock speed (× real time)', 1, s_in_num, '1 = real time. 2 = scenario runs twice as fast, 0.5 = half speed. Safe to change mid-run; the clock does not jump.')

section('THEME (HEX COLOURS)')
theme = [('sThBg', 'Background', '#0A1628'), ('sThPanel', 'Panels', '#13243B'),
         ('sThHeader', 'Panel headers', '#1C3556'), ('sThAccent', 'Accent (banner, date, highlights)', '#F2A900'),
         ('sThText', 'Text', '#FFFFFF'), ('sThMuted', 'Secondary text', '#8FA3BF')]
for i, (nm, label, hexv) in enumerate(theme):
    field(nm, label, hexv, s_in, 'Hex colour such as #0A1628. Blank or invalid = default. Coach phones get the theme in the QR code.' if i == 0 else '')
    setup.write(names[nm], 4, '', wb.add_format({'bg_color': hexv, 'border': 1, 'border_color': '#C9CED6'}))

section('COUNTDOWN TIMERS')
timers = [('SNACK TABLE RESUPPLY', 30), ('KAZOO ACCOUNTABILITY CHECK', 45), ('SPARKLING CIDER BRIEFING', 30)]
for i, (lbl, mins) in enumerate(timers, 1):
    field(f'sT{i}Label', f'Timer {i} label', lbl, s_in, 'Panel heading on the clock.' if i == 1 else '')
    field(f'sT{i}Min', f'Timer {i} duration (minutes)', mins, s_in_num, 'Decimals allowed: 1.5 = 1 min 30 s. A running timer picks up a new duration when it is RESET.' if i == 1 else '')
field('sWarnMin', 'Warning threshold (minutes)', 5, s_in_num, 'Timer turns amber when this much time is left.')
field('sFlash', 'Flash when a timer expires', 'Yes', s_in, 'Yes / No. Expired timers count overtime in red (+MM:SS).')
field('sShowQR', 'Show join QR code', 'Yes', s_in, 'Yes / No. Coaches scan it with JOIN in the IMT Scenario Clock app to follow this clock.')
field('sJoinUrl', 'Join link (web version address)', '', s_in, 'Optional, e.g. https://yoursite.org/scenario-clock/ . The QR becomes a link, so phones without the app can join with their own camera app.')

setup.data_validation(names['sSpeed'], 2, names['sSpeed'], 2, {'validate': 'decimal', 'criteria': 'between', 'minimum': 0.01, 'maximum': 1440, 'error_message': 'Enter a speed greater than 0 (1 = real time).'})
for i in (1, 2, 3):
    r = names[f'sT{i}Min']
    setup.data_validation(r, 2, r, 2, {'validate': 'decimal', 'criteria': 'between', 'minimum': 0.01, 'maximum': 10000, 'error_message': 'Enter the duration in minutes (greater than 0).'})
setup.data_validation(names['sWarnMin'], 2, names['sWarnMin'], 2, {'validate': 'decimal', 'criteria': '>=', 'value': 0})
setup.data_validation(names['sFlash'], 2, names['sFlash'], 2, {'validate': 'list', 'source': ['Yes', 'No']})
setup.data_validation(names['sShowQR'], 2, names['sShowQR'], 2, {'validate': 'list', 'source': ['Yes', 'No']})
setup.data_validation(names['sAutoSync'], 2, names['sAutoSync'], 2, {'validate': 'list', 'source': ['Yes', 'No']})
setup.data_validation(names['sStartDate'], 2, names['sStartDate'], 2, {'validate': 'date', 'criteria': '>', 'value': datetime.date(1990, 1, 1), 'error_message': 'Enter a date, e.g. 14 Aug 2026.'})

section('HOW TO USE')
howto = [
    ('Enable macros', 'The clock runs on macros. If Excel shows a yellow or red security bar, close the file, right-click it in File Explorer > Properties > tick Unblock > OK, then reopen and click Enable Content.'),
    ('Scenario clock', 'START / PAUSE / RESET on the Clock sheet. -15 / +15 / +60 MIN jump the scenario forward or back. NOW sets it to the current local time and runs it at real time (1x), for timing a real session or room change. SET TIME takes 2330 (today in scenario) or 2027-01-01 0030.'),
    ('Stopwatch', 'START / STOP toggles; RESET clears it to 00:00:00.'),
    ('Countdown timers', 'START / PAUSE toggles; RESET reloads the duration; SET changes the label and minutes. A timer turns amber at the warning threshold, then red and counts overtime.'),
    ('Big screen', 'PRESENTATION MODE (or Ctrl+Shift+P) goes full screen and zooms the clock to fit; the facilitator buttons sit below the visible area. Ctrl+Shift+P again to exit.'),
    ('Keyboard', 'Ctrl+Shift+S  scenario start/pause    ·    Ctrl+Shift+W  stopwatch    ·    Ctrl+Shift+P  presentation mode'),
    ('USNO time sync', 'SYNC USNO TIME queries the US Naval Observatory NTP servers (tick/tock.usno.navy.mil, then the Colorado Springs alternates) and corrects the LOCAL TIME display to UTC(USNO). The footer shows when it last synced. Running clocks and timers are not disturbed. Needs outbound UDP port 123; some agency networks block it.'),
    ('Coach devices', 'The QR code beside the scenario clock lets coaches follow this clock in the IMT Scenario Clock phone app: tap JOIN and scan it. Their phones then show the same scenario clock, stopwatch and timers and sound the same alarms. The version under the code (v12 · 1032) goes up whenever something changes; coaches rescan when their screen shows an older version. Click the code to enlarge it.'),
    ('Theme', 'Change the six hex colours under THEME (e.g. #0B3D2E). The clock repaints within a second, and phones that scan the join code take the same colours. Warning amber, running green and expired red stay fixed so alarms always look the same.'),
    ('Two screens', 'For a projector on an extended display: View > New Window, drag the new window to the projector, maximise it and use View > Zoom to Selection on A1:U15. Run the buttons from the laptop window.'),
    ('If the clock stops', 'Clicking any button restarts the one-second ticker. Times are calculated from the computer clock, so a pause in screen updates never loses time.'),
    ('Support', 'Questions or problems: support@droppointone.com'),
]
for k, v in howto:
    setup.write(row, 1, k, s_key)
    setup.merge_range(row, 2, row, 3, v, s_body)
    setup.set_row(row, 32)
    row += 1

# ================================================================ ENGINE (hidden state)
e_hdr = wb.add_format({'font_name': FONT, 'bold': True})
e_num = wb.add_format({'font_name': FONT, 'num_format': '0.000000000'})
eng.write('A1', 'Clock engine state — maintained by macros. Do not edit.', e_hdr)
start_dt = datetime.datetime(2026, 12, 31, 18, 0)
start_serial = (start_dt - datetime.datetime(1899, 12, 30)).total_seconds() / 86400
estate = [('eScnRun', False), ('eScnBase', start_serial), ('eScnBaseReal', 0), ('eScnSpeed', 1),
          ('eSwRun', False), ('eSwStart', 0), ('eSwAccum', 0),
          ('eSession', ''), ('eRev', 0), ('eRevIssued', 0), ('eSnapSig', ''),
          ('eTimeOffset', 0), ('eSyncAt', 0), ('eSyncServer', ''), ('eSyncRtt', 0)]
for i, (_, mins) in enumerate(timers, 1):
    estate += [(f'eT{i}Run', False), (f'eT{i}End', 0), (f'eT{i}Rem', mins / 1440), (f'eT{i}State', 'READY')]
for r, (nm, val) in enumerate(estate, 2):
    eng.write(r - 1, 0, nm)
    if isinstance(val, bool):
        eng.write_boolean(r - 1, 1, val)
    elif isinstance(val, str):
        eng.write_string(r - 1, 1, val)
    else:
        eng.write_number(r - 1, 1, val, e_num)
    wb.define_name(nm, f"=Engine!$B${r}")
eng.set_column('A:A', 16); eng.set_column('B:B', 22)
eng.hide()

# ================================================================ CLOCK
clock.hide_gridlines(2)
clock.hide_row_col_headers()
clock.set_zoom(60)
clock.activate()
clock.set_first_sheet()

PANEL_W = 12
widths = {'A': 3, 'F': 2.5, 'K': 2.5, 'P': 2.5, 'U': 3}
for col in 'ABCDEFGHIJKLMNOPQRSTU':
    clock.set_column(f'{col}:{col}', widths.get(col, PANEL_W), bg)
clock.set_column('V:XFD', 9, bg)

heights = {0: 12, 1: 24, 2: 14, 3: 50, 4: 24, 5: 12, 6: 30, 7: 210, 8: 40, 9: 22, 10: 28, 11: 100, 12: 30, 13: 10, 14: 28, 15: 45, 16: 45}
for r in range(0, 40):
    clock.set_row(r, heights.get(r, 15), bg)

# banner
clock.merge_range('B2:T2', '', F(bold=True, font_size=13, font_color=INK, bg_color=AMBER, align='center'))
clock.write_formula('B2', '=IF(LEN(sBanner)=0," ",sBanner)', F(bold=True, font_size=13, font_color=INK, bg_color=AMBER, align='center'), 'EXERCISE  ·  EXERCISE  ·  NO ACTUAL CONFETTI WAS HARMED')

# title rows
clock.merge_range('B4:N4', '', F(bold=True, font_size=26))
clock.write_formula('B4', '=sTitle', F(bold=True, font_size=26), "NEW YEAR'S EVE IMT  —  FUNCTIONAL PARTY EXERCISE")
clock.merge_range('O4:T4', 'LOCAL TIME   07:32:15  CST', F(bold=True, font_size=16, font_color=LIGHT, align='right'))
sub_fmt = F(font_size=15, font_color=MUTED, bottom=2, bottom_color=AMBER)
clock.merge_range('B5:T5', '', sub_fmt)
clock.write_formula('B5', '=UPPER(sIncident)&"     |     "&UPPER(sOpPeriod)', sub_fmt, 'GREAT CONFETTI COMPLEX     |     OPERATIONAL PERIOD 1  ·  1800–0100')

# scenario clock panel (rows 7-9)
clock.merge_range('B7:F7', 'SCENARIO TIME', F(bold=True, font_size=15, font_color=MUTED, bg_color=CLOCK_PANEL, indent=1))
clock.write('G7', '', F(bg_color=CLOCK_PANEL))
clock.merge_range('H7:J7', 'REAL TIME  1×', F(bold=True, font_size=12, bg_color=IDLE, align='center'))
clock.write('K7', '', F(bg_color=CLOCK_PANEL))
clock.merge_range('L7:O7', 'II  PAUSED', F(bold=True, font_size=13, font_color=INK, bg_color=AMBER, align='center'))
clock.merge_range('B8:O8', '18:00:00', F(bold=True, font_size=160, bg_color=CLOCK_PANEL, align='center'))
clock.merge_range('B9:O9', 'THURSDAY  31 DECEMBER 2026     ·     SCENARIO DAY 1', F(bold=True, font_size=18, font_color=AMBER, bg_color=CLOCK_PANEL, align='center'))
# join QR panel (picture placed by the ShareQR macro)
clock.merge_range('Q7:T7', 'SCAN TO JOIN', F(bold=True, font_size=13, bg_color=PANEL_HDR, align='center'))
clock.merge_range('Q8:T8', '', F(bg_color=PANEL))
clock.merge_range('Q9:T9', 'v1  ·  0000', F(bold=True, font_size=14, font_color=AMBER, bg_color=PANEL, align='center'))
wb.define_name('dQrTitle', '=Clock!$Q$7:$T$7')
wb.define_name('dQrArea', '=Clock!$Q$8:$T$8')
wb.define_name('dQrCaption', '=Clock!$Q$9:$T$9')

# four panels (rows 11-14)
panels = [('B', 'E', 'Sw', None), ('G', 'J', 'T1', 1), ('L', 'O', 'T2', 2), ('Q', 'T', 'T3', 3)]
cols = 'ABCDEFGHIJKLMNOPQRSTU'
hdr_fmt = F(bold=True, font_size=14, bg_color=PANEL_HDR, align='center')
time_fmt_live = F(bold=True, font_size=58, font_color=MUTED, bg_color=PANEL, align='center')
pad = F(bg_color=PANEL)
pill_idle = F(bold=True, font_size=12, bg_color=IDLE, align='center')
for c1, c2, key, ti in panels:
    i1, i2 = cols.index(c1), cols.index(c2)
    inner1, inner2 = cols[i1 + 1], cols[i2 - 1]
    if ti is None:
        clock.merge_range(f'{c1}11:{c2}11', 'STOPWATCH', hdr_fmt)
        clock.merge_range(f'{c1}12:{c2}12', '00:00:00', time_fmt_live)
    else:
        clock.merge_range(f'{c1}11:{c2}11', '', hdr_fmt)
        clock.write_formula(f'{c1}11', f'=UPPER(sT{ti}Label)', hdr_fmt, timers[ti - 1][0])
        clock.merge_range(f'{c1}12:{c2}12', f'{timers[ti-1][1]:02d}:00', time_fmt_live)
    clock.write(f'{c1}13', '', pad); clock.write(f'{c2}13', '', pad)
    clock.merge_range(f'{inner1}13:{inner2}13', 'READY', pill_idle)
    for c in cols[i1:i2 + 1]:
        clock.write(f'{c}14', '', pad)
    wb.define_name(f'd{key}Time', f"=Clock!${c1}$12:${c2}$12")
    wb.define_name(f'd{key}Status', f"=Clock!${inner1}$13:${inner2}$13")

# footer
foot = F(font_size=10, font_color=MUTED)
clock.merge_range('B15:N15', '', foot)
clock.write_formula('B15', '="SCENARIO START  "&UPPER(TEXT(sStartDate,"dd mmm yyyy"))&"  "&TEXT(sStartTime,"hhmm")&"     ·     TIMER WARNING AT "&sWarnMin&" MIN"', foot, 'SCENARIO START  31 DEC 2026  1800     ·     TIMER WARNING AT 5 MIN')
clock.merge_range('O15:T15', 'PC CLOCK  \u00b7  NOT SYNCED TO USNO', F(bold=True, font_size=10, font_color=MUTED, align='right'))
wb.define_name('dSync', '=Clock!$O$15:$T$15')

wb.define_name('dScnTime', '=Clock!$B$8:$O$8')
wb.define_name('dScnDate', '=Clock!$B$9:$O$9')
wb.define_name('dScnStatus', '=Clock!$L$7:$O$7')
wb.define_name('dSpeed', '=Clock!$H$7:$J$7')
wb.define_name('dLocal', '=Clock!$O$4:$T$4')

# ---------------------------------------------------------------- facilitator controls
ctl_hdr = F(bold=True, font_size=11, font_color=AMBER, top=1, top_color=IDLE)
ctl_lbl = F(bold=True, font_size=9, font_color=MUTED)
for c in cols[1:20]:
    clock.write(f'{c}18', '', ctl_hdr)
clock.write('B18', 'FACILITATOR CONTROLS', ctl_hdr)
clock.write('H18', 'Not shown in presentation mode', F(italic=True, font_size=9, font_color=MUTED, top=1, top_color=IDLE))
clock.set_row(17, 26, bg)

def px(col_letter):
    w = widths.get(col_letter, PANEL_W)
    return int(w * 7 + 5)

def x_of(col_letter):
    return sum(px(c) for c in cols[:cols.index(col_letter)])

# Row 20: scenario controls
clock.write('B20', 'SCENARIO CLOCK', ctl_lbl)
clock.set_row(19, 18, bg); clock.set_row(20, 34, bg)
scn_buttons = [('START', 'ScenarioStart'), ('PAUSE', 'ScenarioPause'), ('RESET', 'ScenarioReset'),
               ('- 15 MIN', 'ScenarioMinus15'), ('+ 15 MIN', 'ScenarioPlus15'), ('+ 60 MIN', 'ScenarioPlus60'),
               ('NOW', 'ScenarioNow'), ('SET TIME...', 'ScenarioSetTime')]
x0 = x_of('B'); total = x_of('U') - x0
bw, gap = 112, 8
for k, (cap, mac) in enumerate(scn_buttons):
    clock.insert_button('A21', {'macro': f'ClockEngine.{mac}', 'caption': cap, 'width': bw, 'height': 36,
                                'x_offset': x0 + k * (bw + gap), 'y_offset': 4})
k = len(scn_buttons)
clock.insert_button('A21', {'macro': 'ClockEngine.SyncUSNO', 'caption': 'SYNC USNO TIME', 'width': 150, 'height': 36,
                            'x_offset': x0 + k * (bw + gap) + 24, 'y_offset': 4})
clock.insert_button('A21', {'macro': 'ClockEngine.EnterPresentation', 'caption': 'PRESENTATION MODE', 'width': 170, 'height': 36,
                            'x_offset': x0 + total - 170 - 120 - gap, 'y_offset': 4})
clock.insert_button('A21', {'macro': 'ClockEngine.ResetAll', 'caption': 'RESET ALL', 'width': 120, 'height': 36,
                            'x_offset': x0 + total - 120, 'y_offset': 4})

# Row 23: per-panel controls
clock.set_row(22, 18, bg); clock.set_row(23, 34, bg)
for c1, c2, key, ti in panels:
    px0 = x_of(c1); pw = x_of(cols[cols.index(c2) + 1]) - px0
    clock.write(f'{c1}23', 'STOPWATCH' if ti is None else f'TIMER {ti}', ctl_lbl)
    if ti is None:
        btns = [('START / STOP', 'StopwatchStartStop'), ('RESET', 'StopwatchReset')]
    else:
        btns = [('START / PAUSE', f'Timer{ti}StartPause'), ('RESET', f'Timer{ti}Reset'), ('SET...', f'Timer{ti}Set')]
    n = len(btns); g = 6
    w = (pw - g * (n - 1)) // n
    for j, (cap, mac) in enumerate(btns):
        clock.insert_button('A24', {'macro': f'ClockEngine.{mac}', 'caption': cap, 'width': w, 'height': 36,
                                    'x_offset': px0 + j * (w + g), 'y_offset': 4})

# Row 27: sharing controls
clock.set_row(25, 18, bg); clock.set_row(26, 34, bg)
clock.write('B26', 'COACH SHARING (QR)', ctl_lbl)
clock.insert_button('A27', {'macro': 'ShareQR.ToggleBigQr', 'caption': 'SHOW / HIDE BIG QR', 'width': 180, 'height': 36,
                            'x_offset': x0, 'y_offset': 4})
clock.insert_button('A27', {'macro': 'ShareQR.NewShareSession', 'caption': 'NEW SHARING SESSION', 'width': 180, 'height': 36,
                            'x_offset': x0 + 188, 'y_offset': 4})
clock.write('B30', 'Durations, labels, start time and clock speed are set on the Setup sheet.', F(italic=True, font_size=9, font_color=MUTED))
clock.set_selection('A1')
clock.set_landscape(); clock.set_paper(1); clock.fit_to_pages(1, 1); clock.print_area('A1:U15'); clock.center_horizontally()
clock.set_margins(0.25, 0.25, 0.25, 0.25)
setup.fit_to_pages(1, 0); setup.set_landscape()

wb.close()
print('wrote', OUT)
