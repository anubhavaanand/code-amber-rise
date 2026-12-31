// Regression test for #32: the smart-alarm service must not start
// AlarmRingActivity directly from the background; it starts AlarmService whose
// full-screen-intent notification opens the ring screen.

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('SleepTrackingService starts AlarmService without startActivity (#32)',
      () {
    final source = File(
      'android/app/src/main/kotlin/com/rise/app/SleepTrackingService.kt',
    ).readAsStringSync();

    expect(source, contains('startForegroundService(serviceIntent)'));
    expect(source, isNot(contains('startActivity(')),
        reason: 'background services cannot start Activities on Android 10+');
  });
}
