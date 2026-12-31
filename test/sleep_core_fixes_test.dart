// Regression tests for the sleep tracking core fixes:
//   #42 one SleepPhase enum, #62 shared thresholds, #148 dispose lifecycle,
//   #150 initial state on the state stream, #153 no fabricated REM,
//   #154 timestamped hypnogram buckets, #188 SleepTab refresh,
//   #220 bedtime-window auto-detection.

import 'dart:ffi' show Abi;
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:isar/isar.dart';
import 'package:rise/models/sleep_record.dart';
import 'package:rise/screens/sleep_tab.dart';
import 'package:rise/services/sleep_phase_detector.dart';
import 'package:rise/services/sleep_tracking_service.dart';
import 'package:rise/widgets/hypnogram.dart';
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

/// Provides a quiet accelerometer channel so starting a session in a test
/// does not hit a MissingPluginException from sensors_plus.
void _mockAccelerometer() {
  const channel =
      EventChannel('dev.fluttercommunity.plus/sensors/accelerometer');
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockStreamHandler(
    channel,
    MockStreamHandler.inline(
      onListen: (Object? args, MockStreamHandlerEventSink sink) {},
    ),
  );
  const methodChannel = MethodChannel('dev.fluttercommunity.plus/sensors/method');
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(methodChannel, (_) async => null);
}

Future<Isar> _openIsar(WidgetTester tester, String name) async {
  final lib = _isarLib();
  if (lib != null) {
    Isar.initializeIsarCore(libraries: {Abi.linuxX64: lib});
  }
  final tempDir = Directory.systemTemp.createTempSync('rise_$name');
  addTearDown(() {
    try {
      tempDir.deleteSync(recursive: true);
    } catch (_) {}
  });
  final isar = await tester.runAsync(
    () => Isar.open([SleepRecordSchema], directory: tempDir.path, name: name),
  );
  return isar!;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('#42 one SleepPhase enum', () {
    test('the detector reports the model SleepPhase type', () {
      // Compiles only when both files share a single enum.
      final SleepPhase phase = SleepPhaseDetector().addSample(9.8);
      expect(phase, SleepPhase.unknown);
    });
  });

  group('#62 shared thresholds', () {
    test('thresholds are the single source on SleepPhase', () {
      expect(SleepPhase.awakeThreshold, 1.5);
      expect(SleepPhase.lightThreshold, 0.8);
    });

    test('fromMovement classifies with those thresholds', () {
      expect(SleepPhase.fromMovement(2.0), SleepPhase.awake);
      expect(SleepPhase.fromMovement(1.5), SleepPhase.light);
      expect(SleepPhase.fromMovement(1.0), SleepPhase.light);
      expect(SleepPhase.fromMovement(0.8), SleepPhase.deep);
      expect(SleepPhase.fromMovement(-1), SleepPhase.unknown);
      expect(SleepPhase.fromMovement(double.nan), SleepPhase.unknown);
    });
  });

  group('#153 no fabricated REM', () {
    test('actigraphy never yields REM', () {
      // Every movement value maps to awake/light/deep/unknown, and the enum has
      // no REM value at all.
      expect(SleepPhase.values.map((p) => p.name), isNot(contains('rem')));
      for (final value in [0.0, 0.2, 0.5, 0.9, 1.2, 2.0]) {
        expect(SleepPhase.fromMovement(value), isNot(SleepPhase.unknown));
      }
    });
  });

  group('#154 timestamped buckets', () {
    test('bucketBoundary flushes only after a full wall-clock bucket', () {
      final start = DateTime(2026, 1, 1, 22, 0);
      expect(
        SleepTrackingService.bucketBoundary(
          start.add(const Duration(minutes: 9, seconds: 59)),
          start,
        ),
        isNull,
      );
      final now = start.add(const Duration(minutes: 10, seconds: 5));
      expect(SleepTrackingService.bucketBoundary(now, start), now);
    });

    test('record stores bucket timestamps alongside movement', () {
      final record = SleepRecord.create(
        bedTime: DateTime(2026, 1, 1, 22),
        wakeTime: DateTime(2026, 1, 2, 6),
        movementData: [0.1, 2.0],
        movementTimestamps: [1000, 601000],
      );
      expect(record.movementTimestamps, [1000, 601000]);
    });

    testWidgets('hypnogram renders irregular timestamps without crashing',
        (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Hypnogram(
              movement: const [0.1, 2.0, 0.1],
              // A long gap between bucket 1 and 2 (throttled sampling).
              timestamps: const [0, 600000, 3600000],
            ),
          ),
        ),
      );
      expect(find.byType(Hypnogram), findsOneWidget);
    });
  });

  group('#150 state stream replays initial state', () {
    testWidgets('new listener receives the current state immediately',
        (tester) async {
      SharedPreferences.setMockInitialValues({});
      _mockAccelerometer();
      final isar = await _openIsar(tester, 'rise_state_stream');
      final service =
          (await tester.runAsync(() => SleepTrackingService.initialize(isar)))!;

      final events = <bool>[];
      final sub = service.stateStream.listen((s) => events.add(s.isTracking));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 100)),
      );
      expect(events, isNotEmpty, reason: 'initial state must be replayed (#150)');
      expect(events.first, isFalse);
      expect(service.state.isTracking, isFalse);
      await tester.runAsync(() => sub.cancel());

      await tester.runAsync(() async {
        service.startTracking();
        final late = <bool>[];
        final sub2 = service.stateStream.listen((s) => late.add(s.isTracking));
        await Future<void>.delayed(const Duration(milliseconds: 100));
        expect(late.first, isTrue,
            reason: 'a late subscriber sees tracking=true');
        await sub2.cancel();
        await service.stopTracking();
      });
      service.dispose();
      await tester.runAsync(() => isar.close());
    });
  });

  group('#148 dispose lifecycle', () {
    testWidgets('dispose closes the stream and resets the singleton',
        (tester) async {
      SharedPreferences.setMockInitialValues({});
      final isar = await _openIsar(tester, 'rise_dispose');
      final service =
          (await tester.runAsync(() => SleepTrackingService.initialize(isar)))!;

      var done = false;
      final sub = service.stateStream.listen((_) {}, onDone: () => done = true);
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 30)),
      );

      service.dispose();
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 30)),
      );
      expect(done, isTrue, reason: 'dispose must close the state stream (#148)');
      await tester.runAsync(() => sub.cancel());

      // The singleton is cleared: a fresh initialise yields a new instance
      // rather than handing back the disposed one.
      final again =
          (await tester.runAsync(() => SleepTrackingService.initialize(isar)))!;
      expect(identical(again, service), isFalse);
      again.dispose();
      await tester.runAsync(() => isar.close());
    });
  });

  group('#220 bedtime-window auto-detection', () {
    test('window wraps around midnight', () {
      const bedtime = TimeOfDay(hour: 23, minute: 0);
      expect(
        SleepTrackingService.withinBedtimeWindow(
            const TimeOfDay(hour: 22, minute: 0), bedtime),
        isTrue,
      );
      expect(
        SleepTrackingService.withinBedtimeWindow(
            const TimeOfDay(hour: 0, minute: 30), bedtime),
        isTrue,
      );
      expect(
        SleepTrackingService.withinBedtimeWindow(
            const TimeOfDay(hour: 15, minute: 0), bedtime),
        isFalse,
      );
    });

    testWidgets('auto-detection starts in the foreground during the window',
        (tester) async {
      SharedPreferences.setMockInitialValues({});
      final isar = await _openIsar(tester, 'rise_autodetect');
      final service =
          (await tester.runAsync(() => SleepTrackingService.initialize(isar)))!;

      // Set bedtime to "now" so the window is open, and enable auto tracking.
      final now = TimeOfDay.now();
      await tester.runAsync(() => service.saveSettings(
            bedtime: now,
            autoSleepTracking: true,
          ));

      // Foreground app: onAppForeground re-checks the window and starts
      // detection without waiting for a background transition (#220).
      service.onAppForeground();
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 30)),
      );
      // Detection runs silently in the foreground; tracking itself is not
      // started until 15 stationary minutes pass, so the service stays idle.
      expect(service.isTracking, isFalse);

      // Turning the setting off stops the window timer/detection.
      await tester.runAsync(() => service.saveSettings(autoSleepTracking: false));
      service.dispose();
      await tester.runAsync(() => isar.close());
    });
  });

  testWidgets('#188 Sleep tab refreshes when tracking stops elsewhere',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    _mockAccelerometer();
    tester.view.physicalSize = const Size(800, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final isar = await _openIsar(tester, 'rise_sleep_tab_refresh');
    final service =
        (await tester.runAsync(() => SleepTrackingService.initialize(isar)))!;

    await tester.runAsync(() async {
      await tester.pumpWidget(MaterialApp(home: Scaffold(body: SleepTab(isar: isar))));
      await Future<void>.delayed(const Duration(milliseconds: 300));
    });
    await tester.pump();
    expect(find.text('No sleep recorded yet'), findsOneWidget);

    // A session is recorded elsewhere (e.g. the night clock), then tracking
    // stops — the tab must reload instead of showing the stale empty state.
    await tester.runAsync(() async {
      await isar.writeTxn(() async {
        await isar.sleepRecords.put(
          SleepRecord.create(
            bedTime: DateTime(2026, 3, 10, 22),
            wakeTime: DateTime(2026, 3, 11, 6),
            sleepQuality: 80,
            deepSleepMinutes: 90,
            lightSleepMinutes: 300,
          ),
        );
      });
    });
    service.startTracking();
    await tester.runAsync(() => service.stopTracking());
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 300)),
    );
    await tester.pump();

    expect(find.text('No sleep recorded yet'), findsNothing,
        reason: 'the tab must refresh when tracking stops elsewhere (#188)');
    expect(find.byType(Hypnogram), findsOneWidget);

    service.dispose();
    await tester.runAsync(() => isar.close());
  });
}
