// Regression tests for the silent-failure cluster in the alarm UX.
//
// #185 — the alarms tab load had no error handling: an Isar error or a locked
//   database threw out of `_load`, leaving the tab spinning forever.
// #193 — starting a nap had no error handling: a failed `scheduleAlarm` left
//   the exception to escape and the already-written alarm row behind, so the
//   UI claimed a nap that was never set.

import 'dart:ffi' show Abi;
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:isar/isar.dart';
import 'package:rise/models/alarm.dart';
import 'package:rise/screens/alarms_tab.dart';
import 'package:rise/screens/nap_timer_screen.dart';
import 'package:rise/services/alarm_service.dart';

/// Locates the native Isar core so these tests can open a real database, the
/// same approach `edit_alarm_enabled_state_test.dart` uses.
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

  testWidgets(
      'the alarms tab shows a retry state instead of spinning when load fails',
      (tester) async {
    final lib = _isarLib();
    if (lib != null) {
      Isar.initializeIsarCore(libraries: {Abi.linuxX64: lib});
    }

    final tempDir =
        Directory.systemTemp.createTempSync('rise_alarms_tab_load_test');
    final isar = (await tester.runAsync(
      () => Isar.open([AlarmSchema], directory: tempDir.path),
    ))!;
    // Close it so the first query throws, simulating the locked/corrupt
    // database #185 describes.
    await tester.runAsync(() => isar.close());

    await tester.pumpWidget(MaterialApp(home: AlarmsTab(isar: isar)));

    // initState kicks off `_load`; its Isar read rejects. Let the real async
    // settle, then rebuild so the catch runs and the error state renders.
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 300)),
    );
    await tester.pump();

    expect(find.text('Could not load your alarms'), findsOneWidget,
        reason: 'a failed load must surface an error, not a spinner');
    expect(find.text('Retry'), findsOneWidget,
        reason: 'the error state must offer a way to try again');

    try {
      tempDir.deleteSync(recursive: true);
    } catch (_) {}
  });

  testWidgets(
      'a nap the OS refuses to arm is cleaned up and reported, not claimed',
      (tester) async {
    // The nap screen is a tall scroll view; use a tall surface so the Start
    // button is laid out like it is on a phone.
    tester.view.physicalSize = const Size(800, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final lib = _isarLib();
    if (lib != null) {
      Isar.initializeIsarCore(libraries: {Abi.linuxX64: lib});
    }

    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'scheduleAlarm') return false; // OS refuses to arm.
      return null;
    });

    final tempDir = Directory.systemTemp.createTempSync('rise_nap_start_test');
    final isar = (await tester.runAsync(
      () => Isar.open([AlarmSchema], directory: tempDir.path),
    ))!;
    await tester.runAsync(() => AlarmService.initialize(isar));

    await tester.pumpWidget(MaterialApp(home: NapTimerScreen(isar: isar)));
    // Let the entrance animations settle so the Start button is laid out.
    await tester.pumpAndSettle();

    final startButton = tester.widget<ElevatedButton>(
      find.widgetWithText(ElevatedButton, 'Start 20 min Nap'),
    );

    // Trigger the handler inside `runAsync` so `_startNap`'s Isar writes run
    // in the real async zone. Isar's native I/O completions are only delivered
    // there, so a handler started in the widget test's fake zone would never
    // finish its write/teardown.
    await tester.runAsync(() async {
      startButton.onPressed!();
      await Future<void>.delayed(const Duration(milliseconds: 600));
    });
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    // The failure is surfaced...
    expect(find.textContaining('Could not start this nap'), findsOneWidget,
        reason: 'a failed nap must tell the user instead of failing silently');
    // ...the screen stays up (no false "nap set" pop)...
    expect(find.text('Nap Timer'), findsOneWidget,
        reason: 'a failed nap must not navigate away as if it succeeded');
    // ...and no phantom alarm row is left behind.
    final remaining =
        await tester.runAsync(() => isar.alarms.where().findAll());
    expect(remaining, isEmpty,
        reason: 'a nap that was never armed must not leave a row in the list');

    try {
      tempDir.deleteSync(recursive: true);
    } catch (_) {}
  });
}