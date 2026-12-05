// Unit tests for SleepTrackingService state object.
//
// The service itself requires Isar, sensors and SharedPreferences, so the
// bedtime-window and phase-detection logic is covered by the pure logic it
// delegates to. This file covers the state container the UI binds to.

import 'package:flutter_test/flutter_test.dart';
import 'package:rise/models/sleep_record.dart';
import 'package:rise/services/sleep_tracking_service.dart';

void main() {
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
