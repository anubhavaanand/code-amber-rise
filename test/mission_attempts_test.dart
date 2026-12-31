// Regression tests for real mission attempt counts (#20, #255).
//
// The ring screen used to record missionAttempts: 1 on every dismissal and 0
// on every snooze because nothing ever incremented `_missionAttempts`. Mission
// widgets now report failed attempts, and the ring screen counts them.

import 'dart:ffi' show Abi;
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:isar/isar.dart';
import 'package:rise/missions/math_mission.dart';
import 'package:rise/missions/memory_mission.dart';
import 'package:rise/missions/typing_mission.dart';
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

  group('mission failure callbacks', () {
    testWidgets('MathMission reports a wrong answer', (tester) async {
      var failed = 0;
      await tester.pumpWidget(MaterialApp(
        home: MathMission(
          difficulty: 1,
          onComplete: () {},
          onAttemptFailed: () => failed++,
        ),
      ));
      await tester.pumpAndSettle();

      // Difficulty 1 is single-digit addition, so 999 is never correct.
      await tester.enterText(find.byType(TextField), '999');
      await tester.tap(find.text('Submit'));
      await tester.pump();
      expect(failed, 1);

      await tester.pump(const Duration(milliseconds: 500));
    });

    testWidgets('TypingMission reports a wrong input', (tester) async {
      var failed = 0;
      await tester.pumpWidget(MaterialApp(
        home: TypingMission(
          difficulty: 1,
          onComplete: () {},
          onAttemptFailed: () => failed++,
        ),
      ));
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField), 'not the sentence');
      await tester.tap(find.text('Submit'));
      await tester.pump();
      expect(failed, 1);

      await tester.pump(const Duration(milliseconds: 600));
    });

    testWidgets('MemoryMission reports a mismatched pair', (tester) async {
      var failed = 0;
      // The card order is random; a fresh game mismatches with probability 2/3,
      // so a handful of trials is sufficient to exercise the mismatch path.
      for (var trial = 0; trial < 30 && failed == 0; trial++) {
        await tester.pumpWidget(MaterialApp(
          home: MemoryMission(
            key: ValueKey('trial$trial'),
            difficulty: 1,
            onComplete: () {},
            onAttemptFailed: () => failed++,
          ),
        ));
        await tester.pumpAndSettle();

        final cards = find.descendant(
          of: find.byType(GridView),
          matching: find.byType(GestureDetector),
        );
        await tester.tap(cards.at(0));
        await tester.pump();
        await tester.tap(cards.at(1));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 700));
        await tester.pumpAndSettle();
      }
      expect(failed, 1);
    });
  });

  testWidgets('ring screen counts failed attempts and records them (#20, #255)',
      (tester) async {
    tester.view.physicalSize = const Size(800, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    SharedPreferences.setMockInitialValues({});
    const channel = MethodChannel('com.rise.app.alarm');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async => true);
    addTearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null);
    });

    final lib = _isarLib();
    if (lib != null) {
      Isar.initializeIsarCore(libraries: {Abi.linuxX64: lib});
    }
    final tempDir = Directory.systemTemp.createTempSync('rise_attempts');
    addTearDown(() {
      try {
        tempDir.deleteSync(recursive: true);
      } catch (_) {}
    });
    final isar = (await tester.runAsync(() => Isar.open(
          [AlarmSchema, AlarmStatsSchema],
          directory: tempDir.path,
          name: 'rise_attempts',
        )))!;
    await tester.runAsync(() => AlarmService.initialize(isar));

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
    await tester.pumpAndSettle();

    await tester.tap(find.text('Start Mission'));
    await tester.pumpAndSettle();

    // Read the generated problem (difficulty 1: "a + b") and answer wrongly.
    final operation = tester
        .widgetList<Text>(find.byType(Text))
        .firstWhere((t) => t.style?.fontSize == 48)
        .data!;
    final parts = operation.split('+').map((s) => int.parse(s.trim())).toList();
    final answer = parts[0] + parts[1];

    await tester.enterText(find.byType(TextField), '${answer + 1}');
    await tester.tap(find.text('Submit'));
    await tester.pump(const Duration(milliseconds: 400));

    // Answer correctly on the retry: one failed attempt + one success = 2.
    await tester.enterText(find.byType(TextField), '$answer');
    await tester.tap(find.text('Submit'));
    await tester.pump(const Duration(milliseconds: 600));
    for (var i = 0; i < 4; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pump();
    }

    final stats = await tester.runAsync(
      () => isar.alarmStats.where().findAll(),
    );
    expect(stats, hasLength(1));
    expect(stats!.first.dismissed, isTrue);
    expect(stats.first.missionAttempts, 2,
        reason: 'one wrong answer plus the successful attempt');

    // Drain the dismissal snackbar timer before the test ends.
    await tester.pumpAndSettle(const Duration(seconds: 5));
  });
}
