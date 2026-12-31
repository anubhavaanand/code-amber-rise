// Regression test for #201: the boot receiver must be direct-boot aware and
// the native alarm store must live in device-protected storage so alarms can
// be rescheduled before the user unlocks the device.

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('BootReceiver is direct-boot aware and reads the device-protected store',
      () {
    final manifest =
        File('android/app/src/main/AndroidManifest.xml').readAsStringSync();
    final bootReceiver = File(
      'android/app/src/main/kotlin/com/rise/app/BootReceiver.kt',
    ).readAsStringSync();
    final store = File(
      'android/app/src/main/kotlin/com/rise/app/NativeAlarmStore.kt',
    ).readAsStringSync();

    expect(manifest, contains('android:directBootAware="true"'));
    expect(manifest, contains('android.intent.action.LOCKED_BOOT_COMPLETED'));
    expect(bootReceiver, contains('Intent.ACTION_LOCKED_BOOT_COMPLETED'));
    expect(store, contains('createDeviceProtectedStorageContext()'));
  });
}
