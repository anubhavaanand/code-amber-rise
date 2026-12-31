// Regression test for #182: alarm labels have no length validation, so a very
// long name can overflow the alarms list and the notification title. The label
// field now caps input with a maxLength.

import 'dart:ffi' show Abi;
import 'dart:io';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:isar/isar.dart';
import 'package:rise/models/alarm.dart';
import 'package:rise/screens/alarm_edit_screen.dart';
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

  const channel = MethodChannel('com.rise.app.alarm');

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  testWidgets('a very long alarm label is capped by the field (#182)',
      (tester) async {
    // The editor is a tall scroll view; use a tall surface so the label field
    // is built and on-screen.
    tester.view.physicalSize = const Size(800, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final lib = _isarLib();
    if (lib != null) {
      Isar.initializeIsarCore(libraries: {Abi.linuxX64: lib});
    }
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async => true);

    final tempDir = Directory.systemTemp.createTempSync('rise_label_test');
    final isar = (await tester.runAsync(
      () => Isar.open(
        [AlarmSchema],
        directory: tempDir.path,
        name: 'rise_label_test',
      ),
    ))!;
    await tester.runAsync(() => AlarmService.initialize(isar));

    final alarm =
        Alarm.create(time: DateTime(2026, 1, 1, 7, 0))..isEnabled = false;
    await tester.runAsync(() => isar.writeTxn(() => isar.alarms.put(alarm)));

    await tester.pumpWidget(
      MaterialApp(home: AlarmEditScreen(alarm: alarm, isar: isar, isNew: false)),
    );
    await tester.pump();

    final field = find.byType(CupertinoTextField);
    expect(field, findsOneWidget, reason: 'the label field should be built');

    // Type far more than the cap.
    await tester.enterText(field, 'x' * 100);
    await tester.pump();

    final controller = tester.widget<CupertinoTextField>(field).controller;
    expect(controller, isNotNull);
    expect(controller!.text.length, lessThanOrEqualTo(40),
        reason: 'the label field must cap input so it cannot overflow (#182)');

    try {
      tempDir.deleteSync(recursive: true);
    } catch (_) {}
  });
}