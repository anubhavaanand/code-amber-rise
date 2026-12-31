// Regression test for #70: a barcode registered during a mission is persisted
// on that alarm's missionData instead of a global preference.

import 'dart:convert';
import 'dart:ffi' show Abi;
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:isar/isar.dart';
import 'package:rise/models/alarm.dart';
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

  testWidgets('setBarcodeTarget stores the target on the alarm missionData (#70)',
      (tester) async {
    final lib = _isarLib();
    if (lib != null) {
      Isar.initializeIsarCore(libraries: {Abi.linuxX64: lib});
    }

    final tempDir = Directory.systemTemp.createTempSync('rise_barcode_target');
    final isar = (await tester.runAsync(
      () => Isar.open(
        [AlarmSchema],
        directory: tempDir.path,
        name: 'rise_barcode_target',
      ),
    ))!;
    await tester.runAsync(() => AlarmService.initialize(isar));

    final alarm = Alarm.create(time: DateTime(2026, 3, 10, 7));
    await tester.runAsync(() => isar.writeTxn(() => isar.alarms.put(alarm)));

    await tester.runAsync(
      () => AlarmService.setBarcodeTarget(alarm.id, 'KITCHEN-OATS'),
    );

    final stored = (await tester.runAsync(() => isar.alarms.get(alarm.id)))!;
    final data = jsonDecode(stored.missionData!) as Map<String, dynamic>;
    expect(data['registeredBarcode'], 'KITCHEN-OATS');

    try {
      tempDir.deleteSync(recursive: true);
    } catch (_) {}
  });
}
