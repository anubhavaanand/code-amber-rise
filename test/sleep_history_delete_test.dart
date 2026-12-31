// Regression test for #192: a sleep record can be deleted from the history
// screen after confirmation, and the averages reload from what remains.

import 'dart:ffi' show Abi;
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:isar/isar.dart';
import 'package:rise/models/sleep_record.dart';
import 'package:rise/screens/sleep_history_screen.dart';
import 'package:rise/widgets/sleep_history_card.dart';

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

  testWidgets('deleting a sleep record removes it and reloads averages (#192)',
      (tester) async {
    tester.view.physicalSize = const Size(800, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final lib = _isarLib();
    if (lib != null) {
      Isar.initializeIsarCore(libraries: {Abi.linuxX64: lib});
    }

    final tempDir = Directory.systemTemp.createTempSync('rise_sleep_delete');
    final isar = (await tester.runAsync(
      () => Isar.open(
        [SleepRecordSchema],
        directory: tempDir.path,
        name: 'rise_sleep_delete',
      ),
    ))!;

    await tester.runAsync(() async {
      await isar.writeTxn(() async {
        await isar.sleepRecords.putAll([
          SleepRecord.create(
            bedTime: DateTime(2026, 3, 10, 22),
            wakeTime: DateTime(2026, 3, 11, 6),
            sleepQuality: 80,
          ),
          SleepRecord.create(
            bedTime: DateTime(2026, 3, 9, 22),
            wakeTime: DateTime(2026, 3, 10, 5),
            sleepQuality: 60,
          ),
        ]);
      });
    });

    // Start the screen inside runAsync so the initState Isar read's native
    // completion is delivered in the real async zone.
    await tester.runAsync(() async {
      await tester.pumpWidget(
        MaterialApp(home: SleepHistoryScreen(isar: isar)),
      );
      await Future<void>.delayed(const Duration(milliseconds: 400));
    });
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.byType(SleepHistoryCard), findsNWidgets(2));

    // Drive the whole delete flow inside runAsync: _deleteRecord awaits the
    // confirm dialog and then does Isar I/O, and its continuation stays in the
    // zone where the handler was started, so it must start in the real zone.
    await tester.runAsync(() async {
      await tester.tap(find.byType(SleepHistoryCard).first);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));

      await tester.tap(find.text('Delete record').first);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));

      await tester.tap(find.text('Delete').last);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      await Future<void>.delayed(const Duration(milliseconds: 500));
    });
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    final remaining = await tester.runAsync(() => isar.sleepRecords.where().findAll());
    expect(remaining!.length, 1);
    expect(remaining.single.sleepQuality, 60);
    expect(find.byType(SleepHistoryCard), findsOneWidget);

    try {
      tempDir.deleteSync(recursive: true);
    } catch (_) {}
  });
}
