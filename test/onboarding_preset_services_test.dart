// Regression test for #121: applying a preset must push its defaults into the
// running sleep-tracking service and sync the bedtime reminder notification,
// not wait for the next launch.

import 'dart:ffi' show Abi;
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
// ignore: depend_on_referenced_packages
import 'package:flutter_local_notifications_platform_interface/flutter_local_notifications_platform_interface.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:isar/isar.dart';
import 'package:rise/models/persona_preset.dart';
import 'package:rise/models/sleep_record.dart';
import 'package:rise/services/notification_service.dart';
import 'package:rise/services/preset_service.dart';
import 'package:rise/services/sleep_tracking_service.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest.dart' show initializeTimeZones;

String? _isarLib() {
  final env = Platform.environment['ISAR_LIB'];
  if (env != null && File(env).existsSync()) return env;
  final home = Platform.environment['HOME'];
  if (home == null) return null;
  final hosted = Directory('$home/.pub-cache/hosted/pub.dev');
  if (!hosted.existsSync()) return null;
  for (final e in hosted.listSync()) {
    if (e is Directory && e.path.contains('isar_flutter_libs-')) {
      final lib = File('${e.path}/linux/libisar.so');
      if (lib.existsSync()) return lib.path;
    }
  }
  return null;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  initializeTimeZones();

  late List<String> notificationCalls;
  late List<Object?> notificationArgs;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    notificationCalls = [];
    notificationArgs = [];

    // Run as Android so flutter_local_notifications dispatches its calls over
    // the MethodChannel, where they can be recorded without a platform.
    FlutterLocalNotificationsPlatform.instance =
        AndroidFlutterLocalNotificationsPlugin();
    addTearDown(() {
      SleepTrackingService.disposeInstance();
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
        const MethodChannel('dexterous.com/flutter/local_notifications'),
        null,
      );
    });
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('dexterous.com/flutter/local_notifications'),
      (call) async {
        notificationCalls.add(call.method);
        notificationArgs.add(call.arguments);
        return null;
      },
    );
  });

  testWidgets(
      'applying a preset reloads sleep settings and schedules the reminder',
      (tester) async {
    final lib = _isarLib();
    if (lib != null) {
      Isar.initializeIsarCore(libraries: {Abi.linuxX64: lib});
    }
    final tempDir = Directory.systemTemp.createTempSync('rise_preset_121');
    addTearDown(() {
      try {
        tempDir.deleteSync(recursive: true);
      } catch (_) {}
    });
    final isar = (await tester.runAsync(
      () => Isar.open([SleepRecordSchema],
          directory: tempDir.path, name: 'rise_preset_121'),
    ))!;

    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    final service = (await tester.runAsync(
      () => SleepTrackingService.initialize(isar),
    ))!;
    expect(service.autoSleepTrackingEnabled, isFalse);
    expect(service.bedtimeReminderEnabled, isFalse);

    // student: bedtime_reminder true, bedtime 23:30, auto tracking true.
    await PresetService.applyAndRefresh(presetById('student'));

    expect(service.autoSleepTrackingEnabled, isTrue);
    expect(service.bedtimeReminderEnabled, isTrue);
    expect(service.bedtime, const TimeOfDay(hour: 23, minute: 30));
    expect(notificationCalls, contains('zonedSchedule'));

    // shift-worker turns the reminder off and must cancel it instead.
    notificationCalls.clear();
    await PresetService.applyAndRefresh(presetById('shift-worker'));
    expect(service.bedtimeReminderEnabled, isFalse);
    expect(notificationCalls, contains('cancel'));
    expect(
      notificationArgs.any((a) =>
          a is Map && a['id'] == NotificationService.bedtimeReminderId),
      isTrue,
      reason: 'cancelling the reminder must target its notification id',
    );

    service.dispose();
    debugDefaultTargetPlatformOverride = null;
  });
}
