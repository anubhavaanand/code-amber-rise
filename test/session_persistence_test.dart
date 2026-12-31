// Regression test for #219: an active sleep tracking session must survive a
// process kill via a SharedPreferences checkpoint.

import 'dart:ffi' show Abi;
import 'dart:io';

import 'package:flutter/services.dart';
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

  // No sensor plugin in the test host: silence the platform channel noise.
  for (final name in const [
    'dev.fluttercommunity.plus/sensors/method',
    'dev.fluttercommunity.plus/sensors/accelerometer',
  ]) {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(MethodChannel(name), (call) async => null);
  }

  final lib = _isarLib();
  if (lib != null) {
    Isar.initializeIsarCore(libraries: {Abi.linuxX64: lib});
  }

  Future<Isar> openIsar(WidgetTester tester, String name) async {
    final tempDir = Directory.systemTemp.createTempSync('rise_$name');
    return (await tester.runAsync(
      () => Isar.open([SleepRecordSchema], directory: tempDir.path, name: name),
    ))!;
  }

  testWidgets('active session checkpoint is restored after dispose and cleared on stop (#219)',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    final isar = await openIsar(tester, 'rise_persist_restore');
    final service = (await tester.runAsync(
      () => SleepTrackingService.initialize(isar),
    ))!;

    final bedTime = DateTime.fromMillisecondsSinceEpoch(
        DateTime.now().subtract(const Duration(minutes: 30)).millisecondsSinceEpoch);
    service.startTracking(detectedBedTime: bedTime);
    await tester.runAsync(() => service.persistSessionCheckpoint());

    // Simulate the process being killed: dispose without stopping.
    service.dispose();
    await tester.runAsync(() async {
      await Future<void>.delayed(Duration.zero);
    });

    final restored = (await tester.runAsync(
      () => SleepTrackingService.initialize(isar),
    ))!;
    expect(restored.isTracking, isTrue);
    expect(restored.bedTime, bedTime);

    final record = await tester.runAsync(() => restored.stopTracking());
    expect(record, isNotNull);
    expect(record!.bedTime, bedTime);

    // Checkpoint is cleared on normal stop.
    final prefs = (await tester.runAsync(SharedPreferences.getInstance))!;
    expect(prefs.getString('active_sleep_session'), isNull);

    final restoredAgain = (await tester.runAsync(
      () => SleepTrackingService.initialize(isar),
    ))!;
    expect(restoredAgain.isTracking, isFalse);

    restored.dispose();
    await tester.runAsync(() => isar.close());
  });

  testWidgets('malformed checkpoint is discarded, not fatal (#219)', (tester) async {
    SleepTrackingService.disposeInstance();
    SharedPreferences.setMockInitialValues({
      'active_sleep_session': '{not json',
    });
    final isar = await openIsar(tester, 'rise_persist_malformed');
    final service = (await tester.runAsync(
      () => SleepTrackingService.initialize(isar),
    ))!;
    expect(service.isTracking, isFalse);
    final prefs = (await tester.runAsync(SharedPreferences.getInstance))!;
    expect(prefs.getString('active_sleep_session'), isNull);
    service.dispose();
    await tester.runAsync(() => isar.close());
  });
}
