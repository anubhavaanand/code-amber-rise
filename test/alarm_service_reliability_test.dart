// Regression tests for the alarm-service reliability cluster.
//
// #10  — deleteAlarm ignored a failed native cancel and removed the row, so a
//       deleted alarm could still ring.
// #35  — rescheduleAllAlarms wrote the database once per alarm; now schedules
//       natively first and persists once.
// #46  — earliestSmartFireTime defaulted to 60 minutes instead of the user's
//       sleep_goal_hours preference.
// #49  — getRandomQuote used the clock instead of a random number.
// #156 — recordOutcome swallowed every write error.
// #164 — stopAlarm swallowed native failures so the ring screen dismissed
//       while the alarm kept playing.

import 'dart:ffi' show Abi;
import 'dart:io';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:isar/isar.dart';
import 'package:rise/models/alarm.dart';
import 'package:rise/models/alarm_stats.dart';
import 'package:rise/screens/alarm_ring_screen.dart';
import 'package:rise/services/alarm_service.dart';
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

  Future<Isar> openIsar(WidgetTester tester, String name,
      List<CollectionSchema<dynamic>> schemas) async {
    final lib = _isarLib();
    if (lib != null) {
      Isar.initializeIsarCore(libraries: {Abi.linuxX64: lib});
    }
    final tempDir = Directory.systemTemp.createTempSync('rise_$name');
    final isar = (await tester.runAsync(
      () => Isar.open(schemas, directory: tempDir.path, name: name),
    ))!;
    addTearDown(() {
      try {
        tempDir.deleteSync(recursive: true);
      } catch (_) {}
    });
    return isar;
  }

  testWidgets('deleteAlarm aborts when the native cancel fails (#10)',
      (tester) async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'cancelAlarm') {
        throw PlatformException(code: 'cancel_failed');
      }
      return true;
    });

    final isar =
        await openIsar(tester, 'rise_cancel_fail', [AlarmSchema]);
    await tester.runAsync(() => AlarmService.initialize(isar));

    final alarm =
        Alarm.create(time: DateTime(2026, 1, 1, 7, 0))..isEnabled = false;
    await tester.runAsync(() => isar.writeTxn(() => isar.alarms.put(alarm)));

    await tester.runAsync(() async {
      await expectLater(
        AlarmService.deleteAlarm(alarm),
        throwsA(isA<Exception>()),
      );
      // The row must still be there: the native alarm is still armed.
      expect(await isar.alarms.where().count(), 1);
    });
  });

  testWidgets('rescheduleAllAlarms schedules natively then persists once (#35)',
      (tester) async {
    final calls = <int>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'scheduleAlarm') {
        final id = (call.arguments as Map)['alarmId'] as int;
        calls.add(id);
        // The second alarm is refused by the OS.
        return id != 2;
      }
      return true;
    });

    final isar =
        await openIsar(tester, 'rise_reschedule', [AlarmSchema]);
    await tester.runAsync(() => AlarmService.initialize(isar));

    final a1 = Alarm.create(time: DateTime(2026, 1, 1, 7, 0))
      ..isEnabled = true;
    final a2 = Alarm.create(time: DateTime(2026, 1, 1, 8, 0))
      ..isEnabled = true;
    await tester.runAsync(() async {
      await isar.writeTxn(() async {
        await isar.alarms.put(a1);
        await isar.alarms.put(a2);
      });
      await AlarmService.rescheduleAllAlarms();

      expect(calls.length, 2);
      final stored = await isar.alarms.where().findAll();
      final byId = {for (final a in stored) a.id: a};
      expect(byId[a1.id]!.isEnabled, isTrue,
          reason: 'a successfully armed alarm stays enabled');
      expect(byId[a2.id]!.isEnabled, isFalse,
          reason: 'a refused alarm is rolled back in the single persist');
    });
  });

  testWidgets(
      'earliestSmartFireTime defaults to the sleep_goal_hours preference (#46)',
      (tester) async {
    SharedPreferences.setMockInitialValues({'sleep_goal_hours': 8.0});
    await tester.runAsync(() => AlarmService.loadSleepGoal());

    final time = DateTime(2026, 3, 10, 7);
    final alarm = Alarm.create(time: time)
      ..smartAlarmEnabled = true
      ..smartAlarmWindowMinutes = 120;
    final sleepStart = DateTime(2026, 3, 10, 2);

    // 02:00 + 8 h = 10:00, past the 07:00 alarm, so the alarm time is the
    // floor. The old 60-minute default would have returned the 05:00 window.
    expect(
      AlarmService.earliestSmartFireTime(alarm, sleepStart: sleepStart),
      time,
    );

    // Restore the 8-hour fallback for other tests.
    SharedPreferences.setMockInitialValues({});
    await tester.runAsync(() => AlarmService.loadSleepGoal());
  });

  testWidgets('getRandomQuote is random, not clock-derived (#49)',
      (tester) async {
    final seen = <String>{};
    for (var i = 0; i < 50; i++) {
      seen.add(MotivationalQuotes.getRandomQuote(random: Random(i)));
    }
    expect(seen.length, greaterThan(1),
        reason: 'consecutive calls must not return one constant quote');
    expect(MotivationalQuotes.quotes,
        contains(MotivationalQuotes.getRandomQuote()));
  });

  testWidgets('recordOutcome propagates write failures (#156)', (tester) async {
    final isar = await openIsar(
        tester, 'rise_record_outcome', [AlarmSchema, AlarmStatsSchema]);
    await tester.runAsync(() => AlarmService.initialize(isar));

    await tester.runAsync(() async {
      // Close the database so the stats write fails.
      await isar.close();
      await expectLater(
        AlarmService.recordOutcome(
          alarmId: 1,
          scheduledTime: DateTime(2026, 1, 1, 7, 0),
          snoozeCount: 0,
          missionAttempts: 1,
          missionSeconds: 5,
          dismissed: true,
        ),
        throwsA(anything),
      );
    });
  });

  testWidgets('stopAlarm propagates native failures (#164)', (tester) async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'stopAlarm') {
        throw PlatformException(code: 'stop_failed');
      }
      return true;
    });

    await expectLater(
      AlarmService.stopAlarm(),
      throwsA(isA<PlatformException>()),
    );
  });

  testWidgets('ring screen keeps up and shows the quote (#49, #164)',
      (tester) async {
    tester.view.physicalSize = const Size(800, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'stopAlarm') {
        throw PlatformException(code: 'stop_failed');
      }
      return true;
    });

    final isar = await openIsar(
        tester, 'rise_ring_screen', [AlarmSchema, AlarmStatsSchema]);
    await tester.runAsync(() => AlarmService.initialize(isar));

    final alarm = Alarm.create(time: DateTime(2026, 1, 1, 7, 0))
      ..showMotivationalQuote = true;
    await tester.runAsync(() => isar.writeTxn(() => isar.alarms.put(alarm)));

    await tester.pumpWidget(MaterialApp(
      home: AlarmRingScreen(initialData: {'alarmId': alarm.id}),
    ));
    for (var i = 0; i < 8; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 200)),
      );
      await tester.pump();
    }

    // A motivational quote is shown on the ring screen.
    final quoteFinder = find.byWidgetPredicate((w) =>
        w is Text &&
        w.data != null &&
        MotivationalQuotes.quotes.contains(w.data));
    expect(quoteFinder, findsOneWidget,
        reason: 'an alarm that asks for a quote must show one');

    // Snooze attempts to stop the alarm; when that fails the screen stays up.
    final snooze = find.textContaining('Snooze');
    await tester.runAsync(() async {
      tester.widget<TextButton>(find.ancestor(
        of: snooze,
        matching: find.byType(TextButton),
      )).onPressed!();
      await Future<void>.delayed(const Duration(milliseconds: 200));
    });
    await tester.pump();
    expect(find.text('Wake Up!'), findsOneWidget,
        reason: 'a failed stop must not dismiss the ring screen (#164)');

    await tester.pump(const Duration(seconds: 3));
  });
}
