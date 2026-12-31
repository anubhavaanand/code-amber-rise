// Regression test for #34: AlarmReceiver must not start AlarmRingActivity
// directly from a background broadcast; the alarm notification's full-screen
// intent is the single UI launch path.

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('AlarmReceiver relies on the notification full-screen intent (#34)', () {
    final receiver = File(
      'android/app/src/main/kotlin/com/rise/app/AlarmReceiver.kt',
    ).readAsStringSync();
    final service = File(
      'android/app/src/main/kotlin/com/rise/app/AlarmService.kt',
    ).readAsStringSync();

    expect(receiver, isNot(contains('startActivity(')),
        reason: 'background broadcasts cannot start Activities on Android 10+');
    expect(service, contains('setFullScreenIntent'),
        reason: 'AlarmService must provide the single full-screen launch path');
    expect(service, contains('AlarmRingActivity::class.java'));
  });
}
