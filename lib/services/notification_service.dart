import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/timezone.dart' as tz;

class NotificationService {
  static final FlutterLocalNotificationsPlugin _notifications =
      FlutterLocalNotificationsPlugin();

  // Stable notification ID reserved for the bedtime reminder.
  static const int _bedtimeReminderId = 9000;
  
  static Future<void> initialize() async {
    // Android initialization settings
    const androidSettings = AndroidInitializationSettings('@mipmap/ic_launcher');
    
    // Android-only project: no iOS settings are configured.
    const initSettings = InitializationSettings(android: androidSettings);
    
    await _notifications.initialize(
      initSettings,
      onDidReceiveNotificationResponse: _onNotificationTapped,
    );
    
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
  static const String _bedtimePayload = 'bedtime_reminder';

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
      _bedtimeReminderId,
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
    await _notifications.cancel(_bedtimeReminderId);
  }
  

  static void Function()? _bedtimeTapCallback;

  /// Register a callback that fires when the bedtime reminder notification
  /// is tapped.  Use this to navigate to the sleep-tracking screen.
  static void setBedtimeTapCallback(void Function() cb) {
    _bedtimeTapCallback = cb;
  }

  static void _onNotificationTapped(NotificationResponse response) {
    // Bedtime reminder tap → delegate to registered callback.
    if (response.payload == _bedtimePayload) {
      _bedtimeTapCallback?.call();
      return;
    }
    // Other notifications: payload contains alarmId|missionType|difficulty.
  }
}
