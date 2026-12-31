// Regression tests for #52: a nap alarm lives in the same Isar collection as a
// regular alarm, but must stay out of the regular alarm list, the next-alarm
// card, and boot rescheduling, and must be retired after it fires.

import 'dart:ffi' show Abi;
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:isar/isar.dart';
import 'package:rise/models/alarm.dart';
import 'package:rise/models/sleep_record.dart';
import 'package:rise/screens/alarms_tab.dart';
import 'package:rise/services/alarm_service.dart';
import 'package:rise/services/sleep_tracking_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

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

  const channel = MethodChannel('com.rise.app.alarm');

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  Future<Isar> openIsar(WidgetTester tester, String name) async {
    final lib = _isarLib();
    if (lib != null) {
      Isar.initializeIsarCore(libraries: {Abi.linuxX64: lib});
    }
    final tempDir = Directory.systemTemp.createTempSync('rise_$name');
    final isar = (await tester.runAsync(
      () => Isar.open(
        [AlarmSchema, SleepRecordSchema],
        directory: tempDir.path,
        name: name,
      ),
    ))!;
    addTearDown(() {
      try {
        tempDir.deleteSync(recursive: true);
      } catch (_) {}
    });
    return isar;
  }

  testWidgets('rescheduleAllAlarms skips nap alarms and still arms regular ones',
      (tester) async {
    final calls = <int>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'scheduleAlarm') {
        calls.add((call.arguments as Map)['alarmId'] as int);
        return true;
      }
      return true;
    });

    final isar = await openIsar(tester, 'rise_nap_reschedule');
    await tester.runAsync(() => AlarmService.initialize(isar));

    final regular = Alarm.create(
      time: DateTime.now().add(const Duration(hours: 1)),
    )..isEnabled = true;
    final nap = Alarm.createNap(durationMinutes: 20);
    await tester.runAsync(() async {
      await isar.writeTxn(() async {
        await isar.alarms.put(regular);
        await isar.alarms.put(nap);
      });
      calls.clear();
      await AlarmService.rescheduleAllAlarms();
    });

    expect(calls, [regular.id],
        reason: 'only the regular alarm may be armed at boot (#52)');
  });

  testWidgets('rearmAfterDismiss retires a nap even if it repeats',
      (tester) async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async => true);

    final isar = await openIsar(tester, 'rise_nap_rearm');
    await tester.runAsync(() => AlarmService.initialize(isar));

    final nap = Alarm.createNap(durationMinutes: 20)
      ..repeatDays = [0, 1, 2, 3, 4, 5, 6];
    await tester.runAsync(() async {
      await isar.writeTxn(() => isar.alarms.put(nap));
      await AlarmService.rearmAfterDismiss(nap.id);
    });

    final stored = await tester.runAsync(() => isar.alarms.get(nap.id));
    expect(stored!.isEnabled, isFalse,
        reason: 'a fired nap must be disabled, never re-armed (#52)');
  });

  testWidgets('AlarmsTab hides nap alarms and never makes one the next alarm',
      (tester) async {
    tester.view.physicalSize = const Size(800, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    SharedPreferences.setMockInitialValues({});
    final isar = await openIsar(tester, 'rise_nap_tab');
    await tester.runAsync(() => AlarmService.initialize(isar));
    await tester.runAsync(() => SleepTrackingService.initialize(isar));

    final nap = Alarm.createNap(durationMinutes: 20);
    final regular = Alarm.create(
      time: DateTime.now().add(const Duration(hours: 3)),
    )..label = 'Regular Wake';
    await tester.runAsync(() => isar.writeTxn(() async {
          await isar.alarms.put(nap);
          await isar.alarms.put(regular);
        }));

    await tester.runAsync(() async {
      await tester.pumpWidget(MaterialApp(home: AlarmsTab(isar: isar)));
      await Future<void>.delayed(const Duration(milliseconds: 400));
    });
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.text('Regular Wake'), findsOneWidget);
    expect(find.text('Nap Alarm'), findsNothing,
        reason: 'nap timers must not show in the regular alarm list (#52)');
  });
}
