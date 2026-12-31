// Regression test for #194: an active nap can be cancelled from the nap
// screen, removing its alarm row and stats.

import 'dart:ffi' show Abi;
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:isar/isar.dart';
import 'package:rise/models/alarm.dart';
import 'package:rise/models/alarm_stats.dart';
import 'package:rise/screens/nap_timer_screen.dart';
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

  testWidgets('cancelling an active nap from the nap screen removes it (#194)',
      (tester) async {
    tester.view.physicalSize = const Size(800, 2000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final lib = _isarLib();
    if (lib != null) {
      Isar.initializeIsarCore(libraries: {Abi.linuxX64: lib});
    }
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('com.rise.app.alarm'),
      (call) async => true,
    );

    final tempDir = Directory.systemTemp.createTempSync('rise_nap_cancel');
    final isar = (await tester.runAsync(
      () => Isar.open(
        [AlarmSchema, AlarmStatsSchema],
        directory: tempDir.path,
        name: 'rise_nap_cancel',
      ),
    ))!;
    await tester.runAsync(() async {
      await isar.writeTxn(() => isar.alarms.put(Alarm.createNap(
            durationMinutes: 20,
          )));
      await AlarmService.initialize(isar);
    });

    await tester.runAsync(() async {
      await tester.pumpWidget(MaterialApp(home: NapTimerScreen(isar: isar)));
      await Future<void>.delayed(const Duration(milliseconds: 400));
    });
    await tester.pump();
    await tester.pumpAndSettle();

    expect(find.textContaining('Nap active'), findsOneWidget);
    // #53: the active nap shows a live countdown.
    expect(find.textContaining('left'), findsOneWidget);
    expect(find.text('Cancel active nap'), findsOneWidget);

    // Drive confirm + delete inside runAsync so the Isar write runs in the
    // real async zone.
    await tester.runAsync(() async {
      await tester.tap(find.text('Cancel active nap'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      await tester.tap(find.text('Cancel nap'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      await Future<void>.delayed(const Duration(milliseconds: 400));
    });
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    final remaining = await tester.runAsync(
      () => isar.alarms.where().findAll(),
    );
    expect(remaining, isEmpty,
        reason: 'cancelling the nap must remove its alarm row');
    expect(find.textContaining('Nap active'), findsNothing);

    try {
      tempDir.deleteSync(recursive: true);
    } catch (_) {}
  });
}
