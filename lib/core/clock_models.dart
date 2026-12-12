// Core timing models. Pure Dart (no Flutter imports) so they can be unit tested.
//
// Every "real" instant is an int of microseconds since the Unix epoch on the
// corrected clock (device clock + USNO offset). Nothing counts ticks: each
// value is calculated from stored reference instants, so a paused UI, a locked
// screen or a killed app never loses time.
//
// Scenario times are "naive" wall-clock DateTimes. They are stored as UTC
// DateTime objects purely as containers; only their fields are displayed.

enum RunState { ready, running, paused }

RunState _runState(String? s) =>
    RunState.values.firstWhere((v) => v.name == s, orElse: () => RunState.ready);

/// The exercise clock. Can run faster or slower than real time.
class ScenarioClock {
  ScenarioClock({
    required this.base,
    this.running = false,
    this.baseRealUs = 0,
    this.speed = 1.0,
  });

  /// Scenario time at [baseRealUs].
  DateTime base;
  bool running;
  int baseRealUs;
  double speed;

  DateTime at(int nowUs) {
    if (!running) return base;
    final elapsed = ((nowUs - baseRealUs) * speed).round();
    return base.add(Duration(microseconds: elapsed));
  }

  void start(int nowUs) {
    if (running) return;
    baseRealUs = nowUs;
    running = true;
  }

  void pause(int nowUs) {
    if (!running) return;
    base = at(nowUs);
    running = false;
  }

  void toggle(int nowUs) => running ? pause(nowUs) : start(nowUs);

  void reset(DateTime start, int nowUs) {
    running = false;
    base = start;
    baseRealUs = nowUs;
  }

  void jump(Duration by, int nowUs) {
    base = at(nowUs).add(by);
    baseRealUs = nowUs;
  }

  void setTime(DateTime t, int nowUs) {
    base = t;
    baseRealUs = nowUs;
  }

  /// Show [t] and run at real time from [nowUs]: with [t] the current local
  /// time, the clock follows the wall clock and events alert at real times.
  void startAt(DateTime t, int nowUs) {
    base = t;
    baseRealUs = nowUs;
    speed = 1.0;
    running = true;
  }

  /// Change speed without the displayed time jumping.
  void setSpeed(double newSpeed, int nowUs) {
    if (newSpeed <= 0) throw ArgumentError.value(newSpeed, 'speed', 'must be > 0');
    if (running) {
      base = at(nowUs);
      baseRealUs = nowUs;
    }
    speed = newSpeed;
  }

  /// Real instant at which the scenario will reach [target], or null if the
  /// clock is paused or the target is already past.
  int? realUsWhenReaches(DateTime target, int nowUs) {
    if (!running) return null;
    final current = at(nowUs);
    if (!target.isAfter(current)) return null;
    final scenarioUs = target.difference(current).inMicroseconds;
    return nowUs + (scenarioUs / speed).round();
  }

  void shiftReal(int deltaUs) {
    if (running) baseRealUs += deltaUs;
  }

  Map<String, dynamic> toJson() => {
        'base': base.microsecondsSinceEpoch,
        'running': running,
        'baseRealUs': baseRealUs,
        'speed': speed,
      };

  factory ScenarioClock.fromJson(Map<String, dynamic> j) => ScenarioClock(
        base: DateTime.fromMicrosecondsSinceEpoch(j['base'] as int, isUtc: true),
        running: j['running'] as bool? ?? false,
        baseRealUs: j['baseRealUs'] as int? ?? 0,
        speed: (j['speed'] as num?)?.toDouble() ?? 1.0,
      );
}

/// Count-up stopwatch.
class StopwatchModel {
  StopwatchModel({this.running = false, this.startUs = 0, this.accumulatedUs = 0});

  bool running;
  int startUs;
  int accumulatedUs;

  int elapsedUs(int nowUs) => accumulatedUs + (running ? nowUs - startUs : 0);

  RunState get state =>
      running ? RunState.running : (accumulatedUs > 0 ? RunState.paused : RunState.ready);

  void toggle(int nowUs) {
    if (running) {
      accumulatedUs = elapsedUs(nowUs);
      running = false;
    } else {
      startUs = nowUs;
      running = true;
    }
  }

  void reset() {
    running = false;
    startUs = 0;
    accumulatedUs = 0;
  }

  void shiftReal(int deltaUs) {
    if (running) startUs += deltaUs;
  }

  Map<String, dynamic> toJson() =>
      {'running': running, 'startUs': startUs, 'accumulatedUs': accumulatedUs};

  factory StopwatchModel.fromJson(Map<String, dynamic> j) => StopwatchModel(
        running: j['running'] as bool? ?? false,
        startUs: j['startUs'] as int? ?? 0,
        accumulatedUs: j['accumulatedUs'] as int? ?? 0,
      );
}

/// Countdown timer that keeps counting into overtime after it expires.
class CountdownModel {
  CountdownModel({
    required this.id,
    required this.label,
    required this.durationUs,
    this.state = RunState.ready,
    this.endUs = 0,
    int? remainingUs,
  }) : remainingUs = remainingUs ?? durationUs;

  final String id;
  String label;
  int durationUs;
  RunState state;

  /// Real instant the timer reaches zero (valid while running).
  int endUs;

  /// Time left when paused (negative = overtime).
  int remainingUs;

  Duration get duration => Duration(microseconds: durationUs);

  int remaining(int nowUs) {
    switch (state) {
      case RunState.running:
        return endUs - nowUs;
      case RunState.paused:
        return remainingUs;
      case RunState.ready:
        return durationUs;
    }
  }

  bool isExpired(int nowUs) => state != RunState.ready && remaining(nowUs) <= 0;

  bool isWarning(int nowUs, int warnUs) {
    if (state != RunState.running) return false;
    final r = remaining(nowUs);
    return r > 0 && r <= warnUs;
  }

  void toggle(int nowUs) {
    if (state == RunState.running) {
      remainingUs = remaining(nowUs);
      state = RunState.paused;
    } else {
      if (state == RunState.ready) remainingUs = durationUs;
      if (remainingUs == 0 && durationUs == 0) return;
      endUs = nowUs + remainingUs;
      state = RunState.running;
    }
  }

  void reset() {
    state = RunState.ready;
    remainingUs = durationUs;
    endUs = 0;
  }

  void setDuration(Duration d) {
    durationUs = d.inMicroseconds;
    if (state == RunState.ready) remainingUs = durationUs;
  }

  void shiftReal(int deltaUs) {
    if (state == RunState.running) endUs += deltaUs;
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'label': label,
        'durationUs': durationUs,
        'state': state.name,
        'endUs': endUs,
        'remainingUs': remainingUs,
      };

  factory CountdownModel.fromJson(Map<String, dynamic> j) => CountdownModel(
        id: j['id'] as String,
        label: j['label'] as String? ?? 'TIMER',
        durationUs: j['durationUs'] as int? ?? 0,
        state: _runState(j['state'] as String?),
        endUs: j['endUs'] as int? ?? 0,
        remainingUs: j['remainingUs'] as int?,
      );
}

/// A scheduled scenario event ("inject"), e.g. 1800 operational period change.
/// Alarms when the scenario clock reaches [at].
class ScenarioEvent {
  ScenarioEvent({required this.id, required this.label, required this.at});

  final String id;
  String label;
  DateTime at;

  Map<String, dynamic> toJson() => {'id': id, 'label': label, 'at': at.microsecondsSinceEpoch};

  factory ScenarioEvent.fromJson(Map<String, dynamic> j) => ScenarioEvent(
        id: j['id'] as String,
        label: j['label'] as String? ?? '',
        at: DateTime.fromMicrosecondsSinceEpoch(j['at'] as int, isUtc: true),
      );
}

/// User-editable settings.
class ClockSettings {
  ClockSettings({
    this.banner = 'EXERCISE  ·  EXERCISE  ·  NO ACTUAL CONFETTI WAS HARMED',
    this.title = 'NEW YEAR\'S EVE IMT — FUNCTIONAL PARTY EXERCISE',
    this.incident = 'GREAT CONFETTI COMPLEX',
    this.opPeriod = 'OPERATIONAL PERIOD 1  ·  1800–0100',
    DateTime? scenarioStart,
    this.speed = 1.0,
    this.warnMinutes = 5,
    this.autoSync = true,
    this.flashExpired = true,
    this.alarmsEnabled = true,
    this.theme,
  }) : scenarioStart = scenarioStart ?? DateTime.utc(2026, 12, 31, 18);

  String banner;
  String title;
  String incident;
  String opPeriod;
  DateTime scenarioStart;
  double speed;
  double warnMinutes;
  bool autoSync;
  bool flashExpired;
  bool alarmsEnabled;

  /// Six hex colours (background, panel, panel header, accent, text,
  /// secondary text), or null for the default theme. Shared with followers.
  List<String>? theme;

  int get warnUs => (warnMinutes * 60 * 1e6).round();

  Map<String, dynamic> toJson() => {
        'banner': banner,
        'title': title,
        'incident': incident,
        'opPeriod': opPeriod,
        'scenarioStart': scenarioStart.microsecondsSinceEpoch,
        'speed': speed,
        'warnMinutes': warnMinutes,
        'autoSync': autoSync,
        'flashExpired': flashExpired,
        'alarmsEnabled': alarmsEnabled,
        if (theme != null) 'theme': theme,
      };

  factory ClockSettings.fromJson(Map<String, dynamic> j) => ClockSettings(
        banner: j['banner'] as String? ?? '',
        title: j['title'] as String? ?? '',
        incident: j['incident'] as String? ?? '',
        opPeriod: j['opPeriod'] as String? ?? '',
        scenarioStart: j['scenarioStart'] == null
            ? null
            : DateTime.fromMicrosecondsSinceEpoch(j['scenarioStart'] as int, isUtc: true),
        speed: (j['speed'] as num?)?.toDouble() ?? 1.0,
        warnMinutes: (j['warnMinutes'] as num?)?.toDouble() ?? 5,
        autoSync: j['autoSync'] as bool? ?? true,
        flashExpired: j['flashExpired'] as bool? ?? true,
        alarmsEnabled: j['alarmsEnabled'] as bool? ?? true,
        theme: (j['theme'] as List?)?.map((e) => e.toString()).toList(),
      );
}
