// Unit tests for SleepTrackingService state object.
//
// The service itself requires Isar, sensors and SharedPreferences, so the
// bedtime-window and phase-detection logic is covered by the pure logic it
// delegates to. This file covers the state container the UI binds to.

import 'package:flutter_test/flutter_test.dart';
import 'package:rise/models/sleep_record.dart';
import 'package:rise/services/sleep_tracking_service.dart';

void main() {
  group('bedtimeFromStored', () {
    test('uses defaults when prefs are missing', () {
      final bedtime = SleepTrackingService.bedtimeFromStored();
      expect(bedtime.hour, 22);
      expect(bedtime.minute, 0);
    });

    test('preserves valid hour and minute', () {
      final bedtime =
          SleepTrackingService.bedtimeFromStored(hour: 23, minute: 45);
      expect(bedtime.hour, 23);
      expect(bedtime.minute, 45);
    });

    test('clamps corrupt values that would assert in TimeOfDay', () {
      // TimeOfDay asserts hour 0..23 and minute 0..59. Corrupt / truncated
      // SharedPreferences must not throw before runApp.
      final over =
          SleepTrackingService.bedtimeFromStored(hour: 25, minute: 99);
      expect(over.hour, 23);
      expect(over.minute, 59);

      final under =
          SleepTrackingService.bedtimeFromStored(hour: -3, minute: -10);
      expect(under.hour, 0);
      expect(under.minute, 0);
    });

    test('boundary values stay valid TimeOfDay inputs', () {
      final min =
          SleepTrackingService.bedtimeFromStored(hour: 0, minute: 0);
      expect(min.hour, 0);
      expect(min.minute, 0);

      final max =
          SleepTrackingService.bedtimeFromStored(hour: 23, minute: 59);
      expect(max.hour, 23);
      expect(max.minute, 59);
    });
  });

  group('SleepTrackingState', () {
    test('default state is not tracking', () {
      const state = SleepTrackingState(isTracking: false);
      expect(state.isTracking, isFalse);
      expect(state.isAutoTracking, isFalse);
      expect(state.bedTime, isNull);
      expect(state.currentPhase, SleepPhase.awake);
      expect(state.currentMovement, 0.0);
    });

    test('active tracking state carries all fields', () {
      final now = DateTime(2024, 1, 1, 22, 30);
      final state = SleepTrackingState(
        isTracking: true,
        isAutoTracking: true,
        bedTime: now,
        currentPhase: SleepPhase.deep,
        currentMovement: 0.2,
      );
      expect(state.isTracking, isTrue);
      expect(state.isAutoTracking, isTrue);
      expect(state.bedTime, now);
      expect(state.currentPhase, SleepPhase.deep);
      expect(state.currentMovement, closeTo(0.2, 0.001));
    });
  });

  group('evaluateStationaryWindow', () {
    // A stationary average is below the threshold; a moving one is at/above it.
    const stationary = 0.01;
    const moving = 0.5;

    test('a moving window breaks the streak and yields no bed time (#146)', () {
      final start = DateTime(2026, 1, 1, 22, 0);
      final result = SleepTrackingService.evaluateStationaryWindow(
        windowAverageMovement: moving,
        windowStart: start,
        now: start.add(const Duration(minutes: 5)),
        streakStart: start,
      );
      expect(result.streakStart, isNull);
      expect(result.bedTime, isNull);
    });

    test('the first stationary window anchors the streak at its start', () {
      final windowStart = DateTime(2026, 1, 1, 22, 0);
      final now = windowStart.add(const Duration(minutes: 5));
      final result = SleepTrackingService.evaluateStationaryWindow(
        windowAverageMovement: stationary,
        windowStart: windowStart,
        now: now,
        streakStart: null,
      );
      expect(result.streakStart, windowStart);
      // Only 5 minutes stationary so far - below the 15-minute threshold.
      expect(result.bedTime, isNull);
    });

    test('bed time is the real streak onset, not "now" (#146)', () {
      // Streak began at 22:00; it is now 22:15 and still stationary.
      final streakStart = DateTime(2026, 1, 1, 22, 0);
      final now = DateTime(2026, 1, 1, 22, 15);
      final result = SleepTrackingService.evaluateStationaryWindow(
        windowAverageMovement: stationary,
        windowStart: now.subtract(const Duration(minutes: 5)),
        now: now,
        streakStart: streakStart,
      );
      expect(result.streakStart, streakStart);
      // The bug reported in #146 was that this came back as "now"; it must be
      // the onset ~15 minutes earlier.
      expect(result.bedTime, streakStart);
      expect(now.difference(result.bedTime!).inMinutes, 15);
    });

    test('elapsed time uses real timestamps, not a per-tick guess (#147)', () {
      // A Doze-throttled timer that fires late: the window is 9 minutes of real
      // time, and the streak must be measured from those timestamps.
      final streakStart = DateTime(2026, 1, 1, 22, 0);
      final now = DateTime(2026, 1, 1, 22, 14);
      final result = SleepTrackingService.evaluateStationaryWindow(
        windowAverageMovement: stationary,
        windowStart: streakStart,
        now: now,
        streakStart: streakStart,
      );
      // 14 real minutes - still short of 15, so no bed time yet.
      expect(result.bedTime, isNull);
      expect(result.streakStart, streakStart);

      final reached = SleepTrackingService.evaluateStationaryWindow(
        windowAverageMovement: stationary,
        windowStart: streakStart,
        now: DateTime(2026, 1, 1, 22, 15),
        streakStart: streakStart,
      );
      expect(reached.bedTime, streakStart);
    });
  });
}
