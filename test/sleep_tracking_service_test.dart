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
}
