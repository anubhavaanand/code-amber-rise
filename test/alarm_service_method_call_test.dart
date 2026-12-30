// Regression test for #159: the native→Dart method-call handler carried an
// 'alarmTriggered' case that dereferenced `call.arguments` unguarded and
// updated `lastTriggered`, even though nothing in the native layer ever sent
// it. The case is removed, so an unexpected native call now falls through to
// the default branch and is answered cleanly instead of throwing.

import 'dart:ffi' show Abi;
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:isar/isar.dart';
import 'package:rise/models/alarm.dart';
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

  testWidgets(
      'an unexpected native alarmTriggered call is answered without throwing '
      '(#159)', (tester) async {
    final lib = _isarLib();
    if (lib != null) {
      Isar.initializeIsarCore(libraries: {Abi.linuxX64: lib});
    }

    final tempDir = Directory.systemTemp.createTempSync('rise_native_call');
    final isar = (await tester.runAsync(
      () => Isar.open(
        [AlarmSchema],
        directory: tempDir.path,
        name: 'rise_native_call',
      ),
    ))!;
    await tester.runAsync(() => AlarmService.initialize(isar));

    // Simulate the native side sending 'alarmTriggered' with no arguments —
    // the exact call that used to throw before reaching the database.
    const codec = StandardMethodCodec();
    ByteData? response;
    await TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .handlePlatformMessage(
      'com.rise.app.alarm',
      codec.encodeMethodCall(const MethodCall('alarmTriggered')),
      (data) => response = data,
    );
    await tester.pump();

    // Answered with a success envelope (null result): no exception, and
    // decodeEnvelope would throw a PlatformException on an error envelope.
    expect(response, isNotNull, reason: 'the call must be answered');
    expect(codec.decodeEnvelope(response!), isNull,
        reason: 'an unexpected native call must not error (#159)');

    try {
      tempDir.deleteSync(recursive: true);
    } catch (_) {}
  });
}