// Regression test for #167: MediaPlayer preparation must not run
// synchronously on the service main thread.

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('AlarmService prepares the MediaPlayer asynchronously (#167)', () {
    final source = File(
      'android/app/src/main/kotlin/com/rise/app/AlarmService.kt',
    ).readAsStringSync();

    expect(source, contains('prepareAsync()'));
    expect(source, contains('setOnPreparedListener'));
    expect(source, isNot(contains('prepare()')),
        reason: 'synchronous MediaPlayer.prepare() blocks the main thread');
  });
}
