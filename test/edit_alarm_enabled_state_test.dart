// Regression test for issue #180: saving an alarm must not re-enable it.
//
// Before the fix, `_save()` force-set `isEnabled = true` on every save, so
// editing a disabled alarm silently turned it back on.

import 'dart:ffi';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:isar/isar.dart';
import 'package:rise/models/alarm.dart';
import 'package:rise/screens/alarm_edit_screen.dart';
import 'package:rise/services/alarm_service.dart';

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

  testWidgets('saving a disabled alarm keeps it disabled', (tester) async {
    final lib = _isarLib();
    if (lib != null) {
      Isar.initializeIsarCore(libraries: {Abi.linuxX64: lib});
    }
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async => null);

    final tempDir = Directory.systemTemp.createTempSync('rise_alarm_edit_test');
    final isar = (await tester.runAsync(
      () => Isar.open([AlarmSchema], directory: tempDir.path),
    ))!;

    final alarm = Alarm.create(time: DateTime(2026, 3, 10, 7, 30))
      ..isEnabled = false;

    await tester.runAsync(() async {
      await isar.writeTxn(() => isar.alarms.put(alarm));
      await AlarmService.initialize(isar);
    });

    await tester.pumpWidget(
      MaterialApp(home: AlarmEditScreen(alarm: alarm, isar: isar, isNew: false)),
    );
    await tester.pump();

    final save = find.byTooltip('Save');
    expect(save, findsOneWidget);
    await tester.tap(save);
    await tester.pump();

    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 300));
    });
    await tester.pump();

    expect(alarm.isEnabled, isFalse,
        reason: 'editing a disabled alarm must not re-enable it');

    // Closing Isar here deadlocks under flutter_test's fake-async zone, so
    // the temp directory is left for the OS temp cleaner. The assertion above
    // is what this test exists for.
    try {
      tempDir.deleteSync(recursive: true);
    } catch (_) {}
  });

  testWidgets('saving an alarm resets its snooze count (#181)', (tester) async {
    final lib = _isarLib();
    if (lib != null) {
      Isar.initializeIsarCore(libraries: {Abi.linuxX64: lib});
    }
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async => true);

    final tempDir = Directory.systemTemp.createTempSync('rise_snooze_reset');
    final isar = (await tester.runAsync(
      () => Isar.open(
        [AlarmSchema],
        directory: tempDir.path,
        name: 'rise_snooze_reset',
      ),
    ))!;

    final alarm = Alarm.create(time: DateTime(2026, 3, 10, 7, 30))
      ..currentSnoozeCount = 2;

    await tester.runAsync(() async {
      await isar.writeTxn(() => isar.alarms.put(alarm));
      await AlarmService.initialize(isar);
    });

    await tester.pumpWidget(
      MaterialApp(
        home: AlarmEditScreen(alarm: alarm, isar: isar, isNew: false),
      ),
    );
    await tester.pump();

    await tester.tap(find.byTooltip('Save'));
    await tester.pump();
    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 300));
    });
    await tester.pump();

    expect(alarm.currentSnoozeCount, 0,
        reason: 'saving the alarm must start a fresh snooze cycle');
    try {
      tempDir.deleteSync(recursive: true);
    } catch (_) {}
  });

  testWidgets('alarm editor has no deceptive Sound picker (#256)', (tester) async {
    final lib = _isarLib();
    if (lib != null) {
      Isar.initializeIsarCore(libraries: {Abi.linuxX64: lib});
    }
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async => true);

    final tempDir = Directory.systemTemp.createTempSync('rise_no_sound_row');
    final isar = (await tester.runAsync(
      () => Isar.open(
        [AlarmSchema],
        directory: tempDir.path,
        name: 'rise_no_sound_row',
      ),
    ))!;

    final alarm = Alarm.create(time: DateTime(2026, 3, 10, 7, 30));

    await tester.runAsync(() async {
      await isar.writeTxn(() => isar.alarms.put(alarm));
      await AlarmService.initialize(isar);
    });

    await tester.pumpWidget(
      MaterialApp(
        home: AlarmEditScreen(alarm: alarm, isar: isar, isNew: false),
      ),
    );
    await tester.pump();

    // The picker persisted soundPath but nothing ever played it, so the row
    // was removed rather than left as a no-op control.
    expect(find.text('Sound'), findsNothing);
    expect(find.text('Default'), findsNothing);

    try {
      tempDir.deleteSync(recursive: true);
    } catch (_) {}
  });
}
