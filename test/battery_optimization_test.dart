// Regression test for #169: the app must declare the battery optimisation
// exemption and request it during the startup permission flow so Doze cannot
// defer alarms on aggressive OEM builds.

import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rise/bootstrap.dart';

// permission_handler encodes each Permission as its numeric value:
// ignoreBatteryOptimizations = 16, notification = 17, scheduleExactAlarm = 34.
// PermissionStatus: 0 = denied, 1 = granted.
const _permissionChannel =
    MethodChannel('flutter.baseflow.com/permissions/methods');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  tearDown(() {
    debugDefaultTargetPlatformOverride = null;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_permissionChannel, null);
  });

  test('manifest declares REQUEST_IGNORE_BATTERY_OPTIMIZATIONS (#169)', () {
    final manifest =
        File('android/app/src/main/AndroidManifest.xml').readAsStringSync();
    expect(
      manifest,
      contains(
        'android.permission.REQUEST_IGNORE_BATTERY_OPTIMIZATIONS',
      ),
    );
  });

  test('startup asks for battery optimisation exemption when denied (#169)',
      () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;

    final requested = <int>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_permissionChannel, (call) async {
      final args = call.arguments;
      switch (call.method) {
        case 'checkPermissionStatus':
          final permission = args as int;
          // Battery optimisation starts denied; the rest are already granted.
          return permission == 16 ? 0 : 1;
        case 'requestPermissions':
          final permissions = (args as List).cast<int>();
          requested.addAll(permissions);
          return {for (final p in permissions) p: 1};
        case 'checkServiceStatus':
          return 1;
      }
      return null;
    });

    await requestStartupPermissions();

    expect(requested, contains(16),
        reason: 'the battery-optimisation exemption must be requested');
  });

  test('battery optimisation is not requested when already exempt (#169)',
      () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;

    final requested = <int>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_permissionChannel, (call) async {
      final args = call.arguments;
      switch (call.method) {
        case 'checkPermissionStatus':
          return 1; // every permission, including battery exemption, granted
        case 'requestPermissions':
          final permissions = (args as List).cast<int>();
          requested.addAll(permissions);
          return {for (final p in permissions) p: 1};
        case 'checkServiceStatus':
          return 1;
      }
      return null;
    });

    await requestStartupPermissions();

    expect(requested, isNot(contains(16)),
        reason: 'an already-exempt app must not re-prompt');
  });
}
