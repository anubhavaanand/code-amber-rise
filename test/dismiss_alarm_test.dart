// Regression tests for the deliberate dismiss affordance on the mission intro
// (#83). A user who wakes up to the wrong alarm or on a holiday can cancel
// without completing a mission, but only after an explicit confirmation.

import 'dart:ffi' show Abi;
import 'dart:io';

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

const channel = MethodChannel('com.rise.app.alarm');

Future<Isar> _openIsar(WidgetTester tester, String name) async {
  final lib = _isarLib();
  if (lib != null) {
    Isar.initializeIsarCore(libraries: {Abi.linuxX64: lib});
  }
  final tempDir = Directory.systemTemp.createTempSync(name);
  addTearDown(() {
    try {
      tempDir.deleteSync(recursive: true);
    } catch (_) {}
  });
  final isar = (await tester.runAsync(() => Isar.open(
        [AlarmSchema, AlarmStatsSchema],
        directory: tempDir.path,
        name: name,
      )))!;
  await tester.runAsync(() => AlarmService.initialize(isar));
  return isar;
}

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 40; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 30)),
    );
    await tester.pump();
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('dismiss action exists, confirms, and cancel keeps ringing (#83)',
      (tester) async {
    tester.view.physicalSize = const Size(800, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    SharedPreferences.setMockInitialValues({});
    final calls = <String>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
      calls.add(call.method);
      return true;
    });
    addTearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null);
    });

    final isar = await _openIsar(tester, 'rise_dismiss_cancel');
    final alarm = Alarm.create(time: DateTime(2026, 1, 1, 7, 0))
      ..missionType = MissionType.math;
    await tester.runAsync(() => isar.writeTxn(() => isar.alarms.put(alarm)));

    await tester.pumpWidget(MaterialApp(
      home: AlarmRingScreen(initialData: {
        'alarmId': alarm.id,
        'missionType': 'math',
        'difficulty': 1,
      }),
    ));
    await _settle(tester);

    // The dismiss affordance is on the mission intro.
    expect(find.text('Dismiss alarm'), findsOneWidget);

    // Tapping it asks for confirmation before doing anything.
    await tester.tap(find.text('Dismiss alarm'));
    await tester.pumpAndSettle();
    expect(find.text('Dismiss alarm?'), findsOneWidget);
    expect(find.text('Keep ringing'), findsOneWidget);

    // Cancelling leaves the alarm ringing on the mission intro.
    await tester.tap(find.text('Keep ringing'));
    await tester.pumpAndSettle();
    expect(find.text('Wake Up!'), findsOneWidget);
    expect(calls, isNot(contains('stopAlarm')));
    expect(find.text('Dismiss alarm'), findsOneWidget);

    await tester.pumpAndSettle(const Duration(seconds: 3));
  });

  testWidgets('confirming dismiss stops the alarm and records the outcome (#83)',
      (tester) async {
    tester.view.physicalSize = const Size(800, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    SharedPreferences.setMockInitialValues({});
    final calls = <String>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
      calls.add(call.method);
      return true;
    });
    addTearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null);
    });

    final isar = await _openIsar(tester, 'rise_dismiss_confirm');
    final alarm = Alarm.create(time: DateTime(2026, 1, 1, 7, 0))
      ..missionType = MissionType.math
      ..currentSnoozeCount = 2;
    await tester.runAsync(() => isar.writeTxn(() => isar.alarms.put(alarm)));

    // A first route so we can verify the ring screen pops back to it.
    await tester.pumpWidget(MaterialApp(
      home: Builder(
        builder: (context) => Scaffold(
          body: Center(
            child: TextButton(
              onPressed: () => Navigator.of(context).push(MaterialPageRoute(
                builder: (_) => AlarmRingScreen(initialData: {
                  'alarmId': alarm.id,
                  'missionType': 'math',
                  'difficulty': 1,
                }),
              )),
              child: const Text('Ring'),
            ),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('Ring'));
    await tester.pumpAndSettle();
    await _settle(tester);

    await tester.tap(find.text('Dismiss alarm'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Dismiss'));
    await _settle(tester);
    await tester.pumpAndSettle();

    expect(calls, contains('stopAlarm'));

    final stats = await tester.runAsync(() => isar.alarmStats.where().findAll());
    expect(stats, hasLength(1));
    expect(stats!.first.dismissed, isTrue);
    expect(stats.first.missionAttempts, 0,
        reason: 'a deliberate dismiss is not a mission attempt');
    expect(stats.first.missionDurationSeconds, 0);
    expect(stats.first.notes, contains('dismissed'));

    final stored = await tester.runAsync(() => isar.alarms.get(alarm.id));
    expect(stored!.currentSnoozeCount, 0,
        reason: 'dismiss resets the snooze cycle');
    expect(stored.isEnabled, isFalse,
        reason: 'a one-time alarm is retired after dismiss');

    // Popped back to the first route.
    expect(find.text('Dismiss alarm'), findsNothing);
    expect(find.text('Ring'), findsOneWidget);

    await tester.pumpAndSettle(const Duration(seconds: 5));
  });

  testWidgets('a failed stop keeps the screen up with an error toast (#83, #164)',
      (tester) async {
    tester.view.physicalSize = const Size(800, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    SharedPreferences.setMockInitialValues({});
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'stopAlarm') {
        throw PlatformException(code: 'stop_failed');
      }
      return true;
    });
    addTearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null);
    });

    final isar = await _openIsar(tester, 'rise_dismiss_fail');
    final alarm = Alarm.create(time: DateTime(2026, 1, 1, 7, 0))
      ..missionType = MissionType.math;
    await tester.runAsync(() => isar.writeTxn(() => isar.alarms.put(alarm)));

    await tester.pumpWidget(MaterialApp(
      home: AlarmRingScreen(initialData: {
        'alarmId': alarm.id,
        'missionType': 'math',
        'difficulty': 1,
      }),
    ));
    await _settle(tester);

    await tester.tap(find.text('Dismiss alarm'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Dismiss'));
    await _settle(tester);

    expect(find.text('Wake Up!'), findsOneWidget);
    expect(find.text('Could not stop the alarm. Try again.'), findsOneWidget);

    await tester.pumpAndSettle(const Duration(seconds: 3));
  });
}
