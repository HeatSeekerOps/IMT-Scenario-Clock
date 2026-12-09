import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import '../core/alarm_plan.dart';

/// Schedules alarms with the operating system so they fire even when the app
/// is in the background, the phone is locked, or the app has been closed.
class AlarmService {
  AlarmService._();
  static final AlarmService instance = AlarmService._();

  final FlutterLocalNotificationsPlugin _plugin = FlutterLocalNotificationsPlugin();
  bool _ready = false;
  bool _exactAllowed = true;

  bool get exactAlarmsAllowed => _exactAllowed;

  /// Whether alarms are scheduled with the operating system on this platform.
  bool get supported => !kIsWeb && (_isAndroid || _isIOS);

  static bool get _isAndroid => defaultTargetPlatform == TargetPlatform.android;
  static bool get _isIOS => defaultTargetPlatform == TargetPlatform.iOS;

  static const _alarmChannel = AndroidNotificationDetails(
    'timer_alarms',
    'Timer and scenario alarms',
    channelDescription: 'Countdown expiry and scenario event alarms. Repeats until dismissed.',
    importance: Importance.max,
    priority: Priority.max,
    category: AndroidNotificationCategory.alarm,
    fullScreenIntent: true,
    audioAttributesUsage: AudioAttributesUsage.alarm,
    playSound: true,
    enableVibration: true,
    visibility: NotificationVisibility.public,
  );

  static const _warningChannel = AndroidNotificationDetails(
    'timer_warnings',
    'Timer warnings',
    channelDescription: 'Countdown timers entering their final minutes.',
    importance: Importance.high,
    priority: Priority.high,
    category: AndroidNotificationCategory.reminder,
    playSound: true,
    enableVibration: true,
    visibility: NotificationVisibility.public,
  );

  static const _darwin = DarwinNotificationDetails(
    presentAlert: true,
    presentBanner: true,
    presentList: true,
    presentSound: true,
    interruptionLevel: InterruptionLevel.timeSensitive,
  );

  Future<void> init() async {
    if (_ready) return;
    // OS alarms exist only on phones; the web version alerts on screen only.
    if (kIsWeb || !(_isAndroid || _isIOS)) return;
    try {
      tzdata.initializeTimeZones();
      await _plugin.initialize(const InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
        iOS: DarwinInitializationSettings(
          requestAlertPermission: false,
          requestBadgePermission: false,
          requestSoundPermission: false,
        ),
      ));
      _ready = true;
    } catch (e) {
      debugPrint('Alarm init failed: $e');
    }
  }

  /// Asks for notification (and on Android, exact alarm) permission.
  Future<void> requestPermissions() async {
    if (!_ready) return;
    try {
      if (_isAndroid) {
        final android =
            _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
        await android?.requestNotificationsPermission();
        final canExact = await android?.canScheduleExactNotifications() ?? true;
        if (!canExact) await android?.requestExactAlarmsPermission();
        _exactAllowed = await android?.canScheduleExactNotifications() ?? true;
      } else if (_isIOS) {
        await _plugin
            .resolvePlatformSpecificImplementation<IOSFlutterLocalNotificationsPlugin>()
            ?.requestPermissions(alert: true, badge: false, sound: true);
      }
    } catch (e) {
      debugPrint('Permission request failed: $e');
    }
  }

  /// Replaces all scheduled alarms with [alarms].
  Future<void> schedule(List<AlarmSpec> alarms, {required int offsetUs}) async {
    if (!_ready) return;
    try {
      await _plugin.cancelAll();
      final mode = _exactAllowed
          ? AndroidScheduleMode.exactAllowWhileIdle
          : AndroidScheduleMode.inexactAllowWhileIdle;
      final deviceNow = DateTime.now().microsecondsSinceEpoch;
      for (final a in alarms) {
        final at = a.deviceUs(offsetUs);
        if (at <= deviceNow + 250000) continue;
        final when = tz.TZDateTime.fromMicrosecondsSinceEpoch(tz.UTC, at);
        final isAlarm = a.kind != AlarmKind.warning;
        final android = isAlarm
            ? _alarmChannel.copyWithInsistent()
            : _warningChannel;
        await _plugin.zonedSchedule(
          a.id,
          a.title,
          a.body,
          when,
          NotificationDetails(android: android, iOS: _darwin),
          androidScheduleMode: mode,
        );
      }
    } catch (e) {
      debugPrint('Scheduling alarms failed: $e');
    }
  }

  Future<void> cancelAll() async {
    if (!_ready) return;
    try {
      await _plugin.cancelAll();
    } catch (_) {}
  }
}

extension on AndroidNotificationDetails {
  /// FLAG_INSISTENT (4): the alarm sound repeats until the notification is
  /// dismissed or opened.
  AndroidNotificationDetails copyWithInsistent() => AndroidNotificationDetails(
        channelId,
        channelName,
        channelDescription: channelDescription,
        importance: importance,
        priority: priority,
        category: category,
        fullScreenIntent: fullScreenIntent,
        audioAttributesUsage: audioAttributesUsage,
        playSound: playSound,
        enableVibration: enableVibration,
        visibility: visibility,
        additionalFlags: Int32List.fromList(const <int>[4]),
      );
}
