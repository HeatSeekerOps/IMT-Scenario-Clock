Attribute VB_Name = "ShareQR"
'==========================================================================
' IMT SCENARIO CLOCK - Join QR code
' Shows a QR code on the Clock sheet that the IMT Scenario Clock app
' (JOIN button) scans to follow this workbook's scenario clock, stopwatch and
' countdown timers. Same format as the app's own lead QR code:
'   "IMTC1." + base64url( raw DEFLATE( UTF-8 JSON ) )
' The DEFLATE stream uses a stored (uncompressed) block, which every
' inflater accepts. The QR encoder follows ISO/IEC 18004 (byte mode, error
' correction L or M, versions 1-40, automatic mask).
' The code changes only when shared state changes; each change raises the
' version number shown under it so coaches know when to rescan.
'==========================================================================
Option Explicit

Private Declare PtrSafe Sub GetSystemTimePreciseAsFileTime Lib "kernel32" (ByRef lpSystemTimeAsFileTime As Currency)

Private Const PIC_NAME As String = "JoinQR"
Private Const BIG_NAME As String = "JoinQRBig"
Private Const PREFIX As String = "IMTC1."

' QR working state
Private mQ() As Byte          ' module colours (1 = dark)
Private mF() As Boolean       ' function-pattern modules
Private mSize As Long
Private mVer As Long
Private mEcl As String
Private mBits() As Byte
Private mBitLen As Long
Private mBmpPath As String
Private mLastLink As String   ' join link the current picture was drawn with

'--------------------------------------------------------------------------
' Public entry points
'--------------------------------------------------------------------------
Public Sub UpdateShare()
    ' Called once a second from ClockEngine.RefreshDisplay.
    On Error GoTo Fail
    Dim core As String, needPic As Boolean, ws As Worksheet

    If CStr(N("eSession").Value) = "" Then
        N("eSession").Value = NewSessionId()
        needPic = True
    End If

    core = SnapshotCore()
    If core <> CStr(N("eSnapSig").Value) Then
        N("eRev").Value = NumOr(N("eRev").Value, 0) + 1
        N("eRevIssued").Value = ClockEngine.RealNow()
        N("eSnapSig").Value = core
        needPic = True
    End If

    Set ws = ThisWorkbook.Worksheets("Clock")
    If Not ShowQr() Then
        DeleteShape ws, PIC_NAME
        DeleteShape ws, BIG_NAME
        SetCell "dQrTitle", ""
        SetCell "dQrCaption", ""
        Exit Sub
    End If

    SetCell "dQrTitle", "SCAN TO JOIN"
    SetCell "dQrCaption", "v" & CLng(NumOr(N("eRev").Value, 1)) & "  " & ChrW(183) & "  " & _
            Format$(CDate(NumOr(N("eRevIssued").Value, 0)), "hhnn")

    If Not needPic Then needPic = Not ShapeExists(ws, PIC_NAME)
    If Not needPic Then needPic = (JoinUrl() <> mLastLink)
    If needPic Then DrawQr ws
    Exit Sub
Fail:
    SetCell "dQrCaption", "QR ERROR " & Err.Number
End Sub

Public Sub ToggleBigQr()
    Dim ws As Worksheet, area As Range, side As Double
    On Error Resume Next
    Set ws = ThisWorkbook.Worksheets("Clock")
    If ShapeExists(ws, BIG_NAME) Then
        DeleteShape ws, BIG_NAME
        Exit Sub
    End If
    If Not ShowQr() Then Exit Sub
    If mBmpPath = "" Or Dir$(mBmpPath) = "" Then DrawQr ws
    Set area = ws.Range("B2:T14")
    side = area.Height * 0.95
    With ws.Shapes.AddPicture(mBmpPath, 0, -1, area.Left + (area.Width - side) / 2, _
                              area.Top + (area.Height - side) / 2, side, side)
        .Name = BIG_NAME
        .LockAspectRatio = -1
        .OnAction = "'" & ThisWorkbook.Name & "'!ShareQR.ToggleBigQr"
    End With
End Sub

Public Sub NewShareSession()
    If MsgBox("Start a new sharing session?" & vbCrLf & vbCrLf & _
              "Devices following the current code will no longer accept updates from this workbook " & _
              "until they scan the new code.", vbQuestion + vbYesNo, "New Sharing Session") <> vbYes Then Exit Sub
    N("eSession").Value = NewSessionId()
    N("eRev").Value = 0
    N("eSnapSig").Value = ""
    UpdateShare
End Sub

'--------------------------------------------------------------------------
' Helpers
'--------------------------------------------------------------------------
Private Function N(ByVal nm As String) As Range
    Set N = ThisWorkbook.Names(nm).RefersToRange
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

Private Sub SetCell(ByVal nm As String, ByVal txt As String)
    Dim r As Range
    Set r = N(nm)
    If r.Cells(1, 1).NumberFormat <> "@" Then r.Cells(1, 1).NumberFormat = "@"
    If CStr(r.Cells(1, 1).Value) <> txt Then r.Cells(1, 1).Value = txt
End Sub

Private Function JoinUrl() As String
    ' Setup > Join link. Older workbooks without the field simply get "".
    On Error Resume Next
    JoinUrl = Trim$(CStr(N("sJoinUrl").Value))
End Function

Private Function QrText() As String
    ' A web link carrying the code after "#" lets phones join by scanning with
    ' their own camera app (it opens the web version); otherwise the bare code.
    Dim u As String, p As Long
    u = JoinUrl()
    p = InStr(u, "#")
    If p > 0 Then u = Left$(u, p - 1)
    If LCase$(u) = "none" Then u = ""
    If u = "" Then
        QrText = ShareCode()
    Else
        QrText = u & "#" & ShareCode()
    End If
End Function

Private Function ShowQr() As Boolean
    ShowQr = (UCase$(Left$(Trim$(CStr(N("sShowQR").Value)), 1)) <> "N")
End Function

Private Function ShapeExists(ByVal ws As Worksheet, ByVal nm As String) As Boolean
    Dim s As Shape
    On Error Resume Next
    Set s = ws.Shapes(nm)
    ShapeExists = Not (s Is Nothing)
End Function

Private Sub DeleteShape(ByVal ws As Worksheet, ByVal nm As String)
    On Error Resume Next
    ws.Shapes(nm).Delete
End Sub

Private Function NewSessionId() As String
    Const CHARS As String = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"
    Dim i As Long, s As String
    Randomize
    For i = 1 To 6
        s = s & Mid$(CHARS, Int(Rnd() * Len(CHARS)) + 1, 1)
    Next i
    NewSessionId = s
End Function

'--------------------------------------------------------------------------
' Snapshot (JSON)
'--------------------------------------------------------------------------
Private Function UtcBiasDays() As Double
    ' local time minus UTC, rounded to the minute
    Dim c As Currency, utcSerial As Double, localSerial As Double
    GetSystemTimePreciseAsFileTime c
    utcSerial = (CDbl(c) / 1000# - 11644473600#) / 86400# + 25569#
    localSerial = CDbl(Date) + Timer / 86400#
    UtcBiasDays = Round((localSerial - utcSerial) * 1440#, 0) / 1440#
End Function

Private Function EpochMs(ByVal localSerial As Double) As Double
    ' corrected local serial -> ms since 1970-01-01 UTC
    EpochMs = Round((localSerial - UtcBiasDays() - 25569#) * 86400000#, 0)
End Function

Private Function NaiveMs(ByVal serial As Double) As Double
    ' scenario (wall-clock) serial -> ms, treating it as UTC like the app does
    NaiveMs = Round((serial - 25569#) * 86400000#, 0)
End Function

Private Function JNum(ByVal x As Double) As String
    Dim s As String
    If x = Int(x) And Abs(x) < 1E+15 Then
        JNum = Format$(x, "0")
    Else
        s = Trim$(Str$(x))
        If Left$(s, 1) = "." Then s = "0" & s
        If Left$(s, 2) = "-." Then s = "-0" & Mid$(s, 2)
        JNum = s
    End If
End Function

Private Function JStr(ByVal s As String) As String
    Dim i As Long, ch As String, code As Long, out As String
    out = """"
    For i = 1 To Len(s)
        ch = Mid$(s, i, 1)
        code = AscW(ch) And &HFFFF&
        Select Case code
            Case 34: out = out & "\"""
            Case 92: out = out & "\\"
            Case Is < 32: out = out & "\u" & Right$("000" & Hex$(code), 4)
            Case Else: out = out & ch
        End Select
    Next i
    JStr = out & """"
End Function

Private Function SetupStartSerial() As Double
    Dim d As Double, t As Double
    d = NumOr(N("sStartDate").Value, CDbl(Date))
    t = NumOr(N("sStartTime").Value, 0)
    SetupStartSerial = Int(d) + (t - Int(t))
End Function

Private Function IsTrue(ByVal v As Variant) As Boolean
    IsTrue = (UCase$(Trim$(CStr(v))) = "TRUE")
End Function

Private Function ThemePart() As String
    ' custom theme colours travel with the code; omitted for the default theme
    Dim j As String
    j = ClockEngine.ThemeJson()
    If j <> "" Then ThemePart = ",""th"":" & j
End Function

Private Function SnapshotCore() As String
    Dim s As String, i As Long, isRun As Boolean, st As String, stIdx As Long
    Dim durMs As Double, endMs As Double, remMs As Double, flash As Long

    flash = IIf(UCase$(Left$(Trim$(CStr(N("sFlash").Value)), 1)) = "N", 0, 1)
    s = """g"":{""b"":" & JStr(CStr(N("sBanner").Value)) & _
        ",""t"":" & JStr(CStr(N("sTitle").Value)) & _
        ",""n"":" & JStr(CStr(N("sIncident").Value)) & _
        ",""o"":" & JStr(CStr(N("sOpPeriod").Value)) & _
        ",""s"":" & JNum(NaiveMs(SetupStartSerial())) & _
        ",""w"":" & JNum(NumOr(N("sWarnMin").Value, 5)) & _
        ",""f"":" & flash & ThemePart() & "}"

    isRun = IsTrue(N("eScnRun").Value)
    s = s & ",""c"":[" & JNum(NaiveMs(NumOr(N("eScnBase").Value, SetupStartSerial()))) & "," & _
        IIf(isRun, 1, 0) & "," & _
        IIf(isRun, JNum(EpochMs(NumOr(N("eScnBaseReal").Value, 0))), "0") & "," & _
        JNum(NumOr(N("eScnSpeed").Value, 1)) & "]"

    ' The stopwatch is each device's own: not shared, and using it does not
    ' change the QR code or its version.
    s = s & ",""w"":[0,0,0]"

    s = s & ",""t"":["
    For i = 1 To 3
        st = UCase$(CStr(N("eT" & i & "State").Value))
        Select Case st
            Case "RUNNING": stIdx = 1
            Case "PAUSED": stIdx = 2
            Case Else: stIdx = 0
        End Select
        durMs = Round(NumOr(N("sT" & i & "Min").Value, 0) * 60000#, 0)
        If stIdx = 1 Then endMs = EpochMs(NumOr(N("eT" & i & "End").Value, 0)) Else endMs = 0
        If stIdx = 0 Then remMs = durMs Else remMs = Round(NumOr(N("eT" & i & "Rem").Value, 0) * 86400000#, 0)
        If i > 1 Then s = s & ","
        s = s & "[" & JStr("t" & i) & "," & JStr(UCase$(Trim$(CStr(N("sT" & i & "Label").Value)))) & "," & _
            JNum(durMs) & "," & stIdx & "," & JNum(endMs) & "," & JNum(remMs) & "]"
    Next i
    s = s & "],""e"":[]"
    SnapshotCore = s
End Function

Private Function ShareCode() As String
    Dim full As String
    full = "{""s"":" & JStr(CStr(N("eSession").Value)) & _
           ",""r"":" & JNum(NumOr(N("eRev").Value, 1)) & _
           ",""i"":" & JNum(EpochMs(NumOr(N("eRevIssued").Value, 0))) & "," & SnapshotCore() & "}"
    ShareCode = PREFIX & B64Url(StoredDeflate(Utf8(full)))
End Function

'--------------------------------------------------------------------------
' Bytes: UTF-8, stored DEFLATE, base64url
'--------------------------------------------------------------------------
Private Function Utf8(ByVal s As String) As Byte()
    Dim out() As Byte, n As Long, i As Long, c As Long, lo As Long
    ReDim out(0 To Len(s) * 4 + 4)
    i = 1
    Do While i <= Len(s)
        c = AscW(Mid$(s, i, 1)) And &HFFFF&
        If c >= &HD800& And c <= &HDBFF& And i < Len(s) Then
            lo = AscW(Mid$(s, i + 1, 1)) And &HFFFF&
            If lo >= &HDC00& And lo <= &HDFFF& Then
                c = &H10000 + (c - &HD800&) * 1024 + (lo - &HDC00&)
                i = i + 1
            End If
        End If
        If c < &H80& Then
            out(n) = c: n = n + 1
        ElseIf c < &H800& Then
            out(n) = &HC0 Or (c \ 64): out(n + 1) = &H80 Or (c And 63): n = n + 2
        ElseIf c < &H10000 Then
            out(n) = &HE0 Or (c \ 4096): out(n + 1) = &H80 Or ((c \ 64) And 63)
            out(n + 2) = &H80 Or (c And 63): n = n + 3
        Else
            out(n) = &HF0 Or (c \ 262144): out(n + 1) = &H80 Or ((c \ 4096) And 63)
            out(n + 2) = &H80 Or ((c \ 64) And 63): out(n + 3) = &H80 Or (c And 63): n = n + 4
        End If
        i = i + 1
    Loop
    ReDim Preserve out(0 To n - 1)
    Utf8 = out
End Function

Private Function StoredDeflate(b() As Byte) As Byte()
    ' one final stored block (data is far below the 65535-byte limit)
    Dim n As Long, out() As Byte, i As Long, nn As Long
    n = UBound(b) + 1
    nn = (Not n) And &HFFFF&
    ReDim out(0 To n + 4)
    out(0) = 1
    out(1) = n And &HFF: out(2) = (n \ 256) And &HFF
    out(3) = nn And &HFF: out(4) = (nn \ 256) And &HFF
    For i = 0 To n - 1
        out(5 + i) = b(i)
    Next i
    StoredDeflate = out
End Function

Private Function B64Url(b() As Byte) As String
    Const T As String = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_"
    Dim i As Long, n As Long, v As Long, k As Long, out As String, take As Long
    n = UBound(b) + 1
    For i = 0 To n - 1 Step 3
        take = n - i
        If take > 3 Then take = 3
        v = CLng(b(i)) * 65536
        If take > 1 Then v = v + CLng(b(i + 1)) * 256
        If take > 2 Then v = v + b(i + 2)
        out = out & Mid$(T, (v \ 262144) + 1, 1) & Mid$(T, ((v \ 4096) And 63) + 1, 1)
        If take > 1 Then out = out & Mid$(T, ((v \ 64) And 63) + 1, 1)
        If take > 2 Then out = out & Mid$(T, (v And 63) + 1, 1)
    Next i
    B64Url = out
End Function

'--------------------------------------------------------------------------
' QR encoder
'--------------------------------------------------------------------------
Private Function P2(ByVal k As Long) As Long
    P2 = 2 ^ k
End Function

Private Function EccPerBlock(ByVal ecl As String, ByVal ver As Long) As Long
    If ecl = "L" Then
        EccPerBlock = Array(-1, 7, 10, 15, 20, 26, 18, 20, 24, 30, 18, 20, 24, 26, 30, 22, 24, 28, 30, 28, 28, 28, 28, 30, 30, 26, 28, 30, 30, 30, 30, 30, 30, 30, 30, 30, 30, 30, 30, 30, 30)(ver)
    Else
        EccPerBlock = Array(-1, 10, 16, 26, 18, 24, 16, 18, 22, 22, 26, 30, 22, 22, 24, 24, 28, 28, 26, 26, 26, 26, 28, 28, 28, 28, 28, 28, 28, 28, 28, 28, 28, 28, 28, 28, 28, 28, 28, 28, 28)(ver)
    End If
End Function

Private Function NumBlocks(ByVal ecl As String, ByVal ver As Long) As Long
    If ecl = "L" Then
        NumBlocks = Array(-1, 1, 1, 1, 1, 1, 2, 2, 2, 2, 4, 4, 4, 4, 4, 6, 6, 6, 6, 7, 8, 8, 9, 9, 10, 12, 12, 12, 13, 14, 15, 16, 17, 18, 19, 19, 20, 21, 22, 24, 25)(ver)
    Else
        NumBlocks = Array(-1, 1, 1, 1, 2, 2, 4, 4, 4, 5, 5, 5, 8, 9, 9, 10, 10, 11, 13, 14, 16, 17, 17, 18, 20, 21, 23, 25, 26, 28, 29, 31, 33, 35, 37, 38, 40, 43, 45, 47, 49)(ver)
    End If
End Function

Private Function RawModules(ByVal ver As Long) As Long
    Dim r As Long, na As Long
    r = (16 * ver + 128) * ver + 64
    If ver >= 2 Then
        na = ver \ 7 + 2
        r = r - ((25 * na - 10) * na - 55)
        If ver >= 7 Then r = r - 36
    End If
    RawModules = r
End Function

Private Function DataCodewords(ByVal ecl As String, ByVal ver As Long) As Long
    DataCodewords = RawModules(ver) \ 8 - EccPerBlock(ecl, ver) * NumBlocks(ecl, ver)
End Function

Private Function GfMul(ByVal x As Long, ByVal y As Long) As Long
    Dim z As Long, i As Long
    For i = 7 To 0 Step -1
        z = ((z * 2) Xor ((z \ 128) * &H11D)) And &HFF
        If ((y \ P2(i)) And 1) = 1 Then z = z Xor x
    Next i
    GfMul = z
End Function

Private Sub AppendBits(ByVal v As Long, ByVal length As Long)
    Dim i As Long
    For i = length - 1 To 0 Step -1
        mBits(mBitLen) = (v \ P2(i)) And 1
        mBitLen = mBitLen + 1
    Next i
End Sub

Private Sub SetF(ByVal x As Long, ByVal y As Long, ByVal dark As Boolean)
    mQ(y, x) = IIf(dark, 1, 0)
    mF(y, x) = True
End Sub

Private Function BitOf(ByVal v As Long, ByVal i As Long) As Boolean
    BitOf = ((v \ P2(i)) And 1) = 1
End Function

Private Sub DrawFinder(ByVal cx As Long, ByVal cy As Long)
    Dim dx As Long, dy As Long, d As Long, x As Long, y As Long
    For dy = -4 To 4
        For dx = -4 To 4
            d = IIf(Abs(dx) > Abs(dy), Abs(dx), Abs(dy))
            x = cx + dx: y = cy + dy
            If x >= 0 And x < mSize And y >= 0 And y < mSize Then SetF x, y, (d <> 2 And d <> 4)
        Next dx
    Next dy
End Sub

Private Sub DrawFormat(ByVal mask As Long)
    Dim data5 As Long, remv As Long, i As Long, bits As Long
    data5 = IIf(mEcl = "L", 1, 0) * 8 + mask
    remv = data5
    For i = 1 To 10
        remv = (remv * 2) Xor ((remv \ 512) * &H537)
    Next i
    bits = (data5 * 1024 + remv) Xor &H5412
    For i = 0 To 5
        SetF 8, i, BitOf(bits, i)
    Next i
    SetF 8, 7, BitOf(bits, 6)
    SetF 8, 8, BitOf(bits, 7)
    SetF 7, 8, BitOf(bits, 8)
    For i = 9 To 14
        SetF 14 - i, 8, BitOf(bits, i)
    Next i
    For i = 0 To 7
        SetF mSize - 1 - i, 8, BitOf(bits, i)
    Next i
    For i = 8 To 14
        SetF 8, mSize - 15 + i, BitOf(bits, i)
    Next i
    SetF 8, mSize - 8, True
End Sub

Private Function MaskHit(ByVal m As Long, ByVal x As Long, ByVal y As Long) As Boolean
    Select Case m
        Case 0: MaskHit = ((x + y) Mod 2 = 0)
        Case 1: MaskHit = (y Mod 2 = 0)
        Case 2: MaskHit = (x Mod 3 = 0)
        Case 3: MaskHit = ((x + y) Mod 3 = 0)
        Case 4: MaskHit = ((x \ 3 + y \ 2) Mod 2 = 0)
        Case 5: MaskHit = ((x * y) Mod 2 + (x * y) Mod 3 = 0)
        Case 6: MaskHit = ((((x * y) Mod 2) + ((x * y) Mod 3)) Mod 2 = 0)
        Case Else: MaskHit = ((((x + y) Mod 2) + ((x * y) Mod 3)) Mod 2 = 0)
    End Select
End Function

Private Sub ApplyMask(ByVal m As Long)
    Dim x As Long, y As Long
    For y = 0 To mSize - 1
        For x = 0 To mSize - 1
            If Not mF(y, x) Then
                If MaskHit(m, x, y) Then mQ(y, x) = mQ(y, x) Xor 1
            End If
        Next x
    Next y
End Sub

Private Sub AddHist(h() As Long, ByVal runLen As Long)
    Dim i As Long
    If h(0) = 0 Then runLen = runLen + mSize
    For i = 6 To 1 Step -1
        h(i) = h(i - 1)
    Next i
    h(0) = runLen
End Sub

Private Function CountFinder(h() As Long) As Long
    Dim n As Long, core As Boolean
    n = h(1)
    core = (n > 0 And h(2) = n And h(3) = n * 3 And h(4) = n And h(5) = n)
    CountFinder = IIf(core And h(0) >= n * 4 And h(6) >= n, 1, 0) + IIf(core And h(6) >= n * 4 And h(0) >= n, 1, 0)
End Function

Private Function Penalty() As Long
    Dim score As Long, axis As Long, a As Long, b As Long, c As Long
    Dim runColor As Long, runLen As Long, h(0 To 6) As Long, i As Long
    Dim x As Long, y As Long, dark As Long, total As Long, k As Long
    For axis = 0 To 1
        For a = 0 To mSize - 1
            runColor = 0: runLen = 0
            For i = 0 To 6: h(i) = 0: Next i
            For b = 0 To mSize - 1
                If axis = 0 Then c = mQ(a, b) Else c = mQ(b, a)
                If c = runColor Then
                    runLen = runLen + 1
                    If runLen = 5 Then
                        score = score + 3
                    ElseIf runLen > 5 Then
                        score = score + 1
                    End If
                Else
                    AddHist h, runLen
                    If runColor = 0 Then score = score + CountFinder(h) * 40
                    runColor = c
                    runLen = 1
                End If
            Next b
            If runColor = 1 Then
                AddHist h, runLen
                runLen = 0
            End If
            runLen = runLen + mSize
            AddHist h, runLen
            score = score + CountFinder(h) * 40
        Next a
    Next axis
    For y = 0 To mSize - 2
        For x = 0 To mSize - 2
            c = mQ(y, x)
            If c = mQ(y, x + 1) And c = mQ(y + 1, x) And c = mQ(y + 1, x + 1) Then score = score + 3
        Next x
    Next y
    For y = 0 To mSize - 1
        For x = 0 To mSize - 1
            dark = dark + mQ(y, x)
        Next x
    Next y
    total = mSize * mSize
    k = (Abs(dark * 20 - total * 10) + total - 1) \ total - 1
    Penalty = score + k * 10
End Function

Private Sub EncodeQr(data() As Byte)
    Dim n As Long, v As Long, ccBits As Long, capBits As Long, i As Long, j As Long, k As Long
    Dim cw() As Long, nb As Long, eccLen As Long, rawCw As Long, nShort As Long, shortLen As Long
    Dim div() As Long, root As Long, blk() As Long, dlen As Long, remv() As Long, factor As Long
    Dim res() As Long, rn As Long, padb As Long
    Dim pos() As Long, na As Long, stp As Long, dx As Long, dy As Long, p As Long
    Dim vb As Long, bitv As Boolean, ra As Long, rb As Long
    Dim colR As Long, vert As Long, x As Long, y As Long, upward As Boolean, totalBits As Long
    Dim m As Long, best As Long, bestPen As Long, pen As Long

    n = UBound(data) + 1
    mVer = 0
    For v = 1 To 40
        ccBits = IIf(v <= 9, 8, 16)
        If 4 + ccBits + 8 * n <= DataCodewords("L", v) * 8 Then mVer = v: Exit For
    Next v
    If mVer = 0 Then Err.Raise vbObjectError + 1, , "Too much data for a QR code"
    ccBits = IIf(mVer <= 9, 8, 16)
    mEcl = "L"
    If 4 + ccBits + 8 * n <= DataCodewords("M", mVer) * 8 Then mEcl = "M"

    ' --- data bits
    capBits = DataCodewords(mEcl, mVer) * 8
    ReDim mBits(0 To capBits + 16)
    mBitLen = 0
    AppendBits 4, 4
    AppendBits n, ccBits
    For i = 0 To n - 1
        AppendBits data(i), 8
    Next i
    k = capBits - mBitLen
    If k > 4 Then k = 4
    AppendBits 0, k
    AppendBits 0, (8 - mBitLen Mod 8) Mod 8
    padb = &HEC
    Do While mBitLen < capBits
        AppendBits padb, 8
        padb = padb Xor (&HEC Xor &H11)
    Loop
    ReDim cw(0 To mBitLen \ 8 - 1)
    For i = 0 To mBitLen - 1
        If mBits(i) = 1 Then cw(i \ 8) = cw(i \ 8) Or P2(7 - (i Mod 8))
    Next i

    ' --- error correction and interleaving
    nb = NumBlocks(mEcl, mVer)
    eccLen = EccPerBlock(mEcl, mVer)
    rawCw = RawModules(mVer) \ 8
    nShort = nb - rawCw Mod nb
    shortLen = rawCw \ nb
    ReDim div(0 To eccLen - 1)
    div(eccLen - 1) = 1
    root = 1
    For i = 0 To eccLen - 1
        For j = 0 To eccLen - 1
            div(j) = GfMul(div(j), root)
            If j + 1 < eccLen Then div(j) = div(j) Xor div(j + 1)
        Next j
        root = GfMul(root, 2)
    Next i
    ReDim blk(0 To nb - 1, 0 To shortLen)
    ReDim remv(0 To eccLen - 1)
    k = 0
    For i = 0 To nb - 1
        dlen = shortLen - eccLen + IIf(i < nShort, 0, 1)
        For j = 0 To eccLen - 1: remv(j) = 0: Next j
        For j = 0 To dlen - 1
            blk(i, j) = cw(k + j)
            factor = cw(k + j) Xor remv(0)
            For p = 0 To eccLen - 2
                remv(p) = remv(p + 1)
            Next p
            remv(eccLen - 1) = 0
            For p = 0 To eccLen - 1
                remv(p) = remv(p) Xor GfMul(div(p), factor)
            Next p
        Next j
        k = k + dlen
        If i < nShort Then
            blk(i, dlen) = -1
            For j = 0 To eccLen - 1: blk(i, dlen + 1 + j) = remv(j): Next j
        Else
            For j = 0 To eccLen - 1: blk(i, dlen + j) = remv(j): Next j
        End If
    Next i
    ReDim res(0 To rawCw - 1)
    rn = 0
    For i = 0 To shortLen
        For j = 0 To nb - 1
            If i <> shortLen - eccLen Or j >= nShort Then
                res(rn) = blk(j, i): rn = rn + 1
            End If
        Next j
    Next i

    ' --- function patterns
    mSize = mVer * 4 + 17
    ReDim mQ(0 To mSize - 1, 0 To mSize - 1)
    ReDim mF(0 To mSize - 1, 0 To mSize - 1)
    For i = 0 To mSize - 1
        SetF 6, i, (i Mod 2 = 0)
        SetF i, 6, (i Mod 2 = 0)
    Next i
    DrawFinder 3, 3
    DrawFinder mSize - 4, 3
    DrawFinder 3, mSize - 4
    If mVer > 1 Then
        na = mVer \ 7 + 2
        stp = ((mVer * 8 + na * 3 + 5) \ (na * 4 - 4)) * 2
        ReDim pos(0 To na - 1)
        pos(0) = 6
        p = mSize - 7
        For i = na - 1 To 1 Step -1
            pos(i) = p
            p = p - stp
        Next i
        For i = 0 To na - 1
            For j = 0 To na - 1
                If Not ((i = 0 And j = 0) Or (i = 0 And j = na - 1) Or (i = na - 1 And j = 0)) Then
                    For dy = -2 To 2
                        For dx = -2 To 2
                            SetF pos(i) + dx, pos(j) + dy, (IIf(Abs(dx) > Abs(dy), Abs(dx), Abs(dy)) <> 1)
                        Next dx
                    Next dy
                End If
            Next j
        Next i
    End If
    DrawFormat 0
    If mVer >= 7 Then
        p = mVer
        For i = 1 To 12
            p = (p * 2) Xor ((p \ 2048) * &H1F25)
        Next i
        vb = mVer * 4096 + p
        For i = 0 To 17
            bitv = BitOf(vb, i)
            ra = mSize - 11 + i Mod 3
            rb = i \ 3
            SetF ra, rb, bitv
            SetF rb, ra, bitv
        Next i
    End If

    ' --- data placement (zig-zag)
    totalBits = rawCw * 8
    i = 0
    colR = mSize - 1
    Do While colR >= 1
        If colR = 6 Then colR = 5
        For vert = 0 To mSize - 1
            For j = 0 To 1
                x = colR - j
                upward = (((colR + 1) And 2) = 0)
                If upward Then y = mSize - 1 - vert Else y = vert
                If Not mF(y, x) And i < totalBits Then
                    mQ(y, x) = (res(i \ 8) \ P2(7 - (i Mod 8))) And 1
                    i = i + 1
                End If
            Next j
        Next vert
        colR = colR - 2
    Loop

    ' --- choose the mask with the lowest penalty
    bestPen = -1
    For m = 0 To 7
        ApplyMask m
        DrawFormat m
        pen = Penalty()
        If bestPen < 0 Or pen < bestPen Then best = m: bestPen = pen
        ApplyMask m
    Next m
    ApplyMask best
    DrawFormat best
End Sub

'--------------------------------------------------------------------------
' Picture
'--------------------------------------------------------------------------
Private Sub PutLE(b() As Byte, ByVal pos As Long, ByVal v As Long, ByVal nBytes As Long)
    Dim i As Long
    For i = 0 To nBytes - 1
        b(pos + i) = v And &HFF
        v = v \ 256
    Next i
End Sub

Private Function WriteBmp() As String
    ' 24-bit BMP with a 4-module white quiet zone
    Dim sc As Long, W As Long, rowBytes As Long, imgBytes As Long, b() As Byte
    Dim px As Long, py As Long, mx As Long, my As Long, offs As Long, v As Byte, f As Integer, path As String
    sc = 600 \ (mSize + 8)
    If sc < 3 Then sc = 3
    W = (mSize + 8) * sc
    rowBytes = ((W * 3 + 3) \ 4) * 4
    imgBytes = rowBytes * W
    ReDim b(0 To 54 + imgBytes - 1)
    b(0) = 66: b(1) = 77
    PutLE b, 2, 54 + imgBytes, 4
    PutLE b, 10, 54, 4
    PutLE b, 14, 40, 4
    PutLE b, 18, W, 4
    PutLE b, 22, W, 4
    PutLE b, 26, 1, 2
    PutLE b, 28, 24, 2
    PutLE b, 34, imgBytes, 4
    PutLE b, 38, 2835, 4
    PutLE b, 42, 2835, 4
    For py = 0 To W - 1
        my = (W - 1 - py) \ sc - 4          ' BMP rows isRun bottom-up
        For px = 0 To W - 1
            mx = px \ sc - 4
            v = 255
            If mx >= 0 And mx < mSize And my >= 0 And my < mSize Then
                If mQ(my, mx) = 1 Then v = 0
            End If
            offs = 54 + py * rowBytes + px * 3
            b(offs) = v: b(offs + 1) = v: b(offs + 2) = v
        Next px
    Next py
    path = Environ$("TEMP") & "\imt_join_qr_" & CLng(NumOr(N("eRev").Value, 0)) & ".bmp"
    On Error Resume Next
    Kill path
    On Error GoTo 0
    f = FreeFile
    Open path For Binary Access Write As #f
    Put #f, 1, b
    Close #f
    WriteBmp = path
End Function

Private Sub DrawQr(ByVal ws As Worksheet)
    Dim code As String, bytes() As Byte, area As Range, side As Double, oldPath As String
    Dim wasBig As Boolean
    mLastLink = JoinUrl()
    code = QrText()
    bytes = StrConv(code, vbFromUnicode)   ' the code (and link) is plain ASCII
    EncodeQr bytes
    oldPath = mBmpPath
    mBmpPath = WriteBmp()
    If oldPath <> "" And oldPath <> mBmpPath Then
        On Error Resume Next
        Kill oldPath
        On Error GoTo 0
    End If

    wasBig = ShapeExists(ws, BIG_NAME)
    DeleteShape ws, PIC_NAME
    DeleteShape ws, BIG_NAME
    Set area = N("dQrArea")
    side = area.Height - 6
    If area.Width - 6 < side Then side = area.Width - 6
    With ws.Shapes.AddPicture(mBmpPath, 0, -1, area.Left + (area.Width - side) / 2, _
                              area.Top + (area.Height - side) / 2, side, side)
        .Name = PIC_NAME
        .LockAspectRatio = -1
        .Placement = 1          ' move and size with cells
        .OnAction = "'" & ThisWorkbook.Name & "'!ShareQR.ToggleBigQr"
    End With
    If wasBig Then ToggleBigQr
End Sub
