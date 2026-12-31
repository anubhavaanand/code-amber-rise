// Regression test: starting tracking without the sensors_plus platform plugin
// must not escape as an unhandled MissingPluginException from the unawaited
// sampling-period call inside accelerometerEventStream().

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

  const sensorsChannel =
      MethodChannel('dev.fluttercommunity.plus/sensors/method');

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(sensorsChannel, null);
  });

  testWidgets('startTracking survives a missing sensor plugin channel',
      (tester) async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(sensorsChannel, (call) async {
      throw MissingPluginException('no sensors plugin');
    });
    final lib = _isarLib();
    if (lib != null) {
      Isar.initializeIsarCore(libraries: {Abi.linuxX64: lib});
    }
    SharedPreferences.setMockInitialValues({});

    final tempDir = Directory.systemTemp.createTempSync('rise_sensor_guard');
    final isar = (await tester.runAsync(
      () => Isar.open(
        [SleepRecordSchema],
        directory: tempDir.path,
        name: 'rise_sensor_guard',
      ),
    ))!;
    final service = (await tester.runAsync(
      () => SleepTrackingService.initialize(isar),
    ))!;

    service.startTracking();
    await tester.pump();
    final record = await tester.runAsync(() => service.stopTracking());
    expect(record, isNull);
    expect(service.isTracking, isFalse);

    service.dispose();
    try {
      tempDir.deleteSync(recursive: true);
    } catch (_) {}
  });
}
