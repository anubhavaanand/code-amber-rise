// Regression test for #137: sleep tracking UI was implemented twice
// (NightClockScreen and SleepTrackingScreen). Only NightClockScreen remains;
// the bedtime-notification route uses it with autoStart.

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rise/screens/night_clock_screen.dart';

void main() {
  test('only one sleep tracking screen is implemented (#137)', () {
    final screens = Directory('lib/screens')
        .listSync()
        .whereType<File>()
        .where((f) => f.path.endsWith('.dart'))
        .map((f) => f.readAsStringSync())
        .join('\n');

    expect(
      RegExp(r'class\s+\w*TrackingScreen\s+extends\s+StatefulWidget')
          .hasMatch(screens),
      isFalse,
      reason: 'a second tracking screen reappeared (#137)',
    );
    expect(screens, contains('class NightClockScreen'));
    expect(File('lib/screens/sleep_tracking_screen.dart').existsSync(), isFalse);

    // Every navigation route into sleep tracking uses the one screen.
    final bootstrap = File('lib/bootstrap.dart').readAsStringSync();
    expect(bootstrap, contains('NightClockScreen(autoStart: true)'));
    for (final path in [
      'lib/screens/alarms_tab.dart',
      'lib/screens/sleep_tab.dart',
    ]) {
      expect(File(path).readAsStringSync(), contains('NightClockScreen'));
    }
  });

  testWidgets('autoStart screen renders without a service and does not crash',
      (tester) async {
    await tester.pumpWidget(
      const MaterialApp(home: NightClockScreen(autoStart: true)),
    );
    await tester.pump();
    expect(find.byType(NightClockScreen), findsOneWidget);
    expect(find.text('Start tracking'), findsOneWidget);
  });
}
