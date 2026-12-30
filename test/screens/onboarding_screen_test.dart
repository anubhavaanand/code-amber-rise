import 'package:flutter/cupertino.dart';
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
    // The review step is a tall list; use a tall surface so the persona list
    // and the review actions are all built and tappable without scrolling.
    tester.view.physicalSize = const Size(800, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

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
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();

    // Step 1: tap Start using Rise
    await tester.tap(find.text('Start using Rise'));
    await tester.pumpAndSettle();

    expect(doneCalled, isFalse);
    expect(find.byType(CupertinoActivityIndicator), findsNothing);
    expect(find.text('Start using Rise'), findsOneWidget);
    // The HIG redesign replaced the Material SnackBar with an alert.
    expect(find.byType(CupertinoAlertDialog), findsOneWidget);
    expect(find.textContaining('Failed to save'), findsOneWidget);
  });
}
