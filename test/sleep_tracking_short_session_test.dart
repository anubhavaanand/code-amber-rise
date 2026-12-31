// Regression test for #155: stopping a tracking session that lasted only a
// moment must not write a sleep record.

import 'dart:ffi' show Abi;
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:isar/isar.dart';
import 'package:rise/models/sleep_record.dart';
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

  testWidgets('a seconds-long session is not saved as a sleep record (#155)',
      (tester) async {
    final lib = _isarLib();
    if (lib != null) {
      Isar.initializeIsarCore(libraries: {Abi.linuxX64: lib});
    }
    SharedPreferences.setMockInitialValues({});

    final tempDir = Directory.systemTemp.createTempSync('rise_short_session');
    final isar = (await tester.runAsync(
      () => Isar.open(
        [SleepRecordSchema],
        directory: tempDir.path,
        name: 'rise_short_session',
      ),
    ))!;
    final service = (await tester.runAsync(
      () => SleepTrackingService.initialize(isar),
    ))!;

    service.startTracking();
    final record = await tester.runAsync(() => service.stopTracking());
    expect(record, isNull,
        reason: 'a session shorter than ${minRecordedSessionSeconds}s is noise');
    final stored = await tester.runAsync(() => isar.sleepRecords.where().findAll());
    expect(stored, isEmpty);

    service.dispose();
    try {
      tempDir.deleteSync(recursive: true);
    } catch (_) {}
  });
}
