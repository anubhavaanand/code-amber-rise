import 'package:flutter/foundation.dart' show defaultTargetPlatform;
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
import 'screens/night_clock_screen.dart';
import 'services/alarm_service.dart';
import 'services/log.dart';
import 'services/notification_service.dart';
import 'services/sleep_tracking_service.dart';

/// Boots the app: timezone data, Isar and services.
///
/// Returns the open [Isar] instance the widget tree is built on. Kept apart
/// from [main] so the init order is readable in one place. Permissions are
/// requested separately ([requestStartupPermissions]) so they never delay the
/// first frame (#13), and no orientation lock is applied (#172).
Future<Isar> bootstrap() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Initialize timezone data
  initializeTimeZones();
  // Point the timezone package at the device's zone. Without this, `tz.local`
  // stays UTC and every zoned notification (bedtime reminder, snooze) is
  // scheduled hours away from the user's wall clock.
  await _setDeviceTimezone();

  // Initialize Isar database (#139): a transient lock/corruption gets one
  // retry; if it still fails the error propagates to the startup gate, which
  // shows a recoverable Retry screen instead of crashing before runApp.
  final dir = await getApplicationDocumentsDirectory();
  final isar = await _openIsar(dir.path);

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
          builder: (_) => const NightClockScreen(autoStart: true),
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

  return isar;
}

/// Opens Isar, retrying once after a short delay on failure (#139).
Future<Isar> _openIsar(String directory) async {
  final schemas = [
    AlarmSchema,
    SleepRecordSchema,
    AlarmStatsSchema,
  ];
  try {
    return await Isar.open(schemas, directory: directory);
  } catch (e) {
    logError('Isar.open failed, retrying once: $e');
    await Future<void>.delayed(const Duration(milliseconds: 500));
    return Isar.open(schemas, directory: directory);
  }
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

/// Requests the startup permissions after the UI is up (#13).
///
/// Never awaited by [bootstrap] and never allowed to throw: a denied or
/// unavailable permission plugin must not break a running app.
Future<void> requestStartupPermissions() async {
  try {
    // Request notification permissions
    await Permission.notification.request();

    // Android-specific permissions
    if (await Permission.scheduleExactAlarm.isDenied) {
      await Permission.scheduleExactAlarm.request();
    }

    // Battery optimisation exemption (#169): without it Doze can still defer
    // the alarm and the service start on aggressive OEM builds. The permission
    // only exists on Android.
    if (defaultTargetPlatform == TargetPlatform.android &&
        await Permission.ignoreBatteryOptimizations.isDenied) {
      await Permission.ignoreBatteryOptimizations.request();
    }
  } catch (e) {
    logError('Permission request failed: $e');
  }

  // Camera permission is NOT requested here (#140): only photo/barcode missions
  // need it, so it is requested lazily when one of those missions starts rather
  // than prompting every user on every launch.
}