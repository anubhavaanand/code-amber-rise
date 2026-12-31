// Regression test for #11: boot rescheduling must run natively from the
// persisted alarm store, not by launching MainActivity from BOOT_COMPLETED.

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('BootReceiver reschedules natively without launching an Activity (#11)',
      () {
    final boot = File(
      'android/app/src/main/kotlin/com/rise/app/BootReceiver.kt',
    ).readAsStringSync();
    final nativeStore = File(
      'android/app/src/main/kotlin/com/rise/app/NativeAlarmStore.kt',
    ).readAsStringSync();
    final scheduler = File(
      'android/app/src/main/kotlin/com/rise/app/AlarmReceiver.kt',
    ).readAsStringSync();

    expect(boot, isNot(contains('startActivity')));
    expect(boot, isNot(contains('getLaunchIntentForPackage')));
    expect(boot, isNot(contains('InternalLaunch.rescheduleRequested')));
    expect(boot, contains('rescheduleAlarms'));
    expect(boot, contains('NativeAlarmStore.loadAll'));
    expect(boot, contains('AlarmScheduler.scheduleAlarm'));

    expect(nativeStore, contains('object NativeAlarmStore'));
    expect(nativeStore, contains('fun nextTrigger'));
    expect(scheduler, contains('NativeAlarmStore.save'));
    expect(scheduler, contains('NativeAlarmStore.remove'));
  });

  test('Dart passes repeatDays to native scheduleAlarm (#11)', () {
    final service = File('lib/services/alarm_service.dart').readAsStringSync();
    final native = File(
      'android/app/src/main/kotlin/com/rise/app/MainActivity.kt',
    ).readAsStringSync();

    expect(service, contains("'repeatDays': alarm.repeatDays"));
    expect(native, contains('call.argument<List<Int>>("repeatDays")'));
  });
}
