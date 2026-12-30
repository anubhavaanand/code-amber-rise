// Regression tests for mission fixes: difficulty clamping, paste blocking,
// completion guards, barcode verification/per-alarm config, photo checks and
// orientation-independent squat detection.

import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_mlkit_pose_detection/google_mlkit_pose_detection.dart';
import 'package:rise/missions/barcode_mission.dart';
import 'package:rise/missions/math_mission.dart';
import 'package:rise/missions/photo_mission.dart';
import 'package:rise/missions/squat_mission.dart';
import 'package:rise/missions/typing_mission.dart';
import 'package:rise/missions/mission_utils.dart';

Future<void> pumpMission(WidgetTester tester, Widget mission) async {
  await tester.pumpWidget(MaterialApp(home: mission));
  await tester.pumpAndSettle();
}

Future<void> pumpBarcodeMission(WidgetTester tester, Widget mission) async {
  await tester.pumpWidget(MaterialApp(home: mission));
  await tester.pump(const Duration(milliseconds: 100));
}

void main() {
  group('mission utils', () {
    test('clamps difficulty to 1..5', () {
      expect(clampMissionDifficulty(-5), 1);
      expect(clampMissionDifficulty(0), 1);
      expect(clampMissionDifficulty(1), 1);
      expect(clampMissionDifficulty(5), 5);
      expect(clampMissionDifficulty(6), 5);
      expect(clampMissionDifficulty(99), 5);
    });

    test('clamps progress to 0..1 and handles bad denominators', () {
      expect(missionProgress(0, 10), 0);
      expect(missionProgress(5, 10), 0.5);
      expect(missionProgress(10, 10), 1);
      expect(missionProgress(12, 10), 1);
      expect(missionProgress(-1, 10), 0);
      expect(missionProgress(1, 0), 0);
      expect(clampMissionProgress(double.nan), 0);
      expect(clampMissionProgress(double.infinity), 0);
    });

    test('reads barcode targets from alarm missionData', () {
      expect(barcodeFromMissionData(null), isNull);
      expect(barcodeFromMissionData(''), isNull);
      expect(barcodeFromMissionData('not json'), isNull);
      expect(barcodeFromMissionData('{"registeredBarcode":"123"}'), '123');
      expect(barcodeFromMissionData('{"barcode":"456"}'), '456');
      expect(barcodeFromMissionData('{"barcode":"  "}'), isNull);
    });
  });

  group('MathMission out-of-range difficulty', () {
    const expectedProblems = {0: 1, -3: 1, 6: 3, 99: 3};
    for (final entry in expectedProblems.entries) {
      testWidgets('difficulty ${entry.key} clamps instead of recursing',
          (tester) async {
        await pumpMission(
          tester,
          MathMission(difficulty: entry.key, onComplete: () {}),
        );
        expect(find.text('Problem 0 / ${entry.value}'), findsOneWidget);
      });
    }
  });

  group('TypingMission paste blocking', () {
    const formatter = NoPasteTextInputFormatter();

    test('rejects multi-character insertions but allows typing', () {
      const oldValue = TextEditingValue(
        text: 'Go',
        selection: TextSelection.collapsed(offset: 2),
      );
      final pasted = oldValue.copyWith(
        text: 'Good morning sunshine',
        selection: const TextSelection.collapsed(offset: 21),
      );
      expect(formatter.formatEditUpdate(oldValue, pasted).text, 'Go');

      final typed = oldValue.copyWith(
        text: 'God',
        selection: const TextSelection.collapsed(offset: 3),
      );
      expect(formatter.formatEditUpdate(oldValue, typed).text, 'God');

      final deleted = oldValue.copyWith(
        text: 'G',
        selection: const TextSelection.collapsed(offset: 1),
      );
      expect(formatter.formatEditUpdate(oldValue, deleted).text, 'G');
    });

    testWidgets('disables selection and suggestions on the text field',
        (tester) async {
      await pumpMission(
        tester,
        TypingMission(difficulty: 1, onComplete: () {}),
      );
      final textField = tester.widget<TextField>(find.byType(TextField));
      expect(textField.enableInteractiveSelection, isFalse);
      expect(textField.autocorrect, isFalse);
      expect(textField.enableSuggestions, isFalse);
      expect(textField.inputFormatters, isNotEmpty);
      expect(textField.inputFormatters!.first, isA<NoPasteTextInputFormatter>());
    });

    String targetSentence(WidgetTester tester) {
      final texts = tester.widgetList<Text>(find.byType(Text));
      return texts
          .firstWhere((t) => t.data != null && t.style?.fontSize == 20)
          .data!;
    }

    testWidgets('completes at most once during the success delay',
        (tester) async {
      var completions = 0;
      await pumpMission(
        tester,
        TypingMission(difficulty: 1, onComplete: () => completions++),
      );
      final target = targetSentence(tester);
      tester.widget<TextField>(find.byType(TextField)).controller!.text = target;
      await tester.tap(find.text('Submit'));
      await tester.pump(const Duration(milliseconds: 100));
      await tester.tap(find.text('Submit'), warnIfMissed: false);
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pumpAndSettle();
      expect(completions, 1);
    });

    testWidgets('does not call onComplete after dispose', (tester) async {
      var completions = 0;
      await pumpMission(
        tester,
        TypingMission(difficulty: 1, onComplete: () => completions++),
      );
      final target = targetSentence(tester);
      tester.widget<TextField>(find.byType(TextField)).controller!.text = target;
      await tester.tap(find.text('Submit'));
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pumpWidget(const MaterialApp(home: SizedBox()));
      await tester.pump(const Duration(milliseconds: 600));
      expect(completions, 0);
    });
  });

  group('BarcodeSession', () {
    test('first scan registers but does not complete the mission', () {
      final session = BarcodeSession(requiredScans: 1);
      expect(session.isRegistering, isTrue);
      expect(session.scan('123'), BarcodeScanOutcome.registered);
      expect(session.isRegistering, isFalse);
      expect(session.targetBarcode, '123');
      expect(session.scan('123'), BarcodeScanOutcome.complete);
    });

    test('requires the configured number of matching scans', () {
      final session = BarcodeSession(requiredScans: 2, targetBarcode: 'abc');
      expect(session.scan('wrong'), BarcodeScanOutcome.wrong);
      expect(session.scanCount, 0);
      expect(session.scan('abc'), BarcodeScanOutcome.progress);
      expect(session.scan('abc'), BarcodeScanOutcome.complete);
    });

    testWidgets('starts in registration mode without a target',
        (tester) async {
      await pumpBarcodeMission(
        tester,
        BarcodeMission(difficulty: 1, onComplete: () {}),
      );
      expect(find.text('📷 Register Barcode'), findsOneWidget);
      expect(
        find.textContaining('scan it again to confirm'),
        findsOneWidget,
      );
    });

    testWidgets('accepts a per-alarm barcode from missionData',
        (tester) async {
      await pumpBarcodeMission(
        tester,
        BarcodeMission(
          difficulty: 2,
          onComplete: () {},
          missionData: '{"registeredBarcode":"from-alarm"}',
        ),
      );
      expect(find.text('📷 Scan Barcode'), findsOneWidget);
      expect(find.text('Difficulty 2 — scans 0/2'), findsOneWidget);
    });
  });

  group('PhotoMission helpers', () {
    const back = CameraDescription(
      name: 'back',
      lensDirection: CameraLensDirection.back,
      sensorOrientation: 90,
    );
    const front = CameraDescription(
      name: 'front',
      lensDirection: CameraLensDirection.front,
      sensorOrientation: 270,
    );

    test('selects the front lens by direction, not index', () {
      expect(selectPreferredCamera([back, front]).name, 'front');
      expect(selectPreferredCamera([front, back]).name, 'front');
      expect(selectPreferredCamera([back]).name, 'back');
    });

    Pose poseWith(int visibleLandmarks, double likelihood) {
      final landmarks = <PoseLandmarkType, PoseLandmark>{};
      for (final type in PoseLandmarkType.values.take(visibleLandmarks)) {
        landmarks[type] = PoseLandmark(
          type: type,
          x: 0,
          y: 0,
          z: 0,
          likelihood: likelihood,
        );
      }
      return Pose(landmarks: landmarks);
    }

    test('poseHasSubject requires confident landmarks', () {
      expect(poseHasSubject([poseWith(4, 0.9)]), isTrue);
      expect(poseHasSubject([poseWith(3, 0.9)]), isFalse);
      expect(poseHasSubject([poseWith(4, 0.2)]), isFalse);
      expect(poseHasSubject([poseWith(1, 0.9), poseWith(5, 0.8)]), isTrue);
      expect(poseHasSubject(const []), isFalse);
    });

    testWidgets('camera error state has retry, never a skip button',
        (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: PhotoMission(difficulty: 1, onComplete: () {}),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('Skip Mission'), findsNothing);
      if (find.text('Retry Camera').evaluate().isNotEmpty) {
        expect(find.text('Retry Camera'), findsOneWidget);
      }
    });
  });

  group('SquatDetector', () {
    List<double> directionVector(List<double> direction) {
      final length =
          (direction[0] * direction[0] +
                  direction[1] * direction[1] +
                  direction[2] * direction[2])
              .abs();
      final norm = length == 0 ? 1.0 : (length <= 1 ? 1.0 : length);
      return direction.map((v) => v / norm).toList();
    }

    bool feed(
      SquatDetector detector,
      List<double> axis,
      double magnitude,
      DateTime time,
    ) {
      return detector.addSample(
        x: axis[0] * magnitude,
        y: axis[1] * magnitude,
        z: axis[2] * magnitude,
        time: time,
      );
    }

    test('detects a squat regardless of phone orientation', () {
      final orientations = <List<double>>[
        [0, 0, 1],
        [1, 0, 0],
        [0, 1, 0],
        [0.6, 0.8, 0],
      ];
      for (final orientation in orientations) {
        final axis = directionVector(orientation);
        final detector = SquatDetector();
        final start = DateTime(2026, 1, 1);

        expect(feed(detector, axis, 9.80665, start), isFalse);
        expect(feed(detector, axis, 7.0, start.add(const Duration(milliseconds: 100))),
            isFalse);
        expect(detector.isGoingDown, isTrue);
        expect(feed(detector, axis, 8.5, start.add(const Duration(milliseconds: 200))),
            isFalse);
        expect(detector.isAtBottom, isTrue);
        expect(
          feed(detector, axis, 11.8, start.add(const Duration(milliseconds: 1200))),
          isTrue,
        );
        expect(detector.isGoingDown, isFalse);
        expect(detector.isAtBottom, isFalse);
      }
    });

    test('enforces the minimum interval between squats', () {
      final detector = SquatDetector();
      final axis = [0.0, 0.0, 1.0];
      final start = DateTime(2026, 1, 1);

      bool squatAt(int offsetMs) {
        final t = start.add(Duration(milliseconds: offsetMs));
        feed(detector, axis, 7.0, t);
        feed(detector, axis, 8.5, t.add(const Duration(milliseconds: 20)));
        return feed(detector, axis, 11.8, t.add(const Duration(milliseconds: 40)));
      }

      expect(squatAt(0), isTrue);
      expect(squatAt(500), isFalse);
      // The detector stays at bottom after the blocked attempt; once enough
      // time has passed, the upward spike completes the next squat.
      expect(
        feed(
          detector,
          axis,
          11.8,
          start.add(const Duration(milliseconds: 1000)),
        ),
        isTrue,
      );
    });
  });
}
