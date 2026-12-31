// Regression tests for the morning friction dial affecting mission difficulty (#122).

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rise/models/persona_preset.dart';
import 'package:rise/screens/alarm_ring_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  group('Friction.adjustDifficulty', () {
    test('low lowers difficulty by one and clamps at 1', () {
      expect(Friction.low.adjustDifficulty(1), 1);
      expect(Friction.low.adjustDifficulty(2), 1);
      expect(Friction.low.adjustDifficulty(3), 2);
      expect(Friction.low.adjustDifficulty(5), 4);
    });

    test('normal leaves difficulty unchanged with clamping', () {
      expect(Friction.normal.adjustDifficulty(1), 1);
      expect(Friction.normal.adjustDifficulty(3), 3);
      expect(Friction.normal.adjustDifficulty(5), 5);
      expect(Friction.normal.adjustDifficulty(0), 1);
      expect(Friction.normal.adjustDifficulty(9), 5);
    });

    test('high raises difficulty by one and clamps at 5', () {
      expect(Friction.high.adjustDifficulty(1), 2);
      expect(Friction.high.adjustDifficulty(3), 4);
      expect(Friction.high.adjustDifficulty(5), 5);
      expect(Friction.high.adjustDifficulty(9), 5);
    });
  });

  testWidgets('ring screen uses the friction-adjusted difficulty', (tester) async {
    SharedPreferences.setMockInitialValues({'friction': 'high'});
    tester.view.physicalSize = const Size(800, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(MaterialApp(
      home: AlarmRingScreen(initialData: {
        'alarmId': 0,
        'missionType': 'math',
        'difficulty': 3,
      }),
    ));
    await tester.pumpAndSettle();

    // High friction lifts base difficulty 3 to 4: four filled stars.
    expect(find.byIcon(Icons.star), findsNWidgets(4));
    expect(find.byIcon(Icons.star_border), findsNWidgets(1));

    await tester.tap(find.text('Start Mission'));
    await tester.pumpAndSettle();

    // MathMission requires ceil(difficulty / 2) problems: ceil(4 / 2) = 2.
    expect(find.text('Problem 0 / 2'), findsOneWidget);
  });
}
