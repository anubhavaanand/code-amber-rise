import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rise/models/persona_preset.dart';
import 'package:rise/screens/onboarding_screen.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel('plugins.flutter.io/shared_preferences');

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  testWidgets('resets _saving and shows error when PresetService fails', (
    tester,
  ) async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
      if (call.method.startsWith('set')) {
        throw PlatformException(code: 'IO_ERROR', message: 'disk full');
      }
      return <String, Object>{};
    });

    var doneCalled = false;
    await tester.pumpWidget(
      MaterialApp(
        home: OnboardingScreen(onDone: () => doneCalled = true),
      ),
    );

    // Step 0: choose a preset and tap Continue
    await tester.tap(find.text(presets.first.displayName));
    await tester.pump();
    final continueButton = find.text('Continue');
    await tester.scrollUntilVisible(continueButton, 200);
    await tester.tap(continueButton);
    await tester.pumpAndSettle();

    // Step 1: scroll to the bottom and tap Start using Rise
    final startButton = find.text('Start using Rise');
    await tester.scrollUntilVisible(startButton, 200);
    await tester.tap(startButton);
    await tester.pumpAndSettle();

    expect(doneCalled, isFalse);
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(find.text('Start using Rise'), findsOneWidget);
    expect(find.byType(SnackBar), findsOneWidget);
  });
}
