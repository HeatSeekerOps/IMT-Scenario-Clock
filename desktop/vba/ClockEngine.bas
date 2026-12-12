Attribute VB_Name = "ClockEngine"
'==========================================================================
' IMT SCENARIO CLOCK - Clock Engine
' Drives the scenario clock, stopwatch and countdown timers.
' All state lives on the hidden "Engine" sheet so it survives a save.
' Keyboard shortcuts (registered when the workbook opens):
'   Ctrl+Shift+P  Presentation mode on/off
'   Ctrl+Shift+S  Scenario clock start / pause
'   Ctrl+Shift+W  Stopwatch start / stop
'   Ctrl+Shift+1  Timer 1 start / pause  (2 and 3 likewise)
'==========================================================================
Option Explicit

Private mNextTick As Date
Private mTickScheduled As Boolean
Private mFlashOn As Boolean
Private mPresenting As Boolean

' ---- theme: 0 background, 1 panel, 2 panel header, 3 accent, 4 text, 5 secondary text
Private mTh(0 To 5) As Long
Private mThemeLoaded As Boolean
Private mThemeSig As String
Private Const THEME_NAMES As String = "sThBg,sThPanel,sThHeader,sThAccent,sThText,sThMuted"
Private Const THEME_DEFAULTS As String = "0A1628,13243B,1C3556,F2A900,FFFFFF,8FA3BF"

Private Const NUM_TIMERS As Long = 3
Private Const NTP_EPOCH_1601 As Double = 9435484800#   ' seconds from 1601-01-01 to 1900-01-01

' ---- Windows API: sockets for NTP, precise UTC clock ----
Private Declare PtrSafe Function WSAStartup Lib "ws2_32.dll" (ByVal wVersionRequested As Integer, ByRef lpWSAData As Any) As Long
Private Declare PtrSafe Function WSACleanup Lib "ws2_32.dll" () As Long
Private Declare PtrSafe Function ws_socket Lib "ws2_32.dll" Alias "socket" (ByVal af As Long, ByVal stype As Long, ByVal protocol As Long) As LongPtr
Private Declare PtrSafe Function closesocket Lib "ws2_32.dll" (ByVal s As LongPtr) As Long
Private Declare PtrSafe Function ws_sendto Lib "ws2_32.dll" Alias "sendto" (ByVal s As LongPtr, ByRef buf As Any, ByVal buflen As Long, ByVal flags As Long, ByRef toaddr As Any, ByVal tolen As Long) As Long
Private Declare PtrSafe Function ws_recv Lib "ws2_32.dll" Alias "recv" (ByVal s As LongPtr, ByRef buf As Any, ByVal buflen As Long, ByVal flags As Long) As Long
Private Declare PtrSafe Function setsockopt Lib "ws2_32.dll" (ByVal s As LongPtr, ByVal level As Long, ByVal optname As Long, ByRef optval As Any, ByVal optlen As Long) As Long
Private Declare PtrSafe Function gethostbyname Lib "ws2_32.dll" (ByVal hostname As String) As LongPtr
Private Declare PtrSafe Sub CopyMemory Lib "kernel32" Alias "RtlMoveMemory" (ByRef Destination As Any, ByRef Source As Any, ByVal Length As LongPtr)
Private Declare PtrSafe Sub GetSystemTimePreciseAsFileTime Lib "kernel32" (ByRef lpSystemTimeAsFileTime As Currency)
Private Const DISPLAY_AREA As String = "A1:U15"

Private Function Proc(ByVal nm As String) As String
    Proc = "'" & ThisWorkbook.Name & "'!ClockEngine." & nm
End Function

' ---- colours (BGR via RGB()) ----
Private Function cGreen() As Long
    cGreen = RGB(46, 160, 67)
End Function
Private Function cAmber() As Long
    cAmber = RGB(242, 169, 0)
End Function
Private Function cRed() As Long
    cRed = RGB(218, 54, 51)
End Function
Private Function cIdle() As Long
    ' idle pill: panel header nudged toward the text colour
    LoadTheme
    cIdle = MixColor(mTh(2), mTh(4), 0.12)
End Function
Private Function cWhite() As Long
    ' themed text colour
    LoadTheme
    cWhite = mTh(4)
End Function
Private Function cPure() As Long
    ' white text on the fixed status colours (green, red)
    cPure = RGB(255, 255, 255)
End Function
Private Function cMuted() As Long
    LoadTheme
    cMuted = mTh(5)
End Function
Private Function cInk() As Long
    cInk = RGB(10, 22, 40)
End Function

'--------------------------------------------------------------------------
' Theme (hex colours on the Setup sheet)
'--------------------------------------------------------------------------
Private Function NormHex(ByVal v As Variant) As String
    ' "#0a1628" / "0A1628" -> "0A1628"; anything else -> ""
    Dim s As String, i As Long
    s = UCase$(Trim$(CStr(v)))
    If Left$(s, 1) = "#" Then s = Mid$(s, 2)
    If Len(s) <> 6 Then Exit Function
    For i = 1 To 6
        If InStr("0123456789ABCDEF", Mid$(s, i, 1)) = 0 Then Exit Function
    Next i
    NormHex = s
End Function

Private Function HexColor(ByVal hex6 As String) As Long
    HexColor = RGB(CLng("&H" & Mid$(hex6, 1, 2)), CLng("&H" & Mid$(hex6, 3, 2)), CLng("&H" & Mid$(hex6, 5, 2)))
End Function

Private Function MixColor(ByVal c1 As Long, ByVal c2 As Long, ByVal t As Double) As Long
    Dim r1 As Long, g1 As Long, b1 As Long, r2 As Long, g2 As Long, b2 As Long
    r1 = c1 And &HFF&: g1 = (c1 \ 256) And &HFF&: b1 = (c1 \ 65536) And &HFF&
    r2 = c2 And &HFF&: g2 = (c2 \ 256) And &HFF&: b2 = (c2 \ 65536) And &HFF&
    MixColor = RGB(r1 + (r2 - r1) * t, g1 + (g2 - g1) * t, b1 + (b2 - b1) * t)
End Function

Private Function InkOn(ByVal c As Long) As Long
    ' dark or white text, whichever reads on colour c
    Dim lum As Double
    lum = (0.299 * (c And &HFF&) + 0.587 * ((c \ 256) And &HFF&) + 0.114 * ((c \ 65536) And &HFF&)) / 255#
    If lum > 0.55 Then InkOn = RGB(10, 22, 40) Else InkOn = RGB(255, 255, 255)
End Function

' Hex values in effect (Setup value if valid, else default).
Public Function ThemeHex(ByVal i As Long) As String
    Dim nm As String, h As String
    nm = Split(THEME_NAMES, ",")(i)
    On Error Resume Next
    h = NormHex(E(nm).Value)
    On Error GoTo 0
    If h = "" Then h = Split(THEME_DEFAULTS, ",")(i)
    ThemeHex = h
End Function

' JSON array for the join QR code, or "" when the default theme is in use.
Public Function ThemeJson() As String
    Dim i As Long, s As String, custom As Boolean
    For i = 0 To 5
        If ThemeHex(i) <> Split(THEME_DEFAULTS, ",")(i) Then custom = True
        s = s & IIf(i > 0, ",", "") & """" & ThemeHex(i) & """"
    Next i
    If custom Then ThemeJson = "[" & s & "]"
End Function

Private Function ThemeSignature() As String
    Dim i As Long
    For i = 0 To 5
        ThemeSignature = ThemeSignature & ThemeHex(i)
    Next i
End Function

Private Sub LoadTheme()
    Dim i As Long
    If mThemeLoaded Then Exit Sub
    For i = 0 To 5
        mTh(i) = HexColor(ThemeHex(i))
    Next i
    mThemeLoaded = True
End Sub

' Repaints the static parts of the Clock sheet when the theme changes.
Public Sub ApplyTheme()
    Dim ws As Worksheet, sig As String, bg As Long, panel As Long, hdr As Long
    Dim acc As Long, txt As Long, mut As Long, clockPanel As Long, i As Long, col As Variant
    On Error Resume Next
    sig = ThemeSignature()
    If sig = mThemeSig Then Exit Sub
    mThemeLoaded = False
    LoadTheme
    bg = mTh(0): panel = mTh(1): hdr = mTh(2): acc = mTh(3): txt = mTh(4): mut = mTh(5)
    clockPanel = MixColor(bg, panel, 0.5)
    Set ws = ThisWorkbook.Worksheets("Clock")
    Application.ScreenUpdating = False

    ws.Range("A1:AZ60").Interior.Color = bg
    With ws.Range("B2:T2")                                   ' banner
        .Interior.Color = acc
        .Font.Color = InkOn(acc)
    End With
    ws.Range("B4:N4").Font.Color = txt                        ' title
    E("dLocal").Font.Color = txt
    ws.Range("B5:T5").Font.Color = mut                        ' incident / op period
    ws.Range("B5:T5").Borders(9).Color = acc                  ' xlEdgeBottom

    With ws.Range("B7:O9")                                    ' scenario clock panel
        .Interior.Color = clockPanel
    End With
    ws.Range("B7:F7").Font.Color = mut
    E("dScnTime").Font.Color = txt
    E("dScnDate").Font.Color = acc

    With E("dQrTitle")                                        ' QR panel
        .Interior.Color = hdr
        .Font.Color = txt
    End With
    ws.Range("Q8:T9").Interior.Color = panel
    E("dQrCaption").Font.Color = acc

    For Each col In Array("B:E", "G:J", "L:O", "Q:T")        ' stopwatch and timer panels
        With ws.Range(Split(col, ":")(0) & "11:" & Split(col, ":")(1) & "11")
            .Interior.Color = hdr
            .Font.Color = txt
        End With
        ws.Range(Split(col, ":")(0) & "12:" & Split(col, ":")(1) & "14").Interior.Color = panel
    Next col

    ws.Range("B15:N15").Font.Color = mut                      ' footer
    With ws.Range("B18:T18")                                  ' facilitator controls
        .Font.Color = acc
        .Borders(8).Color = cIdle()                           ' xlEdgeTop
    End With
    ws.Range("H18").Font.Color = mut
    ws.Range("B20,B23,B26,B30").Font.Color = mut

    ' swatches next to the hex fields on the Setup sheet
    For i = 0 To 5
        E(Split(THEME_NAMES, ",")(i)).Offset(0, 2).Interior.Color = mTh(i)
    Next i

    Application.ScreenUpdating = True
    mThemeSig = sig
End Sub

'--------------------------------------------------------------------------
' Workbook open / close
'--------------------------------------------------------------------------
Public Sub Auto_Open()
    On Error Resume Next
    Application.OnKey "^+P", Proc("TogglePresentation")
    Application.OnKey "^+S", Proc("ScenarioStartPause")
    Application.OnKey "^+W", Proc("StopwatchStartStop")
    Application.OnKey "^+1", Proc("Timer1StartPause")
    Application.OnKey "^+2", Proc("Timer2StartPause")
    Application.OnKey "^+3", Proc("Timer3StartPause")
    If NumOr(E("eScnBase").Value, 0) < 1 Then ScenarioReset
    ' a saved offset may be stale (the PC may have corrected itself since)
    ApplyOffset 0
    E("eSyncServer").Value = ""
    If UCase$(Left$(Trim$(CStr(E("sAutoSync").Value)), 1)) <> "N" Then
        Application.OnTime Now + TimeSerial(0, 0, 2), Proc("AutoSync")
    End If
    StartTicker
    RefreshDisplay
End Sub

Public Sub Auto_Close()
    On Error Resume Next
    StopTicker
    If mPresenting Then ExitPresentation
    Application.OnKey "^+P"
    Application.OnKey "^+S"
    Application.OnKey "^+W"
    Application.OnKey "^+1"
    Application.OnKey "^+2"
    Application.OnKey "^+3"
End Sub

'--------------------------------------------------------------------------
' Ticker
'--------------------------------------------------------------------------
Public Sub StartTicker()
    If mTickScheduled Then Exit Sub
    ScheduleNext
End Sub

Public Sub StopTicker()
    On Error Resume Next
    If mTickScheduled Then
        Application.OnTime EarliestTime:=mNextTick, Procedure:=Proc("Tick"), Schedule:=False
    End If
    mTickScheduled = False
End Sub

Private Sub ScheduleNext()
    On Error Resume Next
    ' land on the next whole second so the display changes crisply
    mNextTick = Int(Now * 86400# + 1.0001) / 86400#
    Application.OnTime EarliestTime:=mNextTick, Procedure:=Proc("Tick")
    mTickScheduled = (Err.Number = 0)
End Sub

Public Sub Tick()
    mTickScheduled = False
    On Error Resume Next
    mFlashOn = Not mFlashOn
    RefreshDisplay
    ScheduleNext
End Sub

'--------------------------------------------------------------------------
' Helpers
'--------------------------------------------------------------------------
Private Function E(ByVal nm As String) As Range
    Set E = ThisWorkbook.Names(nm).RefersToRange
End Function

Public Function RealNow() As Double
    ' PC date + fractional seconds, corrected by the last USNO sync offset
    RealNow = CDbl(Date) + Timer / 86400# + NumOr(E("eTimeOffset").Value, 0) / 86400#
End Function

Private Function NumOr(ByVal v As Variant, ByVal dflt As Double) As Double
    ' Excel returns date- and time-formatted cells as Date values, which
    ' IsNumeric rejects; accept them as their serial number.
    If IsEmpty(v) Then
        NumOr = dflt
    ElseIf VarType(v) = vbDate Then
        NumOr = CDbl(v)
    ElseIf IsNumeric(v) Then
        NumOr = CDbl(v)
    Else
        NumOr = dflt
    End If
End Function

Private Function IsOn(ByVal v As Variant) As Boolean
    IsOn = (UCase$(Trim$(CStr(v))) = "TRUE")
End Function

Private Function FmtDur(ByVal days As Double, ByVal alwaysHours As Boolean) As String
    Dim s As Double, h As Long, m As Long, sec As Long
    s = Int(Abs(days) * 86400# + 0.0001)
    h = Int(s / 3600)
    m = Int((s - h * 3600#) / 60)
    sec = s - h * 3600# - m * 60#
    If h > 0 Or alwaysHours Then
        FmtDur = Format$(h, "00") & ":" & Format$(m, "00") & ":" & Format$(sec, "00")
    Else
        FmtDur = Format$(m, "00") & ":" & Format$(sec, "00")
    End If
End Function

Private Sub SetText(ByVal nm As String, ByVal txt As String)
    Dim r As Range
    Set r = E(nm)
    ' Text format, so Excel does not turn "49:52" into a time (49 h 52 min).
    If r.Cells(1, 1).NumberFormat <> "@" Then r.Cells(1, 1).NumberFormat = "@"
    If CStr(r.Cells(1, 1).Value) <> txt Then r.Cells(1, 1).Value = txt
End Sub

Private Sub SetPill(ByVal nm As String, ByVal txt As String, ByVal fill As Long, ByVal ink As Long)
    Dim r As Range
    Set r = E(nm)
    If r.Cells(1, 1).NumberFormat <> "@" Then r.Cells(1, 1).NumberFormat = "@"
    If CStr(r.Cells(1, 1).Value) <> txt Then r.Cells(1, 1).Value = txt
    If r.Interior.Color <> fill Then r.Interior.Color = fill
    If r.Font.Color <> ink Then r.Font.Color = ink
End Sub

Private Sub SetInk(ByVal nm As String, ByVal ink As Long)
    Dim r As Range
    Set r = E(nm)
    If r.Font.Color <> ink Then r.Font.Color = ink
End Sub

'--------------------------------------------------------------------------
' Scenario clock
'--------------------------------------------------------------------------
Private Function SetupStart() As Double
    SetupStart = Int(NumOr(E("sStartDate").Value, CDbl(Date))) + _
                 (NumOr(E("sStartTime").Value, 0) - Int(NumOr(E("sStartTime").Value, 0)))
End Function

Private Function SetupSpeed() As Double
    SetupSpeed = NumOr(E("sSpeed").Value, 1)
    If SetupSpeed <= 0 Then SetupSpeed = 1
End Function

Public Function CurrentScenario() As Double
    Dim baseVal As Double
    baseVal = NumOr(E("eScnBase").Value, SetupStart())
    If IsOn(E("eScnRun").Value) Then
        CurrentScenario = baseVal + (RealNow() - NumOr(E("eScnBaseReal").Value, RealNow())) * NumOr(E("eScnSpeed").Value, 1)
    Else
        CurrentScenario = baseVal
    End If
End Function

Private Sub Rebase()
    ' freeze the current scenario time as the new base point
    E("eScnBase").Value = CurrentScenario()
    E("eScnBaseReal").Value = RealNow()
    E("eScnSpeed").Value = SetupSpeed()
End Sub

Public Sub ScenarioStart()
    StartTicker
    If Not IsOn(E("eScnRun").Value) Then
        E("eScnBaseReal").Value = RealNow()
        E("eScnSpeed").Value = SetupSpeed()
        E("eScnRun").Value = True
    End If
    RefreshDisplay
End Sub

Public Sub ScenarioPause()
    StartTicker
    If IsOn(E("eScnRun").Value) Then
        E("eScnBase").Value = CurrentScenario()
        E("eScnRun").Value = False
    End If
    RefreshDisplay
End Sub

Public Sub ScenarioStartPause()
    If IsOn(E("eScnRun").Value) Then ScenarioPause Else ScenarioStart
End Sub

Public Sub ScenarioReset()
    If IsOn(E("eScnRun").Value) Then
        If MsgBox("Reset the scenario clock to the start time on the Setup sheet?", _
                  vbQuestion + vbYesNo, "Reset Scenario Clock") <> vbYes Then Exit Sub
    End If
    E("eScnRun").Value = False
    E("eScnBase").Value = SetupStart()
    E("eScnBaseReal").Value = RealNow()
    E("eScnSpeed").Value = SetupSpeed()
    StartTicker
    RefreshDisplay
End Sub

Private Sub ScenarioJump(ByVal minutes As Double)
    E("eScnBase").Value = CurrentScenario() + minutes / 1440#
    E("eScnBaseReal").Value = RealNow()
    StartTicker
    RefreshDisplay
End Sub

Public Sub ScenarioPlus15()
    ScenarioJump 15
End Sub
Public Sub ScenarioMinus15()
    ScenarioJump -15
End Sub
Public Sub ScenarioPlus60()
    ScenarioJump 60
End Sub

Public Sub ScenarioNow()
    ' Use the current local time and run at real time (1x), to time a real
    ' event such as moving between rooms or sessions.
    If IsOn(E("eScnRun").Value) Then
        If MsgBox("Set the scenario clock to the current local time and run it at real time (1x)?", _
                  vbQuestion + vbYesNo, "Use Current Time") <> vbYes Then Exit Sub
    End If
    Dim nowVal As Double
    nowVal = RealNow()
    E("sSpeed").Value = 1          ' so a later PAUSE / START keeps real time
    E("eScnBase").Value = nowVal
    E("eScnBaseReal").Value = nowVal
    E("eScnSpeed").Value = 1
    E("eScnRun").Value = True
    StartTicker
    RefreshDisplay
End Sub

Public Sub ScenarioSetTime()
    Dim resp As String, t As String, newVal As Double, cur As Double
    cur = CurrentScenario()
    resp = InputBox("Enter the new scenario time." & vbCrLf & vbCrLf & _
                    "  0600  or  06:00        - time on the current scenario date" & vbCrLf & _
                    "  2026-08-15 0600        - date and time", _
                    "Set Scenario Time", Format$(CDate(cur), "hhnn"))
    resp = Trim$(resp)
    If resp = "" Then Exit Sub
    On Error GoTo BadInput
    t = Replace(resp, ":", "")
    If t Like "####" Or t Like "###" Then
        If t Like "###" Then t = "0" & t
        If CLng(Left$(t, 2)) > 23 Or CLng(Right$(t, 2)) > 59 Then GoTo BadInput
        newVal = Int(cur) + TimeSerial(CLng(Left$(t, 2)), CLng(Right$(t, 2)), 0)
    Else
        Dim parts() As String
        parts = Split(resp, " ")
        If UBound(parts) = 1 Then
            t = Replace(parts(1), ":", "")
            If t Like "####" Then
                newVal = Int(CDate(parts(0))) + TimeSerial(CLng(Left$(t, 2)), CLng(Right$(t, 2)), 0)
            Else
                newVal = CDbl(CDate(resp))
            End If
        Else
            newVal = CDbl(CDate(resp))
        End If
    End If
    E("eScnBase").Value = newVal
    E("eScnBaseReal").Value = RealNow()
    StartTicker
    RefreshDisplay
    Exit Sub
BadInput:
    MsgBox "Could not read """ & resp & """ as a time." & vbCrLf & _
           "Use 24-hour time such as 0600 or 1830.", vbExclamation, "Set Scenario Time"
End Sub

'--------------------------------------------------------------------------
' Stopwatch
'--------------------------------------------------------------------------
Private Function StopwatchElapsed() As Double
    StopwatchElapsed = NumOr(E("eSwAccum").Value, 0)
    If IsOn(E("eSwRun").Value) Then
        StopwatchElapsed = StopwatchElapsed + (RealNow() - NumOr(E("eSwStart").Value, RealNow()))
    End If
End Function

Public Sub StopwatchStartStop()
    StartTicker
    If IsOn(E("eSwRun").Value) Then
        E("eSwAccum").Value = StopwatchElapsed()
        E("eSwRun").Value = False
    Else
        E("eSwStart").Value = RealNow()
        E("eSwRun").Value = True
    End If
    RefreshDisplay
End Sub

Public Sub StopwatchReset()
    E("eSwRun").Value = False
    E("eSwAccum").Value = 0
    E("eSwStart").Value = 0
    StartTicker
    RefreshDisplay
End Sub

'--------------------------------------------------------------------------
' Countdown timers
'--------------------------------------------------------------------------
Private Function TimerDuration(ByVal i As Long) As Double
    TimerDuration = NumOr(E("sT" & i & "Min").Value, 0) / 1440#
End Function

Private Function TimerRemaining(ByVal i As Long) As Double
    ' positive = time left, negative = overtime
    If IsOn(E("eT" & i & "Run").Value) Then
        TimerRemaining = NumOr(E("eT" & i & "End").Value, RealNow()) - RealNow()
    Else
        TimerRemaining = NumOr(E("eT" & i & "Rem").Value, TimerDuration(i))
    End If
End Function

Private Sub TimerStartPause(ByVal i As Long)
    StartTicker
    If IsOn(E("eT" & i & "Run").Value) Then
        E("eT" & i & "Rem").Value = TimerRemaining(i)
        E("eT" & i & "Run").Value = False
        E("eT" & i & "State").Value = "PAUSED"
    Else
        If CStr(E("eT" & i & "State").Value) = "READY" Or CStr(E("eT" & i & "State").Value) = "" Then
            E("eT" & i & "Rem").Value = TimerDuration(i)
        End If
        If TimerDuration(i) <= 0 And NumOr(E("eT" & i & "Rem").Value, 0) = 0 Then
            MsgBox "Set a duration for Timer " & i & " first (Set button or the Setup sheet).", _
                   vbInformation, "Countdown Timer"
            Exit Sub
        End If
        E("eT" & i & "End").Value = RealNow() + NumOr(E("eT" & i & "Rem").Value, TimerDuration(i))
        E("eT" & i & "Run").Value = True
        E("eT" & i & "State").Value = "RUNNING"
    End If
    RefreshDisplay
End Sub

Private Sub TimerReset(ByVal i As Long)
    E("eT" & i & "Run").Value = False
    E("eT" & i & "Rem").Value = TimerDuration(i)
    E("eT" & i & "End").Value = 0
    E("eT" & i & "State").Value = "READY"
    StartTicker
    RefreshDisplay
End Sub

Private Sub TimerSet(ByVal i As Long)
    Dim resp As String, lbl As String, mins As Double
    lbl = InputBox("Label for Timer " & i & ":", "Set Countdown Timer " & i, CStr(E("sT" & i & "Label").Value))
    If StrPtr(lbl) = 0 Then Exit Sub
    resp = InputBox("Duration for """ & lbl & """ in minutes" & vbCrLf & _
                    "(decimals allowed, e.g. 1.5 = 1 min 30 s):", _
                    "Set Countdown Timer " & i, CStr(E("sT" & i & "Min").Value))
    If StrPtr(resp) = 0 Or Trim$(resp) = "" Then Exit Sub
    If Not IsNumeric(resp) Then
        MsgBox "Enter the duration as a number of minutes.", vbExclamation, "Set Countdown Timer"
        Exit Sub
    End If
    mins = CDbl(resp)
    If mins <= 0 Then
        MsgBox "The duration must be greater than zero.", vbExclamation, "Set Countdown Timer"
        Exit Sub
    End If
    E("sT" & i & "Label").Value = UCase$(Trim$(lbl))
    E("sT" & i & "Min").Value = mins
    TimerReset i
End Sub

Public Sub Timer1StartPause()
    TimerStartPause 1
End Sub
Public Sub Timer2StartPause()
    TimerStartPause 2
End Sub
Public Sub Timer3StartPause()
    TimerStartPause 3
End Sub
Public Sub Timer1Reset()
    TimerReset 1
End Sub
Public Sub Timer2Reset()
    TimerReset 2
End Sub
Public Sub Timer3Reset()
    TimerReset 3
End Sub
Public Sub Timer1Set()
    TimerSet 1
End Sub
Public Sub Timer2Set()
    TimerSet 2
End Sub
Public Sub Timer3Set()
    TimerSet 3
End Sub

Public Sub ResetAll()
    If MsgBox("Reset the scenario clock, stopwatch and all countdown timers?", _
              vbQuestion + vbYesNo, "Reset All") <> vbYes Then Exit Sub
    Dim i As Long
    E("eScnRun").Value = False
    E("eScnBase").Value = SetupStart()
    E("eScnBaseReal").Value = RealNow()
    E("eScnSpeed").Value = SetupSpeed()
    E("eSwRun").Value = False
    E("eSwAccum").Value = 0
    For i = 1 To NUM_TIMERS
        E("eT" & i & "Run").Value = False
        E("eT" & i & "Rem").Value = TimerDuration(i)
        E("eT" & i & "State").Value = "READY"
    Next i
    StartTicker
    RefreshDisplay
End Sub

'--------------------------------------------------------------------------
' Display refresh (runs once a second)
'--------------------------------------------------------------------------
Public Sub RefreshDisplay()
    On Error Resume Next
    ApplyTheme
    Dim scn As Double, spd As Double, startD As Double, dayNum As Long
    Dim i As Long, remain As Double, warn As Double, st As String
    Dim flashOK As Boolean

    ' speed changed on Setup while running -> rebase so time does not jump
    If IsOn(E("eScnRun").Value) Then
        If Abs(SetupSpeed() - NumOr(E("eScnSpeed").Value, 1)) > 0.000001 Then Rebase
    ElseIf NumOr(E("eScnSpeed").Value, 0) <> SetupSpeed() Then
        E("eScnSpeed").Value = SetupSpeed()
    End If

    ' ---- scenario clock ----
    Err.Clear
    scn = CurrentScenario()
    If Err.Number = 0 And scn >= 1 And scn < 2958466 Then
        SetText "dScnTime", Format$(CDate(scn), "hh:nn:ss")
        startD = Int(SetupStart())
        dayNum = Int(scn) - startD + 1
        SetText "dScnDate", UCase$(Format$(CDate(scn), "dddd  dd mmmm yyyy")) & "     " & ChrW(183) & "     SCENARIO DAY " & dayNum
    End If
    Err.Clear

    If IsOn(E("eScnRun").Value) Then
        SetPill "dScnStatus", ChrW(9679) & "  RUNNING", cGreen(), cPure()
    Else
        SetPill "dScnStatus", "II  PAUSED", cAmber(), cInk()
    End If

    spd = NumOr(E("eScnSpeed").Value, 1)
    If Abs(spd - 1) < 0.000001 Then
        SetPill "dSpeed", "REAL TIME  1" & ChrW(215), cIdle(), cWhite()
    Else
        If spd = Int(spd) Then
            SetPill "dSpeed", "TIME COMPRESSION  " & CStr(spd) & ChrW(215), cAmber(), cInk()
        Else
            SetPill "dSpeed", "TIME COMPRESSION  " & Format$(spd, "0.0#") & ChrW(215), cAmber(), cInk()
        End If
    End If

    ' ---- local wall clock ----
    If RealNow() >= 1 Then SetText "dLocal", "LOCAL TIME   " & Format$(CDate(RealNow()), "hh:nn:ss") & "  " & UCase$(Trim$(CStr(E("sTZ").Value)))
    If CStr(E("eSyncServer").Value) <> "" Then
        SetText "dSync", "SYNCED TO USNO  " & Format$(CDate(NumOr(E("eSyncAt").Value, 0)), "hh:nn") & _
                "   " & ChrW(177) & Format$(NumOr(E("eSyncRtt").Value, 0) / 2, "0.000") & " s"
        SetInk "dSync", RGB(87, 171, 90)
    Else
        SetText "dSync", "PC CLOCK  " & ChrW(183) & "  NOT SYNCED TO USNO"
        SetInk "dSync", cMuted()
    End If

    ' ---- stopwatch ----
    SetText "dSwTime", FmtDur(StopwatchElapsed(), True)
    If IsOn(E("eSwRun").Value) Then
        SetPill "dSwStatus", ChrW(9679) & "  RUNNING", cGreen(), cPure()
        SetInk "dSwTime", cWhite()
    ElseIf NumOr(E("eSwAccum").Value, 0) > 0 Then
        SetPill "dSwStatus", "STOPPED", cAmber(), cInk()
        SetInk "dSwTime", cWhite()
    Else
        SetPill "dSwStatus", "READY", cIdle(), cWhite()
        SetInk "dSwTime", cMuted()
    End If

    ' ---- countdown timers ----
    warn = NumOr(E("sWarnMin").Value, 5) / 1440#
    flashOK = (UCase$(Left$(Trim$(CStr(E("sFlash").Value)), 1)) <> "N")
    For i = 1 To NUM_TIMERS
        st = CStr(E("eT" & i & "State").Value)
        If st = "" Then st = "READY"
        If st = "READY" Then
            remain = TimerDuration(i)
        Else
            remain = TimerRemaining(i)
        End If

        If remain <= 0 And st <> "READY" Then
            SetText "dT" & i & "Time", "+" & FmtDur(-remain, False)
            If flashOK And IsOn(E("eT" & i & "Run").Value) And mFlashOn Then
                SetPill "dT" & i & "Status", "TIME EXPIRED", cPure(), cRed()
            Else
                SetPill "dT" & i & "Status", "TIME EXPIRED", cRed(), cPure()
            End If
            SetInk "dT" & i & "Time", cRed()
        Else
            SetText "dT" & i & "Time", FmtDur(remain, False)
            Select Case st
                Case "RUNNING"
                    If remain <= warn Then
                        SetPill "dT" & i & "Status", "FINAL " & Format$(Int(warn * 1440# + 0.5), "0") & " MIN", cAmber(), cInk()
                        SetInk "dT" & i & "Time", cAmber()
                    Else
                        SetPill "dT" & i & "Status", ChrW(9679) & "  RUNNING", cGreen(), cPure()
                        SetInk "dT" & i & "Time", cWhite()
                    End If
                Case "PAUSED"
                    SetPill "dT" & i & "Status", "II  PAUSED", cAmber(), cInk()
                    SetInk "dT" & i & "Time", cWhite()
                Case Else
                    SetPill "dT" & i & "Status", "READY", cIdle(), cWhite()
                    SetInk "dT" & i & "Time", cMuted()
            End Select
        End If
    Next i

    ' ---- join QR code for the IMT Scenario Clock app ----
    ShareQR.UpdateShare
End Sub

'--------------------------------------------------------------------------
' Presentation mode (full screen, zoomed to fit the display area)
'--------------------------------------------------------------------------
Public Sub TogglePresentation()
    If mPresenting Or Application.DisplayFullScreen Then ExitPresentation Else EnterPresentation
End Sub

Public Sub EnterPresentation()
    On Error Resume Next
    Dim ws As Worksheet
    Set ws = ThisWorkbook.Worksheets("Clock")
    ws.Activate
    Application.DisplayFullScreen = True
    Application.DisplayFormulaBar = False
    With ActiveWindow
        .DisplayHeadings = False
        .DisplayGridlines = False
        .DisplayWorkbookTabs = False
        .DisplayHorizontalScrollBar = False
        .DisplayVerticalScrollBar = False
        .ScrollRow = 1
        .ScrollColumn = 1
    End With
    ws.Range(DISPLAY_AREA).Select
    ActiveWindow.Zoom = True
    ws.Range("A1").Select
    mPresenting = True
    StartTicker
End Sub

Public Sub ExitPresentation()
    On Error Resume Next
    Application.DisplayFullScreen = False
    Application.DisplayFormulaBar = True
    With ActiveWindow
        .DisplayWorkbookTabs = True
        .DisplayHorizontalScrollBar = True
        .DisplayVerticalScrollBar = True
        .Zoom = 70
        .ScrollRow = 1
        .ScrollColumn = 1
    End With
    mPresenting = False
End Sub

'--------------------------------------------------------------------------
' US Naval Observatory time sync (SNTP, RFC 4330, UDP port 123)
' Measures how far this PC's clock is from UTC(USNO) and corrects the
' displayed local time. Running clocks and timers are not disturbed.
'--------------------------------------------------------------------------
Private Function UtcSeconds() As Double
    ' seconds since 1601-01-01 UTC, sub-millisecond resolution
    Dim c As Currency
    GetSystemTimePreciseAsFileTime c
    UtcSeconds = CDbl(c) / 1000#
End Function

Private Function NtpStamp(b() As Byte, ByVal o As Long) As Double
    Dim secs As Double, frac As Double
    secs = b(o) * 16777216# + b(o + 1) * 65536# + b(o + 2) * 256# + b(o + 3)
    frac = (b(o + 4) * 16777216# + b(o + 5) * 65536# + b(o + 6) * 256# + b(o + 7)) / 4294967296#
    NtpStamp = secs + frac + NTP_EPOCH_1601
End Function

Private Function NtpQuery(ByVal host As String, ByVal timeoutMs As Long, _
                          ByRef offsetSec As Double, ByRef rttSec As Double) As Boolean
    Dim wsa(0 To 1023) As Byte, addr(0 To 15) As Byte
    Dim pkt(0 To 47) As Byte, resp(0 To 47) As Byte
    Dim hostPtr As LongPtr, listPtr As LongPtr, ipPtr As LongPtr, sock As LongPtr
    Dim listOffset As Long, n As Long
    Dim t1 As Double, t2 As Double, t3 As Double, t4 As Double

    NtpQuery = False
    If WSAStartup(&H202, wsa(0)) <> 0 Then Exit Function
    sock = -1

    hostPtr = gethostbyname(host)
    If hostPtr = 0 Then GoTo Done
    #If Win64 Then
        listOffset = 24
    #Else
        listOffset = 12
    #End If
    CopyMemory listPtr, ByVal (hostPtr + listOffset), LenB(listPtr)
    If listPtr = 0 Then GoTo Done
    CopyMemory ipPtr, ByVal listPtr, LenB(ipPtr)
    If ipPtr = 0 Then GoTo Done

    addr(0) = 2                     ' AF_INET
    addr(2) = 0: addr(3) = 123      ' port 123, network byte order
    CopyMemory addr(4), ByVal ipPtr, 4

    sock = ws_socket(2, 2, 17)      ' AF_INET, SOCK_DGRAM, IPPROTO_UDP
    If sock = -1 Then GoTo Done
    setsockopt sock, &HFFFF&, &H1006&, timeoutMs, 4    ' SO_RCVTIMEO

    pkt(0) = &H1B                   ' LI 0, version 3, mode 3 (client)
    t1 = UtcSeconds()
    If ws_sendto(sock, pkt(0), 48, 0, addr(0), 16) <> 48 Then GoTo Done
    n = ws_recv(sock, resp(0), 48, 0)
    t4 = UtcSeconds()
    If n < 48 Then GoTo Done
    If (resp(0) And 7) <> 4 Then GoTo Done                 ' must be a server reply
    If resp(1) = 0 Or resp(1) > 15 Then GoTo Done          ' stratum 0 = refused
    t2 = NtpStamp(resp, 32)
    t3 = NtpStamp(resp, 40)
    If t3 <= NTP_EPOCH_1601 Then GoTo Done

    offsetSec = ((t2 - t1) + (t3 - t4)) / 2
    rttSec = (t4 - t1) - (t3 - t2)
    If rttSec < 0 Then rttSec = 0
    NtpQuery = True
Done:
    If sock <> -1 Then closesocket sock
    WSACleanup
End Function

Private Sub ApplyOffset(ByVal newOffset As Double)
    ' shift stored reference times so running clocks do not jump
    Dim delta As Double, i As Long
    delta = (newOffset - NumOr(E("eTimeOffset").Value, 0)) / 86400#
    If delta <> 0 Then
        If IsOn(E("eScnRun").Value) Then E("eScnBaseReal").Value = NumOr(E("eScnBaseReal").Value, 0) + delta
        If IsOn(E("eSwRun").Value) Then E("eSwStart").Value = NumOr(E("eSwStart").Value, 0) + delta
        For i = 1 To NUM_TIMERS
            If IsOn(E("eT" & i & "Run").Value) Then E("eT" & i & "End").Value = NumOr(E("eT" & i & "End").Value, 0) + delta
        Next i
    End If
    E("eTimeOffset").Value = newOffset
End Sub

Private Function DoSync(ByVal silent As Boolean, ByRef msg As String) As Boolean
    Dim servers As Variant, k As Long, j As Long, tries As Long
    Dim sampleOff As Double, rtt As Double, bestOff As Double, bestRtt As Double, got As Long, host As String

    servers = Array("tick.usno.navy.mil", "tock.usno.navy.mil", "ntp2.usno.navy.mil", _
                    "tick.usnogps.navy.mil", "tock.usnogps.navy.mil")
    tries = IIf(silent, 1, UBound(servers))
    For k = 0 To tries
        host = servers(k)
        Application.StatusBar = "Contacting US Naval Observatory time server " & host & " ..."
        got = 0: bestRtt = 1E+30
        For j = 1 To 4
            If NtpQuery(host, 1500, sampleOff, rtt) Then
                got = got + 1
                If rtt < bestRtt Then bestRtt = rtt: bestOff = sampleOff
            ElseIf got = 0 Then
                Exit For            ' no answer: try the next server
            End If
            DoEvents
        Next j
        If got > 0 Then Exit For
    Next k
    Application.StatusBar = False

    If got = 0 Then
        msg = "Could not reach the US Naval Observatory time servers." & vbCrLf & vbCrLf & _
              "Most likely the network blocks NTP (UDP port 123) to outside servers, which is common " & _
              "on agency networks. The clock keeps running on this computer's own time." & vbCrLf & vbCrLf & _
              "Options: try again on a different network (e.g. a phone hotspot), or ask IT whether " & _
              "this PC already syncs to an official time source."
        DoSync = False
        Exit Function
    End If

    If Abs(bestOff) > 86400# Then
        msg = "The time server reply was not plausible (offset " & Format$(bestOff, "0") & " s). " & _
              "No correction was applied; the clock keeps running on this computer's own time."
        DoSync = False
        Exit Function
    End If
    ApplyOffset bestOff
    E("eSyncServer").Value = host
    E("eSyncRtt").Value = bestRtt
    E("eSyncAt").Value = RealNow()

    If Abs(bestOff) < 0.0005 Then
        msg = "This computer's clock matches USNO time."
    ElseIf bestOff > 0 Then
        msg = "This computer's clock was " & Format$(bestOff, "0.000") & " s slow."
    Else
        msg = "This computer's clock was " & Format$(-bestOff, "0.000") & " s fast."
    End If
    msg = "Synced to UTC(USNO) via " & host & "." & vbCrLf & vbCrLf & msg & vbCrLf & _
          "The local-time display is now corrected." & vbCrLf & _
          "Accuracy: " & ChrW(177) & Format$(bestRtt / 2, "0.000") & " s (network round trip " & _
          Format$(bestRtt * 1000#, "0") & " ms)."
    DoSync = True
End Function

Public Sub SyncUSNO()
    Dim msg As String, ok As Boolean
    Application.Cursor = xlWait
    ok = DoSync(False, msg)
    Application.Cursor = xlDefault
    StartTicker
    RefreshDisplay
    MsgBox msg, IIf(ok, vbInformation, vbExclamation), "US Naval Observatory Time Sync"
End Sub

Public Sub AutoSync()
    Dim msg As String
    On Error Resume Next
    DoSync True, msg
    RefreshDisplay
End Sub
