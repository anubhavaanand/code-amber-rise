// Regression tests for the alarm-delete cluster.
//
// #162 — deleteAlarm removed the alarm but left its AlarmStats rows behind, so
//   the stats screens kept counting a deleted alarm in totals, streaks and
//   averages.
// #179 — the editor's `_delete` awaited deleteAlarm unguarded. A failed Isar
//   transaction threw out of the handler with no message, leaving the editor
//   open with no indication that the delete failed.

import 'dart:ffi' show Abi;
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:isar/isar.dart';
import 'package:rise/models/alarm.dart';
import 'package:rise/models/alarm_stats.dart';
import 'package:rise/screens/alarm_edit_screen.dart';
import 'package:rise/services/alarm_service.dart';

/// Locates the native Isar core so these tests can open a real database.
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

  testWidgets('deleting an alarm also deletes its stats (#162)',
      (tester) async {
    final lib = _isarLib();
    if (lib != null) {
      Isar.initializeIsarCore(libraries: {Abi.linuxX64: lib});
    }
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async => true);

    final tempDir = Directory.systemTemp.createTempSync('rise_delete_stats');
    final isar = (await tester.runAsync(
      () => Isar.open(
        [AlarmSchema, AlarmStatsSchema],
        directory: tempDir.path,
        name: 'rise_delete_stats',
      ),
    ))!;
    await tester.runAsync(() => AlarmService.initialize(isar));

    final alarm =
        Alarm.create(time: DateTime(2026, 1, 1, 7, 0))..isEnabled = false;

    await tester.runAsync(() async {
      await isar.writeTxn(() => isar.alarms.put(alarm));
      await isar.writeTxn(() => isar.alarmStats.put(
            AlarmStats.create(
              alarmId: alarm.id,
              scheduledTime: DateTime(2026, 1, 1, 7, 0),
            )..dismissed = true,
          ));
      // Sanity: the stat exists before the delete.
      expect(await isar.alarmStats.where().count(), 1);

      await AlarmService.deleteAlarm(alarm);
    });

    final alarmCount =
        await tester.runAsync(() => isar.alarms.where().count());
    final statsCount =
        await tester.runAsync(() => isar.alarmStats.where().count());
    expect(alarmCount, 0);
    expect(statsCount, 0,
        reason: 'deleting an alarm must remove its stats (#162)');

    try {
      tempDir.deleteSync(recursive: true);
    } catch (_) {}
  });

  testWidgets(
      'a failed alarm delete surfaces an error and keeps the editor open (#179)',
      (tester) async {
    final lib = _isarLib();
    if (lib != null) {
      Isar.initializeIsarCore(libraries: {Abi.linuxX64: lib});
    }
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async => true);

    final tempDir = Directory.systemTemp.createTempSync('rise_delete_fail');
    final isar = (await tester.runAsync(
      () => Isar.open(
        [AlarmSchema, AlarmStatsSchema],
        directory: tempDir.path,
        name: 'rise_delete_fail',
      ),
    ))!;
    await tester.runAsync(() => AlarmService.initialize(isar));

    final alarm =
        Alarm.create(time: DateTime(2026, 1, 1, 7, 0))..isEnabled = false;
    await tester.runAsync(() => isar.writeTxn(() => isar.alarms.put(alarm)));

    await tester.pumpWidget(
      MaterialApp(home: AlarmEditScreen(alarm: alarm, isar: isar, isNew: false)),
    );
    await tester.pump();

    // Close the database so deleteAlarm's transaction throws, simulating the
    // failed Isar transaction #179 describes. The editor does not read from
    // Isar while open, so closing it here only affects the delete.
    await tester.runAsync(() => isar.close());

    // Open the delete confirmation.
    await tester.tap(find.byTooltip('Delete'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    // Confirm the delete; `_delete` then runs deleteAlarm, which throws.
    await tester.tap(find.text('Delete'));
    await tester.pump();
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 200)),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.textContaining('Could not delete this alarm'), findsOneWidget,
        reason: 'a failed delete must surface an error (#179)');
    // The editor is still up (it was not popped as if the delete succeeded).
    expect(find.byTooltip('Save'), findsOneWidget,
        reason: 'a failed delete must keep the editor open (#179)');

    // Let the toast's 2s auto-dismiss timer fire so no timer is left pending
    // when the test tears down.
    await tester.pump(const Duration(seconds: 3));

    try {
      tempDir.deleteSync(recursive: true);
    } catch (_) {}
  });
}