import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/agenda_import.dart';
import '../core/alarm_plan.dart';
import '../core/build_flags.dart';
import '../core/clock_models.dart';
import '../core/share_codec.dart';
import '../services/alarm_service.dart';
import '../services/ntp_service.dart';
import '../ui/theme.dart';

enum SyncStatus { notSynced, syncing, synced, failed }

enum ClockRole { lead, follower }

/// Result of scanning a lead's QR code.
class JoinCheck {
  const JoinCheck(this.decision, this.snapshot);
  final JoinDecision decision;
  final ShareSnapshot snapshot;
}

/// Holds all clock state, persists it, keeps OS alarms in step with it and
/// repaints the UI several times a second.
class ClockController extends ChangeNotifier {
  ClockController._(this._prefs);

  static const _prefsKey = 'imt_scenario_clock_state_v1';
  static const maxTimers = 6;

  final SharedPreferences _prefs;
  final NtpService _ntp = const NtpService();
  final AlarmService _alarms = AlarmService.instance;

  late ClockSettings settings;
  late ScenarioClock scenario;
  late StopwatchModel stopwatch;
  late List<CountdownModel> timers;
  late List<ScenarioEvent> events;

  /// Correction from the USNO sync: true time = device time + offset.
  int offsetUs = 0;
  SyncStatus syncStatus = SyncStatus.notSynced;
  String? syncServer;
  int? syncedAtUs;
  int? syncAccuracyUs;
  String? syncMessage;

  /// "USNO" on phones (NTP), "SERVER" in the web version (hosting server).
  static const syncSourceShort = kIsWeb ? 'SERVER' : 'USNO';
  static const syncSourceName = NtpService.sourceName;

  /// False in static-host builds (--dart-define=TIME_SYNC=false): no time
  /// requests are made and the sync controls are hidden.
  static const timeSyncEnabled = kTimeSync;

  // ---- sharing ----
  ClockRole role = ClockRole.lead;
  String sessionId = '';

  /// Revision of the shared state (lead increments it on every change).
  int rev = 1;

  /// When [rev] was made, on the lead's corrected clock.
  int revIssuedUs = 0;

  /// When this follower last scanned (corrected clock).
  int? followedAtUs;

  /// Device preference: show the join QR code on the display.
  bool showShareQr = true;

  /// Device preference: web address put in the QR as a join link. Null means
  /// the default: this page's own address in the web version, none in the app.
  String? joinLinkSetting;

  /// The web address this device's QR links to ('' = bare code).
  String get joinLink {
    final s = joinLinkSetting?.trim();
    if (s != null && s.isNotEmpty) return s.toLowerCase() == 'none' ? '' : s;
    return kIsWeb ? webPageAddress : '';
  }

  /// This page's address without the fragment (web only).
  static String get webPageAddress => Uri.base.removeFragment().toString();

  /// Text encoded in the join QR code.
  String get shareQrText => joinQrText(shareCode, joinLink);

  /// Bumped when the colour theme changes, so the app rebuilds its theme.
  final themeVersion = ValueNotifier<int>(0);

  String? _shareCodeCache;
  int _shareCodeRev = -1;

  bool get isFollower => role == ClockRole.follower;

  Timer? _ticker;
  Timer? _saveDebounce;
  int _idCounter = 0;

  /// Current instant on the corrected clock (µs since epoch).
  int get nowUs => DateTime.now().microsecondsSinceEpoch + offsetUs;

  /// Current local wall-clock time on the corrected clock.
  DateTime get localNow => DateTime.fromMicrosecondsSinceEpoch(nowUs);

  DateTime get scenarioNow => scenario.at(nowUs);

  // ------------------------------------------------------------------ setup

  static Future<ClockController> load() async {
    final prefs = await SharedPreferences.getInstance();
    final c = ClockController._(prefs);
    c._restore();
    // A stored offset may be stale (the device may have corrected itself
    // since), so drop it, shifting running items so they do not jump.
    c._applyOffset(0);
    Palette.apply(c.settings.theme);
    c._ticker = Timer.periodic(const Duration(milliseconds: 200), (_) => c.notifyListeners());
    return c;
  }

  Future<void> startServices() async {
    await _alarms.init();
    await _alarms.requestPermissions();
    await _reschedule();
    if (timeSyncEnabled && settings.autoSync) unawaited(syncUsno());
  }

  void _restore() {
    final raw = _prefs.getString(_prefsKey);
    if (raw != null) {
      try {
        final j = jsonDecode(raw) as Map<String, dynamic>;
        settings = ClockSettings.fromJson(j['settings'] as Map<String, dynamic>);
        scenario = ScenarioClock.fromJson(j['scenario'] as Map<String, dynamic>);
        stopwatch = StopwatchModel.fromJson(j['stopwatch'] as Map<String, dynamic>);
        timers = (j['timers'] as List)
            .map((e) => CountdownModel.fromJson(e as Map<String, dynamic>))
            .toList();
        events = (j['events'] as List? ?? [])
            .map((e) => ScenarioEvent.fromJson(e as Map<String, dynamic>))
            .toList();
        offsetUs = j['offsetUs'] as int? ?? 0;
        _idCounter = j['idCounter'] as int? ?? 100;
        role = (j['role'] as String?) == 'follower' ? ClockRole.follower : ClockRole.lead;
        sessionId = j['session'] as String? ?? newSessionId();
        rev = j['rev'] as int? ?? 1;
        revIssuedUs = j['revIssuedUs'] as int? ?? 0;
        followedAtUs = j['followedAtUs'] as int?;
        showShareQr = j['showShareQr'] as bool? ?? true;
        joinLinkSetting = j['joinLink'] as String?;
        return;
      } catch (e) {
        debugPrint('Stored state unreadable, starting fresh: $e');
      }
    }
    settings = ClockSettings();
    scenario = ScenarioClock(base: settings.scenarioStart, speed: settings.speed);
    stopwatch = StopwatchModel();
    timers = [
      CountdownModel(id: 't1', label: 'SNACK TABLE RESUPPLY', durationUs: _min(30)),
      CountdownModel(id: 't2', label: 'KAZOO ACCOUNTABILITY CHECK', durationUs: _min(45)),
      CountdownModel(id: 't3', label: 'SPARKLING CIDER BRIEFING', durationUs: _min(30)),
    ];
    events = [
      ScenarioEvent(id: 'e1', label: 'INJECT: DOG EATS THE PARTY MIX', at: DateTime.utc(2026, 12, 31, 20)),
      ScenarioEvent(id: 'e2', label: 'GRANDPA NAP WINDOW OPENS', at: DateTime.utc(2026, 12, 31, 22)),
      ScenarioEvent(id: 'e3', label: 'BALL DROP — ALL HANDS ON NOISEMAKERS', at: DateTime.utc(2027, 1, 1)),
    ];
    _idCounter = 100;
    role = ClockRole.lead;
    sessionId = newSessionId();
    rev = 1;
    revIssuedUs = DateTime.now().microsecondsSinceEpoch;
  }

  static int _min(num m) => (m * 60 * 1000000).round();

  String _newId(String prefix) => '$prefix${++_idCounter}';

  void _persist() {
    _saveDebounce?.cancel();
    _saveDebounce = Timer(const Duration(milliseconds: 300), () {
      _prefs.setString(
        _prefsKey,
        jsonEncode({
          'settings': settings.toJson(),
          'scenario': scenario.toJson(),
          'stopwatch': stopwatch.toJson(),
          'timers': timers.map((t) => t.toJson()).toList(),
          'events': events.map((e) => e.toJson()).toList(),
          'offsetUs': offsetUs,
          'idCounter': _idCounter,
          'role': role.name,
          'session': sessionId,
          'rev': rev,
          'revIssuedUs': revIssuedUs,
          'followedAtUs': followedAtUs,
          'showShareQr': showShareQr,
          'joinLink': joinLinkSetting,
        }),
      );
    });
  }

  /// Call after every state change. [shared] changes give the lead a new
  /// revision (and so a new QR code); device-local ones do not.
  void _changed({bool shared = true}) {
    if (shared && !isFollower) {
      rev++;
      revIssuedUs = nowUs;
    }
    notifyListeners();
    _persist();
    unawaited(_reschedule());
  }

  Future<void> _reschedule() async {
    if (!settings.alarmsEnabled) {
      await _alarms.cancelAll();
      return;
    }
    final plan = planAlarms(
      nowUs: nowUs,
      scenario: scenario,
      timers: timers,
      events: events,
      warnUs: settings.warnUs,
    );
    await _alarms.schedule(plan, offsetUs: offsetUs);
  }

  bool get exactAlarmsAllowed => _alarms.exactAlarmsAllowed;

  /// False in the web version: browsers cannot schedule alarms with the OS.
  bool get alarmsSupported => _alarms.supported;

  // --------------------------------------------------------------- scenario

  void scenarioToggle() {
    if (isFollower) return;
    scenario.toggle(nowUs);
    _changed();
  }

  void scenarioReset() {
    if (isFollower) return;
    scenario.reset(settings.scenarioStart, nowUs);
    scenario.speed = settings.speed;
    _changed();
  }

  void scenarioJump(Duration by) {
    if (isFollower) return;
    scenario.jump(by, nowUs);
    _changed();
  }

  void scenarioSetTime(DateTime t) {
    if (isFollower) return;
    scenario.setTime(t, nowUs);
    _changed();
  }

  /// Set the scenario clock to the current local time and run it at 1×, so
  /// it can time a real event (moving between rooms or sessions) with the
  /// event alerts firing at the real times.
  void scenarioStartNow() {
    if (isFollower) return;
    final l = localNow;
    final naive = DateTime.utc(l.year, l.month, l.day, l.hour, l.minute, l.second, l.millisecond, l.microsecond);
    scenario.startAt(naive, nowUs);
    settings.speed = 1.0;
    _changed();
  }

  void setSpeed(double s) {
    if (isFollower) return;
    scenario.setSpeed(s, nowUs);
    settings.speed = s;
    _changed();
  }

  // -------------------------------------------------------------- stopwatch

  // The stopwatch belongs to each device: followers can use their own, and it
  // is not part of the shared state (no new QR version when it changes).
  void stopwatchToggle() {
    stopwatch.toggle(nowUs);
    _changed(shared: false);
  }

  void stopwatchReset() {
    stopwatch.reset();
    _changed(shared: false);
  }

  // ----------------------------------------------------------------- timers

  void timerToggle(CountdownModel t) {
    if (isFollower) return;
    t.toggle(nowUs);
    _changed();
  }

  void timerReset(CountdownModel t) {
    if (isFollower) return;
    t.reset();
    _changed();
  }

  void timerEdit(CountdownModel t, {required String label, required Duration duration}) {
    if (isFollower) return;
    t.label = label.trim().toUpperCase();
    t.setDuration(duration);
    if (t.state != RunState.ready) t.reset();
    _changed();
  }

  bool get canAddTimer => timers.length < maxTimers;

  void timerAdd({required String label, required Duration duration}) {
    if (isFollower) return;
    if (!canAddTimer) return;
    timers.add(CountdownModel(
      id: _newId('t'),
      label: label.trim().toUpperCase(),
      durationUs: duration.inMicroseconds,
    ));
    _changed();
  }

  void timerRemove(CountdownModel t) {
    if (isFollower) return;
    timers.remove(t);
    _changed();
  }

  // ----------------------------------------------------------------- events

  List<ScenarioEvent> get sortedEvents => [...events]..sort((a, b) => a.at.compareTo(b.at));

  /// Next event the scenario clock has not reached yet.
  ScenarioEvent? get nextEvent {
    final now = scenarioNow;
    for (final e in sortedEvents) {
      if (e.at.isAfter(now)) return e;
    }
    return null;
  }

  /// Most recent event passed within the last 60 real seconds (for a banner).
  ScenarioEvent? recentEvent() {
    final now = scenarioNow;
    final windowScenarioUs = (60e6 * scenario.speed).round();
    ScenarioEvent? hit;
    for (final e in sortedEvents) {
      final passedBy = now.difference(e.at).inMicroseconds;
      if (passedBy >= 0 && passedBy <= windowScenarioUs && scenario.running) hit = e;
    }
    return hit;
  }

  void eventAdd(String label, DateTime at) {
    if (isFollower) return;
    events.add(ScenarioEvent(id: _newId('e'), label: label.trim().toUpperCase(), at: at));
    _changed();
  }

  void eventUpdate(ScenarioEvent e, String label, DateTime at) {
    if (isFollower) return;
    e.label = label.trim().toUpperCase();
    e.at = at;
    _changed();
  }

  /// Adds events read from a pasted agenda as one change. With [replace],
  /// the existing events are removed first.
  void eventsImport(List<AgendaEvent> items, {bool replace = false}) {
    if (isFollower) return;
    if (replace) events.clear();
    for (final e in items) {
      events.add(ScenarioEvent(id: _newId('e'), label: e.label, at: e.at));
    }
    _changed();
  }

  /// Length of the join QR text if [items] were imported, to warn before a
  /// big agenda makes the QR code too dense to scan.
  int shareQrLengthWith(List<AgendaEvent> items, {bool replace = false}) {
    var id = _idCounter;
    final evs = [
      if (!replace) ...events,
      for (final e in items) ScenarioEvent(id: 'e${++id}', label: e.label, at: e.at),
    ];
    final snap = ShareSnapshot(
      session: sessionId,
      rev: rev + 1,
      issuedUs: revIssuedUs,
      settings: settings,
      scenario: scenario,
      stopwatch: stopwatch,
      timers: timers,
      events: evs,
    );
    return joinQrText(encodeSnapshot(snap), joinLink).length;
  }

  void eventRemove(ScenarioEvent e) {
    if (isFollower) return;
    events.remove(e);
    _changed();
  }

  // ---------------------------------------------------------------- general

  void updateSettings(void Function(ClockSettings s) edit) {
    if (isFollower) return;
    final oldSpeed = settings.speed;
    final oldTheme = Palette.resolve(settings.theme).join();
    edit(settings);
    if (settings.speed != oldSpeed) scenario.setSpeed(settings.speed, nowUs);
    // store null for the default theme so the QR code stays small
    if (settings.theme != null && Palette.isDefault(settings.theme)) settings.theme = null;
    if (Palette.resolve(settings.theme).join() != oldTheme) _themeChanged();
    _changed();
  }

  void _themeChanged() {
    Palette.apply(settings.theme);
    themeVersion.value++;
  }

  /// Device-only preferences; allowed for followers and never change the QR.
  void updateLocal({bool? alarmsEnabled, bool? autoSync, bool? showQr, String? joinLink}) {
    if (joinLink != null) joinLinkSetting = joinLink.trim().isEmpty ? null : joinLink.trim();
    if (alarmsEnabled != null) settings.alarmsEnabled = alarmsEnabled;
    if (autoSync != null) settings.autoSync = autoSync;
    if (showQr != null) showShareQr = showQr;
    _changed(shared: false);
  }

  void resetAll() {
    if (isFollower) return;
    scenario.reset(settings.scenarioStart, nowUs);
    scenario.speed = settings.speed;
    stopwatch.reset();
    for (final t in timers) {
      t.reset();
    }
    _changed();
  }

  // ------------------------------------------------------------- USNO sync

  void _applyOffset(int newOffsetUs) {
    final delta = newOffsetUs - offsetUs;
    // A follower's instants come from the lead's clock, so they must not move.
    // The stopwatch is always this device's own, so it always moves with it.
    if (delta != 0) stopwatch.shiftReal(delta);
    if (delta != 0 && !isFollower) {
      // Stored reference instants are on the corrected clock; move them with
      // it so running clocks and timers carry on without a jump.
      scenario.shiftReal(delta);
      for (final t in timers) {
        t.shiftReal(delta);
      }
    }
    offsetUs = newOffsetUs;
  }

  Future<bool> syncUsno() async {
    if (!timeSyncEnabled || syncStatus == SyncStatus.syncing) return false;
    syncStatus = SyncStatus.syncing;
    syncMessage = null;
    notifyListeners();
    final result = await _ntp.syncUsno();
    if (result == null) {
      syncStatus = SyncStatus.failed;
      syncMessage = kIsWeb
          ? 'Could not reach the site server\'s time endpoint. The clock is running on this device\'s own time.'
          : 'Could not reach the US Naval Observatory time servers. '
              'The network may block NTP (UDP port 123). The clock is running on this device\'s own time.';
      notifyListeners();
      return false;
    }
    _applyOffset(result.sample.offsetUs);
    syncStatus = SyncStatus.synced;
    syncServer = result.server;
    syncedAtUs = nowUs;
    syncAccuracyUs = result.sample.accuracyUs;
    final off = result.sample.offsetUs / 1e6;
    final dir = off.abs() < 0.0005
        ? 'matches ${result.isUsno ? 'USNO' : 'server'} time'
        : off > 0
            ? 'was ${off.toStringAsFixed(3)} s slow'
            : 'was ${(-off).toStringAsFixed(3)} s fast';
    syncMessage = '${result.isUsno ? 'Synced to UTC(USNO)' : 'Synced to the site server clock'} via ${result.server}. This device $dir. '
        'Accuracy ±${(result.sample.accuracyUs / 1e6).toStringAsFixed(3)} s.';
    _changed(shared: false);
    return true;
  }

  // --------------------------------------------------------------- sharing

  ShareSnapshot get _snapshot => ShareSnapshot(
        session: sessionId,
        rev: rev,
        issuedUs: revIssuedUs,
        settings: settings,
        scenario: scenario,
        stopwatch: stopwatch,
        timers: timers,
        events: events,
      );

  /// Code shown in the QR. Stable until the shared state changes. Followers
  /// show the same code, so any screen in any room can pass it on.
  String get shareCode {
    if (_shareCodeCache == null || _shareCodeRev != rev) {
      _shareCodeCache = encodeSnapshot(_snapshot);
      _shareCodeRev = rev;
    }
    return _shareCodeCache!;
  }

  /// Reads a scanned code. Throws [FormatException] if it is not ours.
  JoinCheck checkCode(String code) {
    final snap = decodeSnapshot(code);
    return JoinCheck(
      classifyJoin(isFollower: isFollower, currentSession: sessionId, currentRev: rev, incoming: snap),
      snap,
    );
  }

  /// Follow the lead that made [snap].
  void follow(ShareSnapshot snap) {
    final local = settings;
    role = ClockRole.follower;
    sessionId = snap.session;
    rev = snap.rev;
    revIssuedUs = snap.issuedUs;
    followedAtUs = nowUs;
    final oldTheme = Palette.resolve(settings.theme).join();
    settings = snap.settings
      ..alarmsEnabled = local.alarmsEnabled
      ..autoSync = local.autoSync;
    if (Palette.resolve(settings.theme).join() != oldTheme) _themeChanged();
    scenario = snap.scenario;
    // keep this device's own stopwatch
    timers = snap.timers;
    events = snap.events;
    _shareCodeCache = null;
    _changed(shared: false);
  }

  /// Stop following: this device keeps the current clock and becomes a lead
  /// of its own new session.
  void stopFollowing() {
    if (!isFollower) return;
    role = ClockRole.lead;
    sessionId = newSessionId();
    rev = 1;
    revIssuedUs = nowUs;
    followedAtUs = null;
    _shareCodeCache = null;
    _changed(shared: false);
  }

  @override
  void dispose() {
    _ticker?.cancel();
    _saveDebounce?.cancel();
    super.dispose();
  }
}
