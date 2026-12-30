// Regression test for #128: the night clock labelled time-since-bed as
// "asleep", which overstates sleep — time in bed includes the time spent awake
// winding down. The label now says "in bed".

import 'package:flutter_test/flutter_test.dart';
import 'package:rise/screens/night_clock_screen.dart';

void main() {
  test('the night clock in-bed label says "in bed", not "asleep" (#128)', () {
    final bed = DateTime(2026, 1, 1, 22, 0);

    // Over an hour: hours + minutes.
    final overHour =
        nightClockInBedLabel(bed, now: DateTime(2026, 1, 1, 23, 30));
    expect(overHour, '1 h 30 m in bed');
    expect(overHour, isNot(contains('asleep')),
        reason: 'time in bed is not time asleep (#128)');

    // Under an hour: minutes only.
    final underHour =
        nightClockInBedLabel(bed, now: DateTime(2026, 1, 1, 22, 45));
    expect(underHour, '45 m in bed');
    expect(underHour, isNot(contains('asleep')),
        reason: 'time in bed is not time asleep (#128)');
  });
}