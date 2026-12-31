// Regression tests for startup ordering (#13), Isar recovery (#139),
// global error reporting (#138) and orientation (#172).

import 'dart:async';
import 'dart:ffi' show Abi;
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:isar/isar.dart';
import 'package:rise/app.dart';
import 'package:rise/models/alarm_stats.dart';
import 'package:rise/models/sleep_record.dart';
import 'package:rise/models/alarm.dart';
import 'package:rise/services/error_reporting.dart';
import 'package:rise/startup_gate.dart';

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
  testWidgets('shows a themed shell before bootstrap resolves (#13)',
      (tester) async {
    final pending = Completer<Isar>();
    await tester.pumpWidget(RiseBootstrap(load: () => pending.future));

    expect(find.byType(MaterialApp), findsOneWidget);
    expect(find.byType(RiseApp), findsNothing);

    // Never complete the future; the shell must already be on screen.
    pending.completeError(StateError('never awaited'));
  });

  testWidgets('a failed bootstrap shows a recoverable error with Retry (#139)',
      (tester) async {
    var calls = 0;
    await tester.pumpWidget(RiseBootstrap(load: () async {
      calls++;
      throw StateError('database locked');
    }));
    await tester.pumpAndSettle();

    expect(calls, 1);
    expect(find.textContaining("Rise couldn't start"), findsOneWidget);
    expect(find.textContaining('database locked'), findsOneWidget);
    expect(find.byKey(const Key('startup-retry')), findsOneWidget);

    await tester.tap(find.byKey(const Key('startup-retry')));
    await tester.pumpAndSettle();
    expect(calls, 2, reason: 'Retry must call bootstrap again');
  });

  testWidgets('Retry recovers into RiseApp once bootstrap succeeds (#139)',
      (tester) async {
    final lib = _isarLib();
    if (lib != null) {
      Isar.initializeIsarCore(libraries: {Abi.linuxX64: lib});
    }
    final tempDir = Directory.systemTemp.createTempSync('rise_startup_gate');
    addTearDown(() => tempDir.deleteSync(recursive: true));

    final isar = (await tester.runAsync(
      () => Isar.open(
        [AlarmSchema, SleepRecordSchema, AlarmStatsSchema, AggregatedStatsSchema],
        directory: tempDir.path,
        name: 'rise_startup_gate',
      ),
    ))!;
    addTearDown(() async => tester.runAsync(isar.close));

    var calls = 0;
    await tester.pumpWidget(RiseBootstrap(load: () async {
      calls++;
      if (calls == 1) throw StateError('transient failure');
      return isar;
    }));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('startup-retry')), findsOneWidget);

    await tester.tap(find.byKey(const Key('startup-retry')));
    // RiseApp shows a spinner while it loads presets, so never pumpAndSettle.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(calls, 2);
    expect(find.byType(RiseApp), findsOneWidget);
  });

  test('installGlobalErrorHandlers routes Flutter and platform errors to log',
      () {
    final captured = <String?>[];
    final original = debugPrint;
    debugPrint = (String? message, {int? wrapWidth}) => captured.add(message);
    final oldFlutter = FlutterError.onError;
    final oldPlatform = PlatformDispatcher.instance.onError;
    addTearDown(() {
      debugPrint = original;
      FlutterError.onError = oldFlutter;
      PlatformDispatcher.instance.onError = oldPlatform;
    });

    installGlobalErrorHandlers();

    FlutterError.onError!(FlutterErrorDetails(exception: StateError('boom')));
    expect(captured.any((m) => m!.contains('FlutterError: Bad state: boom')),
        isTrue);

    final handled =
        PlatformDispatcher.instance.onError!(StateError('zone boom'), StackTrace.current);
    expect(handled, isTrue);
    expect(captured.any((m) => m!.contains('Uncaught platform error')),
        isTrue);
  });

  test('source guards: runApp is not blocked and no portrait lock remains',
      () {
    final mainSrc = File('lib/main.dart').readAsStringSync();
    expect(mainSrc, isNot(contains('await bootstrap()')));
    expect(mainSrc, contains('runApp('));
    expect(mainSrc, contains('installGlobalErrorHandlers'));

    final libFiles = Directory('lib')
        .listSync(recursive: true)
        .whereType<File>()
        .where((f) => f.path.endsWith('.dart'));
    for (final f in libFiles) {
      final src = f.readAsStringSync();
      expect(src, isNot(contains('setPreferredOrientations')),
          reason: '${f.path} still locks orientation (#172)');
    }
  });
}
