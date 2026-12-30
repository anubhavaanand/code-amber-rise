// Regression tests for screen-load safety.
//
// #190 — the You tab load had no error handling: a SharedPreferences or Isar
//   failure threw out of `_load`, leaving `_loading` true and the tab on a
//   spinner forever.
// #189 — the stats screen called setState after an await without checking
//   mounted, so leaving the screen while the Isar query ran threw on a
//   disposed State.

import 'dart:ffi' show Abi;
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:isar/isar.dart';
import 'package:rise/models/alarm_stats.dart';
import 'package:rise/models/sleep_record.dart';
import 'package:rise/screens/stats_screen.dart';
import 'package:rise/screens/you_tab.dart';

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

  testWidgets('the You tab shows a retry state instead of spinning when load '
      'fails (#190)', (tester) async {
    final lib = _isarLib();
    if (lib != null) {
      Isar.initializeIsarCore(libraries: {Abi.linuxX64: lib});
    }

    final tempDir = Directory.systemTemp.createTempSync('rise_you_tab_load');
    final isar = (await tester.runAsync(
      () => Isar.open(
        [SleepRecordSchema],
        directory: tempDir.path,
        name: 'rise_you_tab_load',
      ),
    ))!;
    // Close it so the load query throws, simulating the locked/corrupt
    // database #190 describes.
    await tester.runAsync(() => isar.close());

    await tester.pumpWidget(MaterialApp(home: YouTab(isar: isar)));

    // initState kicks off `_load`; its Isar read rejects. Let the real async
    // settle, then rebuild so the catch runs and the error state renders.
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 300)),
    );
    await tester.pump();

    expect(find.text('Could not load your stats'), findsOneWidget,
        reason: 'a failed load must surface an error, not a spinner');
    expect(find.text('Retry'), findsOneWidget,
        reason: 'the error state must offer a way to try again');

    try {
      tempDir.deleteSync(recursive: true);
    } catch (_) {}
  });

  testWidgets(
      'the stats screen survives being left while its query is running (#189)',
      (tester) async {
    final lib = _isarLib();
    if (lib != null) {
      Isar.initializeIsarCore(libraries: {Abi.linuxX64: lib});
    }

    final tempDir = Directory.systemTemp.createTempSync('rise_stats_dispose');
    final isar = (await tester.runAsync(
      () => Isar.open(
        [AlarmStatsSchema],
        directory: tempDir.path,
        name: 'rise_stats_dispose',
      ),
    ))!;
    await tester.runAsync(() => isar.writeTxn(() => isar.alarmStats.put(
          AlarmStats.create(
            alarmId: 1,
            scheduledTime: DateTime(2026, 1, 1, 7, 0),
          )..dismissed = true,
        )));

    final navKey = GlobalKey<NavigatorState>();
    await tester.pumpWidget(
      MaterialApp(navigatorKey: navKey, home: const SizedBox.shrink()),
    );

    // Push the stats screen; its initState starts the Isar query, then we pop
    // it (dispose the State) while that query is still in flight.
    navKey.currentState!.push(
      MaterialPageRoute(builder: (_) => StatsScreen(isar: isar)),
    );
    await tester.pump();
    navKey.currentState!.pop();
    await tester.pumpAndSettle();

    // Let any in-flight query finish. With the mounted guard the late
    // continuation returns instead of calling setState on the disposed State;
    // without it the test framework records a "setState() called after
    // dispose()" exception and the test fails.
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 300)),
    );
    await tester.pump();

    expect(tester.takeException(), isNull,
        reason: 'leaving the stats screen mid-load must not throw (#189)');

    try {
      tempDir.deleteSync(recursive: true);
    } catch (_) {}
  });
}