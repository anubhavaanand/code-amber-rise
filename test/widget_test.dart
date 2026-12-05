// Widget tests for RiseButton, the app's one real button primitive.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rise/widgets/rise_button.dart';

Future<void> pumpButton(WidgetTester tester, Widget button) async {
  await tester.pumpWidget(MaterialApp(home: Scaffold(body: Center(child: button))));
  await tester.pump();
}

void main() {
  testWidgets('primary button renders its label and fires onPressed on tap',
      (tester) async {
    var taps = 0;
    await pumpButton(tester, RiseButton.primary(label: 'Wake up', onPressed: () => taps++));

    expect(find.text('Wake up'), findsOneWidget);
    await tester.tap(find.byType(RiseButton));
    await tester.pump();
    expect(taps, 1);
  });

  testWidgets('disabled button does not fire onPressed on tap', (tester) async {
    var taps = 0;
    await pumpButton(tester, RiseButton.primary(label: 'Wake up', onPressed: null));

    // onPressed is null, so there is nothing to call; tapping must be a no-op
    // and must not throw.
    await tester.tap(find.byType(RiseButton), warnIfMissed: false);
    await tester.pump();
    expect(taps, 0);
    expect(find.text('Wake up'), findsOneWidget);
  });

  testWidgets('every weight variant renders its label', (tester) async {
    await pumpButton(tester, RiseButton.ghost(label: 'Skip', onPressed: () {}));
    expect(find.text('Skip'), findsOneWidget);

    await pumpButton(tester, RiseButton.secondary(label: 'Snooze', onPressed: () {}));
    expect(find.text('Snooze'), findsOneWidget);
  });
}
