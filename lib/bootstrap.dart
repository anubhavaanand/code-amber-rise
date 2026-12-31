import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:isar/isar.dart';
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:timezone/data/latest.dart' show initializeTimeZones;
import 'package:timezone/timezone.dart' as tz;

import 'app.dart';
import 'models/alarm.dart';
import 'models/alarm_stats.dart';
import 'models/sleep_record.dart';
import 'screens/sleep_tracking_screen.dart';
import 'services/alarm_service.dart';
import 'services/notification_service.dart';
import 'services/sleep_tracking_service.dart';

/// Boots the app: timezone data, Isar, services, permissions, orientation.
///
/// Returns the open [Isar] instance the widget tree is built on. Kept apart
/// from [main] so the init order is readable in one place.
Future<Isar> bootstrap() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Initialize timezone data
  initializeTimeZones();
  // Point the timezone package at the device's zone. Without this, `tz.local`
  // stays UTC and every zoned notification (bedtime reminder, snooze) is
  // scheduled hours away from the user's wall clock.
  await _setDeviceTimezone();

  // Initialize Isar database
  final dir = await getApplicationDocumentsDirectory();
  final isar = await Isar.open(
    [AlarmSchema, SleepRecordSchema, AlarmStatsSchema, AggregatedStatsSchema],
    directory: dir.path,
  );

  // Initialize notification service
  await NotificationService.initialize();

  // Initialize alarm service
  await AlarmService.initialize(isar);

  // Initialize sleep tracking service
  await SleepTrackingService.initialize(isar);

  // Wire bedtime notification tap → navigate to sleep tracking with autoStart
  NotificationService.setBedtimeTapCallback(() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      navigatorKey.currentState?.push(
        MaterialPageRoute(
          builder: (_) => SleepTrackingScreen(isar: isar, autoStart: true),
        ),
      );
    });
  });

  // Alarm/snooze notification tap → ring screen (#26)
  NotificationService.setAlarmTapCallback((alarmData) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      navigatorKey.currentState?.pushNamed('/alarm-ring', arguments: alarmData);
    });
  });

  // Request critical permissions
  await _requestPermissions();

  // Lock orientation to portrait
  await SystemChrome.setPreferredOrientations([
    DeviceOrientation.portraitUp,
  ]);

  return isar;
}

/// Sets the timezone package's local location from the device's IANA zone.
///
/// Falls back silently: if the channel is unavailable (e.g. in a widget test)
/// the app keeps running on whatever `tz.initializeTimeZones()` chose.
Future<void> _setDeviceTimezone() async {
  try {
    const channel = MethodChannel('com.rise.app.alarm');
    final zoneId = await channel.invokeMethod<String>('getDeviceTimeZone');
    if (zoneId != null && zoneId.isNotEmpty) {
      tz.setLocalLocation(tz.getLocation(zoneId));
    }
  } catch (_) {
    // Channel not available; leave the default local location.
  }
}

Future<void> _requestPermissions() async {
  // Request notification permissions
  await Permission.notification.request();

  // Android-specific permissions
  if (await Permission.scheduleExactAlarm.isDenied) {
    await Permission.scheduleExactAlarm.request();
  }

  // Camera permission is NOT requested here (#140): only photo/barcode missions
  // need it, so it is requested lazily when one of those missions starts rather
  // than prompting every user on every launch.
}