import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/timezone.dart' as tz;

/// Top-level background notification tap handler (#174).
///
/// flutter_local_notifications runs this in a separate isolate when the app
/// process is dead. A background isolate cannot push a route, so the payload is
/// stored and the next launch picks it up in [NotificationService.initialize].
@pragma('vm:entry-point')
void notificationTapBackground(NotificationResponse response) {
  // Fire-and-forget: the background callback is synchronous and there is no UI
  // to await for.
  NotificationService.recordPendingPayload(response.payload);
}

class NotificationService {
  static final FlutterLocalNotificationsPlugin _notifications =
      FlutterLocalNotificationsPlugin();

  // Namespaced notification ID blocks (#24). Each alarm-scoped type owns a
  // million-wide block, so ids cannot collide across types, and the bedtime
  // reminder sits in its own block. The blocks also stay clear of the native
  // notification ids (AlarmService 1001, SleepTrackingService 2002, fallback
  // 20_000 + alarmId, wake check 30_000 + alarmId).
  static const int _alarmIdBase = 1000000;
  static const int _snoozeIdBase = 2000000;
  static const int _wakeCheckIdBase = 3000000;
  static const int bedtimeReminderId = 9000000;

  /// Notification id for an alarm-scoped notification of each type (#24).
  static int alarmNotificationId(int alarmId) => _alarmIdBase + alarmId;
  static int snoozeNotificationId(int alarmId) => _snoozeIdBase + alarmId;
  static int wakeCheckNotificationId(int alarmId) => _wakeCheckIdBase + alarmId;

  // Bedtime notification payload; tapping it opens sleep tracking with autoStart.
  static const String _bedtimePayload = 'bedtime_reminder';

  // SharedPreferences key for a notification tap handled by the background
  // isolate while the app was dead (#174).
  static const String _pendingPayloadKey = 'pending_notification_payload';

  static Future<void> initialize() async {
    // Android initialization settings
    const androidSettings = AndroidInitializationSettings('@mipmap/ic_launcher');

    // Android-only project: no iOS settings are configured.
    const initSettings = InitializationSettings(android: androidSettings);

    await _notifications.initialize(
      initSettings,
      onDidReceiveNotificationResponse: _onNotificationTapped,
      onDidReceiveBackgroundNotificationResponse: notificationTapBackground,
    );

    // Cold start from a notification tap (#173): route the tap once the
    // callbacks are registered by the caller.
    try {
      final launch = await _notifications.getNotificationAppLaunchDetails();
      if (launch != null &&
          launch.didNotificationLaunchApp &&
          launch.notificationResponse != null) {
        _pendingPayload = launch.notificationResponse!.payload;
      }
      final prefs = await SharedPreferences.getInstance();
      final stored = prefs.getString(_pendingPayloadKey);
      if (stored != null) {
        _pendingPayload ??= stored;
        await prefs.remove(_pendingPayloadKey);
      }
    } catch (_) {
      // Launch details unavailable (e.g. tests); proceed with normal startup.
    }

    // Create notification channels
    await _createNotificationChannels();
  }

  static Future<void> _createNotificationChannels() async {
    // High-priority alarm channel
    const alarmChannel = AndroidNotificationChannel(
      'alarm_channel',
      'Alarms',
      description: 'Alarm notifications',
      importance: Importance.max,
      playSound: true,
      enableVibration: true,
    );

    await _notifications
        .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>()
        ?.createNotificationChannel(alarmChannel);

    // Bedtime reminder channel
    const bedtimeChannel = AndroidNotificationChannel(
      'bedtime_channel',
      'Bedtime Reminder',
      description: 'Reminds you to go to sleep and start sleep tracking',
      importance: Importance.high,
    );

    await _notifications
        .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>()
        ?.createNotificationChannel(bedtimeChannel);
  }

  /// Schedule a daily bedtime reminder notification at [bedtime].
  ///
  /// The notification payload [_bedtimePayload] is used to navigate to the
  /// sleep-tracking screen when the user taps it.
  static Future<void> scheduleBedtimeReminder(TimeOfDay bedtime) async {
    await cancelBedtimeReminder();

    final now = tz.TZDateTime.now(tz.local);
    var scheduled = tz.TZDateTime(
      tz.local,
      now.year,
      now.month,
      now.day,
      bedtime.hour,
      bedtime.minute,
    );

    // If the time has already passed today, schedule for tomorrow. Use
    // calendar-date arithmetic so DST shifts keep the wall-clock time (#45).
    if (scheduled.isBefore(now)) {
      scheduled = tz.TZDateTime(
        tz.local,
        now.year,
        now.month,
        now.day + 1,
        bedtime.hour,
        bedtime.minute,
      );
    }

    await _notifications.zonedSchedule(
      bedtimeReminderId,
      '🌙 Time for bed!',
      'Tap to start automatic sleep tracking',
      scheduled,
      NotificationDetails(
        android: const AndroidNotificationDetails(
          'bedtime_channel',
          'Bedtime Reminder',
          importance: Importance.high,
          priority: Priority.high,
          icon: '@mipmap/ic_launcher',
        ),
      ),
      androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      uiLocalNotificationDateInterpretation:
          UILocalNotificationDateInterpretation.absoluteTime,
      matchDateTimeComponents: DateTimeComponents.time, // repeat daily
      payload: _bedtimePayload,
    );
  }

  /// Cancel any pending bedtime reminder notification.
  static Future<void> cancelBedtimeReminder() async {
    await _notifications.cancel(bedtimeReminderId);
  }

  /// Cancel every Flutter notification that can belong to [alarmId] (#24).
  ///
  /// One routine for all per-alarm types keeps the ID scheme in one place, so
  /// deleting an alarm cannot leave a snooze or wake-check notification behind
  /// and cancelling one alarm cannot touch another's.
  static Future<void> cancelAllForAlarm(int alarmId) async {
    try {
      await _notifications.cancel(alarmNotificationId(alarmId));
      await _notifications.cancel(snoozeNotificationId(alarmId));
      await _notifications.cancel(wakeCheckNotificationId(alarmId));
    } catch (_) {
      // Best-effort: in tests and before plugin init there is no platform to
      // cancel on; the native alarm cancellation has already succeeded.
    }
  }

  /// Parse an alarm notification payload (`alarmId|missionType|difficulty`)
  /// into the route arguments the ring screen expects (#26), or null when the
  /// payload is malformed.
  static Map<String, dynamic>? parseAlarmPayload(String? payload) {
    if (payload == null || payload.isEmpty) return null;
    final parts = payload.split('|');
    if (parts.length < 3) return null;
    final alarmId = int.tryParse(parts[0]);
    final difficulty = int.tryParse(parts[2]);
    if (alarmId == null || difficulty == null || parts[1].isEmpty) return null;
    return {
      'alarmId': alarmId,
      'missionType': parts[1],
      'difficulty': difficulty,
    };
  }

  static void Function()? _bedtimeTapCallback;
  static void Function(Map<String, dynamic> alarmData)? _alarmTapCallback;
  static String? _pendingPayload;

  /// Register a callback that fires when the bedtime reminder notification
  /// is tapped.  Use this to navigate to the sleep-tracking screen.
  static void setBedtimeTapCallback(void Function() cb) {
    _bedtimeTapCallback = cb;
    _dispatchPendingPayload();
  }

  /// Register a callback that fires when an alarm notification (including a
  /// snooze notification) is tapped (#26).
  static void setAlarmTapCallback(void Function(Map<String, dynamic>) cb) {
    _alarmTapCallback = cb;
    _dispatchPendingPayload();
  }

  /// Store a night-tap payload for the next launch. Used by the background
  /// isolate, which has no UI to route to (#174).
  static Future<void> recordPendingPayload(String? payload) async {
    if (payload == null || payload.isEmpty) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_pendingPayloadKey, payload);
    } catch (_) {
      // Nothing else to do in a background isolate.
    }
  }

  static void _onNotificationTapped(NotificationResponse response) {
    handleNotificationPayload(response.payload);
  }

  /// Route a notification payload to its registered callback. A payload that
  /// arrives before its callback is registered is kept until it is (#173).
  static void handleNotificationPayload(String? payload) {
    if (payload == null || payload.isEmpty) return;
    if (payload == _bedtimePayload) {
      if (_bedtimeTapCallback != null) {
        _bedtimeTapCallback!();
      } else {
        _pendingPayload = payload;
      }
      return;
    }
    final alarmData = parseAlarmPayload(payload);
    if (alarmData != null) {
      if (_alarmTapCallback != null) {
        _alarmTapCallback!(alarmData);
      } else {
        _pendingPayload = payload;
      }
    }
  }

  static void _dispatchPendingPayload() {
    final pending = _pendingPayload;
    if (pending == null) return;
    if (pending == _bedtimePayload && _bedtimeTapCallback != null) {
      _pendingPayload = null;
      _bedtimeTapCallback!();
    } else if (pending != _bedtimePayload && _alarmTapCallback != null) {
      final alarmData = parseAlarmPayload(pending);
      if (alarmData != null) {
        _pendingPayload = null;
        _alarmTapCallback!(alarmData);
      }
    }
  }
}
