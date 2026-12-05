// Widget tests for mission difficulty scaling.
//
// The difficulty math is private to each mission's State, so the only
// observable contract without refactoring is what the UI renders. These
// tests pump each mission for every difficulty level and assert the
// rendered requirement text scales correctly.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rise/missions/barcode_mission.dart';
import 'package:rise/missions/math_mission.dart';
import 'package:rise/missions/memory_mission.dart';
import 'package:rise/missions/typing_mission.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<void> pumpMission(WidgetTester tester, Widget mission) async {
  await tester.pumpWidget(MaterialApp(home: mission));
  // flutter_animate leaves one-shot intro animations pending; drain them
  // so the test framework's no-pending-timers invariant passes.
  await tester.pumpAndSettle();
}

/// BarcodeMission runs a continuous scanning-line animation, so [pumpAndSettle]
/// never returns. Advance the clock by a fixed duration instead.
Future<void> pumpBarcodeMission(WidgetTester tester, Widget mission) async {
  await tester.pumpWidget(MaterialApp(home: mission));
  await tester.pump(const Duration(milliseconds: 100));
}

void main() {
  group('MathMission difficulty scaling', () {
    // problemsRequired = ceil(difficulty / 2)
    const expected = {1: 1, 2: 1, 3: 2, 4: 2, 5: 3};

    for (final entry in expected.entries) {
      testWidgets('difficulty ${entry.key} requires ${entry.value} problem(s)',
          (tester) async {
        await pumpMission(
          tester,
          MathMission(difficulty: entry.key, onComplete: () {}),
        );
        expect(find.text('Problem 0 / ${entry.value}'), findsOneWidget);
      });
    }
  });

  group('TypingMission difficulty scaling', () {
    // sentencesRequired = ceil(difficulty / 2)
    const expected = {1: 1, 2: 1, 3: 2, 4: 2, 5: 3};

    for (final entry in expected.entries) {
      testWidgets('difficulty ${entry.key} requires ${entry.value} sentence(s)',
          (tester) async {
        await pumpMission(
          tester,
          TypingMission(difficulty: entry.key, onComplete: () {}),
        );
        expect(find.text('Sentence 1 of ${entry.value}'), findsOneWidget);
      });
    }
  });

  group('MemoryMission difficulty scaling', () {
    // totalPairs = difficulty + 1
    for (var difficulty = 1; difficulty <= 5; difficulty++) {
      final pairs = difficulty + 1;
      testWidgets('difficulty $difficulty deals $pairs pairs', (tester) async {
        await pumpMission(
          tester,
          MemoryMission(difficulty: difficulty, onComplete: () {}),
        );
        expect(find.text('Find all $pairs matching pairs'), findsOneWidget);
        expect(find.text('0 / $pairs'), findsOneWidget);
      });
    }
  });

  group('BarcodeMission difficulty scaling', () {
    // requiredScans = difficulty, and the mission only renders the scan
    // requirement once it has a target barcode to match. With no registered
    // barcode it would sit in registration mode instead.
    for (var difficulty = 1; difficulty <= 5; difficulty++) {
      testWidgets('difficulty $difficulty requires $difficulty scan(s)',
          (tester) async {
        SharedPreferences.setMockInitialValues({});
        await pumpBarcodeMission(
          tester,
          BarcodeMission(
            difficulty: difficulty,
            onComplete: () {},
            registeredBarcode: '1234567890128',
          ),
        );
        expect(
          find.text('Difficulty $difficulty — scans 0/$difficulty'),
          findsOneWidget,
        );
      });
    }
  });
}
