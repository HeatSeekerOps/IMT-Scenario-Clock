import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/alarm_plan.dart';
import '../core/clock_models.dart';
import '../services/alarm_service.dart';
import '../services/ntp_service.dart';

enum SyncStatus { notSynced, syncing, synced, failed }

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
    c._ticker = Timer.periodic(const Duration(milliseconds: 200), (_) => c.notifyListeners());
    return c;
  }

  Future<void> startServices() async {
    await _alarms.init();
    await _alarms.requestPermissions();
    await _reschedule();
    if (settings.autoSync) unawaited(syncUsno());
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
        return;
      } catch (e) {
        debugPrint('Stored state unreadable, starting fresh: $e');
      }
    }
    settings = ClockSettings();
    scenario = ScenarioClock(base: settings.scenarioStart, speed: settings.speed);
    stopwatch = StopwatchModel();
    timers = [
      CountdownModel(id: 't1', label: 'OPERATIONS BRIEFING', durationUs: _min(30)),
      CountdownModel(id: 't2', label: 'TACTICS MEETING', durationUs: _min(45)),
      CountdownModel(id: 't3', label: 'PLANNING MEETING', durationUs: _min(30)),
    ];
    events = [];
    _idCounter = 100;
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
        }),
      );
    });
  }

  /// Call after every state change.
  void _changed() {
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

  // --------------------------------------------------------------- scenario

  void scenarioToggle() {
    scenario.toggle(nowUs);
    _changed();
  }

  void scenarioReset() {
    scenario.reset(settings.scenarioStart, nowUs);
    scenario.speed = settings.speed;
    _changed();
  }

  void scenarioJump(Duration by) {
    scenario.jump(by, nowUs);
    _changed();
  }

  void scenarioSetTime(DateTime t) {
    scenario.setTime(t, nowUs);
    _changed();
  }

  void setSpeed(double s) {
    scenario.setSpeed(s, nowUs);
    settings.speed = s;
    _changed();
  }

  // -------------------------------------------------------------- stopwatch

  void stopwatchToggle() {
    stopwatch.toggle(nowUs);
    _changed();
  }

  void stopwatchReset() {
    stopwatch.reset();
    _changed();
  }

  // ----------------------------------------------------------------- timers

  void timerToggle(CountdownModel t) {
    t.toggle(nowUs);
    _changed();
  }

  void timerReset(CountdownModel t) {
    t.reset();
    _changed();
  }

  void timerEdit(CountdownModel t, {required String label, required Duration duration}) {
    t.label = label.trim().toUpperCase();
    t.setDuration(duration);
    if (t.state != RunState.ready) t.reset();
    _changed();
  }

  bool get canAddTimer => timers.length < maxTimers;

  void timerAdd({required String label, required Duration duration}) {
    if (!canAddTimer) return;
    timers.add(CountdownModel(
      id: _newId('t'),
      label: label.trim().toUpperCase(),
      durationUs: duration.inMicroseconds,
    ));
    _changed();
  }

  void timerRemove(CountdownModel t) {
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
    events.add(ScenarioEvent(id: _newId('e'), label: label.trim().toUpperCase(), at: at));
    _changed();
  }

  void eventUpdate(ScenarioEvent e, String label, DateTime at) {
    e.label = label.trim().toUpperCase();
    e.at = at;
    _changed();
  }

  void eventRemove(ScenarioEvent e) {
    events.remove(e);
    _changed();
  }

  // ---------------------------------------------------------------- general

  void updateSettings(void Function(ClockSettings s) edit) {
    final oldSpeed = settings.speed;
    edit(settings);
    if (settings.speed != oldSpeed) scenario.setSpeed(settings.speed, nowUs);
    _changed();
  }

  void resetAll() {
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
    if (delta != 0) {
      // Stored reference instants are on the corrected clock; move them with
      // it so running clocks and timers carry on without a jump.
      scenario.shiftReal(delta);
      stopwatch.shiftReal(delta);
      for (final t in timers) {
        t.shiftReal(delta);
      }
    }
    offsetUs = newOffsetUs;
  }

  Future<bool> syncUsno() async {
    if (syncStatus == SyncStatus.syncing) return false;
    syncStatus = SyncStatus.syncing;
    syncMessage = null;
    notifyListeners();
    final result = await _ntp.syncUsno();
    if (result == null) {
      syncStatus = SyncStatus.failed;
      syncMessage = 'Could not reach the US Naval Observatory time servers. '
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
        ? 'matches USNO time'
        : off > 0
            ? 'was ${off.toStringAsFixed(3)} s slow'
            : 'was ${(-off).toStringAsFixed(3)} s fast';
    syncMessage = 'Synced to UTC(USNO) via ${result.server}. This device $dir. '
        'Accuracy ±${(result.sample.accuracyUs / 1e6).toStringAsFixed(3)} s.';
    _changed();
    return true;
  }

  @override
  void dispose() {
    _ticker?.cancel();
    _saveDebounce?.cancel();
    super.dispose();
  }
}
